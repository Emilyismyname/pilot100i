import Foundation

/// The school's risk form, row by row. A preparation aid: only the signed form counts.
public struct Frat: Decodable, Sendable {
    public struct Option: Decodable, Hashable, Sendable {
        public let points: Int
        public let text: String
        /// The values this box covers, where the app can tell. Between two boxes there may be a gap.
        let from, to: Double?
    }
    public enum Measure: String, Decodable, Sendable {
        case crew, heatIndexF, category, day, visibilitySM, ceilingFt, windKt, crosswindKt
    }
    public struct Row: Decodable, Identifiable, Sendable {
        public let id, title: String
        public let options: [Option]
        public let note: String?
        let measure: Measure?
        /// The pilot alone can answer these.
        public var isPersonal: Bool { measure == nil }
    }
    public enum Level: Equatable, Sendable { case incomplete, normal, yellow, red }
    public struct Score: Equatable, Sendable {
        public let total, unanswered: Int
        /// Rows with 5 points. One makes the form yellow and two make it red, whatever the total.
        public let fives: [String]
        public let level: Level
        public let mustDiscuss: [String]
    }

    public let title: String
    public let source: SchoolPolicy.Source
    public let rows: [Row]
    let yellowFrom, redFrom, yellowFives, redFives: Int
    public let normalText, yellowText, redText: String

    /// Unanswered rows are counted, never guessed. A form that is already red or yellow says so before it is complete.
    public func score(_ answers: [String: Int], crew: Crew?) -> Score {
        let given = rows.compactMap { row in answers[row.id].map { (row, $0) } }
        let total = given.reduce(0) { $0 + $1.1 }, fives = given.filter { $0.1 == 5 }.map { $0.0.title }, unanswered = rows.count - given.count
        let level: Level = total >= redFrom || fives.count >= redFives ? .red
            : total >= yellowFrom || fives.count >= yellowFives ? .yellow : unanswered > 0 ? .incomplete : .normal
        var discuss: [String] = []
        if crew == .solo, answers["destination"] == 4 { discuss.append("Unfamiliar destination and solo: must discuss with CFI.") }
        return Score(total: total, unanswered: unanswered, fives: fives, level: level, mustDiscuss: discuss)
    }

    /// The box the forecast fits. Nil when it falls between boxes or is not known. Never entered without the pilot.
    public func suggestion(for row: Row, _ values: [Measure: Double]) -> Option? {
        guard let measure = row.measure, let value = values[measure] else { return nil }
        return row.options.first { ($0.from ?? .infinity) <= value && value <= ($0.to ?? -.infinity) }
    }

    /// The worst that is forecast during the flight, TEMPO and PROB included.
    public static func values(for flight: PlannedFlight, station: StationWeather?) -> [Measure: Double] {
        var values: [Measure: Double] = [:]
        if let crew = flight.crew { values[.crew] = crew == .dual ? 1 : 3 }
        guard let station else { return values }
        let span = DateInterval(start: flight.start, end: flight.end)
        let hours = station.hours.filter { $0.time < flight.end && $0.time.addingTimeInterval(3_600) > flight.start }
        if let warmest = hours.max(by: { ($0.tempC ?? 0) < ($1.tempC ?? 0) }), let temperature = warmest.tempC {
            // The service gives a heat index only when it is warm enough to matter.
            values[.heatIndexF] = max(hours.compactMap(\.heatIndexF).max() ?? -100, temperature * 9 / 5 + 32).rounded()
        }
        if let latitude = station.airport.latitude, let longitude = station.airport.longitude,
           let sun = Sun.times(on: flight.start, latitude: latitude, longitude: longitude, zone: station.zone), flight.start >= sun.rise, flight.end <= sun.set {
            values[.day] = 1 // at night the pilot looks up the moon
        }
        guard let taf = station.taf, taf.from <= flight.start.addingTimeInterval(3_600), taf.to >= flight.end else { return values }
        let periods = taf.periods.filter { $0.overlaps(span) }, prevailing = periods.filter(\.isPrevailing)
        guard !prevailing.isEmpty else { return values }
        if !prevailing.contains(where: { $0.visibilitySM == nil }), let least = periods.compactMap({ $0.visibilitySM }).min() { values[.visibilitySM] = least }
        if !prevailing.contains(where: { $0.sky == .unknown }) {
            values[.ceilingFt] = periods.compactMap { if case let .ceiling(feet) = $0.sky { feet } else { nil } }.min() ?? 1_000_000
        }
        if !prevailing.contains(where: { $0.windSpeedKt == nil }) {
            values[.windKt] = periods.map { max($0.windSpeedKt ?? 0, $0.gustKt ?? 0) }.max()
            let crosswinds = periods.filter { $0.windSpeedKt != nil }.map {
                station.airport.bestCrosswind(windFromDeg: $0.windFromDeg, isVariable: $0.windIsVariable, speedKt: max($0.windSpeedKt ?? 0, $0.gustKt ?? 0))?.kt
            }
            if !crosswinds.contains(nil) { values[.crosswindKt] = crosswinds.compactMap { $0 }.max()?.rounded(.up) }
        }
        if let ceiling = values[.ceilingFt], let visibility = values[.visibilitySM] {
            // The standard U.S. categories.
            values[.category] = ceiling < 500 || visibility < 1 ? 4 : ceiling < 1_000 || visibility < 3 ? 3 : ceiling <= 3_000 || visibility <= 5 ? 2 : 1
        }
        return values
    }
}
