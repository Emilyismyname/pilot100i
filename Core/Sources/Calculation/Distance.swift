import Foundation

public struct DistanceResult: Sendable {
    public let distanceFt: Double
    public let trace: CalculationTrace

    public func withMargin(percent: Double) -> Double { distanceFt * (1 + percent / 100) }
}

public enum Distance {
    /// Takeoff or landing for the planned flight. `usingWind: false` gives the no-wind distance.
    public static func forFlight(
        _ dataset: AircraftDataset, _ state: AppState, _ phase: AircraftDataset.Phase, over50Ft: Bool, usingWind: Bool = true
    ) throws -> DistanceResult {
        guard let profile = state.selectedProfile else { throw PerformanceError.missingData("Select an aircraft.") }
        let flaps = phase == .landing ? dataset.distanceCharts.first { $0.phase == .landing }?.flapsDeg : state.session.takeoffFlapsDeg
        guard let flaps else { throw PerformanceError.missingData("Choose takeoff flaps.") }
        let airport = phase == .takeoff ? state.session.departure : state.session.destination
        guard let oat = airport.oatC else { throw PerformanceError.missingData("Enter temperature.") }
        let loads = try WeightAndBalance.evaluate(dataset, profile: profile, loading: state.session.loading())
        return try evaluate(
            dataset, phase, flapsDeg: flaps, over50Ft: over50Ft, pressureAltitudeFt: airport.pressureAltitudeFt(), oatC: oat,
            weightLb: (phase == .takeoff ? loads.takeoff : loads.landing).weightLb,
            headwindKt: usingWind ? airport.windComponents().headwindKt : 0)
    }

    /// Follows the graph's three sections. Between two printed lines the distance is shared out in proportion.
    /// Anything the graph does not cover is refused.
    public static func evaluate(
        _ dataset: AircraftDataset, _ phase: AircraftDataset.Phase, flapsDeg: Int, over50Ft: Bool,
        pressureAltitudeFt: Double, oatC: Double, weightLb: Double, headwindKt: Double
    ) throws -> DistanceResult {
        guard let chart = dataset.distanceCharts.first(where: { $0.phase == phase && $0.flapsDeg == flapsDeg && $0.over50Ft == over50Ft }) else {
            throw PerformanceError.unsupported("The POH has no \(phase.rawValue) graph for flaps \(flapsDeg)°.")
        }
        let atMaxWeight = try reference(chart, pressureAltitudeFt, oatC)
        let noWind = try adjust(chart, atMaxWeight, forWeight: weightLb)
        let distance = try adjust(chart, noWind, forHeadwind: headwindKt)
        guard (chart.minFt...chart.maxFt).contains(distance) else { throw offChart(chart, "wind") }

        var trace = CalculationTrace(category: .interpolated, source: chart.source)
        trace.inputs = [
            .init(label: "Pressure altitude", value: String(format: "%.0f ft", pressureAltitudeFt)),
            .init(label: "Temperature", value: String(format: "%.1f °C", oatC)),
            .init(label: "Weight", value: String(format: "%.0f lb", weightLb)),
            .init(label: headwindKt < 0 ? "Tailwind" : "Headwind", value: String(format: "%.1f kt", abs(headwindKt))),
            .init(label: "Flaps", value: "\(flapsDeg)°"),
        ]
        trace.steps = [
            .init(label: String(format: "At %.0f lb, no wind", chart.weightsLb[0]), value: String(format: "%.0f ft", atMaxWeight)),
            .init(label: "At this weight, no wind", value: String(format: "%.0f ft", noWind)),
            .init(label: "With wind", value: String(format: "%.0f ft", distance)),
        ]
        trace.assumptions = chart.conditions + [
            "Read from the printed graph by measuring a scan of the page.",
            "No safety margin: the POH distances are unfactored.",
            "The POH has no correction for slope, grass, or a wet or contaminated runway.",
            "Steady wind only. Gusts are not used.",
        ]
        trace.warnings = chart.note.map { [$0] } ?? []
        return DistanceResult(distanceFt: distance, trace: trace)
    }

