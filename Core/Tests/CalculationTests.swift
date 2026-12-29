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

final class DistanceTests: XCTestCase {
    private let dataset = try! AircraftDataset.bundled()

    private func distance(_ phase: AircraftDataset.Phase, _ flaps: Int, over50Ft: Bool, _ altitude: Double, _ oat: Double, _ weight: Double, _ wind: Double) throws -> Double {
        try Distance.evaluate(dataset, phase, flapsDeg: flaps, over50Ft: over50Ft, pressureAltitudeFt: altitude, oatC: oat, weightLb: weight, headwindKt: wind).distanceFt
    }

    func testPrintedExamples() throws {
        // The worked example on each graph. 1%: the examples are drawn by hand along the same lines.
        let takeoffs: [(Int, Bool, Double)] = [(0, true, 1907), (25, true, 1674), (0, false, 1073), (25, false, 1071)]
        for (flaps, over50Ft, printed) in takeoffs {
            XCTAssertEqual(try distance(.takeoff, flaps, over50Ft: over50Ft, 2_000, 23, 2_400, 8), printed, accuracy: printed * 0.01)
        }
        XCTAssertEqual(try distance(.landing, 40, over50Ft: true, 2_500, 21, 2_240, 5), 1_290, accuracy: 12.9)
        XCTAssertEqual(try distance(.landing, 40, over50Ft: false, 2_500, 21, 2_240, 5), 820, accuracy: 8.2)
    }

    func testCornersReadByEye() throws {
        // Read by eye off the graphs' grid before they were traced: coldest at sea level, hottest at the top altitude.
        let corners: [(AircraftDataset.Phase, Int, Bool, Double, Double, Double, Double)] = [
            (.takeoff, 0, true, 1719, 8_000, 34, 4770), (.takeoff, 25, true, 1377, 8_000, 34, 3873),
            (.takeoff, 0, false, 908, 8_000, 34, 2614), (.takeoff, 25, false, 970, 8_000, 34, 2784),
            (.landing, 40, true, 1356, 7_000, 36, 1772), (.landing, 40, false, 865, 7_000, 31, 1255),
        ]
        for (phase, flaps, over50Ft, cold, top, hottest, hot) in corners {
            XCTAssertEqual(try distance(phase, flaps, over50Ft: over50Ft, 0, 0, 2_550, 0), cold, accuracy: cold * 0.01)
            XCTAssertEqual(try distance(phase, flaps, over50Ft: over50Ft, top, hottest, 2_550, 0), hot, accuracy: hot * 0.01)
        }
    }

    func testMoreWeightHeatAltitudeOrTailwindIsNeverShorter() throws {
        for chart in dataset.distanceCharts {
            func at(_ altitude: Double, _ oat: Double, _ weight: Double, _ wind: Double) -> Double? {
                let result = try? Distance.evaluate(dataset, chart.phase, flapsDeg: chart.flapsDeg, over50Ft: chart.over50Ft, pressureAltitudeFt: altitude, oatC: oat, weightLb: weight, headwindKt: wind)
                return result?.trace.category == .interpolated ? result?.distanceFt : nil
            }
            var compared = 0
            for altitude in stride(from: 0.0, through: 6_000, by: 1_000) {
                for oat in stride(from: 0.0, through: 30, by: 10) {
                    for weight in stride(from: 2_000.0, through: 2_500, by: 100) {
                        for wind in stride(from: -4.0, through: 14, by: 2) {
                            guard let here = at(altitude, oat, weight, wind) else { continue }
                            let harder = [at(altitude + 500, oat, weight, wind), at(altitude, oat + 5, weight, wind), at(altitude, oat, weight + 50, wind), at(altitude, oat, weight, wind - 1)]
                            for other in harder.compactMap({ $0 }) {
                                XCTAssertGreaterThan(other, here, "\(chart.source.item) \(altitude) \(oat) \(weight) \(wind)")
                                compared += 1
                            }
                        }
                    }
                }
            }
            XCTAssertGreaterThan(compared, 1_000)
        }
    }

