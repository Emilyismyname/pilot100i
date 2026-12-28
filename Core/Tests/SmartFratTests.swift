import XCTest
@testable import PerformanceCore

/// The form filled in by the app. Points from the form of 15-Oct-2025, aircraft numbers from the POH's loading example (Fig. 6-9).
final class SmartFratTests: XCTestCase {
    /// 9 AM in Norman, the day before the flight.
    private let now = ISO8601DateFormatter().date(from: "2026-12-23T15:00:00Z")!
    private var policy: SchoolPolicy!
    private var dataset: AircraftDataset!
    private var state = AppState()

    override func setUpWithError() throws {
        policy = try SchoolPolicy.bundled()
        dataset = try AircraftDataset.bundled()
    }

    /// 10 AM to noon the next day.
    private func flight() -> PlannedFlight {
        var flight = PlannedFlight(start: now.addingTimeInterval(25 * 3_600), end: now.addingTimeInterval(27 * 3_600))
        (flight.lesson, flight.rules, flight.crew, flight.isConfirmed, flight.tailNumber) = (.privateManeuvers, .vfr, .solo, true, "SAMPLE")
        return flight
    }

    private func forecast(_ speed: Double) throws { state.stationWeather = ["KOUN": try Samples.station(now: now, taf: Samples.period(wind: 180, speed), from: now, to: now.addingTimeInterval(30 * 3_600))] }

    private func draft(_ flight: PlannedFlight) -> Frat.Draft {
        policy.frat.draft(for: flight, evidence: Frat.evidence(for: flight, state: state, fleet: nil, at: now), zone: policy.zone, at: now)
    }

    private func entry(_ row: String, _ flight: PlannedFlight) throws -> Frat.Entry { try XCTUnwrap(draft(flight).entries.first { $0.id == row }) }

    func testDraftFillsInWhatIsKnownAndCountsNothing() throws {
        try forecast(8)
        let draft = draft(flight())
        // Crew, heat index, flight type, day, visibility, ceiling, winds and crosswind.
        XCTAssertEqual(draft.count(.suggested), 8)
        XCTAssertEqual(draft.count(.open), 14)
        XCTAssertEqual(draft.score.total, 0, "a suggestion is no answer")
        XCTAssertEqual(draft.preliminary.total, 10) // solo 3 and seven ones
        for row in ["rest", "sleep", "health", "medicine", "alcohol", "stressors", "stability", "maintenance", "notams"] {
            XCTAssertNil(try entry(row, flight()).suggestion, "\(row) is only for the pilot")
        }
    }

    func testNewForecastAsksAgainAndChangesNoAnswer() throws {
        try forecast(8)
        var flight = flight()
        flight.answer(try entry("winds", flight), points: 1, at: now)
        XCTAssertEqual(try entry("winds", flight).status, .done)
        try forecast(18)
        XCTAssertEqual(try entry("winds", flight).status, .review)
        XCTAssertEqual(flight.fratAnswers["winds"]?.points, 1, "the pilot changes it, not the app")
        flight.answer(try entry("winds", flight), points: 3, at: now)
        XCTAssertEqual(try entry("winds", flight).status, .done)
        // Choosing something else than suggested is the pilot's right, as long as the facts stay.
        flight.answer(try entry("winds", flight), points: 4, at: now)
        XCTAssertEqual(try entry("winds", flight).status, .done)
        state.stationWeather = nil
        XCTAssertEqual(try entry("winds", flight).status, .review, "nothing left to back it up")
    }

    func testOldForecastSuggestsNothing() throws {
        try forecast(8)
        func found(_ hours: Double) -> [Frat.Measure: Frat.Evidence] { Frat.evidence(for: flight(), state: state, fleet: nil, at: now.addingTimeInterval(hours * 3_600)) }
        for measure in [Frat.Measure.windKt, .crosswindKt, .ceilingFt, .visibilitySM, .category] {
            XCTAssertNotNil(found(7)[measure])
            XCTAssertNil(found(9)[measure])
        }
    }

    func testPersonalAnswersCountOnlyOnTheDayOfTheFlight() throws {
        var flight = flight()
        for row in ["rest", "health", "notams"] { flight.answer(try entry(row, flight), points: 1, at: now) }
        XCTAssertEqual(draft(flight).count(.review), 3)
        XCTAssertTrue(try entry("rest", flight).isForLater)
        XCTAssertFalse(try entry("maintenance", flight).isForLater)
        let morning = flight.start.addingTimeInterval(-2 * 3_600)
        for row in ["rest", "health", "notams"] { flight.answer(try entry(row, flight), points: 1, at: morning) }
        XCTAssertEqual(draft(flight).count(.done), 3)
    }

