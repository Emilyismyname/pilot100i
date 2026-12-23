import PerformanceCore
import SwiftUI

@main
struct Pilot100iApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(model.state.appearance.colorScheme)
        }
    }
}

@MainActor @Observable
final class AppModel {
    // shortcut: writes the whole file on every change, add a delay if saved history makes it large.
    var state: AppState {
        didSet { if canSave { save() } }
    }
    var problem: String?
    let dataset: AircraftDataset?
    private var canSave = false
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

    private func save() {
        do { try store.save(state) } catch { problem = "Changes could not be saved. \(error.localizedDescription)" }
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
