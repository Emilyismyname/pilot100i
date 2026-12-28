import Foundation

/// One calendar entry, free of the calendar software so it can be tested.
public struct CalendarEvent: Equatable, Sendable {
    public var id, title: String
    public var notes = ""
    public var start, end: Date
    public var isAllDay = false
    public var isCanceled = false

    public init(id: String, title: String, notes: String = "", start: Date, end: Date, isAllDay: Bool = false, isCanceled: Bool = false) {
        (self.id, self.title, self.notes, self.start, self.end) = (id, title, notes, start, end)
        (self.isAllDay, self.isCanceled) = (isAllDay, isCanceled)
    }
}

/// What a reservation's text hints at. Only a suggestion until the pilot confirms it.
public struct LessonGuess: Codable, Equatable, Sendable {
    public var lesson: Lesson?
    public var rules: FlightRules?
    public var crew: Crew?

    public init(lesson: Lesson? = nil, rules: FlightRules? = nil, crew: Crew? = nil) { (self.lesson, self.rules, self.crew) = (lesson, rules, crew) }

    /// The exact text Flight Schedule Pro writes is not documented, so this only looks for common words.
    public static func from(_ text: String) -> LessonGuess {
        let words = " " + text.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined()
            .split(separator: " ").joined(separator: " ") + " "
        func has(_ options: String...) -> Bool { options.contains { words.contains(" \($0) ") } }
        let isCrossCountry = has("cross country", "crosscountry", "xc", "x c", "xcountry")
        let isInstrument = has("instrument", "ifr")
        var guess = LessonGuess()
        guess.lesson =
            if has("sim", "simulator", "aatd", "redbird", "frasca", "ftd") { .simulator }
            else if has("ground", "oral", "briefing only") { .ground }
            else if has("checkride", "check ride", "practical test") { .checkride }
            else if has("stage check", "stagecheck") { .stageCheck }
            else if isCrossCountry { isInstrument ? .instrumentCrossCountry : .crossCountry }
            else if has("approach", "approaches") || isInstrument { .approaches }
            else if has("hold", "holds", "holding") { .holding }
            else if has("pattern", "touch and go", "touch and goes", "landings") { .pattern }
            else if has("commercial") { .commercialManeuvers }
            else if has("private", "primary") { .privateManeuvers }
            else { nil }
        guess.crew = has("solo") ? .solo : has("dual") ? .dual : nil
        // An instrument lesson can be flown under either rule, so that is left open.
        if let lesson = guess.lesson, [.pattern, .crossCountry, .commercialManeuvers, .privateManeuvers].contains(lesson) { guess.rules = .vfr }
        return guess
    }
}

