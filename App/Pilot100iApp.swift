import PerformanceCore
import SwiftUI

@main
struct Pilot100iApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.state.appearance.colorScheme)
                .tint(model.state.accent?.color)
                .task { await model.loadSyllabi() }
                .onChange(of: phase, initial: true) {
                    // Without a connection the old report stays, with its age.
                    guard phase == .active else { model.planReminders(); return model.updateWidget() }
                    Task { await model.refreshFlights(force: false) }
                    if model.state.refreshesWeather == true { Task { try? await model.refreshWeather() } }
                }
        }
    }
}

@MainActor @Observable
final class AppModel {
    /// One for the screens and for Siri, so neither overwrites the other's changes.
    static let shared = AppModel()
    // shortcut: writes the whole file on every change, add a delay if saved history makes it large.
    var state: AppState {
        didSet { if canSave { save() } }
    }
    var problem: String?
    let dataset: AircraftDataset?
    let fleet = try? Fleet.bundled()
    let policy = try? SchoolPolicy.bundled()
    let calendar = CalendarReader()
    var isRefreshing = false
    var syllabi: [Syllabus] = []
    var weatherProblem: String?
    var calendarProblem: String?
    var skippedEvents = 0
    /// The tab on screen, so that Siri can open one.
    var tab = "Today"
    /// The flight whose risk form is being gone through, from Siri or a button.
    var fratRun: UUID?
    private(set) var canSave = false
    private(set) var lastSaveFailed = false
    private let store = StateStore(url: URL.applicationSupportDirectory.appending(path: "state.json"))

    init() {
        dataset = try? AircraftDataset.bundled()
        do {
            var (loaded, loadProblem) = try store.load()
            if let preferred = loaded.defaultProfileID, loaded.selectedProfile == nil { loaded.selectedProfileID = preferred }
            state = loaded
            problem = loadProblem
            canSave = true
        } catch {
            // Saving now would overwrite data that may still be recoverable.
            state = AppState()
            problem = "Saved data could not be opened, so changes will not be saved. \(error.localizedDescription)"
        }
        if dataset == nil { problem = "The aircraft data is missing from this copy of the app. Reinstall it." }
    }

    /// Returns what the pilot still has to do. Nothing changes when it throws.
    func lookUp(_ code: String, for end: FlightEnd) async throws -> String? {
        let url = try AviationWeather.airportURL(code), known = state.recentAirports?.first { $0.id == code.trimmingCharacters(in: .whitespaces).uppercased() }
        var airport: Airport?, message: String?
        do {
            airport = try AviationWeather.airport(from: await download(url), retrieved: .now)
        } catch {
            guard let known else { throw error }
            airport = known
            message = "No new airport data. Using what was saved on this iPhone."
        }
        guard let airport else { throw PerformanceError.missingData("The service does not know this airport. Enter its values by hand.") }
        var metar: Metar?
        do {
            metar = try await report(airport.id)
            if metar == nil { message = "\(airport.id) has no current weather report. Enter the weather by hand." }
        } catch {
            message = "The weather could not be downloaded. \(error.localizedDescription)"
        }
        state.remember(airport)
        state.session[keyPath: end.path].use(airport)
        if let metar { state.session[keyPath: end.path].use(metar) }
        return message
    }

    /// Leaves weather that was changed by hand alone.
    func refreshWeather() async throws {
        for end in FlightEnd.allCases {
            let before = state.session[keyPath: end.path]
            guard before.weatherIsFromMetar, let id = before.airport?.id, let metar = try await report(id) else { continue }
            // The pilot may have changed something during the download.
            if state.session[keyPath: end.path] == before { state.session[keyPath: end.path].use(metar) }
        }
    }

    func refreshWeatherOrExplain() async {
        do { try await refreshWeather() } catch { problem = "The weather could not be downloaded. \(error.localizedDescription)" }
    }

    private func report(_ id: String) async throws -> Metar? { try AviationWeather.metar(from: await download(AviationWeather.metarURL(id))) }

    /// The government services sometimes fail for a moment, so a second try comes a second later.
    func download(_ url: URL) async throws -> Data {
        do { return try await downloadOnce(url) } catch {
            if (error as? URLError)?.code == .notConnectedToInternet { throw error }
            try await Task.sleep(for: .seconds(1))
            return try await downloadOnce(url)
        }
    }

    private func downloadOnce(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw PerformanceError.missingData("The weather service did not answer properly. Try again later.")
        }
        return data
    }

    private func save() {
        lastSaveFailed = false
        do { try store.save(state) } catch { lastSaveFailed = true; problem = "Changes could not be saved. \(error.localizedDescription)" }
    }
}

extension Accent {
    /// The system's own colors change with light and dark mode. Crimson does the same here, to stay readable on both.
    var color: Color {
        switch self {
        case .blue: .blue
        case .crimson: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 1, green: 0.36, blue: 0.42, alpha: 1) : UIColor(red: 0.6, green: 0.05, blue: 0.12, alpha: 1) })
        case .orange: .orange
        case .green: .green
        case .purple: .purple
        }
    }
}

extension Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
