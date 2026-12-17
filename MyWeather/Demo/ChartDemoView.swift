// Sandbox of MW-37 (D-12): a demo screen for ChartView on a device. Lives only in the MW-37-demo branch,
// never merged into develop; screens come with MW-48/MW-50.
import ChartKit
import ChartKitCore
import SwiftUI

nonisolated enum DemoKey: Hashable, Sendable {
    case primary
    case secondary
}

enum DemoScenario: Hashable, CaseIterable {
    case hour, tenDays, history

    var title: String {
        switch self {
        case .hour: "Час"
        case .tenDays: "10 дн"
        case .history: "История"
        }
    }
}

nonisolated enum HistoryRange: Hashable, CaseIterable {
    case week, month, fiveYears

    var title: String {
        switch self {
        case .week: "7 дн"
        case .month: "30 дн"
        case .fiveYears: "5 лет"
        }
    }

    var days: Int {
        switch self {
        case .week: 7
        case .month: 30
        case .fiveYears: 5 * 365
        }
    }
}

/// Synthetic data of the demo: built once, sliced per scenario.
nonisolated struct DemoData: Sendable {
    static let hour: TimeInterval = 3600
    static let day: TimeInterval = 86_400

    let calendar: Calendar
    let today: Date
    let now: Date
    let hourTemperature: [ChartPoint]
    let hourGusts: [ChartPoint]
    let historyTemperature: [ChartPoint]
    let historyPressure: [ChartPoint]
    let historyTemperatureBands: [ChartBand]
    let historyPressureBands: [ChartBand]

    init(calendar: Calendar, now: Date) {
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
        self.now = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let today = today
        hourTemperature = (0..<168).map { hourIndex in
            let hour = Double(hourIndex)
            let value = 12 + 6 * sin(2 * .pi * (hour - 9) / 24) + Double.random(in: -0.5...0.5)
            return ChartPoint(date: today.addingTimeInterval(hour * Self.hour), value: value)
        }
        hourGusts = (0..<168).map { hourIndex in
            let hour = Double(hourIndex)
            let value = 8 + 6 * sin(2 * .pi * hour / 17) + 4 * sin(2 * .pi * hour / 5)
            return ChartPoint(date: today.addingTimeInterval(hour * Self.hour), value: value)
        }
        let start = self.now.addingTimeInterval(-Double(HistoryRange.fiveYears.days) * Self.day)
        let dates = (0...(HistoryRange.fiveYears.days * 24)).map { start.addingTimeInterval(Double($0) * Self.hour) }
        historyTemperature = dates.map { date in
            let days = date.timeIntervalSinceReferenceDate / Self.day
            let hours = date.timeIntervalSinceReferenceDate / Self.hour
            let value = 10 + 10 * sin(2 * .pi * (days - 110) / 365.25) + 5 * sin(2 * .pi * (hours - 9) / 24)
            return ChartPoint(date: date, value: value)
        }
        historyPressure = dates.map { date in
            let days = date.timeIntervalSinceReferenceDate / Self.day
            return ChartPoint(date: date, value: 1013 + 10 * sin(2 * .pi * days / 9))
        }
        historyTemperatureBands = Self.daily(historyTemperature, calendar: calendar)
        historyPressureBands = Self.daily(historyPressure, calendar: calendar)
    }

    /// Folds hourly points into calendar days of the demo.
    static func daily(_ points: [ChartPoint], calendar: Calendar) -> [ChartBand] {
        var bands: [ChartBand] = []
        var day: Date?
        var values: [Double] = []
        func flush() {
            guard let day, let low = values.min(), let high = values.max() else { return }
            let mean = values.reduce(0, +) / Double(values.count)
            bands.append(ChartBand(date: day, min: low, avg: mean, max: high, count: values.count))
        }
        for point in points {
            let start = calendar.startOfDay(for: point.date)
            if start != day {
                flush()
                day = start
                values = []
            }
            if let value = point.value { values.append(value) }
        }
        flush()
        return bands
    }
}

/// State of the demo: the index is rebuilt here on every data change, never in `body` (A-9).
@Observable
final class ChartDemoModel {
    var scenario = DemoScenario.hour
    var compare = false
    var historyRange = HistoryRange.week
    var loading = false
    var failed = false
    var tickSpacing = 32.0

    private(set) var index: ChartDataIndex<DemoKey>?
    private(set) var gaps: [DataGap] = []
    private(set) var data: DemoData?
    let viewport = ChartViewportModel(viewport: Viewport(
        fullDomain: DateInterval(start: Date(), duration: 0),
        visible: DateInterval(start: Date(), duration: 0),
        minSpan: 0,
        maxSpan: 0
    ))

