//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// An async HTTP client built on `URLSession`.
///
/// `Labrador` handles request and response logging, retries, interceptors and
/// TLS trust. Configure it once at init, then use the verb methods in
/// `Labrador+GET.swift` and the related files.
///
/// ```swift
/// let client = Labrador(configuration: .init(baseURL: serverURL))
/// let scenes: [Scene] = try await client.get(
///     URL(string: "https://example.com/scenes")!,
///     as: [Scene].self,
/// )
/// ```
public actor Labrador {

    let urlSession: URLSession
    var additionalHeaders: [String: String] = [:]
    let logOptions: LogOptions
    let jayson: Jayson
    let timber: Timber
    let interceptors: [Interceptor]
    let retryPolicy: RetryPolicy?
    let tlsTrustPolicy: TLSTrustPolicy
    let baseURL: URL?
    let onTiming: (@Sendable (_ context: String?, _ timing: RequestTiming) -> Void)?

    /// Retained so the URLSession delegate stays alive for the
    /// lifetime of this Labrador instance.
    let sessionDelegate: LabradorSessionDelegate?

    // MARK: - Initializer

    /// Creates a new `Labrador` instance with the given configuration.
    /// - Parameter configuration: Client-wide settings including base URL, headers,
    ///   auth token, caching, retry policy, and logging options.
    ///   Defaults to a configuration with default values when omitted.
    public init(configuration: Configuration = .init()) {

        if let urlSession = configuration.urlSession {
            self.urlSession = urlSession
            self.sessionDelegate = nil
        } else {
            let sessionConfig = URLSessionConfiguration.default
            sessionConfig.httpAdditionalHeaders = configuration.headers
            sessionConfig.httpCookieStorage = HTTPCookieStorage.shared
            sessionConfig.requestCachePolicy = configuration.cachePolicy.urlRequestCachePolicy
            if let requestTimeout = configuration.requestTimeout {
                sessionConfig.timeoutIntervalForRequest = requestTimeout
            }
            if let resourceTimeout = configuration.resourceTimeout {
                sessionConfig.timeoutIntervalForResource = resourceTimeout
            }
            if let maxConnectionsPerHost = configuration.maxConnectionsPerHost {
                sessionConfig.httpMaximumConnectionsPerHost = maxConnectionsPerHost
            }
            let delegate = LabradorSessionDelegate(
                trustSelfSignedCertificates: configuration.tlsTrustPolicy == .trustSelfSigned,
                certificatePin: configuration.tlsCertificatePin,
            )
            self.sessionDelegate = delegate
            self.urlSession = URLSession(
                configuration: sessionConfig,
                delegate: delegate,
                delegateQueue: nil,
            )
        }

        self.logOptions = configuration.logOptions
        self.jayson = configuration.jayson
        self.interceptors = configuration.interceptors
        self.retryPolicy = configuration.retryPolicy
        self.tlsTrustPolicy = configuration.tlsTrustPolicy
        self.baseURL = configuration.baseURL
        self.onTiming = configuration.onTiming

        for (name, value) in configuration.headers {
            additionalHeaders[name] = value
        }

        if let accessToken = configuration.auth?.accessToken {
            additionalHeaders["Authorization"] = "Bearer \(accessToken)"
        }

        self.timber = Timber(formatting: [.omitSourceLocation])
    }

    // MARK: - Dispatch

    private nonisolated(unsafe) static let requestCounter = RequestCounter()

    struct DispatchResult {
        let data: Data
        let response: HTTPURLResponse
        let timing: RequestTiming?
    }

    func dispatch(
        _ clientRequest: ClientRequest,
        options: RequestOptions? = nil,
    ) async throws -> DispatchResult {

        // Support cooperative cancellation: bail out early if already cancelled
        try Task.checkCancellation()

        let logOptions = log(clientRequest)
        let shouldLogResponse = logOptions.contains(.response)
        let shouldLogResponseBody = logOptions.contains(.responseBody)

        let urlRequest = urlRequestWithUpdatedHeaders(from: clientRequest)

        // Build the interceptor chain around the network call.
        // The innermost function performs the actual URLSession request.

        let session = urlSession
        let onTiming = onTiming
        let latestTiming = TimingStore()

        let networkCall:
            @Sendable (URLRequest) async throws -> (
                Data, HTTPURLResponse
            ) = { request in

                latestTiming.set(nil)
                let timingDelegate = RequestTimingDelegate()
                defer {
                    if let timing = timingDelegate.timing {
                        latestTiming.set(timing)
                        onTiming?(clientRequest.logContext, timing)
                    }
                }

                let data: Data
                let urlResponse: URLResponse

                do {
                    let (_data, _urlResponse) = try await session.data(
                        for: request,
                        delegate: timingDelegate,
                    )
                    data = _data
                    urlResponse = _urlResponse
                } catch is CancellationError {
                    throw CancellationError()
                } catch let urlError as Foundation.URLError where urlError.code == .cancelled {
                    throw CancellationError()
                } catch let urlError as Foundation.URLError {
                    throw LabradorError(
                        summary: Self.summary(for: urlError),
                        underlyingError: urlError,
                        clientRequest: clientRequest,
                    )
                } catch {
                    throw LabradorError(
                        summary: "Something went wrong.",
                        underlyingError: error,
                        clientRequest: clientRequest,
                    )
                }

                guard let httpURLResponse = urlResponse as? HTTPURLResponse else {
                    throw LabradorError(
                        summary: "Unable to reach the server.",
                        details: "Received a non-HTTP response.",
                        clientRequest: clientRequest,
                        responseData: data,
                    )
                }

                return (data, httpURLResponse)
            }

        // Fold interceptors in reverse so that the first interceptor in the
        // array is the outermost (called first for requests, last for responses).

        let allInterceptors = interceptors + (options?.interceptors ?? [])

        let chain = allInterceptors.reversed().reduce(networkCall) { next, interceptor in
            { request in
                try await interceptor(request, next)
            }
        }

        // Execute the chain with optional retry logic.

        let effectiveRetryPolicy: RetryPolicy? =
            if options?.skipRetry == true {
                nil
            } else {
                options?.retryPolicy ?? retryPolicy
            }

        let maxAttempts = (effectiveRetryPolicy?.maxRetries ?? 0) + 1
        var lastError: (any Error)?
        var data: Data?
        var httpURLResponse: HTTPURLResponse?
        var timing: RequestTiming?

        // Set when the last response named a wait in a header.
        var headerRetryDelay: TimeInterval?

        for attempt in 0..<maxAttempts {

            try Task.checkCancellation()

            // Wait before retrying (not on the first attempt)
            if attempt > 0, let effectiveRetryPolicy {
                let delay = headerRetryDelay ?? effectiveRetryPolicy.backoff.delay(for: attempt - 1)
                headerRetryDelay = nil
                timber.notice(
                    "Retrying request (attempt \(attempt + 1) of \(maxAttempts)) after \(String(format: "%.0f", delay))s delay: \(urlRequest.url?.absoluteString ?? "unknown")"
                )
                try await Task.sleep(for: .seconds(delay))
                try Task.checkCancellation()
            }

            do {
                latestTiming.set(nil)
                let (responseData, response) = try await chain(urlRequest)
                timing = latestTiming.timing

                // Check if the status code is retryable
                if let effectiveRetryPolicy, attempt < maxAttempts - 1,
                    effectiveRetryPolicy.retryCodes.contains(response.statusCode)
                {
                    data = responseData
                    httpURLResponse = response
                    headerRetryDelay = Self.headerRetryDelay(from: response)
                    lastError = LabradorError(
                        summary: "The server is temporarily unavailable.",
                        details:
                            "\(response.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: response.statusCode)).",
                        clientRequest: clientRequest,
                        httpURLResponse: response,
                        responseData: responseData,
                    )
                    continue
                }

                data = responseData
                httpURLResponse = response
                lastError = nil
                break

            } catch is CancellationError {
                throw CancellationError()
            } catch let error as LabradorError {

                // Check if the underlying URLError is retryable
                let isRetryable: Bool = {
                    guard let urlError = error.underlyingError as? Foundation.URLError else {
                        return false
                    }
                    return effectiveRetryPolicy?.retryURLErrors.contains(urlError.code) == true
                }()

                if isRetryable, attempt < maxAttempts - 1 {
                    lastError = error
                    continue
                }

                throw error
            } catch {
                throw error
            }
        }

        guard let data, let httpURLResponse else {
            throw lastError
                ?? LabradorError(
                    summary: "Unable to reach the server.",
                    details: "Request failed after \(maxAttempts) attempts.",
                    clientRequest: clientRequest,
                )
        }

        // If we exhausted retries on a retryable status code, fall through
        // to the normal status-code validation below which will throw.

        let httpResponse = ClientResponse(
            clientRequest: clientRequest,
            urlResponse: httpURLResponse,
            data: data,
        )

        if shouldLogResponse {
            let message = httpResponse.logDescription(includeResponseBody: shouldLogResponseBody)
            timber.debug(message)
        }

        // Failure is not an option

        guard let statusCode = StatusCode(rawValue: httpURLResponse.statusCode), statusCode.isSuccess else {
            throw Self.statusError(for: clientRequest, response: httpURLResponse, data: data, timber: timber)
        }

        return DispatchResult(data: data, response: httpURLResponse, timing: timing)
    }

    // MARK: - Failed Status

    /// The response, when it's HTTP and its status is outside 200-299.
    ///
    /// Uploads and downloads use this. They accept any 2xx, even one
    /// `StatusCode` doesn't have a case for.
    static func failedResponse(_ response: URLResponse?) -> HTTPURLResponse? {
        guard let response = response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) else {
            return nil
        }
        return response
    }

    /// Logs a failed status and returns the error for it.
    static func statusError(
        for clientRequest: ClientRequest,
        response: HTTPURLResponse,
        data: Data,
        timber: Timber,
    ) -> LabradorError {

        guard let statusCode = StatusCode(rawValue: response.statusCode) else {
            return LabradorError(
                summary: "The server returned an unexpected response.",
                details:
                    "\(response.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: response.statusCode)).",
                clientRequest: clientRequest,
                httpURLResponse: response,
                responseData: data,
            )
        }

        let bodyText = String(data: data, encoding: .utf8).map { String($0.prefix(2000)) }
        timber.error("\(statusCode.description): \(bodyText ?? "(no body)")")
        return LabradorError(
            summary: userFacingSummary(for: statusCode),
            details: statusCode.description,
            clientRequest: clientRequest,
            httpURLResponse: response,
            responseData: data,
            responseBody: bodyText,
        )
    }

    // MARK: - Retry Delay

    /// The wait a `Retry-After` or `RateLimit-Reset` header asks for, in
    /// seconds, or `nil` when neither says. A hint longer than a minute is
    /// capped: no screen should sit on one request longer than that.
    ///
    /// An HTTP-date `Retry-After` isn't read here. The policy's own backoff
    /// covers it.
    static func headerRetryDelay(from response: HTTPURLResponse) -> TimeInterval? {
        let retryAfter = response.value(forHTTPHeaderField: "Retry-After")?
            .trimmingCharacters(in: .whitespaces)
        let reset = response.value(forHTTPHeaderField: "RateLimit-Reset")?
            .trimmingCharacters(in: .whitespaces)

        let seconds =
            retryAfter.flatMap { TimeInterval($0) }
            ?? reset.flatMap { TimeInterval($0) }

        guard let seconds else { return nil }

        return min(max(seconds, 0), headerRetryDelayLimit)
    }

    private static let headerRetryDelayLimit: TimeInterval = 60  // 1 minute

    private static func userFacingSummary(for statusCode: StatusCode) -> String {
        switch statusCode {
        case .unauthorized, .forbidden:
            "You don't have access to this resource."
        case .notFound:
            "The requested content was not found."
        case .requestTimeout:
            "The request timed out."
        case .tooManyRequests:
            "Too many requests. Please try again later."
        case _ where statusCode.isClientError:
            "The request could not be completed."
        case .serviceUnavailable:
            "The server is temporarily unavailable."
        case _ where statusCode.isServerError:
            "The server encountered an error."
        default:
            "Something went wrong."
        }
    }

    private static func summary(for error: Foundation.URLError) -> String {
        switch error.code {
        case .notConnectedToInternet:
            "Not connected to the internet."
        case .networkConnectionLost:
            "Network connection was lost."
        case .timedOut:
            "Request timed out."
        case .cannotFindHost, .dnsLookupFailed:
            "Server not found."
        case .cannotConnectToHost:
            "Unable to connect to the server."
        case .secureConnectionFailed:
            "Secure connection failed."
        case .serverCertificateUntrusted, .serverCertificateHasBadDate,
            .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot:
            "Server certificate is not trusted."
        case .dataNotAllowed:
            "Cellular data is disabled."
        case .internationalRoamingOff:
            "International roaming is turned off."
        default:
            "Server did not respond."
        }
    }

    // MARK: - Headers

    /// The value of a header the client adds to every request.
    public func header(_ name: String) -> String? {
        additionalHeaders[name]
    }

    /// Sets a header for every request, or removes it when `value` is `nil`.
    public func setHeader(_ name: String, to value: String?) {
        if let value {
            additionalHeaders.updateValue(value, forKey: name)
        } else {
            removeHeader(name)
        }
    }

    /// Removes a header the client was adding to every request.
    public func removeHeader(_ name: String) {
        additionalHeaders.removeValue(forKey: name)
    }

    // MARK: - Helpers

    /// Sets the bearer token for every request, or removes it when the token or
    /// its access token is `nil`.
    public func setAuth(_ authToken: OAuthToken?) {
        if let accessToken = authToken?.accessToken {
            setHeader("Authorization", to: "Bearer \(accessToken)")
        } else {
            removeHeader("Authorization")
        }
    }

    // MARK: - URL Resolution

    /// Resolves a path string against the configured `baseURL`.
    /// If no `baseURL` is configured, the path is treated as an absolute URL string.
    ///
    /// - Parameters:
    ///   - path: A relative path (e.g., `"/users/123"`) or absolute URL string.
    ///   - queryItems: Optional query parameters to append.
    /// - Returns: A fully resolved `URL`.
    /// - Throws: `EarlError` if the resulting URL is invalid.
    public func url(
        for path: String,
        queryItems: [URLQueryItem]? = nil,
    ) throws -> URL {

        var components: URLComponents?

        if let baseURL {
            let resolved = baseURL.appendingPathComponent(path)
            components = URLComponents(url: resolved, resolvingAgainstBaseURL: true)
        } else {
            components = URLComponents(string: path)
        }

        guard var urlComponents = components else {
            throw EarlError.invalidURL(urlString: path, urlComponents: nil)
        }

        if let queryItems, !queryItems.isEmpty {
            let existing = urlComponents.queryItems ?? []
            urlComponents.queryItems = existing + queryItems
        }

        guard let url = urlComponents.url else {
            throw EarlError.invalidURL(urlString: path, urlComponents: urlComponents)
        }

        return url
    }
}

