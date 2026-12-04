import Foundation

extension RandomAccessCollection {
    /// The elements dated within `interval` (both ends included) plus the nearest element on each side,
    /// so that a line crossing the edge of the window is still drawn (A-12, D-4).
    /// The collection is sorted by date. An empty collection gives an empty slice; an interval before
    /// or after all elements gives only the first or the last element.
    public func slice(covering interval: DateInterval, by dateOf: (Element) -> Date) -> SubSequence {
        let lower = firstIndex(onOrAfter: interval.start, by: dateOf)
        let upper = firstIndex(after: interval.end, by: dateOf)
        let start = lower > startIndex ? index(before: lower) : lower
        let end = upper < endIndex ? index(after: upper) : upper
        return self[start..<end]
    }
}