    func testCompleteOnlyWithEveryRowConfirmed() throws {
        var flight = flight()
        let morning = flight.start.addingTimeInterval(-3_600)
        for row in policy.frat.rows { flight.answer(try entry(row.id, flight), points: 1, at: morning) }
        // Solo is suggested with 3 points. The pilot said dual, which the form allows, so the row counts as answered.
        XCTAssertTrue(draft(flight).isComplete)
        XCTAssertEqual(draft(flight).score.total, 22)
        flight.answer(try entry("stressors", flight), points: nil, at: morning)
        XCTAssertFalse(draft(flight).isComplete)
    }

    func testHoursComeFromThePilotAndGetOld() throws {
        var own = PilotExperience()
        (own.totalHours, own.typeHours, own.last90Hours, own.updated) = (99.8, 60, 25, now)
        state.experience = own
        state.familiarAirports = ["KOUN"]
        XCTAssertEqual(try ["totalTime", "hoursInType", "last90", "destination"].map { try entry($0, flight()).suggestion?.points }, [4, 4, 1, 1])
        state.experience?.updated = now.addingTimeInterval(-15 * 86_400)
        XCTAssertNil(try entry("totalTime", flight()).suggestion)
    }

    func testCrossCountryNeedsTheForecastOfBothEnds() throws {
        try forecast(8)
        var trip = flight()
        trip.destination = "KCHK"
        XCTAssertNil(try entry("ceiling", trip).suggestion)
        XCTAssertNil(try entry("winds", trip).suggestion)
        var there = try Samples.station(now: now, taf: Samples.period(wind: 180, 22), from: now, to: now.addingTimeInterval(30 * 3_600))
        there.airport = try Samples.airport(now, code: "KCHK")
        state.stationWeather?["KCHK"] = there
        XCTAssertEqual(try entry("winds", trip).suggestion?.points, 4, "the worse end counts")
    }

    func testFrontSideFollowsThePOHExample() throws {
        var profile = AircraftProfile()
        (profile.tailNumber, profile.emptyWeightLb, profile.emptyMomentLbIn) = ("SAMPLE", 1_582, 136_843)
        state.save(profile)
        var flight = flight()
        XCTAssertThrowsError(try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: policy.zone), "entries of another flight")
        state.session.plannedFlightID = flight.id
        flight.windsAloft["030"] = "2715+08"
        var here = AirportConditions()
        (here.identifier, here.elevationFt, here.altimeterInHg, here.oatC, here.runwayLengthFt) = ("KOUN", 1_000, 28.8557, 30, 2_000)
        (here.runwayMagneticDeg, here.windFromDeg, here.windSpeedKt, here.variationEastDeg) = (270, 290, 10, -10)
        (state.session.departure, state.session.destination) = (here, here)
        (state.session.pilotLb, state.session.frontPassengerLb, state.session.fuelGal, state.session.taxiFuelLb, state.session.flightBurnGal) = (180, 160, 40, 8, 20)
        (state.session.takeoffFlapsDeg, state.session.cruiseAltitudeFt, state.session.cruiseOATC) = (25, 6_000, 3)

