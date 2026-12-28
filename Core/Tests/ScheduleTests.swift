import XCTest
@testable import PerformanceCore

final class ScheduleTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-23T18:00:00Z")!
    private var fleet: Fleet!

    override func setUpWithError() throws { fleet = try Fleet.bundled() }

    private func hours(_ value: Double) -> Date { now.addingTimeInterval(value * 3_600) }
    private func event(_ id: String, _ title: String, _ start: Double, notes: String = "", canceled: Bool = false) -> CalendarEvent {
        CalendarEvent(id: id, title: title, notes: notes, start: hours(start), end: hours(start + 2), isCanceled: canceled)
    }
    @discardableResult
    private func merge(_ state: inout AppState, _ events: [CalendarEvent]) -> Int { state.merge(events, from: now, to: hours(24 * 60), fleet: fleet, at: now) }

    func testImportFindsAircraftLessonAndCrew() throws {
        var state = AppState()
        let skipped = merge(&state, [event("a", "Commercial maneuvers dual, N240U", 24), event("b", "Dentist", 3), event("c", "Redbird sim", 5), event("d", "Solo pattern", 48, notes: "Aircraft OUA15")])
        XCTAssertEqual(skipped, 1, "the dentist is not a flight")
        XCTAssertEqual(state.plannedFlights.map(\.lesson), [.simulator, .commercialManeuvers, .pattern])
        let flight = try XCTUnwrap(state.nextFlight(at: now))
        XCTAssertEqual(flight.calendarEventID, "a", "the simulator comes first but is no flight")
        XCTAssertEqual(flight.tailNumber, "N240U")
        XCTAssertEqual(flight.crew, .dual)
        XCTAssertFalse(flight.isConfirmed, "a guess waits for the pilot")
        XCTAssertEqual(state.plannedFlights.last?.tailNumber, "N240U", "OUA15 in the fleet list")
    }

    func testSameCalendarTwiceChangesNothing() {
        var state = AppState()
        let events = [event("a", "Dual flight", 24)]
        merge(&state, events)
        let before = state
        merge(&state, events)
        XCTAssertEqual(state, before)
    }

    func testRescheduleKeepsWhatStillHolds() throws {
        var state = AppState()
        merge(&state, [event("a", "Dual flight N240U", 24)])
        var flight = state.plannedFlights[0]
        flight.doneTasks = [.weatherBriefing, .weightAndBalance, .lesson]
        flight.fratAnswers = ["ceiling": 1, "totalTime": 4, "variant": 1].mapValues { FratAnswer(points: $0, date: now) }
        flight.practiceArea = 11
        state[flight: flight.id] = flight

        merge(&state, [event("a", "Dual flight N240U", 30)])
        flight = state.plannedFlights[0]
        XCTAssertEqual(flight.start, hours(30))
        XCTAssertEqual(flight.doneTasks, [.weightAndBalance, .lesson], "a new time only affects the weather")
        XCTAssertEqual(flight.fratAnswers.mapValues(\.points), ["totalTime": 4, "variant": 1])
        XCTAssertEqual(flight.practiceArea, 11)
        XCTAssertEqual(flight.changes.count, 1)

        merge(&state, [event("a", "Dual flight N55555", 30)])
        flight = state.plannedFlights[0]
        XCTAssertEqual(flight.tailNumber, "N55555")
        XCTAssertEqual(flight.doneTasks, [.lesson], "another aircraft needs its own weight and balance")
        XCTAssertEqual(flight.fratAnswers.mapValues(\.points), ["totalTime": 4])
    }

    func testCanceledAndMissingEventsAreMarkedAndNeverDeleted() {
        var state = AppState()
        merge(&state, [event("a", "Dual flight", 24), event("b", "Solo flight", 48)])
        merge(&state, [event("a", "Dual flight", 24, canceled: true)])
        XCTAssertEqual(state.plannedFlights.map(\.isGoneFromCalendar), [true, true])
        XCTAssertNil(state.nextFlight(at: now))
        merge(&state, [event("b", "Solo flight", 48)])
        XCTAssertEqual(state.nextFlight(at: now)?.calendarEventID, "b")
    }

    func testRemovedFlightStaysAway() {
        var state = AppState()
        merge(&state, [event("a", "Dual flight", 24)])
        state.remove(state.plannedFlights[0])
        merge(&state, [event("a", "Dual flight", 24)])
        XCTAssertEqual(state.plannedFlights, [])
    }

    func testCalendarLinksToFlightGivenToSiri() throws {
        var state = AppState(), spoken = PlannedFlight(start: hours(24), end: hours(26))
        (spoken.lesson, spoken.crew, spoken.rules, spoken.isConfirmed) = (.holding, .dual, .ifr, true)
        try state.schedule(spoken)
        XCTAssertThrowsError(try state.schedule(PlannedFlight(start: hours(24), end: hours(26))), "asked twice")
        XCTAssertThrowsError(try state.schedule(PlannedFlight(start: hours(30), end: hours(30))))
        merge(&state, [event("a", "Dual flight N240U", 24)])
        XCTAssertEqual(state.plannedFlights.count, 1)
        XCTAssertEqual(state.plannedFlights[0].lesson, .holding)
        XCTAssertTrue(state.plannedFlights[0].isConfirmed)
        XCTAssertEqual(state.plannedFlights[0].tailNumber, "N240U")
    }

    func testConfirmedLessonIsRemembered() {
        var state = AppState()
        merge(&state, [event("a", "FLT 3223 dual", 24)])
        var flight = state.plannedFlights[0]
        (flight.lesson, flight.rules, flight.isConfirmed) = (.approaches, .ifr, true)
        state[flight: flight.id] = flight
        state.confirm(flight)
        merge(&state, [event("a", "FLT 3223 dual", 24), event("b", "FLT 3223 dual", 72)])
        XCTAssertEqual(state.plannedFlights.map(\.lesson), [.approaches, .approaches])
        XCTAssertTrue(state.plannedFlights[1].isConfirmed)
    }

    func testNextFlightAndClosing() throws {
        var state = AppState()
        let past = PlannedFlight(start: hours(-3), end: hours(-1)), running = PlannedFlight(start: hours(-1), end: hours(1)), later = PlannedFlight(start: hours(5), end: hours(7))
        for flight in [later, past, running] { try state.schedule(flight) }
        XCTAssertEqual(state.nextFlight(at: now)?.id, running.id)
        XCTAssertEqual(state.flightsToClose(at: now).map(\.id), [past.id], "flown or not is the pilot's to say")
        state.focusedFlightID = later.id
        XCTAssertEqual(state.nextFlight(at: now)?.id, later.id)
        state[flight: later.id]?.fratAnswers = ["health": FratAnswer(points: 3, date: now)]
        state[flight: later.id]?.finish(.canceledWeather)
        XCTAssertEqual(state.nextFlight(at: now)?.id, running.id)
        XCTAssertEqual(state[flight: later.id]?.fratAnswers, [:], "health answers are not kept")
    }

    func testPreparingFillsForecastAndSavesTheOldFlight() throws {
        var state = AppState(), flight = PlannedFlight(start: hours(20), end: hours(22))
        flight.tailNumber = "N240U"
        flight.crew = .solo
        try state.schedule(flight)
        state.session.pilotLb = 180
        state.session.fuelGal = 30
        let station = try Samples.station(now: now, taf: Samples.period(wind: 200, 12, gust: 18), from: now, to: hours(30))
        state.prepare(flight, weather: ["KOUN": station], policy: try SchoolPolicy.bundled(), fleet: fleet, at: now)
        XCTAssertEqual(state.savedFlights?.first?.session.fuelGal, 30)
        XCTAssertNil(state.session.fuelGal)
        XCTAssertEqual(state.session.pilotLb, 180)
        XCTAssertEqual(state.session.reserveMinutes, 60, "OU solo reserve, procedures p. 28")
        XCTAssertEqual(state.selectedProfile?.tailNumber, "N240U")
        XCTAssertEqual(state.session.departure.windSpeedKt, 12)
        XCTAssertEqual(state.session.departure.oatC, 10)
        XCTAssertEqual(state.session.departure.runwayName, "21", "200° true is 16° off 216° and 20° off 180°")
        XCTAssertNil(state.session.departure.altimeterInHg, "no forecast has an altimeter setting")
        state.session.fuelGal = 40
        state.prepare(flight, weather: [:], policy: nil, fleet: fleet, at: now)
        XCTAssertEqual(state.session.fuelGal, 40, "opening it again keeps the entries")
        flight.tailNumber = "N440U"
        state.prepare(flight, weather: [:], policy: nil, fleet: fleet, at: now)
        XCTAssertEqual(state.selectedProfile?.tailNumber, "N440U", "another aircraft was assigned")
        flight.tailNumber = nil
        flight.id = UUID()
        state.prepare(flight, weather: [:], policy: nil, fleet: fleet, at: now)
        XCTAssertNil(state.selectedProfile, "unknown aircraft, no weights")

        // Two days ahead only the general forecast is there.
        var far = PlannedFlight(start: hours(50), end: hours(52)), early = station
        early.hours = early.hours.map { var hour = $0; (hour.windFromDeg, hour.windSpeedKt, hour.gustKt) = (180, 9, 14); return hour }
        far.tailNumber = "N240U"
        state.prepare(far, weather: ["KOUN": early], policy: nil, fleet: fleet, at: now)
        XCTAssertEqual([state.session.departure.windFromDeg, state.session.departure.windSpeedKt, state.session.departure.gustKt], [180, 9, 14])
        XCTAssertEqual(state.session.departure.runwayName, "18")
    }

    func testAltimeterFromTheNewestReportOfTheDayIsLabelled() throws {
        var state = AppState(), station = try Samples.station(now: now, taf: Samples.period(), from: now, to: hours(30))
        station.metar = Metar(station: "KOUN", raw: "", observed: now, tempC: 5, altimeterInHg: 30.22, windSpeedKt: 6, gustKt: nil, windFromDeg: 160)
        // Starts within an hour of the report, ends three hours after it. 9 AM to noon in Norman.
        let soon = PlannedFlight(start: hours(0.5), end: hours(3))
        state.prepare(soon, weather: ["KOUN": station], policy: nil, fleet: nil, at: now)
        XCTAssertEqual([state.session.departure.altimeterInHg, state.session.destination.altimeterInHg], [30.22, 30.22])
        XCTAssertNil(state.session.departure.altimeterNote)
        XCTAssertEqual(state.session.destination.altimeterNote?.contains("not from the time of the flight"), true)
        XCTAssertEqual(state.session.destination.windSpeedKt, 8, "wind still comes from the forecast")
        XCTAssertEqual(try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state)), state)
        state.session.destination.altimeterInHg = 30.1
        XCTAssertNil(state.session.destination.altimeterNote, "typed by the pilot")
        let tomorrow = PlannedFlight(start: hours(20), end: hours(22))
        state.prepare(tomorrow, weather: ["KOUN": station], policy: nil, fleet: nil, at: now)
        XCTAssertNil(state.session.departure.altimeterInHg, "a report from another day is too old")
        XCTAssertThrowsError(try state.session.departure.pressureAltitudeFt()) { XCTAssertEqual($0.localizedDescription, "Enter the altimeter setting. No forecast has one.") }
    }

    func testOldSavedDataStillLoadsAndResetKeepsFlights() throws {
        var saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppState())) as! [String: Any]
        saved["appearance"] = "system"
        XCTAssertNil(saved["flights"])
        var state = try JSONDecoder().decode(AppState.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertEqual(state.plannedFlights, [])
        merge(&state, [event("a", "Dual flight", 24)])
        state.minimums = ["solo": PersonalMinimums()]
        state.stationWeather = ["KOUN": try Samples.station(now: now, taf: Samples.period(), from: now, to: hours(24))]
        XCTAssertEqual(try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(state)), state)
        let flights = state.plannedFlights
        state.resetPreferences()
        XCTAssertEqual(state.plannedFlights, flights)
        XCTAssertNotNil(state.minimums)
        state.disconnectCalendar()
        XCTAssertEqual(state.plannedFlights, [])
    }

    func testChecklistFollowsTheLesson() {
        var flight = PlannedFlight(start: now, end: now)
        flight.lesson = .commercialManeuvers
        XCTAssertTrue(flight.tasks.contains(.practiceArea))
        XCTAssertFalse(flight.tasks.contains(.flightPlan))
        (flight.lesson, flight.rules) = (.instrumentCrossCountry, .ifr)
        XCTAssertFalse(flight.tasks.contains(.practiceArea))
        XCTAssertTrue(Set(flight.tasks).isSuperset(of: [.flightPlan, .approachMinimums, .fuelStop]))
    }
}
