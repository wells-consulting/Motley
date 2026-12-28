//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation
@testable import Motley
import Testing

@Suite("Sunrise and sunset")
struct SunTimesTests {

    private static func calendar(_ timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        return calendar
    }

    @Test("Los Angeles on the June solstice")
    func losAngelesSolstice() throws {
        // Published: sunrise 5:42 AM, sunset 8:08 PM Pacific
        let calendar = Self.calendar("America/Los_Angeles")
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 21)))
        let times = try #require(SunTimes(latitude: 34.05, longitude: -118.24, date: day, calendar: calendar))

        let sunrise = calendar.dateComponents([.hour, .minute], from: times.sunrise)
        let sunset = calendar.dateComponents([.hour, .minute], from: times.sunset)
        let sunriseMinutes = (sunrise.hour ?? 0) * 60 + (sunrise.minute ?? 0)
        let sunsetMinutes = (sunset.hour ?? 0) * 60 + (sunset.minute ?? 0)

        #expect(abs(sunriseMinutes - (5 * 60 + 42)) <= 3)
        #expect(abs(sunsetMinutes - (20 * 60 + 8)) <= 3)
    }

    @Test("No sunrise in Tromsø at midsummer")
    func polarDay() throws {
        let calendar = Self.calendar("Europe/Oslo")
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 21)))

        #expect(SunTimes(latitude: 69.65, longitude: 18.96, date: day, calendar: calendar) == nil)
    }
}
