import Foundation

/// How the forecast compares with the limits. Never a permission to fly.
public enum OutlookStatus: String, Codable, CaseIterable, Sendable {
    case favorable, marginal, unfavorable, insufficient
}

/// The pilot's own limits. Nil means no own limit. They add to the school's and never replace them.
public struct PersonalMinimums: Codable, Equatable, Sendable {
    public var ceilingFt, visibilitySM, windKt, gustSpreadKt, crosswindKt: Double?

    public init() {}
}

public enum MinimumsProfile: String, Codable, CaseIterable, Sendable {
    case dual, solo, ifr

    static func of(_ flight: PlannedFlight) -> MinimumsProfile? {
        flight.rules == .ifr ? .ifr : flight.crew == .solo ? .solo : flight.crew == .dual ? .dual : nil
    }
}

/// One thing that was looked at, with what it was compared to and where both come from.
public struct OutlookFactor: Identifiable, Equatable, Sendable {
    public let name, value: String
    public let status: OutlookStatus
    /// The limit that decides, and its source.
    public var limit: String?
    public var explanation: String?
    /// The forecast product and its time.
    public var data: String?
    public var id: String { name }
}

public struct FlightOutlook: Equatable, Sendable {
    public let status: OutlookStatus
    public let factors: [OutlookFactor]
    /// What this app cannot see. The same whatever the status.
    public let manualChecks: [String]
    public let horizon: String

    /// The first thing that led to the status, in the same order as `overall`.
    public var concern: OutlookFactor? {
        for status in [OutlookStatus.unfavorable, .insufficient, .marginal] {
            if let factor = factors.first(where: { $0.status == status }) { return factor }
        }
        return nil
    }

    /// Any known violation decides. After that anything missing, because missing is never good.
    static func overall(_ factors: [OutlookFactor]) -> OutlookStatus {
        let found = Set(factors.map(\.status))
        return found.contains(.unfavorable) ? .unfavorable : found.contains(.insufficient) || found.isEmpty ? .insufficient : found.contains(.marginal) ? .marginal : .favorable
    }
}

/// Compares a flight with its forecast by fixed rules. The same input always gives the same answer.
public struct OutlookEngine: Sendable {
    /// This app's own choices, not from the school: how close to a limit counts as marginal, and the hour looked at before and after the flight.
    static let ceilingBufferFt = 500.0, visibilityBufferSM = 1.0, windBufferKt = 3.0, temperatureBufferF = 5.0
    static let bufferSeconds = 3_600.0, oldForecastSeconds = 8 * 3_600.0, thunderPercent = 20.0

    let policy: SchoolPolicy
    /// The demonstrated crosswind. The POH calls it no limit, the school makes it one.
    let crosswindLimitKt: Double?

    public init(policy: SchoolPolicy, crosswindLimitKt: Double?) { (self.policy, self.crosswindLimitKt) = (policy, crosswindLimitKt) }

    private struct Limit {
        let value: Double
        let text: String
    }

    private enum Reading {
        case unknown, unlimited
        case value(Double)
        case moreThan(Double)
    }

