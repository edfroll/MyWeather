import Charts
import SwiftUI

/// One pager page: vertical scroll with a pannable chart, a chips row, a static chart and filler cards.
struct PrototypePage: View {
    let index: Int
    let attachment: GestureAttachment
    @Binding var isChartPanning: Bool

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                Text(verbatim: "Page \(index + 1)")
                    .font(.largeTitle.bold())
                Text(verbatim: "Swipe here → next page")
                    .foregroundStyle(.secondary)
                if attachment == .uikit {
                    UIKitGestureChart(isChartPanning: $isChartPanning)
                } else {
                    PrototypeChart(attachment: attachment, isChartPanning: $isChartPanning)
                }
                ChipsRow()
                ScrollableBarChart()
                StaticBarChart()
                ForEach(1...4, id: \.self) { filler in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.quaternary)
                        .frame(height: 180)
                        .overlay { Text(verbatim: "Filler \(filler)") }
                }
            }
            .padding()
        }
        .scrollDisabled(isChartPanning)
        .refreshable {
            try? await Task.sleep(for: .seconds(1))
        }
    }
}

private struct ChipsRow: View {
    private let titles = [
        "Temperature", "Feels like", "Precipitation", "Humidity", "Wind",
        "Gusts", "Pressure", "Cloud cover", "UV index",
    ]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(titles, id: \.self) { title in
                    Text(verbatim: title)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.quaternary, in: Capsule())
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// Natively scrollable bars, like the precipitation card on S1 (A-50): its drag must not page (UX §2.3).
private struct ScrollableBarChart: View {
    var body: some View {
        Chart(-7..<11, id: \.self) { day in
            BarMark(x: .value("Day", day), y: .value("Rain", abs(day * 3) % 8))
        }
        .chartScrollableAxes(.horizontal)
        .chartXVisibleDomain(length: 7)
        .frame(height: 160)
    }
}

/// Chart without gestures: a horizontal swipe over it must page (UX §2.3, daily chart row).
private struct StaticBarChart: View {
    var body: some View {
        Chart(0..<10, id: \.self) { day in
            BarMark(x: .value("Day", day), y: .value("Value", (day * 7) % 10 + 2))
        }
        .frame(height: 160)
    }
}
