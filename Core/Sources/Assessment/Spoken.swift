import Foundation

extension OutlookStatus {
    public var title: String {
        switch self {
        case .favorable: "Favorable"
        case .marginal: "Marginal"
        case .unfavorable: "Unfavorable"
        case .insufficient: "Not enough information"
        }
    }
}

/// What Siri says about a flight. Never a go decision, and never an answer from the risk form.
public enum Spoken {
    /// `before` is the status at the last check, to say what changed.
    public static func outlook(_ flight: PlannedFlight, _ outlook: (status: OutlookStatus, concern: String?)?, before: OutlookStatus? = nil, retrieved: Date?, problem: String?, at now: Date) -> String {
        var text = "Your next flight is \(flight.name) on \(flight.start.formatted(date: .complete, time: .shortened))."
        guard let outlook, let retrieved else { return text + " Open the app to get its weather." }
        text += " The outlook is \(outlook.status.title.lowercased())"
        if let concern = outlook.concern { text += ", because of \(concern.lowercased())" }
        text += "."
        if let before, before != outlook.status { text += " It was \(before.title.lowercased()) at the last check." }
        text += " Weather from \(retrieved.formatted(date: Calendar.current.isDate(retrieved, inSameDayAs: now) ? .omitted : .abbreviated, time: .shortened))."
        if let problem { text += " \(problem)" }
        return text + " This is not a go decision."
    }
}

extension FratSheet {
    /// The main numbers aloud, always with every warning that belongs to them. What is missing is named, never skipped.
    public var spoken: String {
        let places = blocks.filter { $0.name == "distances" }
        guard let start = places.first, let end = places.last else { return "There are no distances for this flight yet." }
        func say(_ name: String, _ label: String, _ block: Block) -> String {
            guard let line = block.lines.first(where: { $0.label == label }) else { return "" }
            guard let value = line.value else { return " \(name) is missing. \(line.note ?? "")" }
            return " \(name) \(value.replacingOccurrences(of: " ft", with: " feet").replacingOccurrences(of: " kt", with: " knots").lowercased())."
        }
        func part(_ title: String, _ label: String, _ block: Block) -> String {
            // The second "Gt rwy lngth?" belongs to the landing.
            let index = block.lines.firstIndex { $0.label == label } ?? 0, isTooLong = block.lines[index...].first { $0.label == "Gt rwy lngth?" }?.value?.hasPrefix("Y") == true
            return say("\(title), over a 50 foot obstacle,", label, block) + (isTooLong ? " With half added, that is longer than the runway." : "") + say("Headwind", "Hd wnd", block) + say("Crosswind", "X-wnd", block)
        }
        var text = part("Takeoff", "T/O dist", start) + part("Landing", "Lndg dist", end)
        if let loadProblem { text += " Weight and balance is missing. \(loadProblem)" } else if isWithinLimits == true { text += " Weight and balance is within the limits." }
        return (text + warnings.map { " \($0)" }.joined() + " For planning only.").trimmingCharacters(in: .whitespaces)
    }
}

extension Fleet {
    /// An aircraft from what was said or picked, such as "Crimson 15", "15", "N240U" or "November 240 uniform". Nil when it is not in the list.
    public func aircraft(spoken text: String) -> Aircraft? {
        if let tail = tailNumber(in: text), let plane = aircraft.first(where: { $0.tailNumber == tail }) { return plane }
        let digits = text.filter(\.isNumber)
        let matches = aircraft.filter { !digits.isEmpty && [$0.number, $0.tailNumber].contains { $0.filter(\.isNumber) == digits } }
        return matches.count == 1 ? matches[0] : nil
    }
}

/// What the Home Screen widget shows from `date` on. Holds nothing from the risk form.
public struct WidgetMoment: Codable, Equatable, Sendable {
    public let date: Date
    /// Nil when nothing is scheduled.
    public let name: String?
    public let start: Date?
    /// Nil when there is no weather for it, or when this list ends and the app has to be opened.
    public let status: OutlookStatus?
    public let concern: String?
    public let retrieved: Date?
    public let isLast: Bool
}

extension AppState {
    /// The next two days, hour by hour, judged by the same rules as in the app. So weather that gets old turns gray by itself.
    public func widgetMoments(at now: Date, outlook: (PlannedFlight, Date) -> FlightOutlook?) -> [WidgetMoment] {
        let end = now.addingTimeInterval(48 * 3_600)
        let times = (0..<48).map { now.addingTimeInterval(Double($0) * 3_600) } + plannedFlights.map(\.end).filter { $0 > now && $0 < end }
        var moments: [WidgetMoment] = []
        for time in times.sorted() {
            let flight = nextFlight(at: time), found = flight.flatMap { stationWeather?[$0.airport] == nil ? nil : outlook($0, time) }
            let moment = WidgetMoment(date: time, name: flight?.name, start: flight?.start, status: found?.status, concern: found?.concern?.name, retrieved: flight.flatMap { stationWeather?[$0.airport]?.retrieved }, isLast: false)
            if let last = moments.last, (last.name, last.start) == (moment.name, moment.start), last.status == moment.status, last.concern == moment.concern { continue }
            moments.append(moment)
        }
        return moments + [WidgetMoment(date: end, name: nil, start: nil, status: nil, concern: nil, retrieved: nil, isLast: true)]
    }
}
