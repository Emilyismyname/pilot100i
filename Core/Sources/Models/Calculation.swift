import Foundation

public enum PerformanceError: Error, Equatable, LocalizedError, Sendable {
    case outOfRange(input: String, value: Double, min: Double, max: Double, unit: String)
    case invalid(String)
    case unsupported(String)
    case missingData(String)

    public var errorDescription: String? {
        switch self {
        case let .outOfRange(input, value, min, max, unit):
            func f(_ v: Double) -> String { String(format: "%.4g", v) }
            return "\(input) \(f(value)) \(unit) is outside the supported range \(f(min)) to \(f(max)) \(unit)."
        case let .invalid(text), let .unsupported(text), let .missingData(text): return text
        }
    }
}

/// What kind of number a result is. The UI must always show this next to POH-derived values.
public enum ResultCategory: String, Codable, Sendable {
    case published = "Published POH value"
    case interpolated = "Worked out from the POH"
    case graphEdge = "Edge of the POH graph"
    case pohMethod = "POH method and data"
    case formula = "Standard formula, not from the POH"
}

/// The evidence behind a result, enough to redo it by hand.
public struct CalculationTrace: Sendable {
    public struct Line: Hashable, Sendable {
        public let label, value: String
    }
    public var category: ResultCategory
    public var source: SourceRef?
    public var inputs: [Line] = []
    public var steps: [Line] = []
    public var assumptions: [String] = []
    /// About this flight's numbers. Always shown.
    public var warnings: [String] = []
    /// The same on every flight, so the pilot may put them away.
    public var notes: [String] = []
}

func requireInRange(_ value: Double, _ range: ClosedRange<Double>, _ input: String, _ unit: String) throws {
    guard value.isFinite else { throw PerformanceError.invalid("\(input) is not a number.") }
    guard range.contains(value) else {
        throw PerformanceError.outOfRange(input: input, value: value, min: range.lowerBound, max: range.upperBound, unit: unit)
    }
}
