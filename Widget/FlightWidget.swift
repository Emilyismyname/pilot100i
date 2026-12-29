import PerformanceCore
import SwiftUI
import WidgetKit

struct FlightEntry: TimelineEntry {
    let date: Date
    let moment: WidgetMoment?
}

struct FlightProvider: TimelineProvider {
    func placeholder(in context: Context) -> FlightEntry { FlightEntry(date: .now, moment: nil) }

    func getSnapshot(in context: Context, completion: @escaping (FlightEntry) -> Void) { completion(entries()[0]) }

    /// The app hands over new ones whenever it has new weather.
    func getTimeline(in context: Context, completion: @escaping (Timeline<FlightEntry>) -> Void) { completion(Timeline(entries: entries(), policy: .never)) }

    private func entries() -> [FlightEntry] {
        let moments = WidgetStore.load(), now = Date.now
        return [FlightEntry(date: now, moment: moments.last { $0.date <= now })] + moments.filter { $0.date > now }.map { FlightEntry(date: $0.date, moment: $0) }
    }
}

struct FlightWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FlightEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let moment = entry.moment, !moment.isLast {
                if let name = moment.name, let start = moment.start {
                    Text(name).font(.headline).lineLimit(2).minimumScaleFactor(0.7)
                    Text("\(start.formatted(.dateTime.weekday(.abbreviated).month().day())), \(start.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    let status = moment.status ?? .insufficient
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: status.icon).foregroundStyle(status.color)
                        Text(status.title).font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    if family != .systemSmall, let concern = moment.concern { Text(concern).font(.caption).lineLimit(1) }
                    Text(moment.retrieved.map { "Weather \($0.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" } ?? "No weather yet").font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text("No flight scheduled").font(.headline)
                }
            } else {
                Text("Pilot 100i").font(.headline)
                Text("Open the app for your next flight.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.background, for: .widget)
    }
}

@main
struct FlightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextFlight", provider: FlightProvider()) { FlightWidgetView(entry: $0) }
            .configurationDisplayName("Next flight")
            .description("Your next flight and its outlook. For planning only.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
