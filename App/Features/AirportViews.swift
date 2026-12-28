import PerformanceCore
import SwiftUI

enum FlightEnd: String, CaseIterable {
    case departure = "Departure", destination = "Destination"

    var path: WritableKeyPath<FlightSession, AirportConditions> { self == .departure ? \.departure : \.destination }
}

struct EndPicker: View {
    @Binding var end: FlightEnd

    var body: some View {
        Picker("Airport", selection: $end) { ForEach(FlightEnd.allCases, id: \.self) { Text($0.rawValue) } }
            .pickerStyle(.segmented)
    }
}

struct WindView: View {
    @Environment(AppModel.self) private var model
    @State var end = FlightEnd.departure

    var body: some View {
        @Bindable var model = model
        let airport = $model.state.session[dynamicMember: end.path]
        List {
            EndPicker(end: $end)
            Section("Result") {
                Outcome { try airport.wrappedValue.windComponents() } content: { wind in
                    WindDiagram(wind: wind)
                    WindRows(title: "", wind: wind, dataset: model.dataset)
                }
                if airport.wrappedValue.gustKt != nil {
                    Outcome { try airport.wrappedValue.windComponents(gust: true) } content: { WindRows(title: "Gust ", wind: $0, dataset: model.dataset) }
                }
            }
            Section("Runway and wind") {
                NumericInput(label: "Runway heading", unit: "°M", value: airport.runwayMagneticDeg, range: 0...360)
                NumericInput(label: "Wind from", unit: "°", value: airport.windFromDeg, range: 0...360, step: 10)
                Picker("Wind direction is", selection: airport.windReference) {
                    Text("True (METAR)").tag(DirectionReference.trueNorth)
                    Text("Magnetic (ATIS)").tag(DirectionReference.magnetic)
                }
                if airport.wrappedValue.windReference == .trueNorth {
                    NumericInput(label: "Variation, east +, west -", unit: "°", value: airport.variationEastDeg, range: -30...30)
                }
                NumericInput(label: "Wind speed", unit: "kt", value: airport.windSpeedKt, range: 0...50)
                NumericInput(label: "Gust", unit: "kt", value: airport.gustKt, range: 0...60)
            }
        }
        .navigationTitle("Wind components")
    }
}

private struct WindRows: View {
    let title: String
    let wind: WindComponents
    let dataset: AircraftDataset?

    var body: some View {
        ResultRow(label: title + (wind.headwindKt >= 0 ? "Headwind" : "Tailwind"), value: "\(abs(wind.headwindKt).shown()) kt",
                  status: wind.headwindKt < -0.5 ? .caution : .neutral)
        let side = abs(wind.crosswindKt) < 0.5 ? nil : "From the \(wind.crosswindKt > 0 ? "right" : "left")"
        if let demonstrated = dataset?.demonstratedCrosswindKt, abs(wind.crosswindKt) > demonstrated {
            ResultRow(label: title + "Crosswind", value: "\(abs(wind.crosswindKt).shown()) kt",
                      note: "\(side ?? ""). Above the \(demonstrated.shown()) kt demonstrated. Not a limit.", status: .caution)
        } else {
            ResultRow(label: title + "Crosswind", value: "\(abs(wind.crosswindKt).shown()) kt", note: side)
        }
    }
}

private struct WindDiagram: View {
    let wind: WindComponents

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(.gray.opacity(0.4)).frame(width: 36, height: 150)
            Image(systemName: "airplane").rotationEffect(.degrees(-90)).offset(y: 50)
            // Blows from the wind's side toward the centre.
            Image(systemName: "arrow.down").font(.largeTitle.bold()).foregroundStyle(.blue).offset(y: -62)
                .rotationEffect(.radians(atan2(wind.crosswindKt, wind.headwindKt)))
        }
        .frame(maxWidth: .infinity, minHeight: 170)
        .accessibilityHidden(true)
    }
}

struct AtmosphereView: View {
    @Environment(AppModel.self) private var model
    @State var end = FlightEnd.departure

    var body: some View {
        @Bindable var model = model
        let airport = $model.state.session[dynamicMember: end.path]
        List {
            EndPicker(end: $end)
            Section("Result") {
                Outcome { try airport.wrappedValue.pressureAltitudeFt() } content: { altitude in
                    ResultRow(label: "Pressure altitude", value: "\(altitude.shown()) ft", note: rule(airport.wrappedValue))
                    if let oat = airport.wrappedValue.oatC {
                        Outcome { try (Atmosphere.densityAltitude(pressureAltitudeFt: altitude, oatC: oat), Atmosphere.isaTemperature(pressureAltitudeFt: altitude)) } content: { density, isa in
                            ResultRow(label: "Density altitude", value: "\(density.shown()) ft", note: "Dry air")
                            ResultRow(label: "ISA temperature", value: "\(celsius.shown(isa).shown(1)) \(celsius.name)")
                            ResultRow(label: "ISA deviation", value: "\(celsius.shownDifference(oat - isa).shown(1)) \(celsius.name)")
                        }
                    } else {
                        Text("Enter temperature for density altitude.").foregroundStyle(.secondary)
                    }
                }
            }
            Section("Inputs") {
                if let place = airport.wrappedValue.airport {
                    LabeledContent("Airport", value: "\(place.id), \(place.name)")
                } else {
                    TextField("Airport", text: airport.identifier).textInputAutocapitalization(.characters).autocorrectionDisabled()
                }
                NumericInput(label: "Elevation", unit: "ft", value: airport.elevationFt, range: -300...10_000, step: 10)
                NumericInput(label: "Altimeter", unit: "inHg", value: airport.altimeterInHg, range: 28...31, step: 0.01, decimals: 2)
                if let note = airport.wrappedValue.altimeterNote { WarningLabel(text: note) }
                NumericInput(label: "Temperature", unit: "°C", value: airport.oatC, range: -30...50, decimals: 1)
            }
        }
        .navigationTitle("Atmosphere")
    }

    private var celsius: DisplayUnit { .of("°C", model.state) }

    private func rule(_ airport: AirportConditions) -> String? {
        guard let elevation = airport.elevationFt, let altimeter = airport.altimeterInHg else { return nil }
        return "Standard atmosphere. The 1,000 ft per inch rule gives \(Atmosphere.approximatePressureAltitude(elevationFt: elevation, altimeterInHg: altimeter).shown()) ft."
    }
}
