import Foundation

/// Where the wind blows from (meteorological convention, UX S1). Clockwise from north.
public enum CompassDirection: Int, Sendable, CaseIterable {
    case north, northEast, east, southEast, south, southWest, west, northWest

    /// Sector of 45° centred on the direction; a boundary belongs to the clockwise sector:
    /// 22.5 → northEast, 337.5 → north, 360 → north (D-6). Any finite degrees, normalised modulo 360.
    /// nil for NaN or infinite input.
    public init?(degrees: Double) {
        guard degrees.isFinite else { return nil }
        var normalized = (degrees + 22.5).truncatingRemainder(dividingBy: 360)
        if normalized < 0 { normalized += 360 }
        // `% 8`: a tiny negative remainder plus 360 rounds to exactly 360.0 (K-4).
        self.init(rawValue: Int(normalized / 45) % 8)
    }
}

public struct WindSector: Sendable, Equatable {
    public let direction: CompassDirection
    /// Hours of this sector over all counted hours, calm included; 0...1.
    public let share: Double
    /// Metres per second; nil when the sector has no hours.
    public let meanSpeed: Double?

    package init(direction: CompassDirection, share: Double, meanSpeed: Double?) {
        self.direction = direction
        self.share = share
        self.meanSpeed = meanSpeed
    }
}

public struct WindRose: Sendable, Equatable {
    /// Eight sectors in `CompassDirection.allCases` order, empty ones included with share 0.
    public let sectors: [WindSector]
    /// Hours with speed < 0.5 m/s over all counted hours; `calmShare + sum(sectors.share) == 1`.
    public let calmShare: Double
    /// Hours that went in, calm included.
    public let hours: Int

    package init(sectors: [WindSector], calmShare: Double, hours: Int) {
        self.sectors = sectors
        self.calmShare = calmShare
        self.hours = hours
    }

    /// Speed below this is calm, m/s (UX S1, §9 п. 17; Beaufort 0).
    public static let calmThreshold: Float = 0.5
}

extension Aggregation {
    /// Rose over hours `t` with `range.start <= t < range.end` (D-1, D-6).
    /// Hour without speed — skipped; calm — counted without direction; otherwise needs a direction.
    /// nil when no hour counts or the grid lacks `windSpeed` / `windDirection`.
    package static func windRose(in grid: HourlyGrid, range: DateInterval) -> WindRose? {
        guard let speeds = grid.values[.windSpeed], let directions = grid.values[.windDirection] else { return nil }
        let sectorCount = CompassDirection.allCases.count
        var counts = [Int](repeating: 0, count: sectorCount)
        var speedSums = [Double](repeating: 0, count: sectorCount)
        var calm = 0
        var total = 0

        for index in 0..<grid.count {
            let instant = grid.date(at: index)
            guard range.start <= instant, instant < range.end else { continue }
            let speed = speeds[index]
            guard !speed.isNaN else { continue }
            if speed < WindRose.calmThreshold {
                calm += 1
                total += 1
                continue
            }
            guard let direction = CompassDirection(degrees: Double(directions[index])) else { continue }
            counts[direction.rawValue] += 1
            speedSums[direction.rawValue] += Double(speed)
            total += 1
        }
        guard total > 0 else { return nil }
        let all = Double(total)
        let sectors = CompassDirection.allCases.map { direction in
            let hours = counts[direction.rawValue]
            return WindSector(direction: direction, share: Double(hours) / all,
                              meanSpeed: hours > 0 ? speedSums[direction.rawValue] / Double(hours) : nil)
        }
        return WindRose(sectors: sectors, calmShare: Double(calm) / all, hours: total)
    }
}
