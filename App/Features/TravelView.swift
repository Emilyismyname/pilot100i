import PerformanceCore
import SwiftUI

/// Climb from the departure to cruise altitude, or descent from there to the destination.
struct TravelView: View {
    let phase: AircraftDataset.TravelPhase
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let dataset = model.dataset {
                Section("Result") {
                    Notes(texts: dataset.unverifiedNote, dataset: dataset) // also covers a rate of climb without a cruise altitude
                    Outcome { try Travel.evaluate(dataset, phase, airport: Travel.airport(model.state, phase), cruise: Travel.cruise(model.state)) } content: { result in
                        ResultRow(label: "Time", value: "\(result.minutes.shown()) min", note: result.trace.category.rawValue)
                        ResultRow(label: "Fuel", value: "\(result.fuelGal.shown(1)) gal", note: phase == .climb ? "Without start, taxi and takeoff" : nil)
                        ResultRow(label: "Distance", value: "\(result.distanceNm.shown()) nm", note: "No wind")
                        NavigationLink("Calculation details") { TraceView(trace: result.trace, dataset: dataset) }
                    }
                }
                if phase == .climb {
                    Section("Rate of climb") {
                        rate(dataset, "At the departure") { try Travel.airport(model.state, .climb) }
                        rate(dataset, "At cruise altitude") { try Travel.cruise(model.state) }
                    }
                    if let climb = try? Travel.evaluate(dataset, .climb, airport: Travel.airport(model.state, .climb), cruise: Travel.cruise(model.state)) {
                        Section {
                            ResultRow(label: "Average", value: "\(climb.gradientFtPerNm.shown()) ft/nm", note: "\(climb.heightFt.shown()) ft in \(climb.distanceNm.shown(1)) nm. Worked out by this app, not a POH figure.")
                        } header: {
                            Text("Climb gradient")
                        } footer: {
                            Text("Averaged over the whole climb in still air. A tailwind or cold air makes it flatter. Do not use it to clear obstacles.")
                        }
                    }
                }
                if let chart = dataset.travelCharts.first(where: { $0.phase == phase }) {
                    Section("Only valid for") { ForEach(phase == .climb ? dataset.climbRate.conditions : chart.conditions, id: \.self) { Text($0).font(.footnote) } }
                }
                Section("Where the numbers come from") {
                    NavigationLink("Airport and temperature") { AtmosphereView(end: phase == .climb ? .departure : .destination) }
                    NavigationLink("Cruise altitude and temperature") { CruiseView() }
                }
            }
        }
        .navigationTitle(phase == .climb ? "Climb" : "Descent")
    }

    private func rate(_ dataset: AircraftDataset, _ title: String, _ point: () throws -> Travel.Point) -> some View {
        Outcome { try Travel.rateOfClimb(dataset, at: point()) } content: { result in
            ResultRow(label: title, value: "\(result.ftPerMin.shown()) ft/min", note: result.trace.category.rawValue)
            NavigationLink("\(title), details") { TraceView(trace: result.trace, dataset: dataset) }
        }
    }
}
