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

@Suite("URL Redaction")
struct URLRedactionTests {

    // Each value has "harbor" in it, so we can check that none are left
    static let signedURLs = [
        "https://files.example.com/200?X-Amz-Credential=harbor1&X-Amz-Signature=harbor2&X-Amz-Expires=harbor3",
        "https://files.example.com/200?X-Goog-Credential=harbor1&X-Goog-Signature=harbor2&X-Goog-Date=harbor3",
        "https://files.example.com/200?sv=harbor1&se=harbor2&sr=harbor3&sp=harbor4&sig=harbor5%2B%3D",
    ]

    @Test("A signed URL loses its whole query", arguments: signedURLs)
    func signed(string: String) throws {
        let url = try #require(URL(string: string))
        #expect(url.redacted() == "https://files.example.com/200?redacted-query")
        #expect(url.logText == url.redacted())
    }

    @Test("A GET of a signed URL works", arguments: signedURLs)
    func signedGET(string: String) async throws {
        let url = try #require(URL(string: string))
        let (data, response) = try await StatusURLProtocol.makeClient().data(from: URLRequest(url: url))
        #expect(data == Data("Body for 200".utf8))
        #expect(response.url == url)
    }

    @Test(
        "An unsigned URL only loses its sensitive values",
        arguments: [
            ("https://example.com/s", "https://example.com/s"),
            ("https://example.com/s?page=2&sort=name", "https://example.com/s?page=2&sort=name"),
            ("https://example.com/s?page=2&token=harbor", "https://example.com/s?page=2&token=%3Credacted%3E"),
            // "sig" without the rest of an Azure signature
            ("https://example.com/s?page=2&sig=harbor", "https://example.com/s?page=2&sig=%3Credacted%3E"),
        ],
    )
    func unsigned(string: String, expected: String) throws {
        let url = try #require(URL(string: string))
        #expect(url.redacted() == expected)
    }
}
