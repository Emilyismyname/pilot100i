import Foundation

/// The sky as far as a ceiling goes.
public enum Sky: Equatable, Sendable {
    /// The forecast does not say.
    case unknown
    case noCeiling
    case ceiling(Double)
}

/// One stretch of an airport forecast. Nil means the forecast says nothing about it, which is never the same as good.
public struct TafPeriod: Codable, Equatable, Sendable {
    public struct Cloud: Codable, Equatable, Sendable {
        public let cover: String
        /// Above the airport.
        public let baseFt: Double?
        public let isThunderstorm: Bool
    }
    public var from, to: Date
    /// Expected most of the time. False for TEMPO and PROB, which only add to what prevails.
    public var isPrevailing = true
    /// "TEMPO" or "30% chance". Nil when it prevails.
    public var label: String?
    public var windFromDeg, windSpeedKt, gustKt: Double?
    public var windIsVariable = false
    public var visibilitySM: Double?
    /// The forecast only says "more than" this.
    public var visibilityIsMore = false
    public var clouds: [Cloud] = []
    public var weather: String?
    public var hasWindShear = false

    /// The lowest broken or overcast layer, or how far one can see up into an obscured sky.
    public var sky: Sky {
        let bases = clouds.filter { ["BKN", "OVC", "OVX"].contains($0.cover) }
        if bases.contains(where: { $0.baseFt == nil }) || clouds.isEmpty { return .unknown }
        return bases.compactMap(\.baseFt).min().map(Sky.ceiling) ?? .noCeiling
    }

    public func overlaps(_ span: DateInterval) -> Bool { from < span.end && to > span.start }
}

/// An official airport forecast, usually for the next 24 to 30 hours.
public struct Taf: Codable, Equatable, Sendable {
    public let raw: String
    public let issued, from, to: Date
    /// Prevailing periods follow each other. TEMPO and PROB lie on top of them.
    public let periods: [TafPeriod]
}

/// One hour of the National Weather Service's general forecast. It has no ceiling and no aviation visibility.
public struct ForecastHour: Codable, Equatable, Identifiable, Sendable {
    public let time: Date
    public var tempC, windFromDeg, windSpeedKt, gustKt, heatIndexF, windChillF, thunderPercent, rainPercent, cloudPercent: Double?
    public var id: Date { time }
}

/// A G-AIRMET or SIGMET over or within about 25 nm of the airport.
public struct Advisory: Codable, Hashable, Sendable {
    public let kind, hazard: String
    public let from, to: Date
    public let detail: String?

    public var isSigmet: Bool { kind == "SIGMET" }
    public var title: String {
        let names = ["ICE": "icing", "TURB-LO": "low-level turbulence", "TURB": "turbulence", "LLWS": "low-level wind shear", "IFR": "ceiling below 1,000 ft or visibility below 3 SM",
                     "MT_OBSC": "mountain obscuration", "SFC_WND": "surface wind over 30 kt", "CONVECTIVE": "thunderstorms"]
        return "\(kind), \(names[hazard] ?? hazard.lowercased())"
    }
}

/// Everything downloaded for one airport. Kept for use without a connection, always with its times.
public struct StationWeather: Codable, Equatable, Sendable {
    public var airport: Airport
    public var metar: Metar?
    public var taf: Taf?
    public var hours: [ForecastHour] = []
    /// Nil when the advisories could not be downloaded.
    public var advisories: [Advisory]?
    /// How far the G-AIRMETs reach, up to about 12 hours.
    public var advisoriesUntil: Date?
    public var timeZone: String?
    public var retrieved: Date
    /// What could not be downloaded this time.
    public var missing: [String] = []

    public init(airport: Airport, retrieved: Date) { (self.airport, self.retrieved) = (airport, retrieved) }

    public func hour(at date: Date) -> ForecastHour? { hours.first { $0.time <= date && date < $0.time.addingTimeInterval(3_600) } }
    public var zone: TimeZone { timeZone.flatMap { TimeZone(identifier: $0) } ?? .current }
}

