/// Straight-line interpolation through points in ascending x. Throws outside the points: never extrapolates or clamps.
func interpolate(_ x: Double, _ points: [(x: Double, y: Double)], input: String, unit: String) throws -> Double {
    guard let first = points.first, let last = points.last else {
        throw PerformanceError.missingData("No published data for \(input).")
    }
    try requireInRange(x, first.x...last.x, input, unit)
    if let exact = points.first(where: { $0.x == x }) { return exact.y }
    let upper = points.firstIndex { $0.x > x }!
    let (a, b) = (points[upper - 1], points[upper])
    return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
}

/// Reads a graph between two altitude lines at the same ISA deviation, so the whole printed area is usable.
/// Refuses a temperature that either line does not reach.
func readAltitudeLines(_ lines: [AircraftDataset.AltitudeLine], pressureAltitudeFt altitude: Double, oatC: Double) throws -> Double {
    try requireInRange(altitude, lines.first!.pressureAltitudeFt...lines.last!.pressureAltitudeFt, "Pressure altitude", "ft")
    guard oatC.isFinite else { throw PerformanceError.invalid("Temperature is not a number.") }
    let below = lines.last { $0.pressureAltitudeFt <= altitude }!, above = lines.first { $0.pressureAltitudeFt >= altitude }!
    func onLine(_ line: AircraftDataset.AltitudeLine) throws -> (x: Double, y: Double) {
        // The graphs' own ISA line: 2 °C less per 1,000 ft.
        let shift = (altitude - line.pressureAltitudeFt) / 500, coldest = line.oatC.first!, warmest = line.oatC.last!
        let oat = min(max(oatC + shift, coldest), warmest)
        guard abs(oat - (oatC + shift)) < 1e-6 else { // less is rounding error
            throw PerformanceError.outOfRange(input: "Temperature at this altitude", value: oatC, min: coldest - shift, max: warmest - shift, unit: "°C")
        }
        return (line.pressureAltitudeFt, try interpolate(oat, zip(line.oatC, line.values).map { ($0, $1) }, input: "Temperature", unit: "°C"))
    }
    let low = try onLine(below)
    return try below.pressureAltitudeFt == above.pressureAltitudeFt
        ? low.y : interpolate(altitude, [low, onLine(above)], input: "Pressure altitude", unit: "ft")
}
