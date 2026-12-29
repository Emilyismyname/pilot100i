import PerformanceCore
import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        // Every minute, so the next flight takes over by itself.
        TimelineView(.everyMinute) { now in
            List {
                ForEach(model.state.flightsToClose(at: now.date)) { flight in
                    Section("How did it go?") { OutcomeRow(flight: flight) }
                }
                if let flight = model.state.nextFlight(at: now.date) {
                    FlightSections(flight: flight, now: now.date)
                } else {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No flight on the schedule").font(.title2.bold())
                            Text("Add one here, say \"Schedule a flight in Pilot 100i\" to Siri, or connect the calendar your reservations are in.").foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                        Button("Add a flight", systemImage: "plus") { adding = true }
                        NavigationLink { CalendarSettingsView() } label: { Label("Connect a calendar", systemImage: "calendar") }
                    }
                }
                Section {} footer: { Text("For planning only. It never replaces an official briefing, your instructor or your own judgment.") }
            }
        }
        .refreshable { await model.refreshFlights(force: true) }
        .toolbar { if model.isRefreshing { ProgressView().accessibilityLabel("Refreshing") } }
        .sheet(isPresented: $adding) { FlightEditor(flight: nil) }
    }
}

/// Did it happen? The app never assumes so.
struct OutcomeRow: View {
    @Environment(AppModel.self) private var model
    let flight: PlannedFlight