extension Airport {
    /// The runway with the most headwind. Says nothing about which runway is in use or open.
    public func bestRunway(windFromDeg: Double) -> Runway? {
        runways.compactMap { runway -> (Runway, Double)? in
            guard let heading = runway.magneticDeg,
                  let wind = try? Wind.components(runwayMagneticDeg: heading, windFromDeg: windFromDeg, windReference: .trueNorth, variationEastDeg: variationEastDeg, speedKt: 10)
            else { return nil }
            return (runway, wind.headwindKt)
        }.max { $0.1 < $1.1 }?.0
    }

    /// Crosswind on that runway. From a variable wind it is the whole wind. Nil without runway headings.
    func bestCrosswind(windFromDeg: Double?, isVariable: Bool, speedKt: Double) -> (kt: Double, runway: String?)? {
        guard runways.contains(where: { $0.magneticDeg != nil }) else { return nil }
        if speedKt == 0 { return (0, nil) }
        guard let windFromDeg else { return isVariable ? (speedKt, nil) : nil }
        guard let runway = bestRunway(windFromDeg: windFromDeg), let heading = runway.magneticDeg,
              let wind = try? Wind.components(runwayMagneticDeg: heading, windFromDeg: windFromDeg, windReference: .trueNorth, variationEastDeg: variationEastDeg, speedKt: speedKt)
        else { return nil }
        return (abs(wind.crosswindKt), runway.name)
    }
}

extension AviationWeather {
    public static func tafURL(_ code: String) throws -> URL { try url("taf", code) }
    public static let gairmetURL = URL(string: "https://aviationweather.gov/api/data/gairmet?format=json&fore=all")! // without "all" only the current picture comes
    public static let sigmetURL = URL(string: "https://aviationweather.gov/api/data/airsigmet?format=json")!

    /// Nil when there is no forecast for this airport.
    public static func taf(from data: Data) throws -> Taf? {
        struct Record: Decodable {
            struct Cloud: Decodable { let cover: String, base: Double?, type: String? }
            struct Group: Decodable {
                let timeFrom, timeTo: TimeInterval, timeBec: TimeInterval?, fcstChange: String?, probability: Double?
                let wdir: WindDirection?, wspd, wgst: Double?, wshearHgt: Double?, visib: Visibility?, vertVis: Double?, wxString: String?, clouds: [Cloud]?
            }
            let rawTAF, issueTime: String, validTimeFrom, validTimeTo: TimeInterval, fcsts: [Group]
        }
        guard let record = try (decode(data) as [Record]).first else { return nil }
        guard let issued = time(record.issueTime) else { throw PerformanceError.invalid("The airport forecast has no readable time.") }
        var periods: [TafPeriod] = [], prevailing: TafPeriod?
        for group in record.fcsts {
            var period = TafPeriod(from: Date(timeIntervalSince1970: group.timeFrom), to: Date(timeIntervalSince1970: group.timeTo))
            (period.windFromDeg, period.windIsVariable) = (group.wdir?.degrees, group.wdir != nil && group.wdir?.degrees == nil)
            (period.windSpeedKt, period.gustKt) = (group.wspd, group.wgst)
            (period.visibilitySM, period.visibilityIsMore) = (group.visib?.miles, group.visib?.isMore ?? false)
            period.clouds = (group.clouds ?? []).map {
                .init(cover: $0.cover, baseFt: $0.cover == "OVX" ? group.vertVis : $0.base, isThunderstorm: $0.type == "CB")
            }
            period.weather = group.wxString
            period.hasWindShear = group.wshearHgt != nil
            if let chance = group.probability {
                (period.isPrevailing, period.label) = (false, "\(Int(chance))% chance")
            } else if group.fcstChange == "TEMPO" {
                (period.isPrevailing, period.label) = (false, "TEMPO")
            } else if group.fcstChange == "BECMG", let before = prevailing {
                // Only what changes is written. During the change either can be true, so the old one stays until it is complete.
                if group.wspd == nil { (period.windFromDeg, period.windIsVariable, period.windSpeedKt, period.gustKt) = (before.windFromDeg, before.windIsVariable, before.windSpeedKt, before.gustKt) }
                if period.visibilitySM == nil { (period.visibilitySM, period.visibilityIsMore) = (before.visibilitySM, before.visibilityIsMore) }
                if period.clouds.isEmpty { period.clouds = before.clouds }
                if period.weather == nil { period.weather = before.weather }
                if let complete = group.timeBec, let index = periods.lastIndex(where: \.isPrevailing) {
                    periods[index].to = max(periods[index].to, Date(timeIntervalSince1970: complete))
                }
            }
            if period.isPrevailing { prevailing = period }
            periods.append(period)
        }
        return Taf(raw: record.rawTAF, issued: issued, from: Date(timeIntervalSince1970: record.validTimeFrom),
                   to: Date(timeIntervalSince1970: record.validTimeTo), periods: periods)
    }

