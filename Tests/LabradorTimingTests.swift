//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
@testable import Motley
import Testing

// MARK: - RequestTiming Extraction Tests

struct RequestTimingExtractionTests {

    @Test("Milliseconds rounds the interval and needs both dates")
    func milliseconds() {
        let start = Date(timeIntervalSince1970: 100)

        #expect(Labrador.RequestTiming.milliseconds(from: start, to: start.addingTimeInterval(0.1234)) == 123)
        #expect(Labrador.RequestTiming.milliseconds(from: start, to: start.addingTimeInterval(0.1236)) == 124)
        #expect(Labrador.RequestTiming.milliseconds(from: nil, to: start) == nil)
        #expect(Labrador.RequestTiming.milliseconds(from: start, to: nil) == nil)
    }
}

#if canImport(Darwin)

    // MARK: - Timing Callback Tests

    private final class TimingMockURLProtocol: URLProtocol, @unchecked Sendable {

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

    private func makeTimingMockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TimingMockURLProtocol.self]
        return URLSession(configuration: config)
    }

    private let timingMockURL = URL(string: "https://timing.test/api")!

    private final class TimingRecorder: @unchecked Sendable {

        struct Entry: Sendable {
            let context: String?
            let timing: Labrador.RequestTiming
        }

        private let lock = NSLock()
        private var entries: [Entry] = []

        func record(context: String?, timing: Labrador.RequestTiming) {
            lock.withLock {
                entries.append(Entry(context: context, timing: timing))
            }
        }

        var recorded: [Entry] {
            lock.withLock { entries }
        }
    }

    // Serialized because TimingMockURLProtocol uses shared static state.
    @Suite("Labrador Request Timing", .serialized)
    struct LabradorRequestTimingTests {

        @Test("Callback receives timing and context on success")
        func callbackOnSuccess() async throws {
            TimingMockURLProtocol.setUp(handlers: [
                { (200, Data("ok".utf8)) }
            ])

            let recorder = TimingRecorder()
            let client = Labrador(
                configuration: .init(
                    urlSession: makeTimingMockSession(),
                    onTiming: { context, timing in
                        recorder.record(context: context, timing: timing)
                    },
                )
            )

            var request = URLRequest(url: timingMockURL)
            request.httpMethod = "GET"
            let (data, response) = try await client.data(from: request, logContext: "home")

            #expect(response.statusCode == 200)
            #expect(data == Data("ok".utf8))

            let entries = recorder.recorded
            #expect(entries.count == 1)
            #expect(entries.first?.context == "home")
            #expect(entries.first?.timing.totalMilliseconds != nil)
        }

        @Test("Response overloads include timing")
        func responseOverloadIncludesTiming() async throws {
            TimingMockURLProtocol.setUp(handlers: [
                { (200, Data("\"hello\"".utf8)) }
            ])

            let client = Labrador(
                configuration: .init(urlSession: makeTimingMockSession())
            )

            let response = try await client.getWithResponse(timingMockURL, as: String.self)

            #expect(response.value == "hello")
            #expect(response.timing != nil)
            #expect(response.timing?.totalMilliseconds != nil)
        }

        @Test("Callback fires for each completed attempt including failures with metrics")
        func callbackOnRetry() async throws {
            TimingMockURLProtocol.setUp(handlers: [
                { throw URLError(.timedOut) },
                { (200, Data("ok".utf8)) },
            ])

            let recorder = TimingRecorder()
            let policy = Labrador.RetryPolicy(maxRetries: 1, backoff: .constant(0))
            let client = Labrador(
                configuration: .init(
                    urlSession: makeTimingMockSession(),
                    retryPolicy: policy,
                    onTiming: { context, timing in
                        recorder.record(context: context, timing: timing)
                    },
                )
            )

            var request = URLRequest(url: timingMockURL)
            request.httpMethod = "GET"
            let (_, response) = try await client.data(from: request)

            #expect(response.statusCode == 200)
            #expect(TimingMockURLProtocol.callCount == 2)
            #expect(recorder.recorded.count == 2)
        }
    }

#endif
