//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
#if canImport(Security)
    import Security
#endif
@testable import Motley
import Testing

// MARK: - Configuration Tests

struct LabradorConfigurationTests {

    @Test("Configuration - default values")
    func defaultConfiguration() {
        let config = Labrador.Configuration()
        #expect(config.headers.isEmpty)
        #expect(config.auth == nil)
        #expect(config.urlSession == nil)
        #expect(config.interceptors.isEmpty)
        #expect(config.retryPolicy == nil)
        #expect(config.baseURL == nil)
        #expect(config.requestTimeout == nil)
        #expect(config.resourceTimeout == nil)
        #expect(config.maxConnectionsPerHost == nil)
        #expect(config.tlsTrustPolicy == .system)
        #expect(config.tlsCertificatePin == nil)
    }

    @Test("Configuration - custom request timeout")
    func customTimeout() {
        let config = Labrador.Configuration(requestTimeout: 60.0)
        #expect(config.requestTimeout == 60.0)
    }

    @Test("Configuration - custom resource timeout")
    func customResourceTimeout() {
        let config = Labrador.Configuration(resourceTimeout: 60.0)
        #expect(config.resourceTimeout == 60.0)
    }

    @Test("Configuration - custom headers")
    func customHeaders() {
        let headers = ["X-Custom": "value", "Accept-Language": "en"]
        let config = Labrador.Configuration(headers: headers)
        #expect(config.headers == headers)
    }

    @Test("Configuration - base URL")
    func baseURL() {
        let base = URL(string: "https://api.example.com/v1")!
        let config = Labrador.Configuration(baseURL: base)
        #expect(config.baseURL == base)
    }

    @Test("Configuration - cache policy")
    func cachePolicy() {
        let config = Labrador.Configuration(cachePolicy: .ignoreCache)
        #expect(config.cachePolicy.urlRequestCachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test("Configuration - retry policy")
    func retryPolicy() {
        let policy = Labrador.RetryPolicy(maxRetries: 5)
        let config = Labrador.Configuration(retryPolicy: policy)
        #expect(config.retryPolicy?.maxRetries == 5)
    }

    @Test("Configuration - default TLS trust policy is system")
    func defaultTLSTrustPolicy() {
        let config = Labrador.Configuration()
        #expect(config.tlsTrustPolicy == .system)
    }

    @Test("Configuration - custom TLS trust policy")
    func customTLSTrustPolicy() {
        let config = Labrador.Configuration(tlsTrustPolicy: .trustSelfSigned)
        #expect(config.tlsTrustPolicy == .trustSelfSigned)
    }

    @Test("Configuration - custom TLS certificate pin")
    func customTLSCertificatePin() {
        let config = Labrador.Configuration(tlsCertificatePin: "ABCD")
        #expect(config.tlsCertificatePin == "ABCD")
    }
}

// MARK: - Header Management Tests

struct LabradorHeaderTests {

    @Test("Headers - set and get header")
    func setAndGetHeader() async {
        let client = Labrador()
        await client.setHeader("X-Test", to: "hello")
        let value = await client.header("X-Test")
        #expect(value == "hello")
    }

    @Test("Headers - remove header")
    func removeHeader() async {
        let client = Labrador()
        await client.setHeader("X-Test", to: "hello")
        await client.removeHeader("X-Test")
        let value = await client.header("X-Test")
        #expect(value == nil)
    }

    @Test("Headers - set header to nil removes it")
    func setHeaderToNilRemoves() async {
        let client = Labrador()
        await client.setHeader("X-Test", to: "hello")
        await client.setHeader("X-Test", to: nil)
        let value = await client.header("X-Test")
        #expect(value == nil)
    }

    @Test("Headers - get nonexistent header returns nil")
    func getNonexistentHeader() async {
        let client = Labrador()
        let value = await client.header("X-Does-Not-Exist")
        #expect(value == nil)
    }

