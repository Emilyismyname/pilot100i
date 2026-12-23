import Foundation

public struct TravelResult: Sendable {
    public let minutes, fuelGal, distanceNm: Double
    /// Between the pressure altitudes of the airport and cruise.
    public let heightFt: Double
    public let trace: CalculationTrace

    /// Average over the whole climb or descent without wind. Worked out by this app, not a POH figure.
    public var gradientFtPerNm: Double { heightFt / distanceNm }
}

public struct RateOfClimb: Sendable {
    public let ftPerMin: Double
    public let trace: CalculationTrace
}

/// Climb and descent: POH Figs. 5-15, 5-17 and 5-37.
public enum Travel {
    public struct Point: Sendable {
        public let pressureAltitudeFt, oatC: Double

        public init(pressureAltitudeFt: Double, oatC: Double) {
            self.pressureAltitudeFt = pressureAltitudeFt
            self.oatC = oatC
        }

        var text: String { String(format: "%.0f ft, %.1f °C", pressureAltitudeFt, oatC) }
    }

    /// The departure for a climb, the destination for a descent.
    public static func airport(_ state: AppState, _ phase: AircraftDataset.TravelPhase) throws -> Point {
        let airport = phase == .climb ? state.session.departure : state.session.destination
        guard let oat = airport.oatC else { throw PerformanceError.missingData("Enter temperature.") }
        return Point(pressureAltitudeFt: try airport.pressureAltitudeFt(), oatC: oat)
    }

    public static func cruise(_ state: AppState) throws -> Point {
        guard let altitude = state.session.cruiseAltitudeFt, let oat = state.session.cruiseOATC else {
            throw PerformanceError.missingData("Enter cruise altitude and temperature.")
        }
        return Point(pressureAltitudeFt: altitude, oatC: oat)
    }

    /// The POH method: read the graph at both altitudes and subtract. The graph's start, taxi and takeoff fuel is in both
    /// readings, so it drops out and is not counted again beside the taxi fuel in weight and balance.
    public static func evaluate(_ dataset: AircraftDataset, _ phase: AircraftDataset.TravelPhase, airport: Point, cruise: Point) throws -> TravelResult {
        guard let chart = dataset.travelCharts.first(where: { $0.phase == phase }) else {
            throw PerformanceError.unsupported("The POH has no \(phase.rawValue) graph.")
        }
        func read(_ point: Point) throws -> (minutes: Double, fuelGal: Double, distanceNm: Double) {
            let at = try readAltitudeLines(chart.altitudes, pressureAltitudeFt: point.pressureAltitudeFt, oatC: point.oatC)
            guard at <= chart.scale.last! else {
                throw PerformanceError.unsupported("\(point.text) runs off the curves of the POH graph (\(chart.source.item)), so there is no published value.")
            }
            func on(_ curve: [Double]) throws -> Double { try interpolate(at, zip(chart.scale, curve).map { ($0, $1) }, input: "Graph scale", unit: "") }
            return (try on(chart.minutes), try on(chart.fuelGal), try on(chart.distanceNm))
        }
        let low = try read(airport), high = try read(cruise)
        let minutes = high.minutes - low.minutes, fuel = high.fuelGal - low.fuelGal, distance = high.distanceNm - low.distanceNm
        guard cruise.pressureAltitudeFt > airport.pressureAltitudeFt, minutes > 0, fuel > 0, distance > 0 else {
            throw PerformanceError.invalid("Cruise altitude is not above the \(phase == .climb ? "departure" : "destination").")
        }

        func text(_ minutes: Double, _ fuel: Double, _ distance: Double) -> String { String(format: "%.1f min, %.2f gal, %.1f nm", minutes, fuel, distance) }
        var trace = CalculationTrace(category: .interpolated, source: chart.source)
        trace.inputs = [.init(label: "Airport", value: airport.text), .init(label: "Cruise", value: cruise.text)]
        trace.steps = [
            .init(label: "Reading at cruise altitude", value: text(high.minutes, high.fuelGal, high.distanceNm)),
            .init(label: "Reading at the airport", value: text(low.minutes, low.fuelGal, low.distanceNm)),
            .init(label: "Difference", value: text(minutes, fuel, distance)),
        ]
        trace.assumptions = chart.conditions + ["No wind."] + common
            + (phase == .climb ? ["Start, taxi and takeoff fuel is not included. The graph has it in both readings, so it drops out."] : [])
        return TravelResult(minutes: minutes, fuelGal: fuel, distanceNm: distance, heightFt: cruise.pressureAltitudeFt - airport.pressureAltitudeFt, trace: trace)
    }

    public static func rateOfClimb(_ dataset: AircraftDataset, at point: Point) throws -> RateOfClimb {
        let chart = dataset.climbRate
        let rate = try readAltitudeLines(chart.altitudes, pressureAltitudeFt: point.pressureAltitudeFt, oatC: point.oatC)
        var trace = CalculationTrace(category: .interpolated, source: chart.source)
        trace.inputs = [.init(label: "Conditions", value: point.text)]
        trace.steps = [.init(label: "Rate of climb", value: String(format: "%.0f ft/min", rate))]
        trace.assumptions = chart.conditions + common
        return RateOfClimb(ftPerMin: rate, trace: trace)
    }

    private static let common = ["Read from the printed graph by measuring a scan of the page.", "The POH gives no weight correction."]
}
