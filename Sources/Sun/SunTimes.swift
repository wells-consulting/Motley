//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

/// Sunrise and sunset for one day at a place, worked out from ``SunPosition``.
///
/// It works for any date and needs no network. A weather service's times can be
/// a few minutes different.
public struct SunTimes: Equatable, Sendable {

    /// When the sun comes up.
    public let sunrise: Date

    /// When the sun goes down.
    public let sunset: Date

    /// Seconds of daylight.
    public var daylightDuration: TimeInterval {
        sunset.timeIntervalSince(sunrise)
    }

    /// Creates a pair from times you already have.
    public init(sunrise: Date, sunset: Date) {
        self.sunrise = sunrise
        self.sunset = sunset
    }

    /// Sunrise and sunset for the day `date` is in.
    ///
    /// `calendar` should be the place's, not `Calendar.current`. Someone
    /// traveling should still see sunrise at home. `nil` if the sun doesn't
    /// rise and set that day (polar day or night), or sets before it rises,
    /// which happens when the calendar doesn't match the place (June 20 in UTC
    /// for Tokyo).
    public init?(latitude: Double, longitude: Double, date: Date, calendar: Calendar) {
        guard
            let dayStart = calendar.date(bySettingHour: 0, minute: 0, second: 0, of: date),
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)
        else { return nil }

        let solver = Solver(latitude: latitude, longitude: longitude)

        // Only look at this day. Sunrise and sunset are always inside it, and
        // when we used to look at 48 hours we'd sometimes pair one day's
        // sunrise with the day before's sunset.
        let elevations = solver.elevations(from: dayStart, to: dayEnd)

        // The first sunrise and the first sunset, which on a normal day is the
        // answer. Only a day with neither (polar) returns nil. A day where the
        // sun just dips below the horizon around midnight still gets its almost
        // 24 hours.
        guard
            let sunrise = solver.crossings(in: elevations, isRise: true).first,
            let sunset = solver.crossings(in: elevations, isRise: false).first,
            sunset > sunrise
        else { return nil }

        self.init(sunrise: sunrise, sunset: sunset)
    }
}

extension SunTimes {

    private struct Elevation {
        let instant: Date
        let elevation: Double
    }

    private struct Solver {

        // The usual sunrise/sunset elevation (refraction plus the sun's
        // radius), the same as published sunrise tables. The plain geometric
        // horizon is about seven minutes off at each end.
        static let horizonDegrees = -0.833

        // The sun can't cross the horizon twice in half an hour, and the whole
        // day is only 49 checks
        static let coarseStep: TimeInterval = 1800  // 30 minutes

        // Twenty halvings of 30 minutes gets well under a millisecond
        static let bisectionSteps = 20

        let latitude: Double
        let longitude: Double

        func elevations(from start: Date, to end: Date) -> [Elevation] {
            var result = [Elevation]()
            var instant = start
            while instant <= end {
                result.append(Elevation(instant: instant, elevation: elevationDegrees(at: instant)))
                instant = instant.addingTimeInterval(Self.coarseStep)
            }
            return result
        }

        /// Every time in the list the sun crosses the horizon going that way.
        /// Usually once, but it can be more at high latitudes.
        func crossings(in elevations: [Elevation], isRise: Bool) -> [Date] {
            guard elevations.count > 1 else { return [] }

            var crossings = [Date]()
            for index in 1..<elevations.count {
                let before = elevations[index - 1]
                let after = elevations[index]

                let isCrossing =
                    isRise
                    ? before.elevation < Self.horizonDegrees && after.elevation >= Self.horizonDegrees
                    : before.elevation >= Self.horizonDegrees && after.elevation < Self.horizonDegrees

                guard isCrossing else { continue }

                crossings.append(bisect(from: before, to: after, isRise: isRise))
            }
            return crossings
        }

        private func bisect(from startLow: Elevation, to startHigh: Elevation, isRise: Bool) -> Date {
            var low = startLow
            var high = startHigh

            for _ in 0..<Self.bisectionSteps {
                let instant = low.instant.addingTimeInterval(high.instant.timeIntervalSince(low.instant) / 2)
                let elevation = elevationDegrees(at: instant)
                if (elevation < Self.horizonDegrees) == isRise {
                    low = Elevation(instant: instant, elevation: elevation)
                } else {
                    high = Elevation(instant: instant, elevation: elevation)
                }
            }
            return high.instant
        }

        private func elevationDegrees(at instant: Date) -> Double {
            SunPosition(latitude: latitude, longitude: longitude, date: instant).elevationDegrees
        }
    }
}