// MARK: - Simple Request

public extension Labrador {

    /// Sends a `URLRequest` and returns the body and response.
    func data(
        from urlRequest: URLRequest,
        options: RequestOptions? = nil,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> (Data, HTTPURLResponse) {

        let clientRequest = ClientRequest(
            urlRequest: urlRequest,
            logOptions: logging,
            logContext: logContext,
        )

        let result = try await dispatch(clientRequest, options: options)
        return (result.data, result.response)
    }

    /// Sends a `URLRequest` and decodes the response as `outputType`.
    func request<Output: Decodable>(
        _ urlRequest: URLRequest,
        as outputType: Output.Type,
        options: RequestOptions? = nil,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> Output {

        let clientRequest = ClientRequest(
            urlRequest: urlRequest,
            logOptions: logging,
            logContext: logContext,
        )

        let result = try await dispatch(clientRequest, options: options)
        return try jayson.decode(outputType, from: result.data, userInfo: nil)
    }
}

// MARK: - ClientRequest

extension Labrador {

    struct ClientRequest {

        let id: Int
        let urlRequest: URLRequest
        let requestSummary: String
        let payloadSummary: String?
        let timestamp: Date = .init()
        let logOptions: LogOptions?
        let logContext: String?

        init(
            url: URL,
            method: Method,
            payload: Payload?,
            accept: ContentType? = nil,
            logOptions: LogOptions? = nil,
            headers: [String: String]?,
            timeout: TimeInterval?,
            logContext: String? = nil,
        ) {

            self.id = requestCounter.increment()
            self.logContext = logContext

            var urlRequest = URLRequest(url: url)

            urlRequest.httpMethod = method.rawValue
            urlRequest.httpBody = payload?.data
            if let timeout {
                urlRequest.timeoutInterval = timeout
            }

            if let acceptValue = accept?.value {
                urlRequest.addValue(acceptValue, forHTTPHeaderField: "Accept")
            }

            if let contentType = payload?.contentType?.value {
                urlRequest.addValue(contentType, forHTTPHeaderField: "Content-Type")
            }

            if let headers {
                for (name, value) in headers {
                    urlRequest.setValue(value, forHTTPHeaderField: name)
                }
            }

            self.urlRequest = urlRequest
            self.logOptions = logOptions

            self.payloadSummary = payload?.summary

            if let logContext {
                // Structured format: context leads, HTTP details follow
                var requestSummary = "#\(id) \(logContext)"
                if let data = payload?.data {
                    requestSummary +=
                        " | \(method.rawValue) \(data.count.formatted(.byteCount(style: .memory)))"
                }
                self.requestSummary = requestSummary
            } else {
                // Original format for non-context requests
                var requestSummary = "#\(id) -> \(method.rawValue) \(url.redacted())"
                if let payloadTypeName = payload?.typeName {
                    requestSummary += " \(payloadTypeName)"
                }
                if let data = payload?.data {
                    requestSummary += ", \(data.count.formatted(.byteCount(style: .memory)))"
                }
                self.requestSummary = requestSummary
            }
        }

        init(
            urlRequest: URLRequest,
            logOptions: LogOptions? = nil,
            logContext: String? = nil,
        ) {

            self.id = requestCounter.increment()
            self.logContext = logContext

            self.urlRequest = urlRequest
            self.logOptions = logOptions
            self.payloadSummary = nil

            var requestSummary = "#\(id) ->"

            if let method = urlRequest.httpMethod {
                requestSummary += " \(method.uppercased())"
            }

            if let url = urlRequest.url {
                requestSummary += " \(url.redacted())"
            }

            if let data = urlRequest.httpBody {
                requestSummary += ", \(data.count.formatted(.byteCount(style: .memory)))"
            }

            if let logContext {
                requestSummary += " | \(logContext)"
            }

            self.requestSummary = requestSummary
        }
    }

    struct Payload: Sendable {
        let data: Data
        let contentType: ContentType?
        let typeName: String?
        let summary: String
    }
}

// MARK: - ClientResponse

extension Labrador {

    struct ClientResponse {

        let requestID: Int
        let requestTimestamp: Date
        let statusCode: StatusCode?
        let headers: [String: String]?
        let data: Data?
        let logContext: String?

        let timestamp: Date = .init()

        init(clientRequest: ClientRequest, urlResponse: URLResponse?, data: Data?) {

            self.requestID = clientRequest.id
            self.requestTimestamp = clientRequest.timestamp
            self.data = data
            self.logContext = clientRequest.logContext

            if let httpURLResponse = urlResponse as? HTTPURLResponse {
                let (statusCode, headers) = Self.extractHeaders(from: httpURLResponse)
                self.statusCode = statusCode
                self.headers = headers
            } else {
                self.statusCode = nil
                self.headers = nil
            }
        }

        private static func extractHeaders(
            from httpURLResponse: HTTPURLResponse,
        ) -> (StatusCode?, [String: String]?) {
            (
                StatusCode(rawValue: httpURLResponse.statusCode),
                httpURLResponse.redactedHeaders(),
            )
        }

        func logDescription(includeResponseBody: Bool) -> String {

            var parts = [String]()

            var forceIncludeResponseBody = false
            if let statusCode {
                parts.append("#\(requestID) <- \(statusCode.rawValue)")
                forceIncludeResponseBody = !statusCode.isSuccess && statusCode != .notFound
            } else {
                parts.append("#\(requestID)")
            }

            if let data {
                parts.append(data.count.formatted(.byteCount(style: .memory)))
            }

            parts.append(Date.msDurationString(from: requestTimestamp, to: timestamp))

            var responseDescription: String?

            #if DEBUG
                if forceIncludeResponseBody || includeResponseBody, let data, !data.isEmpty {
                    parts.append(data.count.formatted(.byteCount(style: .memory)))
                    if let text = String(data: data, encoding: .utf8) {
                        responseDescription = "\n----\n" + text + "\n-----"
                    }
                }
            #endif

            var description = parts.joined(separator: ", ")

            if let logContext {
                description += " | \(logContext)"
            }

            if let responseDescription {
                description.append(responseDescription)
            }

            return description
        }
    }
}

// MARK: - Internal Helpers

extension Labrador {

    func request(
        url: URL,
        method: Method,
        headers: [String: String]? = nil,
        timeout: TimeInterval? = nil,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> (Data?, HTTPURLResponse) {

        let clientRequest = ClientRequest(
            url: url,
            method: method,
            payload: .none,
            accept: .binary,
            logOptions: logging,
            headers: headers,
            timeout: timeout,
            logContext: logContext,
        )

        let result = try await dispatch(clientRequest)
        return (result.data, result.response)
    }

    func request<Output: Decodable>(
        url: URL,
        method: Method,
        data: Data?,
        outputType: Output.Type,
        headers: [String: String]? = nil,
        timeout: TimeInterval? = nil,
        userInfo: [CodingUserInfoKey: any Sendable]? = nil,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> Output {

        let payload: Payload? =
            if let data {
                Payload(
                    data: data,
                    contentType: .binary,
                    typeName: "\(Data.self)",
                    summary: data.count.formatted(.byteCount(style: .memory))
                )
            } else {
                nil
            }

        let clientRequest = ClientRequest(
            url: url,
            method: method,
            payload: payload,
            accept: .json,
            logOptions: logging,
            headers: headers,
            timeout: timeout,
            logContext: logContext,
        )

        return try await request(clientRequest, outputType: outputType, userInfo: userInfo)
    }

    func request<Input: Encodable>(
        url: URL,
        method: Method,
        input: Input,
        headers: [String: String]? = nil,
        timeout: TimeInterval?,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> (Data?, HTTPURLResponse) {

        let data = try jayson.encode(input, userInfo: nil)

        let payload = Payload(
            data: data,
            contentType: .json,
            typeName: "\(Input.self)",
            summary: ((input as? (any SummaryProviding))?.summary) ?? data.summary
        )

        let clientRequest = ClientRequest(
            url: url,
            method: method,
            payload: payload,
            accept: .binary,
            logOptions: logging,
            headers: headers,
            timeout: timeout,
            logContext: logContext,
        )

        let result = try await dispatch(clientRequest)
        return (result.data, result.response)
    }

    func request<Input: Encodable, Output: Decodable>(
        url: URL,
        method: Method,
        input: Input,
        outputType: Output.Type,
        headers: [String: String]? = nil,
        timeout: TimeInterval? = nil,
        userInfo: [CodingUserInfoKey: any Sendable]?,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> Output {

        let data = try jayson.encode(input, userInfo: userInfo)

        let payload = Payload(
            data: data,
            contentType: .json,
            typeName: "\(Input.self)",
            summary: ((input as? (any SummaryProviding))?.summary) ?? data.summary,
        )

        let clientRequest = ClientRequest(
            url: url,
            method: method,
            payload: payload,
            accept: .json,
            logOptions: logging,
            headers: headers,
            timeout: timeout,
            logContext: logContext,
        )

        return try await request(clientRequest, outputType: outputType, userInfo: userInfo)
    }

    func request<Output: Decodable>(
        _ clientRequest: ClientRequest,
        outputType: Output.Type,
        userInfo: [CodingUserInfoKey: any Sendable]?,
    ) async throws -> Output {

        let result = try await dispatch(clientRequest)

        return try jayson.decode(
            outputType,
            from: result.data,
            userInfo: userInfo,
        )
    }

    func requestWithResponse<Output: Decodable>(
        _ clientRequest: ClientRequest,
        outputType: Output.Type,
        userInfo: [CodingUserInfoKey: any Sendable]?,
    ) async throws -> Response<Output> {

        let result = try await dispatch(clientRequest)

        let value = try jayson.decode(
            outputType,
            from: result.data,
            userInfo: userInfo,
        )

        return Response(value: value, httpResponse: result.response, timing: result.timing)
    }

    func requestWithDataResponse(
        _ clientRequest: ClientRequest,
    ) async throws -> Response<Data> {

        let result = try await dispatch(clientRequest)
        return Response(value: result.data, httpResponse: result.response, timing: result.timing)
    }

    func payload(for form: MultipartForm) -> Payload {
        Payload(
            data: form.data,
            contentType: ContentType.multipartForm(MultipartForm.boundary),
            typeName: "\(MultipartForm.self)",
            summary: form.summary,
        )
    }

    func payload(for form: URLEncodedForm) -> Payload {
        Payload(
            data: form.data,
            contentType: ContentType.urlEncodedForm,
            typeName: "\(URLEncodedForm.self)",
            summary: form.summary,
        )
    }

    fileprivate final class RequestCounter {

        private var value: Int = 0
        private let queue = DispatchQueue(label: "Motley.Labrador.RequestCounter")

        func increment() -> Int {
            queue.sync {
                if value == .max - 1 {
                    value = 0
                } else {
                    value += 1
                }
                return value
            }
        }

        func get() -> Int {
            queue.sync { value }
        }
    }

    func urlRequestWithUpdatedHeaders(from request: ClientRequest) -> URLRequest {
        var urlRequest = request.urlRequest
        for (name, value) in additionalHeaders {
            if urlRequest.allHTTPHeaderFields == nil {
                urlRequest.allHTTPHeaderFields = [name: value]
            } else {
                urlRequest.allHTTPHeaderFields?[name] = value
            }
        }
        return urlRequest
    }

    @discardableResult
    func log(_ request: ClientRequest, file: String = #fileID, line: UInt = #line) -> LogOptions {
        let logOptions = request.logOptions ?? logOptions
        if logOptions.contains(.request) {
            if logOptions.contains(.requestBody),
                let summary = request.payloadSummary
            {
                timber.debug("\(request.requestSummary): \(summary)", file: file, line: line)
            } else {
                timber.debug(request.requestSummary, file: file, line: line)
            }
        }
        return logOptions
    }

}
