//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(Security)
    import Security
#endif

/// A keychain operation that failed.
public struct KeeperError: MotleyError {

    // MARK: - Properties

    public let summary: String
    public let details: String?
    public let underlyingError: (any Error)?

    // MARK: KeychainError specific

    /// The status code returned by the Security framework, if applicable.
    public let status: Int32?

    // MARK: - Lifecycle

    // MARK: Initializer

    init(
        summary: String,
        details: String? = nil,
        underlyingError: (any Error)? = nil,
        status: Int32? = nil,
    ) {
        self.summary = summary
        self.details = details
        self.underlyingError = underlyingError
        self.status = status
    }

    // MARK: Factory Methods

    #if canImport(Security)
        private static let itemNotFoundStatus: Int32 = errSecItemNotFound
    #else
        private static let itemNotFoundStatus: Int32 = -25_300
    #endif

    static func itemNotFound(key: String) -> KeeperError {
        KeeperError(
            summary: "Item not found.",
            details: "Key: \(key).",
            status: Self.itemNotFoundStatus,
        )
    }

    static func saveFailed(key: String, status: Int32) -> KeeperError {
        KeeperError(
            summary: "Unable to save to the keychain.",
            details: "Key: \(key), OSStatus: \(status).",
            status: status,
        )
    }

    static func loadFailed(key: String, status: Int32) -> KeeperError {
        KeeperError(
            summary: "Unable to load from the keychain.",
            details: "Key: \(key), OSStatus: \(status).",
            status: status,
        )
    }

    static func deleteFailed(key: String, status: Int32) -> KeeperError {
        KeeperError(
            summary: "Unable to delete from the keychain.",
            details: "Key: \(key), OSStatus: \(status).",
            status: status,
        )
    }

    static func encodingFailed(key: String, underlyingError: any Error) -> KeeperError {
        KeeperError(
            summary: "Unable to save to the keychain.",
            details: "Key: \(key). Encoding failed.",
            underlyingError: underlyingError,
        )
    }

    static func decodingFailed(key: String, underlyingError: any Error) -> KeeperError {
        KeeperError(
            summary: "Unable to load from the keychain.",
            details: "Key: \(key). Decoding failed.",
            underlyingError: underlyingError,
        )
    }
}
