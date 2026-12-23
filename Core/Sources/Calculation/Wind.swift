import Foundation

public enum DirectionReference: String, Codable, CaseIterable, Sendable {
    case magnetic, trueNorth
}

public struct WindComponents: Equatable, Sendable {
    /// Positive is headwind, negative is tailwind.
    public let headwindKt: Double
    /// Positive is from the right, negative from the left.
    public let crosswindKt: Double
}

public enum Wind {
    /// METAR winds are true and runway headings magnetic, so mixing them needs `variationEastDeg` (west is negative).
    public static func components(
        runwayMagneticDeg: Double, windFromDeg: Double, windReference: DirectionReference,
        variationEastDeg: Double?, speedKt: Double
    ) throws -> WindComponents {
        try requireInRange(runwayMagneticDeg, 0...360, "Runway heading", "°")
        try requireInRange(windFromDeg, 0...360, "Wind direction", "°")
        try requireInRange(speedKt, 0...150, "Wind speed", "kt")
        var windMagnetic = windFromDeg
        if windReference == .trueNorth {
            guard let variationEastDeg else {
                throw PerformanceError.missingData("True wind needs magnetic variation before comparing it with a magnetic runway heading.")
            }
            try requireInRange(variationEastDeg, -180...180, "Magnetic variation", "°")
            windMagnetic -= variationEastDeg
        }
        let angle = (windMagnetic - runwayMagneticDeg) * .pi / 180
        return WindComponents(headwindKt: speedKt * cos(angle), crosswindKt: speedKt * sin(angle))
    }
}
