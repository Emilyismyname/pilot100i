import Foundation

/// One tail number. Aircraft-type data stays in `AircraftDataset`.
public struct AircraftProfile: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var tailNumber = ""
    public var serialNumber = ""
    public var datasetID = "pa28-181-vb2960r1"
    /// From the aircraft's own record. Nil until entered: there is no generic default on purpose.
    public var emptyWeightLb: Double?
    public var emptyMomentLbIn: Double?
    public var recordDate: Date?
    public var rearSeatInstalled = false
    public var limitationNotes = ""
    public var notes = ""

    public init() {}

    public func duplicated() -> AircraftProfile {
        var copy = self
        copy.id = UUID()
        copy.tailNumber += " copy"
        return copy
    }
}

/// Conditions at one airport. Nil means the pilot has not entered it, which is never the same as zero.
public struct AirportConditions: Codable, Equatable, Sendable {
    public var identifier = ""
    public var elevationFt, altimeterInHg, oatC: Double?
    public var runwayMagneticDeg, windFromDeg, windSpeedKt, gustKt, variationEastDeg: Double?
    public var windReference = DirectionReference.trueNorth
    public var runwayLengthFt: Double?

    public init() {}

    public func pressureAltitudeFt() throws -> Double {
        guard let elevationFt, let altimeterInHg else {
            throw PerformanceError.missingData("Enter elevation and altimeter setting.")
        }
        return try Atmosphere.pressureAltitude(elevationFt: elevationFt, altimeterInHg: altimeterInHg)
    }

    public func windComponents(gust: Bool = false) throws -> WindComponents {
        guard let runwayMagneticDeg, let windFromDeg, let speed = gust ? gustKt : windSpeedKt else {
            throw PerformanceError.missingData("Enter runway heading, wind direction and \(gust ? "gust" : "wind") speed.")
        }
        return try Wind.components(
            runwayMagneticDeg: runwayMagneticDeg, windFromDeg: windFromDeg, windReference: windReference,
            variationEastDeg: variationEastDeg, speedKt: speed)
    }
}

/// The flight being planned, shared by every calculator.
public struct FlightSession: Codable, Equatable, Sendable {
    public var departure = AirportConditions()
    public var destination = AirportConditions()
    public var pilotLb, frontPassengerLb, rearPassengerLb, fuelGal, taxiFuelLb, flightBurnGal: Double?
    public var cruiseAltitudeFt, cruiseOATC: Double?
    public var cruisePower = 65
    public var takeoffFlapsDeg: Int?
    /// Headwind is positive, tailwind negative.
    public var tripDistanceNm, cruiseHeadwindKt: Double?
    /// The pilot's own choice. A new flight starts at the owner's 45 minutes (decision 19).
    public var reserveMinutes: Double? = 45
    /// The pilot's own margin on top of the POH distance.
    public var distanceMarginPercent: Double?

    public init() {}

    /// Empty seats count as zero. The pilot, fuel, taxi fuel and burn must be entered.
    public func loading() throws -> Loading {
        guard let pilotLb, let fuelGal, let taxiFuelLb, let flightBurnGal else {
            throw PerformanceError.missingData("Enter pilot weight, fuel, taxi fuel and flight fuel burn.")
        }
        return Loading(frontSeatsLb: pilotLb + (frontPassengerLb ?? 0), rearSeatLb: rearPassengerLb ?? 0,
                       fuelGal: fuelGal, taxiFuelLb: taxiFuelLb, flightBurnGal: flightBurnGal)
    }
}

public enum Appearance: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

/// Everything saved on the device.
public struct AppState: Codable, Equatable, Sendable {
    public var profiles: [AircraftProfile] = []
    public var defaultProfileID, selectedProfileID: UUID?
    public var session = FlightSession()
    public var appearance = Appearance.system
    /// General notes put away with "Got it", each tied to the dataset it was about.
    public var acknowledgedNotes: [String]?

    public init() {}

    public var selectedProfile: AircraftProfile? { profiles.first { $0.id == selectedProfileID } }

    public func hasAcknowledged(_ note: String, _ dataset: AircraftDataset) -> Bool {
        acknowledgedNotes?.contains(Self.key(note, dataset)) ?? false
    }

    public mutating func acknowledge(_ note: String, _ dataset: AircraftDataset) {
        if !hasAcknowledged(note, dataset) { acknowledgedNotes = (acknowledgedNotes ?? []) + [Self.key(note, dataset)] }
    }

    private static func key(_ note: String, _ dataset: AircraftDataset) -> String { "\(dataset.fingerprint ?? 0) \(note)" }

    public mutating func save(_ profile: AircraftProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        if selectedProfile == nil { selectedProfileID = profile.id }
    }

    public mutating func deleteProfile(_ id: UUID) {
        profiles.removeAll { $0.id == id }
        if defaultProfileID == id { defaultProfileID = nil }
        // Falls back to the default or to nothing, never silently to some other aircraft.
        if selectedProfileID == id { selectedProfileID = defaultProfileID }
    }
}
