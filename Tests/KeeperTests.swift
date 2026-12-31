//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation
@testable import Motley
import Testing

// MARK: - KeeperError

@Suite("KeeperError")
struct KeeperErrorTests {

    @Test("itemNotFound has correct summary")
    func itemNotFound() {
        let error = KeeperError.itemNotFound(key: "myKey")
        #expect(error.summary == "Item not found.")
        #expect(error.details?.contains("myKey") == true)
        #expect(error.status == -25300)
    }

    @Test("saveFailed includes key and OSStatus in details")
    func saveFailed() {
        let error = KeeperError.saveFailed(key: "token", status: -25299)
        #expect(error.details?.contains("token") == true)
        #expect(error.details?.contains("-25299") == true)
        #expect(error.status == -25299)
    }

    @Test("loadFailed includes key and OSStatus in details")
    func loadFailed() {
        let error = KeeperError.loadFailed(key: "secret", status: -25300)
        #expect(error.details?.contains("secret") == true)
        #expect(error.details?.contains("-25300") == true)
        #expect(error.status == -25300)
    }

    @Test("deleteFailed includes key and OSStatus in details")
    func deleteFailed() {
        let error = KeeperError.deleteFailed(key: "old", status: -25244)
        #expect(error.details?.contains("old") == true)
        #expect(error.details?.contains("-25244") == true)
        #expect(error.status == -25244)
    }

    @Test("encodingFailed wraps underlying error")
    func encodingFailed() {
        struct TestError: Error {}
        let error = KeeperError.encodingFailed(key: "data", underlyingError: TestError())
        #expect(error.underlyingError is TestError)
        #expect(error.details?.contains("data") == true)
    }

    @Test("decodingFailed wraps underlying error")
    func decodingFailed() {
        struct TestError: Error {}
        let error = KeeperError.decodingFailed(key: "data", underlyingError: TestError())
        #expect(error.underlyingError is TestError)
        #expect(error.details?.contains("data") == true)
    }
}

// MARK: - Keeper

#if canImport(Security)

    @Suite("Keeper")
    struct KeeperTests {

        private let service = "com.wellsconsulting.motley.tests"

        @Test("Queries ask for the data protection keychain")
        func query() {
            let query = Keeper(service: service).baseQuery(for: "token")

            #expect(query[kSecUseDataProtectionKeychain as String] as? Bool == true)
            #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
            #expect(query[kSecAttrService as String] as? String == service)
            #expect(query[kSecAttrAccount as String] as? String == "token")
        }

        @Test("Saves and loads a value through the keychain")
        func roundTrip() throws {
            let keeper = Keeper(service: service)
            let key = "roundTrip.\(UUID().uuidString)"

            do {
                try keeper.save("harbor", forKey: key)
            } catch let error as KeeperError {
                if error.status == errSecMissingEntitlement || error.status == errSecNotAvailable {
                    // A signed app has a keychain entitlement. A headless runner
                    // has no data protection keychain at all.
                    try Test.cancel("Keychain unavailable in this runner (OSStatus \(error.status)).")
                }
                throw error
            }

            defer { cleanup(key: key, with: keeper) }

            #expect(keeper.exists(key: key))
            #expect(try keeper.load(String.self, forKey: key) == "harbor")
        }

        private func cleanup(key: String, with keeper: Keeper) {
            do {
                try keeper.delete(key: key)
            } catch {
                // Leaving a test item behind doesn't change what the test proved
                Issue.record("Unable to remove test item: \(error)")
            }
        }
    }

    // MARK: - SelfSignedCertificateDelegate

    @Suite("SelfSignedCertificateDelegate")
    struct SelfSignedCertificateDelegateTests {

        @Test("Conforms to URLSessionDelegate and URLSessionTaskDelegate")
        func conformance() {
            // Protocol conformance is verified at compile time by the typed bindings.
            let _: any URLSessionDelegate = SelfSignedCertificateDelegate()
            let _: any URLSessionTaskDelegate = SelfSignedCertificateDelegate()
        }
    }

#endif
