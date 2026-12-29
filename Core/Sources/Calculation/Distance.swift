import Foundation

public struct DistanceResult: Sendable {
    public let distanceFt: Double
    public let trace: CalculationTrace

    /// The POH distance plus the pilot's own margin.
    public func withMargin(percent: Double) throws -> Double {
        try requireInRange(percent, 0...200, "Safety margin", "%")
        return distanceFt * (1 + percent / 100)
    }

    public func use(ofRunwayFt runway: Double, marginPercent: Double) throws -> RunwayUse {
        try requireInRange(runway, 1...30_000, "Runway available", "ft")
        let needed = try withMargin(percent: marginPercent)
        return RunwayUse(leftFt: runway - needed, percentUsed: needed / runway * 100)
    }
}

/// How much of the runway the distance with the pilot's margin takes. Planning, not POH data.
public struct RunwayUse: Equatable, Sendable {
    /// Negative when the runway is too short.
    public let leftFt: Double
    public let percentUsed: Double
}

public enum Distance {
    /// `isAtMost`: the graph only shows that the distance is this or shorter.
    private struct Reading {
        var ft: Double
        var isAtMost = false
        var text: String { String(format: "%.0f ft", ft) + (isAtMost ? " or less" : "") }
    }

    /// Takeoff or landing for the planned flight. `usingWind: false` gives the no-wind distance.
    public static func forFlight(
        _ dataset: AircraftDataset, _ state: AppState, _ phase: AircraftDataset.Phase, over50Ft: Bool, usingWind: Bool = true
    ) throws -> DistanceResult {
        guard let profile = state.selectedProfile else { throw PerformanceError.missingData("Select an aircraft.") }
        let flaps = phase == .landing ? dataset.distanceCharts.first { $0.phase == .landing }?.flapsDeg : state.session.takeoffFlapsDeg
        guard let flaps else { throw PerformanceError.missingData("Choose takeoff flaps.") }
        let airport = phase == .takeoff ? state.session.departure : state.session.destination
        guard let oat = airport.oatC else { throw PerformanceError.missingData("Enter temperature.") }
        let loads = try WeightAndBalance.evaluate(dataset, profile: profile, loading: state.loading(dataset))
        let result = try evaluate(
            dataset, phase, flapsDeg: flaps, over50Ft: over50Ft, pressureAltitudeFt: airport.pressureAltitudeFt(), oatC: oat,
            weightLb: (phase == .takeoff ? loads.takeoff : loads.landing).weightLb,
            headwindKt: usingWind ? airport.windComponents().headwindKt : 0)
        guard let note = airport.altimeterNote else { return result }
        var trace = result.trace
        trace.warnings.append(note)
        return DistanceResult(distanceFt: result.distanceFt, trace: trace)
    }

