// ChartKitCore: chart models and pure algorithms, Foundation only (A-2, A-3).
// No SwiftUI, Charts, CoreGraphics or UIKit here: the Linux CI job builds this target.
import Foundation

/// One sample of a line series. `nil` value is a break in the line (A-5).
public struct ChartPoint: Sendable, Equatable {
    public let date: Date
    public let value: Double?

    public init(date: Date, value: Double?) {
        self.date = date
        self.value = value
    }
}

/// One aggregated anchor of a band series: range, mean and the number of source samples (A-5, A-12).
public struct ChartBand: Sendable, Equatable {
    public let date: Date
    public let min: Double
    public let avg: Double
    public let max: Double
    public let count: Int

    public init(date: Date, min: Double, avg: Double, max: Double, count: Int) {
        self.date = date
        self.min = min
        self.avg = avg
        self.max = max
        self.count = count
    }
}

/// A continuous run of elements. Weather series always have one segment; the shape stays for gaps (A-5).
public struct ChartSegment<Element: Sendable>: Sendable {
    public let elements: [Element]

    public init(elements: [Element]) {
        self.elements = elements
    }
}

extension ChartSegment: Equatable where Element: Equatable {}

/// Which Y axis a series belongs to. Series on one side share one scale (A-6).
public enum AxisSide: Sendable, Equatable, CaseIterable {
    case leading
    case trailing
}

public struct LineSeries<Key: Hashable & Sendable>: Sendable, Equatable {
    public let key: Key
    public let side: AxisSide
    public let segments: [ChartSegment<ChartPoint>]
    /// Anomaly threshold in display units: points at or above it get markers (A-17). `nil` — no markers.
    public let threshold: Double?

    public init(key: Key, side: AxisSide, segments: [ChartSegment<ChartPoint>], threshold: Double? = nil) {
        self.key = key
        self.side = side
        self.segments = segments
        self.threshold = threshold
    }
}

public struct BandSeries<Key: Hashable & Sendable>: Sendable, Equatable {
    public let key: Key
    public let side: AxisSide
    public let segments: [ChartSegment<ChartBand>]
    /// Anomaly threshold in display units: a band whose maximum is at or above it gets a marker (A-17).
    public let threshold: Double?

    public init(key: Key, side: AxisSide, segments: [ChartSegment<ChartBand>], threshold: Double? = nil) {
        self.key = key
        self.side = side
        self.segments = segments
        self.threshold = threshold
    }
}

/// What the chart draws. Lines and bands never mix on one chart (A-5, P6);
/// decorations exist only for lines (A-16).
public enum ChartContent<Key: Hashable & Sendable>: Sendable, Equatable {
    case lines([LineSeries<Key>], decorations: LineDecorations)
    case bands([BandSeries<Key>])
}
