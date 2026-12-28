//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

/// Where the sun is at a place and a time, using the standard NOAA equations.
///
/// It needs no network and is accurate to a fraction of a degree. There's no
/// correction for refraction, which only matters right at the horizon.
public struct SunPosition: Equatable, Sendable {

    /// Degrees above the horizon. Negative when it's below.
    public let elevationDegrees: Double

    /// Compass direction: 0 north, 90 east, 180 south, 270 west. When the sun
    /// is straight overhead it doesn't matter, so it's just 180.
    public let azimuthDegrees: Double

    /// 0 at solar noon, negative in the morning and positive in the afternoon.
    /// Degrees, -180...180.
    public let hourAngleDegrees: Double

    /// Works out the sun's position. Latitude and longitude are in degrees,
    /// north and east positive.
    public init(latitude: Double, longitude: Double, date: Date) {
        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = .gmt

        let dayOfYear = Double(utcCalendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let components = utcCalendar.dateComponents([.hour, .minute, .second], from: date)
        let hourUTC =
            Double(components.hour ?? 0)
            + Double(components.minute ?? 0) / 60.0
            + Double(components.second ?? 0) / 3600.0

        // Fraction of the year, in radians
        let gamma = 2.0 * .pi / 365.0 * (dayOfYear - 1.0 + (hourUTC - 12.0) / 24.0)

        let equationOfTimeMinutes =
            229.18
            * (0.000075
                + 0.001868 * cos(gamma)
                - 0.032077 * sin(gamma)
                - 0.014615 * cos(2 * gamma)
                - 0.040849 * sin(2 * gamma))

        let declinationRadians =
            0.006918
            - 0.399912 * cos(gamma)
            + 0.070257 * sin(gamma)
            - 0.006758 * cos(2 * gamma)
            + 0.000907 * sin(2 * gamma)
            - 0.002697 * cos(3 * gamma)
            + 0.00148 * sin(3 * gamma)

        // Solar time (not clock time) in minutes since UTC midnight. 4 minutes
        // per degree of longitude, east is positive, plus the equation of time.
        let trueSolarTimeMinutes = hourUTC * 60.0 + equationOfTimeMinutes + 4.0 * longitude

        let minutesPerDay = 1440.0
        let wrappedMinutes =
            trueSolarTimeMinutes
            - minutesPerDay * (trueSolarTimeMinutes / minutesPerDay).rounded(.down)

        let hourAngleDegrees = wrappedMinutes / 4.0 - 180.0
        self.hourAngleDegrees = hourAngleDegrees

        let latitudeRadians = latitude * .pi / 180.0
        let hourAngleRadians = hourAngleDegrees * .pi / 180.0

        let cosZenith =
            sin(latitudeRadians) * sin(declinationRadians)
            + cos(latitudeRadians) * cos(declinationRadians) * cos(hourAngleRadians)
        let clampedCosZenith = max(-1.0, min(1.0, cosZenith))
        let zenithRadians = acos(clampedCosZenith)

        self.elevationDegrees = 90.0 - zenithRadians * 180.0 / .pi

        let sinZenith = sin(zenithRadians)
        guard sinZenith > 0.0001 else {
            self.azimuthDegrees = 180.0
            return
        }

        let cosAzimuth =
            (sin(declinationRadians) - sin(latitudeRadians) * clampedCosZenith)
            / (cos(latitudeRadians) * sinZenith)
        let azimuthFromNorthDegrees = acos(max(-1.0, min(1.0, cosAzimuth))) * 180.0 / .pi

        // acos only gives the morning side, so flip it in the afternoon
        self.azimuthDegrees =
            hourAngleDegrees > 0 ? 360.0 - azimuthFromNorthDegrees : azimuthFromNorthDegrees
    }
}
