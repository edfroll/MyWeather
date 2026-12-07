import Charts
import SwiftUI

/// MW-33 reject-fix: the prototype chart driven by UIKit recognizers — pan, long-press crosshair, pinch, tap.
struct UIKitGestureChart: View {
    @Binding var isChartPanning: Bool

    private enum Mode: Equatable {
        case idle
        case panning(startLower: Double)
        case detailing(hour: Double)
        case zooming(startLower: Double, startSpan: Double, anchor: Double)
    }

    private struct Point: Identifiable {
        let hour: Double
        let value: Double
        var id: Double { hour }
    }

    private static let dataRange = 0.0...168.0
    private static let spanRange = 6.0...72.0
    private static let points: [Point] = stride(from: 0.0, through: 168.0, by: 1.0).map { hour in
        Point(hour: hour, value: 10 + 8 * sin(hour / 24 * 2 * .pi))
    }

    @State private var lower = 0.0
    @State private var span = 24.0
    @State private var mode: Mode = .idle
    @State private var endedCount = 0
    @State private var cancelledCount = 0
    @State private var tapCount = 0
    @State private var scrollViewCount = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: statusLine)
                .font(.caption.monospaced())
            Text(verbatim: detailLine)
                .font(.caption.monospaced())
            Chart {
                ForEach(Self.points) { point in
                    LineMark(x: .value("Hour", point.hour), y: .value("Value", point.value))
                }
                if case .detailing(let hour) = mode {
                    RuleMark(x: .value("Hour", hour))
                        .foregroundStyle(.red)
                }
            }
            .chartXScale(domain: lower...(lower + span))
            .chartPlotStyle { $0.clipped() }
            .frame(height: 220)
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    ChartGestureOverlay { event in
                        let plot = proxy.plotFrame.map { geometry[$0] } ?? geometry.frame(in: .local)
                        handle(event, plot: plot)
                    }
                }
            }
        }
    }

    // MARK: Status

    private var statusLine: String {
        "\(modeName) · ended \(endedCount) · cancelled \(cancelledCount) · taps \(tapCount)"
    }

    private var detailLine: String {
        var line = "\(Int(lower))…\(Int(lower + span)) h · span \(Int(span)) · scrollViews \(scrollViewCount)"
        if case .detailing(let hour) = mode {
            let value = Self.points[Int(hour.rounded())].value
            line += " · \(Int(hour.rounded())) h = \(String(format: "%.1f", value))"
        }
        return line
    }

    private var modeName: String {
        switch mode {
        case .idle: "idle"
        case .panning: "panning"
        case .detailing: "detailing"
        case .zooming: "zooming"
        }
    }

    // MARK: Events

    private func handle(_ event: ChartGestureEvent, plot: CGRect) {
        switch event {
        case let .pan(phase, translationX):
            handlePan(phase, translationX: translationX, plotWidth: plot.width)
        case let .press(phase, locationX):
            handlePress(phase, fraction: fraction(of: locationX, in: plot))
        case let .pinch(phase, scale, anchorX):
            handlePinch(phase, scale: scale, fraction: fraction(of: anchorX, in: plot))
        case .tap:
            tapCount += 1
        case let .attached(count):
            scrollViewCount = count
        }
    }

    /// The window follows the finger from the touch-down point: translation already holds the ~10 pt slop.
    private func handlePan(_ phase: ChartGesturePhase, translationX: CGFloat, plotWidth: CGFloat) {
        guard plotWidth > 0 else { return }
        let shift = Double(translationX / plotWidth) * span
        switch phase {
        case .began:
            mode = .panning(startLower: lower)
            isChartPanning = true
            lower = clampedLower(lower - shift, span: span)
        case .changed:
            guard case .panning(let startLower) = mode else { return }
            lower = clampedLower(startLower - shift, span: span)
        case .ended:
            endedCount += 1
            finish()
        case .cancelled:
            cancelledCount += 1
            finish()
        }
    }

    private func handlePress(_ phase: ChartGesturePhase, fraction: Double) {
        switch phase {
        case .began, .changed:
            mode = .detailing(hour: lower + fraction * span)
            isChartPanning = true
        case .ended:
            endedCount += 1
            finish()
        case .cancelled:
            cancelledCount += 1
            finish()
        }
    }

    /// Zoom keeps the hour under the pinch centroid at touch-down in place.
    private func handlePinch(_ phase: ChartGesturePhase, scale: CGFloat, fraction: Double) {
        switch phase {
        case .began:
            mode = .zooming(startLower: lower, startSpan: span, anchor: fraction)
            isChartPanning = true
        case .changed:
            guard case let .zooming(startLower, startSpan, anchor) = mode, scale > 0 else { return }
            let newSpan = min(max(startSpan / Double(scale), Self.spanRange.lowerBound), Self.spanRange.upperBound)
            let anchorHour = startLower + anchor * startSpan
            span = newSpan
            lower = clampedLower(anchorHour - anchor * newSpan, span: newSpan)
        case .ended:
            endedCount += 1
            finish()
        case .cancelled:
            cancelledCount += 1
            finish()
        }
    }

    private func fraction(of locationX: CGFloat, in plot: CGRect) -> Double {
        guard plot.width > 0 else { return 0 }
        return min(max(Double((locationX - plot.minX) / plot.width), 0), 1)
    }

    private func clampedLower(_ candidate: Double, span: Double) -> Double {
        min(max(candidate, Self.dataRange.lowerBound), Self.dataRange.upperBound - span)
    }

    private func finish() {
        mode = .idle
        isChartPanning = false
    }
}