    /// A direction in degrees, or the letters VRB.
    struct WindDirection: Decodable {
        let degrees: Double?
        init(from decoder: Decoder) throws { degrees = try? decoder.singleValueContainer().decode(Double.self) }
    }

    /// A number, or text such as "6+". Empty text means nothing was forecast.
    struct Visibility: Decodable {
        let miles: Double?
        let isMore: Bool
        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let number = try? value.decode(Double.self) { (miles, isMore) = (number, false); return }
            let text = (try? value.decode(String.self)) ?? ""
            (miles, isMore) = (Double(text.filter { $0 != "+" }), text.hasSuffix("+"))
        }
    }

    static func time(_ text: String) -> Date? {
        let format = ISO8601DateFormatter()
        if let date = format.date(from: text) { return date }
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return format.date(from: text)
    }

    /// The advisories whose area covers the airport or a point 25 nm north, east, south or west of it.
    public static func advisories(gairmets: Data, sigmets: Data, near airport: Airport) throws -> (found: [Advisory], until: Date)? {
        struct Point: Decodable {
            let lat, lon: Double
            enum Keys: CodingKey { case lat, lon }
            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: Keys.self)
                func number(_ key: Keys) throws -> Double {
                    if let value = try? values.decode(Double.self, forKey: key) { return value }
                    guard let value = Double(try values.decode(String.self, forKey: key)) else { throw PerformanceError.invalid("Unreadable position.") }
                    return value
                }
                (lat, lon) = (try number(.lat), try number(.lon))
            }
        }
        struct Gairmet: Decodable { let validTime, hazard: String, geometryType, due_to: String?, coords: [Point]? }
        struct Sigmet: Decodable { let validTimeFrom, validTimeTo: TimeInterval, airSigmetType, hazard: String, rawAirSigmet: String?, coords: [Point]? }
        guard let latitude = airport.latitude, let longitude = airport.longitude else { return nil }
        let north = 25.0 / 60, east = north / cos(latitude * .pi / 180)
        let points = [(latitude, longitude), (latitude + north, longitude), (latitude - north, longitude), (latitude, longitude + east), (latitude, longitude - east)]
        func covers(_ area: [Point]?) -> Bool {
            guard let area, area.count > 2 else { return false }
            return points.contains { lat, lon in
                var inside = false, previous = area[area.count - 1]
                for corner in area {
                    if (corner.lat > lat) != (previous.lat > lat), lon < (previous.lon - corner.lon) * (lat - corner.lat) / (previous.lat - corner.lat) + corner.lon { inside.toggle() }
                    previous = corner
                }
                return inside
            }
        }
        // Each G-AIRMET is a picture of one moment, three hours apart. It stands for the time halfway to its neighbours.
        let pictures: [Gairmet] = try decode(gairmets)
        guard let last = pictures.compactMap({ time($0.validTime) }).max() else { return nil }
        let fromGairmets = pictures.compactMap { item -> Advisory? in
            guard !["FZLVL", "M_FZLVL", "TURB-HI"].contains(item.hazard), item.geometryType != "LINE", covers(item.coords), let valid = time(item.validTime) else { return nil }
            return Advisory(kind: "G-AIRMET", hazard: item.hazard, from: valid.addingTimeInterval(-5_400), to: valid.addingTimeInterval(5_400), detail: item.due_to)
        }
        let fromSigmets = try (decode(sigmets) as [Sigmet]).filter { covers($0.coords) }.map {
            Advisory(kind: $0.airSigmetType, hazard: $0.hazard, from: Date(timeIntervalSince1970: $0.validTimeFrom), to: Date(timeIntervalSince1970: $0.validTimeTo), detail: $0.rawAirSigmet)
        }
        return (fromSigmets + fromGairmets, last.addingTimeInterval(5_400))
    }
}

