import Foundation

public struct LoadPoint: Equatable, Sendable {
    public let weightLb, momentLbIn: Double
    public var cgIn: Double { momentLbIn / weightLb }
}

public enum LoadStatus: Equatable, Sendable {
    case within
    /// Outside at full precision, but on the limit once CG is rounded to 0.1 in as in POH Fig. 6-9.
    case onLimitWhenRounded
    case overweight(byLb: Double)
    case forwardOfLimit(byIn: Double)
    case aftOfLimit(byIn: Double)
    /// Allowed on the ramp above max takeoff weight, where the POH publishes no CG limits.
    case noPublishedCGLimit
}

public struct Loading: Equatable, Sendable {
    public var frontSeatsLb, rearSeatLb, fuelGal, taxiFuelLb, flightBurnGal: Double

    public init(frontSeatsLb: Double, rearSeatLb: Double, fuelGal: Double, taxiFuelLb: Double, flightBurnGal: Double) {
        self.frontSeatsLb = frontSeatsLb
        self.rearSeatLb = rearSeatLb
        self.fuelGal = fuelGal
        self.taxiFuelLb = taxiFuelLb
        self.flightBurnGal = flightBurnGal
    }
}

public struct WeightAndBalanceResult: Sendable {
    public let ramp, takeoff, landing: LoadPoint
    public let rampStatus, takeoffStatus, landingStatus: LoadStatus
    /// Takeoff to landing, for drawing and checking the CG travel.
    public let burnPath: [LoadPoint]
    /// The first point in the burn that is out of limits although takeoff and landing are both in.
    public let burnExcursion: LoadPoint?
    /// Max ramp weight minus basic empty weight, as the POH defines it.
    public let usefulLoadLb: Double
    /// Negative when overloaded.
    public let remainingPayloadLb: Double
    public let trace: CalculationTrace
}