    public func evaluate(_ flight: PlannedFlight, weather: [String: StationWeather], minimums: [String: PersonalMinimums], isStudentPilot: Bool?, now: Date) -> FlightOutlook {
        var factors: [OutlookFactor] = []
        let minimums = MinimumsProfile.of(flight).flatMap { minimums[$0.rawValue] }
        if !flight.isConfirmed || flight.rules == nil || flight.crew == nil || flight.lesson == nil {
            factors.append(.init(name: "Flight details", value: "Not confirmed", status: .insufficient, explanation: "Confirm the lesson, VFR or IFR, and dual or solo. They decide which limits apply."))
        }
        factors += hours(flight, weather[flight.airport], isStudentPilot)
        if let approval = approval(flight) { factors.append(approval) }
        let codes = flight.destination.map { $0 == flight.airport ? [flight.airport] : [flight.airport, $0] } ?? [flight.airport]
        for code in codes {
            let found = weather[code].map { station($0, flight, minimums, now) } ?? [.init(name: "Forecast", value: "Not downloaded", status: .insufficient, explanation: "Refresh with a connection.")]
            factors += codes.count == 1 ? found : found.map {
                OutlookFactor(name: "\($0.name), \(code)", value: $0.value, status: $0.status, limit: $0.limit, explanation: $0.explanation, data: $0.data)
            }
        }
        return FlightOutlook(status: FlightOutlook.overall(factors), factors: factors, manualChecks: manualChecks(flight, isBeforeAdvisories: codes.contains { weather[$0].map { !reaches($0, flight) } ?? false }), horizon: Self.horizon(flight, now))
    }

    static func horizon(_ flight: PlannedFlight, _ now: Date) -> String {
        let hours = flight.start.timeIntervalSince(now) / 3_600
        return hours > 72 ? "Long-range look, broad trends only" : hours > 24 ? "Early look, before the airport forecast" : hours > 6 ? "Within a day" : hours > 0 ? "Within six hours" : "Under way"
    }

    /// SIGMETs and G-AIRMETs come out only for the next hours.
    private func reaches(_ station: StationWeather, _ flight: PlannedFlight) -> Bool { station.advisories == nil || flight.end <= station.advisoriesUntil ?? .distantPast }

    private func manualChecks(_ flight: PlannedFlight, isBeforeAdvisories: Bool) -> [String] {
        var checks = ["NOTAMs, TFRs and runway closures", "The Pilot Read File (PRF)", "Pilot reports, radar and icing forecasts", "Weather over the practice area and along the route, away from the airports above"]
        if isBeforeAdvisories { checks.append("SIGMETs and G-AIRMETs. They are not out yet for this flight") }
        if flight.rules == .ifr { checks.append("Approach, takeoff and alternate minimums. OU needs at least the lowest Category A approach minimums for takeoff (\(policy.cite(.init(document: "procedures", item: "item 16", page: 30)))).") }
        if flight.crew == .solo { checks.append("Your endorsements and your instructor's own limits") }
        return checks
    }

    private func approval(_ flight: PlannedFlight) -> OutlookFactor? {
        guard let destination = flight.destination, destination != flight.airport else {
            guard flight.lesson?.isCrossCountry == true else { return nil }
            return OutlookFactor(name: "Destination", value: "Not entered", status: .insufficient, explanation: "Enter it, so its weather and OU's approved list can be checked.")
        }
        let found = policy.approvedAirport(destination)
        return OutlookFactor(name: "Destination", value: found.map { "\($0.name), on the list" } ?? "\(destination), not on the list", status: found == nil ? .unfavorable : .favorable,
                     limit: policy.cite(policy.approvedAirportsSource) + ", " + (policy.documents[policy.approvedAirportsSource.document]?.revision ?? ""),
                     explanation: found == nil ? "Cross-countries go only to approved airports. Ask whether a newer list has it." : found?.hasFuel == false ? "The list shows no fuel there." : nil)
    }

    // MARK: Time of day

