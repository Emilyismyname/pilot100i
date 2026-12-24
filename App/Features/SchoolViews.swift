import PerformanceCore
import SwiftUI

/// The pilot's own limits, on top of the school's.
struct MinimumsView: View {
    @Environment(AppModel.self) private var model
    @State private var profile = MinimumsProfile.dual

    var body: some View {
        Form {
            Section {
                Picker("Certificate", selection: .init(get: { model.state.isStudentPilot }, set: { model.state.isStudentPilot = $0 })) {
                    Text("Not set").tag(Bool?.none)
                    Text("Student pilot").tag(Optional(true))
                    Text("Private pilot or higher").tag(Optional(false))
                }
            } footer: {
                Text("Student pilots flying solo must be on the ground by sunset.")
            }
            Section {
                Picker("Kind of flight", selection: $profile) {
                    Text("VFR dual").tag(MinimumsProfile.dual)
                    Text("VFR solo").tag(MinimumsProfile.solo)
                    Text("IFR").tag(MinimumsProfile.ifr)
                }
                .pickerStyle(.segmented)
                NumericInput(label: "Lowest ceiling", unit: "ft", value: value(\.ceilingFt), range: 0...10_000, step: 100)
                NumericInput(label: "Lowest visibility", unit: "SM", value: value(\.visibilitySM), range: 0...10, step: 0.5, decimals: 1)
                NumericInput(label: "Most wind with gusts", unit: "kt", value: value(\.windKt), range: 0...40)
                NumericInput(label: "Most gust spread", unit: "kt", value: value(\.gustSpreadKt), range: 0...20)
                NumericInput(label: "Most crosswind", unit: "kt", value: value(\.crosswindKt), range: 0...20)
            } footer: {
                Text("Empty means no limit of your own. These add to the school's limits and can never loosen them.")
            }
            .id(profile)
        }
        .navigationTitle("Personal minimums")
    }

    private func value(_ path: WritableKeyPath<PersonalMinimums, Double?>) -> Binding<Double?> {
        let key = profile.rawValue
        return .init(get: { model.state.minimums?[key]?[keyPath: path] }, set: {
            var own = model.state.minimums?[key] ?? PersonalMinimums()
            own[keyPath: path] = $0
            model.state.minimums = (model.state.minimums ?? [:]).merging([key: own]) { $1 }
        })
    }
}

struct SchoolRulesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let policy = model.policy {
                Section {
                    WarningLabel(text: "Copied from the documents below and not yet checked by a second person. A newer PRF or policy comes first.")
                    ForEach(policy.documents.sorted { $0.key < $1.key }, id: \.key) { LabeledContent($0.value.title, value: $0.value.revision) }
                }
                Section("Weather limits") {
                    ForEach(policy.weatherMinimums, id: \.name) { cited("\($0.name): \($0.ceilingFt.shown()) ft, \($0.visibilitySM.shown()) SM", $0.source, policy) }
                    cited("Wind with gusts: solo \(policy.wind.soloKt.shown()) kt, dual \(policy.wind.dualKt.shown()) kt. Gust spread \(policy.wind.gustSpreadKt.shown()) kt.", policy.wind.source, policy)
                    cited("No flying above \(policy.temperature.maxHeatIndexF.shown()) °F heat index or below \(policy.temperature.minWindChillF.shown()) °F wind chill.", policy.temperature.source, policy)
                    cited("Solo fuel reserve: \(policy.soloReserve.minutes.shown()) minutes.", policy.soloReserve.source, policy)
                }
                Section("Maneuver heights") {
                    ForEach(policy.maneuvers) { cited("\($0.name): not below \($0.completeAboveAglFt.shown()) ft AGL. \($0.note ?? "")", $0.source, policy) }
                }
                Section("Procedures") { ForEach(policy.rules, id: \.self) { cited($0.text, $0.source, policy) } }
                Section {
                    ForEach(policy.conflicts, id: \.self) { conflict in
                        VStack(alignment: .leading) {
                            Text(conflict.topic).font(.headline)
                            Text(conflict.text)
                        }
                    }
                } header: {
                    Text("Where the documents disagree or stay silent")
                }
            } else {
                Text("The school's rules are missing from this copy of the app.")
            }
        }
        .navigationTitle("School rules")
    }

    private func cited(_ text: String, _ source: SchoolPolicy.Source, _ policy: SchoolPolicy) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
            Text(policy.cite(source)).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PracticeAreaList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let policy = model.policy {
                Section {
                    ForEach(policy.practiceAreas) { area in
                        VStack(alignment: .leading) {
                            Text("\(area.number) \(area.name)").font(.headline)
                            PracticeAreaRow(area: area)
                        }
                    }
                } footer: {
                    Text("\(policy.cite(policy.practiceAreaSource)). Dispatch assigns the area. Not for navigation.")
                }
            }
        }
        .navigationTitle("Practice areas")
    }
}

