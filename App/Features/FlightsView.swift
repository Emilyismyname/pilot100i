import PerformanceCore
import SwiftUI

/// Flights put aside, newest first.
struct FlightsView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var opening: SavedFlight?
    @State private var startingNew = false

    var body: some View {
        List {
            Section("This flight") {
                TextField(suggestedName, text: $name).accessibilityLabel("Flight name")
                Button("Save this flight") {
                    model.state.saveFlight(named: name.isEmpty ? suggestedName : name, at: .now)
                    name = ""
                }
                Button("Start a new flight", role: .destructive) { startingNew = true }
                    .confirmationDialog("Clear all entries for this flight?", isPresented: $startingNew, titleVisibility: .visible) {
                        Button("Start new", role: .destructive) { model.state.startNewFlight() }
                    } message: {
                        Text("Save it first if you want it back.")
                    }
            }
            Section {
                ForEach(model.state.savedFlights ?? []) { flight in
                    Button { opening = flight } label: {
                        VStack(alignment: .leading) {
                            Text(flight.name)
                            Text(details(flight)).font(.footnote).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                    }
                    .tint(.primary)
                }
                .onDelete { model.state.savedFlights?.remove(atOffsets: $0) }
            } header: {
                Text("Saved flights")
            } footer: {
                Text(model.state.savedFlights?.isEmpty ?? true ? "None yet." : "Swipe left on a flight to delete it. Weather in a saved flight is as old as the flight.")
            }
        }
        .navigationTitle("Saved plans")
        .confirmationDialog("Open \(opening?.name ?? "")?", isPresented: .init(get: { opening != nil }, set: { if !$0 { opening = nil } }), titleVisibility: .visible, presenting: opening) { flight in
            Button("Open flight") { model.state.open(flight) }
        } message: { _ in
            Text("This replaces the current flight. Save that first if you want it back.")
        }
    }

    private var suggestedName: String {
        let ends = [model.state.session.departure.identifier, model.state.session.destination.identifier].filter { !$0.isEmpty }
        return ends.isEmpty ? "My flight" : ends.joined(separator: " to ")
    }

    private func details(_ flight: SavedFlight) -> String {
        let tail = model.state.profiles.first { $0.id == flight.profileID }?.tailNumber ?? "No aircraft"
        return "\(tail), \(flight.saved.formatted(date: .abbreviated, time: .shortened))"
    }
}
