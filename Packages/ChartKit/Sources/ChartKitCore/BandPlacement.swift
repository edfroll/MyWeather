import Foundation

extension Calendar {
    /// The middle of the day that contains `date` in this calendar; `date` itself if the day is unknown.
    public func middleOfDay(containing date: Date) -> Date {
        guard let day = dateInterval(of: .day, for: date) else { return date }
        return day.start.addingTimeInterval(day.duration / 2)
    }
}

/// Where a drawn band stands on the plot (MW-37 D-7, reject-fix RF-2.2). While a bucket is not longer than a day, a
/// band stands in the middle of its day. A bucket longer than a day folds several days into a band dated by its
/// first day (A-12); that band stands in the middle of its bucket, kept between the middle of its first day and the
/// middle of the last day of the slice, so the line reaches the last day of the data.
public struct BandPlacement: Sendable {
    private let calendar: Calendar
    private let bucketDuration: TimeInterval
    private let lastMiddle: Date

    /// `lastDate` — the date of the last band of the drawn slice of the segment.
    public init(calendar: Calendar, decimation: Decimation, lastDate: Date) {
        self.calendar = calendar
        bucketDuration = decimation.bucketDuration
        lastMiddle = calendar.middleOfDay(containing: lastDate)
    }

    public func date(of band: ChartBand) -> Date {
        let first = calendar.middleOfDay(containing: band.date)
        guard bucketDuration > 86_400 else { return first }
        let start = (band.date.timeIntervalSinceReferenceDate / bucketDuration).rounded(.down) * bucketDuration
        let middle = Date(timeIntervalSinceReferenceDate: start + bucketDuration / 2)
        return max(first, min(middle, lastMiddle))
    }
}
