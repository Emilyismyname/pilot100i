import PerformanceCore
import SwiftUI

struct ScheduleView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @State private var removing: PlannedFlight?

    var body: some View {
        let flights = model.state.plannedFlights
        let upcoming = flights.filter { $0.outcome == nil && ($0.end > .now || !$0.isGoneFromCalendar) }, past = flights.filter { !upcoming.contains($0) }
        List {
            Section("Upcoming") {
                if upcoming.isEmpty { Text("Nothing scheduled.").foregroundStyle(.secondary) }
                ForEach(upcoming, content: row)
            }
            if !past.isEmpty { Section("Past and canceled") { ForEach(past.reversed(), content: row) } }
            Section {
                NavigationLink { CalendarSettingsView() } label: { LabeledContent("Calendar connection", value: model.state.calendarID == nil ? "Off" : "On") }
            } footer: {
                Text("You can also say \"Schedule a flight in Pilot 100i\" to Siri.")
            }
        }
        .refreshable { await model.refreshFlights(force: true) }
        .toolbar { Button("Add flight", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { FlightEditor(flight: nil) }
        .confirmationDialog("Remove this flight?", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { flight in
            Button("Remove flight", role: .destructive) { model.state.remove(flight) }
        } message: { flight in
            Text(flight.calendarEventID == nil ? "Its checklist and risk form go too." : "Its checklist and risk form go too. Your calendar does not change.")
        }
    }

    private func row(_ flight: PlannedFlight) -> some View {
        NavigationLink { FlightDetailView(id: flight.id) } label: {
            HStack {
                if let last = flight.history.last, flight.isActive {
                    Image(systemName: last.status.icon).foregroundStyle(last.status.color).accessibilityLabel(last.status.title)
                }
                VStack(alignment: .leading) {
                    Text(flight.name).font(.headline)
                    Text(flight.start.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                    if let note = flight.isGoneFromCalendar ? "No longer in the calendar" : flight.outcome?.rawValue ?? (flight.isConfirmed ? flight.tailNumber : "Details not confirmed") {
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minHeight: 44)
        }
        .swipeActions { Button("Remove") { removing = flight }.tint(.red) }
    }
}

struct FlightDetailView: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        List {
            if let flight = model.state[flight: id] {
                FlightSections(flight: flight, now: .now)
                if flight.isActive, flight.end > .now, model.nextFlight?.id != id {
                    Section { Button("Show on Today") { model.state.focusedFlightID = id } } footer: { Text("Today goes back to the next flight once this one is over.") }
                }
                if !flight.notes.isEmpty { Section("Reservation notes") { Text(flight.notes) } }
                Section("Afterwards") {
                    Picker("Outcome", selection: .init(get: { flight.outcome }, set: { model.state[flight: id]?.finish($0) })) {
                        Text("Not recorded").tag(FlightOutcome?.none)
                        ForEach(FlightOutcome.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }
                    TextField("What went well, what to improve", text: .init(get: { flight.debrief }, set: { model.state[flight: id]?.debrief = $0 }), axis: .vertical).lineLimit(3...)
                }
            } else {
                Text("This flight was removed.")
            }
        }
        .navigationTitle("Flight").navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refreshFlights(force: true) }
    }
}

struct FlightEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlannedFlight
    @State private var isNew: Bool
    @State private var hours: Double
    @State private var moreWeeks = 0
    @State private var problem: String?

    init(flight: PlannedFlight?) {
        let tomorrow = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: .now.addingTimeInterval(86_400)) ?? .now
        let draft = flight ?? PlannedFlight(start: tomorrow, end: tomorrow.addingTimeInterval(7_200))
        _draft = State(initialValue: draft)
        _isNew = State(initialValue: flight == nil)
        _hours = State(initialValue: draft.end.timeIntervalSince(draft.start) / 3_600)
    }

    var body: some View {
        NavigationStack {
            Form {
                if draft.calendarEventID != nil { Text("From your calendar: \(draft.title)").foregroundStyle(.secondary) }
                Section {
                    DatePicker("Start", selection: $draft.start)
                    Stepper("Length: \(hours.formatted(.number.precision(.fractionLength(0...2)))) hours", value: $hours, in: 0.5...12, step: 0.5)
                    if isNew { Stepper(moreWeeks == 0 ? "Only once" : "And the next \(moreWeeks) weeks", value: $moreWeeks, in: 0...20) }
                } footer: {
                    if draft.calendarEventID != nil { Text("The next look at your calendar puts its own time back.") }
                }
                Section {
                    Picker("Lesson", selection: $draft.lesson) {
                        Text("Choose").tag(Lesson?.none)
                        ForEach(Lesson.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                    }
                    choice("Flight rules", $draft.rules, FlightRules.allCases)
                    choice("Crew", $draft.crew, Crew.allCases)
                } header: {
                    Text("Kind of flight")
                } footer: {
                    Text("These decide which limits apply. IFR here does not mean flying in clouds.")
                }
                Section("Where and what") {
                    code("Airport", .init(get: { draft.airport }, set: { draft.airport = $0 }))
                    code("Destination, if another airport", .init(get: { draft.destination ?? "" }, set: { draft.destination = $0.isEmpty ? nil : $0 }))
                    code("Tail number, if known", .init(get: { draft.tailNumber ?? "" }, set: { draft.tailNumber = $0.isEmpty ? nil : $0 }))
                    if let fleet = model.fleet {
                        Picker("OU aircraft", selection: .init(get: { fleet.aircraft.contains { $0.tailNumber == draft.tailNumber } ? draft.tailNumber : nil }, set: { draft.tailNumber = $0 })) {
                            Text("Not chosen").tag(String?.none)
                            ForEach(fleet.aircraft) { Text("\($0.number), \($0.tailNumber)").tag(Optional($0.tailNumber)) }
                        }
                        .pickerStyle(.navigationLink)
                    }
                    TextField("Instructor", text: .init(get: { draft.instructor ?? "" }, set: { draft.instructor = $0.isEmpty ? nil : $0 }))
                }
                if let problem { WarningLabel(text: problem) }
            }
            .navigationTitle(isNew ? "New flight" : "Edit flight").navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard isNew else { return }
                draft.airport = model.state.homeAirport ?? "KOUN"
                hours = model.state.usualFlightHours ?? 2
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private func choice<Value: Hashable & RawRepresentable>(_ title: String, _ value: Binding<Value?>, _ all: [Value]) -> some View where Value.RawValue == String {
        Picker(title, selection: value) {
            Text("Choose").tag(Value?.none)
            ForEach(all, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
        }
    }

    private func code(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text).textInputAutocapitalization(.characters).autocorrectionDisabled().accessibilityLabel(title)
    }

    private func save() {
        func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespaces).uppercased() }
        var flight = draft
        flight.end = flight.start.addingTimeInterval(hours * 3_600)
        flight.airport = clean(flight.airport)
        flight.destination = flight.destination.map(clean)
        flight.tailNumber = flight.tailNumber.map(clean)
        flight.isConfirmed = flight.lesson != nil && (!flight.isInAircraft || flight.rules != nil && flight.crew != nil)
        do {
            for code in [flight.airport, flight.destination].compactMap({ $0 }) { _ = try AviationWeather.airportURL(code) }
            var saved = model.state[flight: flight.id] ?? flight
            saved.apply(flight, at: .now)
            var updated = model.state
            try updated.schedule(saved)
            // Each week is a flight of its own from now on. By the calendar, so 10 AM stays 10 AM when the clocks change.
            for week in 0..<moreWeeks {
                var next = flight
                (next.id, next.start) = (UUID(), Calendar.current.date(byAdding: .day, value: 7 * (week + 1), to: flight.start) ?? flight.start)
                next.end = next.start.addingTimeInterval(hours * 3_600)
                try updated.schedule(next)
            }
            model.state = updated
        } catch { problem = error.localizedDescription; return }
        if flight.isConfirmed { model.state.confirm(flight) }
        Task { await model.refreshFlights(force: false) }
        dismiss()
    }
}

struct CalendarSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var choices: [CalendarReader.Choice] = []
    @State private var wasRefused = false
    @State private var disconnecting = false

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                Text("Flight Schedule Pro does not let phone apps read your reservations directly. It can put them in a Google Calendar, and this app can read that calendar from your device.")
            }
            Section("Set it up once") {
                Text("1. On the Flight Schedule Pro website, connect your Google Calendar.")
                Text("2. In the device's Settings, add that Google account and turn on Calendars.")
                Text("3. Choose that calendar here.")
            }
            Section {
                if model.calendar.isAllowed {
                    Picker("Calendar", selection: .init(get: { model.state.calendarID }, set: { choose($0) })) {
                        Text("None").tag(String?.none)
                        ForEach(choices) { Text($0.title).tag(Optional($0.id)) }
                    }
                } else {
                    Button("Allow reading my calendar") { Task { wasRefused = !(await model.calendar.askForAccess()); choices = model.calendar.choices } }
                    if wasRefused { WarningLabel(text: "Not allowed. You can change it in the device's Settings, under Privacy and Calendars.") }
                }
                if model.state.calendarID != nil {
                    Toggle("Every entry is a flight", isOn: .init(get: { model.state.importsEveryEvent ?? false }, set: { model.state.importsEveryEvent = $0; model.readCalendar() }))
                    if model.skippedEvents > 0 { Text("\(model.skippedEvents) entries did not look like a flight and were left out.").font(.footnote) }
                    if let problem = model.calendarProblem { WarningLabel(text: problem) }
                    Button("Disconnect and delete imported flights", role: .destructive) { disconnecting = true }
                        .confirmationDialog("Delete all flights that came from the calendar?", isPresented: $disconnecting, titleVisibility: .visible) {
                            Button("Disconnect and delete", role: .destructive) { model.state.disconnectCalendar() }
                        } message: { Text("Their checklists, risk forms and notes go too. Your calendar does not change.") }
                }
            } footer: {
                Text("Read only. Nothing in your calendar is changed, and nothing from it leaves this device.")
            }
        }
        .navigationTitle("Calendar connection")
        .onAppear { if model.calendar.isAllowed { choices = model.calendar.choices } }
    }

    private func choose(_ id: String?) {
        model.state.calendarID = id
        Task { await model.refreshFlights(force: false) }
    }
}
