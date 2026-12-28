import Foundation

/// One tail number. Aircraft-type data stays in `AircraftDataset`.
public struct AircraftProfile: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var tailNumber = ""
    public var serialNumber = ""
    public var datasetID = "pa28-181-vb2960r1"
    /// From the aircraft's own record. Nil until entered: there is no generic default on purpose.
    public var emptyWeightLb: Double?
    public var emptyMomentLbIn: Double?
    public var recordDate: Date?
    /// Where weight and moment were copied from, if not from the aircraft's own record. Warned about until there is a record date.
    public var weightSource: String?
    public var rearSeatInstalled = false
    public var limitationNotes = ""
    public var notes = ""

    public init() {}

    public func duplicated() -> AircraftProfile {
        var copy = self
        copy.id = UUID()
        copy.tailNumber += " copy"
        return copy
    }
}

/// Conditions at one airport. Nil means the pilot has not entered it, which is never the same as zero.
public struct AirportConditions: Codable, Equatable, Sendable {
    public var identifier = ""
    public var elevationFt, altimeterInHg, oatC: Double?
    public var runwayMagneticDeg, windFromDeg, windSpeedKt, gustKt, variationEastDeg: Double?
    public var windReference = DirectionReference.trueNorth
    public var runwayLengthFt: Double?
    /// Where downloaded values came from. The values above are what counts, and can always be changed by hand.
    public var airport: Airport?
    public var runwayName: String?
    public var metar: Metar?
    /// The report the altimeter setting was borrowed from, because there is none from the time of the flight yet.
    public var earlierReport: Metar?

    public init() {}

    /// Goes wherever a number that uses this altimeter setting goes. Gone once the pilot enters another one.
    public var altimeterNote: String? {
        guard let earlierReport, earlierReport.altimeterInHg == altimeterInHg else { return nil }
        return "The altimeter setting is from the \(earlierReport.observed.formatted(date: .omitted, time: .shortened)) report, not from the time of the flight. Update it before you go."
    }

    public func pressureAltitudeFt() throws -> Double {
        guard let elevationFt else { throw PerformanceError.missingData("Enter elevation and altimeter setting.") }
        guard let altimeterInHg else { throw PerformanceError.missingData("Enter the altimeter setting. No forecast has one.") }
        return try Atmosphere.pressureAltitude(elevationFt: elevationFt, altimeterInHg: altimeterInHg)
    }

    public func windComponents(gust: Bool = false) throws -> WindComponents {
        guard let runwayMagneticDeg, let windFromDeg, let speed = gust ? gustKt : windSpeedKt else {
            throw PerformanceError.missingData("Enter runway heading, wind direction and \(gust ? "gust" : "wind") speed.")
        }
        return try Wind.components(
            runwayMagneticDeg: runwayMagneticDeg, windFromDeg: windFromDeg, windReference: windReference,
            variationEastDeg: variationEastDeg, speedKt: speed)
    }
}

/// The flight being planned, shared by every calculator.
public struct FlightSession: Codable, Equatable, Sendable {
    public var departure = AirportConditions()
    public var destination = AirportConditions()
    public var pilotLb, frontPassengerLb, rearPassengerLb, fuelGal, taxiFuelLb, flightBurnGal: Double?
    public var cruiseAltitudeFt, cruiseOATC: Double?
    public var cruisePower = 65
    public var takeoffFlapsDeg: Int?
    /// Headwind is positive, tailwind negative.
    public var tripDistanceNm, cruiseHeadwindKt: Double?
    /// The pilot's own choice. A new flight starts at the owner's 45 minutes (decision 19).
    public var reserveMinutes: Double? = 45
    /// The pilot's own margin on top of the POH distance.
    public var distanceMarginPercent: Double?
    /// The flight on the schedule these entries belong to.
    public var plannedFlightID: UUID?
    /// The two airports as the forecast filled them in. Equal to the ones above until the pilot changes something.
    var filledDeparture, filledDestination: AirportConditions?