    func testRefusesAnythingOffTheGraph() {
        func refused(_ altitude: Double, _ oat: Double, _ weight: Double, _ wind: Double, line: UInt = #line) {
            XCTAssertThrowsError(try distance(.takeoff, 0, over50Ft: true, altitude, oat, weight, wind), line: line)
        }
        refused(8_001, 0, 2_400, 0)
        refused(0, 51, 2_400, 0)
        refused(0, -.infinity, 2_400, 0)
        refused(8_001, -40, 2_400, 0)
        refused(0, 15, 2_551, 0)
        refused(0, 15, 2_400, -5.1)
        refused(-500, 51, 2_400, 0) // being below sea level does not excuse too much heat, weight or tailwind
        refused(-500, 15, 2_551, 0)
        refused(-500, 15, 1_999, -5.1)
        refused(.nan, 15, 2_400, 0)
        refused(0, 15, .nan, 0)
        refused(0, 15, 2_400, .nan)
        XCTAssertThrowsError(try distance(.takeoff, 10, over50Ft: true, 0, 15, 2_400, 0))
    }

    func testHarmlessSideShowsTheLabelledEdge() throws {
        for chart in dataset.distanceCharts {
            func at(_ altitude: Double, _ weight: Double, _ wind: Double) throws -> DistanceResult {
                try Distance.evaluate(dataset, chart.phase, flapsDeg: chart.flapsDeg, over50Ft: chart.over50Ft, pressureAltitudeFt: altitude, oatC: 30, weightLb: weight, headwindKt: wind)
            }
            func shows(_ off: DistanceResult, _ edge: DistanceResult, _ labels: [String], line: UInt = #line) {
                XCTAssertEqual(off.distanceFt, edge.distanceFt, line: line)
                XCTAssertEqual(off.trace.category, .graphEdge, line: line)
                XCTAssertEqual(edge.trace.category, .interpolated, line: line)
                XCTAssertEqual(off.trace.warnings, labels + edge.trace.warnings, line: line)
            }
            let altitude = "Graph stops at 0 ft pressure altitude. Value shown is for 0 ft, not your -500.0 ft."
            let weight = "Graph stops at 2000 lb weight. Value shown is for 2000 lb, not your 1900.0 lb."
            let wind = "Graph stops at 15 kt headwind. Value shown is for 15 kt, not your 20.0 kt."
            shows(try at(-500, 2_400, 0), try at(0, 2_400, 0), [altitude])
            shows(try at(2_000, 1_900, 0), try at(2_000, 2_000, 0), [weight])
            shows(try at(6_000, 2_400, 20), try at(6_000, 2_400, 15), [wind])
            shows(try at(-500, 1_900, 0), try at(0, 2_000, 0), [altitude, weight])
        }
    }

    func testTakeoffBelowTheLowestLineShowsTheMostItCanBe() throws {
        func takeoff(_ altitude: Double, _ oat: Double, _ weight: Double, _ wind: Double) throws -> DistanceResult {
            try Distance.evaluate(dataset, .takeoff, flapsDeg: 0, over50Ft: true, pressureAltitudeFt: altitude, oatC: oat, weightLb: weight, headwindKt: wind)
        }
        // The owner's flight of 2026-12-27. Read by eye off Fig. 5-7: the line from 2,000 ft is at about 1,375 ft at 2,242 lb.
        let cold = try takeoff(906, 5, 2_242, 0)
        XCTAssertEqual(cold.distanceFt, 1_375, accuracy: 15)
        XCTAssertEqual(cold.trace.category, .graphEdge)
        XCTAssertEqual(cold.trace.warnings, ["\(Int(cold.distanceFt).formatted()) ft or less. The graph has no line for shorter distances."])
        // Just above 2,250 lb the graph still has both lines. The limit for less weight must not be below that reading.
        let exact = try takeoff(906, 5, 2_251, 0)
        XCTAssertEqual(exact.trace.category, .interpolated)
        XCTAssertGreaterThanOrEqual(cold.distanceFt, exact.distanceFt)
        XCTAssertLessThanOrEqual(try takeoff(906, 5, 2_242, 6).distanceFt, cold.distanceFt)
        XCTAssertGreaterThan(try takeoff(906, 5, 2_242, -3).distanceFt, cold.distanceFt, "a tailwind makes it longer")
        // By eye: that line ends at about 1,090 ft at 2,000 lb. Lighter than the graph goes also says so.
        XCTAssertEqual(try takeoff(0, 0, 2_000, 0).distanceFt, 1_090, accuracy: 15)
        XCTAssertEqual(try takeoff(0, 0, 1_999, 0).trace.warnings.count, 2)
    }