public enum WeightAndBalance {
    public static func evaluate(_ dataset: AircraftDataset, profile: AircraftProfile, loading: Loading) throws -> WeightAndBalanceResult {
        guard let emptyWeight = profile.emptyWeightLb, let emptyMoment = profile.emptyMomentLbIn, emptyWeight > 0, emptyMoment > 0 else {
            throw PerformanceError.missingData("Enter basic empty weight and moment from this aircraft's weight and balance record.")
        }
        let limits = dataset.limits, arms = dataset.loading
        try requireInRange(emptyWeight, 1...limits.maxRampLb, "Basic empty weight", "lb")
        try requireInRange(loading.frontSeatsLb, 0...1_500, "Front seat weight", "lb")
        try requireInRange(loading.rearSeatLb, 0...1_500, "Rear seat weight", "lb")
        if loading.rearSeatLb > 0 && !profile.rearSeatInstalled {
            throw PerformanceError.invalid("This aircraft's profile says no rear seat is installed.")
        }
        try requireInRange(loading.fuelGal, 0...limits.usableFuelGal, "Usable fuel", "gal")
        let fuelLb = loading.fuelGal * arms.fuelLbPerGal
        try requireInRange(loading.taxiFuelLb, 0...fuelLb, "Taxi fuel", "lb")
        let burnLb = loading.flightBurnGal * arms.fuelLbPerGal
        try requireInRange(loading.flightBurnGal, 0...((fuelLb - loading.taxiFuelLb) / arms.fuelLbPerGal), "Flight fuel burn", "gal")

        let ramp = LoadPoint(
            weightLb: emptyWeight + loading.frontSeatsLb + loading.rearSeatLb + fuelLb,
            momentLbIn: emptyMoment + loading.frontSeatsLb * arms.frontSeatArmIn + loading.rearSeatLb * arms.rearSeatArmIn + fuelLb * arms.fuelArmIn)
        func afterBurning(_ lb: Double) -> LoadPoint {
            LoadPoint(weightLb: ramp.weightLb - lb, momentLbIn: ramp.momentLbIn - lb * arms.fuelArmIn)
        }
        let takeoff = afterBurning(loading.taxiFuelLb)
        // At most a few hundred points: one per pound burned.
        let path = Array(stride(from: 0, to: burnLb, by: 1)).map { afterBurning(loading.taxiFuelLb + $0) } + [afterBurning(loading.taxiFuelLb + burnLb)]
        let landing = path.last!

        let takeoffStatus = try status(takeoff, maxLb: limits.maxTakeoffLb, dataset.envelope)
        let landingStatus = try status(landing, maxLb: limits.maxLandingLb, dataset.envelope)
        let endsAreIn = takeoffStatus.isAcceptable && landingStatus.isAcceptable
        let excursion = try endsAreIn ? path.first { try !status($0, maxLb: limits.maxTakeoffLb, dataset.envelope).isAcceptable } : nil

        var trace = CalculationTrace(category: .pohMethod, source: arms.source)
        func line(_ name: String, _ lb: Double, _ arm: Double) -> CalculationTrace.Line {
            .init(label: name, value: String(format: "%.1f lb × %.1f in = %.0f lb-in", lb, arm, lb * arm))
        }
        trace.inputs = [
            .init(label: "Basic empty weight", value: String(format: "%.1f lb, %.0f lb-in", emptyWeight, emptyMoment)),
            line("Front seats", loading.frontSeatsLb, arms.frontSeatArmIn),
            line("Rear seat", loading.rearSeatLb, arms.rearSeatArmIn),
            line("Usable fuel", fuelLb, arms.fuelArmIn),
            line("Taxi fuel", loading.taxiFuelLb, arms.fuelArmIn),
            line("Flight burn", burnLb, arms.fuelArmIn),
        ]
        trace.steps = [("Ramp", ramp), ("Takeoff", takeoff), ("Landing", landing)].map {
            .init(label: $0.0, value: String(format: "%.0f lb-in ÷ %.1f lb = %.2f in", $0.1.momentLbIn, $0.1.weightLb, $0.1.cgIn))
        }
        if let source = profile.weightSource, profile.recordDate == nil {
            trace.warnings = ["Empty weight and moment are from \(source). Check them against this aircraft's own record, then enter the record date."]
        }
        trace.assumptions = [
            String(format: "Fuel at %.0f lb per gallon.", arms.fuelLbPerGal),
            "Basic empty weight already includes unusable fuel and full oil.",
            "This POH publishes no baggage station, arm or limit, so baggage cannot be entered.",
        ]
        return WeightAndBalanceResult(
            ramp: ramp, takeoff: takeoff, landing: landing,
            rampStatus: try status(ramp, maxLb: limits.maxRampLb, dataset.envelope),
            takeoffStatus: takeoffStatus, landingStatus: landingStatus,
            burnPath: path, burnExcursion: excursion,
            usefulLoadLb: limits.maxRampLb - emptyWeight,
            remainingPayloadLb: min(limits.maxRampLb - ramp.weightLb, limits.maxTakeoffLb - takeoff.weightLb),
            trace: trace)
    }

    static func status(_ point: LoadPoint, maxLb: Double, _ envelope: AircraftDataset.Envelope) throws -> LoadStatus {
        guard point.weightLb <= maxLb else { return .overweight(byLb: point.weightLb - maxLb) }
        guard let forward = try envelope.forwardLimitIn(atLb: point.weightLb) else { return .noPublishedCGLimit }
        func rounded(_ v: Double) -> Double { (v * 10).rounded() }
        if point.cgIn < forward {
            return rounded(point.cgIn) >= rounded(forward) ? .onLimitWhenRounded : .forwardOfLimit(byIn: forward - point.cgIn)
        }
        if point.cgIn > envelope.aftLimitIn {
            return rounded(point.cgIn) <= rounded(envelope.aftLimitIn) ? .onLimitWhenRounded : .aftOfLimit(byIn: point.cgIn - envelope.aftLimitIn)
        }
        return .within
    }
}

extension AircraftDataset.Envelope {
    /// Nil above the heaviest weight with a published limit.
    func forwardLimitIn(atLb weight: Double) throws -> Double? {
        guard weight <= forwardLimit.last!.weightLb else { return nil }
        return try weight <= forwardLimit[0].weightLb
            ? forwardLimit[0].cgIn
            : interpolate(weight, forwardLimit.map { ($0.weightLb, $0.cgIn) }, input: "Weight", unit: "lb")
    }
}

extension LoadStatus {
    public var isAcceptable: Bool {
        switch self {
        case .within, .onLimitWhenRounded, .noPublishedCGLimit: true
        case .overweight, .forwardOfLimit, .aftOfLimit: false
        }
    }
}