    public init() {}

    /// Empty seats count as zero. The pilot, fuel, taxi fuel and burn must be entered.
    public func loading() throws -> Loading {
        guard let pilotLb, let fuelGal, let taxiFuelLb, let flightBurnGal else {
            throw PerformanceError.missingData("Enter pilot weight, fuel, taxi fuel and flight fuel burn.")
        }
        return Loading(frontSeatsLb: pilotLb + (frontPassengerLb ?? 0), rearSeatLb: rearPassengerLb ?? 0,
                       fuelGal: fuelGal, taxiFuelLb: taxiFuelLb, flightBurnGal: flightBurnGal)
    }
}

public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

/// Saved by name, so never rename or remove one.
public enum Accent: String, Codable, CaseIterable, Sendable { case blue, crimson, orange, green, purple }

/// A section of the dashboard. Saved by name, so never rename or remove one.
public enum DashboardSection: String, Codable, CaseIterable, Sendable {
    case aircraft, departure, destination, travel, fuel
}

/// A flight put aside to open again. Results are worked out anew each time.
public struct SavedFlight: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name: String
    public var saved: Date
    public var profileID: UUID?
    public var session: FlightSession
}

/// What the pilot's flights usually start with. Chosen by the pilot, and always to be checked against the real aircraft.
public struct UsualNumbers: Codable, Equatable, Sendable {
    public var pilotLb, frontPassengerLb, fuelGal, taxiFuelLb, flightBurnGal, cruiseAltitudeFt: Double?
    public var takeoffFlapsDeg: Int?
    public var cruisePower: Int

    public init(_ session: FlightSession) {
        (pilotLb, frontPassengerLb, fuelGal) = (session.pilotLb, session.frontPassengerLb, session.fuelGal)
        (taxiFuelLb, flightBurnGal, cruiseAltitudeFt) = (session.taxiFuelLb, session.flightBurnGal, session.cruiseAltitudeFt)
        (takeoffFlapsDeg, cruisePower) = (session.takeoffFlapsDeg, session.cruisePower)
    }
}

/// Copied from the logbook by the pilot. Never counted up from scheduled flights.
public struct PilotExperience: Codable, Equatable, Sendable {
    public var totalHours, typeHours, last90Hours: Double?
    public var updated: Date?

    public init() {}

    /// This app's own choice: after two weeks the numbers have to be looked at again.
    public func isOld(at now: Date) -> Bool { updated.map { now.timeIntervalSince($0) > 14 * 86_400 } ?? true }
}

/// Everything saved on the device.
public struct AppState: Codable, Equatable, Sendable {
    public var profiles: [AircraftProfile] = []
    public var defaultProfileID, selectedProfileID: UUID?
    public var session = FlightSession()
    public var appearance = Appearance.dark
    /// Nil is blue.
    public var accent: Accent?
    /// General notes put away with "Got it", each tied to the dataset it was about.
    public var acknowledgedNotes: [String]?
    /// What a new flight starts with. No reserve means it is asked for.
    public var defaultMarginPercent: Double?
    public var defaultReserveMinutes: Double? = 45
    public var dashboardOrder: [DashboardSection]?
    public var savedFlights: [SavedFlight]?
    public var largerSliderSteps: Bool?
    /// Newest first. Also used when there is no connection.
    public var recentAirports: [Airport]?
    /// Get new reports by itself when the app opens.
    public var refreshesWeather: Bool?
    public var usesFahrenheit, usesHectopascals: Bool?
    // The schedule. Use `plannedFlights` to read it.
    var flights: [PlannedFlight]?
    /// Chosen by the pilot over the next one in time.
    public var focusedFlightID: UUID?
    /// What the pilot confirmed for a reservation's title, used the next time.
    var lessonMemory: [String: LessonGuess]?
    /// Calendar entries the pilot removed.
    var ignoredEvents: [String]?
    public var calendarID: String?
    public var importsEveryEvent: Bool?
    public var lastCalendarRefresh: Date?
    /// By airport code. Used without a connection, always with its age.
    public var stationWeather: [String: StationWeather]?
    /// By `MinimumsProfile`.
    public var minimums: [String: PersonalMinimums]?
    /// Nil until the pilot says so, because a student pilot has stricter rules.
    public var isStudentPilot: Bool?
    public var homeAirport: String?
    public var usualNumbers: UsualNumbers?
    public var experience: PilotExperience?
    /// Airports the pilot called familiar.
    public var familiarAirports: [String]?
    /// Nil until the pilot was asked.
    public var wantsReminders: Bool?
    public var usualFlightHours: Double?