    func testLandingBelowTheScaleShowsItsBottom() throws {
        func landing(_ over50Ft: Bool, _ altitude: Double, _ oat: Double, _ weight: Double, _ wind: Double) throws -> DistanceResult {
            try Distance.evaluate(dataset, .landing, flapsDeg: 40, over50Ft: over50Ft, pressureAltitudeFt: altitude, oatC: oat, weightLb: weight, headwindKt: wind)
        }
        // The printed scales of Figs. 5-41 and 5-43 start at 1,200 ft and 600 ft.
        let over = try landing(true, 2_000, 20, 2_300, 15)
        XCTAssertEqual(over.distanceFt, 1_200)
        XCTAssertEqual(over.trace.category, .graphEdge)
        XCTAssertEqual(over.trace.warnings, ["1,200 ft or less. The graph stops here."])
        let roll = try landing(false, 0, 0, 2_000, 15)
        XCTAssertEqual(roll.distanceFt, 600)
        XCTAssertEqual(roll.trace.warnings, ["600 ft or less. The graph stops here."])
        // Below the lowest printed line but not shown to be under 1,200 ft: the most it can be. Worked out by a second program from the same lines.
        for (wind, most) in [(3.0, 1_243.0), (0, 1_254), (-3, 1_434)] {
            let result = try landing(true, 0, 0, 2_050, wind)
            XCTAssertEqual(result.distanceFt, most, accuracy: 1)
            XCTAssertEqual(result.trace.warnings, ["\(Int(result.distanceFt).formatted()) ft or less. The graph has no line for shorter distances."])
        }
    }

    func testColderThanTheGraphShowsItsColdestLine() throws {
        func takeoff(_ altitude: Double, _ oat: Double) throws -> DistanceResult {
            try Distance.evaluate(dataset, .takeoff, flapsDeg: 0, over50Ft: true, pressureAltitudeFt: altitude, oatC: oat, weightLb: 2_550, headwindKt: 0)
        }
        // The coldest points of Fig. 5-7: 1,719 ft at sea level and 0 °C, 1,951 ft at 2,000 ft and -4 °C. Halfway is 1,835 ft at -2 °C.
        let cold = try takeoff(1_000, -20)
        XCTAssertEqual(cold.distanceFt, 1_835, accuracy: 1)
        XCTAssertEqual(cold.trace.category, .graphEdge)
        XCTAssertEqual(cold.trace.warnings, ["Graph stops at -2.0 °C for this altitude. Value shown is for -2.0 °C, not your -20.0 °C."])
        XCTAssertEqual(try takeoff(1_000, -2).trace.category, .interpolated)
        // No blank is left for any training weight, wind and temperature at Norman, and colder is never shown longer.
        for chart in dataset.distanceCharts {
            for altitude in stride(from: 500.0, through: 2_000, by: 500) {
                for weight in stride(from: 1_950.0, through: 2_550, by: 100) {
                    for wind in [-4.0, 0, 8, 20] {
                        var last = 0.0
                        for oat in stride(from: -25.0, through: 40, by: 5) {
                            let result = try Distance.evaluate(dataset, chart.phase, flapsDeg: chart.flapsDeg, over50Ft: chart.over50Ft, pressureAltitudeFt: altitude, oatC: oat, weightLb: weight, headwindKt: wind)
                            XCTAssertGreaterThanOrEqual(result.distanceFt, last, "\(chart.source.item) \(altitude) \(oat) \(weight) \(wind)")
                            last = result.distanceFt - 1 // "or less" is rounded up to a whole foot
                        }
                    }
                }
            }
        }
    }

