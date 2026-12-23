import PerformanceCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingClear = false

    var body: some View {
        @Bindable var model = model
        Form {
            Picker("Default aircraft", selection: $model.state.defaultProfileID) {
                Text("None").tag(UUID?.none)
                ForEach(model.state.profiles) { Text($0.tailNumber).tag(Optional($0.id)) }
            }
            Picker("Appearance", selection: $model.state.appearance) {
                Text("Match iPhone").tag(Appearance.system)
                Text("Light").tag(Appearance.light)
                Text("Dark").tag(Appearance.dark)
            }
            Button("Reset preferences") {
                model.state.appearance = .system
                model.state.defaultProfileID = nil
                model.state.acknowledgedNotes = nil
            }
            Button("Clear current flight", role: .destructive) { confirmingClear = true }
                .confirmationDialog("Clear all entries for this flight?", isPresented: $confirmingClear, titleVisibility: .visible) {
                    Button("Clear flight", role: .destructive) { model.state.session = FlightSession() }
                }
            Section("Limitations of this app") {
                Text("This is a planning aid under development. Its POH data has not been independently verified. It does not replace the approved POH, the aircraft's weight and balance record, current weather, NOTAMs, regulations, flight school procedures or pilot judgment.")
            }
        }
    }
}
