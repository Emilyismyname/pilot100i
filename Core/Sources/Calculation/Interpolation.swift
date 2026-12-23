/// Straight-line interpolation through points in ascending x. Throws outside the points: never extrapolates or clamps.
func interpolate(_ x: Double, _ points: [(x: Double, y: Double)], input: String, unit: String) throws -> Double {
    guard let first = points.first, let last = points.last else {
        throw PerformanceError.missingData("No published data for \(input).")
    }
    try requireInRange(x, first.x...last.x, input, unit)
    if let exact = points.first(where: { $0.x == x }) { return exact.y }
    let upper = points.firstIndex { $0.x > x }!
    let (a, b) = (points[upper - 1], points[upper])
    return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
}
