import PerformanceCore
import SwiftUI

extension Frat.Level {
    var title: String {
        switch self {
        case .incomplete: "Not complete"
        case .normal: "No unusual hazards"
        case .yellow: "Yellow"
        case .red: "Red"
        }
    }

    var icon: String {
        switch self {
        case .incomplete: "questionmark.circle.fill"
        case .normal: "checkmark.circle.fill"
        case .yellow: "exclamationmark.triangle.fill"
        case .red: "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .incomplete: .gray
        case .normal: .green
        case .yellow: .yellow
        case .red: .red
        }
    }
}

/// Practice for the school's risk form, with its own rows and points.
struct FratView: View {
    @Environment(AppModel.self) private var model
    @State private var clearing = false
    let id: UUID

    var body: some View {
        List {
            if let frat = model.policy?.frat, let flight = model.state[flight: id] {
                let score = frat.score(flight.fratAnswers, crew: flight.crew)
                let values = Frat.values(for: flight, station: model.state.stationWeather?[flight.airport])
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            Image(systemName: score.level.icon).font(.largeTitle).foregroundStyle(score.level.color)
                            VStack(alignment: .leading) {
                                Text(score.level.title).font(.title2.bold())
                                Text(score.unanswered == 0 ? "\(score.total) points" : "\(score.total) points so far, \(score.unanswered) rows open").foregroundStyle(.secondary)
                            }
                        }
                        if !score.fives.isEmpty { Text("5 points in: \(score.fives.joined(separator: ", ")). One makes the form yellow, two make it red, whatever the total.") }
                        if score.level == .yellow { Text(frat.yellowText) }
                        if score.level == .red { Text(frat.redText) }
                        if score.level == .normal { Text(frat.normalText) }
                    }
                    .accessibilityElement(children: .combine)
                    ForEach(score.mustDiscuss, id: \.self) { WarningLabel(text: $0) }
                } footer: {
                    Text("Preparation only. The official form still has to be filled in and signed. Copied from the form dated 15-Oct-2025, not yet checked by a second person. Ask whether a newer one is out.")
                }
                Section {
                    ForEach(frat.rows) { row(for: $0, frat, flight, values) }
                } footer: {
                    Text("A suggestion is the worst in the forecast during your flight. It counts only when you accept it. Your answers stay on this device and are deleted once you record how the flight went.")
                }
                Section { Button("Clear all answers", role: .destructive) { clearing = true } }
                    .confirmationDialog("Clear all answers?", isPresented: $clearing, titleVisibility: .visible) {
                        Button("Clear answers", role: .destructive) { model.state[flight: id]?.fratAnswers = [:] }
                    }
            } else {
                Text("The form is missing from this copy of the app.")
            }
        }
        .navigationTitle("Risk form (FRAT)").navigationBarTitleDisplayMode(.inline)
    }

    private func row(for row: Frat.Row, _ frat: Frat, _ flight: PlannedFlight, _ values: [Frat.Measure: Double]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker(row.title, selection: .init(get: { flight.fratAnswers[row.id] }, set: { model.state[flight: id]?.fratAnswers[row.id] = $0 })) {
                Text("Open").tag(Int?.none)
                ForEach(row.options, id: \.self) { Text("\($0.text): \($0.points)").tag(Optional($0.points)) }
            }
            if let suggested = frat.suggestion(for: row, values), flight.fratAnswers[row.id] != suggested.points {
                HStack {
                    Text("Suggested: \(suggested.text)").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button("Accept") { model.state[flight: id]?.fratAnswers[row.id] = suggested.points }.buttonStyle(.borderless).frame(minHeight: 44)
                        .accessibilityLabel("Accept \(suggested.text) for \(row.title)")
                }
            }
            if let note = row.note { Text(note).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}
