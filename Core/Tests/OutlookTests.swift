import XCTest
@testable import PerformanceCore

enum Samples {
    /// Westheimer. Runway headings are magnetic: 33, 213, 177 and 357.
    static func airport(_ retrieved: Date, code: String = "KOUN") throws -> Airport {
        try XCTUnwrap(AviationWeather.airport(from: Data(#"[{"icaoId":"\#(code)","name":"NORMAN","source":"FAA","elev":360,"lat":35.2456,"lon":-97.4721,"magdec":"03E","runways":[{"id":"03/21","dimension":"4748x100","surface":"A","alignment":36},{"id":"18/36","dimension":"5199x100","surface":"A","alignment":180}]}]"#.utf8), retrieved: retrieved))
    }

    /// Good weather unless told otherwise. Its time is set by `station`.
    static func period(wind: Double? = 180, _ speed: Double? = 8, gust: Double? = nil, visibility: Double? = 6, more: Bool = true, sky cover: String = "SCT", _ base: Double? = 25_000) -> TafPeriod {
        var period = TafPeriod(from: .distantPast, to: .distantFuture)
        (period.windFromDeg, period.windSpeedKt, period.gustKt) = (wind, speed, gust)
        (period.visibilitySM, period.visibilityIsMore) = (visibility, more)
        period.clouds = [.init(cover: cover, baseFt: base, isThunderstorm: false)]
        return period
    }

    static func station(now: Date, taf: TafPeriod..., from: Date, to: Date, celsius: Double = 10) throws -> StationWeather {
        var station = StationWeather(airport: try airport(now), retrieved: now)
        station.timeZone = "America/Chicago"
        let periods = taf.map { period in
            var period = period
            if period.from == .distantPast { (period.from, period.to) = (from, to) }
            return period
        }
        station.taf = Taf(raw: "", issued: now, from: from, to: to, periods: periods)
        station.hours = (0..<72).map { var hour = ForecastHour(time: now.addingTimeInterval(Double($0) * 3_600)); hour.tempC = celsius; return hour }
        (station.advisories, station.advisoriesUntil) = ([], now.addingTimeInterval(13 * 3_600))
        return station
    }
}

/// Limits come from the school's documents, not from the code: procedures of 8/24/26 p. 22, 30, 31 and 42, supplement of October 2025 p. 24.
final class OutlookTests: XCTestCase {
    /// 9 AM in Norman.
    private let now = ISO8601DateFormatter().date(from: "2026-12-23T15:00:00Z")!
    private var policy: SchoolPolicy!
    private var engine: OutlookEngine!

    override func setUpWithError() throws {
        policy = try SchoolPolicy.bundled()
        engine = OutlookEngine(policy: policy, crosswindLimitKt: try AircraftDataset.bundled().demonstratedCrosswindKt)
    }

    private func hours(_ value: Double) -> Date { now.addingTimeInterval(value * 3_600) }

    private func flight(_ lesson: Lesson = .privateManeuvers, _ rules: FlightRules = .vfr, _ crew: Crew = .dual, start: Double = 3, end: Double = 5) -> PlannedFlight {
        var flight = PlannedFlight(start: hours(start), end: hours(end))
        (flight.lesson, flight.rules, flight.crew, flight.isConfirmed) = (lesson, rules, crew, true)
        return flight
    }

    private func outlook(_ flight: PlannedFlight, _ periods: TafPeriod..., reach: Double = 24, celsius: Double = 10, minimums: [String: PersonalMinimums] = [:], student: Bool? = false,
                         change: (inout StationWeather) -> Void = { _ in }) throws -> FlightOutlook {
        var station = try Samples.station(now: now, taf: periods[0], from: now, to: hours(reach), celsius: celsius)
        station.taf = Taf(raw: "", issued: now, from: now, to: hours(reach), periods: periods.map {
            var period = $0
            if period.from == .distantPast { (period.from, period.to) = (now, hours(reach)) }
            return period
        })
        change(&station)
        return engine.evaluate(flight, weather: ["KOUN": station], minimums: minimums, isStudentPilot: student, now: now)
    }

    private func status(_ outlook: FlightOutlook, _ name: String) -> OutlookStatus? { outlook.factors.first { $0.name == name }?.status }

    func testGoodWeatherIsFavorable() throws {
        let result = try outlook(flight(), Samples.period())
        XCTAssertEqual(result.status, .favorable, "\(result.factors.filter { $0.status != .favorable })")
        XCTAssertNil(result.concern)
        XCTAssertTrue(result.manualChecks.contains { $0.contains("NOTAM") }, "always says what it cannot see")
    }

    func testCeilingLimitsPerKindOfFlight() throws {
        // At the limit is allowed but close, below it is not.
        for (kind, limit) in [(flight(), 1_500.0), (flight(.pattern, .vfr, .solo), 1_500), (flight(.privateManeuvers, .vfr, .solo), 2_500), (flight(.crossCountry, .vfr, .solo), 2_500), (flight(.approaches, .ifr), 600), (flight(.approaches), 1_000)] {
            XCTAssertEqual(status(try outlook(kind, Samples.period(visibility: 15, more: false, sky: "BKN", limit)), "Ceiling"), .marginal, "\(limit)")
            let below = try outlook(kind, Samples.period(visibility: 15, more: false, sky: "BKN", limit - 100))
            XCTAssertEqual(status(below, "Ceiling"), .unfavorable, "\(limit)")
            XCTAssertEqual(below.status, .unfavorable)
        }
    }

    func testVisibilityLimits() throws {
        XCTAssertEqual(status(try outlook(flight(), Samples.period(visibility: 2, more: false)), "Visibility"), .unfavorable)
        XCTAssertEqual(status(try outlook(flight(.pattern, .vfr, .solo), Samples.period(visibility: 5, more: false)), "Visibility"), .favorable)
        XCTAssertEqual(status(try outlook(flight(.privateManeuvers, .vfr, .solo), Samples.period(visibility: 4, more: false)), "Visibility"), .unfavorable)
        // "More than 6" does not prove the 10 miles a solo cross-country needs.
        let result = try outlook(flight(.crossCountry, .vfr, .solo), Samples.period())
        XCTAssertEqual(status(result, "Visibility"), .insufficient)
        XCTAssertEqual(result.status, .insufficient)
    }

    func testWindLimitsIncludeGusts() throws {
        XCTAssertEqual(status(try outlook(flight(.pattern, .vfr, .solo), Samples.period(15, gust: 26)), "Wind and gusts"), .unfavorable) // solo 25
        XCTAssertEqual(status(try outlook(flight(.pattern), Samples.period(15, gust: 26)), "Wind and gusts"), .favorable) // dual 35
        XCTAssertEqual(status(try outlook(flight(), Samples.period(22, gust: 36)), "Wind and gusts"), .unfavorable)
        XCTAssertEqual(status(try outlook(flight(), Samples.period(10, gust: 26)), "Gust spread"), .unfavorable) // 16, the limit is 15
        // 270° true against 216° true: 22 × sin 54° = 17.8, over the 17 kt. 20 × sin 54° = 16.2.
        XCTAssertEqual(status(try outlook(flight(), Samples.period(wind: 270, 22)), "Crosswind with gusts"), .unfavorable)
        XCTAssertEqual(status(try outlook(flight(), Samples.period(wind: 270, 20)), "Crosswind with gusts"), .marginal)
        // From a variable direction all of it may be crosswind.
        var variable = Samples.period(wind: nil, 18)
        variable.windIsVariable = true
        XCTAssertEqual(status(try outlook(flight(), variable), "Crosswind with gusts"), .unfavorable)
    }

    func testTemporaryAndNeighboringHoursAreYellow() throws {
        var bad = Samples.period(sky: "OVC", 800)
        (bad.from, bad.to, bad.isPrevailing, bad.label) = (hours(3), hours(4), false, "TEMPO")
        XCTAssertEqual(status(try outlook(flight(), Samples.period(), bad), "Ceiling"), .marginal)
        var early = Samples.period(), late = Samples.period(sky: "OVC", 800)
        (early.from, early.to, late.from, late.to) = (now, hours(5.5), hours(5.5), hours(24))
        XCTAssertEqual(status(try outlook(flight(), early, late), "Ceiling"), .marginal, "half an hour after landing")
        (early.to, late.from) = (hours(4.5), hours(4.5))
        XCTAssertEqual(status(try outlook(flight(), early, late), "Ceiling"), .unfavorable, "good at the start does not help")
    }

    func testMissingIsNeverGoodAndNeverHidesAProblem() throws {
        let noCeiling = try outlook(flight(), Samples.period(sky: "BKN", nil))
        XCTAssertEqual(noCeiling.status, .insufficient)
        let both = try outlook(flight(), Samples.period(20, gust: 40, sky: "BKN", nil))
        XCTAssertEqual(both.status, .unfavorable)
        XCTAssertEqual(both.concern?.name, "Wind and gusts")
        XCTAssertEqual(try outlook(flight(), Samples.period(), reach: 4).status, .insufficient, "forecast ends during the flight")
        XCTAssertEqual(engine.evaluate(flight(), weather: [:], minimums: [:], isStudentPilot: false, now: now).status, .insufficient)
        XCTAssertEqual(try outlook(flight(), Samples.period()) { $0.taf = nil }.status, .insufficient)
        XCTAssertEqual(try outlook(flight(), Samples.period()) { $0.advisories = nil }.status, .insufficient)
        XCTAssertEqual(try outlook(flight(), Samples.period()) { $0.hours = [] }.status, .insufficient)
        XCTAssertEqual(try outlook(flight(), Samples.period()) { $0.hours.removeAll { $0.time == self.hours(4) } }.status, .insufficient, "a gap in the middle")
        var unconfirmed = flight()
        (unconfirmed.crew, unconfirmed.isConfirmed) = (nil, false)
        let open = try outlook(unconfirmed, Samples.period())
        XCTAssertEqual(open.status, .insufficient)
        XCTAssertEqual(status(open, "Ceiling"), .insufficient, "no limit is known")
    }

    func testBeforeTheAirportForecastItNeverTurnsGreenOrRed() throws {
        let result = try outlook(flight(start: 40, end: 42), Samples.period()) { station in
            for index in station.hours.indices { (station.hours[index].windSpeedKt, station.hours[index].gustKt) = (30, 45) }
        }
        XCTAssertEqual(result.status, .insufficient)
        XCTAssertEqual(status(result, "Wind trend"), .marginal)
        XCTAssertTrue(result.manualChecks.contains { $0.contains("not out yet") })
    }

    func testTemperatureLimits() throws {
        for (celsius, expected) in [(41.0, OutlookStatus.unfavorable), (39, .marginal), (30, .favorable), (-16, .marginal), (-18, .unfavorable)] { // 105.8, 102.2, 86, 3.2 and -0.4 °F
            XCTAssertEqual(status(try outlook(flight(), Samples.period(), celsius: celsius), "Heat index and wind chill"), expected, "\(celsius)")
        }
        XCTAssertEqual(status(try outlook(flight(), Samples.period()) { $0.hours[4].windChillF = -1 }, "Heat index and wind chill"), .unfavorable)
    }

    func testSchoolHours() throws {
        // 9 AM plus 14 is 11 PM.
        XCTAssertEqual(status(try outlook(flight(start: 13, end: 14.9), Samples.period()), "School hours"), .favorable)
        XCTAssertEqual(status(try outlook(flight(start: 14.5, end: 15.5), Samples.period()), "School hours"), .unfavorable, "no takeoff after 11 PM")
        XCTAssertEqual(status(try outlook(flight(start: 13, end: 15.5), Samples.period()), "School hours"), .marginal, "dual should be back by midnight")
        XCTAssertEqual(status(try outlook(flight(start: 13, end: 17.5), Samples.period()), "School hours"), .unfavorable, "dual, 2:30 AM")
        XCTAssertEqual(status(try outlook(flight(.pattern, .vfr, .solo, start: 13, end: 15.5), Samples.period()), "School hours"), .unfavorable, "solo by midnight")
        XCTAssertEqual(status(try outlook(flight(start: 19, end: 21), Samples.period()), "School hours"), .marginal, "4 AM is not covered")
    }

    func testStudentPilotSunset() throws {
        // Sunset in Norman on this day is 5:23 PM (U.S. Naval Observatory), 8.38 hours after `now`.
        let late = flight(.pattern, .vfr, .solo, start: 7, end: 9)
        XCTAssertEqual(status(try outlook(late, Samples.period(), student: true), "Sunset"), .unfavorable)
        XCTAssertNil(status(try outlook(late, Samples.period(), student: false), "Sunset"))
        XCTAssertEqual(status(try outlook(late, Samples.period(), student: nil), "Sunset"), .insufficient)
        XCTAssertEqual(status(try outlook(flight(.pattern, .vfr, .solo), Samples.period(), student: true), "Sunset"), .favorable)
    }

    func testPersonalMinimumsAddToTheSchools() throws {
        var own = PersonalMinimums()
        (own.ceilingFt, own.windKt) = (4_000, 12)
        let strict = try outlook(flight(), Samples.period(13, sky: "BKN", 3_900), minimums: ["dual": own, "solo": PersonalMinimums()])
        XCTAssertEqual(status(strict, "Ceiling"), .unfavorable)
        XCTAssertEqual(status(strict, "Wind and gusts"), .unfavorable)
        own.ceilingFt = 500
        XCTAssertEqual(status(try outlook(flight(), Samples.period(sky: "BKN", 1_400), minimums: ["dual": own]), "Ceiling"), .unfavorable, "cannot loosen the school's")
    }

    func testAlternateRule() throws {
        // 14 CFR 91.169(b): from 1 hour before to 1 hour after, 2,000 ft and 3 miles.
        XCTAssertEqual(status(try outlook(flight(.approaches, .ifr), Samples.period(sky: "OVC", 2_000)), "IFR alternate"), .favorable)
        XCTAssertEqual(status(try outlook(flight(.approaches, .ifr), Samples.period(sky: "OVC", 1_900)), "IFR alternate"), .marginal)
        XCTAssertNil(status(try outlook(flight(), Samples.period(sky: "OVC", 1_900)), "IFR alternate"))
    }

    func testStallsNeedRoomBelowClouds() throws {
        // Complete by 3,000 ft AGL (supplement p. 65) and 500 ft below clouds (91.155).
        XCTAssertEqual(status(try outlook(flight(.commercialManeuvers), Samples.period(sky: "BKN", 3_400)), "Room for accelerated stalls"), .marginal)
        XCTAssertEqual(status(try outlook(flight(.commercialManeuvers), Samples.period(sky: "BKN", 3_500)), "Room for accelerated stalls"), .favorable)
    }

    func testHazardsAndAdvisories() throws {
        var storm = Samples.period()
        storm.weather = "+RA VCTS"
        XCTAssertEqual(status(try outlook(flight(), storm), "Weather hazards"), .marginal)
        storm.weather = "+TSRA BR"
        XCTAssertEqual(status(try outlook(flight(), storm), "Weather hazards"), .unfavorable)
        let ice = Advisory(kind: "G-AIRMET", hazard: "ICE", from: hours(2), to: hours(4), detail: nil), later = Advisory(kind: "SIGMET", hazard: "CONVECTIVE", from: hours(6), to: hours(8), detail: nil)
        XCTAssertEqual(status(try outlook(flight(), Samples.period()) { $0.advisories = [ice, later] }, "Advisories"), .marginal)
        XCTAssertEqual(status(try outlook(flight(start: 6, end: 7), Samples.period()) { $0.advisories = [ice, later] }, "Advisories"), .unfavorable)
    }

    func testObservationCountsJustBeforeTheFlight() throws {
        let fog = Metar(station: "KOUN", raw: "", observed: now, tempC: 5, altimeterInHg: 30, windSpeedKt: 0, gustKt: nil, windFromDeg: 0, visibilitySM: 1, visibilityIsMore: false,
                        clouds: [.init(cover: "OVC", baseFt: 200, isThunderstorm: false)])
        XCTAssertEqual(status(try outlook(flight(start: 0.5, end: 2), Samples.period()) { $0.metar = fog }, "Ceiling"), .unfavorable)
        XCTAssertEqual(status(try outlook(flight(start: 4, end: 6), Samples.period()) { $0.metar = fog }, "Ceiling"), .favorable, "an observation is not a forecast")
    }

    func testHistoryKeepsChangesOnly() throws {
        var planned = flight()
        let good = try outlook(planned, Samples.period()), bad = try outlook(planned, Samples.period(sky: "OVC", 400))
        for (index, result) in [good, good, bad].enumerated() { planned.record(result, at: hours(Double(index))) }
        XCTAssertEqual(planned.history.map(\.status), [.favorable, .unfavorable])
        XCTAssertEqual(planned.history.last?.concern, "Ceiling")
    }

    func testSunTimes() throws {
        // U.S. Naval Observatory for 35.2456, -97.4721.
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Chicago")), read = ISO8601DateFormatter()
        for (day, rise, set) in [("2026-12-24T18:00:00Z", "2026-12-24T07:36:00-06:00", "2026-12-24T17:23:00-06:00"),
                                 ("2026-06-21T18:00:00Z", "2026-06-21T06:16:00-05:00", "2026-06-21T20:48:00-05:00"),
                                 ("2026-03-20T18:00:00Z", "2026-03-20T07:33:00-05:00", "2026-03-20T19:42:00-05:00")] {
            let sun = try XCTUnwrap(Sun.times(on: read.date(from: day)!, latitude: 35.2456, longitude: -97.4721, zone: zone))
            XCTAssertEqual(sun.rise.timeIntervalSince(read.date(from: rise)!), 0, accuracy: 60, day)
            XCTAssertEqual(sun.set.timeIntervalSince(read.date(from: set)!), 0, accuracy: 60, day)
        }
    }

    // MARK: The risk form

    func testFratTotalsAndColors() throws {
        let frat = policy.frat, best = Dictionary(uniqueKeysWithValues: frat.rows.map { ($0.id, 1) })
        XCTAssertEqual(frat.rows.count, 22)
        XCTAssertEqual(frat.score(best, crew: .dual), .init(total: 22, unanswered: 0, fives: [], level: .normal, mustDiscuss: []))
        var answers = best
        answers["notams"] = 5
        XCTAssertEqual(frat.score(answers, crew: .dual).level, .yellow, "one five, only 26 points")
        answers["rest"] = 5
        XCTAssertEqual(frat.score(answers, crew: .dual).level, .red, "two fives, only 30 points")
        XCTAssertEqual(frat.score(["health": 5], crew: .dual).level, .yellow, "says so before the form is complete")
        XCTAssertEqual(frat.score([:], crew: .dual).level, .incomplete)
        // Threes in some rows: 22 + 2 × rows is 44, 46, 50 and 52.
        for (threes, level) in [(11, Frat.Level.normal), (12, .yellow), (14, .yellow), (15, .red)] {
            let mixed = Dictionary(uniqueKeysWithValues: frat.rows.enumerated().map { ($1.id, $0 < threes ? 3 : 1) })
            XCTAssertEqual(frat.score(mixed, crew: .dual).level, level, "\(threes)")
        }
        XCTAssertEqual(frat.score(["destination": 4], crew: .solo).mustDiscuss.count, 1)
    }

    func testFratSuggestsOnlyWhatTheFormPrints() throws {
        let frat = policy.frat
        func points(_ row: String, _ measure: Frat.Measure, _ value: Double) -> Int? {
            frat.draft(for: flight(), evidence: [measure: .init(value: value, text: "", source: "")], zone: policy.zone, at: now).entries.first { $0.id == row }?.suggestion?.points
        }
        XCTAssertEqual([500, 1_000, 2_000, 3_000, 5_000, 12_000].map { points("ceiling", .ceilingFt, $0) }, [5, 4, 4, 3, 2, 1])
        XCTAssertEqual([2_500, 4_500, 9_500].map { points("ceiling", .ceilingFt, $0) }, [nil, nil, nil], "gaps in the form")
        XCTAssertEqual([5, 6, 10, 11, 16, 17].map { points("crosswind", .crosswindKt, $0) }, [1, 3, 3, nil, nil, 5])
        XCTAssertEqual([9, 15, 18, 25, 31].map { points("winds", .windKt, $0) }, [1, 2, 3, 4, 5])
        XCTAssertNil(points("heat", .heatIndexF, 105))
        XCTAssertEqual([49, 50, 99, 100, 150, 151, 200, 201].map { points("hoursInType", .typeHours, $0) }, [5, 4, 4, 3, 3, 2, 2, 1])
        XCTAssertEqual([4, 5, 9, 10, 14, 15, 20, 21].map { points("last90", .last90Hours, $0) }, [5, 4, 4, 3, 3, 2, 2, 1])
        XCTAssertEqual([19, 20, 99, 100, 250, 251, 500, 501].map { points("totalTime", .totalHours, $0) }, [5, 4, 4, 3, 3, 2, 2, 1])
        XCTAssertEqual([1, 11, 12, 13, 15, 37, 40, 75].map { points("variant", .crimson, $0) }, [1, 1, nil, 1, nil, 3, 3, 2], "only the numbers printed on the form")
        XCTAssertNil(points("health", .crew, 1), "never about the pilot")
    }

    func testFratValuesFromTheForecast() throws {
        let station = try Samples.station(now: now, taf: Samples.period(wind: 270, 10, visibility: 4, more: false, sky: "BKN", 2_800), from: now, to: hours(24))
        var state = AppState()
        state.stationWeather = ["KOUN": station]
        func found(_ flight: PlannedFlight) -> [Frat.Measure: Double] { Frat.evidence(for: flight, state: state, fleet: nil, at: now).mapValues(\.value) }
        let values = found(flight())
        XCTAssertEqual(values[.visibilitySM], 4)
        XCTAssertEqual(values[.ceilingFt], 2_800)
        XCTAssertEqual(values[.crosswindKt], 9) // 10 × sin 54° = 8.1, rounded up
        XCTAssertEqual(values[.category], 2) // MVFR
        XCTAssertEqual(values[.day], 1)
        XCTAssertEqual(values[.heatIndexF], 50)
        let night = found(flight(start: 10, end: 12))
        XCTAssertNil(night[.day], "the moon is for the pilot to look up")
        XCTAssertNil(found(flight(start: 30, end: 32))[.ceilingFt])
    }

    func testEveryRuleHasASourcePage() throws {
        XCTAssertEqual(policy.verification, .unverified)
        XCTAssertEqual(policy.practiceAreas.map(\.number), Array(1...21))
        XCTAssertEqual(policy.approvedAirports.count, 84) // 52 in Oklahoma, 1, 15, 4, 8 and 4 in the other states
        XCTAssertEqual(policy.approvedAirport("KCHK")?.hasFuel, true)
        XCTAssertNil(policy.approvedAirport("KDFW"))
        for source in policy.rules.map(\.source) + policy.maneuvers.map(\.source) + policy.minimums.values.map(\.source) {
            XCTAssertNotNil(policy.documents[source.document])
            XCTAssertTrue(source.page != nil || source.document == "regulations")
        }
    }
}
