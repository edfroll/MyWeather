import ChartKitCore
import Charts
import SwiftUI

/// The chart of lines or bands (A-4, A-5). The X axis shows the window of `viewport` inside `fullDomain`; the
/// window ± 50 % is drawn, decimated for the display scale (A-12). Strips over `gaps` with a tap (A-14), night
/// and top marks on lines (A-16), anomaly markers (A-17), a cross-fade between lines and bands and an animated
/// second series without `.id()` (A-19). Marks are built in `ChartMarks.swift`. Gestures and the crosshair — MW-38.
public struct ChartView<Key: Hashable & Sendable, GapContent: View, MarkContent: View>: View {
    private let index: ChartDataIndex<Key>
    private let model: ChartViewportModel
    let configuration: ChartConfiguration
    private let gaps: [DataGap]
    private let style: (Key) -> SeriesStyle
    private let onGapTap: (DataGap) -> Void
    private let gapContent: (DataGap) -> GapContent
    private let topMarkContent: (TopMark) -> MarkContent

    @Environment(\.displayScale) private var displayScale
    @State private var plotFrame: CGRect = .zero

    /// `index` is built outside the view, once per data change (A-9). `gaps` do not repeat an interval.
    /// `onGapTap` gets the strip the user tapped: the app retries a failed part (UX §6.1).
    public init(
        index: ChartDataIndex<Key>,
        viewport: ChartViewportModel,
        configuration: ChartConfiguration,
        gaps: [DataGap],
        style: @escaping (Key) -> SeriesStyle,
        onGapTap: @escaping (DataGap) -> Void,
        @ViewBuilder gap: @escaping (DataGap) -> GapContent,
        @ViewBuilder topMark: @escaping (TopMark) -> MarkContent
    ) {
        self.index = index
        model = viewport
        self.configuration = configuration
        self.gaps = gaps
        self.style = style
        self.onGapTap = onGapTap
        gapContent = gap
        topMarkContent = topMark
    }

    public var body: some View {
        let viewport = model.viewport
        let builder = LayerBuilder<Key>(
            scales: index.scales,
            calendar: configuration.xAxis.calendar,
            viewport: viewport,
            plotWidth: Double(plotFrame.width),
            density: Double(displayScale)
        )
        ZStack {
            switch index.content {
            case .lines(let series, let decorations):
                plot(viewport, centersDayTicks: false, topMarks: decorations.topMarks) {
                    lineMarks(builder.lines(series, style: style), decorations: decorations, viewport: viewport)
                }
                .transition(.opacity)
            case .bands(let series):
                plot(viewport, centersDayTicks: true, topMarks: []) {
                    bandMarks(builder.bands(series, style: style))
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: SeriesLayout(index.content))
    }

    // MARK: Plot and axes (D-9)

    private func plot<Marks: Charts.ChartContent>(
        _ viewport: Viewport,
        centersDayTicks: Bool,
        topMarks: [TopMark],
        @ChartContentBuilder marks: () -> Marks
    ) -> some View {
        let visible = viewport.visible
        let xTicks = xAxisTicks(in: visible, centersDayTicks: centersDayTicks)
        let leading = YTicks(scale: index.scales[.leading])
        let trailing = YTicks(scale: index.scales[.trailing])
        let grid = leading.values.isEmpty ? trailing : leading
        return VStack(spacing: 4) {
            Chart(content: marks)
                .chartXScale(domain: visible.start...visible.end)
                .chartYScale(domain: 0.0...1.0)
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(values: grid.positions) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    }
                    AxisMarks(position: .leading, values: leading.positions) { value in
                        AxisValueLabel {
                            Text(verbatim: yLabel(at: value.index, of: leading, side: .leading))
                        }
                    }
                    AxisMarks(position: .trailing, values: trailing.positions) { value in
                        AxisValueLabel {
                            Text(verbatim: yLabel(at: value.index, of: trailing, side: .trailing))
                        }
                    }
                }
                .chartPlotStyle { $0.clipped() }
                .chartOverlay { proxy in
                    gapOverlay(proxy, visible: visible, topMarks: topMarks)
                }
            xAxisLabels(xTicks, visible: visible)
        }
    }

