import XCTest
@testable import PerformanceCore

final class AtmosphereTests: XCTestCase {
    // Expected values: ICAO standard atmosphere tables (pressure in inHg, density ratio), not this implementation.
    func testPressureAltitudeAgainstICAOTable() throws {
        let table: [(Double, Double)] = [(29.9213, 0), (28.8557, 1_000), (27.8210, 2_000), (31.0190, -1_000)]
        for (inHg, altitude) in table {
            XCTAssertEqual(try Atmosphere.pressureAltitude(elevationFt: 0, altimeterInHg: inHg), altitude, accuracy: 2)
        }
        XCTAssertEqual(try Atmosphere.pressureAltitude(elevationFt: 1_500, altimeterInHg: 28.8557), 2_500, accuracy: 2)
    }

    func testDensityAltitudeAgainstICAOTable() throws {
        // Standard day: density altitude equals pressure altitude. ICAO: 5.094 °C at 5,000 ft, -4.812 °C at 10,000 ft.
        XCTAssertEqual(try Atmosphere.densityAltitude(pressureAltitudeFt: 5_000, oatC: 5.094), 5_000, accuracy: 5)
        XCTAssertEqual(try Atmosphere.densityAltitude(pressureAltitudeFt: 10_000, oatC: -4.812), 10_000, accuracy: 5)
        // 8,000 ft pressure ratio 0.7428 over 10,000 ft density ratio 0.7386 needs 289.79 K, i.e. 16.64 °C.
        XCTAssertEqual(try Atmosphere.densityAltitude(pressureAltitudeFt: 8_000, oatC: 16.64), 10_000, accuracy: 10)
    }

    func testRejectsImplausibleInputs() {
        XCTAssertThrowsError(try Atmosphere.pressureAltitude(elevationFt: 0, altimeterInHg: 1013))
        XCTAssertThrowsError(try Atmosphere.pressureAltitude(elevationFt: .nan, altimeterInHg: 29.92))
        XCTAssertThrowsError(try Atmosphere.densityAltitude(pressureAltitudeFt: 0, oatC: 95))
    }
}

final class WindTests: XCTestCase {
    private func wind(_ runway: Double, _ from: Double, _ kt: Double, _ ref: DirectionReference = .magnetic, variation: Double? = nil) throws -> WindComponents {
        try Wind.components(runwayMagneticDeg: runway, windFromDeg: from, windReference: ref, variationEastDeg: variation, speedKt: kt)
    }

    func testComponentsAndSides() throws {
        let headwind = try wind(360, 360, 10)
        XCTAssertEqual(headwind.headwindKt, 10, accuracy: 1e-9)
        XCTAssertEqual(headwind.crosswindKt, 0, accuracy: 1e-9)
        let right = try wind(360, 30, 20) // 30° off the nose: cos 0.8660, sin 0.5
        XCTAssertEqual(right.headwindKt, 17.32, accuracy: 0.005)
        XCTAssertEqual(right.crosswindKt, 10, accuracy: 1e-9)
        let left = try wind(10, 340, 20) // across north
        XCTAssertEqual(left.crosswindKt, -10, accuracy: 1e-9)
        XCTAssertEqual(try wind(90, 270, 8).headwindKt, -8, accuracy: 1e-9)
    }

    func testTrueWindIsConvertedWithVariation() throws {
        // 10° W variation: 260° true is 270° magnetic, straight down runway 27.
        XCTAssertEqual(try wind(270, 260, 15, .trueNorth, variation: -10).crosswindKt, 0, accuracy: 1e-9)
        // 10° E variation: 280° true is 270° magnetic.
        XCTAssertEqual(try wind(270, 280, 15, .trueNorth, variation: 10).headwindKt, 15, accuracy: 1e-9)
    }

    func testTrueWindWithoutVariationIsRefused() {
        XCTAssertThrowsError(try wind(270, 260, 15, .trueNorth))
    }
}

final class CruiseTests: XCTestCase {
    private let dataset = try! AircraftDataset.bundled()

    private func cruise(_ power: Int, _ altitude: Double, _ oat: Double) throws -> CruiseResult {
        try Cruise.performance(dataset, percentPower: power, pressureAltitudeFt: altitude, oatC: oat)
    }

    func testPublishedCellsComeBackExactly() throws {
        // Read directly from Figs. 5-21, 5-23 and 5-25.
        let cells: [(Int, Double, Double, Double, Double)] = [
            (55, 0, 0, 2245, 102), (55, 8_000, 16.5, 2360, 105), (55, 10_000, -5, 2360, 105),
            (65, 6_000, 33, 2510, 116), (65, 2_000, -4, 2405, 111), (75, 5_000, 30, 2635, 125), (75, 7_000, -14, 2595, 123),
        ]
        for (power, altitude, oat, rpm, tas) in cells {
            let result = try cruise(power, altitude, oat)
            XCTAssertEqual(result.rpm, rpm, accuracy: 1e-6)
            XCTAssertEqual(result.tasKt, tas, accuracy: 1e-6)
        }
        XCTAssertEqual(try cruise(55, 0, 15).fuelFlowGPH, 8.2)
        XCTAssertEqual(try cruise(65, 0, 15).fuelFlowGPH, 9.5)
        XCTAssertEqual(try cruise(75, 0, 15).fuelFlowGPH, 11.0)
    }

    func testMatchesFigure519WorkedExample() throws {
        // Fig. 5-19, a different chart: 65% at 7,375 ft, ISA (0.25 °C) is 2487 RPM. Tables are printed to 5 RPM.
        XCTAssertEqual(try cruise(65, 7_375, 0.25).rpm, 2_487, accuracy: 5)
    }

