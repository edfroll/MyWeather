import ChartKitCore
import Charts
import SwiftUI

/// Marks of `ChartView` (D-7, A-14, A-16, A-17, UX §7.2–7.4). Anomaly markers go after all series, so that the
/// line of row 2 never covers a marker of row 1.
extension ChartView {
    // MARK: Lines

    @ChartContentBuilder
    func lineMarks(
        _ layers: [LineLayer<Key>], decorations: LineDecorations, viewport: Viewport
    ) -> some Charts.ChartContent {
        let window = viewport.renderWindow
        ForEach(decorations.backgroundIntervals.filter { $0.intersects(window) }, id: \.self) { interval in
            RectangleMark(
                xStart: .value("date", interval.start),
                xEnd: .value("date", interval.end),
                yStart: .value("value", 0.0),
                yEnd: .value("value", 1.0)
            )
            .foregroundStyle(Color.primary.opacity(0.06))
        }
        ForEach(layers) { layer in
            ForEach(layer.runs) { run in
                lineRun(run, color: layer.color)
            }
        }
        ForEach(layers) { layer in
            ForEach(layer.anomalies.indices, id: \.self) { position in
                anomalyMark(date: layer.anomalies[position].date, value: layer.anomalies[position].value)
            }
        }
        ForEach(decorations.topMarks.filter { viewport.visible.contains($0.date) }, id: \.self) { mark in
            PointMark(x: .value("date", mark.date), y: .value("value", 1.0))
                .symbolSize(0)
                .annotation(position: .bottom, spacing: 2) {
                    topMarkContent(mark)
                }
        }
    }

    /// One run of a line; a run of one point is a point mark (A-14).
    @ChartContentBuilder
    private func lineRun(_ run: PlotRun<PlottedPoint>, color: Color) -> some Charts.ChartContent {
        if run.elements.count == 1, let point = run.elements.first {
            PointMark(x: .value("date", point.date), y: .value("value", point.value))
                .foregroundStyle(color)
                .symbolSize(20)
        } else {
            ForEach(run.elements.indices, id: \.self) { position in
                LineMark(
                    x: .value("date", run.elements[position].date),
                    y: .value("value", run.elements[position].value),
                    series: .value("run", run.id)
                )
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2))
            }
        }
    }

    // MARK: Bands

    @ChartContentBuilder
    func bandMarks(_ layers: [BandLayer<Key>]) -> some Charts.ChartContent {
        ForEach(layers) { layer in
            ForEach(layer.runs) { run in
                if run.elements.count == 1, let band = run.elements.first {
                    singleBand(band, color: layer.color)
                } else {
                    ForEach(run.elements.indices, id: \.self) { position in
                        bandStep(run.elements[position], run: run.id, color: layer.color)
                    }
                }
            }
        }
        ForEach(layers) { layer in
            ForEach(layer.anomalies.indices, id: \.self) { position in
                anomalyMark(date: layer.anomalies[position].date, value: layer.anomalies[position].max)
            }
        }
    }

    /// A segment of one band: the range as a wide rule, the mean as a point.
    @ChartContentBuilder
    private func singleBand(_ band: ChartBand, color: Color) -> some Charts.ChartContent {
        RuleMark(
            x: .value("date", band.date),
            yStart: .value("value", band.min),
            yEnd: .value("value", band.max)
        )
        .foregroundStyle(color.opacity(0.2))
        .lineStyle(StrokeStyle(lineWidth: 4))
        PointMark(x: .value("date", band.date), y: .value("value", band.avg))
            .foregroundStyle(color)
            .symbolSize(20)
    }

    /// One band of a run (UX §7.2): fill ~20 %, solid 2 pt mean, dashed 1 pt minimum and maximum.
    @ChartContentBuilder
    private func bandStep(_ band: ChartBand, run: String, color: Color) -> some Charts.ChartContent {
        AreaMark(
            x: .value("date", band.date),
            yStart: .value("value", band.min),
            yEnd: .value("value", band.max),
            series: .value("run", run)
        )
        .foregroundStyle(color.opacity(0.2))
        LineMark(x: .value("date", band.date), y: .value("value", band.avg), series: .value("run", run + "/avg"))
            .foregroundStyle(color)
            .lineStyle(StrokeStyle(lineWidth: 2))
        LineMark(x: .value("date", band.date), y: .value("value", band.min), series: .value("run", run + "/min"))
            .foregroundStyle(color)
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        LineMark(x: .value("date", band.date), y: .value("value", band.max), series: .value("run", run + "/max"))
            .foregroundStyle(color)
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
    }

    // MARK: Anomalies

    /// Anomaly marker: the reserved colour with a white 1.5 pt outline (UX §7.2, §7.4).
    private func anomalyMark(date: Date, value: Double) -> some Charts.ChartContent {
        PointMark(x: .value("date", date), y: .value("value", value))
            .symbol {
                Circle()
                    .fill(configuration.anomalyColor)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                    .frame(width: 8, height: 8)
            }
    }
}
