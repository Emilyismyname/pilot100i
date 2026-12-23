/// How an entry looks on screen. Storage, calculations and their details stay in °C and inHg.
public struct DisplayUnit: Equatable, Sendable {
    public let name: String
    let factor, offset: Double

    public static func of(_ unit: String, _ state: AppState) -> DisplayUnit {
        switch unit {
        case "°C" where state.usesFahrenheit == true: .init(name: "°F", factor: 1.8, offset: 32)
        case "inHg" where state.usesHectopascals == true: .init(name: "hPa", factor: 33.8638866667, offset: 0)
        default: .init(name: unit, factor: 1, offset: 0)
        }
    }

    public func shown(_ stored: Double) -> Double { stored * factor + offset }
    /// Rounded to a millionth, so 122 °F is 50 °C and not a hair outside a graph that ends at 50.
    public func stored(_ shown: Double) -> Double { factor == 1 ? shown : ((shown - offset) / factor * 1e6).rounded() / 1e6 }
    /// For a difference between two temperatures.
    public func shownDifference(_ stored: Double) -> Double { stored * factor }
}
