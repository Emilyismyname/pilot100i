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

extension Frat.Status {
    var title: String {
        switch self {
        case .open: "Only you can answer"
        case .suggested: "Filled in, please confirm"
        case .review: "Needs another look"
        case .done: "Done"
        }
    }

    var icon: String {
        switch self {
        case .open: "circle"
        case .suggested: "wand.and.stars"
        case .review: "exclamationmark.arrow.circlepath"
        case .done: "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .open: .secondary
        case .suggested: .blue
        case .review: .orange
        case .done: .green
        }
    }
}

/// The school's risk form for one flight: filled in as far as the app can, the rest asked one by one.
struct FratView: View {
    @Environment(AppModel.self) private var model
    @State private var clearing = false
    /// The rows being asked, if any.
    @State private var asking: FratQuestions.Rows?
    let id: UUID

    var body: some View {
        List {
            if let frat = model.policy?.frat, let flight = model.state[flight: id], let draft = model.fratDraft(for: flight) {
                Section {
                    FratScore(draft: draft, frat: frat)
                    ForEach(draft.score.mustDiscuss, id: \.self) { WarningLabel(text: $0) }
                } footer: {
                    Text("Preparation only. The official form still has to be filled in and signed.")
                }
                Section {
                    let mine = draft.entries.filter { ($0.status == .open || $0.status == .review) && !$0.isForLater }, later = draft.entries.filter { $0.status != .done && $0.isForLater }.count
                    if !mine.isEmpty {
                        Button { asking = .init(ids: mine.map(\.id)) } label: { Label(mine.count == 1 ? "Answer 1 question" : "Answer \(mine.count) questions", systemImage: "text.bubble") }.bold()
                    }
                    if later > 0 { Label("\(later) more on the day of the flight", systemImage: "calendar").foregroundStyle(.secondary) }
                    if draft.count(.suggested) > 0 {
                        NavigationLink { FratConfirmView(id: id) } label: { Label("Confirm \(draft.count(.suggested)) filled-in answers", systemImage: "wand.and.stars") }
                    }
                    NavigationLink { FratSheetView(id: id) } label: { Label("Copy to paper", systemImage: "doc.text") }
                }
                ForEach([Frat.Status.review, .open, .suggested, .done], id: \.self) { status in
                    let entries = draft.entries.filter { $0.status == status }
                    if !entries.isEmpty {
                        Section(status.title) {
                            ForEach(entries) { entry in
                                Button { asking = .init(ids: [entry.id]) } label: { FratEntryRow(entry: entry) }.foregroundStyle(.primary)
                            }
                        }
                    }
                }
                Section { Button("Clear all answers", role: .destructive) { clearing = true } } footer: {
                    Text("Your answers stay on this device and are deleted once you record how the flight went. \(frat.title), not yet checked by a second person.")
                }
                .confirmationDialog("Clear all answers?", isPresented: $clearing, titleVisibility: .visible) {
                    Button("Clear answers", role: .destructive) { model.state[flight: id]?.fratAnswers = [:] }
                }
            } else {
                Text("The form is missing from this copy of the app.")
            }
        }
        .navigationTitle("Risk form (FRAT)").navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refreshFlights(force: true) }
        .sheet(item: $asking) { FratQuestions(id: id, rows: $0.ids) }
    }
}

struct FratScore: View {
    let draft: Frat.Draft
    let frat: Frat

    var body: some View {
        let score = draft.score, done = draft.count(.done)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: score.level.icon).font(.largeTitle).foregroundStyle(score.level.color)
                VStack(alignment: .leading) {
                    Text(score.level.title).font(.title2.bold())
                    Text(draft.isComplete ? "\(score.total) points" : "\(done) of \(draft.entries.count) rows done").foregroundStyle(.secondary)
                }
            }
            ProgressView(value: Double(done), total: Double(draft.entries.count)).accessibilityHidden(true)
            if !draft.isComplete, draft.preliminary.unanswered < draft.entries.count {
                Text("With the filled-in answers: \(draft.preliminary.total) points, \(draft.preliminary.unanswered) rows still empty").font(.footnote).foregroundStyle(.secondary)
            }
            if !score.fives.isEmpty { Text("5 points in: \(score.fives.joined(separator: ", ")). One makes the form yellow, two make it red, whatever the total.") }
            if score.level == .yellow { Text(frat.yellowText) }
            if score.level == .red { Text(frat.redText) }
            if score.level == .normal { Text(frat.normalText) }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct FratEntryRow: View {
    let entry: Frat.Entry

    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: entry.status.icon).foregroundStyle(entry.status.color).accessibilityLabel(entry.status.title)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.row.title)
                Text((entry.answer ?? entry.suggestion)?.text ?? "Not answered").font(.headline)
                if let evidence = entry.evidence { Text("\(evidence.text). \(evidence.source).").font(.footnote).foregroundStyle(.secondary) }
                if let remark = entry.remark { Text(remark).font(.footnote).foregroundStyle(.orange) }
            }
            Spacer()
            if let points = (entry.answer ?? entry.suggestion)?.points { Text("\(points)").font(.title3.monospacedDigit().bold()).accessibilityLabel("\(points) points") }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}

