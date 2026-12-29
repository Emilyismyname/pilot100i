import Foundation

public enum FlightRules: String, Codable, CaseIterable, Sendable { case vfr = "VFR", ifr = "IFR" }
public enum Crew: String, Codable, CaseIterable, Sendable { case dual = "Dual", solo = "Solo" }

/// Saved by name, so never rename or remove one.
public enum Lesson: String, Codable, CaseIterable, Sendable {
    case pattern, privateManeuvers, commercialManeuvers, approaches, holding, instrumentCrossCountry, crossCountry
    case proficiency, stageCheck, checkride, simulator, ground, other

    public var title: String {
        switch self {
        case .pattern: "Pattern work"
        case .privateManeuvers: "Private pilot maneuvers"
        case .commercialManeuvers: "Commercial maneuvers"
        case .approaches: "Instrument approaches"
        case .holding: "Holding"
        case .instrumentCrossCountry: "Instrument cross-country"
        case .crossCountry: "VFR cross-country"
        case .proficiency: "Local proficiency"
        case .stageCheck: "Stage check"
        case .checkride: "Checkride"
        case .simulator: "Simulator"
        case .ground: "Ground lesson"
        case .other: "Other lesson"
        }
    }

    public var isInAircraft: Bool { self != .simulator && self != .ground }
    public var isInstrument: Bool { [.approaches, .holding, .instrumentCrossCountry].contains(self) }
    public var isCrossCountry: Bool { self == .crossCountry || self == .instrumentCrossCountry }
}

public enum FlightOutcome: String, Codable, CaseIterable, Sendable {
    case completed = "Completed", partlyCompleted = "Partly completed"
    case canceledWeather = "Canceled, weather", canceledMaintenance = "Canceled, maintenance"
    case canceledScheduling = "Canceled, scheduling", canceledOther = "Canceled, other reason"
    case rescheduled = "Rescheduled"
}

/// Something to do before the flight. Saved by name, so never rename or remove one.
public enum PrepTask: String, Codable, CaseIterable, Sendable {
    case weatherBriefing, notams, readFile, squawks, instructor, practiceArea, weightAndBalance, takeoffLanding, fuel, frat
    case minimums, approachMinimums, flightPlan, fuelStop, lesson, passengerBriefing, takeoffBriefing

    public var title: String {
        switch self {
        case .weatherBriefing: "Get an official weather briefing"
        case .notams: "Check NOTAMs and TFRs"
        case .readFile: "Read the Pilot Read File (PRF)"
        case .squawks: "Check the aircraft assignment and its squawks"
        case .instructor: "Confirm the plan with your instructor"
        case .practiceArea: "Confirm the practice area with your instructor and dispatch"
        case .weightAndBalance: "Finish weight and balance with the aircraft's own record"
        case .takeoffLanding: "Work out takeoff and landing distances"
        case .fuel: "Check the fuel on board and your reserve"
        case .frat: "Fill in and sign the official FRAT"
        case .minimums: "Compare the weather with your own minimums"
        case .approachMinimums: "Check approach, takeoff and alternate minimums on the charts"
        case .flightPlan: "File the flight plan"
        case .fuelStop: "Call the FBO if you need fuel there"
        case .lesson: "Homework and lesson review"
        case .passengerBriefing: "Prepare the passenger briefing"
        case .takeoffBriefing: "Prepare the pre-takeoff briefing"
        }
    }

    static func needed(for flight: PlannedFlight) -> [PrepTask] {
        let isCrossCountry = flight.lesson?.isCrossCountry == true
        return allCases.filter {
            switch $0 {
            case .practiceArea: [.privateManeuvers, .commercialManeuvers, .proficiency].contains(flight.lesson)
            case .approachMinimums: flight.rules == .ifr
            case .flightPlan: isCrossCountry || flight.rules == .ifr
            case .fuelStop: isCrossCountry
            default: true
            }
        }
    }
}

/// One row of the risk form.
public struct FratAnswer: Codable, Equatable, Sendable {
    public var points: Int
    public var date: Date
    /// What the app suggested at that time. When the suggestion changes, the row asks for another look.
    public var suggested: Int?

    public init(points: Int, date: Date, suggested: Int? = nil) { (self.points, self.date, self.suggested) = (points, date, suggested) }
}

/// How the outlook looked at one moment. Only written when it was really worked out.
public struct OutlookSnapshot: Codable, Equatable, Sendable {
    public let date: Date
    public let status: OutlookStatus
    public let concern: String?
}

public struct FlightChange: Codable, Hashable, Sendable {
    public let date: Date
    public let text: String
}