    @Test("Headers - overwrite existing header")
    func overwriteHeader() async {
        let client = Labrador()
        await client.setHeader("X-Test", to: "first")
        await client.setHeader("X-Test", to: "second")
        let value = await client.header("X-Test")
        #expect(value == "second")
    }
}

// MARK: - Auth Token Tests

struct LabradorAuthTests {

    @Test("Auth - setAuth sets Bearer header")
    func setAuth() async {
        let client = Labrador()
        let token = OAuthToken(accessToken: "test-token-123", expiration: Date?.none)
        await client.setAuth(token)
        let value = await client.header("Authorization")
        #expect(value == "Bearer test-token-123")
    }

    @Test("Auth - setAuth nil removes Authorization header")
    func setAuthNil() async {
        let client = Labrador()
        let token = OAuthToken(accessToken: "test-token-123", expiration: Date?.none)
        await client.setAuth(token)
        await client.setAuth(nil)
        let value = await client.header("Authorization")
        #expect(value == nil)
    }

    @Test("Auth - setAuth with nil accessToken removes Authorization header")
    func setAuthNilAccessToken() async {
        let client = Labrador()
        await client.setHeader("Authorization", to: "Bearer old")
        let token = OAuthToken(accessToken: nil, expiration: Date?.none)
        await client.setAuth(token)
        let value = await client.header("Authorization")
        #expect(value == nil)
    }

    @Test("Auth - configuration with OAuthToken sets Authorization header on init")
    func configWithOAuthToken() async {
        let token = OAuthToken(accessToken: "init-token", expiration: Date?.none)
        let config = Labrador.Configuration(auth: token)
        let client = Labrador(configuration: config)
        let value = await client.header("Authorization")
        #expect(value == "Bearer init-token")
    }
}

// MARK: - URL Resolution Tests

struct LabradorURLResolutionTests {

    @Test("URL resolution - absolute path without baseURL")
    func absolutePathWithoutBaseURL() async throws {
        let client = Labrador()
        let url = try await client.url(for: "https://api.example.com/users")
        #expect(url.absoluteString == "https://api.example.com/users")
    }

    @Test("URL resolution - relative path with baseURL")
    func relativePathWithBaseURL() async throws {
        let config = Labrador.Configuration(baseURL: URL(string: "https://api.example.com/v1")!)
        let client = Labrador(configuration: config)
        let url = try await client.url(for: "/users")
        #expect(url.absoluteString.contains("api.example.com"))
        #expect(url.absoluteString.contains("/users"))
    }

    @Test("URL resolution - appends query items")
    func appendsQueryItems() async throws {
        let client = Labrador()
        let url = try await client.url(
            for: "https://api.example.com/search",
            queryItems: [
                URLQueryItem(name: "q", value: "swift"),
                URLQueryItem(name: "page", value: "1"),
            ]
        )
        #expect(url.absoluteString.contains("q=swift"))
        #expect(url.absoluteString.contains("page=1"))
    }

    @Test("URL resolution - empty query items are ignored")
    func emptyQueryItemsIgnored() async throws {
        let client = Labrador()
        let url = try await client.url(
            for: "https://api.example.com/users",
            queryItems: []
        )
        #expect(!url.absoluteString.contains("?"))
    }

    @Test("URL resolution - nil query items are ignored")
    func nilQueryItemsIgnored() async throws {
        let client = Labrador()
        let url = try await client.url(
            for: "https://api.example.com/users",
            queryItems: nil
        )
        #expect(!url.absoluteString.contains("?"))
    }

    @Test("URL resolution - baseURL appends path component")
    func baseURLAppendsPath() async throws {
        let config = Labrador.Configuration(baseURL: URL(string: "https://api.example.com")!)
        let client = Labrador(configuration: config)
        let url = try await client.url(for: "users/123")
        #expect(url.absoluteString.contains("users/123"))
    }

    @Test("URL resolution - query items merge with existing")
    func queryItemsMerge() async throws {
        let client = Labrador()
        let url = try await client.url(
            for: "https://api.example.com/search?existing=yes",
            queryItems: [URLQueryItem(name: "added", value: "also")]
        )
        #expect(url.absoluteString.contains("existing=yes"))
        #expect(url.absoluteString.contains("added=also"))
    }
}

// MARK: - RequestOptions Tests

struct RequestOptionsTests {

