import Foundation

/// Min/max decimation of what is drawn (A-12, research №8, D-5…D-7). The visible span is cut into buckets
/// of one pixel: `density` pixels per point, the display scale or 1 during a gesture. Buckets are aligned
/// to a fixed time grid, so a pan does not move their edges. Only drawing is decimated: the crosshair
/// and `mean(in:)` read the full data.
public struct Decimation: Sendable, Equatable {
    /// The length of one bucket in seconds.
    public let bucketDuration: TimeInterval

    /// `nil` when the visible span, the plot width or the density is not positive and finite.
    public init?(visible: DateInterval, plotWidth: Double, density: Double) {
        guard visible.duration > 0, visible.duration.isFinite,
              plotWidth > 0, plotWidth.isFinite,
              density > 0, density.isFinite else { return nil }
        bucketDuration = visible.duration / (plotWidth * density)
    }

    /// Each bucket keeps its lowest and its highest point in their input order; on equal values the earlier one.
    /// A point without a finite value closes the current bucket and comes out with a `nil` value;
    /// a run of such points gives one `nil`, at the date of the first: a break stays a break.
    public func points(_ points: some Sequence<ChartPoint>) -> [ChartPoint] {
        var result: [ChartPoint] = []
        var bucket: PointBucket?
        for point in points {
            guard let value = point.value, value.isFinite else {
                bucket?.flush(into: &result)
                bucket = nil
                let previousIsBreak = result.last.map { $0.value == nil } ?? false
                if !previousIsBreak {
                    result.append(ChartPoint(date: point.date, value: nil))
                }
                continue
            }
            let key = bucketKey(of: point.date)
            if bucket?.key == key {
                bucket?.add(point, value: value)
            } else {
                bucket?.flush(into: &result)
                bucket = PointBucket(key: key, point: point, value: value)
            }
        }
        bucket?.flush(into: &result)
        return result
    }

    /// Each bucket folds into one band dated by its first band: the minimum of minimums, the maximum of maximums
    /// and `avg` weighted by `count` (A-12). `count` is the sum of the counts that weigh `avg`: bands with a finite
    /// `avg`, negative counts as 0. Non-finite values are skipped; without any positive count `avg` is the plain
    /// mean. A bucket of one band keeps it unchanged.
    public func bands(_ bands: some Sequence<ChartBand>) -> [ChartBand] {
        var result: [ChartBand] = []
        var bucket: BandBucket?
        for band in bands {
            let key = bucketKey(of: band.date)
            if bucket?.key == key {
                bucket?.add(band)
            } else {
                if let bucket { result.append(bucket.folded) }
                bucket = BandBucket(key: key, band: band)
            }
        }
        if let bucket { result.append(bucket.folded) }
        return result
    }

    /// A `Double` after `floor`, never converted to `Int`: no trap on any date.
    private func bucketKey(of date: Date) -> Double {
        (date.timeIntervalSinceReferenceDate / bucketDuration).rounded(.down)
    }
}

private struct PointBucket {
    struct Extreme {
        let point: ChartPoint
        let value: Double
        let order: Int
    }

    let key: Double
    private var lowest: Extreme
    private var highest: Extreme
    private var count = 1

    init(key: Double, point: ChartPoint, value: Double) {
        self.key = key
        let extreme = Extreme(point: point, value: value, order: 0)
        lowest = extreme
        highest = extreme
    }

    mutating func add(_ point: ChartPoint, value: Double) {
        let extreme = Extreme(point: point, value: value, order: count)
        count += 1
        if value < lowest.value { lowest = extreme }
        if value > highest.value { highest = extreme }
    }

    func flush(into result: inout [ChartPoint]) {
        if lowest.order == highest.order {
            result.append(lowest.point)
        } else if lowest.order < highest.order {
            result.append(lowest.point)
            result.append(highest.point)
        } else {
            result.append(highest.point)
            result.append(lowest.point)
        }
    }
}

private struct BandBucket {
    let key: Double
    private let first: ChartBand
    private var members = 1
    private var minimum: Double?
    private var maximum: Double?
    private var weightedSum = 0.0
    private var weight = 0
    private var plainSum = 0.0
    private var plainCount = 0

    init(key: Double, band: ChartBand) {
        self.key = key
        first = band
        include(band)
    }

    mutating func add(_ band: ChartBand) {
        members += 1
        include(band)
    }

    var folded: ChartBand {
        guard members > 1 else { return first }
        let avg: Double
        if weight > 0 {
            avg = weightedSum / Double(weight)
        } else if plainCount > 0 {
            avg = plainSum / Double(plainCount)
        } else {
            avg = first.avg
        }
        return ChartBand(
            date: first.date,
            min: minimum ?? first.min,
            avg: avg,
            max: maximum ?? first.max,
            count: weight
        )
    }

    /// Non-finite values are skipped, as in the axis scale and the data index (MW-34 D-3, MW-35).
    private mutating func include(_ band: ChartBand) {
        if band.min.isFinite { minimum = Swift.min(minimum ?? band.min, band.min) }
        if band.max.isFinite { maximum = Swift.max(maximum ?? band.max, band.max) }
        guard band.avg.isFinite else { return }
        let bandWeight = Swift.max(0, band.count)
        weightedSum += band.avg * Double(bandWeight)
        weight += bandWeight
        plainSum += band.avg
        plainCount += 1
    }
}