struct PracticeAreaRow: View {
    let area: SchoolPolicy.PracticeArea

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(area.boundary)
            Text("By way of \(area.route)").font(.footnote).foregroundStyle(.secondary)
            if let hazard = area.hazard { WarningLabel(text: hazard) }
        }
    }
}

/// Where the school lets cross-countries go.
struct ApprovedAirportList: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""

    var body: some View {
        List {
            if let policy = model.policy {
                Section {
                    ForEach(policy.approvedAirports.filter { search.isEmpty || "\($0.name) \($0.id)".localizedCaseInsensitiveContains(search) }) { airport in
                        LabeledContent(airport.name) {
                            HStack {
                                if airport.hasFuel { Image(systemName: "fuelpump.fill").accessibilityLabel("Fuel") }
                                Text(airport.id).font(.headline.monospaced())
                            }
                        }
                    }
                } footer: {
                    Text("\(policy.documents[policy.approvedAirportsSource.document]?.title ?? "") of \(policy.documents[policy.approvedAirportsSource.document]?.revision ?? ""). Ask whether a newer one is out, and call ahead for fuel.")
                }
            }
        }
        .searchable(text: $search, prompt: "City or code")
        .navigationTitle("Approved airports")
    }
}

/// Copied from the logbook. The risk form asks for these.
struct ExperienceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                NumericInput(label: "Total time", unit: "hr", value: value(\.totalHours), range: 0...1_000, decimals: 1)
                NumericInput(label: "In the PA-28-181", unit: "hr", value: value(\.typeHours), range: 0...300, decimals: 1)
                NumericInput(label: "Last 90 days", unit: "hr", value: value(\.last90Hours), range: 0...100, decimals: 1)
            } footer: {
                Text("Copy these from your logbook. The app never adds scheduled flights by itself.")
            }
            Section {
                if let updated = model.state.experience?.updated {
                    LabeledContent("Checked", value: updated.formatted(date: .abbreviated, time: .omitted))
                    if model.state.experience?.isOld(at: .now) == true { WarningLabel(text: "Older than two weeks, so the risk form does not use them.") }
                    Button("Still right today") { model.state.experience?.updated = .now }
                }
            }
            if let familiar = model.state.familiarAirports, !familiar.isEmpty {
                Section {
                    ForEach(familiar, id: \.self) { Text($0) }.onDelete { model.state.familiarAirports?.remove(atOffsets: $0) }
                } header: {
                    Text("Airports familiar to me")
                } footer: {
                    Text("Swipe one away to remove it.")
                }
            }
        }
        .navigationTitle("My flight hours")
    }

    private func value(_ path: WritableKeyPath<PilotExperience, Double?>) -> Binding<Double?> {
        .init(get: { model.state.experience?[keyPath: path] }, set: {
            var own = model.state.experience ?? PilotExperience()
            guard own[keyPath: path] != $0 else { return }
            own[keyPath: path] = $0
            own.updated = .now
            model.state.experience = own
        })
    }
}

/// OU's lowest heights for the lesson, also as altimeter altitudes near the airport.
struct ManeuverHeightsView: View {
    @Environment(AppModel.self) private var model
    let isCommercial: Bool
    let elevationFt: Double?

    var body: some View {
        List {
            if let policy = model.policy {
                Section {
                    ForEach(policy.maneuvers.filter { $0.commercial == isCommercial }) { maneuver in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(maneuver.name)
                            Text("Done above \(maneuver.completeAboveAglFt.shown()) ft AGL").font(.headline)
                            if let elevationFt { Text("\((maneuver.completeAboveAglFt + elevationFt).shown()) ft on the altimeter over ground as high as the airport") }
                            if let note = maneuver.note { Text(note) }
                            Text(policy.cite(maneuver.source)).foregroundStyle(.secondary)
                        }
                        .font(.footnote)
                        .accessibilityElement(children: .combine)
                    }
                } footer: {
                    Text("The ground in the practice area may be higher than the airport. Look at your chart.")
                }
            }
        }
        .navigationTitle("Maneuver heights")
    }
}
