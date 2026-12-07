import Foundation

extension RandomAccessCollection {
    /// The first element whose date is on or after `date`, or `endIndex` when there is none (A-13, research №6).
    /// The collection must be sorted by `dateOf`, ascending; among equal dates the first one is returned.
    /// One search serves both the data index (MW-35) and the render window (MW-36).
    public func firstIndex(onOrAfter date: Date, by dateOf: (Element) -> Date) -> Index {
        var low = startIndex
        var remaining = count
        while remaining > 0 {
            let half = remaining / 2
            let middle = index(low, offsetBy: half)
            if dateOf(self[middle]) < date {
                low = index(after: middle)
                remaining -= half + 1
            } else {
                remaining = half
            }
        }
        return low
    }

    /// The first element whose date is strictly after `date`, or `endIndex` when there is none. Same ordering
    /// contract as `firstIndex(onOrAfter:by:)`; linear in the number of elements equal to `date`.
    /// Module-internal: the data index (MW-35) and the right edge of the render window (MW-36) use it.
    func firstIndex(after date: Date, by dateOf: (Element) -> Date) -> Index {
        var index = firstIndex(onOrAfter: date, by: dateOf)
        while index != endIndex, dateOf(self[index]) == date {
            formIndex(after: &index)
        }
        return index
    }
}