    private func hours(_ flight: PlannedFlight, _ station: StationWeather?, _ isStudentPilot: Bool?) -> [OutlookFactor] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = policy.zone
        let hours = policy.hours, source = policy.cite(hours.source)
        // By the clock on the wall, also on the two days a year when it changes.
        func clock(_ hour: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: hour / 24, to: calendar.startOfDay(for: flight.start)) ?? flight.start
            return calendar.date(bySettingHour: hour % 24, minute: 0, second: 0, of: day) ?? day
        }
        let time = "\(show(flight.start, policy.zone)) to \(show(flight.end, policy.zone))"
        var found: [OutlookFactor] = []
        func add(_ status: OutlookStatus, _ why: String?) { found.append(.init(name: "School hours", value: time, status: status, limit: source, explanation: why)) }
        if flight.start > clock(hours.lastTakeoffHour) {
            add(.unfavorable, "No local flight or student cross-country takes off after 11 PM.")
        } else if flight.crew == .solo, flight.end > clock(hours.soloLandedHour) {
            add(.unfavorable, "Solo flights must be landed by midnight.")
        } else if flight.end > clock(hours.dualLatestHour) {
            add(.unfavorable, "Dual flights must be landed by 2 AM.")
        } else if flight.start < clock(hours.firstHour) {
            add(.marginal, "The published hours start at 5 AM. Ask dispatch.")
        } else if flight.end > clock(hours.dualPlannedHour) {
            add(.marginal, "Dual flights should plan to be back by midnight.")
        } else {
            add(.favorable, nil)
        }
        guard flight.crew == .solo, isStudentPilot != false else { return found }
        let limit = policy.cite(hours.studentSunsetSource)
        guard let isStudentPilot, isStudentPilot else {
            found.append(.init(name: "Sunset", value: "Not known", status: .insufficient, limit: limit, explanation: "Say under Personal minimums whether you fly on a student pilot certificate. Then solo flights must end by sunset."))
            return found
        }
        guard let place = station?.airport, let latitude = place.latitude, let longitude = place.longitude,
              let sun = Sun.times(on: flight.start, latitude: latitude, longitude: longitude, zone: policy.zone) else {
            found.append(.init(name: "Sunset", value: "Not known", status: .insufficient, limit: limit, explanation: "Refresh to get the airport's position."))
            return found
        }
        let late = flight.end > sun.set || flight.start < sun.rise
        found.append(.init(name: "Sunset", value: show(sun.set, policy.zone), status: late ? .unfavorable : flight.end > sun.set.addingTimeInterval(-1_800) ? .marginal : .favorable, limit: limit,
                           explanation: late ? "Student pilots on solo flights must be on the ground by sunset." : nil))
        return found
    }

    // MARK: Weather at one airport

    private func station(_ station: StationWeather, _ flight: PlannedFlight, _ minimums: PersonalMinimums?, _ now: Date) -> [OutlookFactor] {
        let core = DateInterval(start: flight.start, end: flight.end)
        // What is already over does not need a forecast.
        let begin = max(flight.start.addingTimeInterval(-Self.bufferSeconds), min(now, flight.start))
        let around = DateInterval(start: begin, end: flight.end.addingTimeInterval(Self.bufferSeconds))
        var factors: [OutlookFactor] = [], source = "Airport forecast (TAF)"
        var periods: [TafPeriod] = []
        if let taf = station.taf {
            source = "TAF \(station.airport.id), issued \(show(taf.issued, station.zone, day: true))"
            periods = taf.periods.filter { $0.overlaps(around) }
            let reach = "\(show(taf.from, station.zone, day: true)) to \(show(taf.to, station.zone, day: true))"
            if now.timeIntervalSince(taf.issued) > Self.oldForecastSeconds {
                factors.append(.init(name: "Airport forecast", value: "Old", status: .insufficient, explanation: "A new one comes out about every six hours. Refresh.", data: source))
            } else if taf.from > flight.start.addingTimeInterval(Self.bufferSeconds) || taf.to < around.end {
                let why = periods.isEmpty ? "It does not reach this flight yet. It usually covers the next 24 to 30 hours." : "It covers only part of the flight and the hour around it."
                factors.append(.init(name: "Airport forecast", value: periods.isEmpty ? "Not out for this time yet" : "Covers only a part", status: .insufficient, explanation: "\(why) Now valid \(reach).", data: source))
            } else {
                factors.append(.init(name: "Airport forecast", value: "Covers the flight", status: .favorable, explanation: "Valid \(reach).", data: source))
            }
        } else {
            factors.append(.init(name: "Airport forecast", value: "None", status: .insufficient, explanation: "There is no airport forecast for \(station.airport.id), or it could not be downloaded."))
        }
        // From an hour before the flight what is observed counts as well.
        if let metar = station.metar, !metar.isOld(at: now), now >= flight.start.addingTimeInterval(-Self.bufferSeconds), now < flight.end { periods.insert(TafPeriod(metar), at: 0) }

        let windLimits = self.windLimits(flight, minimums)
        if periods.contains(where: \.isPrevailing) {
            factors += [ceiling(periods, core, flight, minimums, station.zone, source), visibility(periods, core, flight, minimums, station.zone, source),
                        judge("Wind and gusts", periods, core, windLimits.total, isMinimum: false, Self.windBufferKt, "kt", station.zone, source) { period in
                            period.windSpeedKt.map { Reading.value(max($0, period.gustKt ?? 0)) } ?? .unknown
                        },
                        judge("Gust spread", periods, core, windLimits.spread, isMinimum: false, Self.windBufferKt, "kt", station.zone, source) { period in
                            period.windSpeedKt.map { Reading.value(max(0, (period.gustKt ?? $0) - $0)) } ?? .unknown
                        },
                        crosswind(periods, core, windLimits.crosswind, station, source), hazards(periods, core, station.zone, source)]
            if flight.lesson == .commercialManeuvers { factors += maneuvers(periods, core, station.zone, source) }
            if flight.rules == .ifr { factors += alternate(periods, flight, station, source) }
        } else {
            factors += guidance(station, core, windLimits.total)
        }
        factors.append(temperature(station, core))
        factors += advisories(station, core, flight, now)
        return factors
    }

    private func windLimits(_ flight: PlannedFlight, _ minimums: PersonalMinimums?) -> (total: [Limit], spread: [Limit], crosswind: [Limit]) {
        let source = policy.cite(policy.wind.source)
        var total: [Limit] = [], spread = [Limit(value: policy.wind.gustSpreadKt, text: "OU maximum \(number(policy.wind.gustSpreadKt)) kt (\(source))")], crosswind: [Limit] = []
        if let crew = flight.crew {
            let limit = crew == .solo ? policy.wind.soloKt : policy.wind.dualKt
            total.append(Limit(value: limit, text: "OU \(crew.rawValue.lowercased()) maximum \(number(limit)) kt with gusts (\(source))"))
        }
        if let crosswindLimitKt { crosswind.append(Limit(value: crosswindLimitKt, text: "OU maximum, the \(number(crosswindLimitKt)) kt demonstrated in the POH (\(source))")) }
        if let own = minimums?.windKt { total.append(Limit(value: own, text: "Your maximum \(number(own)) kt")) }
        if let own = minimums?.gustSpreadKt { spread.append(Limit(value: own, text: "Your maximum \(number(own)) kt")) }
        if let own = minimums?.crosswindKt { crosswind.append(Limit(value: own, text: "Your maximum \(number(own)) kt")) }
        return (total, spread, crosswind)
    }

    private func ceiling(_ periods: [TafPeriod], _ core: DateInterval, _ flight: PlannedFlight, _ minimums: PersonalMinimums?, _ zone: TimeZone, _ source: String) -> OutlookFactor {
        var limits = policy.minimum(for: flight).map { [Limit(value: $0.ceilingFt, text: "\($0.name): \(number($0.ceilingFt)) ft (\(policy.cite($0.source)))")] } ?? []
        if let own = minimums?.ceilingFt { limits.append(Limit(value: own, text: "Your minimum \(number(own)) ft")) }
        return judge("Ceiling", periods, core, limits, isMinimum: true, Self.ceilingBufferFt, "ft", zone, source) { Self.ceiling($0) }
    }

    private static func ceiling(_ period: TafPeriod) -> Reading {
        switch period.sky {
        case .unknown: .unknown
        case .noCeiling: .unlimited
        case let .ceiling(feet): .value(feet)
        }
    }

    private static func visibility(_ period: TafPeriod) -> Reading {
        guard let miles = period.visibilitySM else { return .unknown }
        return period.visibilityIsMore ? .moreThan(miles) : .value(miles)
    }

    private func visibility(_ periods: [TafPeriod], _ core: DateInterval, _ flight: PlannedFlight, _ minimums: PersonalMinimums?, _ zone: TimeZone, _ source: String) -> OutlookFactor {
        var limits = policy.minimum(for: flight).map { [Limit(value: $0.visibilitySM, text: "\($0.name): \(number($0.visibilitySM)) SM (\(policy.cite($0.source)))")] } ?? []
        if let own = minimums?.visibilitySM { limits.append(Limit(value: own, text: "Your minimum \(number(own)) SM")) }
        return judge("Visibility", periods, core, limits, isMinimum: true, Self.visibilityBufferSM, "SM", zone, source) { Self.visibility($0) }
    }

    /// Red when it prevails during the flight. Yellow when it is only temporary, only a chance, or only in the hour before or after.
    private func judge(_ name: String, _ periods: [TafPeriod], _ core: DateInterval, _ limits: [Limit], isMinimum: Bool, _ buffer: Double, _ unit: String,
                       _ zone: TimeZone, _ source: String, _ read: (TafPeriod) -> Reading) -> OutlookFactor {
        let sign = isMinimum ? 1.0 : -1.0 // turned around, a maximum is a minimum
        let strictest = limits.max { $0.value * sign < $1.value * sign }
        var status = OutlookStatus.favorable, reasons: [String] = [], worst: Reading?, broken: Set<String> = []
        func raise(_ new: OutlookStatus) {
            let order: [OutlookStatus] = [.favorable, .marginal, .insufficient, .unfavorable]
            if order.firstIndex(of: new)! > order.firstIndex(of: status)! { status = new }
        }
        func rank(_ reading: Reading?) -> Double {
            switch reading {
            case let .value(value): value * sign
            case let .moreThan(value): value * sign + 0.001
            case .unlimited: 1e9
            case .unknown, nil: 2e9
            }
        }
        for period in periods {
            let counts = period.isPrevailing && period.overlaps(core)
            let when = "\(period.label.map { $0 + " " } ?? "")\(show(max(period.from, core.start.addingTimeInterval(-Self.bufferSeconds)), zone)) to \(show(min(period.to, core.end.addingTimeInterval(Self.bufferSeconds)), zone))"
            let reading = read(period)
            if counts, rank(reading) < rank(worst) { worst = reading }
            switch reading {
            case .unlimited: break
            case .unknown:
                if counts { raise(.insufficient); reasons.append("Not forecast \(when).") }
            case let .moreThan(value):
                if let strictest, value < strictest.value, counts { raise(.insufficient); reasons.append("The forecast only says more than \(number(value)) \(unit). The limit is \(number(strictest.value)).") }
            case let .value(value):
                let passed = limits.filter { value * sign < $0.value * sign }
                if !passed.isEmpty {
                    raise(counts ? .unfavorable : .marginal)
                    broken.formUnion(passed.map(\.text))
                    reasons.append("\(number(value)) \(unit), \(when).")
                } else if let strictest, value * sign < strictest.value * sign + buffer {
                    raise(.marginal)
                    reasons.append("Close to the limit: \(number(value)) \(unit), \(when).")
                }
            }
        }
        let shown: String = switch worst {
        case let .value(value): "\(number(value)) \(unit)"
        case let .moreThan(value): "More than \(number(value)) \(unit)"
        case .unlimited: "No ceiling"
        case .unknown, nil: "Not known"
        }
        if limits.isEmpty { raise(.insufficient); reasons.append("No limit is known until the flight details are confirmed.") }
        var seen: Set<String> = []
        return .init(name: name, value: shown, status: status,
                     limit: broken.isEmpty ? strictest?.text : broken.sorted().joined(separator: "\n"),
                     explanation: reasons.isEmpty ? nil : reasons.filter { seen.insert($0).inserted }.joined(separator: "\n"), data: source)
    }

    private func crosswind(_ periods: [TafPeriod], _ core: DateInterval, _ limits: [Limit], _ station: StationWeather, _ source: String) -> OutlookFactor {
        func read(_ period: TafPeriod) -> (kt: Double, runway: String?)? {
            period.windSpeedKt.flatMap { station.airport.bestCrosswind(windFromDeg: period.windFromDeg, isVariable: period.windIsVariable, speedKt: max($0, period.gustKt ?? 0)) }
        }
        let factor = judge("Crosswind with gusts", periods, core, limits, isMinimum: false, Self.windBufferKt, "kt", station.zone, source) { period in read(period).map { Reading.value($0.kt) } ?? .unknown }
        let runways = Set(periods.filter { $0.isPrevailing && $0.overlaps(core) }.compactMap { read($0)?.runway }).sorted()
        let note = runways.isEmpty ? "Variable wind counts as all crosswind." : "On the runway most into the wind: \(runways.joined(separator: ", ")). The tower chooses the runway."
        return .init(name: factor.name, value: factor.value, status: factor.status, limit: factor.limit, explanation: [factor.explanation, note].compactMap { $0 }.joined(separator: "\n"), data: factor.data)
    }

    /// Thunderstorms, freezing rain and the like. The school has no number for them, so these are this app's own cautions.
    private func hazards(_ periods: [TafPeriod], _ core: DateInterval, _ zone: TimeZone, _ source: String) -> OutlookFactor {
        var status = OutlookStatus.favorable, reasons: [String] = []
        for period in periods {
            let words = (period.weather ?? "").split(separator: " ").map(String.init)
            var severe: [String] = [], mild: [String] = []
            if words.contains(where: { $0.contains("TS") && !$0.hasPrefix("VC") }) || period.clouds.contains(where: \.isThunderstorm) { severe.append("thunderstorms") }
            if words.contains(where: { $0.hasPrefix("VCTS") }) { mild.append("thunderstorms nearby") }
            if words.contains(where: { $0.contains("FZRA") || $0.contains("FZDZ") || $0.contains("PL") }) { severe.append("freezing rain or ice pellets") }
            if words.contains(where: { $0.contains("FZFG") || $0.contains("SN") }) { mild.append("snow or freezing fog") }
            if words.contains(where: { $0.contains("FC") || $0.contains("GR") || $0.contains("SQ") }) { severe.append("hail, squalls or a funnel cloud") }
            if period.hasWindShear { mild.append("low-level wind shear") }
            guard !(severe + mild).isEmpty else { continue }
            if !severe.isEmpty, period.isPrevailing, period.overlaps(core) { status = .unfavorable } else if status != .unfavorable { status = .marginal }
            reasons.append("\(period.label.map { $0 + ", " } ?? "")\(show(period.from, zone)) to \(show(period.to, zone)): \((severe + mild).joined(separator: ", ")).")
        }
        return .init(name: "Weather hazards", value: reasons.isEmpty ? "None in the forecast" : "Forecast", status: status, limit: "This app's own caution, not a school number",
                     explanation: reasons.isEmpty ? nil : reasons.joined(separator: "\n"), data: source)
    }

    private func maneuvers(_ periods: [TafPeriod], _ core: DateInterval, _ zone: TimeZone, _ source: String) -> [OutlookFactor] {
        guard let highest = policy.maneuvers.filter(\.commercial).max(by: { $0.completeAboveAglFt < $1.completeAboveAglFt }) else { return [] }
        let limit = Limit(value: highest.completeAboveAglFt + policy.cloudsBelowFt,
                          text: "\(highest.name): complete by \(number(highest.completeAboveAglFt)) ft AGL (\(policy.cite(highest.source))), plus \(number(policy.cloudsBelowFt)) ft below clouds (\(policy.cite(policy.cloudsBelowSource)))")
        let factor = judge("Room for \(highest.name.lowercased())", periods, core, [limit], isMinimum: true, 0, "ft", zone, source) { Self.ceiling($0) }
        // The rest of the lesson can still be flown.
        return [.init(name: factor.name, value: factor.value, status: factor.status == .unfavorable ? .marginal : factor.status, limit: factor.limit,
                      explanation: [factor.explanation, "The ground in the practice area can be higher than the airport."].compactMap { $0 }.joined(separator: "\n"), data: factor.data)]
    }

    /// The 1-2-3 rule at the place of landing. TEMPO and PROB count, to be on the safe side.
    private func alternate(_ periods: [TafPeriod], _ flight: PlannedFlight, _ station: StationWeather, _ source: String) -> [OutlookFactor] {
        guard let rule = policy.noAlternate, station.airport.id == flight.destination ?? flight.airport else { return [] }
        let arrival = DateInterval(start: flight.end.addingTimeInterval(-3_600), end: flight.end.addingTimeInterval(3_600))
        var isNeeded = false, isUnknown = false
        for period in periods where period.overlaps(arrival) {
            switch Self.ceiling(period) {
            case let .value(feet): if feet < rule.ceilingFt { isNeeded = true }
            case .unknown: if period.isPrevailing { isUnknown = true }
            default: break
            }
            if let miles = period.visibilitySM { if miles < rule.visibilitySM { isNeeded = true } } else if period.isPrevailing { isUnknown = true }
        }
        if (station.taf?.to ?? .distantPast) < arrival.end { isUnknown = true }
        return [.init(name: "IFR alternate", value: isNeeded ? "Needed" : isUnknown ? "Not known" : "Not needed by the forecast", status: isNeeded ? .marginal : isUnknown ? .insufficient : .favorable,
                      limit: "From an hour before to an hour after landing, at least \(number(rule.ceilingFt)) ft and \(number(rule.visibilitySM)) SM (\(policy.cite(rule.source)))",
                      explanation: "Only if the airport has a published instrument approach. Otherwise an alternate is always needed.", data: source)]
    }

    // MARK: The general forecast

    /// Before the airport forecast reaches the flight. Shows trends and never turns the outlook green or red.
    private func guidance(_ station: StationWeather, _ core: DateInterval, _ limits: [Limit]) -> [OutlookFactor] {
        let hours = station.hours.filter { $0.time < core.end && $0.time.addingTimeInterval(3_600) > core.start }
        let source = "National Weather Service general forecast, \(station.airport.id)"
        var found = [OutlookFactor(name: "Ceiling and visibility", value: "Not known yet", status: .insufficient, explanation: "Only the airport forecast has them.")]
        guard !hours.isEmpty else { return found }
        if let strongest = hours.map({ max($0.windSpeedKt ?? 0, $0.gustKt ?? 0) }).max() {
            let limit = limits.min { $0.value < $1.value }, isHigh = limit.map { strongest > $0.value - Self.windBufferKt } ?? false
            found.append(.init(name: "Wind trend", value: "Up to \(number(strongest.rounded())) kt", status: isHigh ? .marginal : .favorable, limit: limit?.text,
                               explanation: isHigh ? "May be close to or over the limit. This is a general forecast and can still change." : nil, data: source))
        }
        if let chance = hours.compactMap(\.thunderPercent).max() {
            found.append(.init(name: "Thunderstorm trend", value: "\(number(chance))%", status: chance >= Self.thunderPercent ? .marginal : .favorable,
                               limit: "This app's own caution from \(number(Self.thunderPercent))%, not a school number", data: source))
        }
        return found
    }

    private func temperature(_ station: StationWeather, _ core: DateInterval) -> OutlookFactor {
        let hours = station.hours.filter { $0.time < core.end && $0.time.addingTimeInterval(3_600) > core.start }
        let rule = policy.temperature, limit = "OU stops flying above \(number(rule.maxHeatIndexF)) °F heat index or below \(number(rule.minWindChillF)) °F wind chill (\(policy.cite(rule.source)))"
        let source = "National Weather Service general forecast, \(station.airport.id)"
        let name = "Heat index and wind chill"
        // One value for each hour, or there is a gap.
        guard let first = hours.first, let last = hours.last, first.time <= core.start, last.time.addingTimeInterval(3_600) >= core.end,
              Double(hours.count) >= last.time.timeIntervalSince(first.time) / 3_600 + 1 else {
            return .init(name: name, value: "Not known", status: .insufficient, limit: limit, explanation: "The general forecast covers about a week, or it could not be downloaded.")
        }
        let temperatures = hours.compactMap(\.tempC).map { $0 * 9 / 5 + 32 }
        let highest = max(temperatures.max() ?? 0, hours.compactMap(\.heatIndexF).max() ?? -200), lowest = min(temperatures.min() ?? 0, hours.compactMap(\.windChillF).min() ?? 200)
        let status: OutlookStatus = highest > rule.maxHeatIndexF || lowest < rule.minWindChillF ? .unfavorable
            : highest > rule.maxHeatIndexF - Self.temperatureBufferF || lowest < rule.minWindChillF + Self.temperatureBufferF ? .marginal : .favorable
        return .init(name: name, value: "\(number(lowest.rounded())) to \(number(highest.rounded())) °F", status: status, limit: limit, data: source)
    }

    /// Before they reach the flight there is nothing to look at, which the manual checks say.
    private func advisories(_ station: StationWeather, _ core: DateInterval, _ flight: PlannedFlight, _ now: Date) -> [OutlookFactor] {
        guard core.start.timeIntervalSince(now) < 12 * 3_600, reaches(station, flight) else { return [] }
        let source = "aviationweather.gov, got \(show(station.retrieved, station.zone, day: true))"
        guard let all = station.advisories, now.timeIntervalSince(station.retrieved) < 3 * 3_600 else {
            return [.init(name: "Advisories", value: "Not known", status: .insufficient, explanation: "SIGMETs and G-AIRMETs could not be downloaded or are over 3 hours old.")]
        }
        let active = all.filter { $0.from < core.end && $0.to > core.start }
        let titles = Set(active.map(\.title)).sorted()
        return [.init(name: "Advisories", value: titles.isEmpty ? "None here" : "\(titles.count) active", status: active.contains(where: \.isSigmet) ? .unfavorable : titles.isEmpty ? .favorable : .marginal,
                      limit: "This app's own caution, not a school number", explanation: titles.isEmpty ? "Within about 25 nm of \(station.airport.id). New ones can come at any time." : titles.joined(separator: "\n"), data: source)]
    }

    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US"))) }

    private func show(_ date: Date, _ zone: TimeZone, day: Bool = false) -> String {
        let format = DateFormatter()
        (format.locale, format.timeZone, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), zone, day ? "EEE h:mm a" : "h:mm a")
        return format.string(from: date)
    }
}

extension TafPeriod {
    /// A report as a period that prevails, so one set of rules judges both.
    init(_ metar: Metar) {
        self.init(from: metar.observed, to: metar.observed.addingTimeInterval(70 * 60))
        label = "Observed"
        (windFromDeg, windSpeedKt, gustKt, windIsVariable) = (metar.windFromDeg, metar.windSpeedKt, metar.gustKt, metar.windIsVariable)
        (visibilitySM, visibilityIsMore) = (metar.visibilitySM, metar.visibilityIsMore ?? false)
        (clouds, weather) = (metar.clouds ?? [], metar.weather)
    }
}
