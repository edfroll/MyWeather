import Foundation

/// A point of a line with a finite value: what the chart view plots (A-14, A-17).
public struct PlottedPoint: Sendable, Equatable {
    public let date: Date
    public let value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

extension Sequence<ChartPoint> {
    /// Unbroken runs of points with a finite value, in input order (A-5, A-14). A point without a finite value
    /// ends the current run and is dropped. A run of one point stays: the view draws it as a point mark.
    public func runs() -> [[PlottedPoint]] {
        var result: [[PlottedPoint]] = []
        var current: [PlottedPoint] = []
        for point in self {
            if let value = point.value, value.isFinite {
                current.append(PlottedPoint(date: point.date, value: value))
            } else if !current.isEmpty {
                result.append(current)
                current = []
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    /// Points with a finite value at or above `threshold`, in input order (A-17).
    /// A non-finite threshold selects nothing.
    public func atOrAbove(_ threshold: Double) -> [PlottedPoint] {
        guard threshold.isFinite else { return [] }
        return compactMap { point in
            guard let value = point.value, value.isFinite, value >= threshold else { return nil }
            return PlottedPoint(date: point.date, value: value)
        }
    }
}

extension Sequence<ChartBand> {
    /// Bands whose finite maximum is at or above `threshold`, in input order: the marker stands on the maximum
    /// (A-17). A non-finite threshold selects nothing.
    public func atOrAbove(_ threshold: Double) -> [ChartBand] {
        guard threshold.isFinite else { return [] }
        return filter { $0.max.isFinite && $0.max >= threshold }
    }
}
