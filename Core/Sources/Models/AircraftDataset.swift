import Foundation

/// How far a dataset has been checked against the approved document.
public enum VerificationStatus: String, Codable, Sendable {
    case development, unverified, independentlyVerified
}

/// Where a published value comes from. `item` is a paragraph or figure, `page` the printed page.
public struct SourceRef: Codable, Hashable, Sendable {
    public let item: String
    public let page: String
    public let pdfPage: Int
}

/// Everything transcribed from one revision of one POH. Another aircraft type is another JSON file.
/// Individual tail numbers live in `AircraftProfile`, never here.
public struct AircraftDataset: Codable, Sendable, Identifiable {
    public struct Limits: Codable, Sendable {
        public let maxRampLb, maxTakeoffLb, maxLandingLb: Double
        public let maxSeats: Int
        public let totalFuelGal, usableFuelGal: Double
        public let source: SourceRef
    }

    public struct Loading: Codable, Sendable {
        public let frontSeatArmIn, rearSeatArmIn, fuelArmIn: Double
        public let fuelLbPerGal, taxiFuelAllowanceLb: Double
        public let source: SourceRef
    }

    public struct Envelope: Codable, Sendable {
        public struct Point: Codable, Sendable {
            public let weightLb, cgIn: Double
        }
        /// Ascending weight, straight-line variation between points. The first value also applies to lighter weights.
        public let forwardLimit: [Point]
        public let aftLimitIn: Double
        public let source: SourceRef
    }

    public struct CruiseTable: Codable, Sendable {
        public struct Row: Codable, Sendable {
            public let pressureAltitudeFt, isaDeviationC, oatC, rpm: Double
            /// Nil where the POH leaves the cell blank.
            public let tasKt: Double?
        }
        public let percentPower: Int
        public let fuelFlowGPH: Double
        public let mixture: String
        public let weightLb: Double
        public let source: SourceRef
        public let rows: [Row]
    }

    public struct ReferenceItem: Codable, Hashable, Sendable {
        public let group, name, value: String
        public let source: SourceRef
    }

    public let id, aircraft, serialNumbers, document, revision, documentSHA256: String
    public let verification: VerificationStatus
    public let limits: Limits
    public let demonstratedCrosswindKt: Double
    public let demonstratedCrosswindSource: SourceRef
    public let loading: Loading
    public let envelope: Envelope
    public let cruise: [CruiseTable]
    public let reference: [ReferenceItem]

    public static func bundled(_ id: String = "pa28-181-vb2960r1") throws -> AircraftDataset {
        guard let url = Bundle.module.url(forResource: id, withExtension: "json") else {
            throw PerformanceError.missingData("Aircraft dataset \(id) is not in the app.")
        }
        return try JSONDecoder().decode(AircraftDataset.self, from: Data(contentsOf: url))
    }
}
