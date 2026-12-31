//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
import Motley
import Testing

// Not @testable on purpose: these build errors the way an app's tests would,
// so they fail if the initializer stops being public.
struct LabradorErrorTests {

    private let url = URL(string: "https://example.com/graphql")!

    private func response(_ statusCode: Int) -> HTTPURLResponse? {
        HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)
    }

    @Test("LabradorError - a 504 is a transient gateway timeout")
    func gatewayTimeout() {
        let error = LabradorError(summary: "Gateway Timeout", httpURLResponse: response(504))
        #expect(error.statusCode == .gatewayTimeout)
        #expect(error.errorKind == .transient)
    }

    @Test("LabradorError - a timed-out request is transient")
    func timedOut() {
        let error = LabradorError(summary: "Timed out", underlyingError: URLError(.timedOut))
        #expect(error.statusCode == nil)
        #expect(error.errorKind == .transient)
    }

    @Test("LabradorError - a 404 is persistent")
    func notFound() {
        let error = LabradorError(summary: "Not Found", httpURLResponse: response(404))
        #expect(error.errorKind == .persistent)
    }

    @Test("LabradorError - the response body follows the details")
    func bodyFollowsDetails() {
        let error = LabradorError(summary: "Bad Request", details: "Rejected", responseBody: "{}")
        #expect(error.details == "Rejected\n{}")
        #expect(error.responseBody == "{}")
    }

    @Test("LabradorError - the localized description is the summary")
    func localizedDescription() {
        let error = LabradorError(summary: "HTTP 500", details: "Bad gateway")
        #expect(error.localizedDescription == "HTTP 500")
        #expect(error.failureReason == "Bad gateway")
    }

    @Test("LabradorError - no details means no failure reason")
    func emptyFailureReason() {
        let error = LabradorError(summary: "HTTP 500")
        #expect(error.failureReason == nil)
    }
}
