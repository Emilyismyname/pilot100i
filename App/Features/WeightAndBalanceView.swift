import Charts
import PerformanceCore
import SwiftUI

struct WeightAndBalanceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let session = $model.state.session
        List {
            if let dataset = model.dataset, let profile = model.state.selectedProfile {
                Section(profile.tailNumber) {
                    Outcome { try WeightAndBalance.evaluate(dataset, profile: profile, loading: model.state.loading(dataset)) } content: { result in
                        EnvelopeChart(dataset: dataset, result: result)
                        point("Ramp", result.ramp, result.rampStatus, dataset)
                        point("Takeoff", result.takeoff, result.takeoffStatus, dataset)
                        point("Landing", result.landing, result.landingStatus, dataset)
                        if let bad = result.burnExcursion {
                            ResultRow(label: "During the flight", value: "\(bad.cgIn.shown(1)) in",
                                      note: "CG leaves the limits at \(bad.weightLb.shown()) lb.", status: .exceeded)
                        }
                        ResultRow(label: "Remaining payload", value: "\(result.remainingPayloadLb.shown()) lb",
                                  status: result.remainingPayloadLb < 0 ? .exceeded : .neutral)
                        ResultRow(label: "Useful load", value: "\(result.usefulLoadLb.shown()) lb")
                        DetailsLink(trace: result.trace, dataset: dataset)
                    }
                }
                Section {
                    NumericInput(label: "Pilot", unit: "lb", value: session.pilotLb, range: 0...350)
                    NumericInput(label: "Front passenger", unit: "lb", value: session.frontPassengerLb, range: 0...350)
                    if profile.rearSeatInstalled {
                        NumericInput(label: "Rear passenger", unit: "lb", value: session.rearPassengerLb, range: 0...350)
                    }
                    NumericInput(label: "Usable fuel", unit: "gal", value: session.fuelGal, range: 0...dataset.limits.usableFuelGal, decimals: 1)
                    NumericInput(label: "Taxi fuel", unit: "lb", value: session.taxiFuelLb, range: 0...30, decimals: 1)
                    NumericInput(label: "Flight fuel burn", unit: "gal", value: session.flightBurnGal, range: 0...dataset.limits.usableFuelGal, decimals: 1)
                    if let planned = try? FuelPlan.forFlight(dataset, model.state).tripGal {
                        Text(session.wrappedValue.flightBurnGal == nil
                            ? "Using \(planned.shown(1)) gal from the fuel plan. Type a number to use your own."
                            : "The fuel plan gives \(planned.shown(1)) gal. Clear the number above to use it.").font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Loading")
                } footer: {
                    Text("The POH allows \(dataset.loading.taxiFuelAllowanceLb.shown()) lb for start, taxi and run-up. It publishes no baggage station, so baggage cannot be entered.")
                }
            } else {
                Text("Add or select an aircraft under More, Aircraft, first.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Weight and balance")
    }

    private func point(_ label: String, _ point: LoadPoint, _ status: LoadStatus, _ dataset: AircraftDataset) -> some View {
        ResultRow(label: label, value: "\(point.weightLb.shown()) lb, \(point.cgIn.shown(1)) in", note: status.text, status: status.display(dataset.verification))
    }
}

extension LoadStatus {
    var text: String {
        switch self {
        case .within: "Within POH weight and CG limits"
        case .onLimitWhenRounded: "On the CG limit only after rounding to 0.1 in"
        case let .overweight(by): "\(by.shown(1)) lb over the maximum"
        case let .forwardOfLimit(by): "CG \(by.shown(2)) in forward of the limit"
        case let .aftOfLimit(by): "CG \(by.shown(2)) in aft of the limit"
        case .noPublishedCGLimit: "OK on the ramp. The POH gives no CG limit at this weight."
        }
    }

    /// Green only once the limits themselves have been verified. Until then a pass stays neutral.
    func display(_ verification: VerificationStatus) -> Status {
        switch self {
        case .within: verification == .independentlyVerified ? .good : .neutral
        case .onLimitWhenRounded: .caution
        case .noPublishedCGLimit: .neutral
        case .overweight, .forwardOfLimit, .aftOfLimit: .exceeded
        }
    }
}

private struct EnvelopeChart: View {
    let dataset: AircraftDataset
    let result: WeightAndBalanceResult

    var body: some View {
        // The POH chart starts at 1,200 lb.
        let limit = dataset.envelope.forwardLimit, aft = dataset.envelope.aftLimitIn
        let outline: [(Double, Double)] = [(limit[0].cgIn, 1_200)] + limit.map { ($0.cgIn, $0.weightLb) } + [(aft, limit.last!.weightLb), (aft, 1_200), (limit[0].cgIn, 1_200)]
        // Always shows the whole envelope, and widens for a point outside it.
        let points = [result.ramp, result.takeoff, result.landing]
        let xRange = min(limit[0].cgIn, points.map(\.cgIn).min()!) - 1...max(aft, points.map(\.cgIn).max()!) + 1
        let yTop = max(limit.last!.weightLb, points.map(\.weightLb).max()!) + 50
        Chart {
            ForEach(Array(outline.enumerated()), id: \.offset) { _, corner in
                LineMark(x: .value("CG", corner.0), y: .value("Weight", corner.1), series: .value("Line", "Envelope"))
                    .foregroundStyle(Color.primary)
            }
            ForEach(Array([result.takeoff, result.landing].enumerated()), id: \.offset) { _, end in
                LineMark(x: .value("CG", end.cgIn), y: .value("Weight", end.weightLb), series: .value("Line", "Fuel burn"))
                    .foregroundStyle(.blue)
            }
            ForEach([("Ramp", result.ramp), ("Takeoff", result.takeoff), ("Landing", result.landing)], id: \.0) { name, point in
                PointMark(x: .value("CG", point.cgIn), y: .value("Weight", point.weightLb))
                    .symbol(by: .value("Condition", name))
                    .foregroundStyle(.blue)
            }
        }
        .chartXScale(domain: xRange)
        .chartYScale(domain: 1_200...yTop)
        .chartXAxisLabel("CG, inches aft of datum")
        .chartYAxisLabel("Weight, lb")
        .frame(height: 260)
        .accessibilityLabel("Center of gravity envelope. The rows below give each point.")
    }
}
