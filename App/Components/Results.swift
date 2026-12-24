import PerformanceCore
import SwiftUI

enum Status {
    case good, caution, exceeded, neutral

    var color: Color {
        switch self {
        case .good: .green
        case .caution: .orange
        case .exceeded: .red
        case .neutral: .primary
        }
    }

    /// Shown with the color so the meaning never depends on color alone.
    var icon: String? {
        switch self {
        case .good: "checkmark.circle"
        case .caution: "exclamationmark.triangle"
        case .exceeded: "xmark.octagon"
        case .neutral: nil
        }
    }
}

struct ResultRow: View {
    let label: String
    let value: String
    var note: String?
    var status = Status.neutral

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                Spacer()
                if let icon = status.icon { Image(systemName: icon).foregroundStyle(status.color) }
                Text(value).font(.title2.monospacedDigit().bold())
            }
            if let note { Text(note).font(.footnote).foregroundStyle(noteColor) }
        }
        .accessibilityElement(children: .combine)
    }

    /// Orange text is hard to read on white, so a caution only colors its icon.
    private var noteColor: Color {
        switch status {
        case .neutral: .secondary
        case .exceeded: .red
        case .good, .caution: .primary
        }
    }
}

/// Shows the result, or the reason there is none.
struct Outcome<Value, Content: View>: View {
    let result: Result<Value, any Error>
    @ViewBuilder let content: (Value) -> Content

    init(_ compute: () throws -> Value, @ViewBuilder content: @escaping (Value) -> Content) {
        result = Result { try compute() }
        self.content = content
    }

    var body: some View {
        switch result {
        case let .success(value): content(value)
        case let .failure(error):
            Label(error.localizedDescription, systemImage: "minus.circle").foregroundStyle(.secondary)
        }
    }
}

struct WarningLabel: View {
    let text: String

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange) }.font(.footnote)
    }
}

/// Notes that are the same on every flight. "Got it" puts one away until the aircraft data changes.
struct Notes: View {
    let texts: [String]
    let dataset: AircraftDataset
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(texts.filter { !model.state.hasAcknowledged($0, dataset) }, id: \.self) { text in
            HStack {
                WarningLabel(text: text)
                Spacer()
                Button("Got it") { model.state.acknowledge(text, dataset) }
                    .buttonStyle(.borderless).font(.footnote).frame(minHeight: 44)
                    .accessibilityHint("Puts this note away")
            }
        }
    }
}

extension AircraftDataset {
    /// One entry until the dataset has been verified, then none.
    var unverifiedNote: [String] {
        verification == .independentlyVerified ? [] : ["POH data not independently verified. Check against your POH."]
    }
}

struct DetailsLink: View {
    let trace: CalculationTrace
    let dataset: AircraftDataset

    var body: some View {
        ForEach(trace.warnings, id: \.self) { WarningLabel(text: $0) }
        Notes(texts: trace.notes + dataset.unverifiedNote, dataset: dataset)
        NavigationLink("Calculation details") { TraceView(trace: trace, dataset: dataset) }
    }
}

struct TraceView: View {
    let trace: CalculationTrace
    let dataset: AircraftDataset

    var body: some View {
        List {
            Section("Source") {
                LabeledContent("Kind of result", value: trace.category.rawValue)
                LabeledContent("Document", value: dataset.document)
                LabeledContent("Revision", value: dataset.revision)
                if let source = trace.source {
                    LabeledContent("Figure or paragraph", value: source.item)
                    LabeledContent("Page", value: "\(source.page) (PDF page \(source.pdfPage))")
                }
                LabeledContent("Dataset status", value: dataset.verification == .independentlyVerified ? "Independently verified" : "Not independently verified")
            }
            lines("Inputs", trace.inputs)
            lines("Steps", trace.steps)
            texts("Assumptions", trace.assumptions)
            texts("Warnings", trace.warnings)
            texts("Notes", trace.notes)
        }
        .navigationTitle("Calculation details")
    }

    @ViewBuilder private func lines(_ title: String, _ lines: [CalculationTrace.Line]) -> some View {
        if !lines.isEmpty { Section(title) { ForEach(lines, id: \.self) { LabeledContent($0.label, value: $0.value) } } }
    }

    @ViewBuilder private func texts(_ title: String, _ texts: [String]) -> some View {
        if !texts.isEmpty { Section(title) { ForEach(texts, id: \.self) { Text($0) } } }
    }
}

extension Double {
    /// Rounded for display only. Calculations keep full precision.
    func shown(_ decimals: Int = 0) -> String { formatted(.number.precision(.fractionLength(decimals))) }
}

extension Date {
    /// Such as "5 minutes ago".
    var ago: String { timeIntervalSinceNow > -60 ? "just now" : formatted(.relative(presentation: .numeric)) }
}
