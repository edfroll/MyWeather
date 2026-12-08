import Foundation

/// What the cache holds for one source (A-32): hours `[start, end)`, final up to `finalThrough` (A-30).
/// MW-43 builds it from `SeriesChunk`: `end = start + hourCount · 3600`.
package struct ChunkCoverage: Sendable, Equatable {
    package let start: Date
    package let end: Date
    package let finalThrough: Date?
    package let fetchedAt: Date

    package init(start: Date, end: Date, finalThrough: Date?, fetchedAt: Date) {
        self.start = start
        self.end = end
        self.finalThrough = finalThrough
        self.fetchedAt = fetchedAt
    }
}

/// One HTTP request of a plan: local days as `OpenMeteoRequest.history(_:at:dates:)` takes them (D-5).
package struct FetchRequest: Sendable, Hashable {
    package let source: HistorySource
    package let dates: ClosedRange<LocalDate>

    package init(source: HistorySource, dates: ClosedRange<LocalDate>) {
        self.source = source
        self.dates = dates
    }
}

/// Fetch only what is missing (A-32, product §6.4).
package enum FetchPlan {
    /// A non-final tail younger than this counts as covered (A-30, D-3).
    package static let tailTTL: TimeInterval = 3600
    /// Holes with fewer whole covered days between them are fetched as one (A-32).
    package static let mergeGapDays = 14
    /// Longest request in local days, margin included (A-26).
    package static let maxRequestDays = 366

    /// Requests for `source`, newest first (D-4): `requested` minus `covered`, in local days of `timeZone`,
    /// holes closer than `mergeGapDays` merged, the right edge clamped by `source.latestEndDate`,
    /// one margin day at both edges of every merged hole, pieces of at most `maxRequestDays`.
    package static func requests(for source: HistorySource, requested: DateInterval, covered: [ChunkCoverage],
                                 timeZone: TimeZone, now: Date) -> [FetchRequest] {
        let holes = subtract(covered.compactMap { coveredRange($0, now: now) }, from: requested)
        let runs = merge(holes.map { localDays(of: $0, in: timeZone) })
        let latestEnd = source.latestEndDate(now: now, timeZone: timeZone)
        var result: [FetchRequest] = []
        for run in runs {
            let last = min(run.upperBound, latestEnd)
            guard run.lowerBound <= last else { continue }
            let withMargin = run.lowerBound.adding(days: -1)...min(last.adding(days: 1), latestEnd)
            result += split(withMargin).map { FetchRequest(source: source, dates: $0) }
        }
        return result.sorted { $0.dates.upperBound > $1.dates.upperBound }
    }

    /// `[start, end)` while the chunk is younger than `tailTTL`, otherwise `[start, finalThrough)` (D-3).
    /// nil — nothing covered.
    private static func coveredRange(_ chunk: ChunkCoverage, now: Date) -> Range<Date>? {
        let isFresh = now < chunk.fetchedAt.addingTimeInterval(tailTTL)
        let end = isFresh ? chunk.end : min(chunk.finalThrough ?? chunk.start, chunk.end)
        return chunk.start < end ? chunk.start..<end : nil
    }

    /// Parts of `requested` outside every range, ascending.
    private static func subtract(_ covered: [Range<Date>], from requested: DateInterval) -> [Range<Date>] {
        var holes: [Range<Date>] = []
        var cursor = requested.start
        for range in covered.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            guard cursor < requested.end else { break }
            if range.lowerBound > cursor {
                holes.append(cursor..<min(range.lowerBound, requested.end))
            }
            cursor = max(cursor, range.upperBound)
        }
        if cursor < requested.end {
            holes.append(cursor..<requested.end)
        }
        return holes.filter { !$0.isEmpty }
    }

    /// Local days touched by `hole`; an end at local midnight does not touch the next day (D-4 p. 2).
    private static func localDays(of hole: Range<Date>, in timeZone: TimeZone) -> ClosedRange<LocalDate> {
        let lastInstant = max(hole.lowerBound, hole.upperBound.addingTimeInterval(-1))
        return LocalDate(hole.lowerBound, in: timeZone)...LocalDate(lastInstant, in: timeZone)
    }

    /// Merges ascending runs with fewer than `mergeGapDays` whole days between them (D-4 p. 3).
    private static func merge(_ runs: [ClosedRange<LocalDate>]) -> [ClosedRange<LocalDate>] {
        var merged: [ClosedRange<LocalDate>] = []
        for run in runs {
            if let previous = merged.last, previous.upperBound.days(to: run.lowerBound) - 1 < mergeGapDays {
                merged[merged.count - 1] = previous.lowerBound...max(previous.upperBound, run.upperBound)
            } else {
                merged.append(run)
            }
        }
        return merged
    }

    /// Pieces of at most `maxRequestDays`, cut from the newest end (D-4 p. 6).
    private static func split(_ days: ClosedRange<LocalDate>) -> [ClosedRange<LocalDate>] {
        var pieces: [ClosedRange<LocalDate>] = []
        var upper = days.upperBound
        while upper >= days.lowerBound {
            let lower = max(days.lowerBound, upper.adding(days: -(maxRequestDays - 1)))
            pieces.append(lower...upper)
            upper = lower.adding(days: -1)
        }
        return pieces
    }
}