    @Test("RequestOptions - defaults")
    func defaults() {
        let options = Labrador.RequestOptions()
        #expect(options.retryPolicy == nil)
        #expect(options.interceptors.isEmpty)
        #expect(options.skipRetry == false)
    }

    @Test("RequestOptions - skipRetry")
    func skipRetry() {
        let options = Labrador.RequestOptions(skipRetry: true)
        #expect(options.skipRetry == true)
    }

    @Test("RequestOptions - custom retry policy")
    func customRetryPolicy() {
        let policy = Labrador.RetryPolicy(maxRetries: 1, backoff: .constant(0.5))
        let options = Labrador.RequestOptions(retryPolicy: policy)
        #expect(options.retryPolicy?.maxRetries == 1)
    }
}

// MARK: - RetryPolicy Unit Tests

@Suite("RetryPolicy")
struct LabradorRetryPolicyUnitTests {

    @Test("Preset .none has maxRetries 0")
    func nonePreset() {
        #expect(Labrador.RetryPolicy.none.maxRetries == 0)
    }

    @Test("Preset .standard has maxRetries 2")
    func standardPreset() {
        #expect(Labrador.RetryPolicy.standard.maxRetries == 2)
    }

    @Test("Preset .aggressive has maxRetries 4")
    func aggressivePreset() {
        #expect(Labrador.RetryPolicy.aggressive.maxRetries == 4)
    }

    @Test("Backoff.fixed returns sequential delays, clamping at last")
    func fixedBackoffDelays() {
        let backoff = Labrador.RetryPolicy.Backoff.fixed([1.0, 5.0])
        #expect(backoff.delay(for: 0) == 1.0)
        #expect(backoff.delay(for: 1) == 5.0)
        #expect(backoff.delay(for: 2) == 5.0) // last element reused
        #expect(backoff.delay(for: 99) == 5.0)
    }

    @Test("Backoff.fixed with empty array returns zero")
    func fixedBackoffEmpty() {
        let backoff = Labrador.RetryPolicy.Backoff.fixed([])
        #expect(backoff.delay(for: 0) == 0.0)
    }

    @Test("defaultRetryURLErrors includes cannotConnectToHost and cannotFindHost")
    func defaultURLErrors() {
        let errors = Labrador.RetryPolicy.defaultRetryURLErrors
        #expect(errors.contains(.cannotConnectToHost))
        #expect(errors.contains(.cannotFindHost))
        #expect(errors.contains(.timedOut))
        #expect(errors.contains(.networkConnectionLost))
        #expect(errors.contains(.notConnectedToInternet))
    }
}

// MARK: - Retry Integration Tests

/// URLProtocol that serves a pre-configured sequence of responses.
/// Uses a lock for thread safety since URLSession calls it off the main thread.
private final class MockURLProtocol: URLProtocol, @unchecked Sendable {

    typealias Handler = () throws -> (statusCode: Int, data: Data)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var _handlers: [Handler] = []
    nonisolated(unsafe) private static var _callCount: Int = 0

    static var callCount: Int { lock.withLock { _callCount } }

