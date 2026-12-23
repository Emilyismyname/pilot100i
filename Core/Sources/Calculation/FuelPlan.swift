import Foundation

public struct FuelPlanResult: Sendable {
    public struct Leg: Hashable, Sendable {
        public let name: String
        public let minutes, fuelGal, distanceNm: Double
    }
    /// Climb, cruise and descent, over the ground.
    public let legs: [Leg]
    public let groundspeedKt, minutes: Double
    /// Climb, cruise and descent, without taxi or reserve.
    public let tripGal: Double
    /// Taxi, trip and reserve.
    public let requiredGal: Double
    public let reserveGal: Double
    /// Negative when there is not enough fuel for the trip.
    public let landingGal: Double
    /// Negative when landing would use part of the reserve.
    public var aboveReserveGal: Double { landingGal - reserveGal }
    /// With the fuel on board and the reserve kept. Nil when the fuel does not even cover climb, descent and reserve.
    public let endurance: (minutes: Double, rangeNm: Double)?
    public let trace: CalculationTrace
}

/// Adds up the POH figures for one flight. The sum, the wind and the reserve are planning, not POH data.
public enum FuelPlan {
    public static func forFlight(_ dataset: AircraftDataset, _ state: AppState) throws -> FuelPlanResult {
        let session = state.session
        guard let trip = session.tripDistanceNm else { throw PerformanceError.missingData("Enter trip distance.") }
        guard let headwind = session.cruiseHeadwindKt else { throw PerformanceError.missingData("Enter headwind at cruise, 0 if there is none.") }
        guard let reserve = session.reserveMinutes else { throw PerformanceError.missingData("Enter your reserve.") }
        guard let fuel = session.fuelGal, let taxiLb = session.taxiFuelLb else { throw PerformanceError.missingData("Enter usable fuel and taxi fuel.") }
        let cruisePoint = try Travel.cruise(state), taxi = taxiLb / dataset.loading.fuelLbPerGal
        try requireInRange(trip, 1...2_000, "Trip distance", "nm")
        try requireInRange(headwind, -150...150, "Headwind", "kt")
        try requireInRange(reserve, 0...600, "Reserve", "min")
        try requireInRange(fuel, 0...dataset.limits.usableFuelGal, "Usable fuel", "gal")
        try requireInRange(taxi, 0...fuel, "Taxi fuel", "gal")

        let climb = try Travel.evaluate(dataset, .climb, airport: Travel.airport(state, .climb), cruise: cruisePoint)
        let descent = try Travel.evaluate(dataset, .descent, airport: Travel.airport(state, .descent), cruise: cruisePoint)
        let cruise = try Cruise.performance(dataset, percentPower: session.cruisePower, pressureAltitudeFt: cruisePoint.pressureAltitudeFt, oatC: cruisePoint.oatC)

        // A headwind also shortens the climb and descent over the ground. A tailwind is not counted there, so both err toward more fuel.
        func leg(_ name: String, _ part: TravelResult) -> FuelPlanResult.Leg {
            .init(name: name, minutes: part.minutes, fuelGal: part.fuelGal, distanceNm: part.distanceNm - max(headwind, 0) * part.minutes / 60)
        }
        let up = leg("Climb", climb), down = leg("Descent", descent), groundspeed = cruise.tasKt - headwind
        guard groundspeed > 0, up.distanceNm > 0, down.distanceNm > 0 else { throw PerformanceError.unsupported("The headwind is too strong to make progress.") }
        let level = trip - up.distanceNm - down.distanceNm
        guard level >= 0 else {
            throw PerformanceError.unsupported(String(format: "Climb and descent alone take %.0f nm. Choose a lower cruise altitude.", (trip - level).rounded(.up)))
        }
        let hours = level / groundspeed
        let legs = [up, .init(name: "Cruise", minutes: hours * 60, fuelGal: hours * cruise.fuelFlowGPH, distanceNm: level), down]
        let tripGal = legs.map(\.fuelGal).reduce(0, +), reserveGal = reserve / 60 * cruise.fuelFlowGPH
        let spareHours = (fuel - taxi - up.fuelGal - down.fuelGal - reserveGal) / cruise.fuelFlowGPH

        func gallons(_ value: Double) -> String { String(format: "%.2f gal", value) }
        var trace = CalculationTrace(category: .interpolated)
        trace.inputs = [
            .init(label: "Trip distance", value: String(format: "%.0f nm", trip)),
            .init(label: headwind < 0 ? "Tailwind at cruise" : "Headwind at cruise", value: String(format: "%.0f kt", abs(headwind))),
            .init(label: "Cruise", value: "\(cruisePoint.text), \(session.cruisePower)%"),
            .init(label: "Reserve", value: String(format: "%.0f min", reserve)),
            .init(label: "Usable fuel", value: gallons(fuel)),
        ]
        trace.steps = zip(legs, [climb.trace, cruise.trace, descent.trace]).map { leg, part in
            .init(label: "\(leg.name) (\(part.source?.item ?? ""), page \(part.source?.page ?? ""))", value: String(format: "%.1f min, %.2f gal, %.1f nm", leg.minutes, leg.fuelGal, leg.distanceNm))
        }
        trace.steps += [
            .init(label: "Groundspeed at cruise", value: String(format: "%.1f KTAS %+.0f kt = %.1f kt", cruise.tasKt, 0 - headwind, groundspeed)),
            .init(label: "Taxi", value: String(format: "%.1f lb = %.2f gal", taxiLb, taxi)),
            .init(label: "Reserve", value: String(format: "%.0f min at %.1f gal/h = %.2f gal", reserve, cruise.fuelFlowGPH, reserveGal)),
            .init(label: "Fuel needed", value: gallons(taxi + tripGal + reserveGal)),
        ]
        trace.assumptions = [
            "The POH gives the parts. Adding them up, the wind and the reserve are planning, not POH data.",
            "The reserve is your own choice, flown at cruise fuel flow. Check the regulations and your school's rule yourself.",
            "A headwind is used for the whole flight. A tailwind only counts in cruise.",
            "Pattern, vectors, go-around and diversion are not included.",
        ] + cruise.trace.assumptions.prefix(1) // the weight the tables are for
        // The climb graph's reading at sea level is its allowance for start, taxi and takeoff.
        if let allowance = dataset.travelCharts.first(where: { $0.phase == .climb })?.fuelGal.first, taxi < allowance {
            trace.warnings = [String(format: "Taxi fuel is below the %.1f gal the POH graph allows for start, taxi and takeoff.", allowance)]
        }
        trace.notes = cruise.trace.notes
        return FuelPlanResult(
            legs: legs, groundspeedKt: groundspeed, minutes: legs.map(\.minutes).reduce(0, +), tripGal: tripGal,
            requiredGal: taxi + tripGal + reserveGal, reserveGal: reserveGal, landingGal: fuel - taxi - tripGal,
            endurance: spareHours < 0 ? nil : (minutes: up.minutes + down.minutes + spareHours * 60, rangeNm: up.distanceNm + down.distanceNm + spareHours * groundspeed),
            trace: trace)
    }
}

extension AppState {
    /// The flight's loads. A flight fuel burn that was not typed in comes from the fuel plan, if there is one.
    public func loading(_ dataset: AircraftDataset) throws -> Loading {
        var session = self.session
        if session.flightBurnGal == nil { session.flightBurnGal = try? FuelPlan.forFlight(dataset, self).tripGal }
        return try session.loading()
    }
}