/// Winds and temperatures aloft for one flight, in the way briefings write them: "2715+08" is from 270° at 15 kt, 8 °C.
public struct AloftForecast: Codable, Equatable, Sendable {
    public let airport: String
    /// The full hour in which the flight starts.
    public let time: Date
    public let retrieved: Date
    /// By level: "030", "060", "090".
    public let levels: [String: String]

    /// False once the flight was moved.
    public func fits(_ flight: PlannedFlight) -> Bool { airport == flight.airport && time <= flight.start && flight.start < time.addingTimeInterval(3_600) }
}

/// Open-Meteo hands out the government's weather models. Free for private apps that name it, no account. Not an official briefing.
/// The official tables for the U.S. ended on 2026-11-03.
public enum WindsAloft {
    public static let levels = ["030", "060", "090"]
    private static let pressures = [1_000, 950, 925, 900, 850, 800, 750, 700, 650]

    public static func url(_ airport: Airport, at start: Date) -> URL? {
        guard let latitude = airport.latitude, let longitude = airport.longitude else { return nil }
        let format = DateFormatter()
        (format.locale, format.timeZone, format.dateFormat) = (Locale(identifier: "en_US_POSIX"), TimeZone.gmt, "yyyy-MM-dd'T'HH:00")
        let hour = format.string(from: start), layers = pressures.flatMap { level in ["wind_speed", "wind_direction", "temperature", "geopotential_height"].map { "\($0)_\(level)hPa" } }
        return URL(string: String(format: "https://api.open-meteo.com/v1/gfs?latitude=%.4f&longitude=%.4f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
            + "&wind_speed_unit=kn&timeformat=unixtime&start_hour=\(hour)&end_hour=\(hour)&hourly=\(layers.joined(separator: ","))")
    }

    /// Between two of the model's levels, by their height. A level it does not reach, or within 1,500 ft of the ground, stays empty.
    public static func forecast(from data: Data, for airport: Airport, at start: Date, retrieved: Date) throws -> AloftForecast {
        struct Answer: Decodable { let hourly_units: [String: String], hourly: [String: [Double?]] }
        let unreadable = PerformanceError.invalid("Open-Meteo sent something this app cannot read.")
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data), let seconds = answer.hourly["time"]?.compactMap({ $0 }).first else { throw unreadable }
        let time = Date(timeIntervalSince1970: seconds)
        guard time <= start, start < time.addingTimeInterval(3_600) else { throw unreadable }
        func value(_ name: String, _ level: Int, _ unit: String) throws -> Double? {
            let key = "\(name)_\(level)hPa"
            // Another unit than expected would give wrong numbers without anyone noticing.
            guard answer.hourly_units[key] == unit else { throw unreadable }
            return answer.hourly[key]?.compactMap { $0 }.first
        }
        var points: [(ft: Double, east: Double, north: Double, celsius: Double)] = []
        for level in pressures {
            guard let meters = try value("geopotential_height", level, "m"), let from = try value("wind_direction", level, "°"),
                  let speed = try value("wind_speed", level, "kn"), let celsius = try value("temperature", level, "°C") else { continue }
            points.append((meters / 0.3048, speed * sin(from * .pi / 180), speed * cos(from * .pi / 180), celsius))
        }
        points.sort { $0.ft < $1.ft }
        var found: [String: String] = [:]
        for level in levels {
            guard let hundreds = Double(level), hundreds * 100 >= airport.elevationFt + 1_500 else { continue }
            func read(_ part: (Int) -> Double) -> Double? { try? interpolate(hundreds * 100, points.indices.map { (points[$0].ft, part($0)) }, input: "Altitude", unit: "ft") }
            guard let east = read({ points[$0].east }), let north = read({ points[$0].north }), let celsius = read({ points[$0].celsius }) else { continue }
            found[level] = text(fromDeg: atan2(east, north) * 180 / .pi, speedKt: hypot(east, north), celsius: celsius)
        }
        guard !found.isEmpty else { throw unreadable }
        return AloftForecast(airport: airport.id, time: time, retrieved: retrieved, levels: found)
    }

    /// Light and variable is 9900. From 100 kt on, 50 is added to the direction. Nil from 200 kt, which this cannot write.
    static func text(fromDeg: Double, speedKt: Double, celsius: Double) -> String? {
        let speed = Int(speedKt.rounded()), temperature = String(format: "%+03d", Int(celsius.rounded()))
        guard speed < 200 else { return nil }
        if speed < 5 { return "9900" + temperature }
        let tens = (Int((fromDeg / 10).rounded()) + 35) % 36 + 1 // 1 to 36, north is 36
        return String(format: "%02d%02d", tens + (speed >= 100 ? 50 : 0), speed % 100) + temperature
    }
}

