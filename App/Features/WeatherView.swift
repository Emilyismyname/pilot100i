import PerformanceCore
import SwiftUI

struct WeatherView: View {
    @Environment(AppModel.self) private var model
    @State private var code = ""

    var body: some View {
        List {
            Section {
                ForEach(codes, id: \.self) { code in
                    NavigationLink { StationView(code: code) } label: {
                        if let station = model.state.stationWeather?[code] { StationSummary(station: station) } else { Text(code).font(.headline) }
                    }
                    .swipeActions { if !fixed.contains(code) { Button("Remove") { model.state.stationWeather?[code] = nil }.tint(.red) } }
                }
            } header: {
                Text("Airports")
            } footer: {
                if codes.count > fixed.count { Text("Swipe left on an airport you looked up to remove it.") }
            }
            Section {
                TextField("Four-letter code", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled().accessibilityLabel("Airport code")
                    .onSubmit(look)
                Button("Get weather", action: look).disabled(code.count != 4 || model.isRefreshing)
                if let problem = model.weatherProblem { WarningLabel(text: problem) }
            } footer: {
                Text("From aviationweather.gov and the National Weather Service, free U.S. government services. Not an official briefing.")
            }
        }
        .refreshable { await model.refreshStations(codes) }
        .toolbar { if model.isRefreshing { ProgressView().accessibilityLabel("Refreshing") } }
    }

    /// Home first, then those of the next flight, then the rest.
    private var codes: [String] { fixed + (model.state.stationWeather ?? [:]).keys.sorted().filter { !fixed.contains($0) } }

    private var fixed: [String] {
        [model.state.homeAirport ?? "KOUN", model.nextFlight?.airport, model.nextFlight?.destination].compactMap { $0 }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private func look() {
        let wanted = code.uppercased()
        code = ""
        Task { await model.refreshStation(wanted) }
    }
}

struct StationSummary: View {
    let station: StationWeather

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(station.airport.id).font(.headline)
                if let category = station.metar?.category { CategoryBadge(category: category) }
                Spacer()
                if let metar = station.metar { Text(metar.observed.ago).font(.footnote).foregroundStyle(.secondary) }
            }
            if let metar = station.metar {
                Text([metar.windShown, metar.visibilityText, metar.tempC.map { "\($0.shown()) °C" }].compactMap { $0 }.joined(separator: ", "))
                if metar.isOld(at: .now) { WarningLabel(text: "Old weather. Get a newer report.") }
            } else {
                Text("No current report").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct StationView: View {
    @Environment(AppModel.self) private var model
    let code: String

    var body: some View {
        List {
            if let station = model.state.stationWeather?[code] {
                Section {
                    StationSummary(station: station)
                    if let metar = station.metar { Text(metar.raw).font(.footnote.monospaced()) }
                } header: {
                    Text("Now")
                } footer: {
                    Text(station.missing.isEmpty ? "Downloaded \(station.retrieved.ago)." : "Last tried \(station.retrieved.ago). Not downloaded then: \(station.missing.joined(separator: ", ")). Older data may be shown.")
                }
                Section {
                    if let taf = station.taf {
                        if taf.to < .now { WarningLabel(text: "This forecast has ended. Get a newer one.") }
                        ForEach(Array(taf.periods.enumerated()), id: \.offset) { PeriodRow(period: $0.element) }
                        DisclosureGroup("Original text") { Text(taf.raw).font(.footnote.monospaced()) }
                    } else {
                        Text(station.missing.contains("airport forecast") ? "Could not be downloaded. Pull down to try again." : "None for this airport.").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Airport forecast (TAF)")
                } footer: {
                    if let taf = station.taf { Text("Issued \(taf.issued.formatted(date: .abbreviated, time: .shortened)). Heights are above the airport.") }
                }
                Section {
                    if let advisories = station.advisories {
                        let current = advisories.filter { $0.to > .now }
                        if current.isEmpty { Text("None here in what is out now.").foregroundStyle(.secondary) }
                        ForEach(current, id: \.self) { item in
                            VStack(alignment: .leading) {
                                Text(item.title)
                                Text("\(item.from.formatted(date: .omitted, time: .shortened)) to \(item.to.formatted(date: .omitted, time: .shortened))").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        WarningLabel(text: "SIGMETs and G-AIRMETs could not be downloaded.")
                    }
                } header: {
                    Text("Advisories within about 25 nm")
                }
                Section {
                    // Every third hour is enough for a trend.
                    ForEach(station.hours.filter { $0.time > .now && Calendar.current.component(.hour, from: $0.time) % 3 == 0 }.prefix(56)) { HourRow(hour: $0) }
                } header: {
                    Text("Next days")
                } footer: {
                    Text("National Weather Service general forecast. It has no ceiling and no aviation visibility.")
                }
            } else {
                Section {
                    Text("Nothing downloaded yet.")
                    Button("Get weather") { Task { await model.refreshStation(code) } }
                    if let problem = model.weatherProblem { WarningLabel(text: problem) }
                }
            }
        }
        .navigationTitle(code)
        .refreshable { await model.refreshStation(code) }
    }
}

private struct PeriodRow: View {
    let period: TafPeriod

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(period.label.map { $0 + ", " } ?? "")\(period.from.formatted(.dateTime.weekday(.abbreviated).hour().minute())) to \(period.to.formatted(.dateTime.weekday(.abbreviated).hour().minute()))")
                .font(.headline).foregroundStyle(period.isPrevailing ? .primary : .secondary)
            Text(parts.joined(separator: ", "))
        }
        .accessibilityElement(children: .combine)
    }

    private var parts: [String] {
        var parts: [String] = []
        if let wind = windText(period.windFromDeg, period.windIsVariable, period.windSpeedKt, period.gustKt) { parts.append(wind) }
        if let miles = period.visibilitySM { parts.append(period.visibilityIsMore ? "more than \(miles.shown()) SM" : "\(miles.formatted(.number.precision(.fractionLength(0...2)))) SM") }
        switch period.sky {
        case .unknown: if period.isPrevailing { parts.append("ceiling not forecast") }
        case .noCeiling: parts.append("no ceiling")
        case let .ceiling(feet): parts.append("ceiling \(feet.shown()) ft")
        }
        if let weather = period.weather { parts.append(weather) }
        if period.hasWindShear { parts.append("low-level wind shear") }
        return parts
    }
}

private struct HourRow: View {
    let hour: ForecastHour

    var body: some View {
        HStack {
            Text(hour.time.formatted(.dateTime.weekday(.abbreviated).hour())).frame(maxWidth: .infinity, alignment: .leading)
            Text(hour.tempC.map { "\($0.shown()) °C" } ?? "").frame(maxWidth: .infinity, alignment: .trailing)
            Text(windText(hour.windFromDeg, false, hour.windSpeedKt?.rounded(), hour.gustKt?.rounded()) ?? "").frame(maxWidth: .infinity, alignment: .trailing)
            if let chance = hour.thunderPercent, chance >= 10 { Label("\(chance.shown())%", systemImage: "cloud.bolt").font(.footnote).accessibilityLabel("Thunderstorms \(chance.shown()) percent") }
        }
        .font(.subheadline.monospacedDigit())
        .accessibilityElement(children: .combine)
    }
}

extension Metar {
    var windShown: String? { windText(windFromDeg, windIsVariable, windSpeedKt, gustKt) }
    var visibilityText: String? { visibilitySM.map { "\($0.formatted(.number.precision(.fractionLength(0...2))))\(visibilityIsMore == true ? "+" : "") SM" } }
}

/// "210° at 12 kt, gusts 18"
private func windText(_ from: Double?, _ isVariable: Bool, _ speed: Double?, _ gust: Double?) -> String? {
    guard let speed else { return nil }
    if speed == 0 { return "calm" }
    let gusts = gust.map { $0 > speed ? ", gusts \($0.shown())" : "" } ?? ""
    return "\(from.map { "\($0.shown())° at" } ?? (isVariable ? "variable" : "direction unknown,")) \(speed.shown()) kt\(gusts)"
}
