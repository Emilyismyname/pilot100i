import AppIntents
import PerformanceCore
import UserNotifications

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
        // Uses the last download, so it answers at once, and says how old it is.
        return .result(dialog: "\(model.spokenOutlook(flight))")
    }
}

/// Works with the app closed, so the pilot can let the Shortcuts app run it at set times.
struct CheckFlightIntent: AppIntent {
    static let title: LocalizedStringResource = "Check my next flight"
    static let description = IntentDescription("Gets the newest weather without opening the app and tells you the outlook and what changed. Made for an automation, such as every day at 6 AM.")

    @Parameter(title: "Show a notification", description: "Only for a flight within the next two days.", default: true) var notifies: Bool

    init() {}
    init(notifies: Bool) { self.notifies = notifies }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        model.readCalendar()
        guard let id = model.nextFlight?.id else { return .result(dialog: "You have no flight on the schedule.") }
        let before = model.state[flight: id]?.history.last?.status
        await model.refreshInTime()
        guard let flight = model.state[flight: id], flight.isActive else { return .result(dialog: "Your next flight is no longer on the schedule. Open the app.") }
        let text = model.spokenOutlook(flight, before: before)
        if notifies, flight.start < .now.addingTimeInterval(48 * 3_600) {
            let content = UNMutableNotificationContent()
            (content.title, content.body, content.sound) = (model.outlook(for: flight)?.status.title ?? "Your next flight", text, .default)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "check", content: content, trigger: nil))
        }
        return .result(dialog: "\(text)")
    }
}

/// Opens the app and goes through the whole form. Only the pilot answers what only the pilot can know.
struct CompleteFratIntent: AppIntent {
    static let title: LocalizedStringResource = "Complete my FRAT"
    static let description = IntentDescription("Opens the app, fills in what it can and asks you the rest, one question after the other.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        guard let flight = model.nextFlight else { throw ShortcutProblem("You have no flight on the schedule. Add one first.") }
        model.tab = "Today"
        model.fratRun = flight.id
        return .result()
    }
}

struct FlightNumbersIntent: AppIntent {
    static let title: LocalizedStringResource = "Takeoff and landing numbers"
    static let description = IntentDescription("Reads out distances, winds, weight and balance and every warning for your next flight.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let flight = model.nextFlight else { return .result(dialog: "You have no flight on the schedule.") }
        guard let sheet = try? model.fratFront(for: flight) else { return .result(dialog: "The numbers for \(flight.name) are not filled in yet. Say: Prepare my next flight in Pilot 100i.") }
        let isOld = model.state.hasNewerForecast(for: flight, weather: model.state.stationWeather ?? [:])
        return .result(dialog: "For \(flight.name). \(sheet.spoken)\(isOld ? " There is newer weather than in these numbers. Open the app to put it in." : "")")
    }
}

struct AircraftOptions: DynamicOptionsProvider {
    @MainActor
    func results() async throws -> [String] { AppModel.shared.fleet?.aircraft.map { "\($0.number), \($0.tailNumber)" } ?? [] }
}

struct ChangeAircraftIntent: AppIntent {
    static let title: LocalizedStringResource = "Change my aircraft"
    static let description = IntentDescription("Puts another OU aircraft in your next flight, after you say yes.")

    @Parameter(title: "Aircraft", description: "Such as Crimson 15 or N240U.", requestValueDialog: "Which aircraft? Say its number, such as Crimson 15.", optionsProvider: AircraftOptions()) var aircraft: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let old = model.nextFlight else { throw ShortcutProblem("You have no flight on the schedule.") }
        guard let plane = model.fleet?.aircraft(spoken: aircraft) else { throw $aircraft.needsValueError("I did not find that one in OU's list. Which aircraft?") }
        guard plane.tailNumber != old.tailNumber else { return .result(dialog: "\(old.name) already has \(plane.number), \(plane.tailNumber).") }
        guard try await $aircraft.requestConfirmation(for: aircraft, dialog: "Change \(old.name) from \(old.tailNumber ?? "no aircraft") to \(plane.number), \(plane.tailNumber)?") else { return .result(dialog: "Nothing was changed.") }
        // The app may have changed something while Siri waited.
        guard var flight = model.state[flight: old.id] else { throw ShortcutProblem("That flight is gone.") }
        var edited = flight
        edited.tailNumber = plane.tailNumber
        flight.apply(edited, at: .now)
        model.state[flight: flight.id] = flight
        if model.state.session.plannedFlightID == flight.id { model.prepare(flight) }
        guard model.canSave, !model.lastSaveFailed else { throw ShortcutProblem("The change could not be saved. Open the app.") }
        return .result(dialog: "\(flight.name) now has \(plane.number), \(plane.tailNumber). Check its weight and balance and its squawks again.")
    }
}

