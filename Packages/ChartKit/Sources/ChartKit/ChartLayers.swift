import ChartKitCore
import SwiftUI

/// A run of one series in one segment, drawn as one Swift Charts series (D-7).
nonisolated struct PlotRun<Element>: Identifiable {
    let id: String
    let elements: [Element]
}

/// A line series ready to draw: values normalized to its side (A-6), runs and anomaly markers (A-17).
nonisolated struct LineLayer<Key: Hashable & Sendable>: Identifiable {
    let id: Key
    let color: Color
    let runs: [PlotRun<PlottedPoint>]
    let anomalies: [PlottedPoint]
}

/// A band series ready to draw: bands normalized to its side (A-6), runs and anomaly markers (A-17).
nonisolated struct BandLayer<Key: Hashable & Sendable>: Identifiable {
    let id: Key
    let color: Color
    let runs: [PlotRun<ChartBand>]
    let anomalies: [ChartBand]
}

/// Y ticks of one side: values in display units for the labels, positions on the 0…1 scale (A-6, A-7).
nonisolated struct YTicks {
    let values: [Double]
    let positions: [Double]

    init(scale: AxisScale?) {
        guard let scale else {
            values = []
            positions = []
            return
        }
        values = scale.ticks()
        positions = values.map(scale.normalized)
    }
}

extension Calendar {
    /// The middle of the day that contains `date` in this calendar; `date` itself if the day is unknown.
    nonisolated func middleOfDay(containing date: Date) -> Date {
        guard let day = dateInterval(of: .day, for: date) else { return date }
        return day.start.addingTimeInterval(day.duration / 2)
    }
}

/// An X tick: where it stands and what it says. Kept as a pair, because a centred tick may be dropped (D-9).
nonisolated struct XTick {
    let position: Date
    let label: String
}

/// What the animations key on (A-19, D-11): the case and the series keys, not the window or the values.
nonisolated struct SeriesLayout<Key: Hashable & Sendable>: Equatable {
    let isBands: Bool
    let keys: [Key]

    init(_ content: ChartKitCore.ChartContent<Key>) {
        switch content {
        case .lines(let series, _):
            isBands = false
            keys = series.map(\.key)
        case .bands(let series):
            isBands = true
            keys = series.map(\.key)
        }
    }
}

/// Builds the layers of the drawn window (A-12, D-8): slice ± 50 %, decimation, runs, anomalies, normalization.
/// Empty until the plot is measured: drawing five years without decimation is not an option.
nonisolated struct LayerBuilder<Key: Hashable & Sendable> {
    let scales: AxisScales
    /// The chart's calendar (A-8): a band stands in the middle of its day (D-7).
    let calendar: Calendar
    let viewport: Viewport
    let plotWidth: Double
    let density: Double

    func lines(_ series: [LineSeries<Key>], style: (Key) -> SeriesStyle) -> [LineLayer<Key>] {
        guard let decimation = Decimation(visible: viewport.visible, plotWidth: plotWidth, density: density) else {
            return []
        }
        let window = viewport.renderWindow
        var seen = Set<Key>()
        var layers: [LineLayer<Key>] = []
        for (seriesOrdinal, line) in series.enumerated() {
            guard seen.insert(line.key).inserted, let scale = scales[line.side] else { continue }
            var runs: [PlotRun<PlottedPoint>] = []
            var anomalies: [PlottedPoint] = []
            for (segmentOrdinal, segment) in line.segments.enumerated() {
                let drawn = decimation.points(segment.elements.slice(covering: window, by: \.date))
                for (runOrdinal, run) in drawn.runs().enumerated() {
                    runs.append(PlotRun(
                        id: "\(seriesOrdinal)/\(segmentOrdinal)/\(runOrdinal)",
                        elements: run.map { normalized($0, by: scale) }
                    ))
                }
                if let threshold = line.threshold {
                    anomalies += drawn.atOrAbove(threshold).map { normalized($0, by: scale) }
                }
            }
            layers.append(LineLayer(id: line.key, color: style(line.key).color, runs: runs, anomalies: anomalies))
        }
        return layers
    }

    func bands(_ series: [BandSeries<Key>], style: (Key) -> SeriesStyle) -> [BandLayer<Key>] {
        guard let decimation = Decimation(visible: viewport.visible, plotWidth: plotWidth, density: density) else {
            return []
        }
        let window = viewport.renderWindow
        var seen = Set<Key>()
        var layers: [BandLayer<Key>] = []
        for (seriesOrdinal, band) in series.enumerated() {
            guard seen.insert(band.key).inserted, let scale = scales[band.side] else { continue }
            var runs: [PlotRun<ChartBand>] = []
            var anomalies: [ChartBand] = []
            for (segmentOrdinal, segment) in band.segments.enumerated() {
                let drawn = decimation.bands(segment.elements.slice(covering: window, by: \.date))
                    .filter { $0.min.isFinite && $0.avg.isFinite && $0.max.isFinite }
                guard !drawn.isEmpty else { continue }
                runs.append(PlotRun(
                    id: "\(seriesOrdinal)/\(segmentOrdinal)",
                    elements: drawn.map { normalized($0, by: scale) }
                ))
                if let threshold = band.threshold {
                    anomalies += drawn.atOrAbove(threshold).map { normalized($0, by: scale) }
                }
            }
            layers.append(BandLayer(id: band.key, color: style(band.key).color, runs: runs, anomalies: anomalies))
        }
        return layers
    }

    private func normalized(_ point: PlottedPoint, by scale: AxisScale) -> PlottedPoint {
        PlottedPoint(date: point.date, value: scale.normalized(point.value))
    }

    /// Also moves the band to the middle of its day; a folded bucket of several days stands in the middle of
    /// its first day, less than a pixel off (A-12).
    private func normalized(_ band: ChartBand, by scale: AxisScale) -> ChartBand {
        ChartBand(
            date: calendar.middleOfDay(containing: band.date),
            min: scale.normalized(band.min),
            avg: scale.normalized(band.avg),
            max: scale.normalized(band.max),
            count: band.count
        )
    }
}