    func testUsesThePlannedFlight() throws {
        var state = AppState(), profile = AircraftProfile()
        profile.emptyWeightLb = 1_582
        profile.emptyMomentLbIn = 136_843
        state.save(profile)
        XCTAssertThrowsError(try Distance.forFlight(dataset, state, .takeoff, over50Ft: true))
        state.session.pilotLb = 400
        state.session.frontPassengerLb = 186
        state.session.fuelGal = 40
        state.session.taxiFuelLb = 8 // 1582 + 586 + 240 - 8 = 2400 lb, as in the printed example
        state.session.flightBurnGal = 0
        state.session.departure.elevationFt = 1_000
        state.session.departure.altimeterInHg = 28.8557 // 2,000 ft pressure altitude
        state.session.departure.oatC = 23
        state.session.departure.runwayMagneticDeg = 360
        state.session.departure.windFromDeg = 360
        state.session.departure.windReference = .magnetic
        state.session.departure.windSpeedKt = 8
        XCTAssertThrowsError(try Distance.forFlight(dataset, state, .takeoff, over50Ft: true), "flaps not chosen")
        state.session.takeoffFlapsDeg = 25
        let result = try Distance.forFlight(dataset, state, .takeoff, over50Ft: true)
        XCTAssertEqual(result.distanceFt, 1_674, accuracy: 16.7)
        XCTAssertEqual(try result.withMargin(percent: 50), result.distanceFt * 1.5, accuracy: 1e-9)
        XCTAssertThrowsError(try result.withMargin(percent: -10), "a margin never shortens the POH distance")
        // The printed example is 1,674 ft. With 50% on top that is 2,511 ft, 84% of 3,000 ft.
        let use = try result.use(ofRunwayFt: 3_000, marginPercent: 50)
        XCTAssertEqual(use.leftFt, 489, accuracy: 25)
        XCTAssertEqual(use.percentUsed, 83.7, accuracy: 1)
        XCTAssertLessThan(try result.use(ofRunwayFt: 1_500, marginPercent: 0).leftFt, 0)
        XCTAssertThrowsError(try result.use(ofRunwayFt: 0, marginPercent: 0))
        XCTAssertGreaterThan(try Distance.forFlight(dataset, state, .takeoff, over50Ft: true, usingWind: false).distanceFt, result.distanceFt)
    }
}

final class TravelTests: XCTestCase {
    private let dataset = try! AircraftDataset.bundled()

    private func travel(_ phase: AircraftDataset.TravelPhase, _ airport: (Double, Double), _ cruise: (Double, Double)) throws -> TravelResult {
        try Travel.evaluate(dataset, phase, airport: .init(pressureAltitudeFt: airport.0, oatC: airport.1), cruise: .init(pressureAltitudeFt: cruise.0, oatC: cruise.1))
    }

    private func rate(_ altitude: Double, _ oat: Double) throws -> Double {
        try Travel.rateOfClimb(dataset, at: .init(pressureAltitudeFt: altitude, oatC: oat)).ftPerMin
    }

    func testPrintedExamples() throws {
        XCTAssertEqual(try rate(4_000, 19), 487, accuracy: 5)
        // The examples subtract readings printed in whole minutes, gallons and miles.
        let climb = try travel(.climb, (2_000, 23), (6_000, 15))
        XCTAssertEqual(climb.minutes, 9, accuracy: 1)
        XCTAssertEqual(climb.fuelGal, 2, accuracy: 0.5)
        XCTAssertEqual(climb.distanceNm, 12, accuracy: 1)
        XCTAssertEqual(climb.gradientFtPerNm, 333, accuracy: 30) // 4,000 ft in 12 nm, give or take the printed mile
        let descent = try travel(.descent, (2_500, 21), (6_000, 15))
        XCTAssertEqual(descent.minutes, 10, accuracy: 1)
        XCTAssertEqual(descent.fuelGal, 1.9, accuracy: 0.1)
        XCTAssertEqual(descent.distanceNm, 20, accuracy: 1.5)
    }

    func testCornersReadByEye() throws {
        // Read by eye off the graphs before they were traced.
        XCTAssertEqual(try rate(0, 0), 735, accuracy: 5)
        XCTAssertEqual(try rate(0, 50), 600, accuracy: 5)
        XCTAssertEqual(try rate(13_000, 24), 20, accuracy: 5)
        // Fig. 5-17 at two heavy grid lines, read by eye after it was traced: minutes, gallons, miles.
        let climb = try XCTUnwrap(dataset.travelCharts.first { $0.phase == .climb })
        for (line, minutes, fuel, distance) in [(7.0, 18.5, 5.93, 26.6), (8.0, 23.0, 6.95, 33.2)] {
            let index = try XCTUnwrap(climb.scale.firstIndex(of: line))
            XCTAssertEqual(climb.minutes[index], minutes, accuracy: 0.5)
            XCTAssertEqual(climb.fuelGal[index], fuel, accuracy: 0.15)
            XCTAssertEqual(climb.distanceNm[index], distance, accuracy: 0.5)
        }
        let descent = try travel(.descent, (0, 15), (10_000, -5))
        XCTAssertEqual(descent.minutes, 27, accuracy: 0.5)
        XCTAssertEqual(descent.fuelGal, 5.4, accuracy: 0.1)
        XCTAssertEqual(descent.distanceNm, 57, accuracy: 1)
    }

