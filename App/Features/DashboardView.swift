import PerformanceCore
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if let note = model.dataset?.unverifiedNote.first { WarningLabel(text: note) }
            ForEach(model.state.dashboardSections, id: \.self) { section in
                switch section {
                case .aircraft: aircraft
                case .departure: airport(model.state.session.departure, .departure)
                case .destination: airport(model.state.session.destination, .destination)
                case .travel: climbCruiseDescent
                case .fuel: fuel
                }
            }
            Section {} footer: {
                Text("For planning only. Use the approved POH, current weather and NOTAMs, and your own judgment.")
            }
        }
        .refreshable { await model.refreshWeatherOrExplain() }
        .navigationTitle("Flight summary")
        .toolbar { NavigationLink { FlightsView() } label: { Label("Saved plans", systemImage: "tray.full") } }
    }

    private var aircraft: some View {
        @Bindable var model = model
        return Section("Aircraft") {
            if model.state.profiles.isEmpty {
                Text("Add an aircraft under More, Aircraft.").foregroundStyle(.secondary)
            } else {
                Picker("Tail number", selection: $model.state.selectedProfileID) {
                    Text("None").tag(UUID?.none)
                    ForEach(model.state.profiles) { Text($0.tailNumber).tag(Optional($0.id)) }
                }
            }
            if let dataset = model.dataset, let profile = model.state.selectedProfile {
                NavigationLink { WeightAndBalanceView() } label: {
                    Outcome { try WeightAndBalance.evaluate(dataset, profile: profile, loading: model.state.loading(dataset)) } content: { result in
                        VStack(spacing: 8) {
                            ResultRow(label: "Takeoff", value: "\(result.takeoff.weightLb.shown()) lb", note: result.takeoffStatus.text, status: result.takeoffStatus.display(dataset.verification))
                            ResultRow(label: "Landing", value: "\(result.landing.weightLb.shown()) lb", note: result.landingStatus.text, status: result.landingStatus.display(dataset.verification))
                            if result.burnExcursion != nil { ResultRow(label: "CG in flight", value: "Out of limits", status: .exceeded) }
                            ForEach(result.trace.warnings, id: \.self) { WarningLabel(text: $0) }
                        }
                    }
                }
            }
        }
    }

    private var climbCruiseDescent: some View {
        let session = model.state.session
        return Section("Climb, cruise and descent") {
            if model.state.session.cruiseAltitudeFt != nil { travel(.climb) }
            NavigationLink { CruiseView() } label: {
                if let dataset = model.dataset, let altitude = session.cruiseAltitudeFt, let oat = session.cruiseOATC {
                    Outcome { try Cruise.performance(dataset, percentPower: session.cruisePower, pressureAltitudeFt: altitude, oatC: oat) } content: {
                        ResultRow(label: "\($0.percentPower)% power", value: "\($0.tasKt.shown()) kt", note: "\($0.fuelFlowGPH.shown(1)) gal/h, \($0.rpm.shown()) RPM")
                    }
                } else {
                    Text("Enter cruise altitude and temperature").foregroundStyle(.secondary)
                }
            }
            if model.state.session.cruiseAltitudeFt != nil { travel(.descent) }
        }
    }

    private var fuel: some View {
        let session = model.state.session
        return Section("Fuel") {
            NavigationLink { FuelView() } label: {
                VStack(alignment: .leading, spacing: 8) {
                    if let fuel = session.fuelGal { ResultRow(label: "Usable fuel on board", value: "\(fuel.shown(1)) gal") }
                    if let dataset = model.dataset, session.tripDistanceNm != nil {
                        Outcome { try FuelPlan.forFlight(dataset, model.state) } content: { LandingFuelRow(plan: $0) }
                    } else {
                        Text("Enter trip distance").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private func travel(_ phase: AircraftDataset.TravelPhase) -> some View {
        if let dataset = model.dataset {
            NavigationLink { TravelView(phase: phase) } label: {
                Outcome { try Travel.evaluate(dataset, phase, airport: Travel.airport(model.state, phase), cruise: Travel.cruise(model.state)) } content: {
                    ResultRow(label: phase == .climb ? "Climb" : "Descent", value: "\($0.minutes.shown()) min", note: "\($0.fuelGal.shown(1)) gal, \($0.distanceNm.shown()) nm, no wind")
                }
            }
        }
    }

    private func airport(_ airport: AirportConditions, _ end: FlightEnd) -> some View {
        Section(airport.identifier.isEmpty ? end.rawValue : "\(end.rawValue), \(airport.identifier)") {
            NavigationLink { AirportWeatherView(end: end) } label: {
                if let place = airport.airport {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(airport.runway.map { "Runway \($0.name)" } ?? "Choose a runway").font(.headline)
                        if airport.metar == nil {
                            Text(model.state.session.plannedFlightID != nil && airport.oatC != nil ? "Forecast for your flight, not a report" : "No weather report for \(place.id)").foregroundStyle(.secondary)
                        }
                        MetarRows(airport: airport)
                    }
                } else if let heading = airport.runwayMagneticDeg {
                    LabeledContent("Runway heading", value: "\(heading.shown())° magnetic")
                } else {
                    Text("Get airport and weather").foregroundStyle(.secondary)
                }
            }
            if let dataset = model.dataset {
                let phase = end == .departure ? AircraftDataset.Phase.takeoff : .landing
                NavigationLink { DistanceView(phase: phase) } label: {
                    Outcome { try Distance.forFlight(dataset, model.state, phase, over50Ft: true) } content: { result in
                        VStack(alignment: .leading) {
                            ResultRow(label: end == .departure ? "Takeoff" : "Landing", value: "\(result.distanceFt.shown()) ft", note: "Over 50 ft, no margin")
                            ForEach(result.trace.warnings, id: \.self) { WarningLabel(text: $0) }
                        }
                    }
                }
            }
            NavigationLink { AtmosphereView(end: end) } label: {
                Outcome { try airport.pressureAltitudeFt() } content: { altitude in
                    VStack {
                        ResultRow(label: "Pressure altitude", value: "\(altitude.shown()) ft")
                        if let oat = airport.oatC {
                            Outcome { try Atmosphere.densityAltitude(pressureAltitudeFt: altitude, oatC: oat) } content: { ResultRow(label: "Density altitude", value: "\($0.shown()) ft") }
                        }
                    }
                }
            }
            NavigationLink { WindView(end: end) } label: {
                Outcome { try airport.windComponents() } content: { wind in
                    VStack {
                        ResultRow(label: wind.headwindKt >= 0 ? "Headwind" : "Tailwind", value: "\(abs(wind.headwindKt).shown()) kt", status: wind.headwindKt < -0.5 ? .caution : .neutral)
                        ResultRow(label: "Crosswind", value: "\(abs(wind.crosswindKt).shown()) kt")
                    }
                }
            }
        }
    }
}