    /// Follows the graph's three sections. Between two printed lines the distance is shared out in proportion.
    /// Below the lowest altitude, weight or temperature, or above the strongest headwind, the real distance is shorter than at the
    /// graph's edge, so the edge is used and labelled (decisions 15 and 58). The same goes for a distance shown to be no longer than the bottom
    /// of the scale (decision 16), and for one below the lowest printed line, which shows the most it can be (decisions 52 and 58).
    /// Anything else off the graph is refused.
    public static func evaluate(
        _ dataset: AircraftDataset, _ phase: AircraftDataset.Phase, flapsDeg: Int, over50Ft: Bool,
        pressureAltitudeFt: Double, oatC: Double, weightLb: Double, headwindKt: Double
    ) throws -> DistanceResult {
        guard let chart = dataset.distanceCharts.first(where: { $0.phase == phase && $0.flapsDeg == flapsDeg && $0.over50Ft == over50Ft }) else {
            throw PerformanceError.unsupported("The POH has no \(phase.rawValue) graph for flaps \(flapsDeg)°.")
        }
        let lowestFt = chart.altitudes[0].pressureAltitudeFt, lightestLb = chart.weightsLb.last!
        var edges: [String] = []
        func edge(_ limit: Double, _ entered: Double, _ unit: String, _ name: String) -> Double {
            edges.append(String(format: "Graph stops at %.0f %@ %@. Value shown is for %.0f %@, not your %.1f %@.", limit, unit, name, limit, unit, entered, unit))
            return limit
        }
        let altitude = pressureAltitudeFt < lowestFt ? edge(lowestFt, pressureAltitudeFt, "ft", "pressure altitude") : pressureAltitudeFt
        let weight = weightLb < lightestLb ? edge(lightestLb, weightLb, "lb", "weight") : weightLb
        let headwind = headwindKt > chart.headwindMaxKt ? edge(chart.headwindMaxKt, headwindKt, "kt", "headwind") : headwindKt

        let lines = chart.altitudes.map { AircraftDataset.AltitudeLine(pressureAltitudeFt: $0.pressureAltitudeFt, oatC: $0.oatC, values: $0.ft) }
        var temperature = oatC
        // Above the graph's top altitude there is no line to find the coldest temperature on. The reading below refuses it.
        if oatC.isFinite, let line = lines.last(where: { $0.pressureAltitudeFt <= altitude }), let start = line.oatC.first {
            let next = lines.first { $0.pressureAltitudeFt >= altitude } ?? line
            // Colder than either line begins, at the same distance from the standard temperature.
            let coldest = max(start - (altitude - line.pressureAltitudeFt) / 500, next.oatC[0] - (altitude - next.pressureAltitudeFt) / 500)
            if oatC < coldest - 1e-6 {
                temperature = coldest
                edges.append(String(format: "Graph stops at %.1f °C for this altitude. Value shown is for %.1f °C, not your %.1f °C.", coldest, coldest, oatC))
            }
        }
        let atMaxWeight = try readAltitudeLines(lines, pressureAltitudeFt: altitude, oatC: temperature)
        let noWind = try adjust(chart, Reading(ft: atMaxWeight), forWeight: weight)
        var distance = try adjust(chart, noWind, forHeadwind: headwind)
        if distance.ft <= chart.minFt {
            distance = Reading(ft: chart.minFt, isAtMost: true)
            edges.append("\(Int(chart.minFt).formatted()) ft or less. The graph stops here.")
        } else if distance.isAtMost, distance.ft <= chart.maxFt {
            distance.ft.round(.up)
            edges.append("\(Int(distance.ft).formatted()) ft or less. The graph has no line for shorter distances.")
        } else if distance.ft > chart.maxFt {
            throw offChart(chart, headwind == 0 ? "weight" : "wind")
        }

        var trace = CalculationTrace(category: edges.isEmpty ? .interpolated : .graphEdge, source: chart.source)
        trace.inputs = [
            .init(label: "Pressure altitude", value: String(format: "%.0f ft", pressureAltitudeFt)),
            .init(label: "Temperature", value: String(format: "%.1f °C", oatC)),
            .init(label: "Weight", value: String(format: "%.0f lb", weightLb)),
            .init(label: headwindKt < 0 ? "Tailwind" : "Headwind", value: String(format: "%.1f kt", abs(headwindKt))),
            .init(label: "Flaps", value: "\(flapsDeg)°"),
        ]
        trace.steps = [
            .init(label: String(format: "At %.0f lb, no wind", chart.weightsLb[0]), value: String(format: "%.0f ft", atMaxWeight)),
            .init(label: String(format: "Adjusted to %.0f lb, no wind", weight), value: noWind.text),
            .init(label: String(format: "With %.1f kt %@", abs(headwind), headwind < 0 ? "tailwind" : "headwind"), value: distance.text),
        ]
        trace.assumptions = chart.conditions + [
            "Read from the printed graph by measuring a scan of the page.",
            "No safety margin: the POH distances are unfactored.",
            "The POH has no correction for slope, grass, or a wet or contaminated runway.",
            "Steady wind only. Gusts are not used.",
        ]
        trace.warnings = edges
        trace.notes = chart.note.map { [$0] } ?? []
        return DistanceResult(distanceFt: distance.ft, trace: trace)
    }

    private static func adjust(_ chart: AircraftDataset.DistanceChart, _ distance: Reading, forWeight weight: Double) throws -> Reading {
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

    private static func adjust(_ chart: AircraftDataset.DistanceChart, _ distance: Reading, forHeadwind wind: Double) throws -> Reading {
        try requireInRange(abs(wind), 0...(wind < 0 ? chart.tailwindMaxKt : chart.headwindMaxKt), wind < 0 ? "Tailwind" : "Headwind", "kt")
        if wind == 0 { return distance }
        let share = wind > 0 ? wind / chart.headwindMaxKt : -wind / chart.tailwindMaxKt
        let lines = (wind > 0 ? chart.headwindLines : chart.tailwindLines).map { (x: $0[0], y: $0[0] + ($0[1] - $0[0]) * share) }
        return try between(lines, distance, chart, "wind")
    }

    private static func between(_ lines: [(x: Double, y: Double)], _ distance: Reading, _ chart: AircraftDataset.DistanceChart, _ section: String) throws -> Reading {
        let sorted = lines.sorted { $0.x < $1.x }
        guard let first = sorted.first, let last = sorted.last, distance.ft <= last.x else { throw offChart(chart, section) }
        if distance.ft < first.x {
            // A shorter distance stays shorter, so the lowest printed line is the most it can be.
            // Less weight or a headwind (lines going down) also never makes it longer than it was. A tailwind does.
            return Reading(ft: first.y <= first.x ? min(first.y, distance.ft) : first.y, isAtMost: true)
        }
        return Reading(ft: try interpolate(distance.ft, sorted, input: "Distance", unit: "ft"), isAtMost: distance.isAtMost)
    }

    private static func offChart(_ chart: AircraftDataset.DistanceChart, _ section: String) -> PerformanceError {
        .unsupported("These conditions run off the \(section) section of the POH graph (\(chart.source.item)), so there is no published distance.")
    }
}