/// One row at a time with large buttons. Nothing is chosen beforehand.
struct FratQuestions: View {
    struct Rows: Identifiable {
        let ids: [String]
        var id: String { ids.joined() }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    let id: UUID
    let rows: [String]
    /// What comes after the last row, instead of closing.
    var finished: (() -> Void)?

    var body: some View {
        NavigationStack {
            List {
                if let flight = model.state[flight: id], let entry = model.fratDraft(for: flight)?.entries.first(where: { $0.id == rows[index] }) {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.row.title).font(.title.bold())
                            if let note = entry.row.note { Text(note).foregroundStyle(.secondary) }
                            if let remark = entry.remark { WarningLabel(text: remark) }
                            if let evidence = entry.evidence { Text("\(evidence.text). \(evidence.source).").foregroundStyle(.secondary) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Section {
                        ForEach(entry.row.options, id: \.self) { option in
                            Button { choose(option.points, entry) } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(option.text).font(.title3)
                                        if option == entry.suggestion { Text("What the app found").font(.footnote).foregroundStyle(.blue) }
                                    }
                                    Spacer()
                                    if option == entry.answer { Image(systemName: "checkmark").accessibilityLabel("Your answer") }
                                    Text("\(option.points)").font(.title3.monospacedDigit()).foregroundStyle(.secondary).accessibilityLabel("\(option.points) points")
                                }
                                .frame(minHeight: 44)
                            }
                            .foregroundStyle(.primary)
                        }
                    } footer: {
                        Text("The words and points are the form's own.")
                    }
                    if entry.id == "destination" {
                        let place = flight.destination ?? flight.airport
                        Section {
                            Toggle("\(place) is familiar to me", isOn: .init(get: { model.state.familiarAirports?.contains(place) == true }, set: { isFamiliar in
                                model.state.familiarAirports = (model.state.familiarAirports ?? []).filter { $0 != place } + (isFamiliar ? [place] : [])
                            }))
                        } footer: {
                            Text("Remembered for your next flights there.")
                        }
                    }
                    if entry.answer != nil { Button("Leave this row open", role: .destructive) { choose(nil, entry) } }
                }
            }
            .navigationTitle(rows.count > 1 ? "\(index + 1) of \(rows.count)" : "Risk form").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if rows.count > 1 {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Back") { index -= 1 }.disabled(index == 0)
                        Spacer()
                        Button("Skip") { next() }
                    }
                }
            }
        }
    }

    private func choose(_ points: Int?, _ entry: Frat.Entry) {
        model.state[flight: id]?.answer(entry, points: points, at: .now)
        next()
    }

    private func next() {
        if index + 1 < rows.count { index += 1 } else if let finished { finished() } else { dismiss() }
    }
}

/// Everything the app filled in, with where it comes from, to confirm at once.
struct FratConfirmView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    var finished: (() -> Void)?

    var body: some View {
        List {
            if let flight = model.state[flight: id], let draft = model.fratDraft(for: flight) {
                let entries = draft.entries.filter { $0.status == .suggested }
                Section { ForEach(entries) { FratEntryRow(entry: $0) } } footer: {
                    Text("Compare each with its source. If one is wrong, go back and tap that row. If the forecast changes later, the row asks for another look.")
                }
                Section {
                    Button("These \(entries.count) are right") {
                        for entry in entries { model.state[flight: id]?.answer(entry, points: entry.suggestion?.points, at: .now) }
                        if let finished { finished() } else { dismiss() }
                    }
                    .bold()
                }
            }
        }
        .navigationTitle("Filled in by the app").navigationBarTitleDisplayMode(.inline)
    }
}
