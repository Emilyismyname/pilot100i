import XCTest
@testable import PerformanceCore

/// What Siri, the check that runs by itself and the widget say.
final class SpokenTests: XCTestCase {
    /// 9 AM in Norman.
    private let now = ISO8601DateFormatter().date(from: "2026-12-23T15:00:00Z")!

    private func flight(_ hours: Double) -> PlannedFlight {
        var flight = PlannedFlight(start: now.addingTimeInterval(hours * 3_600), end: now.addingTimeInterval((hours + 2) * 3_600))
        (flight.lesson, flight.rules, flight.crew, flight.isConfirmed, flight.tailNumber) = (.privateManeuvers, .vfr, .dual, true, "SAMPLE")
        return flight
    }

    func testOutlookSaysWhatChangedAndNeverGo() {
        let text = Spoken.outlook(flight(3), (.unfavorable, "Crosswind"), before: .favorable, retrieved: now, problem: "Some of the weather could not be downloaded.", at: now)
        for part in ["Private pilot maneuvers", "unfavorable, because of crosswind", "It was favorable at the last check", "Some of the weather could not be downloaded", "This is not a go decision"] {
            XCTAssertTrue(text.contains(part), "\(part) missing in: \(text)")
        }
        XCTAssertFalse(Spoken.outlook(flight(3), (.favorable, nil), before: .favorable, retrieved: now, problem: nil, at: now).contains("last check"))
        XCTAssertFalse(Spoken.outlook(flight(3), nil, retrieved: nil, problem: nil, at: now).contains("outlook is"))
    }

    func testAircraftFromSpeech() throws {
        let fleet = try Fleet.bundled()
        for said in ["Crimson 15", "15", "oua15", "OUA15, N240U", "n240u", "November 240 uniform"] { XCTAssertEqual(fleet.aircraft(spoken: said)?.tailNumber, "N240U", said) }
        for said in ["", "Crimson", "Crimson 14", "N999ZZ"] { XCTAssertNil(fleet.aircraft(spoken: said), said) }
    }

    /// The POH's loading example (Fig. 6-9), cold enough for the edges of the graphs.
    func testNumbersAlwaysCarryTheirWarnings() throws {
        let dataset = try AircraftDataset.bundled(), flight = flight(3)
        var state = AppState(), profile = AircraftProfile()
        (profile.tailNumber, profile.emptyWeightLb, profile.emptyMomentLbIn) = ("SAMPLE", 1_582, 136_843)
        state.save(profile)
        state.session.plannedFlightID = flight.id
        var sheet = try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: .gmt)
        XCTAssertTrue(sheet.spoken.contains("Takeoff, over a 50 foot obstacle, is missing."), sheet.spoken)
        XCTAssertTrue(sheet.spoken.contains("Weight and balance is missing."), sheet.spoken)

        (state.session.pilotLb, state.session.frontPassengerLb, state.session.fuelGal, state.session.taxiFuelLb, state.session.flightBurnGal) = (180, 160, 40, 8, 15)
        state.session.takeoffFlapsDeg = 0
        var airport = AirportConditions()
        (airport.elevationFt, airport.altimeterInHg, airport.oatC, airport.runwayMagneticDeg, airport.runwayLengthFt) = (1_182, 29.92, 2, 360, 1_500)
        (airport.windFromDeg, airport.windSpeedKt, airport.variationEastDeg) = (360, 5, 0)
        (state.session.departure, state.session.destination) = (airport, airport)
        sheet = try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: .gmt)
        XCTAssertFalse(sheet.warnings.isEmpty)
        for warning in sheet.warnings { XCTAssertTrue(sheet.spoken.contains(warning), "\(warning) missing in: \(sheet.spoken)") }
        XCTAssertTrue(sheet.spoken.contains("or less"), sheet.spoken)
        XCTAssertTrue(sheet.spoken.contains("Headwind 5 knots"), sheet.spoken)
        XCTAssertTrue(sheet.spoken.contains("longer than the runway"), sheet.spoken)
        XCTAssertTrue(sheet.spoken.contains("Weight and balance is within the limits"), sheet.spoken)
        state.session.pilotLb = 900
        XCTAssertFalse(try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: .gmt).spoken.contains("within the limits"))
    }

    func testWidgetTurnsGrayAndMovesOnByItself() throws {
        let policy = try SchoolPolicy.bundled(), engine = OutlookEngine(policy: policy, crosswindLimitKt: 17)
        var state = AppState()
        XCTAssertEqual(state.widgetMoments(at: now) { _, _ in nil }.map(\.name), [nil, nil])
        try state.schedule(flight(6))
        try state.schedule(flight(30))
        state.stationWeather = ["KOUN": try Samples.station(now: now, taf: Samples.period(), from: now, to: now.addingTimeInterval(30 * 3_600))]
        let weather = state.stationWeather!
        let moments = state.widgetMoments(at: now) { engine.evaluate($0, weather: weather, minimums: [:], isStudentPilot: false, now: $1) }
        func shown(_ hours: Double) -> WidgetMoment? { moments.last { $0.date <= now.addingTimeInterval(hours * 3_600) } }
        XCTAssertEqual(shown(0)?.start, now.addingTimeInterval(6 * 3_600))
        XCTAssertNotEqual(shown(0)?.status, .insufficient)
        XCTAssertEqual(shown(4)?.status, .insufficient, "advisories over 3 hours old")
        XCTAssertEqual(shown(8)?.start, now.addingTimeInterval(30 * 3_600), "the next flight once the first has ended")
        XCTAssertNil(shown(33)?.name)
        XCTAssertEqual(shown(48)?.isLast, true)
        XCTAssertEqual(try JSONDecoder().decode([WidgetMoment].self, from: JSONEncoder().encode(moments)), moments)
    }
}
