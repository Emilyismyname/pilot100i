import Foundation

/// The school's risk form, row by row. A preparation aid: only the signed form counts.
public struct Frat: Decodable, Sendable {
    public struct Option: Decodable, Hashable, Sendable {
        public let points: Int
        public let text: String
        /// The values this box covers, where the app can tell. Between two boxes there may be a gap.
        let from, to: Double?
        /// Or the exact numbers it names.
        let numbers: [Double]?

        func covers(_ value: Double) -> Bool {
            numbers?.contains(value) ?? ((from ?? .infinity) <= value && value <= (to ?? -.infinity))
        }
    }
    public enum Measure: String, Decodable, Sendable {
        case crew, heatIndexF, category, day, visibilitySM, ceilingFt, windKt, crosswindKt
        case totalHours, typeHours, last90Hours, familiar, crimson
    }
    public struct Row: Decodable, Identifiable, Sendable {
        public let id, title: String
        public let options: [Option]
        public let note: String?
        let measure: Measure?
        /// Rest, health and the like. Yesterday's answer does not count.
        let isAboutToday: Bool?
    }
    public enum Level: Equatable, Sendable { case incomplete, normal, yellow, red }
    public struct Score: Equatable, Sendable {
        public let total, unanswered: Int
        /// Rows with 5 points. One makes the form yellow and two make it red, whatever the total.
        public let fives: [String]
        public let level: Level
        public let mustDiscuss: [String]
    }
    /// A value the app has for a row, in words, with where it comes from.
    public struct Evidence: Equatable, Sendable {
        let value: Double
        public let text, source: String
    }
    public enum Status: String, CaseIterable, Sendable {
        /// Only the pilot can answer.
        case open
        /// Filled in by the app, waiting for the pilot.
        case suggested
        /// Answered, but the facts or the day are different now.
        case review
        case done
    }
    public struct Entry: Identifiable, Sendable {
        public let row: Row
        public let status: Status
        public let answer: Option?
        public let suggestion: Option?
        public let evidence: Evidence?
        /// Why it needs another look, or why the app cannot suggest anything.
        public let remark: String?
        /// About rest, health and the like, and the day has not come. An answer now would not count.
        public let isForLater: Bool
        public var id: String { row.id }
    }
    public struct Draft: Sendable {
        public let entries: [Entry]
        /// Counts answered rows only.
        public let score: Score
        /// With every suggestion taken as it is.
        public let preliminary: Score

        public func count(_ status: Status) -> Int { entries.filter { $0.status == status }.count }
        public var isComplete: Bool { entries.allSatisfy { $0.status == .done } }
    }

    public let title: String
    public let source: SchoolPolicy.Source
    public let rows: [Row]
    let yellowFrom, redFrom, yellowFives, redFives: Int
    public let normalText, yellowText, redText: String

    /// Unanswered rows are counted, never guessed. A form that is already red or yellow says so before it is complete.
    func score(_ answers: [String: Int], crew: Crew?) -> Score {
        let given = rows.compactMap { row in answers[row.id].map { (row, $0) } }
        let total = given.reduce(0) { $0 + $1.1 }, fives = given.filter { $0.1 == 5 }.map { $0.0.title }, unanswered = rows.count - given.count
        let level: Level = total >= redFrom || fives.count >= redFives ? .red
            : total >= yellowFrom || fives.count >= yellowFives ? .yellow : unanswered > 0 ? .incomplete : .normal
        let discuss = crew == .solo && answers["destination"] == 4 ? ["Unfamiliar destination and solo: must discuss with CFI."] : []
        return Score(total: total, unanswered: unanswered, fives: fives, level: level, mustDiscuss: discuss)
    }