    func testInterpolatedCellByHand() throws {
        // 65%, 1,000 ft, ISA+5: (2405+2415)/2 = 2410 at SL, (2425+2440)/2 = 2432.5 at 2,000 ft, mean 2421.25.
        XCTAssertEqual(try cruise(65, 1_000, 18).rpm, 2_421.25, accuracy: 1e-6)
    }

    func testRefusesAnythingOutsideTheTables() {
        XCTAssertThrowsError(try cruise(65, 10_001, -5))
        XCTAssertThrowsError(try cruise(75, 7_500, 0)) // 75% ends at 7,000 ft
        XCTAssertThrowsError(try cruise(65, 0, 46))
        XCTAssertThrowsError(try cruise(65, 0, -1))
        XCTAssertThrowsError(try cruise(65, 7_000, 26)) // ISA+25: published at 6,000 ft, not at 8,000 ft
        XCTAssertThrowsError(try cruise(60, 4_000, 7))
        XCTAssertThrowsError(try cruise(65, .nan, 7))
    }
}

final class WeightAndBalanceTests: XCTestCase {
    private let dataset = try! AircraftDataset.bundled()

    /// POH Fig. 6-9 sample airplane. A worked example, never a default for a real tail number.
    private func sample(weight: Double = 1_582, moment: Double = 136_843) -> AircraftProfile {
        var profile = AircraftProfile()
        profile.emptyWeightLb = weight
        profile.emptyMomentLbIn = moment
        profile.rearSeatInstalled = true
        return profile
    }

    private func evaluate(_ profile: AircraftProfile, front: Double, rear: Double = 0, fuel: Double, taxi: Double = 8, burn: Double = 0) throws -> WeightAndBalanceResult {
        try WeightAndBalance.evaluate(dataset, profile: profile, loading: Loading(frontSeatsLb: front, rearSeatLb: rear, fuelGal: fuel, taxiFuelLb: taxi, flightBurnGal: burn))
    }

    func testPOHSampleLoading() throws {
        let result = try evaluate(sample(), front: 500, rear: 188, fuel: 48)
        XCTAssertEqual(result.ramp.weightLb, 2_558, accuracy: 1e-9)
        XCTAssertEqual(result.ramp.momentLbIn, 226_656, accuracy: 1) // the POH rounds each line to 1 lb-in
        XCTAssertEqual(result.takeoff.weightLb, 2_550, accuracy: 1e-9)
        XCTAssertEqual(result.takeoff.momentLbIn, 225_896, accuracy: 1)
        XCTAssertEqual(result.takeoff.cgIn, 88.6, accuracy: 0.05)
        XCTAssertEqual(result.usefulLoadLb, 976, accuracy: 1e-9)
        XCTAssertEqual(result.remainingPayloadLb, 0, accuracy: 1e-9)
        // 88.587 in is a hair forward of 88.6. The POH accepts it after rounding, so this is a caution, not "within".
        XCTAssertEqual(result.takeoffStatus, .onLimitWhenRounded)
        XCTAssertEqual(result.rampStatus, .noPublishedCGLimit)
    }

    func testForwardLimitBetweenPublishedPoints() throws {
        // Halfway between 2,050 lb / 82.0 in and 2,550 lb / 88.6 in the limit is 85.3 in.
        func status(_ cg: Double) throws -> LoadStatus {
            try WeightAndBalance.status(LoadPoint(weightLb: 2_300, momentLbIn: 2_300 * cg), maxLb: 2_550, dataset.envelope)
        }
        XCTAssertEqual(try status(85.31), .within)
        guard case let .forwardOfLimit(by) = try status(85.0) else { return XCTFail() }
        XCTAssertEqual(by, 0.3, accuracy: 1e-6)
        XCTAssertEqual(try status(92.9), .within)
        guard case .aftOfLimit = try status(93.2) else { return XCTFail() }
    }

    func testOverweight() throws {
        let result = try evaluate(sample(), front: 520, rear: 188, fuel: 48)
        XCTAssertEqual(result.rampStatus, .overweight(byLb: 20))
        XCTAssertEqual(result.takeoffStatus, .overweight(byLb: 20))
        XCTAssertEqual(result.remainingPayloadLb, -20, accuracy: 1e-9)
    }

    func testLandingAfterBurn() throws {
        let result = try evaluate(sample(), front: 340, fuel: 48, burn: 20)
        XCTAssertEqual(result.landing.weightLb, 1_582 + 340 + 288 - 8 - 120, accuracy: 1e-9)
        XCTAssertEqual(result.landing.momentLbIn, 136_843 + 340 * 80.5 + (288 - 8 - 120) * 95, accuracy: 1e-6)
        XCTAssertNil(result.burnExcursion)
    }

    func testRefusesMissingOrImpossibleInputs() {
        XCTAssertThrowsError(try evaluate(AircraftProfile(), front: 170, fuel: 20)) // no W&B record
        XCTAssertThrowsError(try evaluate(sample(), front: 170, fuel: 48.1)) // more than usable
        XCTAssertThrowsError(try evaluate(sample(), front: 170, fuel: 10, burn: 9)) // burns past empty after taxi
        XCTAssertThrowsError(try evaluate(sample(), front: -1, fuel: 10))
        var twoSeat = sample()
        twoSeat.rearSeatInstalled = false
        XCTAssertThrowsError(try evaluate(twoSeat, front: 340, rear: 100, fuel: 20))
    }
}