    var body: some View {
        VStack(alignment: .leading) {
            Text(flight.name).font(.headline)
            Text(flight.start.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
        }
        Menu("Choose") { ForEach(FlightOutcome.allCases, id: \.self) { outcome in Button(outcome.rawValue) { model.state[flight: flight.id]?.finish(outcome) } } }
    }
}

/// Everything about one flight, on Today and behind each flight in the list.
struct FlightSections: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false
    /// What the last tap on "Update this flight" filled in.
    @State private var updated: String?
    let flight: PlannedFlight
    let now: Date

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(countdown).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(flight.name).font(.largeTitle.bold())
                Text("\(flight.start.formatted(.dateTime.weekday(.wide).month().day())), \(flight.start.formatted(date: .omitted, time: .shortened)) to \(flight.end.formatted(date: .omitted, time: .shortened))").font(.headline)
                Text(details).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            if !flight.isConfirmed {
                Button { editing = true } label: { Label("Confirm the lesson, VFR or IFR, and dual or solo", systemImage: "questionmark.circle") }
            } else {
                Button("Edit flight") { editing = true }
            }
            if Calendar.current.isDate(flight.start, inSameDayAs: now), flight.start > now {
                Label("Be there by \(flight.start.addingTimeInterval(-15 * 60).formatted(date: .omitted, time: .shortened)), 15 minutes early (OU procedures, p. 10)", systemImage: "clock")
            }
            if let zone = model.policy?.zone, zone.secondsFromGMT(for: flight.start) != TimeZone.current.secondsFromGMT(for: flight.start) {
                WarningLabel(text: "This device is not on Oklahoma time. Flight times are shown in the device's time, the outlook in Oklahoma's.")
            }
            if flight.isGoneFromCalendar { WarningLabel(text: "This flight is no longer in your calendar.") }
        }
        .sheet(isPresented: $editing) { FlightEditor(flight: flight) }

        if flight.isInAircraft {
            Section("Flight Outlook") {
                if let outlook = model.outlook(for: flight) {
                    NavigationLink { OutlookDetailView(id: flight.id) } label: { OutlookCard(outlook: outlook, retrieved: station?.retrieved) }
                }
                if let problem = model.weatherProblem { WarningLabel(text: problem) }
                if let station { NavigationLink { StationView(code: flight.airport) } label: { StationSummary(station: station) } }
            }
        }
        if !flight.changes.isEmpty {
            Section("Changes") {
                ForEach(flight.changes.prefix(4), id: \.self) { change in
                    VStack(alignment: .leading) {
                        Text(change.text)
                        Text(change.date.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Button("Got it") { model.state[flight: flight.id]?.changes = [] }
            }
        }
        LessonSection(flight: flight)
        if flight.isInAircraft {
            Section {
                Button { Task { updated = await model.prepareEverything(flight.id) } } label: { Label("Update this flight", systemImage: "arrow.clockwise") }.bold().disabled(model.isRefreshing)
                Button { model.fratRun = flight.id } label: { Label("Complete my FRAT", systemImage: "checklist") }.bold()
                if let updated { Text(updated).font(.footnote).foregroundStyle(.secondary) }
                NavigationLink { ChecklistView(id: flight.id) } label: { LabeledContent("Checklist", value: "\(flight.tasks.filter(flight.doneTasks.contains).count) of \(flight.tasks.count)") }
                NavigationLink { FratView(id: flight.id) } label: { LabeledContent("Risk form (FRAT)", value: frat) }
                NavigationLink { PlanningView(id: flight.id) } label: {
                    LabeledContent("Performance", value: performance)
                }
                if flight.lesson == .commercialManeuvers || flight.lesson == .privateManeuvers {
                    NavigationLink("Maneuver heights") { ManeuverHeightsView(isCommercial: flight.lesson == .commercialManeuvers, elevationFt: station?.airport.elevationFt) }
                }
                if let policy = model.policy, flight.tasks.contains(.practiceArea) {
                    Picker("Practice area", selection: .init(get: { flight.practiceArea }, set: { model.state[flight: flight.id]?.practiceArea = $0 })) {
                        Text("Not chosen").tag(Int?.none)
                        ForEach(policy.practiceAreas) { Text("\($0.number) \($0.name)").tag(Optional($0.number)) }
                    }
                    if let area = policy.practiceAreas.first(where: { $0.number == flight.practiceArea }) { PracticeAreaRow(area: area) }
                }
            } header: {
                Text("Prepare")
            } footer: {
                Text("Update puts the newest weather, the runway most into the wind and this flight's aircraft into the calculators. What you typed for this flight stays.")
            }
            if model.state.wantsReminders == nil, flight.start > now {
                Section {
                    Button("Remind me about my flights") { Task { await model.turnOnReminders() } }
                    Button("No reminders") { model.state.wantsReminders = false }
                } footer: {
                    Text("The evening before, three hours before, and after the flight. You can change this in Settings.")
                }
            }
        }
        if model.state.calendarID != nil {
            Section {
                if let problem = model.calendarProblem { WarningLabel(text: problem) }
                if let refreshed = model.state.lastCalendarRefresh {
                    Text("Calendar read \(refreshed.ago)").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var station: StationWeather? { model.state.stationWeather?[flight.airport] }

    private var countdown: String {
        if flight.end <= now { return "Ended" }
        if flight.start <= now { return "Under way" }
        let format = DateComponentsFormatter()
        (format.allowedUnits, format.unitsStyle, format.maximumUnitCount) = ([.day, .hour, .minute], .full, 2)
        return "In \(format.string(from: now, to: flight.start) ?? "")"
    }

    private var details: String {
        let places = [flight.airport, flight.destination].compactMap { $0 }.joined(separator: " to ")
        return [places, flight.tailNumber ?? "Aircraft not known", flight.rules?.rawValue, flight.crew?.rawValue, flight.instructor].compactMap { $0 }.joined(separator: ", ")
    }

    private var frat: String {
        guard let draft = model.fratDraft(for: flight) else { return "Missing" }
        if draft.isComplete { return "\(draft.score.level.title), \(draft.score.total) points" }
        let review = draft.count(.review), level = draft.score.level
        return (level == .incomplete ? "" : "\(level.title), ") + (review > 0 ? "\(review) to look at again" : "\(draft.count(.done)) of \(draft.entries.count)")
    }

    private var performance: String {
        guard let sheet = try? model.fratFront(for: flight) else { return "Not started" }
        return sheet.needs.isEmpty ? "Filled in" : "Needs \(sheet.needs.joined(separator: ", "))"
    }
}

struct ChecklistView: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        List {
            if let flight = model.state[flight: id] {
                Section {
                    ForEach(flight.tasks, id: \.self) { task in
                        let isDone = flight.doneTasks.contains(task)
                        Button {
                            if isDone { model.state[flight: id]?.doneTasks.removeAll { $0 == task } } else { model.state[flight: id]?.doneTasks.append(task) }
                        } label: {
                            Label {
                                Text(task.title).foregroundStyle(isDone ? Color.secondary : .primary)
                            } icon: {
                                Image(systemName: isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(isDone ? Color.green : .secondary)
                            }
                            .frame(minHeight: 44)
                        }
                        .accessibilityAddTraits(isDone ? .isSelected : [])
                        .sensoryFeedback(.selection, trigger: isDone)
                    }
                } footer: {
                    Text("Only you check these off. A new time, airport or aircraft unchecks what it affects.")
                }
            }
        }
        .navigationTitle("Checklist")
    }
}

/// Hands the flight to the calculators.
struct PlanningView: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        List {
            if let flight = model.state[flight: id] {
                if model.state.session.plannedFlightID == id {
                    Section { NavigationLink("Flight summary") { DashboardView() } } footer: { Text("Takeoff, landing, weight and balance, climb, cruise and fuel for this flight. All calculators in the Performance tab now use it.") }
                    Section {
                        Button("Put in the newest forecast") { model.state.fillForecast(flight, weather: model.state.stationWeather ?? [:]) }
                    } footer: {
                        Text("Replaces the airports, runways, temperatures and winds you entered. Weights and fuel stay.")
                    }
                    Section {
                        let isSaved = model.state.usualNumbers == UsualNumbers(model.state.session)
                        Button(isSaved ? "These are my usual numbers" : "Make these my usual numbers") { model.state.usualNumbers = UsualNumbers(model.state.session) }.disabled(isSaved)
                        if model.state.usualNumbers != nil { Button("Forget my usual numbers", role: .destructive) { model.state.usualNumbers = nil } }
                    } footer: {
                        Text("Your weight, the front seat on dual flights, fuel, taxi fuel, burn, flaps and cruise. Your next flights start with them, so you only correct what is different.")
                    }
                } else {
                    Section {
                        Button("Plan this flight") { model.prepare(flight) }
                    } footer: {
                        Text("Fills in the airport, its forecast temperature and wind, the runway most into the wind, \(model.state.usualNumbers == nil ? "" : "your usual weights and fuel, ")and \(flight.tailNumber ?? "no aircraft, because none is known"). What is in the calculators now is saved under Saved plans first.")
                    }
                }
                Section {
                    WarningLabel(text: "No forecast has an altimeter setting. On the day of the flight the newest report's is filled in, with a label. Before that, enter one.")
                    WarningLabel(text: "The runway is only the one most into the wind. Check which is in use and open.")
                }
            }
        }
        .navigationTitle("Performance")
    }
}
