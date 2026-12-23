import Foundation

public struct CruiseResult: Sendable {
    public let percentPower: Int
    public let rpm, tasKt, fuelFlowGPH: Double
    public let trace: CalculationTrace
}

public enum Cruise {
    /// Reads the POH cruise tables. Rows are matched on ISA deviation, the tables' own row labels, using the
    /// tables' own ISA temperatures. A deviation must be published at both neighbouring altitudes, so
    /// conditions near the full-throttle corner of a table are rejected rather than guessed.
    public static func performance(
        _ dataset: AircraftDataset, percentPower: Int, pressureAltitudeFt: Double, oatC: Double
    ) throws -> CruiseResult {
        guard let table = dataset.cruise.first(where: { $0.percentPower == percentPower }) else {
            throw PerformanceError.unsupported("The POH has no cruise table for \(percentPower)% power.")
        }
        let byAltitude = Dictionary(grouping: table.rows, by: \.pressureAltitudeFt)
        let altitudes = byAltitude.keys.sorted()
        guard let lowest = altitudes.first, let highest = altitudes.last else {
            throw PerformanceError.missingData("The \(percentPower)% cruise table is empty.")
        }
        try requireInRange(pressureAltitudeFt, lowest...highest, "Pressure altitude", "ft")

        let tableISA = altitudes.map { alt in (x: alt, y: byAltitude[alt]![0].oatC - byAltitude[alt]![0].isaDeviationC) }
        let isa = try interpolate(pressureAltitudeFt, tableISA, input: "Pressure altitude", unit: "ft")
        let deviation = oatC - isa

        let below = altitudes.last { $0 <= pressureAltitudeFt }!
        let above = altitudes.first { $0 >= pressureAltitudeFt }!
        var rpmPoints: [(x: Double, y: Double)] = [], tasPoints: [(x: Double, y: Double)] = []
        var trace = CalculationTrace(category: .interpolated, source: table.source)
        for altitude in below == above ? [below] : [below, above] {
            let rows = byAltitude[altitude]!.sorted { $0.isaDeviationC < $1.isaDeviationC }
            let range = rows.first!.isaDeviationC...rows.last!.isaDeviationC
            guard range.contains(deviation) else {
                throw PerformanceError.outOfRange(input: "Temperature relative to ISA at \(Int(altitude)) ft", value: deviation, min: range.lowerBound, max: range.upperBound, unit: "°C")
            }
            let rpm = try interpolate(deviation, rows.map { ($0.isaDeviationC, $0.rpm) }, input: "ISA deviation", unit: "°C")
            let tas = try interpolate(deviation, rows.compactMap { r in r.tasKt.map { (r.isaDeviationC, $0) } }, input: "ISA deviation", unit: "°C")
            rpmPoints.append((altitude, rpm))
            tasPoints.append((altitude, tas))
            trace.steps.append(.init(label: "At \(Int(altitude)) ft", value: String(format: "%.1f RPM, %.2f KTAS", rpm, tas)))
        }
        let rpm = try interpolate(pressureAltitudeFt, rpmPoints, input: "Pressure altitude", unit: "ft")
        let tas = try interpolate(pressureAltitudeFt, tasPoints, input: "Pressure altitude", unit: "ft")

        trace.inputs = [
            .init(label: "Power", value: "\(percentPower)%, \(table.mixture.lowercased()) mixture"),
            .init(label: "Pressure altitude", value: String(format: "%.0f ft", pressureAltitudeFt)),
            .init(label: "Indicated OAT", value: String(format: "%.1f °C", oatC)),
        ]
        trace.steps.insert(.init(label: "ISA deviation (table ISA)", value: String(format: "%+.1f °C", deviation)), at: 0)
        trace.assumptions = [
            String(format: "Published for %.0f lb. The POH gives no weight correction.", table.weightLb),
            "No wind.",
            "Straight-line interpolation in ISA deviation, then altitude. The POH prints TAS only at the coldest and warmest row of each altitude.",
            "The Speed Power chart (Fig. 5-27) reads roughly 2 to 3 KTAS faster than these tables at ISA.",
        ]
        trace.notes = ["The POH gives two cruise speeds, 2 to 3 kt apart. The slower one is shown."]
        return CruiseResult(percentPower: percentPower, rpm: rpm, tasKt: tas, fuelFlowGPH: table.fuelFlowGPH, trace: trace)
    }
}