/// A flight on the schedule, typed in, spoken to Siri or read from the calendar. Nil means not known.
public struct PlannedFlight: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    /// The calendar's own identifier. Nil for flights entered by hand.
    public var calendarEventID: String?
    public var title = ""
    public var start, end: Date
    public var airport = "KOUN"
    public var destination: String?
    public var tailNumber: String?
    public var instructor: String?
    public var lesson: Lesson?
    public var rules: FlightRules?
    public var crew: Crew?
    public var practiceArea: Int?
    public var notes = ""
    /// Lesson, rules and crew were chosen or accepted by the pilot, not guessed from the calendar's text.
    public var isConfirmed = false
    /// It was in the calendar and is not there any more.
    public var isGoneFromCalendar = false
    public var outcome: FlightOutcome?
    public var debrief = ""
    public var doneTasks: [PrepTask] = []
    /// What the pilot answered or confirmed, by row of the form.
    public var fratAnswers: [String: FratAnswer] = [:]
    /// For the front of the form, looked up by the pilot: "030", "060", "090".
    public var windsAloft: [String: String] = [:]
    /// Downloaded. Counts only where the pilot entered nothing.
    public var aloftForecast: AloftForecast?
    public var history: [OutlookSnapshot] = []
    public var changes: [FlightChange] = []
    /// Chosen by the pilot from their own syllabus.
    public var syllabusLesson: SyllabusLink?

    public init(start: Date, end: Date) { (self.start, self.end) = (start, end) }

    public func windAloft(_ level: String) -> (text: String, isForecast: Bool)? {
        if let own = windsAloft[level], !own.isEmpty { return (own, false) }
        guard let aloftForecast, aloftForecast.fits(self) else { return nil }
        return aloftForecast.levels[level].map { ($0, true) }
    }

    public var isInAircraft: Bool { lesson?.isInAircraft ?? true }
    public var isActive: Bool { outcome == nil && !isGoneFromCalendar }
    public var name: String { lesson?.title ?? (title.isEmpty ? "Flight" : title) }
    public var tasks: [PrepTask] { PrepTask.needed(for: self) }

    /// A time or aircraft change makes earlier work stale. What does not depend on it stays.
    mutating func change(_ text: String, at date: Date, undoing tasks: [PrepTask], fratRows: [String] = []) {
        changes.insert(FlightChange(date: date, text: text), at: 0)
        doneTasks.removeAll(where: tasks.contains)
        for row in fratRows { fratAnswers[row] = nil }
    }

    /// What the pilot chose for a row of the risk form, next to what the app had suggested. Nil opens the row again.
    public mutating func answer(_ entry: Frat.Entry, points: Int?, at date: Date) {
        fratAnswers[entry.id] = points.map { FratAnswer(points: $0, date: date, suggested: entry.suggestion?.points) }
    }

    /// Keeps a snapshot when the status or the main concern is new.
    public mutating func record(_ outlook: FlightOutlook, at date: Date) {
        let new = OutlookSnapshot(date: date, status: outlook.status, concern: outlook.concern?.name)
        guard history.last?.status != new.status || history.last?.concern != new.concern else { return }
        history = Array((history + [new]).suffix(50))
    }

    /// Records how it went. The answers about health and rest are not kept.
    public mutating func finish(_ outcome: FlightOutcome?) {
        self.outcome = outcome
        if outcome != nil { fratAnswers = [:] }
    }
}

extension PlannedFlight {
    static let weatherTasks: [PrepTask] = [.weatherBriefing, .notams, .takeoffLanding, .fuel, .frat, .minimums, .approachMinimums]
    static let aircraftTasks: [PrepTask] = [.squawks, .weightAndBalance, .takeoffLanding, .fuel, .frat]
    static let timeRows = ["heat", "category", "night", "visibility", "ceiling", "winds", "crosswind", "stability", "rest", "sleep", "health", "medicine", "alcohol", "stressors", "notams"]
    static let aircraftRows = ["variant", "maintenance", "hoursInType"]

    /// What the pilot edited by hand. The same things go stale as when the calendar changes them.
    public mutating func apply(_ edited: PlannedFlight, at date: Date) {
        let old = self
        self = edited
        noteChanges(from: old, at: date)
    }

    mutating func noteChanges(from old: PlannedFlight, at date: Date) {
        if start != old.start || end != old.end {
            change("The time changed. Check the weather, performance and FRAT again.", at: date, undoing: Self.weatherTasks, fratRows: Self.timeRows)
        }
        if tailNumber != old.tailNumber {
            change("Aircraft changed from \(old.tailNumber ?? "unknown") to \(tailNumber ?? "unknown"). Do weight and balance again.",
                   at: date, undoing: Self.aircraftTasks, fratRows: Self.aircraftRows)
        }
        if airport != old.airport || destination != old.destination {
            change("The airport changed.", at: date, undoing: Self.weatherTasks, fratRows: Self.timeRows + ["destination"])
        }
        if instructor != old.instructor, old.instructor != nil { change("The instructor changed.", at: date, undoing: [.instructor, .frat]) }
        if lesson != old.lesson || rules != old.rules || crew != old.crew, old.isConfirmed {
            change("The kind of flight changed.", at: date, undoing: [.minimums, .approachMinimums, .frat, .lesson, .practiceArea], fratRows: ["crew"])
        }
    }
}
