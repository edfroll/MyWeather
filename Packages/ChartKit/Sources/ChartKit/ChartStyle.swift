import ChartKitCore
import SwiftUI

/// Look of one series, given by the app per key: the colour of its row, not of its metric (A-18, UX §7.2).
nonisolated public struct SeriesStyle: Sendable, Equatable {
    public let color: Color

    public init(color: Color) {
        self.color = color
    }
}

/// What the app gives every chart (A-6, A-8, A-17): the X axis with its calendar and labels, the Y labels in
/// display units and the anomaly colour. No defaults: a forgotten time zone or colour must not compile.
nonisolated public struct ChartConfiguration: Sendable {
    public let xAxis: XAxisConfiguration
    /// Formats a Y tick value, already in display units, for its side (A-6).
    public let yAxisLabel: @Sendable (Double, AxisSide) -> String
    public let anomalyColor: Color

    public init(
        xAxis: XAxisConfiguration,
        yAxisLabel: @escaping @Sendable (Double, AxisSide) -> String,
        anomalyColor: Color
    ) {
        self.xAxis = xAxis
        self.yAxisLabel = yAxisLabel
        self.anomalyColor = anomalyColor
    }
}