    static func setUp(handlers: [Handler]) {
        lock.withLock {
            _handlers = handlers
            _callCount = 0
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let handler: Handler? = Self.lock.withLock {
            let i = Self._callCount
            Self._callCount += 1
            return i < Self._handlers.count ? Self._handlers[i] : nil
        }

        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }

        do {
            let (statusCode, data) = try handler()
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: nil,
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func makeMockSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [MockURLProtocol.self]
    return URLSession(configuration: config)
}

private let mockURL = URL(string: "https://test.myapi.internal/api")!

// Serialized because MockURLProtocol uses shared static state.
@Suite("Labrador Retry Behavior", .serialized)
struct LabradorRetryTests {

    @Test("Standard policy retries on transient URLError and eventually succeeds")
    func retriesOnTransientErrorAndSucceeds() async throws {
        MockURLProtocol.setUp(handlers: [
            { throw URLError(.timedOut) },        // attempt 1: fail
            { throw URLError(.timedOut) },        // attempt 2: fail
            { (200, Data("ok".utf8)) },           // attempt 3: succeed
        ])

        let policy = Labrador.RetryPolicy(maxRetries: 2, backoff: .constant(0))
        let client = Labrador(configuration: .init(urlSession: makeMockSession(), retryPolicy: policy))

        var urlRequest = URLRequest(url: mockURL)
        urlRequest.httpMethod = "GET"
        let (_, response) = try await client.data(from: urlRequest)

        #expect(response.statusCode == 200)
        #expect(MockURLProtocol.callCount == 3)
    }

    @Test("No retry policy does not retry on failure")
    func noRetryPolicyDoesNotRetry() async throws {
        MockURLProtocol.setUp(handlers: [
            { throw URLError(.timedOut) },
            { (200, Data("ok".utf8)) },
        ])

        let client = Labrador(configuration: .init(urlSession: makeMockSession(), retryPolicy: nil))

        var urlRequest = URLRequest(url: mockURL)
        urlRequest.httpMethod = "GET"

        await #expect(throws: (any Error).self) {
            try await client.data(from: urlRequest)
        }
        #expect(MockURLProtocol.callCount == 1)
    }

    @Test("Retries on retryable HTTP status code")
    func retriesOnRetryableStatusCode() async throws {
        MockURLProtocol.setUp(handlers: [
            { (503, Data()) },                    // attempt 1: Service Unavailable
            { (200, Data("ok".utf8)) },           // attempt 2: succeed
        ])

        let policy = Labrador.RetryPolicy(maxRetries: 1, backoff: .constant(0))
        let client = Labrador(configuration: .init(urlSession: makeMockSession(), retryPolicy: policy))

        var urlRequest = URLRequest(url: mockURL)
        urlRequest.httpMethod = "GET"
        let (_, response) = try await client.data(from: urlRequest)

        #expect(response.statusCode == 200)
        #expect(MockURLProtocol.callCount == 2)
    }

    @Test("Retries exhausted throws error")
    func retriesExhaustedThrowsError() async throws {
        MockURLProtocol.setUp(handlers: [
            { throw URLError(.timedOut) },
            { throw URLError(.timedOut) },
            { throw URLError(.timedOut) },
        ])

        let policy = Labrador.RetryPolicy(maxRetries: 2, backoff: .constant(0))
        let client = Labrador(configuration: .init(urlSession: makeMockSession(), retryPolicy: policy))

        var urlRequest = URLRequest(url: mockURL)
        urlRequest.httpMethod = "GET"

        await #expect(throws: (any Error).self) {
            try await client.data(from: urlRequest)
        }
        #expect(MockURLProtocol.callCount == 3)
    }

    @Test("skipRetry option bypasses client retry policy")
    func skipRetryBypassesPolicy() async throws {
        MockURLProtocol.setUp(handlers: [
            { throw URLError(.timedOut) },
            { (200, Data("ok".utf8)) },
        ])

        let policy = Labrador.RetryPolicy(maxRetries: 2, backoff: .constant(0))
        let client = Labrador(configuration: .init(urlSession: makeMockSession(), retryPolicy: policy))

        var urlRequest = URLRequest(url: mockURL)
        urlRequest.httpMethod = "GET"

        await #expect(throws: (any Error).self) {
            try await client.data(from: urlRequest, options: .init(skipRetry: true))
        }
        #expect(MockURLProtocol.callCount == 1)
    }
}

// MARK: - Retry Header Tests

@Suite("Labrador Retry Headers")
struct LabradorRetryHeaderTests {

    private static func response(_ headers: [String: String]) -> HTTPURLResponse {
        HTTPURLResponse(
            url: URL(string: "https://example.com/status")!,
            statusCode: 429,
            httpVersion: "HTTP/1.1",
            headerFields: headers,
        )!
    }

