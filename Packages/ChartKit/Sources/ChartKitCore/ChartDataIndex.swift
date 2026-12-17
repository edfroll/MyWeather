import Foundation

/// What one series shows under the finger (A-13, E-4).
public enum SeriesSample: Sendable, Equatable {
    /// A line value, linearly interpolated between neighbours.
    case value(Double)
    /// The band whose calendar day contains the date.
    case band(ChartBand)
}

/// The single representation of chart data for lookups (A-9, research §4.7 п. 2): side scales, sorted points,
/// band days and prefix sums of the source values. An immutable value, built once per data change outside the view.
public struct ChartDataIndex<Key: Hashable & Sendable>: Sendable {
    private enum Tracks: Sendable {
        case lines([Key: LineTrack])
        case bands([Key: BandTrack])
    }

    /// The content the index was built from: the chart view draws it, so data and scales cannot diverge (A-9).
    public let content: ChartContent<Key>
    /// Scales of both Y sides (A-6, D-9 of MW-34).
    public let scales: AxisScales
    private let tracks: Tracks

    /// `calendar` is the chart's calendar (A-8): a band covers the calendar day of its date.
    /// A key that repeats in `content` is indexed by its first series; later ones are skipped (E-5).
    public init(content: ChartContent<Key>, calendar: Calendar, leading: AxisOptions, trailing: AxisOptions) {
        self.content = content
        scales = AxisScales(content: content, leading: leading, trailing: trailing)
        switch content {
        case .lines(let series, _):
            var lines: [Key: LineTrack] = [:]
            for line in series where lines[line.key] == nil {
                lines[line.key] = LineTrack(segments: line.segments)
            }
            tracks = .lines(lines)
        case .bands(let series):
            var bands: [Key: BandTrack] = [:]
            for band in series where bands[band.key] == nil {
                bands[band.key] = BandTrack(segments: band.segments, calendar: calendar)
            }
            tracks = .bands(bands)
        }
    }

    /// `nil` when the key is unknown or the series has no data at `date` (A-13, E-4).
    public func sample(at date: Date, key: Key) -> SeriesSample? {
        switch tracks {
        case .lines(let lines): lines[key]?.value(at: date).map(SeriesSample.value)
        case .bands(let bands): bands[key]?.band(at: date).map(SeriesSample.band)
        }
    }

    /// Whether the finger is on data (A-14, E-6): `date` is outside every gap, taken as `[start, end)`,
    /// and at least one series has a sample there. The empty tail after the current hour needs no clock:
    /// the series end there.
    public func hasData(at date: Date, outside gaps: [DataGap]) -> Bool {
        let inGap = gaps.contains { gap in gap.interval.start <= date && date < gap.interval.end }
        guard !inGap else { return false }
        switch tracks {
        case .lines(let lines): return lines.values.contains { $0.value(at: date) != nil }
        case .bands(let bands): return bands.values.contains { $0.band(at: date) != nil }
        }
    }

    /// Mean of the source values in `interval` from prefix sums, O(log n) (A-49, E-7): line points with
    /// `start ≤ date ≤ end`; bands whose day overlaps the interval, weighted by `count`. `nil` without values.
    public func mean(in interval: DateInterval, key: Key) -> Double? {
        switch tracks {
        case .lines(let lines): lines[key]?.mean(in: interval)
        case .bands(let bands): bands[key]?.mean(in: interval)
        }
    }
}

/// Points of one line series sorted by date, with prefix sums of their values (E-3, E-7).
private struct LineTrack: Sendable {
    private let dates: [Date]
    /// Non-finite values are stored as `nil`.
    private let values: [Double?]
    /// Segment ordinal of each point: no interpolation across segments.
    private let segmentOrdinals: [Int]
    /// `prefixSums[i]` is the sum of the non-nil values before index `i`; `prefixCounts[i]` is their number.
    private let prefixSums: [Double]
    private let prefixCounts: [Int]

    init(segments: [ChartSegment<ChartPoint>]) {
        let points = segments.enumerated()
            .flatMap { ordinal, segment in segment.elements.map { (point: $0, ordinal: ordinal) } }
            .enumerated()
            .sorted { ($0.element.point.date, $0.offset) < ($1.element.point.date, $1.offset) }
            .map(\.element)
        dates = points.map(\.point.date)
        values = points.map { Self.finite($0.point.value) }
        segmentOrdinals = points.map(\.ordinal)

        var sums = [0.0]
        var counts = [0]
        for value in values {
            sums.append((sums.last ?? 0) + (value ?? 0))
            counts.append((counts.last ?? 0) + (value == nil ? 0 : 1))
        }
        prefixSums = sums
        prefixCounts = counts
    }

    func value(at date: Date) -> Double? {
        let next = dates.firstIndex(onOrAfter: date) { $0 }
        if next < dates.count, dates[next] == date { return values[next] }
        guard next > 0, next < dates.count, segmentOrdinals[next - 1] == segmentOrdinals[next],
              let lower = values[next - 1], let upper = values[next] else { return nil }
        let fraction = date.timeIntervalSince(dates[next - 1]) / dates[next].timeIntervalSince(dates[next - 1])
        return lower + (upper - lower) * fraction
    }

    func mean(in interval: DateInterval) -> Double? {
        let lower = dates.firstIndex(onOrAfter: interval.start) { $0 }
        let upper = dates.firstIndex(after: interval.end) { $0 }
        let count = prefixCounts[upper] - prefixCounts[lower]
        guard count > 0 else { return nil }
        return (prefixSums[upper] - prefixSums[lower]) / Double(count)
    }

    private static func finite(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return value
    }
}

/// Bands of one series sorted by their calendar day, with prefix sums weighted by `count` (E-4, E-7).
private struct BandTrack: Sendable {
    private let bands: [ChartBand]
    private let days: [DateInterval]
    /// `prefixSums[i]` is the sum of `avg · count` before index `i`; `prefixCounts[i]` is the sum of `count`.
    private let prefixSums: [Double]
    private let prefixCounts: [Int]

    init(segments: [ChartSegment<ChartBand>], calendar: Calendar) {
        let dated = segments.flatMap(\.elements)
            .compactMap { band in calendar.dateInterval(of: .day, for: band.date).map { (band: band, day: $0) } }
            .enumerated()
            .sorted { ($0.element.day.start, $0.offset) < ($1.element.day.start, $1.offset) }
            .map(\.element)
        bands = dated.map(\.band)
        days = dated.map(\.day)

        var sums = [0.0]
        var counts = [0]
        for band in bands {
            let weight = band.avg.isFinite ? Swift.max(0, band.count) : 0
            // `nan * 0` is `nan`: a band without weight adds nothing.
            sums.append((sums.last ?? 0) + (weight > 0 ? band.avg * Double(weight) : 0))
            counts.append((counts.last ?? 0) + weight)
        }
        prefixSums = sums
        prefixCounts = counts
    }

    func band(at date: Date) -> ChartBand? {
        let next = days.firstIndex(after: date) { $0.start }
        guard next > 0, date < days[next - 1].end else { return nil }
        return bands[next - 1]
    }

    func mean(in interval: DateInterval) -> Double? {
        let lower = days.firstIndex(after: interval.start) { $0.end }
        let upper = days.firstIndex(onOrAfter: interval.end) { $0.start }
        guard upper > lower else { return nil }
        let count = prefixCounts[upper] - prefixCounts[lower]
        guard count > 0 else { return nil }
        return (prefixSums[upper] - prefixSums[lower]) / Double(count)
    }
}
