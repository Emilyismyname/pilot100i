import PerformanceCore
import SwiftUI

struct FuelView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let session = $model.state.session
        List {
            if let dataset = model.dataset {
                Outcome { try FuelPlan.forFlight(dataset, model.state) } content: { plan in
                    Section("Result") {
                        ResultRow(label: "Fuel needed", value: "\(plan.requiredGal.shown(1)) gal", note: "Taxi, trip and reserve")
                        LandingFuelRow(plan: plan)
                        ResultRow(label: "Above reserve", value: "\(plan.aboveReserveGal.shown(1)) gal", note: "Reserve is \(plan.reserveGal.shown(1)) gal")
                        DetailsLink(trace: plan.trace, dataset: dataset)
                    }
                    Section("Trip") {
                        ResultRow(label: "Time", value: duration(plan.minutes), note: "Takeoff to landing")
                        ResultRow(label: "Groundspeed", value: "\(plan.groundspeedKt.shown()) kt", note: "At cruise")
                        ForEach(plan.legs, id: \.self) { leg in
                            LabeledContent(leg.name, value: "\(leg.minutes.shown()) min, \(leg.fuelGal.shown(1)) gal, \(leg.distanceNm.shown()) nm")
                        }
                    }
                    Section("With the fuel on board, reserve kept") {
                        if let endurance = plan.endurance {
                            ResultRow(label: "Endurance", value: duration(endurance.minutes))
                            ResultRow(label: "Range", value: "\(endurance.rangeNm.shown()) nm", note: "With this wind")
                        } else {
                            Text("Not enough fuel for climb, descent and reserve.").foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    NumericInput(label: "Trip distance", unit: "nm", value: session.tripDistanceNm, range: 0...600, step: 5)
                    NumericInput(label: "Headwind, tailwind -", unit: "kt", value: session.cruiseHeadwindKt, range: -60...60)
                    NumericInput(label: "My reserve", unit: "min", value: session.reserveMinutes, range: 0...120, step: 5)
                    NumericInput(label: "Usable fuel", unit: "gal", value: session.fuelGal, range: 0...dataset.limits.usableFuelGal, decimals: 1)
                    NumericInput(label: "Taxi fuel", unit: "lb", value: session.taxiFuelLb, range: 0...30, decimals: 1)
                } header: {
                    Text("Trip and fuel")
                } footer: {
                    Text("Use the wind at cruise altitude. The reserve is your own choice, not a legal minimum. Check the regulations and your school's rule.")
                }
                Section("Where the numbers come from") {
                    NavigationLink("Climb") { TravelView(phase: .climb) }
                    NavigationLink("Cruise performance") { CruiseView() }
                    NavigationLink("Descent") { TravelView(phase: .descent) }
                }
            }
        }
        .navigationTitle("Fuel planning")
    }

    private func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return total < 60 ? "\(total) min" : "\(total / 60) h \(total % 60) min"
    }
}

/// Never green: enough fuel on paper does not make a flight safe.
struct LandingFuelRow: View {
    let plan: FuelPlanResult

    var body: some View {
        ResultRow(label: "Fuel on landing", value: "\(plan.landingGal.shown(1)) gal",
                  note: plan.landingGal < 0 ? "Not enough fuel for the trip" : plan.aboveReserveGal < 0 ? "Less than your reserve" : nil,
                  status: plan.aboveReserveGal < 0 ? .exceeded : .neutral)
    }
}