    @Test("Retry-After is read in seconds")
    func retryAfterSeconds() {
        #expect(Labrador.headerRetryDelay(from: Self.response(["Retry-After": "5"])) == 5)
    }

    @Test("RateLimit-Reset is read when Retry-After is missing")
    func rateLimitResetSeconds() {
        #expect(Labrador.headerRetryDelay(from: Self.response(["RateLimit-Reset": "2"])) == 2)
    }

    @Test("Retry-After wins over RateLimit-Reset")
    func retryAfterWins() {
        let response = Self.response(["Retry-After": "4", "RateLimit-Reset": "9"])

        #expect(Labrador.headerRetryDelay(from: response) == 4)
    }

    @Test("A hint over a minute is capped")
    func longHintIsCapped() {
        #expect(Labrador.headerRetryDelay(from: Self.response(["Retry-After": "3600"])) == 60)
    }

    @Test("A negative hint means now")
    func negativeHintIsZero() {
        #expect(Labrador.headerRetryDelay(from: Self.response(["Retry-After": "-5"])) == 0)
    }

    @Test("No hint falls back to the policy")
    func noHeaderIsNil() {
        #expect(Labrador.headerRetryDelay(from: Self.response([:])) == nil)
        #expect(Labrador.headerRetryDelay(from: Self.response(["Retry-After": "later"])) == nil)
    }

    @Test("An HTTP date falls back to the policy")
    func httpDateIsNotParsed() {
        let response = Self.response(["Retry-After": "Wed, 21 Oct 2015 07:28:00 GMT"])

        #expect(Labrador.headerRetryDelay(from: response) == nil)
    }

    @Test("The default codes include 500")
    func serverErrorIsRetryable() {
        #expect(Labrador.RetryPolicy.defaultRetryCodes.contains(500))
        #expect(Labrador.RetryPolicy.aggressive.retryCodes.contains(500))
    }
}

