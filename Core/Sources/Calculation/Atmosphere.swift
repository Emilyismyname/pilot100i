import Foundation

/// ICAO standard atmosphere, troposphere only. Altitudes in feet, temperatures in °C, pressure in inHg.
public enum Atmosphere {
    static let seaLevelInHg = 29.92126
    /// T0 / lapse rate: 288.15 K / 0.0065 K/m, in feet.
    static let scaleFt = 288.15 / 0.0065 / 0.3048
    static let pressureExponent = 5.255880
    static let altitudeRange = -2_000.0...30_000.0
    static let temperatureRange = -60.0...60.0

    public static func isaTemperature(pressureAltitudeFt: Double) throws -> Double {
        try requireInRange(pressureAltitudeFt, altitudeRange, "Pressure altitude", "ft")
        return 15 - 0.0065 * 0.3048 * pressureAltitudeFt
    }

    public static func pressureAltitude(elevationFt: Double, altimeterInHg: Double) throws -> Double {
        try requireInRange(elevationFt, -1_500...20_000, "Elevation", "ft")
        try requireInRange(altimeterInHg, 25...33, "Altimeter setting", "inHg")
        return elevationFt + scaleFt * (1 - pow(altimeterInHg / seaLevelInHg, 1 / pressureExponent))
    }

    /// The 1,000 ft per inHg cockpit rule, shown only for comparison.
    public static func approximatePressureAltitude(elevationFt: Double, altimeterInHg: Double) -> Double {
        elevationFt + (29.92 - altimeterInHg) * 1_000
    }

    /// Dry air: humidity raises true density altitude slightly above this.
    public static func densityAltitude(pressureAltitudeFt: Double, oatC: Double) throws -> Double {
        try requireInRange(pressureAltitudeFt, altitudeRange, "Pressure altitude", "ft")
        try requireInRange(oatC, temperatureRange, "Outside air temperature", "°C")
        let pressureRatio = pow(1 - pressureAltitudeFt / scaleFt, pressureExponent)
        let densityRatio = pressureRatio / ((oatC + 273.15) / 288.15)
        return scaleFt * (1 - pow(densityRatio, 1 / (pressureExponent - 1)))
    }
}
