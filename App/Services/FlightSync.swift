import Foundation
import PerformanceCore
import WidgetKit

/// Keeps the schedule and its forecasts current.
extension AppModel {
    var nextFlight: PlannedFlight? { state.nextFlight(at: .now) }

    func outlook(for flight: PlannedFlight) -> FlightOutlook? {
        policy.map {
            OutlookEngine(policy: $0, crosswindLimitKt: dataset?.demonstratedCrosswindKt)
                .evaluate(flight, weather: state.stationWeather ?? [:], minimums: state.minimums ?? [:], isStudentPilot: state.isStudentPilot, now: .now)
        }
    }

    func fratDraft(for flight: PlannedFlight) -> Frat.Draft? {
        policy.map { $0.frat.draft(for: flight, evidence: Frat.evidence(for: flight, state: state, fleet: fleet, at: .now), zone: $0.zone, at: .now) }
    }

    func fratFront(for flight: PlannedFlight) throws -> FratSheet {
        guard let dataset else { throw PerformanceError.missingData("The aircraft data is missing from this copy of the app.") }
        return try FratSheet.front(flight, state: state, dataset: dataset, fleet: fleet, zone: policy?.zone ?? .current)
    }

    func otherTimes(for flight: PlannedFlight) -> [OutlookEngine.Slot] {
        policy.map {
            OutlookEngine(policy: $0, crosswindLimitKt: dataset?.demonstratedCrosswindKt)
                .otherTimes(for: flight, weather: state.stationWeather ?? [:], minimums: state.minimums ?? [:], isStudentPilot: state.isStudentPilot, now: .now)
        } ?? []
    }

    /// Everything the app can do by itself for one flight. What the pilot entered for it stays. Returns what is filled in now.
    @discardableResult
    func prepareEverything(_ id: UUID) async -> String {
        while isRefreshing { try? await Task.sleep(for: .milliseconds(300)) }
        await refreshFlights(force: true)
        guard let flight = state[flight: id] else { return "" }
        prepare(flight)
        let departure = state.session.departure
        var filled: [String] = []
        if weatherProblem == nil, departure.oatC != nil { filled.append("the newest weather") }
        if WindsAloft.levels.contains(where: { flight.windAloft($0)?.isForecast == true }) { filled.append("winds aloft") }
        if let runway = departure.runwayName { filled.append("runway \(runway)") }
        if let tail = state.selectedProfile?.tailNumber { filled.append(tail) }
        return filled.isEmpty ? "Nothing could be filled in yet." : "Filled in at \(Date.now.formatted(date: .omitted, time: .shortened)): \(filled.joined(separator: ", "))."
    }

    /// Calendar first, because it decides which forecasts are needed.
    func refreshFlights(force: Bool) async {
        readCalendar()
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let soon = state.plannedFlights.filter { $0.isActive && $0.isInAircraft && $0.end > .now && $0.start < .now.addingTimeInterval(7 * 86_400) }
        let codes = Set(soon.flatMap { [$0.airport, $0.destination].compactMap { $0 } }).sorted()
        await refreshStations(codes.filter { code in
            guard !force, let known = state.stationWeather?[code], known.missing.isEmpty else { return true }
            return Date.now.timeIntervalSince(known.retrieved) >= 10 * 60
        })
        for flight in soon {
            guard state.stationWeather?[flight.airport] != nil, var current = state[flight: flight.id], let outlook = outlook(for: current) else { continue }
            current.record(outlook, at: .now)
            if current != state[flight: flight.id] { state[flight: flight.id] = current }
        }
        await refreshWindsAloft(soon, force: force)
        planReminders()
        updateWidget()
    }

    /// For Siri and automations, which are stopped after about half a minute. What is not here by then stays as it was.
    func refreshInTime() async {
        let work = Task {
            while isRefreshing, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
            await refreshFlights(force: true)
        }
        let limit = Task {
            try await Task.sleep(for: .seconds(20))
            work.cancel()
        }
        await work.value
        if work.isCancelled { weatherProblem = "Not all the weather could be downloaded in time." }
        limit.cancel()
    }

    func updateWidget() {
        guard let policy, canSave else { return }
        let engine = OutlookEngine(policy: policy, crosswindLimitKt: dataset?.demonstratedCrosswindKt), state = state
        let moments = state.widgetMoments(at: .now) { flight, time in
            engine.evaluate(flight, weather: state.stationWeather ?? [:], minimums: state.minimums ?? [:], isStudentPilot: state.isStudentPilot, now: time)
        }
        if WidgetStore.save(moments) { WidgetCenter.shared.reloadAllTimelines() }
    }