/// The National Weather Service's general forecast for the next week, api.weather.gov. Free, no account.
public enum GeneralForecast {
    public static func pointURL(_ airport: Airport) -> URL? {
        guard let latitude = airport.latitude, let longitude = airport.longitude else { return nil }
        return URL(string: String(format: "https://api.weather.gov/points/%.4f,%.4f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude))
    }

    /// Where this place's forecast is, and its time zone.
    public static func place(from data: Data) throws -> (url: URL, timeZone: String?) {
        struct Answer: Decodable { struct Properties: Decodable { let forecastGridData: String, timeZone: String? }; let properties: Properties }
        let answer = try read(Answer.self, data).properties
        guard let url = URL(string: answer.forecastGridData), url.scheme == "https", url.host() == "api.weather.gov" else { throw unreadable }
        return (url, answer.timeZone)
    }

    public static func hours(from data: Data) throws -> [ForecastHour] {
        struct Layer: Decodable { struct Value: Decodable { let validTime: String, value: Double? }; let uom: String?, values: [Value] }
        struct Answer: Decodable {
            struct Properties: Decodable {
                let temperature: Layer, windDirection, windSpeed, windGust, heatIndex, windChill, probabilityOfThunder, probabilityOfPrecipitation, skyCover: Layer?
            }
            let properties: Properties
        }
        let layers = try read(Answer.self, data).properties
        var hours: [Date: ForecastHour] = [:]
        func add(_ layer: Layer?, _ path: WritableKeyPath<ForecastHour, Double?>, unit: String? = nil, _ convert: (Double) -> Double = { $0 }) throws {
            guard let layer else { return }
            // Another unit than expected would give wrong numbers without anyone noticing.
            if let unit, !layer.values.isEmpty, layer.uom != "wmoUnit:\(unit)" { throw unreadable }
            for entry in layer.values {
                guard let value = entry.value, let (start, count) = span(entry.validTime) else { continue }
                for index in 0..<count {
                    let time = start.addingTimeInterval(Double(index) * 3_600)
                    hours[time, default: ForecastHour(time: time)][keyPath: path] = convert(value)
                }
            }
        }
        let fahrenheit = { (celsius: Double) in celsius * 9 / 5 + 32 }, knots = { (kmh: Double) in kmh / 1.852 }
        try add(layers.temperature, \.tempC, unit: "degC")
        try add(layers.windDirection, \.windFromDeg)
        try add(layers.windSpeed, \.windSpeedKt, unit: "km_h-1", knots)
        try add(layers.windGust, \.gustKt, unit: "km_h-1", knots)
        try add(layers.heatIndex, \.heatIndexF, unit: "degC", fahrenheit)
        try add(layers.windChill, \.windChillF, unit: "degC", fahrenheit)
        try add(layers.probabilityOfThunder, \.thunderPercent)
        try add(layers.probabilityOfPrecipitation, \.rainPercent)
        try add(layers.skyCover, \.cloudPercent)
        return hours.values.filter { $0.tempC != nil }.sorted { $0.time < $1.time }
    }

    /// "2026-12-23T12:00:00+00:00/P1DT6H" is a start and 30 hours.
    static func span(_ text: String) -> (start: Date, hours: Int)? {
        let parts = text.split(separator: "/")
        guard parts.count == 2, let start = AviationWeather.time(String(parts[0])), parts[1].hasPrefix("P") else { return nil }
        var number = "", hours = 0
        for character in parts[1].dropFirst() {
            if character.isNumber { number.append(character); continue }
            guard character != "T" else { continue }
            guard let value = Int(number), let size = ["D": 24, "H": 1][String(character)] else { return nil }
            hours += value * size
            number = ""
        }
        return (1...400).contains(hours) ? (start, hours) : nil
    }

    private static var unreadable: PerformanceError { .invalid("The National Weather Service sent something this app cannot read.") }

    private static func read<Answer: Decodable>(_ type: Answer.Type, _ data: Data) throws -> Answer {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw unreadable }
    }
}
