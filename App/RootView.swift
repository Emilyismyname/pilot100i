import PerformanceCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView {
            tab("Dashboard", "gauge.with.dots.needle.50percent") { DashboardView() }
            tab("Calculators", "function") { CalculatorList() }
            tab("Aircraft", "airplane") { AircraftListView() }
            tab("Settings", "gearshape") { SettingsView() }
        }
        // Tapping a filled field selects its text, so typing replaces it.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField else { return }
            DispatchQueue.main.async { field.selectAll(nil) }
        }
        .alert("Attention", isPresented: .init(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.problem ?? "")
        }
    }

    private func tab<Content: View>(_ title: String, _ icon: String, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack { content().navigationTitle(title) }
            .tabItem { Label(title, systemImage: icon) }
    }
}

struct CalculatorList: View {
    var body: some View {
        List {
            NavigationLink("Weight and balance") { WeightAndBalanceView() }
            NavigationLink("Cruise performance") { CruiseView() }
            NavigationLink("Wind components") { WindView() }
            NavigationLink("Atmosphere") { AtmosphereView() }
            NavigationLink("Aircraft reference") { ReferenceView() }
            Section("Not available yet") {
                pending("Takeoff performance", "Needs POH Figs. 5-7, 5-9, 5-11 and 5-13, which are graphs still to be digitized and checked.")
                pending("Landing performance", "Needs POH Figs. 5-41 and 5-43, which are graphs still to be digitized and checked.")
                pending("Climb performance", "Needs POH Figs. 5-15 and 5-17, which are graphs still to be digitized and checked.")
                pending("Fuel planning", "Follows climb and descent, so that fuel is not counted twice.")
            }
        }
    }

    private func pending(_ title: String, _ reason: String) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            Text(reason).font(.footnote)
        }
        .foregroundStyle(.secondary)
    }
}
