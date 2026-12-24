import PerformanceCore
import SwiftUI

extension OutlookStatus {
    var title: String {
        switch self {
        case .favorable: "Favorable"
        case .marginal: "Marginal"
        case .unfavorable: "Unfavorable"
        case .insufficient: "Not enough information"
        }
    }

    var color: Color {
        switch self {
        case .favorable: .green
        case .marginal: .yellow
        case .unfavorable: .red
        case .insufficient: .gray
        }
    }

    var icon: String {
        switch self {
        case .favorable: "checkmark.circle.fill"
        case .marginal: "exclamationmark.triangle.fill"
        case .unfavorable: "xmark.octagon.fill"
        case .insufficient: "questionmark.circle.fill"
        }
    }
}

/// The colors pilots know: VFR green, MVFR blue, IFR red, LIFR magenta. Always with the word.
struct CategoryBadge: View {
    let category: String

    var body: some View {
        Text(category).font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(.white).background(color, in: .capsule)
            .accessibilityLabel("Flight category \(category)")
    }

    private var color: Color {
        switch category {
        case "VFR": Color(red: 0.05, green: 0.45, blue: 0.2)
        case "MVFR": Color(red: 0.1, green: 0.35, blue: 0.8)
        case "IFR": Color(red: 0.75, green: 0.1, blue: 0.1)
        case "LIFR": Color(red: 0.65, green: 0, blue: 0.6)
        default: .gray
        }
    }
}

struct OutlookCard: View {
    let outlook: FlightOutlook
    let retrieved: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Image(systemName: outlook.status.icon).font(.largeTitle).foregroundStyle(outlook.status.color)
                VStack(alignment: .leading) {
                    Text(outlook.status.title).font(.title2.bold())
                    Text(outlook.horizon).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let concern = outlook.concern { Text("\(concern.name): \(concern.value)").font(.headline) }
            if let retrieved {
                TimelineView(.everyMinute) { _ in
                    Text("Weather from \(retrieved.formatted(.relative(presentation: .numeric)))").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct FactorRow: View {
    let factor: OutlookFactor

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if let text = factor.explanation { Text(text) }
                if let limit = factor.limit { Text("Compared with: \(limit)") }
                if let data = factor.data { Text("From: \(data)").foregroundStyle(.secondary) }
                if factor.explanation == nil, factor.limit == nil, factor.data == nil { Text("Nothing more to show.") }
            }
            .font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack {
                Image(systemName: factor.status.icon).foregroundStyle(factor.status.color).accessibilityLabel(factor.status.title)
                VStack(alignment: .leading) {
                    Text(factor.name)
                    Text(factor.value).font(.headline)
                }
            }
            .frame(minHeight: 44)
        }
    }
}

struct OutlookDetailView: View {
    @Environment(AppModel.self) private var model
    let id: UUID

    var body: some View {
        List {
            if let flight = model.state[flight: id], let outlook = model.outlook(for: flight) {
                Section { OutlookCard(outlook: outlook, retrieved: model.state.stationWeather?[flight.airport]?.retrieved) } footer: {
                    Text("This compares the forecast with limits. It does not say whether to fly. That is for you and your instructor.")
                }
                Section("What was looked at") { ForEach(outlook.factors) { FactorRow(factor: $0) } }
                let slots = model.otherTimes(for: flight)
                if flight.start > .now, !slots.isEmpty {
                    Section {
                        ForEach(slots) { slot in
                            HStack {
                                Image(systemName: slot.status.icon).foregroundStyle(slot.status.color).accessibilityLabel(slot.status.title)
                                Text(slot.start.formatted(.dateTime.weekday().hour().minute()))
                                Spacer()
                                Text(slot.concern ?? slot.status.title).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } header: {
                        Text("The same flight at other times")
                    } footer: {
                        Text("As far as the airport forecast reaches. The app does not know whether an aircraft or your instructor is free.")
                    }
                }
                Section("Check these yourself") { ForEach(outlook.manualChecks, id: \.self) { Label($0, systemImage: "eye") } }
                if flight.history.count > 1 {
                    Section("How the outlook changed") {
                        ForEach(flight.history.reversed(), id: \.date) { entry in
                            HStack {
                                Image(systemName: entry.status.icon).foregroundStyle(entry.status.color)
                                VStack(alignment: .leading) {
                                    Text([entry.status.title, entry.concern].compactMap { $0 }.joined(separator: ", "))
                                    Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if let policy = model.policy, policy.verification != .independentlyVerified {
                    Section { WarningLabel(text: "The OU limits were copied from the school's documents and not yet checked by a second person.") }
                }
            } else {
                Text("The school's rules are missing from this copy of the app.")
            }
        }
        .navigationTitle("Flight Outlook")
        .refreshable { await model.refreshFlights(force: true) }
    }
}
