//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

public extension Collection where Element: BinaryFloatingPoint {

    /// The middle value once sorted, or `nil` when the collection is empty.
    ///
    /// With an even count it's the mean of the two middle values.
    ///
    /// ```swift
    /// [3.0, 1.0, 2.0].median()       // 2.0
    /// [4.0, 1.0, 3.0, 2.0].median()  // 2.5
    /// [Double]().median() ?? 0       // 0.0
    /// ```
    func median() -> Element? {
        guard !isEmpty else { return nil }

        let sorted = sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? (sorted[middle - 1] + sorted[middle]) / 2
            : sorted[middle]
    }
}
