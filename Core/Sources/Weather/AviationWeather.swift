import Foundation

/// One airport as published by the FAA through aviationweather.gov.
public struct Airport: Codable, Identifiable, Equatable, Sendable {
    /// One landing direction, such as 18 of 18/36.
    public struct Runway: Codable, Hashable, Sendable {
        public let name: String
        /// Nil when the source has none, or one that does not fit the runway's number.
        public let magneticDeg: Double?
        /// The whole pavement. Displaced thresholds and declared distances are not in the source.
        public let lengthFt: Double
        public let surface: String?
    }
    /// Four-letter code.
    public let id: String
    public let name: String
    /// The source rounds to whole metres, so this can be 2 ft off.
    public let elevationFt: Double
    public let variationEastDeg: Double?
    public let runways: [Runway]
    public let retrieved: Date
}

/// One weather report. Nil means the station did not report it.
public struct Metar: Codable, Equatable, Sendable {
    public let station, raw: String
    public let observed: Date
    public let tempC, altimeterInHg, windSpeedKt, gustKt: Double?
    /// True, not magnetic. Nil with a wind speed means the direction is variable.
    public let windFromDeg: Double?

    /// Reports come out once an hour, so by this age there should be a newer one.
    public func isOld(at now: Date) -> Bool { now.timeIntervalSince(observed) > 70 * 60 }
    public var windIsVariable: Bool { windFromDeg == nil && (windSpeedKt ?? 0) > 0 }
}

/// Addresses and answers of the U.S. government's free Aviation Weather Center service. The app does the downloading.
public enum AviationWeather {
    public static func airportURL(_ code: String) throws -> URL { try url("airport", code) }
    public static func metarURL(_ code: String) throws -> URL { try url("metar", code) }

    private static func url(_ kind: String, _ code: String) throws -> URL {
        let code = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard code.count == 4, code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              let url = URL(string: "https://aviationweather.gov/api/data/\(kind)?ids=\(code)&format=json") else {
            throw PerformanceError.invalid("Use the airport's four-letter code, such as KOUN.")
        }
        return url
    }

    /// Nil when the service does not know the airport.
    public static func airport(from data: Data, retrieved: Date) throws -> Airport? {
        struct Record: Decodable {
            struct Strip: Decodable { let id: String, dimension: String?, surface: String?, alignment: Double? }
            let icaoId, name: String, elev: Double, magdec: String?, source: String?, runways: [Strip]?
        }
        let records: [Record] = try decode(data)
        guard let record = records.first(where: { $0.source == "FAA" }) ?? records.first else { return nil }
        let variation = record.magdec.flatMap(eastDegrees)
        let runways = (record.runways ?? []).flatMap { strip -> [Airport.Runway] in
            let ends = strip.id.split(separator: "/").map(String.init)
            // Leaves out helipads, which have one end, and anything without a length.
            guard ends.count == 2, let length = strip.dimension?.split(separator: "x").first.flatMap({ Double($0) }), length > 0 else { return [] }
            return ends.enumerated().map { index, end in
                .init(name: end, magneticDeg: heading(end, trueDeg: strip.alignment.map { $0 + Double(index) * 180 }, variation: variation),
                      lengthFt: length, surface: strip.surface.flatMap { surfaces[$0] })
            }
        }
        return Airport(id: record.icaoId, name: record.name.trimmingCharacters(in: .whitespaces), elevationFt: (record.elev / 0.3048).rounded(),
                       variationEastDeg: variation, runways: runways, retrieved: retrieved)
    }

    /// Nil when the station has no current report.
    public static func metar(from data: Data) throws -> Metar? {
        struct Record: Decodable {
            enum Direction: Decodable {
                case degrees(Double), variable
                init(from decoder: Decoder) throws {
                    let value = try decoder.singleValueContainer()
                    if let degrees = try? value.decode(Double.self) { self = .degrees(degrees) } else { self = .variable }
                }
            }
            let icaoId, rawOb: String, obsTime: TimeInterval, temp, altim, wspd, wgst: Double?, wdir: Direction?
        }
        guard let record = try (decode(data) as [Record]).max(by: { $0.obsTime < $1.obsTime }) else { return nil }
        var from: Double?
        if case let .degrees(degrees) = record.wdir { from = degrees }
        return Metar(station: record.icaoId, raw: record.rawOb, observed: Date(timeIntervalSince1970: record.obsTime), tempC: record.temp,
                     altimeterInHg: record.altim.map { ($0 * 2.95299831).rounded() / 100 }, windSpeedKt: record.wspd, gustKt: record.wgst, windFromDeg: from)
    }

    /// The service answers with nothing at all when it has no match.
    private static func decode<Record: Decodable>(_ data: Data) throws -> [Record] {
        if data.isEmpty { return [] }
        do { return try JSONDecoder().decode([Record].self, from: data) } catch {
            throw PerformanceError.invalid("The weather service sent something this app cannot read. Enter the values by hand.")
        }
    }

    /// "03E" is 3, "13W" is -13, "0" is 0.
    private static func eastDegrees(_ text: String) -> Double? {
        guard let degrees = Double(text.filter(\.isNumber)) else { return nil }
        return text.hasSuffix("W") ? -degrees : text.hasSuffix("E") || degrees == 0 ? degrees : nil
    }

    private static func heading(_ end: String, trueDeg: Double?, variation: Double?) -> Double? {
        guard let trueDeg, let variation, let number = Double(end.filter(\.isNumber)), (1...36).contains(number) else { return nil }
        let magnetic = (trueDeg - variation + 720).truncatingRemainder(dividingBy: 360)
        let off = abs(magnetic - number * 10).truncatingRemainder(dividingBy: 360)
        return min(off, 360 - off) <= 20 ? magnetic : nil
    }

    private static let surfaces = ["A": "Asphalt", "C": "Concrete", "H": "Hard", "T": "Turf", "G": "Gravel", "D": "Dirt", "W": "Water"]
}

extension AirportConditions {
    /// Another airport starts empty: no value of the old one may stay behind.
    public mutating func use(_ airport: Airport) {
        if self.airport?.id != airport.id { self = AirportConditions() }
        self.airport = airport
        identifier = airport.id
        elevationFt = airport.elevationFt
        variationEastDeg = airport.variationEastDeg
    }

    public mutating func use(_ runway: Airport.Runway) {
        runwayName = runway.name
        runwayMagneticDeg = runway.magneticDeg
        runwayLengthFt = runway.lengthFt
    }

    /// Replaces all weather. What the report does not have becomes empty, never the old value.
    public mutating func use(_ metar: Metar) {
        self.metar = metar
        oatC = metar.tempC
        altimeterInHg = metar.altimeterInHg
        windFromDeg = metar.windFromDeg
        windSpeedKt = metar.windSpeedKt
        gustKt = metar.gustKt
        windReference = .trueNorth
    }

    /// The chosen runway, unless its heading was changed by hand since.
    public var runway: Airport.Runway? {
        airport?.runways.first { $0.name == runwayName && ($0.magneticDeg == nil || $0.magneticDeg == runwayMagneticDeg) }
    }

    /// Whether every weather value is still the report's.
    public var weatherIsFromMetar: Bool {
        guard let metar else { return false }
        var reported = self
        reported.use(metar)
        return reported == self
    }
}
