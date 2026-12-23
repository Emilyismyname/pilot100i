import PerformanceCore
import SwiftUI

/// Fills in an airport, its runway and its weather. Everything can still be changed by hand on the other screens.
struct AirportWeatherView: View {
    @Environment(AppModel.self) private var model
    @State var end = FlightEnd.departure
    @State private var code = ""
    @State private var message: String?
    @State private var loading = false
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var model = model
        let airport = $model.state.session[dynamicMember: end.path]
        List {
            EndPicker(end: $end).disabled(loading)
            Section {
                TextField("Four-letter code, such as KOUN", text: $code)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.go).focused($typing)
                    .accessibilityLabel("Airport code")
                    .onSubmit { get(code) }
                Button { get(code) } label: {
                    HStack {
                        Text(airport.wrappedValue.airport == nil ? "Get airport and weather" : "Get again")
                        if loading { Spacer(); ProgressView() }
                    }
                }
                .disabled(loading || code.isEmpty)
                if let recent = model.state.recentAirports, !recent.isEmpty {
                    Menu("Recent airports") { ForEach(recent) { airport in Button("\(airport.id), \(airport.name)") { get(airport.id) } } }.disabled(loading)
                }
                if let message { WarningLabel(text: message) }
            } footer: {
                Text("From aviationweather.gov, a free U.S. government service. Getting an airport replaces what was entered for it.")
            }
            if let place = airport.wrappedValue.airport {
                Section {
                    LabeledContent("Airport", value: place.name)
                    // The values in use, which the pilot may have changed.
                    LabeledContent("Elevation", value: airport.wrappedValue.elevationFt.map { "\($0.shown()) ft" } ?? "Not set")
                    LabeledContent("Variation", value: airport.wrappedValue.variationEastDeg.map { "\(abs($0).shown())° \($0 < 0 ? "west" : "east")" } ?? "Not set")
                    Picker("Runway", selection: .init(get: { airport.wrappedValue.runway }, set: { if let runway = $0 { airport.wrappedValue.use(runway) } })) {
                        Text("Choose").tag(Airport.Runway?.none)
                        ForEach(place.runways, id: \.self) { Text($0.name).tag(Optional($0)) }
                    }
                    if let runway = airport.wrappedValue.runway {
                        LabeledContent("Length", value: "\(airport.wrappedValue.runwayLengthFt.map { "\($0.shown()) ft" } ?? "Not set")\(runway.surface.map { ", \($0.lowercased())" } ?? "")")
                        if runway.magneticDeg == nil { WarningLabel(text: "The data has no usable heading for this runway. Enter it under Runway and wind.") }
                    }
                    if Date.now.timeIntervalSince(place.retrieved) > 28 * 86_400 { WarningLabel(text: "This airport data is more than 28 days old. Get it again.") }
                } header: {
                    Text("Airport and runway")
                } footer: {
                    Text("Got \(place.retrieved.formatted(date: .abbreviated, time: .shortened)). The length in the data is the whole pavement. Check the Chart Supplement for displaced thresholds, declared distances and closures.")
                }
                Section {
                    if airport.wrappedValue.metar == nil { Text("No report. Enter the weather by hand.").foregroundStyle(.secondary) }
                    MetarRows(airport: airport.wrappedValue)
                } header: {
                    Text("Weather")
                } footer: {
                    if end == .destination { Text("This is the weather now, not a forecast for your arrival.") }
                }
            }
            Section("Change by hand") {
                NavigationLink("Airport and temperature") { AtmosphereView(end: end) }
                NavigationLink("Runway and wind") { WindView(end: end) }
                if airport.wrappedValue != AirportConditions() {
                    Button("Clear this airport", role: .destructive) { airport.wrappedValue = AirportConditions(); code = ""; message = nil }
                }
            }
        }
        .navigationTitle("Airport and weather")
        .onAppear { code = airport.wrappedValue.identifier }
        .onChange(of: end) { code = airport.wrappedValue.identifier; message = nil }
    }

    private func get(_ code: String) {
        guard !loading else { return }
        let end = end
        typing = false
        self.code = code.uppercased()
        loading = true
        message = nil
        Task {
            do { message = try await model.lookUp(code, for: end) } catch { message = error.localizedDescription }
            loading = false
        }
    }
}

/// The report, its age and what is wrong with it. Nothing without a report.
struct MetarRows: View {
    let airport: AirportConditions

    var body: some View {
        if let metar = airport.metar {
            VStack(alignment: .leading, spacing: 4) {
                Text(metar.raw).font(.footnote.monospaced())
                TimelineView(.everyMinute) { now in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Observed \(metar.observed.formatted(.relative(presentation: .numeric)))").font(.footnote).foregroundStyle(.secondary)
                        if metar.isOld(at: now.date) { WarningLabel(text: "Old weather. Get a newer report.") }
                    }
                }
                if metar.windIsVariable && airport.windFromDeg == nil { WarningLabel(text: "The wind direction is variable. Enter the worst direction yourself.") }
                if !airport.weatherIsFromMetar { WarningLabel(text: "Some weather was changed by hand and differs from this report.") }
            }
        }
    }
}