    /// Between two altitude lines at the same ISA deviation, so the whole printed area is usable.
    private static func reference(_ chart: AircraftDataset.DistanceChart, _ altitudeFt: Double, _ oatC: Double) throws -> Double {
        let lines = chart.altitudes
        try requireInRange(altitudeFt, lines.first!.pressureAltitudeFt...lines.last!.pressureAltitudeFt, "Pressure altitude", "ft")
        guard oatC.isFinite else { throw PerformanceError.invalid("Temperature is not a number.") }
        // The graphs' own ISA line: 15 °C at sea level, 2 °C less per 1,000 ft.
        func isa(_ altitude: Double) -> Double { 15 - altitude / 500 }
        let deviation = oatC - isa(altitudeFt)
        let coldest = lines[0].oatC.first! - 15, warmest = lines[0].oatC.last! - 15
        try requireInRange(oatC, (isa(altitudeFt) + coldest)...(isa(altitudeFt) + warmest), "Temperature at this altitude", "°C")
        let below = lines.last { $0.pressureAltitudeFt <= altitudeFt }!, above = lines.first { $0.pressureAltitudeFt >= altitudeFt }!
        func onLine(_ line: AircraftDataset.DistanceChart.AltitudeLine) throws -> (x: Double, y: Double) {
            // Rounding error only: the range was checked above.
            let oat = min(max(isa(line.pressureAltitudeFt) + deviation, line.oatC.first!), line.oatC.last!)
            return (line.pressureAltitudeFt, try interpolate(oat, zip(line.oatC, line.ft).map { ($0, $1) }, input: "Temperature", unit: "°C"))
        }
        let low = try onLine(below)
        return try below.pressureAltitudeFt == above.pressureAltitudeFt
            ? low.y : interpolate(altitudeFt, [low, onLine(above)], input: "Pressure altitude", unit: "ft")
    }

    private static func adjust(_ chart: AircraftDataset.DistanceChart, _ distance: Double, forWeight weight: Double) throws -> Double {
        let weights = chart.weightsLb
        try requireInRange(weight, weights.last!...weights.first!, "Weight", "lb")
        if weight == weights[0] { return distance }
        let upper = weights.lastIndex { $0 >= weight }!
        let lower = min(upper + 1, weights.count - 1)
        let share = upper == lower ? 0 : (weights[upper] - weight) / (weights[upper] - weights[lower])
        let lines = chart.weightLines.compactMap { line -> (x: Double, y: Double)? in
            guard let start = line[0], let a = line[upper], let b = line[lower] else { return nil }
            return (start, a + (b - a) * share)
        }
        return try between(lines, distance, chart, "weight")
    }

    private static func adjust(_ chart: AircraftDataset.DistanceChart, _ distance: Double, forHeadwind wind: Double) throws -> Double {
        try requireInRange(abs(wind), 0...(wind < 0 ? chart.tailwindMaxKt : chart.headwindMaxKt), wind < 0 ? "Tailwind" : "Headwind", "kt")
        if wind == 0 { return distance }
        let share = wind > 0 ? wind / chart.headwindMaxKt : -wind / chart.tailwindMaxKt
        let lines = (wind > 0 ? chart.headwindLines : chart.tailwindLines).map { (x: $0[0], y: $0[0] + ($0[1] - $0[0]) * share) }
        return try between(lines, distance, chart, "wind")
    }

    private static func between(_ lines: [(x: Double, y: Double)], _ distance: Double, _ chart: AircraftDataset.DistanceChart, _ section: String) throws -> Double {
        let sorted = lines.sorted { $0.x < $1.x }
        guard let first = sorted.first, let last = sorted.last, (first.x...last.x).contains(distance) else { throw offChart(chart, section) }
        return try interpolate(distance, sorted, input: "Distance", unit: "ft")
    }

    private static func offChart(_ chart: AircraftDataset.DistanceChart, _ section: String) -> PerformanceError {
        .unsupported("These conditions run off the \(section) section of the POH graph (\(chart.source.item)), so there is no published distance.")
    }
}