    func testHigherOrHotterClimbsWorse() throws {
        for altitude in stride(from: 0.0, through: 11_000, by: 500) {
            for deviation in stride(from: -15.0, through: 30, by: 5) {
                let oat = 15 - altitude / 500 + deviation
                XCTAssertLessThan(try rate(altitude + 1_000, oat - 2), try rate(altitude, oat))
                XCTAssertLessThan(try rate(altitude, oat + 5), try rate(altitude, oat))
                guard altitude > 0, altitude <= 10_000 else { continue }
                let climb = try travel(.climb, (0, 15), (altitude, oat)), higher = try travel(.climb, (0, 15), (altitude + 1_000, oat - 2))
                XCTAssertGreaterThan(higher.minutes, climb.minutes)
                XCTAssertGreaterThan(higher.fuelGal, climb.fuelGal)
                XCTAssertGreaterThan(higher.distanceNm, climb.distanceNm)
            }
        }
    }

    func testRefusesAnythingOffTheGraph() {
        XCTAssertThrowsError(try rate(-1, 15))
        XCTAssertThrowsError(try rate(13_001, 0))
        XCTAssertThrowsError(try rate(0, 51))
        XCTAssertThrowsError(try rate(13_000, -26)) // the graph is cut off at -25 °C
        XCTAssertThrowsError(try rate(.nan, 15))
        XCTAssertThrowsError(try rate(0, .nan))
        XCTAssertThrowsError(try travel(.climb, (-1, 15), (6_000, 3)))
        XCTAssertThrowsError(try travel(.climb, (0, 15), (12_001, -9)))
        XCTAssertThrowsError(try travel(.descent, (0, 15), (10_001, -5)))
        XCTAssertThrowsError(try travel(.descent, (0, 15), (10_000, -20))) // above the end of the printed curves
        XCTAssertThrowsError(try travel(.climb, (6_000, 3), (6_000, 3)))
        XCTAssertThrowsError(try travel(.climb, (6_000, 3), (2_000, 11)))
    }

    func testMissingEntriesAreRefused() {
        var state = AppState()
        XCTAssertThrowsError(try Travel.cruise(state))
        state.session.departure.elevationFt = 0
        state.session.departure.altimeterInHg = 29.92
        XCTAssertThrowsError(try Travel.airport(state, .climb), "temperature")
        state.session.departure.oatC = 15
        XCTAssertNoThrow(try Travel.airport(state, .climb))
        XCTAssertThrowsError(try Travel.airport(state, .descent), "the destination is a different airport")
    }
}

final class FuelPlanTests: XCTestCase {
    private let dataset = try! AircraftDataset.bundled()

    /// The airports, altitude and temperatures of the printed climb and descent examples.
    private func flight(trip: Double? = 147, headwind: Double? = 0, fuel: Double = 40) -> AppState {
        var state = AppState()
        for (path, altitude, oat) in [(\FlightSession.departure, 2_000.0, 23.0), (\FlightSession.destination, 2_500, 21)] {
            state.session[keyPath: path].elevationFt = altitude
            state.session[keyPath: path].altimeterInHg = 29.9213
            state.session[keyPath: path].oatC = oat
        }
        state.session.cruiseAltitudeFt = 6_000
        state.session.cruiseOATC = 15
        state.session.tripDistanceNm = trip
        state.session.cruiseHeadwindKt = headwind
        state.session.fuelGal = fuel
        state.session.taxiFuelLb = 8
        return state
    }