    private func refreshWindsAloft(_ flights: [PlannedFlight], force: Bool) async {
        var failed = false
        for flight in flights {
            if !force, let known = flight.aloftForecast, known.fits(flight), Date.now.timeIntervalSince(known.retrieved) < 10 * 60 { continue }
            guard let airport = state.stationWeather?[flight.airport]?.airport, let url = WindsAloft.url(airport, at: flight.start) else { continue }
            do {
                let found = try WindsAloft.forecast(from: await download(url), for: airport, at: flight.start, retrieved: .now)
                state[flight: flight.id]?.aloftForecast = found
            } catch { failed = true }
        }
        if failed { weatherProblem = [weatherProblem, "The winds aloft could not be downloaded."].compactMap { $0 }.joined(separator: "\n") }
    }

    func refreshStations(_ codes: [String]) async {
        var problems: [String] = []
        for code in codes {
            await refreshStation(code)
            if let weatherProblem { problems.append(weatherProblem) }
        }
        weatherProblem = problems.isEmpty ? nil : problems.joined(separator: "\n")
    }

    /// What cannot be downloaded keeps its old value, which carries its own time, and is named.
    func refreshStation(_ code: String) async {
        var missing: [String] = []
        func attempt<Value>(_ name: String, _ get: () async throws -> Value) async -> Value? {
            do { return try await get() } catch { missing.append(name); return nil }
        }
        let known = state.stationWeather?[code] ?? state.recentAirports?.first { $0.id == code }.map { StationWeather(airport: $0, retrieved: .distantPast) }
        var airport = known?.airport
        if airport?.latitude == nil || Date.now.timeIntervalSince(airport?.retrieved ?? .distantPast) > 28 * 86_400 {
            let found = await attempt("airport") { try AviationWeather.airport(from: await self.download(AviationWeather.airportURL(code)), retrieved: .now) }
            airport = (found ?? nil) ?? airport
        }
        guard let airport else {
            weatherProblem = "\(code) could not be downloaded. Check the code and the connection."
            return
        }
        var station = known ?? StationWeather(airport: airport, retrieved: .now)
        station.airport = airport
        if let metar = await attempt("current report", { try AviationWeather.metar(from: await self.download(AviationWeather.metarURL(airport.id))) }) { station.metar = metar }
        if let taf = await attempt("airport forecast", { try AviationWeather.taf(from: await self.download(AviationWeather.tafURL(airport.id))) }) { station.taf = taf }
        let advisories = await attempt("advisories") {
            try AviationWeather.advisories(gairmets: await self.download(AviationWeather.gairmetURL), sigmets: await self.download(AviationWeather.sigmetURL), near: airport)
        }
        let near = advisories ?? nil
        (station.advisories, station.advisoriesUntil) = (near?.found, near?.until)
        if let url = GeneralForecast.pointURL(airport), let place = await attempt("general forecast", { try GeneralForecast.place(from: await self.download(url)) }) {
            station.timeZone = place.timeZone ?? station.timeZone
            if let hours = await attempt("general forecast", { try GeneralForecast.hours(from: await self.download(place.url)) }) { station.hours = hours }
        }
        guard !Task.isCancelled else { return }
        (station.missing, station.retrieved) = (missing, .now)
        weatherProblem = missing.isEmpty ? nil : "Not downloaded for \(code): \(missing.joined(separator: ", "))."
        state.stationWeather = (state.stationWeather ?? [:]).merging([code: station]) { $1 }
    }

    func readCalendar() {
        guard let id = state.calendarID else { return }
        guard calendar.isAllowed else { calendarProblem = "This app may no longer read your calendar. Allow it in the iPhone's Settings."; return }
        let from = Date.now.addingTimeInterval(-86_400), to = Date.now.addingTimeInterval(60 * 86_400)
        guard let events = calendar.events(in: id, from: from, to: to) else { calendarProblem = "The chosen calendar is gone. Choose it again."; return }
        var updated = state
        skippedEvents = updated.merge(events, from: from, to: to, fleet: fleet, at: .now)
        state = updated
        calendarProblem = nil
    }

    func prepare(_ flight: PlannedFlight) {
        state.prepare(flight, weather: state.stationWeather ?? [:], policy: policy, fleet: fleet, at: .now)
    }
}
