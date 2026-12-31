//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

// MARK: - OPTIONS

public extension Labrador {

    /// Performs an OPTIONS request, returning the HTTP response.
    /// Useful for CORS preflight or discovering supported methods
    /// via the `Allow` response header.
    /// OPTIONS a URL and returns the response.
    func options(
        _ url: URL,
        headers: [String: String]? = nil,
        timeout: TimeInterval? = nil,
        logging: LogOptions? = nil,
        logContext: String? = nil,
    ) async throws -> HTTPURLResponse {

        let (_, response) = try await request(
            url: url,
            method: .options,
            headers: headers,
            timeout: timeout,
            logging: logging,
            logContext: logContext,
        )

        return response
    }
}
