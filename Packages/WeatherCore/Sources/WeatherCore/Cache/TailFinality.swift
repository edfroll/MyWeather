import Foundation

/// The archive tail (A-30): the last `tailDays` local days are re-fetched; older hours never change.
package enum TailFinality {
    /// N = 3: today, yesterday and the day before, in the location's time zone (A-30).
    package static let tailDays = 3

    /// The instant up to which hours `[chunkStart, chunkEnd)` fetched at `fetchedAt` are final (A-30):
    /// the start of the earliest local day that is at most `tailDays` days old at `fetchedAt`, clamped to the chunk.
    /// nil — no final hours; `chunkEnd` — the whole chunk is final.
    /// Calendar days, not 48 h: days across a DST change last 23 or 25 hours (D-2).
    package static func finalThrough(chunkStart: Date, chunkEnd: Date, fetchedAt: Date,
                                     timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: fetchedAt)
        guard let shifted = calendar.date(byAdding: .day, value: -(tailDays - 1), to: today) else { return nil }
        let tailStart = calendar.startOfDay(for: shifted)
        guard tailStart > chunkStart else { return nil }
        return min(tailStart, chunkEnd)
    }
}
