import Foundation

/// A flight school's aircraft, copied from its scheduling site. Not a weight and balance record.
public struct Fleet: Decodable, Sendable {
    public struct Aircraft: Decodable, Identifiable, Sendable {
        /// The school's own number, such as OUA15.
        public let number, tailNumber: String
        public let emptyWeightLb, emptyMomentLbIn: Double
        public let note: String?
        public var id: String { tailNumber }
    }

    public let name, source: String
    public let aircraft: [Aircraft]

    public func profile(_ plane: Aircraft) -> AircraftProfile {
        var profile = AircraftProfile()
        profile.tailNumber = plane.tailNumber
        profile.emptyWeightLb = plane.emptyWeightLb
        profile.emptyMomentLbIn = plane.emptyMomentLbIn
        profile.weightSource = source
        profile.rearSeatInstalled = true // the source lists 3 or 4 seats for every one
        profile.notes = [plane.number, plane.note].compactMap { $0 }.joined(separator: ". ")
        return profile
    }

    public static func bundled() throws -> Fleet {
        guard let url = Bundle.module.url(forResource: "ou-fleet", withExtension: "json") else {
            throw PerformanceError.missingData("The fleet list is not in the app.")
        }
        return try JSONDecoder().decode(Fleet.self, from: Data(contentsOf: url))
    }
}