struct ChangeFuelIntent: AppIntent {
    static let title: LocalizedStringResource = "Change my fuel"
    static let description = IntentDescription("Sets the usable fuel for your next flight, after you say yes.")

    @Parameter(title: "Usable fuel, gallons", requestValueDialog: "How many gallons of usable fuel are on board?") var gallons: Double

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let flight = model.nextFlight, let dataset = model.dataset else { throw ShortcutProblem("You have no flight on the schedule.") }
        guard model.state.session.plannedFlightID == flight.id else { throw ShortcutProblem("The numbers for \(flight.name) are not filled in yet. Say: Prepare my next flight in Pilot 100i.") }
        guard (0...dataset.limits.usableFuelGal).contains(gallons) else { throw $gallons.needsValueError("The tanks hold \(dataset.limits.usableFuelGal.formatted()) usable gallons. How many are on board?") }
        guard try await $gallons.requestConfirmation(for: gallons, dialog: "Set usable fuel for \(flight.name) to \(gallons.formatted()) gallons?") else { return .result(dialog: "Nothing was changed.") }
        guard model.state.session.plannedFlightID == flight.id else { throw ShortcutProblem("Another flight is open in the calculators now. Nothing was changed.") }
        model.state.session.fuelGal = gallons
        guard model.canSave, !model.lastSaveFailed else { throw ShortcutProblem("The change could not be saved. Open the app.") }
        let sheet = try? model.fratFront(for: flight)
        let balance = sheet?.loadProblem ?? (sheet?.isWithinLimits == true ? "Weight and balance is within the limits." : "Weight and balance is outside the limits. Open the app.")
        return .result(dialog: "Usable fuel is now \(gallons.formatted()) gallons. \(balance)")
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

extension AppModel {
    func spokenOutlook(_ flight: PlannedFlight, before: OutlookStatus? = nil) -> String {
        let station = state.stationWeather?[flight.airport]
        let problem = weatherProblem != nil || station?.missing.isEmpty == false ? "Some of the weather could not be downloaded." : nil
        return Spoken.outlook(flight, outlook(for: flight).map { ($0.status, $0.concern?.name) }, before: before, retrieved: station?.retrieved, problem: problem, at: .now)
    }
}

struct ShortcutProblem: Error, CustomLocalizedStringResourceConvertible {
    let text: String
    init(_ text: String) { self.text = text }
    var localizedStringResource: LocalizedStringResource { "\(text)" }
}

struct FlightShortcuts: AppShortcutsProvider {
    /// The system takes ten at most. "FRAT" is also a name of the app (Support/App-Info.plist), so "Complete my FRAT" is enough.
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CompleteFratIntent(), phrases: ["Complete my FRAT in \(.applicationName)", "Let's complete my FRAT in \(.applicationName)", "Complete my \(.applicationName)", "Let's complete my \(.applicationName)", "Do my \(.applicationName)"],
                    shortTitle: "Complete my FRAT", systemImageName: "checkmark.circle")
        AppShortcut(intent: CheckFlightIntent(notifies: false), phrases: ["Check my next flight in \(.applicationName)", "Check my flight in \(.applicationName)"],
                    shortTitle: "Check my flight", systemImageName: "cloud.sun")
        AppShortcut(intent: FlightNumbersIntent(), phrases: ["Takeoff numbers in \(.applicationName)", "Read my numbers in \(.applicationName)", "Landing numbers in \(.applicationName)"],
                    shortTitle: "Takeoff numbers", systemImageName: "ruler")
        AppShortcut(intent: ChangeAircraftIntent(), phrases: ["Change my aircraft in \(.applicationName)", "Change my plane in \(.applicationName)"],
                    shortTitle: "Change my aircraft", systemImageName: "airplane")
        AppShortcut(intent: ChangeFuelIntent(), phrases: ["Change my fuel in \(.applicationName)", "Set my fuel in \(.applicationName)"],
                    shortTitle: "Change my fuel", systemImageName: "fuelpump")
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
