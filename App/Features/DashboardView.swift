import PerformanceCore
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let session = model.state.session
        List {
            Section("Aircraft") {
                if model.state.profiles.isEmpty {
                    Text("Add an aircraft in the Aircraft tab.").foregroundStyle(.secondary)
                } else {
                    Picker("Tail number", selection: $model.state.selectedProfileID) {
                        Text("None").tag(UUID?.none)
                        ForEach(model.state.profiles) { Text($0.tailNumber).tag(Optional($0.id)) }
                    }
                }
                if let dataset = model.dataset, let profile = model.state.selectedProfile {
                    NavigationLink { WeightAndBalanceView() } label: {
                        Outcome { try WeightAndBalance.evaluate(dataset, profile: profile, loading: session.loading()) } content: { result in
                            VStack(spacing: 8) {
                                ResultRow(label: "Takeoff", value: "\(result.takeoff.weightLb.shown()) lb", note: result.takeoffStatus.text, status: result.takeoffStatus.display(dataset.verification))
                                ResultRow(label: "Landing", value: "\(result.landing.weightLb.shown()) lb", note: result.landingStatus.text, status: result.landingStatus.display(dataset.verification))
                                if dataset.verification != .independentlyVerified { WarningLabel(text: "Unverified POH data").frame(maxWidth: .infinity, alignment: .leading) }
                                if result.burnExcursion != nil { ResultRow(label: "CG in flight", value: "Out of limits", status: .exceeded) }
                            }
                        }
                    }
                }
            }
            airport(session.departure, "Departure")
            airport(session.destination, "Destination")
            Section("Cruise") {
                NavigationLink { CruiseView() } label: {
                    if let dataset = model.dataset, let altitude = session.cruiseAltitudeFt, let oat = session.cruiseOATC {
                        Outcome { try Cruise.performance(dataset, percentPower: session.cruisePower, pressureAltitudeFt: altitude, oatC: oat) } content: {
                            ResultRow(label: "\($0.percentPower)% power", value: "\($0.tasKt.shown()) kt", note: "\($0.fuelFlowGPH.shown(1)) gal/h, \($0.rpm.shown()) RPM. Unverified POH data.")
                        }
                    } else {
                        Text("Enter cruise altitude and temperature").foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                LabeledContent("Takeoff distance", value: "Not available yet")
                LabeledContent("Landing distance", value: "Not available yet")
                LabeledContent("Weather and airport data", value: "Entered by hand")
            } footer: {
                Text("For planning only. Use the approved POH, current weather and NOTAMs, and your own judgment.")
            }
        }
    }

    private func airport(_ airport: AirportConditions, _ title: String) -> some View {
        Section(airport.identifier.isEmpty ? title : "\(title), \(airport.identifier)") {
            NavigationLink { AtmosphereView() } label: {
                Outcome { try airport.pressureAltitudeFt() } content: { altitude in
                    VStack {
                        ResultRow(label: "Pressure altitude", value: "\(altitude.shown()) ft")
                        if let oat = airport.oatC {
                            Outcome { try Atmosphere.densityAltitude(pressureAltitudeFt: altitude, oatC: oat) } content: { ResultRow(label: "Density altitude", value: "\($0.shown()) ft") }
                        }
                    }
                }
            }
            NavigationLink { WindView() } label: {
                Outcome { try airport.windComponents() } content: { wind in
                    VStack {
                        ResultRow(label: wind.headwindKt >= 0 ? "Headwind" : "Tailwind", value: "\(abs(wind.headwindKt).shown()) kt")
                        ResultRow(label: "Crosswind", value: "\(abs(wind.crosswindKt).shown()) kt")
                    }
                }
            }
        }
    }
}