        let sheet = try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: policy.zone)
        XCTAssertNil(sheet.loadProblem)
        XCTAssertEqual(sheet.isWithinLimits, true)
        func load(_ label: String) -> [String]? { sheet.loads.first { $0.label == label }.map { [$0.weight, $0.arm, $0.moment] } }
        XCTAssertEqual(load("Zero fuel weight"), ["1,922", "85.4", "164,213"]) // 1582 + 340; 136843 + 340 × 80.5
        XCTAssertEqual(load("Fuel"), ["240", "95.0", "22,800"])
        XCTAssertEqual(load("Ramp weight"), ["2,162", "86.5", "187,013"])
        XCTAssertEqual(load("(Taxi & take off)"), ["-8", "95.0", "-760"])
        XCTAssertEqual(load("Take off weight"), ["2,154", "86.5", "186,253"])
        XCTAssertEqual(load("Fwd & aft limits")?[1], "83.4 to 93.0") // 82 + 6.6 × 104 / 500

        func values(_ title: String) -> [String?] { sheet.blocks.first { $0.title.hasPrefix(title) }?.lines.map(\.value) ?? [] }
        XCTAssertEqual(values("Conditions").prefix(6), ["28.86 inHg", "290° at 10 kt", "2,000 ft", "9 kt", "30 °C", "5 kt"]) // 300° magnetic, 30° off
        XCTAssertEqual(values("Wind and temp"), ["2715+08", nil, nil])
        XCTAssertEqual(values("Cruise"), ["65", "114 kt", "2,470", "103 KIAS"]) // Fig. 5-23, 113 kt at ISA -15 and 116 at +30. VO: 98 + 15 × 237 / 633 = 103.6, never rounded up
        let airport = values("Airport of intended use: KOUN")
        XCTAssertEqual(airport.prefix(3), ["9 kt", "5 kt", "2,000 ft"])
        XCTAssertEqual(try feet(airport[3]), 1_360, accuracy: 5) // Tools/check_maths.py: 2,000 ft, 30 °C, 2,154 lb, 8.66 kt
        XCTAssertEqual(try feet(airport[4]), 2_040, accuracy: 8)
        XCTAssertEqual(airport[5], "Y, longer than the runway")
        XCTAssertEqual(values("Personal minimums"), [nil, nil, nil, nil], "no number of its own")
        XCTAssertTrue(FratSheet.text(sheet, draft(flight), flight: flight).hasPrefix("DRAFT"))
        // Decision 16: this landing is below the bottom of the graph in Fig. 5-41, which is 1,200 ft.
        XCTAssertEqual(sheet.warnings, ["Lndg dist, KOUN: 1,200 ft or less. The graph stops here."])

        // The label of a value from the edge of a graph, and a load outside the limits, also go on paper.
        here.windSpeedKt = 30
        (state.session.departure, state.session.destination, state.session.fuelGal, state.session.frontPassengerLb) = (here, here, 48, 350)
        let edge = try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: policy.zone)
        XCTAssertEqual(edge.isWithinLimits, false)
        XCTAssertTrue(edge.warnings.contains("Weight and balance is outside the limits."))
        let text = FratSheet.text(edge, draft(flight), flight: flight)
        XCTAssertTrue(edge.warnings.allSatisfy(text.contains))
    }

    func testDistanceFromTheEdgeOfTheGraphKeepsItsLabelOnPaper() throws {
        var profile = AircraftProfile(), flight = flight(), here = AirportConditions()
        (profile.tailNumber, profile.emptyWeightLb, profile.emptyMomentLbIn, state.session.plannedFlightID) = ("SAMPLE", 1_582, 136_843, flight.id)
        state.save(profile)
        flight.crew = .dual
        (here.identifier, here.elevationFt, here.altimeterInHg, here.oatC, here.runwayMagneticDeg, here.windFromDeg, here.windSpeedKt, here.variationEastDeg) = ("KOUN", 1_000, 28.8557, 30, 270, 280, 20, 10)
        (state.session.departure, state.session.destination, state.session.takeoffFlapsDeg) = (here, here, 25)
        (state.session.pilotLb, state.session.frontPassengerLb, state.session.fuelGal, state.session.taxiFuelLb, state.session.flightBurnGal) = (180, 160, 40, 8, 20)
        var sheet = try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: policy.zone)
        XCTAssertEqual(sheet.warnings.filter { $0.contains("Graph stops at 15 kt") }.count, 2, "takeoff and landing, 20 kt on the nose")
        XCTAssertEqual(sheet.needs, ["personal minimums", "winds aloft", "cruise", "departure distances"], "no runway length")
        // A computer forecast and an earlier altimeter setting say so, once, also on paper.
        flight.aloftForecast = AloftForecast(airport: "KOUN", time: flight.start, retrieved: now, levels: ["030": "3431+04", "060": "3435+00", "090": "3333-05"])
        here.earlierReport = Metar(station: "KOUN", raw: "", observed: now, tempC: 5, altimeterInHg: 28.8557, windSpeedKt: 6, gustKt: nil, windFromDeg: 160)
        (state.session.departure, state.session.destination) = (here, here)
        sheet = try FratSheet.front(flight, state: state, dataset: dataset, fleet: nil, zone: policy.zone)
        XCTAssertFalse(sheet.needs.contains("winds aloft"))
        XCTAssertEqual(sheet.warnings.filter { $0.contains("Open-Meteo") }.count, 1)
        XCTAssertEqual(sheet.warnings.filter { $0.contains("altimeter setting is from") }.count, 1)
        XCTAssertTrue(FratSheet.text(sheet, draft(flight), flight: flight).contains("Graph stops at 15 kt"))
    }

    private func feet(_ text: String?) throws -> Double { try XCTUnwrap(Double(XCTUnwrap(text).filter(\.isNumber))) }

    func testUsualNumbersAndNewerWeather() throws {
        try forecast(8)
        let flight = flight()
        var usual = FlightSession()
        (usual.pilotLb, usual.frontPassengerLb, usual.fuelGal, usual.takeoffFlapsDeg) = (180, 160, 40, 25)
        state.usualNumbers = UsualNumbers(usual)
        func prepare() { state.prepare(flight, weather: state.stationWeather ?? [:], policy: policy, fleet: nil, at: now) }
        prepare()
        XCTAssertEqual(state.session.pilotLb, 180)
        XCTAssertNil(state.session.frontPassengerLb, "a solo flight has nobody there")
        XCTAssertEqual([state.session.fuelGal, state.session.departure.windSpeedKt], [40, 8])
        XCTAssertFalse(state.hasNewerForecast(for: flight, weather: state.stationWeather ?? [:]))

        state.session.fuelGal = 30
        try forecast(12)
        XCTAssertTrue(state.hasNewerForecast(for: flight, weather: state.stationWeather ?? [:]))
        prepare()
        XCTAssertEqual([state.session.fuelGal, state.session.departure.windSpeedKt], [30, 12], "new wind, the pilot's fuel")

        state.session.departure.windSpeedKt = 20
        try forecast(15)
        prepare()
        XCTAssertEqual(state.session.departure.windSpeedKt, 20, "typed by the pilot")
        XCTAssertEqual(state.session.destination.windSpeedKt, 15)
    }

    func testRemindersOnlyWhenWantedAndWithoutAnswers() throws {
        try state.schedule(flight())
        XCTAssertEqual(state.reminders(at: now, zone: policy.zone, policy: policy), [])
        state.wantsReminders = true
        let found = state.reminders(at: now, zone: policy.zone, policy: policy)
        // 6 PM today, 7 AM tomorrow and 1 PM tomorrow.
        XCTAssertEqual(found.map { $0.date.timeIntervalSince(now) / 3_600 }, [9, 22, 28])
        XCTAssertEqual(state.reminders(at: now.addingTimeInterval(10 * 3_600), zone: policy.zone, policy: policy).count, 2, "nothing in the past")
    }

    func testOtherTimesStayWithinForecastAndSchoolHours() throws {
        try forecast(8)
        let engine = OutlookEngine(policy: policy, crosswindLimitKt: dataset.demonstratedCrosswindKt)
        var dual = flight()
        dual.crew = .dual
        let slots = engine.otherTimes(for: dual, weather: state.stationWeather ?? [:], minimums: [:], isStudentPilot: false, now: now)
        XCTAssertEqual(slots.first?.start, now)
        XCTAssertFalse(slots.isEmpty)
        // The forecast ends 30 hours from now. Two hours of flight and the hour after it must fit.
        XCTAssertLessThanOrEqual(try XCTUnwrap(slots.last).start, now.addingTimeInterval(27 * 3_600))
        XCTAssertFalse(slots.contains { $0.start == now.addingTimeInterval(18 * 3_600) }, "3 AM")
        XCTAssertTrue(slots.contains { $0.start == dual.start })
    }

    func testDestinationMustBeOnTheApprovedList() throws {
        let engine = OutlookEngine(policy: policy, crosswindLimitKt: 17)
        func status(_ destination: String?) -> OutlookStatus? {
            var trip = flight()
            (trip.lesson, trip.destination) = (.crossCountry, destination)
            return engine.evaluate(trip, weather: [:], minimums: [:], isStudentPilot: false, now: now).factors.first { $0.name == "Destination" }?.status
        }
        XCTAssertEqual([status("KCHK"), status("KDFW"), status(nil)], [.favorable, .unfavorable, .insufficient])
    }

    func testOlderSavedStateStillOpens() throws {
        let old = try JSONDecoder().decode(AppState.self, from: Data(#"{"profiles":[],"session":{"departure":{"identifier":"","windReference":"trueNorth"},"destination":{"identifier":"","windReference":"trueNorth"},"cruisePower":65},"appearance":"dark"}"#.utf8))
        XCTAssertNil(old.experience)
        XCTAssertNil(old.wantsReminders)
    }
}
