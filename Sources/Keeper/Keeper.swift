//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

#if canImport(Security)

    import Foundation
    import Security

    /// A secure key-value store backed by the system keychain.
    ///
    /// Values are encoded/decoded with ``Jayson`` and stored as
    /// `kSecClassGenericPassword` items keyed by the provided string key.
    ///
    /// On macOS the items go to the data protection keychain, not the legacy
    /// file-based one, so a Mac build finds what the iOS app running on the same
    /// Mac saved. Items a Mac build wrote before this change are in the legacy
    /// keychain and won't be found, so that app looks signed out until it saves
    /// them again.
    ///
    /// That keychain wants an app identifier, which comes from the code signature.
    /// A build signed with a team and a provisioning profile works with no access
    /// group. An unsigned build, or one signed to run locally, has no
    /// `com.apple.application-identifier` and every call fails with
    /// `errSecMissingEntitlement` (-34018). A process outside a user login session,
    /// such as a headless CI runner, gets `errSecNotAvailable` (-25291) instead
    /// because the data protection keychain isn't there at all. The round-trip
    /// test skips itself in both cases.
    public struct Keeper: Sendable, SecureStoring {

        private let service: String
        private let accessGroup: String?

        /// Creates a keychain store.
        ///
        /// - Parameters:
        ///   - service: The keychain service name. Defaults to the app's bundle identifier.
        ///   - accessGroup: An optional keychain access group for sharing between apps.
        public init(
            service: String? = nil,
            accessGroup: String? = nil,
        ) {
            self.service = service ?? Bundle.appBundleIdentifier
            self.accessGroup = accessGroup
        }

        // MARK: - Operations

        /// Whether anything is stored under `key`.
        public func exists(key: String) -> Bool {
            let query = baseQuery(for: key)
            let status = SecItemCopyMatching(query as CFDictionary, nil)
            return status == errSecSuccess
        }

        /// The value under `key`.
        ///
        /// - Throws: ``KeeperError`` when the item is missing, the keychain can't
        ///   be read, or the stored data doesn't decode.
        public func load<T: Codable>(_ type: T.Type, forKey key: String) throws -> T {

            var query = baseQuery(for: key)
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne

            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)

            guard status != errSecItemNotFound else {
                throw KeeperError.itemNotFound(key: key)
            }

            guard status == errSecSuccess, let data = result as? Data else {
                throw KeeperError.loadFailed(key: key, status: status)
            }

            do {
                return try Jayson.shared.decode(T.self, from: data)
            } catch {
                throw KeeperError.decodingFailed(key: key, underlyingError: error)
            }
        }

        /// Stores a value under `key`, replacing what's there.
        ///
        /// - Throws: ``KeeperError`` when the value can't be encoded or the
        ///   keychain refuses the write.
        public func save(_ value: some Codable, forKey key: String) throws {

            let data: Data
            do {
                data = try Jayson.shared.encode(value)
            } catch {
                throw KeeperError.encodingFailed(key: key, underlyingError: error)
            }

            // Try to update an existing item first.
            let query = baseQuery(for: key)
            let attributes: [String: Any] = [kSecValueData as String: data]

            var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)

            if status == errSecItemNotFound {
                // Item doesn't exist yet — add it.
                var addQuery = query
                addQuery[kSecValueData as String] = data
                status = SecItemAdd(addQuery as CFDictionary, nil)
            }

            guard status == errSecSuccess else {
                throw KeeperError.saveFailed(key: key, status: status)
            }
        }

        /// Removes the value under `key`.
        ///
        /// Does nothing when there's no item to remove.
        ///
        /// - Throws: ``KeeperError`` when the keychain refuses the delete.
        public func delete(key: String) throws {

            let query = baseQuery(for: key)
            let status = SecItemDelete(query as CFDictionary)

            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw KeeperError.deleteFailed(key: key, status: status)
            }
        }

        // MARK: - Query

        // So the tests can see what we ask the keychain for
        func baseQuery(for key: String) -> [String: Any] {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: key,
                // Same keychain on every platform, so a Mac build sees the items
                // the iOS or iPad app on that Mac saved. This is what iOS does
                // anyway; on macOS it keeps us off the legacy file-based keychain,
                // which also prompts when the app's signature changes.
                kSecUseDataProtectionKeychain as String: true,
            ]

            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }

            return query
        }
    }

#endif
