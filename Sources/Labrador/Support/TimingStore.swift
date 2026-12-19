//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

/// Holds the latest timing across the nonisolated network call closure.
final class TimingStore: @unchecked Sendable {

    private let lock = NSLock()
    private var latestTiming: Labrador.RequestTiming?

    var timing: Labrador.RequestTiming? {
        lock.withLock { latestTiming }
    }

    func set(_ timing: Labrador.RequestTiming?) {
        lock.withLock {
            latestTiming = timing
        }
    }
}
