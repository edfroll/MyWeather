import Charts
import SwiftUI

/// Pannable line chart: direction lock on the first move (D-3) and stolen-gesture cancel via @GestureState (D-4).
struct PrototypeChart: View {
    let attachment: GestureAttachment
    @Binding var isChartPanning: Bool

    private enum Mode: Equatable {
        case idle
        case panning(startLower: Double)
        case yielded
    }

    private struct Point: Identifiable {
        let hour: Double
        let value: Double
        var id: Double { hour }
    }

    private static let dataRange = 0.0...168.0
    private static let visibleSpan = 24.0
    private static let hoursPerPoint = visibleSpan / 320
    private static let points: [Point] = stride(from: 0.0, through: 168.0, by: 1.0).map { hour in
        Point(hour: hour, value: 10 + 8 * sin(hour / 24 * 2 * .pi))
    }

    @State private var lower = 0.0
    @State private var mode: Mode = .idle
    @State private var endedCount = 0
    @State private var cancelledCount = 0
    @GestureState private var isTouching = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: statusLine)
                .font(.caption.monospaced())
            Chart(Self.points) { point in
                LineMark(x: .value("Hour", point.hour), y: .value("Value", point.value))
            }
            .chartXScale(domain: lower...(lower + Self.visibleSpan))
            .chartPlotStyle { $0.clipped() }
            .frame(height: 220)
            .contentShape(Rectangle())
            .modifier(AttachedGesture(attachment: attachment, gesture: drag))
        }
        .onChange(of: isTouching) { _, touching in
            guard !touching, mode != .idle else { return }
            cancelledCount += 1
            finish()
        }
    }

    private var statusLine: String {
        let window = "\(Int(lower))…\(Int(lower + Self.visibleSpan)) h"
        return "\(modeName) · ended \(endedCount) · cancelled \(cancelledCount) · \(window)"
    }

    private var modeName: String {
        switch mode {
        case .idle: "idle"
        case .panning: "panning"
        case .yielded: "yielded"
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($isTouching) { _, state, _ in state = true }
            .onChanged { value in
                switch mode {
                case .idle:
                    let horizontal = abs(value.translation.width)
                    let vertical = abs(value.translation.height)
                    if horizontal > vertical {
                        mode = .panning(startLower: lower)
                        isChartPanning = true
                    } else {
                        mode = .yielded
                    }
                case .panning(let startLower):
                    lower = clampedLower(startLower - value.translation.width * Self.hoursPerPoint)
                case .yielded:
                    break
                }
            }
            .onEnded { _ in
                endedCount += 1
                finish()
            }
    }

    private func clampedLower(_ candidate: Double) -> Double {
        min(max(candidate, Self.dataRange.lowerBound), Self.dataRange.upperBound - Self.visibleSpan)
    }

    private func finish() {
        mode = .idle
        isChartPanning = false
    }
}

private struct AttachedGesture<G: Gesture>: ViewModifier {
    let attachment: GestureAttachment
    let gesture: G

    @ViewBuilder
    func body(content: Content) -> some View {
        switch attachment {
        case .highPriority: content.highPriorityGesture(gesture)
        case .simultaneous: content.simultaneousGesture(gesture)
        case .plain: content.gesture(gesture)
        case .uikit: content // never used: PrototypePage shows UIKitGestureChart for .uikit
        }
    }
}
