//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation
@testable import Motley
import Testing

@Suite("Sun azimuth")
struct SunPositionTests {

    private static func date(month: Int, day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar.date(
            from: DateComponents(year: 2026, month: month, day: day, hour: hour)
        )!
    }

    @Test("The sun rises in the east and sets in the west")
    func eastThenWest() {
        // Los Angeles in June. 14:00 UTC is 7 AM there, 02:00 UTC is 7 PM
        let morning = SunPosition(
            latitude: 34,
            longitude: -118,
            date: Self.date(month: 6, day: 21, hour: 14)
        )
        let evening = SunPosition(
            latitude: 34,
            longitude: -118,
            date: Self.date(month: 6, day: 22, hour: 2)
        )

        #expect((45...110).contains(morning.azimuthDegrees))
        #expect((250...315).contains(evening.azimuthDegrees))
        #expect(morning.hourAngleDegrees < 0)
        #expect(evening.hourAngleDegrees > 0)
    }

    @Test("At noon in the north the sun is due south")
    func southAtNoon() {
        // Solar noon in Los Angeles in December is about 19:50 UTC
        let noon = SunPosition(
            latitude: 34,
            longitude: -118,
            date: Self.date(month: 12, day: 21, hour: 20)
        )

        #expect(abs(noon.azimuthDegrees - 180) < 10)
        #expect(noon.elevationDegrees > 30)
    }
}
