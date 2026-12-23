import PerformanceCore
import SwiftUI

struct AircraftListView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: AircraftProfile?
    @State private var deleting: AircraftProfile?

    var body: some View {
        @Bindable var model = model
        List {
            if model.state.profiles.isEmpty {
                Text("Choose an aircraft from the list below, or add one with the weight and moment from its own weight and balance record.").foregroundStyle(.secondary)
            }
            ForEach(model.state.profiles) { profile in
                Button { model.state.selectedProfileID = profile.id } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(profile.tailNumber).font(.headline)
                            Text(profile.id == model.state.defaultProfileID ? "Default aircraft" : model.dataset?.aircraft ?? "")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if profile.id == model.state.selectedProfileID { Image(systemName: "checkmark").accessibilityLabel("Selected") }
                    }
                    .frame(minHeight: 44)
                }
                .tint(.primary)
                .contextMenu {
                    Button("Make default") { model.state.defaultProfileID = profile.id }
                    Button("Duplicate") { model.state.save(profile.duplicated()) }
                }
                .swipeActions {
                    Button("Delete") { deleting = profile }.tint(.red)
                    Button("Edit") { editing = profile }
                }
            }
            if let fleet = model.fleet {
                Section {
                    ForEach(fleet.aircraft.filter { plane in !model.state.profiles.contains { $0.tailNumber == plane.tailNumber } }) { plane in
                        Button {
                            let profile = fleet.profile(plane)
                            model.state.save(profile)
                            model.state.selectedProfileID = profile.id
                        } label: {
                            VStack(alignment: .leading) {
                                Text(plane.tailNumber).font(.headline)
                                Text(plane.number).font(.footnote).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .tint(.primary)
                        .accessibilityHint("Adds and selects this aircraft")
                    }
                } header: {
                    Text(fleet.name)
                } footer: {
                    Text("Tap one to add it to your aircraft. Weights are from \(fleet.source), not from the aircraft's own record.")
                }
            }
        }
        .toolbar { Button("Add aircraft", systemImage: "plus") { editing = AircraftProfile() } }
        .sheet(item: $editing) { profile in ProfileEditor(profile: profile) { model.state.save($0) } }
        .confirmationDialog("Delete \(deleting?.tailNumber ?? "")?", isPresented: .init(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { profile in
            Button("Delete", role: .destructive) { model.state.deleteProfile(profile.id) }
        } message: { _ in
            Text("Its weight and balance record will be removed from this iPhone.")
        }
    }
}

private struct ProfileEditor: View {
    @State var profile: AircraftProfile
    let save: (AircraftProfile) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Tail number", text: $profile.tailNumber).textInputAutocapitalization(.characters).autocorrectionDisabled()
                TextField("Serial number", text: $profile.serialNumber)
                Section {
                    NumericInput(label: "Basic empty weight", unit: "lb", value: $profile.emptyWeightLb, range: 1_400...1_900, step: 0.5, decimals: 2)
                    NumericInput(label: "Empty moment", unit: "lb-in", value: $profile.emptyMomentLbIn, range: 110_000...180_000, step: 10, decimals: 2)
                    if let weight = profile.emptyWeightLb, let moment = profile.emptyMomentLbIn, weight > 0 {
                        LabeledContent("Empty CG", value: "\((moment / weight).shown(2)) in")
                    }
                    Toggle("Record date known", isOn: .init(get: { profile.recordDate != nil }, set: { profile.recordDate = $0 ? .now : nil }))
                    if profile.recordDate != nil {
                        DatePicker("Record date", selection: .init(get: { profile.recordDate ?? .now }, set: { profile.recordDate = $0 }), displayedComponents: .date)
                    }
                    Toggle("Rear seat installed", isOn: $profile.rearSeatInstalled)
                } header: {
                    Text("Weight and balance record")
                } footer: {
                    Text("Use this aircraft's current record. If it lists moment divided by 100 or 1,000, multiply it back. Check that Empty CG matches the record.")
                }
                Section("Aircraft-specific limitations") { TextField("None entered", text: $profile.limitationNotes, axis: .vertical) }
                Section("Notes") { TextField("None entered", text: $profile.notes, axis: .vertical) }
            }
            .navigationTitle("Aircraft")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(profile); dismiss() }.disabled(profile.tailNumber.isEmpty)
                }
            }
        }
    }
}

struct ReferenceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let dataset = model.dataset {
                Section("Document") {
                    LabeledContent("Aircraft", value: dataset.aircraft)
                    LabeledContent("Serial numbers", value: dataset.serialNumbers)
                    LabeledContent("POH", value: "\(dataset.document), \(dataset.revision)")
                }
                Section("Weights and fuel") {
                    LabeledContent("Max ramp", value: "\(dataset.limits.maxRampLb.shown()) lb")
                    LabeledContent("Max takeoff and landing", value: "\(dataset.limits.maxTakeoffLb.shown()) lb")
                    LabeledContent("Seats", value: "\(dataset.limits.maxSeats)")
                    LabeledContent("Fuel, total / usable", value: "\(dataset.limits.totalFuelGal.shown()) / \(dataset.limits.usableFuelGal.shown()) gal")
                    LabeledContent("Demonstrated crosswind", value: "\(dataset.demonstratedCrosswindKt.shown()) kt, not a limitation")
                    page(dataset.limits.source)
                }
                ForEach(groups(dataset), id: \.self) { group in
                    Section(group) {
                        ForEach(dataset.reference.filter { $0.group == group }, id: \.self) { item in
                            VStack(alignment: .leading) {
                                LabeledContent(item.name, value: item.value)
                                page(item.source)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Aircraft reference")
    }

    private func groups(_ dataset: AircraftDataset) -> [String] {
        dataset.reference.map(\.group).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private func page(_ source: SourceRef) -> some View {
        Text("POH \(source.item), page \(source.page)").font(.caption).foregroundStyle(.secondary)
    }
}
