import AppIntents
import PerformanceCore

/// The lessons Siri offers. A copy, because the system only reads such lists from the app itself.
enum LessonChoice: String, AppEnum {
    case pattern, privateManeuvers, commercialManeuvers, approaches, holding, instrumentCrossCountry, crossCountry
    case proficiency, stageCheck, checkride, simulator, ground, other

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Lesson"
    static let caseDisplayRepresentations: [LessonChoice: DisplayRepresentation] = [
        .pattern: "Pattern work", .privateManeuvers: "Private maneuvers", .commercialManeuvers: "Commercial maneuvers",
        .approaches: "Instrument approaches", .holding: "Holding", .instrumentCrossCountry: "Instrument cross-country",
        .crossCountry: "VFR cross-country", .proficiency: "Local proficiency", .stageCheck: "Stage check",
        .checkride: "Checkride", .simulator: "Simulator", .ground: "Ground lesson", .other: "Other lesson",
    ]
}

enum CrewChoice: String, AppEnum {
    case dual = "Dual", solo = "Solo"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Crew"
    static let caseDisplayRepresentations: [CrewChoice: DisplayRepresentation] = [.dual: "Dual, with an instructor", .solo: "Solo"]
}

enum RulesChoice: String, AppEnum {
    case vfr = "VFR", ifr = "IFR"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Flight rules"
    static let caseDisplayRepresentations: [RulesChoice: DisplayRepresentation] = [.vfr: "VFR", .ifr: "IFR"]
}

struct ScheduleFlightIntent: AppIntent {
    static let title: LocalizedStringResource = "Schedule a flight"
    static let description = IntentDescription("Adds a flight to your schedule in the app.")

    @Parameter(title: "Start", requestValueDialog: "When does the flight start?") var start: Date
    @Parameter(title: "Lesson", requestValueDialog: "Which lesson?") var lesson: LessonChoice
    @Parameter(title: "Dual or solo", requestValueDialog: "Dual or solo?") var crew: CrewChoice
    @Parameter(title: "Flight rules", requestValueDialog: "VFR or IFR?") var rules: RulesChoice
    @Parameter(title: "Hours", description: "Leave empty for your usual length.", inclusiveRange: (0.5, 12)) var hours: Double?
    @Parameter(title: "Tail number") var tailNumber: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Schedule \(\.$lesson) at \(\.$start), \(\.$crew), \(\.$rules)") {
            \.$hours
            \.$tailNumber
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard start > .now else { throw ShortcutProblem("That time has passed. Say the day as well, such as tomorrow at 10 AM.") }
        var flight = PlannedFlight(start: start, end: start.addingTimeInterval((hours ?? model.state.usualFlightHours ?? 2) * 3_600))
        flight.airport = model.state.homeAirport ?? "KOUN"
        (flight.lesson, flight.crew, flight.rules) = (Lesson(rawValue: lesson.rawValue), Crew(rawValue: crew.rawValue), FlightRules(rawValue: rules.rawValue))
        flight.isConfirmed = true
        flight.tailNumber = tailNumber.flatMap { $0.isEmpty ? nil : $0.uppercased() }
        do { try model.state.schedule(flight) } catch { throw ShortcutProblem(error.localizedDescription) }
        guard model.canSave, !model.lastSaveFailed else { throw ShortcutProblem("The flight could not be saved. Open the app.") }
        return .result(dialog: "Added \(flight.name) on \(flight.start.formatted(date: .complete, time: .shortened)).")
    }
}

struct NextFlightIntent: AppIntent {
    static let title: LocalizedStringResource = "Next flight"
    static let description = IntentDescription("Tells you your next flight and its outlook.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let flight = model.nextFlight else { return .result(dialog: "You have no flight on the schedule.") }
        // Siri waits a few seconds only, so this uses the last download and says how old it is.
        var text = "Your next flight is \(flight.name) on \(flight.start.formatted(date: .complete, time: .shortened))."
        if let outlook = model.outlook(for: flight), let retrieved = model.state.stationWeather?[flight.airport]?.retrieved {
            text += " The outlook is \(outlook.status.title.lowercased())"
            if let concern = outlook.concern { text += ", because of \(concern.name.lowercased())" }
            text += ". Weather from \(retrieved.formatted(.relative(presentation: .numeric))). This is not a go decision."
        } else {
            text += " Open the app to get its weather."
        }
        return .result(dialog: "\(text)")
    }
}

/// Opens the app, because refreshing takes longer than Siri waits.
struct PrepareFlightIntent: AppIntent {
    static let title: LocalizedStringResource = "Prepare my next flight"
    static let description = IntentDescription("Opens the app, gets the weather and fills in the risk form as far as the app can.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        guard let flight = model.nextFlight else { throw ShortcutProblem("You have no flight on the schedule.") }
        model.tab = "Today"
        Task { await model.prepareEverything(flight.id) }
        return .result()
    }
}

/// Counts only. Never reads out an answer or the score.
struct FratProgressIntent: AppIntent {
    static let title: LocalizedStringResource = "FRAT progress"
    static let description = IntentDescription("Tells you how much of the risk form for your next flight is left.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let flight = model.nextFlight, let draft = model.fratDraft(for: flight) else { return .result(dialog: "You have no flight on the schedule.") }
        if draft.isComplete { return .result(dialog: "Every row for \(flight.name) is answered. Look it over and copy it to the official form.") }
        let text = "For \(flight.name), \(draft.count(.done)) of \(draft.entries.count) rows are done. \(draft.count(.suggested)) are filled in and wait for you to confirm, and \(draft.count(.open) + draft.count(.review)) need your answer."
        return .result(dialog: "\(text)")
    }
}

struct ShortcutProblem: Error, CustomLocalizedStringResourceConvertible {
    let text: String
    init(_ text: String) { self.text = text }
    var localizedStringResource: LocalizedStringResource { "\(text)" }
}

struct FlightShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ScheduleFlightIntent(), phrases: ["Schedule a flight in \(.applicationName)", "Add a flight to \(.applicationName)", "New flight in \(.applicationName)"],
                    shortTitle: "Schedule a flight", systemImageName: "calendar.badge.plus")
        AppShortcut(intent: NextFlightIntent(), phrases: ["What is my next flight in \(.applicationName)", "Next flight in \(.applicationName)", "Flight outlook in \(.applicationName)"],
                    shortTitle: "Next flight", systemImageName: "airplane.departure")
        AppShortcut(intent: PrepareFlightIntent(), phrases: ["Prepare my next flight in \(.applicationName)", "Prepare my FRAT in \(.applicationName)"],
                    shortTitle: "Prepare my flight", systemImageName: "wand.and.stars")
        AppShortcut(intent: FratProgressIntent(), phrases: ["FRAT progress in \(.applicationName)", "How far is my FRAT in \(.applicationName)"],
                    shortTitle: "FRAT progress", systemImageName: "checklist")
    }
}
