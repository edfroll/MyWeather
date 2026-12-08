import Foundation

/// Hours one history source does not have (A-23): moments `[interval.start, interval.end)` of the assembled grid.
package struct SourceGap: Sendable, Equatable {
    package let interval: DateInterval
    /// The source's metrics: `HistoryAssembler.archiveMetrics` or `HistoryAssembler.uvMetrics`.
    package let metrics: Set<Metric>

    package init(interval: DateInterval, metrics: Set<Metric>) {
        self.interval = interval
        self.metrics = metrics
    }
}

/// History of one range: Archive and Historical Forecast on one grid (A-23).
package struct AssembledHistory: Sendable, Equatable {
    /// Always the 10 history metrics (D-6); NaN where the source has no hour or sent null.
    package let grid: HourlyGrid
    /// Archive gaps ascending, then uv gaps ascending (D-5).
    package let gaps: [SourceGap]

    package init(grid: HourlyGrid, gaps: [SourceGap]) {
        self.grid = grid
        self.gaps = gaps
    }
}

/// Archive + Historical Forecast seam by moment, not by array index (A-23, research §3.1).
package enum HistoryAssembler {
    package static let archiveMetrics: [Metric] = OpenMeteoRequest.archiveHourly
    package static let uvMetrics: [Metric] = [.uvIndex]

    /// One grid over moments `range.start + k · 1 h` with `t <= range.end` and `t <= now` (D-2, D-3).
    /// `archive` and `uv` are the parts the cache holds for each source, in any coverage (D-1):
    /// a later part wins on shared moments; moments outside the grid are dropped.
    /// `gaps` — moments no part of a source covers (D-5).
    /// Throws `.decoding` if a part starts off the grid step or lacks a metric of its source (D-4).
    package static func assemble(archive: [HourlyGrid], uv uvParts: [HourlyGrid], range: DateInterval,
                                 now: Date) throws(WeatherError) -> AssembledHistory {
        let count = momentCount(range: range, now: now)
        var columns: [Metric: [Float]] = [:]
        var gaps: [SourceGap] = []
        for (parts, metrics) in [(archive, archiveMetrics), (uvParts, uvMetrics)] {
            let covered = try merge(parts, metrics: metrics, origin: range.start, count: count, into: &columns)
            gaps += missingRuns(covered).map { run in
                SourceGap(interval: DateInterval(start: moment(run.lowerBound, from: range.start),
                                                 end: moment(run.upperBound, from: range.start)),
                          metrics: Set(metrics))
            }
        }
        let grid = try HourlyGrid(start: range.start, count: count, values: columns)
        return AssembledHistory(grid: grid, gaps: gaps)
    }

    /// Moments of the grid: 0 if the range is empty or starts after `now` (D-2).
    private static func momentCount(range: DateInterval, now: Date) -> Int {
        let last = min(range.end, now)
        guard range.duration > 0, last >= range.start else { return 0 }
        return Int((last.timeIntervalSince(range.start) / HourlyGrid.step).rounded(.down)) + 1
    }

    /// Writes NaN columns of `metrics` into `columns`, then copies every part over them in order (D-1).
    /// Returns which moments some part covered (D-5).
    private static func merge(_ parts: [HourlyGrid], metrics: [Metric], origin: Date, count: Int,
                              into columns: inout [Metric: [Float]]) throws(WeatherError) -> [Bool] {
        var covered = [Bool](repeating: false, count: count)
        for metric in metrics {
            columns[metric] = [Float](repeating: .nan, count: count)
        }
        for part in parts {
            let offset = try steps(from: origin, to: part.start)
            let lower = max(0, offset)
            let upper = min(count, offset + part.count)
            for metric in metrics {
                guard let source = part.values[metric] else { throw .decoding }
                guard lower < upper else { continue }
                columns[metric, default: []].replaceSubrange(
                    lower..<upper, with: source[(lower - offset)..<(upper - offset)])
            }
            if lower < upper {
                covered.replaceSubrange(lower..<upper, with: repeatElement(true, count: upper - lower))
            }
        }
        return covered
    }

    /// Whole steps from `origin` to `instant`; `.decoding` if `instant` is off the step (D-4).
    private static func steps(from origin: Date, to instant: Date) throws(WeatherError) -> Int {
        let value = instant.timeIntervalSince(origin) / HourlyGrid.step
        guard value.rounded() == value else { throw .decoding }
        return Int(value)
    }

    /// Index runs `lower..<upper` where `covered` is false, ascending.
    private static func missingRuns(_ covered: [Bool]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var runStart: Int?
        for index in 0...covered.count {
            let isMissing = index < covered.count && !covered[index]
            if isMissing, runStart == nil {
                runStart = index
            }
            if !isMissing, let first = runStart {
                runs.append(first..<index)
                runStart = nil
            }
        }
        return runs
    }

    private static func moment(_ index: Int, from origin: Date) -> Date {
        origin.addingTimeInterval(Double(index) * HourlyGrid.step)
    }
}
