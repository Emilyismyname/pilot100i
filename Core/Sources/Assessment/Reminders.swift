import Foundation

/// A message the device shows by itself at a set time. Says nothing about health or answers.
public struct Reminder: Equatable, Sendable {
    public let id, title, body: String
    public let date: Date
}

extension AppState {
    /// For the flights of the next week: the evening before, three hours before, and an hour after the end.
    public func reminders(at now: Date, zone: TimeZone, policy: SchoolPolicy?) -> [Reminder] {
        guard wantsReminders == true else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let time = DateFormatter()
        (time.locale, time.timeZone, time.dateFormat) = (Locale(identifier: "en_US"), zone, "h:mm a")
        return plannedFlights.filter { $0.isActive && $0.isInAircraft && $0.start < now.addingTimeInterval(7 * 86_400) }.flatMap { flight -> [Reminder] in
            let start = time.string(from: flight.start), dayBefore = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: flight.start)) ?? now
            let open = (policy?.frat.rows.count ?? 0) - flight.fratAnswers.count
            var found = [Reminder(id: "\(flight.id) evening", title: "Prepare tomorrow's flight", body: "\(flight.name) at \(start). Check the outlook and start the FRAT.",
                                  date: calendar.date(bySettingHour: 18, minute: 0, second: 0, of: dayBefore) ?? dayBefore)]
            found.append(Reminder(id: "\(flight.id) before", title: "\(flight.name) at \(start)",
                                  body: open > 0 ? "Your FRAT still has open rows. Refresh the weather and finish it." : "Refresh the weather and look over your FRAT once more.", date: flight.start.addingTimeInterval(-3 * 3_600)))
            found.append(Reminder(id: "\(flight.id) after", title: "How did it go?", body: "Record the outcome of \(flight.name).", date: flight.end.addingTimeInterval(3_600)))
            return found
        }.filter { $0.date > now }.sorted { $0.date < $1.date }
    }
}

extension OutlookEngine {
    public struct Slot: Identifiable, Equatable, Sendable {
        public let start: Date
        public let status: OutlookStatus
        public let concern: String?
        public var id: Date { start }
    }

    /// The same flight at every full hour the airport forecast covers. Knows nothing about free aircraft or instructors.
    public func otherTimes(for flight: PlannedFlight, weather: [String: StationWeather], minimums: [String: PersonalMinimums], isStudentPilot: Bool?, now: Date) -> [Slot] {
        guard let taf = weather[flight.airport]?.taf, flight.start < taf.to else { return [] }
        let length = flight.end.timeIntervalSince(flight.start)
        var start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 3_600).rounded(.up) * 3_600), slots: [Slot] = []
        while start.addingTimeInterval(length + Self.bufferSeconds) <= taf.to {
            var moved = flight
            (moved.start, moved.end) = (start, start.addingTimeInterval(length))
            let outlook = evaluate(moved, weather: weather, minimums: minimums, isStudentPilot: isStudentPilot, now: now)
            // Outside the school's hours is no choice at all.
            if outlook.factors.first(where: { $0.name == "School hours" })?.status != .unfavorable { slots.append(Slot(start: start, status: outlook.status, concern: outlook.concern?.name)) }
            start += 3_600
        }
        return slots
    }
}