    public init() {}

    /// The pilot's order, with any section it does not mention at the end.
    public var dashboardSections: [DashboardSection] {
        let chosen = dashboardOrder ?? []
        return chosen + DashboardSection.allCases.filter { !chosen.contains($0) }
    }

    /// Aircraft, flights, the calendar connection and the pilot's own minimums stay.
    public mutating func resetPreferences() {
        var fresh = AppState()
        (fresh.profiles, fresh.selectedProfileID, fresh.session) = (profiles, selectedProfileID, session)
        (fresh.savedFlights, fresh.recentAirports, fresh.stationWeather) = (savedFlights, recentAirports, stationWeather)
        (fresh.flights, fresh.focusedFlightID, fresh.lessonMemory, fresh.ignoredEvents) = (flights, focusedFlightID, lessonMemory, ignoredEvents)
        (fresh.calendarID, fresh.importsEveryEvent, fresh.lastCalendarRefresh) = (calendarID, importsEveryEvent, lastCalendarRefresh)
        (fresh.minimums, fresh.isStudentPilot, fresh.experience, fresh.familiarAirports) = (minimums, isStudentPilot, experience, familiarAirports)
        (fresh.wantsReminders, fresh.usualNumbers) = (wantsReminders, usualNumbers)
        self = fresh
    }

    public mutating func startNewFlight() {
        session = FlightSession()
        session.distanceMarginPercent = defaultMarginPercent
        session.reserveMinutes = defaultReserveMinutes
    }

    public mutating func saveFlight(named name: String, at date: Date) {
        savedFlights = [SavedFlight(name: name, saved: date, profileID: selectedProfileID, session: session)] + (savedFlights ?? [])
    }

    public mutating func remember(_ airport: Airport) {
        recentAirports = Array(([airport] + (recentAirports ?? []).filter { $0.id != airport.id }).prefix(20))
    }

    public mutating func open(_ flight: SavedFlight) {
        session = flight.session
        // Its aircraft may have been deleted since. Then none is selected, never another one.
        selectedProfileID = profiles.first { $0.id == flight.profileID }?.id
    }

    public var selectedProfile: AircraftProfile? { profiles.first { $0.id == selectedProfileID } }

    public func hasAcknowledged(_ note: String, _ dataset: AircraftDataset) -> Bool {
        acknowledgedNotes?.contains(Self.key(note, dataset)) ?? false
    }

    public mutating func acknowledge(_ note: String, _ dataset: AircraftDataset) {
        if !hasAcknowledged(note, dataset) { acknowledgedNotes = (acknowledgedNotes ?? []) + [Self.key(note, dataset)] }
    }

    private static func key(_ note: String, _ dataset: AircraftDataset) -> String { "\(dataset.fingerprint ?? 0) \(note)" }

    public mutating func save(_ profile: AircraftProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        if selectedProfile == nil { selectedProfileID = profile.id }
    }

    public mutating func deleteProfile(_ id: UUID) {
        profiles.removeAll { $0.id == id }
        if defaultProfileID == id { defaultProfileID = nil }
        // Falls back to the default or to nothing, never silently to some other aircraft.
        if selectedProfileID == id { selectedProfileID = defaultProfileID }
    }
}
