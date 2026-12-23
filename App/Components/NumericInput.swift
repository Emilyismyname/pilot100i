import PerformanceCore
import SwiftUI

/// A number entered by typing or by slider, always in step. Nil means not entered.
/// `unit`, `value` and `range` are in the stored unit. The pilot may see another one (`DisplayUnit`).
/// Typed values outside the slider's range are kept and flagged, never clamped.
struct NumericInput: View {
    let label: String
    let unit: String
    @Binding var value: Double?
    let range: ClosedRange<Double>
    var step = 1.0
    var decimals = 0

    @Environment(AppModel.self) private var model
    @State private var text = ""
    @FocusState private var editing: Bool
    @ScaledMetric private var fieldWidth = 110.0 // grows with the text, so no digit is cut off

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                TextField("Not set", text: $text)
                    .keyboardType(range.lowerBound < 0 ? .numbersAndPunctuation : .decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .frame(maxWidth: fieldWidth, minHeight: 44)
                    .focused($editing)
                    .accessibilityLabel("\(label), \(display.name)")
                Text(display.name).foregroundStyle(.secondary)
            }
            Slider(value: sliderValue, in: shownRange, step: (converted ? 1 : step) * (model.state.largerSliderSteps == true ? 5 : 1))
                .accessibilityLabel(label)
                .accessibilityValue(value.map { "\(formatted($0)) \(display.name)" } ?? "Not set")
            if let message { Text(message).font(.footnote).foregroundStyle(.red) }
        }
        .onAppear { text = value.map(formatted) ?? "" }
        .onChange(of: display) { text = value.map(formatted) ?? "" }
        .onChange(of: value) { if !editing { text = value.map(formatted) ?? "" } }
        .onChange(of: text) { if editing { value = parsed } }
        .onChange(of: editing) { if !editing, parsed != nil { text = value.map(formatted) ?? "" } }
        .toolbar {
            if editing {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { editing = false }
                }
            }
        }
    }

    private var sliderValue: Binding<Double> {
        Binding(
            get: { min(max(value.map(display.shown) ?? shownRange.lowerBound, shownRange.lowerBound), shownRange.upperBound) },
            set: { editing = false; value = display.stored($0) })
    }

    private var display: DisplayUnit { .of(unit, model.state) }
    private var converted: Bool { display.name != unit }
    private var shownRange: ClosedRange<Double> {
        converted ? display.shown(range.lowerBound).rounded(.up)...display.shown(range.upperBound).rounded(.down) : range
    }

    private var parsed: Double? { (try? Double(text, format: .number)).map(display.stored) }

    private var message: String? {
        if !text.isEmpty && parsed == nil { return "Enter a number." }
        if let value, !range.contains(value) {
            return "Outside the usual range, \(formatted(range.lowerBound)) to \(formatted(range.upperBound)) \(display.name)."
        }
        return nil
    }

    private func formatted(_ number: Double) -> String {
        display.shown(number).formatted(.number.grouping(.never).precision(.fractionLength(0...(converted ? 1 : decimals))))
    }
}