    /// Builds the synthetic data once, off the main actor.
    func load() async {
        guard data == nil else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let now = Date()
        data = await Task.detached { DemoData(calendar: calendar, now: now) }.value
        resetWindow()
    }

    var configuration: ChartConfiguration {
        let calendar = data?.calendar ?? Calendar(identifier: .gregorian)
        return ChartConfiguration(
            xAxis: XAxisConfiguration(calendar: calendar, minimumTickSpacing: tickSpacing) { date, granularity in
                let formatter = DateFormatter()
                formatter.calendar = calendar
                formatter.timeZone = calendar.timeZone
                switch granularity {
                case .oneHour, .twoHours, .threeHours, .sixHours, .twelveHours:
                    formatter.setLocalizedDateFormatFromTemplate("j")
                case .day, .twoDays, .week: formatter.setLocalizedDateFormatFromTemplate("EEE d")
                case .month, .quarter, .year: formatter.setLocalizedDateFormatFromTemplate("LLL yy")
                }
                return formatter.string(from: date)
            },
            yAxisLabel: { value, _ in String(format: "%.0f", value) },
            anomalyColor: .red
        )
    }

    /// A new scenario or history range: new data and a new window.
    func resetWindow() {
        guard let data else { return }
        switch scenario {
        case .hour:
            viewport.viewport = Viewport(
                fullDomain: DateInterval(start: data.today, duration: 7 * DemoData.day),
                visible: DateInterval(start: data.now, duration: DemoData.day),
                minSpan: 6 * DemoData.hour,
                maxSpan: 7 * DemoData.day
            )
        case .tenDays:
            let range = DateInterval(start: data.today, duration: 10 * DemoData.day)
            viewport.viewport = Viewport(fullDomain: range, visible: range, minSpan: 0, maxSpan: range.duration)
        case .history:
            let range = historyInterval(data)
            let minSpan = historyRange == .week ? 6 * DemoData.hour : 7 * DemoData.day
            viewport.viewport = Viewport(fullDomain: range, visible: range, minSpan: minSpan, maxSpan: range.duration)
        }
        rebuild()
    }

    func rebuild() {
        guard let data else { return }
        let content: ChartKitCore.ChartContent<DemoKey>
        switch scenario {
        case .hour:
            content = hourContent(data)
            gaps = []
        case .tenDays:
            let segment = ChartSegment(elements: tenDays(data))
            content = .bands([BandSeries(key: .primary, side: .leading, segments: [segment])])
            gaps = []
        case .history:
            content = historyContent(data)
        }
        let options = AxisOptions(labelFractionDigits: 0)
        index = ChartDataIndex(content: content, calendar: data.calendar, leading: options, trailing: options)
    }

    func tapGap(_ gap: DataGap) {
        guard gap.kind == .failed else { return }
        failed = false
        rebuild()
        Task {
            try? await Task.sleep(for: .seconds(1))
            loading = false
            rebuild()
        }
    }

    private func hourContent(_ data: DemoData) -> ChartKitCore.ChartContent<DemoKey> {
        let temperature = ChartSegment(elements: data.hourTemperature)
        var series = [LineSeries(key: DemoKey.primary, side: .leading, segments: [temperature])]
        if compare {
            series.append(LineSeries(
                key: .secondary, side: .trailing, segments: [ChartSegment(elements: data.hourGusts)], threshold: 15
            ))
        }
        var nights: [DateInterval] = [DateInterval(start: data.today, duration: 6 * DemoData.hour)]
        var marks: [TopMark] = []
        for day in 0..<7 {
            let dayStart = data.today.addingTimeInterval(Double(day) * DemoData.day)
            let evening = dayStart.addingTimeInterval(21 * DemoData.hour)
            nights.append(DateInterval(start: evening, duration: 9 * DemoData.hour))
            marks.append(TopMark(date: dayStart.addingTimeInterval(6 * DemoData.hour), id: 2 * day))
            marks.append(TopMark(date: dayStart.addingTimeInterval(21 * DemoData.hour), id: 2 * day + 1))
        }
        return .lines(series, decorations: LineDecorations(backgroundIntervals: nights, topMarks: marks))
    }

    private func tenDays(_ data: DemoData) -> [ChartBand] {
        (0..<10).map { day in
            let low = Double(8 + day % 3)
            let high = low + Double(8 + day % 4)
            let date = data.today.addingTimeInterval(Double(day) * DemoData.day)
            return ChartBand(date: date, min: low, avg: (low + high) / 2, max: high, count: 24)
        }
    }

    private func historyInterval(_ data: DemoData) -> DateInterval {
        let duration = Double(historyRange.days) * DemoData.day
        return DateInterval(start: data.now.addingTimeInterval(-duration), duration: duration)
    }