#if canImport(Security)

    // MARK: - Certificate Pinning Tests

    @Suite("SelfSignedCertificateDelegate pinning")
    struct SelfSignedCertificatePinningTests {

    // The fixture's SHA-256, from openssl
    private static let fixtureSHA256 =
        "f6bf90e45e7931c9b68e168fcd03fb3b229658fab5a8cf8c6a9a0184dadde167"
    private static let fixtureSHA256WithColons =
        "F6:BF:90:E4:5E:79:31:C9:B6:8E:16:8F:CD:03:FB:3B:22:96:58:FA:B5:A8:CF:8C:6A:9A:01:84:DA:DD:E1:67"

    @Test("Matching pin accepts the certificate")
    func matchingPinAccepts() throws {
        let delegate = SelfSignedCertificateDelegate(pin: Self.fixtureSHA256)
        let (disposition, credential) = delegate.handleChallenge(
            Self.challenge(trust: try Fixture.trust())
        )

        #expect(disposition == .useCredential)
        #expect(credential != nil)
    }

    @Test("Matching pin ignores case and colons")
    func matchingPinIgnoresCaseAndColons() throws {
        let delegate = SelfSignedCertificateDelegate(pin: Self.fixtureSHA256WithColons)
        let (disposition, _) = delegate.handleChallenge(
            Self.challenge(trust: try Fixture.trust())
        )

        #expect(disposition == .useCredential)
    }

    @Test("Wrong pin leaves the certificate to the system")
    func wrongPinDefersToSystem() throws {
        let wrongPin = String(repeating: "0", count: 64)
        let delegate = SelfSignedCertificateDelegate(pin: wrongPin)
        let (disposition, credential) = delegate.handleChallenge(
            Self.challenge(trust: try Fixture.trust())
        )

        #expect(disposition == .performDefaultHandling)
        #expect(credential == nil)
    }

    @Test("No pin accepts any certificate")
    func noPinAccepts() throws {
        let delegate = SelfSignedCertificateDelegate()
        let (disposition, credential) = delegate.handleChallenge(
            Self.challenge(trust: try Fixture.trust())
        )

        #expect(disposition == .useCredential)
        #expect(credential != nil)
    }

    @Test("A non-server-trust challenge uses default handling")
    func nonServerTrustUsesDefaultHandling() throws {
        let delegate = SelfSignedCertificateDelegate(pin: Self.fixtureSHA256)
        let (disposition, credential) = delegate.handleChallenge(
            Self.challenge(
                method: NSURLAuthenticationMethodHTTPBasic,
                trust: try Fixture.trust(),
            )
        )

        #expect(disposition == .performDefaultHandling)
        #expect(credential == nil)
    }

    @Test("The session delegate applies the pin")
    func sessionDelegateAppliesPin() async throws {
        let trust = try Fixture.trust()
        let session = URLSession.shared
        let task = session.dataTask(with: URL(string: "https://example.com")!)

        let matching = LabradorSessionDelegate(
            trustSelfSignedCertificates: true,
            certificatePin: Self.fixtureSHA256,
        )
        let wrong = LabradorSessionDelegate(
            trustSelfSignedCertificates: true,
            certificatePin: String(repeating: "0", count: 64),
        )
        let system = LabradorSessionDelegate(
            trustSelfSignedCertificates: false,
            certificatePin: Self.fixtureSHA256,
        )

        let (matchingDisposition, _) = await matching.urlSession(
            session,
            task: task,
            didReceive: Self.challenge(trust: trust),
        )
        let (wrongDisposition, _) = await wrong.urlSession(
            session,
            task: task,
            didReceive: Self.challenge(trust: trust),
        )
        let (systemDisposition, _) = await system.urlSession(
            session,
            task: task,
            didReceive: Self.challenge(trust: trust),
        )

        #expect(matchingDisposition == .useCredential)
        #expect(wrongDisposition == .performDefaultHandling)
        #expect(systemDisposition == .performDefaultHandling)
    }

    // MARK: - Helpers

    private static func challenge(
        method: String = NSURLAuthenticationMethodServerTrust,
        trust: SecTrust,
    ) -> URLAuthenticationChallenge {
        URLAuthenticationChallenge(
            protectionSpace: TestProtectionSpace(method: method, trust: trust),
            proposedCredential: nil,
            previousFailureCount: 0,
            failureResponse: nil,
            error: nil,
            sender: TestChallengeSender(),
        )
    }
}

private enum Fixture {

    static func trust() throws -> SecTrust {
        let data = try certificateData()
        guard let certificate = SecCertificateCreateWithData(nil, data as CFData) else {
            throw FixtureError.invalidCertificate
        }

        var trust: SecTrust?
        let status = SecTrustCreateWithCertificates(
            certificate,
            SecPolicyCreateBasicX509(),
            &trust,
        )
        guard status == errSecSuccess, let trust else {
            throw FixtureError.invalidTrust
        }
        return trust
    }

    private static func certificateData() throws -> Data {
        guard
            let url = Bundle.module.url(
                forResource: "motley-test-certificate",
                withExtension: "der",
                subdirectory: "Fixtures",
            )
        else {
            throw FixtureError.missingFile
        }
        return try Data(contentsOf: url)
    }
}

private enum FixtureError: Error {
    case missingFile
    case invalidCertificate
    case invalidTrust
}

private final class TestProtectionSpace: URLProtectionSpace, @unchecked Sendable {

    private let trust: SecTrust?

    override var serverTrust: SecTrust? { trust }

    init(method: String, trust: SecTrust?) {
        self.trust = trust
        super.init(
            host: "example.com",
            port: 443,
            protocol: "https",
            realm: "test",
            authenticationMethod: method,
        )
    }

    required init?(coder: NSCoder) {
        // Not used in tests
        return nil
    }
}

private final class TestChallengeSender: NSObject, URLAuthenticationChallengeSender,
    @unchecked Sendable
{
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}
    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}
        func cancel(_ challenge: URLAuthenticationChallenge) {}
    }

#endif
