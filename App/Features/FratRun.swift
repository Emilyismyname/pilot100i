import AppIntents
import PerformanceCore
import SwiftUI

/// The whole risk form in one go: newest weather, the pilot's questions, what the app filled in, then the result.
struct FratRun: View {
    private enum Step { case updating, questions([String]), confirm, result }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = Step.updating
    let id: UUID

    var body: some View {
        switch step {
        case .updating:
            VStack(spacing: 24) {
                ProgressView("Getting the newest weather").font(.title3).controlSize(.large)
                Button("Continue without it") { next() }
            }
            .task {
                await model.prepareEverything(id)
                // Leaving this step stops the download, and must not bring the pilot back.
                if case .updating = step { next() }
            }
        case let .questions(rows):
            FratQuestions(id: id, rows: rows, finished: { afterQuestions() })
        case .confirm:
            NavigationStack {
                FratConfirmView(id: id, finished: { step = .result })
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            }
        case .result:
            NavigationStack { result }
        }
    }

    private var draft: Frat.Draft? { model.state[flight: id].flatMap { model.fratDraft(for: $0) } }

    /// The rows only the pilot can answer today.
    private var open: [String] { draft?.entries.filter { ($0.status == .open || $0.status == .review) && !$0.isForLater }.map(\.id) ?? [] }

    private func next() { if open.isEmpty { afterQuestions() } else { step = .questions(open) } }

    private func afterQuestions() { step = (draft?.count(.suggested) ?? 0) > 0 ? .confirm : .result }

    private var result: some View {
        List {
            if let frat = model.policy?.frat, let flight = model.state[flight: id], let draft {
                Section {
                    FratScore(draft: draft, frat: frat)
                    ForEach(draft.score.mustDiscuss, id: \.self) { WarningLabel(text: $0) }
                    let later = draft.entries.filter { $0.status != .done && $0.isForLater }.count
                    if later > 0 { Label("\(later) more on the day of the flight", systemImage: "calendar") }
                    if !open.isEmpty { Button("Answer the \(open.count) you skipped") { step = .questions(open) }.bold() }
                } footer: {
                    Text("Preparation only. The official form still has to be filled in and signed.")
                }
                Section("Front of the sheet") {
                    if let sheet = try? model.fratFront(for: flight) {
                        if sheet.needs.isEmpty { Label("Every line is filled in", systemImage: "checkmark.circle") } else { WarningLabel(text: "Still needs \(sheet.needs.joined(separator: ", ")).") }
                        ForEach(sheet.warnings, id: \.self) { WarningLabel(text: $0) }
                    } else {
                        WarningLabel(text: "Not filled in yet.")
                    }
                    NavigationLink { FratSheetView(id: id) } label: { Label("Copy to paper", systemImage: "doc.text") }.bold()
                }
            } else {
                Text("The form is missing from this copy of the app.")
            }
        }
        .navigationTitle("Your FRAT").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

struct SiriHelpView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section {
                ForEach(["Complete my FRAT", "Check my next flight in Pilot 100i", "Takeoff numbers in Pilot 100i", "Change my aircraft in Pilot 100i", "Change my fuel in Pilot 100i", "Schedule a flight in Pilot 100i"], id: \.self) { Text("\"\($0)\"") }
            } header: {
                Text("Say \"Hey Siri\", then")
            } footer: {
                Text("If Siri does not know \"Complete my FRAT\", add \"in Pilot 100i\". Siri never reads out your answers or your score.")
            }
            Section {
                Text("1. In the Shortcuts app, tap Automation, then +, then Time of Day.")
                Text("2. Choose a time, such as 6 AM, Daily and Run Immediately.")
                Text("3. Search for Check my next flight and choose it.")
                ShortcutsLink()
                if model.state.wantsReminders != true { Button("Allow notifications") { Task { await model.turnOnReminders() } } }
            } header: {
                Text("Check the weather by itself")
            } footer: {
                Text("It works with the app closed and shows a notification when your flight is within two days. Add more times to keep the Home Screen widget fresh: weather over three hours old turns it gray.")
            }
        }
        .navigationTitle("Siri and automatic checks").navigationBarTitleDisplayMode(.inline)
    }
}