    private func historyContent(_ data: DemoData) -> ChartKitCore.ChartContent<DemoKey> {
        let range = historyInterval(data)
        var dataStart = range.start
        gaps = []
        if loading {
            dataStart = range.start.addingTimeInterval(range.duration * 0.4)
            let interval = DateInterval(start: range.start, end: dataStart)
            gaps = [DataGap(interval: interval, kind: failed ? .failed : .loading)]
        }
        func kept<Element>(_ elements: [Element], date: (Element) -> Date) -> [ChartSegment<Element>] {
            [ChartSegment(elements: elements.filter { dataStart <= date($0) && date($0) <= range.end })]
        }
        if historyRange == .week {
            return .lines([
                LineSeries(key: .primary, side: .leading, segments: kept(data.historyTemperature, date: \.date)),
                LineSeries(key: .secondary, side: .trailing, segments: kept(data.historyPressure, date: \.date)),
            ], decorations: LineDecorations())
        }
        return .bands([
            BandSeries(key: .primary, side: .leading, segments: kept(data.historyTemperatureBands, date: \.date)),
            BandSeries(key: .secondary, side: .trailing, segments: kept(data.historyPressureBands, date: \.date)),
        ])
    }
}

struct ChartDemoView: View {
    @State private var model = ChartDemoModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("Сценарий", selection: $model.scenario) {
                    ForEach(DemoScenario.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                card
                controls
                Slider(value: $model.tickSpacing, in: 24...48, step: 4) {
                    Text("Шаг X")
                }
                Text("Шаг X ≥ \(Int(model.tickSpacing)) pt")
                    .font(.footnote)
            }
            .padding(16)
        }
        .task { await model.load() }
        .onChange(of: model.scenario) { model.resetWindow() }
        .onChange(of: model.historyRange) { model.resetWindow() }
        .onChange(of: model.compare) { model.rebuild() }
        .onChange(of: model.loading) { model.rebuild() }
        .onChange(of: model.failed) { model.rebuild() }
    }

    @ViewBuilder private var card: some View {
        if let index = model.index {
            ChartView(
                index: index,
                viewport: model.viewport,
                configuration: model.configuration,
                gaps: model.gaps,
                style: { SeriesStyle(color: $0 == .primary ? .orange : .cyan) },
                onGapTap: { model.tapGap($0) },
                gap: { gap in
                    Rectangle()
                        .fill(.secondary.opacity(0.15))
                        .overlay {
                            Text(gap.kind == .failed ? "Не загружено · ↻" : "Загрузка…")
                                .font(.caption)
                        }
                },
                topMark: { mark in
                    Image(systemName: mark.id.isMultiple(of: 2) ? "sunrise.fill" : "sunset.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            )
            .padding(8)
            .frame(width: 343, height: 240)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    @ViewBuilder private var controls: some View {
        switch model.scenario {
        case .hour:
            Toggle("Сравнить", isOn: $model.compare)
            HStack {
                Button("◀ 6 ч") { pan(by: -6 * DemoData.hour) }
                Button("6 ч ▶") { pan(by: 6 * DemoData.hour) }
                Button("6 ч") { show(6 * DemoData.hour) }
                Button("24 ч") { show(DemoData.day) }
                Button("7 сут") { show(7 * DemoData.day) }
            }
            .buttonStyle(.bordered)
        case .tenDays:
            EmptyView()
        case .history:
            Picker("Диапазон", selection: $model.historyRange) {
                ForEach(HistoryRange.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack {
                Button("◀ ½") { pan(by: -model.viewport.viewport.visible.duration / 2) }
                Button("½ ▶") { pan(by: model.viewport.viewport.visible.duration / 2) }
                Button("×2") { zoom(by: 2) }
                Button("÷2") { zoom(by: 0.5) }
                Button("Весь") { show(model.viewport.viewport.fullDomain) }
            }
            .buttonStyle(.bordered)
            Toggle("Догрузка", isOn: $model.loading)
            Toggle("Ошибка", isOn: $model.failed)
                .disabled(!model.loading)
        }
    }

    private var center: Date {
        let visible = model.viewport.viewport.visible
        return visible.start.addingTimeInterval(visible.duration / 2)
    }

    private func pan(by offset: TimeInterval) {
        model.viewport.viewport = model.viewport.viewport.panned(by: offset)
    }

    private func show(_ duration: TimeInterval) {
        show(DateInterval(start: center.addingTimeInterval(-duration / 2), duration: duration))
    }

    private func show(_ interval: DateInterval) {
        model.viewport.viewport = model.viewport.viewport.showing(interval)
    }

    private func zoom(by scale: Double) {
        model.viewport.viewport = model.viewport.viewport.zoomed(by: scale, around: center)
    }
}
