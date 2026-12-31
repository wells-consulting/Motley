//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Collects the metrics URLSession reports for one task attempt.
final class RequestTimingDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {

    private let lock = NSLock()
    private var latestTiming: Labrador.RequestTiming?

    var timing: Labrador.RequestTiming? {
        lock.withLock { latestTiming }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didFinishCollecting metrics: URLSessionTaskMetrics,
    ) {
        guard let timing = Labrador.RequestTiming(metrics: metrics) else { return }
        lock.withLock {
            latestTiming = timing
        }
    }
}
