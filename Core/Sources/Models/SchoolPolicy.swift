import Foundation

/// The school's rules, copied with their page numbers from its own documents. Unverified until a person has compared them.
public struct SchoolPolicy: Decodable, Sendable {
    public struct Document: Decodable, Sendable { public let title, revision: String }
    public struct Source: Decodable, Hashable, Sendable {
        public let document, item: String
        public let page: Int?
    }
    public struct Minimum: Decodable, Sendable {
        public let name: String
        public let ceilingFt, visibilitySM: Double
        public let source: Source
    }
    /// `soloKt` and `dualKt` include gusts.
    public struct Wind: Decodable, Sendable { public let soloKt, dualKt, gustSpreadKt: Double, source: Source }
    public struct Temperature: Decodable, Sendable { public let maxHeatIndexF, minWindChillF: Double, source: Source }
    /// Hours after midnight at the start of the day of departure, so 26 is 2 AM the next day.
    public struct Hours: Decodable, Sendable {
        public let firstHour, lastTakeoffHour, soloLandedHour, dualPlannedHour, dualLatestHour: Int
        public let source, studentSunsetSource: Source
    }
    public struct Reserve: Decodable, Sendable { public let minutes: Double, source: Source }
    public struct Maneuver: Decodable, Identifiable, Sendable {
        public let name: String
        public let commercial: Bool
        public let completeAboveAglFt: Double
        public let note: String?
        public let source: Source
        public var id: String { name }
    }
    public struct PracticeArea: Decodable, Identifiable, Sendable {
        public let number: Int
        public let name, boundary, route: String
        public let hazard: String?
        public var id: Int { number }
    }
    public struct ApprovedAirport: Decodable, Identifiable, Sendable {
        /// As printed, without the K.
        public let id, name: String
        public let hasFuel: Bool
    }
    public struct Rule: Decodable, Hashable, Sendable { public let text: String, source: Source }
    public struct Conflict: Decodable, Hashable, Sendable { public let topic, text: String }

    public let verification: VerificationStatus
    public let timeZone: String
    public let documents: [String: Document]
    let minimums: [String: Minimum]
    public let wind: Wind
    public let temperature: Temperature
    public let hours: Hours
    public let soloReserve: Reserve
    public let cloudsBelowFt: Double
    public let cloudsBelowSource: Source
    public let maneuvers: [Maneuver]
    public let practiceAreas: [PracticeArea]
    public let practiceAreaSource: Source
    public let approvedAirports: [ApprovedAirport]
    public let approvedAirportsSource: Source
    public let rules: [Rule]
    public let conflicts: [Conflict]
    public let frat: Frat

    public static func bundled() throws -> SchoolPolicy {
        guard let url = Bundle.module.url(forResource: "ou-policy", withExtension: "json") else {
            throw PerformanceError.missingData("The school's rules are not in the app.")
        }
        return try JSONDecoder().decode(SchoolPolicy.self, from: Data(contentsOf: url))
    }

    /// Such as "OU Procedures for Flight Students, item 15, p. 30".
    public func cite(_ source: Source) -> String {
        [documents[source.document]?.title ?? source.document, source.item, source.page.map { "p. \($0)" }].compactMap { $0 }.joined(separator: ", ")
    }

    public var zone: TimeZone { TimeZone(identifier: timeZone) ?? .current }

    public func approvedAirport(_ code: String) -> ApprovedAirport? {
        approvedAirports.first { $0.id == code || "K" + $0.id == code }
    }

    /// The published weather minimum for this flight. Nil when it is not known who flies or under which rules.
    func minimum(for flight: PlannedFlight) -> Minimum? {
        guard let rules = flight.rules, let crew = flight.crew else { return nil }
        if rules == .ifr { return minimums["ifrApproval"] }
        guard crew == .solo else { return minimums[flight.lesson?.isInstrument == true ? "basicVFR" : "dual"] }
        guard let lesson = flight.lesson else { return nil }
        return minimums[lesson == .pattern ? "soloPattern" : lesson.isCrossCountry ? "soloCrossCountry" : "soloArea"]
    }

    public var weatherMinimums: [Minimum] { minimums.values.sorted { $0.name < $1.name } }
    var noAlternate: Minimum? { minimums["noAlternate"] }
}
