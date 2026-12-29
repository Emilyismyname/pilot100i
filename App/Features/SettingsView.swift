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
                Text("Match device").tag(Appearance.system)
                Text("Light").tag(Appearance.light)
                Text("Dark").tag(Appearance.dark)
            }
            Picker("Color", selection: .init(get: { model.state.accent ?? .blue }, set: { model.state.accent = $0 })) {
                ForEach(Accent.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            Section {
                NumericInput(label: "My safety margin", unit: "%", value: $model.state.defaultMarginPercent, range: 0...100, step: 5)
                NumericInput(label: "My reserve", unit: "min", value: $model.state.defaultReserveMinutes, range: 0...120, step: 5)
            } header: {
                Text("A new flight starts with")
            } footer: {
                Text("The current flight does not change. Without a reserve here, each new flight asks for one.")
            }
            Section("My flights") {
                NavigationLink("Calendar connection") { CalendarSettingsView() }
                TextField("Home airport, KOUN", text: .init(get: { model.state.homeAirport ?? "" }, set: { model.state.homeAirport = $0.isEmpty ? nil : $0.uppercased() }))
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().accessibilityLabel("Home airport")
                Stepper("Usual flight: \((model.state.usualFlightHours ?? 2).shown(1)) hours", value: .init(get: { model.state.usualFlightHours ?? 2 }, set: { model.state.usualFlightHours = $0 }), in: 0.5...8, step: 0.5)
                Toggle("Reminders about my flights", isOn: .init(get: { model.state.wantsReminders == true }, set: { isOn in
                    if isOn { Task { await model.turnOnReminders() } } else { model.state.wantsReminders = false; model.planReminders() }
                }))
                NavigationLink("Siri and automatic checks") { SiriHelpView() }
            }
            Section {
                Toggle("Refresh weather when the app opens", isOn: .init(get: { model.state.refreshesWeather ?? false }, set: { model.state.refreshesWeather = $0 }))
            } footer: {
                Text("For the airports in the calculators. Weather you changed by hand is left alone. The weather for your scheduled flights always refreshes.")
            }
            Section {
                Picker("Temperature", selection: .init(get: { model.state.usesFahrenheit ?? false }, set: { model.state.usesFahrenheit = $0 })) {
                    Text("°C").tag(false)
                    Text("°F").tag(true)
                }
                Picker("Altimeter", selection: .init(get: { model.state.usesHectopascals ?? false }, set: { model.state.usesHectopascals = $0 })) {
                    Text("inHg").tag(false)
                    Text("hPa").tag(true)
                }
            } header: {
                Text("Units you enter")
            } footer: {
                Text("Calculation details stay in °C and inHg. Weights, fuel and distances stay in the POH's units.")
            }
            Section {
                NavigationLink("Dashboard order") { DashboardOrderView() }
                Toggle("Larger slider steps", isOn: .init(get: { model.state.largerSliderSteps ?? false }, set: { model.state.largerSliderSteps = $0 }))
            }
            Section {
                Button("Reset preferences") { model.state.resetPreferences() }
                Button("Clear current flight", role: .destructive) { confirmingClear = true }
                    .confirmationDialog("Clear all entries for this flight?", isPresented: $confirmingClear, titleVisibility: .visible) {
                        Button("Clear flight", role: .destructive) { model.state.startNewFlight() }
                    }
            } footer: {
                Text("Reset preferences keeps your aircraft and flights. It brings back notes you put away.")
            }
            Section("Limitations of this app") {
                Text("This is a planning aid under development. Its POH data has not been independently verified. It does not replace the approved POH, the aircraft's weight and balance record, current weather, NOTAMs, regulations, flight school procedures or pilot judgment.")
            }
        }
    }
}

struct DashboardOrderView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(model.state.dashboardSections, id: \.self) { Text($0.title) }
                    .onMove { from, to in
                        var order = model.state.dashboardSections
                        order.move(fromOffsets: from, toOffset: to)
                        model.state.dashboardOrder = order
                    }
            } footer: {
                Text("Drag a row by its handle.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Dashboard order")
    }
}

extension DashboardSection {
    var title: String {
        switch self {
        case .aircraft: "Aircraft"
        case .departure: "Departure"
        case .destination: "Destination"
        case .travel: "Climb, cruise and descent"
        case .fuel: "Fuel"
        }
    }
}
