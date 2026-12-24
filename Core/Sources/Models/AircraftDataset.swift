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

    public enum Phase: String, Codable, Sendable {
        case takeoff, landing
    }

    /// One pressure altitude line of a graph, read at the outside air temperature.
    public struct AltitudeLine: Codable, Sendable {
        public let pressureAltitudeFt: Double
        public let oatC, values: [Double]
    }

    /// Rate of climb in ft/min.
    public struct ClimbRateChart: Codable, Sendable {
        public let source: SourceRef
        public let conditions: [String]
        public let altitudes: [AltitudeLine]
    }

    public enum TravelPhase: String, Codable, Sendable {
        case climb, descent
    }

    /// Time, fuel and distance to climb or descend. The altitude lines give a place on the graph's middle scale, and the
    /// three curves are read there. The POH gives that scale no name or unit. Here it is counted in heavy grid squares.
    public struct TravelChart: Codable, Sendable {
        public let phase: TravelPhase
        public let source: SourceRef
        public let conditions: [String]
        public let altitudes: [AltitudeLine]
        public let scale, minutes, fuelGal, distanceNm: [Double]
    }

    /// One takeoff or landing distance graph, read left to right: temperature and altitude, then weight, then wind.
    public struct DistanceChart: Codable, Sendable {
        public struct DistanceLine: Codable, Sendable {
            public let pressureAltitudeFt: Double
            public let oatC, ft: [Double]
        }
        public let phase: Phase
        public let flapsDeg: Int
        public let over50Ft: Bool
        public let source: SourceRef
        public let conditions: [String]
        public let note: String?
        /// Ends of the printed distance scale.
        public let minFt, maxFt: Double
        public let altitudes: [DistanceLine]
        /// First entry is the reference weight. Each weight line has one distance per weight, nil once it leaves the graph.
        public let weightsLb: [Double]
        public let weightLines: [[Double?]]
        /// Straight lines: distance without wind, distance at the maximum wind.
        public let headwindMaxKt: Double
        public let headwindLines: [[Double]]
        public let tailwindMaxKt: Double
        public let tailwindLines: [[Double]]
    }

    /// VO. Between the two weights the POH allows straight-line interpolation (2.3).
    public struct ManeuveringSpeed: Codable, Sendable {
        public struct Point: Codable, Sendable { public let weightLb, kias: Double }
        public let points: [Point]
        public let source: SourceRef

        public func kias(atLb weight: Double) throws -> Double {
            try interpolate(weight, points.map { ($0.weightLb, $0.kias) }, input: "Weight", unit: "lb")
        }
    }

    public struct ReferenceItem: Codable, Hashable, Sendable {
        public let group, name, value: String
        public let source: SourceRef
    }

    public let id, aircraft, serialNumbers, document, revision, documentSHA256: String
    public let verification: VerificationStatus
    public let limits: Limits
    public let maneuveringSpeed: ManeuveringSpeed
    public let demonstratedCrosswindKt: Double
    public let demonstratedCrosswindSource: SourceRef
    public let loading: Loading
    public let envelope: Envelope
    public let cruise: [CruiseTable]
    public let climbRate: ClimbRateChart
    public let travelCharts: [TravelChart]
    public let distanceCharts: [DistanceChart]
    public let reference: [ReferenceItem]
    /// Changes with any change to the file, so notes the pilot put away come back.
    public internal(set) var fingerprint: UInt64?

    public static func bundled(_ id: String = "pa28-181-vb2960r1") throws -> AircraftDataset {
        guard let url = Bundle.module.url(forResource: id, withExtension: "json") else {
            throw PerformanceError.missingData("Aircraft dataset \(id) is not in the app.")
        }
        let data = try Data(contentsOf: url)
        var dataset = try JSONDecoder().decode(AircraftDataset.self, from: data)
        // FNV-1a: Swift's own hash differs on every launch.
        dataset.fingerprint = data.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        return dataset
    }
}
