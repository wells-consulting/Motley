//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation
@testable import Motley
import Testing

@Suite("Collection - median")
struct CollectionMedianTests {

    @Test("An odd count picks the middle value")
    func oddCount() {
        #expect([5.0, 1.0, 3.0].median() == 3.0)
    }

    @Test("An even count averages the two middle values")
    func evenCount() {
        #expect([4.0, 1.0, 3.0, 2.0].median() == 2.5)
    }

    @Test("One value is its own median")
    func single() {
        #expect([7.5].median() == 7.5)
    }

    @Test("Empty has no median")
    func empty() {
        #expect([Double]().median() == nil)
    }

    @Test("Works on a slice and on Float")
    func otherCollections() {
        let values: [Float] = [9, 1, 2, 3, 100]
        #expect(values[1...3].median() == 2)
    }
}
