import EventKit
import PerformanceCore

/// Reads one calendar and never writes to it.
@MainActor
final class CalendarReader {
    struct Choice: Identifiable, Hashable { let id, title: String }

    private let store = EKEventStore()

    var isAllowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func askForAccess() async -> Bool {
        await withCheckedContinuation { answer in
            store.requestFullAccessToEvents { @Sendable allowed, _ in answer.resume(returning: allowed) }
        }
    }

    var choices: [Choice] {
        store.calendars(for: .event).map { Choice(id: $0.calendarIdentifier, title: "\($0.title), \($0.source.title)") }.sorted { $0.title < $1.title }
    }

    /// Nil when the chosen calendar is not on this iPhone any more.
    func events(in calendarID: String, from: Date, to: Date) -> [CalendarEvent]? {
        store.reset() // otherwise it can answer from an old copy
        guard let calendar = store.calendar(withIdentifier: calendarID) else { return nil }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: [calendar])).map { event in
            // Every date of a repeating entry has the same identifier.
            let id = event.calendarItemExternalIdentifier ?? event.calendarItemIdentifier
            return CalendarEvent(
                id: event.hasRecurrenceRules ? "\(id) \(event.occurrenceDate.timeIntervalSince1970)" : id, title: event.title ?? "",
                notes: [event.location, event.notes].compactMap { $0 }.joined(separator: "\n"), start: event.startDate, end: event.endDate,
                isAllDay: event.isAllDay, isCanceled: event.status == .canceled)
        }
    }
}