extension Fleet {
    /// Finds a registration, or the school's own number such as OUA15 or Crimson 15.
    func tailNumber(in text: String) -> String? {
        let text = text.uppercased()
        if let match = text.firstMatch(of: #/\bN[1-9][0-9]{0,4}[A-Z]{0,2}\b/#) { return String(match.output) }
        guard let match = text.firstMatch(of: #/\b(?:OUA|CRIMSON|CRM)[ -]?([0-9]{1,2})\b/#) else { return nil }
        return aircraft.first { $0.number == "OUA\(match.output.1)" }?.tailNumber
    }
}

extension AppState {
    public var plannedFlights: [PlannedFlight] { (flights ?? []).sorted { $0.start < $1.start } }

    /// The flight to prepare for: the one the pilot picked, or else the next one in an aircraft that has not ended.
    public func nextFlight(at now: Date) -> PlannedFlight? {
        let upcoming = plannedFlights.filter { $0.isActive && $0.end > now }
        return upcoming.first { $0.id == focusedFlightID } ?? upcoming.first(where: \.isInAircraft)
    }

    /// Ended without a word on how it went. The end of its time does not mean it was flown.
    public func flightsToClose(at now: Date) -> [PlannedFlight] { plannedFlights.filter { $0.isActive && $0.end <= now } }

    public subscript(flight id: UUID) -> PlannedFlight? {
        get { flights?.first { $0.id == id } }
        set {
            guard let newValue else { flights?.removeAll { $0.id == id }; return }
            if let index = flights?.firstIndex(where: { $0.id == id }) { flights?[index] = newValue } else { flights = (flights ?? []) + [newValue] }
        }
    }

    /// Adds a flight entered by hand. A second one at the same time is refused, so asking Siri twice adds one flight.
    public mutating func schedule(_ flight: PlannedFlight) throws {
        guard flight.end > flight.start else { throw PerformanceError.invalid("The flight must end after it starts.") }
        if let other = plannedFlights.first(where: { $0.isActive && $0.id != flight.id && abs($0.start.timeIntervalSince(flight.start)) < 15 * 60 }) {
            throw PerformanceError.invalid("There is already a flight at that time: \(other.name).")
        }
        self[flight: flight.id] = flight
    }

    public mutating func confirm(_ flight: PlannedFlight) {
        guard !flight.title.isEmpty else { return }
        lessonMemory = (lessonMemory ?? [:]).merging([flight.title: LessonGuess(lesson: flight.lesson, rules: flight.rules, crew: flight.crew)]) { $1 }
    }

    /// Removing a calendar flight also keeps it from coming back with the next refresh.
    public mutating func remove(_ flight: PlannedFlight) {
        if let event = flight.calendarEventID { ignoredEvents = (ignoredEvents ?? []) + [event] }
        self[flight: flight.id] = nil
    }

    /// Brings the schedule in line with the calendar and returns how many entries did not look like a flight.
    /// Nothing the pilot entered is overwritten, and nothing is ever deleted.
    @discardableResult
    public mutating func merge(_ events: [CalendarEvent], from: Date, to: Date, fleet: Fleet?, at now: Date) -> Int {
        var skipped = 0
        var seen: Set<String> = []
        for event in events where !event.isAllDay && !(ignoredEvents ?? []).contains(event.id) && event.end > event.start {
            let text = event.title + "\n" + event.notes
            let tail = fleet?.tailNumber(in: text)
            let guess = lessonMemory?[event.title] ?? LessonGuess.from(text)
            let known = flights?.first { $0.calendarEventID == event.id }
            guard known != nil || importsEveryEvent == true || tail != nil || guess.lesson != nil || LessonGuess.mentionsFlying(text) else { skipped += 1; continue }
            if event.isCanceled { continue } // not seen, so a known one is marked below
            seen.insert(event.id)
            // The same flight entered by hand, for example with Siri, is linked and not added twice.
            let twin = known ?? plannedFlights.first { $0.calendarEventID == nil && $0.isActive && abs($0.start.timeIntervalSince(event.start)) < 15 * 60 }
            var flight = twin ?? PlannedFlight(start: event.start, end: event.end)
            let old = flight
            (flight.calendarEventID, flight.title, flight.start, flight.end) = (event.id, event.title, event.start, event.end)
            flight.notes = event.notes.isEmpty ? flight.notes : event.notes
            flight.isGoneFromCalendar = false
            if let tail { flight.tailNumber = tail }
            if twin == nil || (known != nil && old.title != event.title) {
                (flight.lesson, flight.rules, flight.crew) = (guess.lesson, guess.rules, guess.crew)
                flight.isConfirmed = lessonMemory?[event.title] != nil && guess.lesson != nil && guess.rules != nil && guess.crew != nil
            }
            if twin != nil { flight.noteChanges(from: old, at: now) }
            if old.isGoneFromCalendar { flight.change("It is back in the calendar.", at: now, undoing: []) }
            if flight != old || twin == nil { self[flight: flight.id] = flight }
            if session.plannedFlightID == flight.id, flight.tailNumber != old.tailNumber {
                selectedProfileID = profiles.first { $0.tailNumber == flight.tailNumber }?.id // never the old aircraft's weights
            }
        }
        for flight in plannedFlights where flight.isActive && flight.start >= max(from, now) && flight.start < to {
            guard let event = flight.calendarEventID, !seen.contains(event) else { continue }
            var gone = flight
            gone.isGoneFromCalendar = true
            gone.change("It is no longer in the calendar. It was probably canceled.", at: now, undoing: [])
            self[flight: gone.id] = gone
        }
        lastCalendarRefresh = now
        return skipped
    }

    /// Stops using the calendar. Flights that came from it go, those entered by hand stay.
    public mutating func disconnectCalendar() {
        flights?.removeAll { $0.calendarEventID != nil }
        (calendarID, importsEveryEvent, lastCalendarRefresh, ignoredEvents, lessonMemory) = (nil, nil, nil, nil, nil)
    }

    /// Fills the calculators for this flight from its forecast. The flight that was there is saved first.
    /// No forecast has an altimeter setting. On the day of the flight the newest report's is used, with a label.
    public mutating func prepare(_ flight: PlannedFlight, weather: [String: StationWeather], policy: SchoolPolicy?, fleet: Fleet?, at now: Date) {
        defer { selectAircraft(of: flight, fleet: fleet) }
        // Again for the same flight: only newer weather, and only where the pilot changed nothing.
        if session.plannedFlightID == flight.id { return fillForecast(flight, weather: weather, keepingChanges: true) }
        var empty = AppState()
        (empty.defaultMarginPercent, empty.defaultReserveMinutes) = (defaultMarginPercent, defaultReserveMinutes)
        empty.startNewFlight()
        let pilot = session.pilotLb
        if session != empty.session { saveFlight(named: "Before \(flight.name)", at: now) }
        startNewFlight()
        session.plannedFlightID = flight.id
        session.pilotLb = pilot
        if let usual = usualNumbers {
            session.pilotLb = usual.pilotLb ?? pilot
            // Alone means nobody in the front right seat.
            if flight.crew == .dual { session.frontPassengerLb = usual.frontPassengerLb }
            (session.fuelGal, session.taxiFuelLb, session.flightBurnGal) = (usual.fuelGal, usual.taxiFuelLb, usual.flightBurnGal)
            (session.cruiseAltitudeFt, session.takeoffFlapsDeg, session.cruisePower) = (usual.cruiseAltitudeFt, usual.takeoffFlapsDeg, usual.cruisePower)
        }
        if flight.crew == .solo, let least = policy?.soloReserve.minutes { session.reserveMinutes = max(session.reserveMinutes ?? 0, least) }
        fillForecast(flight, weather: weather)
    }

    /// Its own aircraft or none. Never another one's weights.
    private mutating func selectAircraft(of flight: PlannedFlight, fleet: Fleet?) {
        if let tail = flight.tailNumber, !profiles.contains(where: { $0.tailNumber == tail }), let fleet, let plane = fleet.aircraft.first(where: { $0.tailNumber == tail }) {
            save(fleet.profile(plane))
        }
        selectedProfileID = profiles.first { $0.tailNumber == flight.tailNumber }?.id
    }

    /// Puts the forecast for the start and the end of the flight into the calculators, in place of the weather that was there.
    public mutating func fillForecast(_ flight: PlannedFlight, weather: [String: StationWeather], keepingChanges: Bool = false) {
        typealias Path<Value> = WritableKeyPath<FlightSession, Value>
        let ends: [(Path<AirportConditions>, Path<AirportConditions?>, String, Date)] = [
            (\.departure, \.filledDeparture, flight.airport, flight.start), (\.destination, \.filledDestination, flight.destination ?? flight.airport, flight.end)]
        for (end, filled, code, time) in ends {
            guard let station = weather[code], !keepingChanges || session[keyPath: end] == (session[keyPath: filled] ?? AirportConditions()) else { continue }
            session[keyPath: end] = AirportConditions()
            session[keyPath: end].use(station.airport)
            if let metar = station.metar, abs(metar.observed.timeIntervalSince(time)) <= 3_600 {
                session[keyPath: end].use(metar)
            } else {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = station.zone
                if let report = station.metar, let setting = report.altimeterInHg, calendar.isDate(report.observed, inSameDayAs: flight.start) {
                    (session[keyPath: end].altimeterInHg, session[keyPath: end].earlierReport) = (setting, report)
                }
                session[keyPath: end].oatC = station.hour(at: time)?.tempC
                let period = station.taf?.periods.first { $0.isPrevailing && $0.from <= time && time < $0.to }
                (session[keyPath: end].windFromDeg, session[keyPath: end].windSpeedKt, session[keyPath: end].gustKt) = (period?.windFromDeg, period?.windSpeedKt, period?.gustKt)
                // Before the airport forecast reaches the flight, the general one gives a first idea.
                if period == nil, let hour = station.hour(at: time) {
                    (session[keyPath: end].windFromDeg, session[keyPath: end].windSpeedKt, session[keyPath: end].gustKt) = (hour.windFromDeg, hour.windSpeedKt, hour.gustKt)
                }
            }
            if let from = session[keyPath: end].windFromDeg, let best = station.airport.bestRunway(windFromDeg: from) { session[keyPath: end].use(best) }
            session[keyPath: filled] = session[keyPath: end]
        }
    }
}

extension AppState {
    /// Newer weather is there than what the calculators use for this flight.
    public func hasNewerForecast(for flight: PlannedFlight, weather: [String: StationWeather]) -> Bool {
        guard session.plannedFlightID == flight.id else { return false }
        var updated = self
        updated.fillForecast(flight, weather: weather, keepingChanges: true)
        return updated.session != session
    }
}

extension LessonGuess {
    static func mentionsFlying(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        return words.contains { ["flight", "solo", "dual", "aircraft", "instructor", "cfi", "piper", "avia"].contains($0) }
    }
}