    /// The dashboard makes about five plans on every change, so a plan must stay far below a hundredth of a second.
    func testPlanIsFastEnoughForLiveUpdates() throws {
        let state = flight(), start = Date()
        for _ in 0..<100 { _ = try FuelPlan.forFlight(dataset, state) }
        let seconds = Date().timeIntervalSince(start)
        print("100 fuel plans took \(seconds) s")
        XCTAssertLessThan(seconds, 1)
    }

    func testFlightWorkedByHand() throws {
        // Printed: climb 9 min, 2 gal, 12 nm, descent 10 min, 1.9 gal, 20 nm. That leaves 115 nm, one hour at 65% (about 115 kt, 9.5 gal/h).
        let plan = try FuelPlan.forFlight(dataset, flight())
        XCTAssertEqual(plan.minutes, 79, accuracy: 3)
        XCTAssertEqual(plan.tripGal, 13.4, accuracy: 0.5)
        XCTAssertEqual(plan.reserveGal, 7.125, accuracy: 1e-9) // 45 min
        XCTAssertEqual(plan.requiredGal, 21.9, accuracy: 0.5) // with 8 lb, 1.33 gal, of taxi fuel
        XCTAssertEqual(plan.landingGal, 25.3, accuracy: 0.5)
        XCTAssertEqual(plan.legs.map(\.distanceNm).reduce(0, +), 147, accuracy: 1e-9)
        // 40 - 1.33 - 2 - 1.9 - 7.125 gal is 27.6 gal or 2.91 h of cruise, plus 19 min and 32 nm.
        XCTAssertEqual(plan.endurance!.minutes, 194, accuracy: 4)
        XCTAssertEqual(plan.endurance!.rangeNm, 366, accuracy: 6)
        XCTAssertEqual(plan.trace.warnings, [])
    }

    func testWind() throws {
        let calm = try FuelPlan.forFlight(dataset, flight())
        // 25 kt over 19 min costs 7.9 nm, leaving 123 nm at 90 kt: 82 min and 13.0 gal of cruise.
        let head = try FuelPlan.forFlight(dataset, flight(headwind: 25))
        XCTAssertEqual(head.groundspeedKt, calm.groundspeedKt - 25, accuracy: 1e-9)
        XCTAssertEqual(head.minutes, 101, accuracy: 3)
        XCTAssertEqual(head.tripGal, 16.9, accuracy: 0.5)
        let tail = try FuelPlan.forFlight(dataset, flight(headwind: -25))
        XCTAssertEqual(tail.legs[0], calm.legs[0], "a tailwind is not counted in the climb")
        XCTAssertLessThan(tail.tripGal, calm.tripGal)
    }

    func testTooLittleFuelIsNegativeNotHidden() throws {
        let short = try FuelPlan.forFlight(dataset, flight(fuel: 18)) // 21.9 needed, 14.7 without the reserve
        XCTAssertGreaterThan(short.landingGal, 0)
        XCTAssertLessThan(short.aboveReserveGal, 0)
        let empty = try FuelPlan.forFlight(dataset, flight(fuel: 10))
        XCTAssertLessThan(empty.landingGal, 0)
        XCTAssertNil(empty.endurance)
    }

    func testRefusals() {
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, flight(trip: nil)))
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, flight(headwind: nil)), "no entry is not zero wind")
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, flight(trip: 25)), "shorter than climb and descent")
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, flight(headwind: 140)))
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, flight(trip: .nan)))
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, flight(fuel: 49)))
        var state = flight()
        state.session.reserveMinutes = nil
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, state))
        state = flight()
        state.session.cruiseOATC = nil
        XCTAssertThrowsError(try FuelPlan.forFlight(dataset, state))
    }

    func testLowTaxiFuelIsFlagged() throws {
        var state = flight()
        state.session.taxiFuelLb = 6 // 1.0 gal, the graph allows about 1.2
        XCTAssertEqual(try FuelPlan.forFlight(dataset, state).trace.warnings.count, 1)
    }

    func testBurnComesFromThePlanUnlessTyped() throws {
        var state = flight()
        state.session.pilotLb = 180
        XCTAssertEqual(try state.loading(dataset).flightBurnGal, 13.4, accuracy: 0.5)
        state.session.flightBurnGal = 20
        XCTAssertEqual(try state.loading(dataset).flightBurnGal, 20)
        state.session.flightBurnGal = nil
        state.session.tripDistanceNm = nil
        XCTAssertThrowsError(try state.loading(dataset))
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
