import PerformanceCore
import SwiftUI

/// Takeoff at the departure or landing at the destination, for the flight being planned.
struct DistanceView: View {
    let phase: AircraftDataset.Phase
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let session = $model.state.session
        let airport = phase == .takeoff ? session.departure : session.destination
        List {
            if let dataset = model.dataset {
                // A warning that applies to both distances is shown once, below them.
                let rollWarnings = warnings(dataset, over50Ft: false), shared = warnings(dataset, over50Ft: true).filter { rollWarnings.contains($0) }
                Section("POH distance") {
                    distance(dataset, "Ground roll", over50Ft: false, shared)
                    distance(dataset, "Over a 50 ft obstacle", over50Ft: true, shared)
                    ForEach(shared, id: \.self) { WarningLabel(text: $0) }
                    Notes(texts: dataset.unverifiedNote, dataset: dataset)
                }
                if let wind = try? airport.wrappedValue.windComponents().headwindKt, wind > 0,
                   (try? Distance.forFlight(dataset, model.state, phase, over50Ft: true, usingWind: false)) != nil || (try? Distance.forFlight(dataset, model.state, phase, over50Ft: false, usingWind: false)) != nil {
                    Section("Without the headwind") {
                        noWind(dataset, "Ground roll", over50Ft: false)
                        noWind(dataset, "Over a 50 ft obstacle", over50Ft: true)
                    }
                }
                Section {
                    if phase == .takeoff {
                        Picker("Flaps", selection: session.takeoffFlapsDeg) {
                            ForEach(charts(dataset).map(\.flapsDeg), id: \.self) { Text($0 == 0 ? "Flaps up" : "Flaps \($0)°").tag(Optional($0)) }
                        }
                        .pickerStyle(.segmented)
                    }
                    NumericInput(label: "My safety margin", unit: "%", value: session.distanceMarginPercent, range: 0...100, step: 5)
                    NumericInput(label: "Runway available", unit: "ft", value: airport.runwayLengthFt, range: 0...15_000, step: 100)
                    if let runway = airport.wrappedValue.runway, airport.wrappedValue.runwayLengthFt == runway.lengthFt {
                        Text("Runway \(runway.name), whole pavement. Check the Chart Supplement for a shorter usable length.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let chart = charts(dataset).first(where: { phase == .landing || $0.flapsDeg == model.state.session.takeoffFlapsDeg }) {
                    Section("Only valid for") { ForEach(chart.conditions, id: \.self) { Text($0).font(.footnote) } }
                }
                Section {
                    NavigationLink("Airport and weather") { AirportWeatherView(end: end) }
                    NavigationLink("Airport and temperature") { AtmosphereView(end: end) }
                    NavigationLink("Runway and wind") { WindView(end: end) }
                    NavigationLink("Weight and fuel") { WeightAndBalanceView() }
                } header: {
                    Text("Where the numbers come from")
                } footer: {
                    Text("Uses \(phase == .takeoff ? "takeoff weight and the departure airport" : "landing weight and the destination airport").")
                }
                if phase == .takeoff, let flaps = model.state.session.takeoffFlapsDeg {
                    Section("Speeds from the graph") {
                        ForEach(dataset.reference.filter { $0.group == "Takeoff speeds, flaps \(flaps == 0 ? "up" : "\(flaps)°")" }, id: \.self) {
                            LabeledContent($0.name, value: $0.value)
                        }
                    }
                }
            }
        }
        .navigationTitle(phase == .takeoff ? "Takeoff" : "Landing")
    }

    private var end: FlightEnd { phase == .takeoff ? .departure : .destination }

    private func charts(_ dataset: AircraftDataset) -> [AircraftDataset.DistanceChart] {
        dataset.distanceCharts.filter { $0.phase == phase && $0.over50Ft }
    }

    private func warnings(_ dataset: AircraftDataset, over50Ft: Bool) -> [String] {
        (try? Distance.forFlight(dataset, model.state, phase, over50Ft: over50Ft))?.trace.warnings ?? []
    }

    @ViewBuilder private func distance(_ dataset: AircraftDataset, _ title: String, over50Ft: Bool, _ shared: [String]) -> some View {
        let session = model.state.session
        let runway = (phase == .takeoff ? session.departure : session.destination).runwayLengthFt
        Outcome { try Distance.forFlight(dataset, model.state, phase, over50Ft: over50Ft) } content: { result in
            let margin = session.distanceMarginPercent ?? 0
            ResultRow(label: title, value: "\(result.distanceFt.shown()) ft", note: result.trace.category.rawValue)
            if margin != 0 {
                Outcome { try result.withMargin(percent: margin) } content: {
                    ResultRow(label: "With my \(margin.shown())%", value: "\($0.shown()) ft", note: "My margin, not from the POH")
                }
            }
            if let runway {
                Outcome { try result.use(ofRunwayFt: runway, marginPercent: margin) } content: { RunwayUseRow(use: $0) }
            }
            ForEach(result.trace.warnings.filter { !shared.contains($0) }, id: \.self) { WarningLabel(text: $0) }
            Notes(texts: result.trace.notes, dataset: dataset)
            NavigationLink("\(title), details") { TraceView(trace: result.trace, dataset: dataset) }
        }
    }

    private func noWind(_ dataset: AircraftDataset, _ title: String, over50Ft: Bool) -> some View {
        Outcome { try Distance.forFlight(dataset, model.state, phase, over50Ft: over50Ft, usingWind: false) } content: { result in
            LabeledContent { Text("\(result.distanceFt.shown()) ft") } label: {
                Text(title)
                Text(result.trace.category.rawValue)
            }
        }
    }
}

/// Never green: enough runway on paper does not make a takeoff or landing safe.
struct RunwayUseRow: View {
    let use: RunwayUse

    var body: some View {
        ResultRow(label: "Runway", value: "\(abs(use.leftFt).shown()) ft \(use.leftFt < 0 ? "short" : "left")",
                  note: "Uses \(use.percentUsed.shown())% of it", status: use.leftFt < 0 ? .exceeded : .neutral)
    }
}
