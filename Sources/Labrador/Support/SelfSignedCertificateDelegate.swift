//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

#if canImport(Security)

    import CryptoKit
    import Foundation

    #if canImport(FoundationNetworking)
        import FoundationNetworking
    #endif
    import Security

    /// A URLSession delegate that accepts self-signed TLS certificates.
    ///
    /// When a server presents a certificate that fails the default trust
    /// evaluation (e.g. self-signed or bound to an IP address), this delegate
    /// creates a credential from the server's certificate and allows the
    /// connection to proceed.
    ///
    /// Pass a pin to accept only one self-signed certificate. The pin is the
    /// SHA-256 of the leaf certificate's DER, as hex; colons and case are ignored.
    /// A different certificate goes to the system's own check, so one the device
    /// trusts still works and any other fails as untrusted. Without a pin any
    /// certificate from the host is accepted.
    ///
    /// Use this only for servers the user has explicitly opted into trusting.
    ///
    /// ## Usage
    ///
    /// ```swift
    /// let delegate = SelfSignedCertificateDelegate(pin: "f6:bf:90:e4:…")
    /// let session = URLSession(
    ///     configuration: .default,
    ///     delegate: delegate,
    ///     delegateQueue: nil,
    /// )
    /// ```
    public final class SelfSignedCertificateDelegate: NSObject, URLSessionDelegate,
        URLSessionTaskDelegate,
        Sendable
    {

        private let pin: String?

        /// Creates the delegate.
        /// - Parameter pin: The SHA-256 of the leaf certificate's DER, as hex.
        ///   Colons and case don't matter. Leave it `nil` to accept any certificate.
        public init(pin: String? = nil) {
            self.pin = pin
            super.init()
        }

        // MARK: - URLSessionDelegate

        // Session-level challenge (called for connection-level TLS handshakes)
        public func urlSession(
            _ session: URLSession,
            didReceive challenge: URLAuthenticationChallenge,
        ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            handleChallenge(challenge)
        }

        // MARK: - URLSessionTaskDelegate

        // Task-level challenge (called when URLSession.data(for:) triggers TLS)
        public func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            didReceive challenge: URLAuthenticationChallenge,
        ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            handleChallenge(challenge)
        }

        // MARK: - Challenge Handling

        /// Accepts a server trust challenge by creating a credential from the
        /// server's certificate. When a pin is set and the leaf doesn't match, the
        /// system decides. Returns `.performDefaultHandling` for any challenge
        /// that isn't server-trust based.
        public func handleChallenge(
            _ challenge: URLAuthenticationChallenge,
        ) -> (URLSession.AuthChallengeDisposition, URLCredential?) {

            guard
                challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
                let serverTrust = challenge.protectionSpace.serverTrust
            else {
                return (.performDefaultHandling, nil)
            }

            // A certificate that renews on a schedule, like Let's Encrypt or a
            // private CA, won't match the pin for long. If the system trusts the
            // new one, that's fine. If not, the request fails as untrusted, which
            // an app can explain, instead of as cancelled, which it can't.
            if let pin, !Self.matches(pin: pin, serverTrust: serverTrust) {
                return (.performDefaultHandling, nil)
            }

            return (.useCredential, URLCredential(trust: serverTrust))
        }
    }

    // MARK: - Certificate Pin

    extension SelfSignedCertificateDelegate {

        private static let hexDigits = Array("0123456789abcdef")

        private static func matches(pin: String, serverTrust: SecTrust) -> Bool {
            guard
                let chain = SecTrustCopyCertificateChain(serverTrust) as? [SecCertificate],
                let leaf = chain.first
            else {
                return false
            }
            let digest = SHA256.hash(data: SecCertificateCopyData(leaf) as Data)
            let hash = digest.reduce(into: "") { hex, byte in
                hex.append(hexDigits[Int(byte >> 4)])
                hex.append(hexDigits[Int(byte & 0x0F)])
            }
            return hash == normalized(pin)
        }

        private static func normalized(_ pin: String) -> String {
            pin.replacingOccurrences(of: ":", with: "").lowercased()
        }
    }

#endif
