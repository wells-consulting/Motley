//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

final class LabradorSessionDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {

    // MARK: - Properties

    #if canImport(Security)
        private let certificateDelegate: SelfSignedCertificateDelegate?
    #endif
    private let clock = ContinuousClock()
    private let lock = NSLock()
    private var states: [Int: DownloadState] = [:]

    // MARK: - Init

    init(trustSelfSignedCertificates: Bool, certificatePin: String? = nil) {
        #if canImport(Security)
            self.certificateDelegate =
                if trustSelfSignedCertificates {
                    SelfSignedCertificateDelegate(pin: certificatePin)
                } else {
                    nil
                }
        #endif
    }

    // MARK: - Registration

    struct DownloadState {
        let continuation: AsyncStream<Labrador.FileDownloadEvent>.Continuation
        let clientRequest: Labrador.ClientRequest
        let timber: Timber
        let progressThrottleInterval: TimeInterval
        var lastReportedBytes: Int64 = 0
        var lastReportedProgress: ContinuousClock.Instant
    }

    func register(
        _ continuation: AsyncStream<Labrador.FileDownloadEvent>.Continuation,
        clientRequest: Labrador.ClientRequest,
        timber: Timber,
        progressThrottleInterval: TimeInterval,
        for taskID: Int,
    ) {
        lock.lock()
        defer { lock.unlock() }
        states[taskID] = DownloadState(
            continuation: continuation,
            clientRequest: clientRequest,
            timber: timber,
            progressThrottleInterval: progressThrottleInterval,
            lastReportedProgress: clock.now
        )
    }

    @discardableResult
    func unregister(for taskID: Int) -> AsyncStream<Labrador.FileDownloadEvent>.Continuation? {
        lock.lock()
        defer { lock.unlock() }
        return states.removeValue(forKey: taskID)?.continuation
    }

    #if canImport(Security)
        // MARK: - URLSessionDelegate (TLS)

        func urlSession(
            _ session: URLSession,
            didReceive challenge: URLAuthenticationChallenge,
        ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            handleChallenge(challenge)
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            didReceive challenge: URLAuthenticationChallenge,
        ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            handleChallenge(challenge)
        }

        private func handleChallenge(
            _ challenge: URLAuthenticationChallenge,
        ) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            guard let certificateDelegate else {
                return (.performDefaultHandling, nil)
            }
            return certificateDelegate.handleChallenge(challenge)
        }
    #endif

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWrittenThisCall: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64,
    ) {
        let taskID = downloadTask.taskIdentifier

        lock.lock()
        guard var state = states[taskID] else {
            lock.unlock()
            return
        }
        let now = clock.now
        let elapsed = Self.seconds(from: state.lastReportedProgress.duration(to: now))
        guard elapsed >= state.progressThrottleInterval else {
            lock.unlock()
            return
        }
        let lastBytes = state.lastReportedBytes
        state.lastReportedProgress = now
        state.lastReportedBytes = totalBytesWritten
        states[taskID] = state
        let continuation = state.continuation
        lock.unlock()

        let speed: Double? = elapsed > 0 ? Double(totalBytesWritten - lastBytes) / elapsed : nil
        let totalBytes: Int64? = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil
        continuation.yield(
            .progress(bytesWritten: totalBytesWritten, totalBytes: totalBytes, speed: speed)
        )
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL,
    ) {
        lock.lock()
        let state = states[downloadTask.taskIdentifier]
        lock.unlock()

        guard let state else { return }

        // The file is the server's error message here, not what we asked for
        if let response = Labrador.failedResponse(downloadTask.response) {
            let error = Labrador.statusError(
                for: state.clientRequest,
                response: response,
                data: Self.errorBody(at: location, timber: state.timber),
                timber: state.timber,
            )
            state.continuation.yield(.failed(error))
            return
        }

        let totalWritten = downloadTask.countOfBytesReceived
        let totalExpected = downloadTask.countOfBytesExpectedToReceive
        state.continuation.yield(
            .progress(
                bytesWritten: totalWritten,
                totalBytes: totalExpected > 0 ? totalExpected : nil,
                speed: nil,
            )
        )

        do {
            var stableURL = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
            let ext = location.pathExtension
            if !ext.isEmpty {
                stableURL.appendPathExtension(ext)
            }
            try FileManager.default.moveItem(at: location, to: stableURL)
            state.continuation.yield(.completed(tempFileURL: stableURL))
        } catch {
            state.continuation.yield(.failed(error))
        }
        // continuation.finish() is NOT called here; URLSession calls
        // urlSession(_:task:didCompleteWithError:) immediately after this
        // method returns, and that is where we close the stream.
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: (any Error)?,
    ) {
        let continuation = unregister(for: task.taskIdentifier)

        if let error, (error as? URLError)?.code != .cancelled {
            continuation?.yield(.failed(error))
        }
        continuation?.finish()
    }

    // MARK: - Helpers

    private static let errorBodyLimit = 64 * 1024  // 64KB

    /// The start of a failed download's body, enough for an error message.
    private static func errorBody(at location: URL, timber: Timber) -> Data {
        do {
            let file = try FileHandle(forReadingFrom: location)
            defer { timber.do("close error body") { try file.close() } }

            let data = try file.read(upToCount: errorBodyLimit) ?? Data()
            guard data.count == errorBodyLimit else { return data }

            // We may have cut a character in half, and then the body wouldn't
            // decode as text. A UTF-8 character is 4 bytes at most.
            let text = (0...3).lazy
                .map { data.dropLast($0) }
                .first { String(data: $0, encoding: .utf8) != nil }
            return text ?? data
        } catch {
            timber.error("Unable to read the error body: \(error)")
            return Data()
        }
    }

    private static func seconds(from duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds)
            / 1_000_000_000_000_000_000
    }
}
