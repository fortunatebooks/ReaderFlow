import Foundation

enum ReaderSpeedScale {
    /// CSS points per second for the ten user-facing speed levels.
    /// The perceptual steps stay gentle around the default and widen at the fast end.
    static let speeds: [Double] = [5, 8, 12, 18, 25, 35, 48, 65, 88, 120]
    static let levelRange = 1 ... speeds.count
    static let defaultLevel = 5
    static let defaultSpeed = speeds[defaultLevel - 1]
    static let minimumSpeed = speeds[0]
    static let maximumSpeed = speeds[speeds.count - 1]

    static func level(for speed: Double) -> Int {
        guard speed.isFinite else { return defaultLevel }
        return speeds.enumerated().min { lhs, rhs in
            abs(lhs.element - speed) < abs(rhs.element - speed)
        }.map { $0.offset + 1 } ?? defaultLevel
    }

    static func speed(for level: Int) -> Double {
        let boundedLevel = min(levelRange.upperBound, max(levelRange.lowerBound, level))
        return speeds[boundedLevel - 1]
    }
}