    /// The form for one flight, with what the app can fill in and what it cannot. Changes no answer.
    public func draft(for flight: PlannedFlight, evidence: [Measure: Evidence], zone: TimeZone, at now: Date) -> Draft {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let entries = rows.map { row -> Entry in
            let known = row.measure.flatMap { evidence[$0] }
            let suggestion = known.flatMap { known in row.options.first { $0.covers(known.value) } }
            let isForLater = row.isAboutToday == true && now < calendar.startOfDay(for: flight.start)
            guard let answer = flight.fratAnswers[row.id] else {
                let remark = known != nil && suggestion == nil ? "No box on the form clearly fits. Ask your instructor." : isForLater ? "Counts only on the day of the flight." : nil
                return Entry(row: row, status: suggestion == nil ? .open : .suggested, answer: nil, suggestion: suggestion, evidence: known, remark: remark, isForLater: isForLater)
            }
            var remark: String?
            if row.isAboutToday == true, !calendar.isDate(answer.date, inSameDayAs: flight.start) {
                remark = "Answer again on the day of the flight."
            } else if let suggestion, suggestion.points != answer.points, suggestion.points != answer.suggested {
                remark = "This changed since you answered. It now looks like \(suggestion.text)."
            } else if suggestion == nil, answer.suggested != nil {
                remark = "The app has no current value for this any more. Check it yourself."
            }
            return Entry(row: row, status: remark == nil ? .done : .review, answer: row.options.first { $0.points == answer.points }, suggestion: suggestion, evidence: known, remark: remark, isForLater: isForLater)
        }
        let answers = flight.fratAnswers.mapValues(\.points)
        let suggested = Dictionary(uniqueKeysWithValues: entries.compactMap { entry in entry.suggestion.map { (entry.id, $0.points) } })
        return Draft(entries: entries, score: score(answers, crew: flight.crew), preliminary: score(answers.merging(suggested) { answer, _ in answer }, crew: flight.crew))
    }

    /// Everything the app knows for the form. The weather is the worst forecast during the flight, TEMPO and PROB included.
    public static func evidence(for flight: PlannedFlight, state: AppState, fleet: Fleet?, at now: Date) -> [Measure: Evidence] {
        var found: [Measure: Evidence] = [:]
        if let crew = flight.crew { found[.crew] = Evidence(value: crew == .dual ? 1 : 3, text: crew.rawValue, source: "Your schedule") }
        if let plane = fleet?.aircraft.first(where: { $0.tailNumber == flight.tailNumber }), let number = Double(plane.number.filter(\.isNumber)) {
            found[.crimson] = Evidence(value: number, text: "Crimson \(Int(number)), \(plane.tailNumber)", source: "Your schedule")
        }
        let place = flight.destination ?? flight.airport
        if state.familiarAirports?.contains(place) == true { found[.familiar] = Evidence(value: 1, text: "\(place) is on your list of familiar airports", source: "You") }
        if let experience = state.experience, let updated = experience.updated, !experience.isOld(at: now) {
            let source = "Your logbook numbers of \(updated.formatted(date: .abbreviated, time: .omitted))"
            for (measure, hours) in [(Measure.totalHours, experience.totalHours), (.typeHours, experience.typeHours), (.last90Hours, experience.last90Hours)] {
                // Whole hours flown, so 99.8 is still under 100.
                if let hours { found[measure] = Evidence(value: hours.rounded(.down), text: "\(hours.formatted()) hours", source: source) }
            }
        }
        guard let station = state.stationWeather?[flight.airport] else { return found }
        let ends = [station] + (flight.destination.flatMap { $0 == flight.airport ? nil : state.stationWeather?[$0] }.map { [$0] } ?? [])
        // A cross-country needs both ends, or the worst is not known.
        let isWhole = flight.destination == nil || flight.destination == flight.airport || ends.count == 2
        let all = ends.map { weather(at: $0, during: flight, now: now) }
        func worst(_ measure: Measure, _ pick: (Double, Double) -> Bool) {
            let values = all.compactMap { $0[measure] }
            if isWhole, values.count == ends.count { found[measure] = values.max { pick($1.value, $0.value) } }
        }
        for measure in [Measure.heatIndexF, .category, .windKt, .crosswindKt] { worst(measure, >) }
        for measure in [Measure.visibilitySM, .ceilingFt] { worst(measure, <) }
        if all.allSatisfy({ $0[.day] != nil }) { found[.day] = all[0][.day] }
        return found
    }

