import Foundation

/// Sunrise and sunset with the U.S. National Oceanic and Atmospheric Administration's published formulas, good to about a minute at Oklahoma's latitude.
public enum Sun {
    /// For the local day that contains `date`. Nil where the sun does not rise or set that day.
    public static func times(on date: Date, latitude: Double, longitude: Double, zone: TimeZone) -> (rise: Date, set: Date)? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let noon = calendar.startOfDay(for: date).addingTimeInterval(12 * 3_600)
        guard let rise = event(near: noon, latitude, longitude, side: -1), let set = event(near: noon, latitude, longitude, side: 1) else { return nil }
        return (rise, set)
    }

    private static func event(near noon: Date, _ latitude: Double, _ longitude: Double, side: Double) -> Date? {
        var moment = noon
        // The sun moves a little during the day, so the answer is put back in twice.
        for _ in 0..<3 {
            let radians = Double.pi / 180
            let century = (moment.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545) / 36_525
            let meanLongitude = (280.46646 + century * (36_000.76983 + 0.0003032 * century)).truncatingRemainder(dividingBy: 360)
            let anomaly = 357.52911 + century * (35_999.05029 - 0.0001537 * century)
            let eccentricity = 0.016708634 - century * (0.000042037 + 0.0000001267 * century)
            let center = sin(anomaly * radians) * (1.914602 - century * (0.004817 + 0.000014 * century))
                + sin(2 * anomaly * radians) * (0.019993 - 0.000101 * century) + sin(3 * anomaly * radians) * 0.000289
            let node = (125.04 - 1_934.136 * century) * radians
            let apparent = (meanLongitude + center - 0.00569 - 0.00478 * sin(node)) * radians
            let obliquity = (23.439291 - 0.0130042 * century + 0.00256 * cos(node)) * radians
            let declination = asin(sin(obliquity) * sin(apparent))
            let y = pow(tan(obliquity / 2), 2)
            let equationOfTimeMinutes = 4 / radians * (y * sin(2 * meanLongitude * radians) - 2 * eccentricity * sin(anomaly * radians)
                + 4 * eccentricity * y * sin(anomaly * radians) * cos(2 * meanLongitude * radians)
                - y * y / 2 * sin(4 * meanLongitude * radians) - 1.25 * eccentricity * eccentricity * sin(2 * anomaly * radians))
            // 90.833° counts the sun's upper edge and the bending of light at the horizon.
            let cosine = cos(90.833 * radians) / (cos(latitude * radians) * cos(declination)) - tan(latitude * radians) * tan(declination)
            guard abs(cosine) <= 1 else { return nil }
            let solarNoonUTC = 720 - 4 * longitude - equationOfTimeMinutes // minutes after midnight UTC
            let offset = side * 4 * acos(cosine) / radians
            // The solar noon closest to local noon, whatever the UTC date is.
            let midnight = (noon.timeIntervalSince1970 / 86_400).rounded(.down) * 86_400
            var solarNoon = midnight + solarNoonUTC * 60
            solarNoon += ((noon.timeIntervalSince1970 - solarNoon) / 86_400).rounded() * 86_400
            moment = Date(timeIntervalSince1970: solarNoon + offset * 60)
        }
        return moment
    }
}