    /// X labels in a row under the plot, each centred on its tick (RF-2.4). The row keeps its height while there are
    /// no ticks yet, so the plot does not jump on the first measured frame.
    private func xAxisLabels(_ ticks: [XTick], visible: DateInterval) -> some View {
        let centers: [CGFloat] = ticks.map { tick in
            plotFrame.minX + plotFrame.width * tick.position.timeIntervalSince(visible.start) / visible.duration
        }
        return ZStack(alignment: .topLeading) {
            Text(verbatim: " ").hidden()
            XAxisLabelRow(centers: centers, ordinals: ticks.map(\.ordinal)) {
                ForEach(ticks.indices, id: \.self) { position in
                    Text(verbatim: ticks[position].label)
                }
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .clipped()
    }

    /// X ticks with their labels (A-7, A-8). Day and two-day ticks of bands stand under the middle of their day,
    /// like the bands (D-7, D-9): they are taken from the window widened by a day to the left, so a day whose middle
    /// is visible keeps its label, and only ticks whose middle is visible stay (After critic K-7). Other ticks, and
    /// all ticks of lines, stay on their date. A label is formatted from the tick date, not from its position.
    private func xAxisTicks(in visible: DateInterval, centersDayTicks: Bool) -> [XTick] {
        let xAxis = configuration.xAxis
        guard let ticks = xAxis.ticks(in: visible, plotWidth: Double(plotFrame.width)) else { return [] }
        guard centersDayTicks, ticks.granularity == .day || ticks.granularity == .twoDays else {
            return ticks.dates.map {
                XTick(
                    position: $0,
                    label: xAxis.label($0, ticks.granularity),
                    ordinal: ticks.granularity.ordinal(of: $0, in: xAxis.calendar)
                )
            }
        }
        let start = xAxis.calendar.date(byAdding: .day, value: -1, to: visible.start) ?? visible.start
        let widened = DateInterval(start: start, end: visible.end)
        let width = Double(plotFrame.width) * widened.duration / visible.duration
        guard let wide = xAxis.ticks(in: widened, plotWidth: width) else { return [] }
        return wide.dates.compactMap { date in
            let middle = xAxis.calendar.middleOfDay(containing: date)
            guard visible.contains(middle) else { return nil }
            return XTick(
                position: middle,
                label: xAxis.label(date, wide.granularity),
                ordinal: wide.granularity.ordinal(of: date, in: xAxis.calendar)
            )
        }
    }

    private func yLabel(at index: Int, of ticks: YTicks, side: AxisSide) -> String {
        guard ticks.values.indices.contains(index) else { return "" }
        return configuration.yAxisLabel(ticks.values[index], side)
    }

    // MARK: Overlay: gaps, top marks, plot width (D-8, D-10, RF-11)

    private func gapOverlay(
        _ proxy: ChartProxy, visible: DateInterval, topMarks: [TopMark]
    ) -> some View {
        GeometryReader { geometry in
            if let anchor = proxy.plotFrame {
                let frame = geometry[anchor]
                ZStack {
                    Color.clear
                        .onChange(of: frame, initial: true) { _, measured in
                            plotFrame = measured
                        }
                    ForEach(topMarks.filter { visible.contains($0.date) }, id: \.self) { mark in
                        if let centerX = proxy.position(forX: mark.date) {
                            topMarkContent(mark)
                                .fixedSize()
                                .padding(.top, 2)
                                .frame(height: frame.height, alignment: .top)
                                .position(x: frame.minX + centerX, y: frame.midY)
                                .allowsHitTesting(false)
                        }
                    }
                    ForEach(gaps, id: \.interval) { gap in
                        if let span = xSpan(of: gap.interval, in: visible, proxy: proxy) {
                            gapContent(gap)
                                .frame(width: span.upperBound - span.lowerBound, height: frame.height)
                                .contentShape(Rectangle())
                                .onTapGesture { onGapTap(gap) }
                                .position(x: frame.minX + (span.lowerBound + span.upperBound) / 2, y: frame.midY)
                        }
                    }
                }
            }
        }
    }

    /// The visible part of `interval` in plot coordinates; `nil` when nothing of it is visible.
    private func xSpan(
        of interval: DateInterval, in visible: DateInterval, proxy: ChartProxy
    ) -> ClosedRange<CGFloat>? {
        let start = max(interval.start, visible.start)
        let end = min(interval.end, visible.end)
        guard start < end,
              let lower = proxy.position(forX: start),
              let upper = proxy.position(forX: end),
              lower < upper else { return nil }
        return lower...upper
    }
}

/// X labels under the plot (MW-37 reject-fix RF-2.4, RF-9.1): each centred on its tick, kept inside the row and
/// thinned evenly by `XAxisLabelPlacement`. Swift Charts put a date label's leading edge on the tick on the device.
struct XAxisLabelRow: Layout {
    /// The x of each subview's centre in the row's coordinates, in the order of the subviews, left to right.
    let centers: [CGFloat]
    /// The step number of each subview's tick on the calendar grid (RF-9.1).
    let ordinals: [Int]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let edges = XAxisLabelPlacement.leadingEdges(
            centers: centers.map(Double.init),
            widths: sizes.map { Double($0.width) },
            ordinals: ordinals,
            rowWidth: Double(bounds.width),
            minimumGap: 4
        )
        for (index, subview) in subviews.enumerated() {
            guard index < edges.count, let leading = edges[index] else {
                subview.place(at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topLeading, proposal: .zero)
                continue
            }
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(leading), y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(sizes[index])
            )
        }
    }
}