    private static func weather(at station: StationWeather, during flight: PlannedFlight, now: Date) -> [Measure: Evidence] {
        var found: [Measure: Evidence] = [:]
        let span = DateInterval(start: flight.start, end: flight.end), code = station.airport.id
        let hours = station.hours.filter { $0.time < flight.end && $0.time.addingTimeInterval(3_600) > flight.start }
        if let warmest = hours.compactMap(\.tempC).max(), hours.last.map({ $0.time.addingTimeInterval(3_600) >= flight.end }) == true {
            // The service gives a heat index only when it is warm enough to matter.
            let value = max(hours.compactMap(\.heatIndexF).max() ?? -100, warmest * 9 / 5 + 32).rounded()
            found[.heatIndexF] = Evidence(value: value, text: "\(Int(value)) °F at \(code)", source: "National Weather Service general forecast")
        }
        if let latitude = station.airport.latitude, let longitude = station.airport.longitude,
           let sun = Sun.times(on: flight.start, latitude: latitude, longitude: longitude, zone: station.zone), flight.start >= sun.rise, flight.end <= sun.set {
            found[.day] = Evidence(value: 1, text: "Between sunrise and sunset at \(code)", source: "Sun times worked out by the app")
        }
        // An old forecast suggests nothing, as in the outlook.
        guard let taf = station.taf, now.timeIntervalSince(taf.issued) <= OutlookEngine.oldForecastSeconds, taf.from <= flight.start.addingTimeInterval(3_600), taf.to >= flight.end else { return found }
        let source = "TAF \(code), issued \(taf.issued.formatted(date: .abbreviated, time: .shortened)), worst during the flight"
        let periods = taf.periods.filter { $0.overlaps(span) }, prevailing = periods.filter(\.isPrevailing)
        guard !prevailing.isEmpty else { return found }
        if !prevailing.contains(where: { $0.visibilitySM == nil }), let least = periods.min(by: { ($0.visibilitySM ?? .infinity) < ($1.visibilitySM ?? .infinity) }), let miles = least.visibilitySM {
            found[.visibilitySM] = Evidence(value: miles, text: "\(least.visibilityIsMore ? "More than " : "")\(miles.formatted()) SM at \(code)", source: source)
        }
        if !prevailing.contains(where: { $0.sky == .unknown }) {
            let lowest = periods.compactMap { if case let .ceiling(feet) = $0.sky { feet } else { nil } }.min()
            found[.ceilingFt] = Evidence(value: lowest ?? 1_000_000, text: lowest.map { "\($0.formatted()) ft at \(code)" } ?? "No ceiling at \(code)", source: source)
        }
        if !prevailing.contains(where: { $0.windSpeedKt == nil }) {
            let windy = periods.filter { $0.windSpeedKt != nil }, strongest = windy.map { max($0.windSpeedKt ?? 0, $0.gustKt ?? 0) }.max() ?? 0
            found[.windKt] = Evidence(value: strongest, text: "\(Int(strongest)) kt with gusts at \(code)", source: source)
            let crosswinds = windy.map { station.airport.bestCrosswind(windFromDeg: $0.windFromDeg, isVariable: $0.windIsVariable, speedKt: max($0.windSpeedKt ?? 0, $0.gustKt ?? 0)) }
            if !crosswinds.contains(where: { $0 == nil }), let most = crosswinds.compactMap({ $0 }).max(by: { $0.kt < $1.kt }) {
                let knots = most.kt.rounded(.up)
                found[.crosswindKt] = Evidence(value: knots, text: "\(Int(knots)) kt with gusts\(most.runway.map { " on runway \($0)" } ?? "") at \(code)", source: source)
            }
        }
        if let ceiling = found[.ceilingFt]?.value, let miles = found[.visibilitySM]?.value {
            // The standard U.S. categories.
            let value: Double = ceiling < 500 || miles < 1 ? 4 : ceiling < 1_000 || miles < 3 ? 3 : ceiling <= 3_000 || miles <= 5 ? 2 : 1
            found[.category] = Evidence(value: value, text: "\(["VFR", "MVFR", "IFR", "LIFR"][Int(value) - 1]) from ceiling and visibility at \(code)", source: source)
        }
        return found
    }
}
