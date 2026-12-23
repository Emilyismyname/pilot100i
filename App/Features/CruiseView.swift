import PerformanceCore
import SwiftUI

struct CruiseView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let session = model.state.session
        List {
            if let dataset = model.dataset {
                Section("Result") {
                    Outcome { try cruise(dataset, session, session.cruisePower) } content: { result in
                        ResultRow(label: "True airspeed", value: "\(result.tasKt.shown()) kt", note: result.trace.category.rawValue)
                        ResultRow(label: "Engine speed", value: "\(result.rpm.shown()) RPM")
                        ResultRow(label: "Fuel flow", value: "\(result.fuelFlowGPH.shown(1)) gal/h", note: "Best economy mixture")
                        DetailsLink(trace: result.trace, dataset: dataset)
                    }
                }
                Section("Conditions") {
                    Picker("Power", selection: $model.state.session.cruisePower) {
                        ForEach(dataset.cruise.map(\.percentPower), id: \.self) { Text("\($0)%") }
                    }
                    .pickerStyle(.segmented)
                    NumericInput(label: "Pressure altitude", unit: "ft", value: $model.state.session.cruiseAltitudeFt, range: 0...10_000, step: 500)
                    NumericInput(label: "Indicated OAT", unit: "°C", value: $model.state.session.cruiseOATC, range: -20...45, decimals: 1)
                }
                Section("Compare power settings") {
                    ForEach(dataset.cruise.map(\.percentPower), id: \.self) { power in
                        LabeledContent("\(power)%") {
                            Outcome { try cruise(dataset, session, power) } content: {
                                Text("\($0.tasKt.shown()) kt, \($0.fuelFlowGPH.shown(1)) gal/h, \(($0.tasKt / $0.fuelFlowGPH).shown(1)) nm/gal")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Cruise performance")
    }

    private func cruise(_ dataset: AircraftDataset, _ session: FlightSession, _ power: Int) throws -> CruiseResult {
        guard let altitude = session.cruiseAltitudeFt, let oat = session.cruiseOATC else {
            throw PerformanceError.missingData("Enter pressure altitude and temperature.")
        }
        return try Cruise.performance(dataset, percentPower: power, pressureAltitudeFt: altitude, oatC: oat)
    }
}
