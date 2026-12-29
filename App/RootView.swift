import PerformanceCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            tab("Today", "sun.horizon") { TodayView() }
            tab("Flights", "calendar") { ScheduleView() }
            tab("Weather", "cloud.sun") { WeatherView() }
            tab("Performance", "gauge.with.dots.needle.50percent") { CalculatorList() }
            tab("More", "ellipsis.circle") { MoreView() }
        }
        // Tapping a filled field selects its text, so typing replaces it.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField else { return }
            DispatchQueue.main.async { field.selectAll(nil) }
        }
        .sheet(isPresented: $model.fratRun.isPresent) { if let id = model.fratRun { FratRun(id: id) } }
        .alert("Attention", isPresented: .init(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.problem ?? "")
        }
    }

    private func tab<Content: View>(_ title: String, _ icon: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack { content().navigationTitle(title) }
            .tabItem { Label(title, systemImage: icon) }
            .tag(title)
    }
}

struct CalculatorList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                NavigationLink("Flight summary") { DashboardView() }
                NavigationLink("Saved plans") { FlightsView() }
            } footer: {
                if let flight = model.state.session.plannedFlightID.flatMap({ model.state[flight: $0] }) {
                    Text("Now planning: \(flight.name), \(flight.start.formatted(date: .abbreviated, time: .shortened))")
                }
            }
            Section("Calculators") { calculators }
        }
    }

    @ViewBuilder private var calculators: some View {
        Group {
            NavigationLink("Airport and weather") { AirportWeatherView() }
            NavigationLink("Takeoff") { DistanceView(phase: .takeoff) }
            NavigationLink("Landing") { DistanceView(phase: .landing) }
            NavigationLink("Weight and balance") { WeightAndBalanceView() }
            NavigationLink("Climb") { TravelView(phase: .climb) }
            NavigationLink("Cruise performance") { CruiseView() }
            NavigationLink("Descent") { TravelView(phase: .descent) }
            NavigationLink("Fuel planning") { FuelView() }
            NavigationLink("Wind components") { WindView() }
            NavigationLink("Atmosphere") { AtmosphereView() }
        }
        NavigationLink("Aircraft reference") { ReferenceView() }
    }
}

struct MoreView: View {
    var body: some View {
        List {
            Section {
                NavigationLink("Aircraft") { AircraftListView().navigationTitle("Aircraft") }
                NavigationLink("My syllabus") { SyllabusListView() }
                NavigationLink("Personal minimums") { MinimumsView() }
                NavigationLink("My flight hours") { ExperienceView() }
            }
            Section("OU reference") {
                NavigationLink("School rules") { SchoolRulesView() }
                NavigationLink("Practice areas") { PracticeAreaList() }
                NavigationLink("Approved airports") { ApprovedAirportList() }
            }
            Section { NavigationLink("Settings") { SettingsView().navigationTitle("Settings") } }
        }
    }
}

private extension Optional {
    /// For a sheet. Closing it sets nil.
    var isPresent: Bool {
        get { self != nil }
        set { if !newValue { self = nil } }
    }
}
