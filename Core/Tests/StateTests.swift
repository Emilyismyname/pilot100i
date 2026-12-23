import XCTest
@testable import PerformanceCore

final class StateTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testStateSurvivesRelaunch() throws {
        let store = StateStore(url: folder.appendingPathComponent("state.json"))
        XCTAssertEqual(try store.load().state, AppState())
        var state = AppState(), profile = AircraftProfile()
        profile.tailNumber = "N100PA"
        profile.emptyWeightLb = 1_600.5
        profile.recordDate = Date(timeIntervalSince1970: 1_700_000_000.123)
        state.save(profile)
        state.session.departure.oatC = -3.5
        try store.save(state)
        let loaded = try store.load()
        XCTAssertEqual(loaded.state, state)
        XCTAssertNil(loaded.problem)
    }

    func testFlightSavedBeforeFuelPlanningStillLoads() throws {
        var saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(FlightSession())) as! [String: Any]
        XCTAssertEqual(saved.removeValue(forKey: "reserveMinutes") as? Double, 45)
        let old = try JSONDecoder().decode(FlightSession.self, from: JSONSerialization.data(withJSONObject: saved))
        XCTAssertNil(old.reserveMinutes, "asks for a reserve instead of assuming one")
    }

    func testNewFlightStartsWithThePilotsDefaults() {
        var state = AppState()
        state.session.pilotLb = 180
        state.startNewFlight()
        XCTAssertEqual(state.session, FlightSession())
        state.defaultMarginPercent = 50
        state.defaultReserveMinutes = nil
        state.startNewFlight()
        XCTAssertEqual(state.session.distanceMarginPercent, 50)
        XCTAssertNil(state.session.reserveMinutes)
    }

    func testSavedFlightComesBackWithItsAircraftOrNone() throws {
        let store = StateStore(url: folder.appendingPathComponent("state.json"))
        var state = AppState(), first = AircraftProfile(), second = AircraftProfile()
        first.tailNumber = "N1"
        second.tailNumber = "N2"
        state.save(first)
        state.save(second)
        state.session.fuelGal = 30
        state.saveFlight(named: "KOUN to KCHK", at: Date(timeIntervalSince1970: 1_700_000_000))
        try store.save(state)
        state = try store.load().state
        let flight = try XCTUnwrap(state.savedFlights?.first)
        state.startNewFlight()
        state.selectedProfileID = second.id
        state.open(flight)
        XCTAssertEqual(state.session.fuelGal, 30)
        XCTAssertEqual(state.selectedProfile, first)
        state.deleteProfile(first.id)
        state.selectedProfileID = second.id
        state.open(flight)
        XCTAssertNil(state.selectedProfile, "must not jump to another aircraft on its own")
    }

    func testDashboardOrderAndReset() {
        var state = AppState()
        XCTAssertEqual(state.dashboardSections, DashboardSection.allCases)
        state.dashboardOrder = [.fuel, .aircraft] // as if saved before the other sections existed
        XCTAssertEqual(state.dashboardSections, [.fuel, .aircraft, .departure, .destination, .travel])
        state.save(AircraftProfile())
        state.session.fuelGal = 30
        state.saveFlight(named: "A", at: .now)
        let before = state
        state.resetPreferences()
        XCTAssertNil(state.dashboardOrder)
        XCTAssertEqual(state.profiles, before.profiles)
        XCTAssertEqual(state.selectedProfileID, before.selectedProfileID)
        XCTAssertEqual(state.session, before.session)
        XCTAssertEqual(state.savedFlights, before.savedFlights)
    }

    func testEntryUnits() {
        var state = AppState()
        XCTAssertEqual(DisplayUnit.of("°C", state).shown(15), 15)
        state.usesFahrenheit = true
        state.usesHectopascals = true
        let temperature = DisplayUnit.of("°C", state), pressure = DisplayUnit.of("inHg", state)
        XCTAssertEqual(temperature.shown(15), 59, accuracy: 1e-9) // ICAO sea level
        XCTAssertEqual(temperature.stored(-40), -40)
        XCTAssertEqual(temperature.stored(122), 50)
        XCTAssertEqual(temperature.shownDifference(10), 18)
        XCTAssertEqual(pressure.shown(29.9213), 1_013.25, accuracy: 0.01)
        XCTAssertEqual(pressure.stored(1_013.25), 29.9213, accuracy: 0.0001)
        XCTAssertEqual(DisplayUnit.of("ft", state).stored(0.1), 0.1)
    }

    func testUnreadableFileIsKept() throws {
        let store = StateStore(url: folder.appendingPathComponent("state.json"))
        try store.save(AppState())
        try Data("not json".utf8).write(to: store.url)
        let loaded = try store.load()
        XCTAssertEqual(loaded.state, AppState())
        XCTAssertNotNil(loaded.problem)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(try Data(contentsOf: files[0]), Data("not json".utf8))
    }

    func testAcknowledgedNotesStayAwayUntilTheDataChanges() throws {
        let store = StateStore(url: folder.appendingPathComponent("state.json"))
        var dataset = try AircraftDataset.bundled(), state = AppState()
        XCTAssertNotNil(dataset.fingerprint)
        XCTAssertEqual(dataset.fingerprint, try AircraftDataset.bundled().fingerprint)
        XCTAssertFalse(state.hasAcknowledged("a", dataset))
        state.acknowledge("a", dataset)
        try store.save(state)
        let loaded = try store.load().state
        XCTAssertTrue(loaded.hasAcknowledged("a", dataset))
        XCTAssertFalse(loaded.hasAcknowledged("b", dataset))
        dataset.fingerprint = 1
        XCTAssertFalse(loaded.hasAcknowledged("a", dataset))
    }

    func testProfileSelection() {
        var state = AppState(), first = AircraftProfile(), second = AircraftProfile()
        first.tailNumber = "N1"
        second.tailNumber = "N2"
        state.save(first)
        state.save(second)
        XCTAssertEqual(state.selectedProfile, first)
        state.deleteProfile(first.id)
        XCTAssertNil(state.selectedProfile, "must not jump to another aircraft on its own")
        first.tailNumber = "N3"
        XCTAssertNotEqual(first.duplicated().id, first.id)
    }

    func testFleetAircraftWarnUntilCheckedAgainstTheRecord() throws {
        let fleet = try Fleet.bundled(), dataset = try AircraftDataset.bundled()
        XCTAssertEqual(fleet.aircraft.count, 28)
        XCTAssertEqual(Set(fleet.aircraft.map(\.tailNumber)).count, 28)
        let loading = Loading(frontSeatsLb: 340, rearSeatLb: 100, fuelGal: 20, taxiFuelLb: 8, flightBurnGal: 0)
        for plane in fleet.aircraft {
            var profile = fleet.profile(plane)
            XCTAssertEqual(try WeightAndBalance.evaluate(dataset, profile: profile, loading: loading).trace.warnings.count, 1, plane.number)
            profile.recordDate = .now
            XCTAssertEqual(try WeightAndBalance.evaluate(dataset, profile: profile, loading: loading).trace.warnings, [], plane.number)
        }
        let first = fleet.profile(fleet.aircraft[0]) // as listed in Flight Schedule Pro, with its arm of 87.409 in
        XCTAssertEqual(first.tailNumber, "N240U")
        XCTAssertEqual(try XCTUnwrap(first.emptyMomentLbIn) / XCTUnwrap(first.emptyWeightLb), 87.409, accuracy: 0.002)
    }

    func testMissingEntriesAreNeverTreatedAsZero() {
        XCTAssertThrowsError(try AirportConditions().pressureAltitudeFt())
        XCTAssertThrowsError(try AirportConditions().windComponents())
        XCTAssertThrowsError(try FlightSession().loading())
    }

    func testDatasetIsTraceableAndNotYetVerified() throws {
        let dataset = try AircraftDataset.bundled()
        XCTAssertEqual(dataset.document, "VB-2960")
        XCTAssertEqual(dataset.verification, .unverified)
        XCTAssertEqual(dataset.cruise.map(\.percentPower), [55, 65, 75])
        XCTAssertThrowsError(try AircraftDataset.bundled("no-such-aircraft"))
    }
}
