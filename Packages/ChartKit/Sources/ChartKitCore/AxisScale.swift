import Foundation

/// Per-side axis options (A-6, D-5).
public struct AxisOptions: Sendable, Equatable {
    /// Upper bound for the ticks, for example 100 for percentages.
    public let upperCap: Double?
    /// Extra room above a capped bound, as a factor of the capped range (research №2: 1.08).
    public let headroom: Double
    /// Decimal places of the tick labels on this side: 0 for integers, 1 for millimetres, 2 for inches (UX §8.2).
    public let labelFractionDigits: Int

    public init(upperCap: Double? = nil, headroom: Double = 1.08, labelFractionDigits: Int) {
        self.upperCap = upperCap
        self.headroom = Swift.max(1, headroom)
        // Above 15 digits `minStep` is lost in `Double` precision; from 309 `pow(10, ...)` overflows.
        self.labelFractionDigits = Swift.min(Swift.max(0, labelFractionDigits), 15)
    }
}

/// Linear map of one side's values to 0...1 and its ticks (A-6, A-7, D-4).
public struct AxisScale: Sendable, Equatable {
    private static let padding = 0.15
    private static let tolerance = 1e-9
    private static let mantissas: [Double] = [1, 2, 2.5, 5]
    private static let maxExponentSpan = 20
    /// 2^53: integers below it are exact in `Double`.
    private static let exactIntegerBound = 9_007_199_254_740_992.0

    /// Values that map to normalized 0 and 1.
    public let domain: ClosedRange<Double>
    /// Where ticks may lie: `domain` with the upper bound cut at the cap.
    public let tickRange: ClosedRange<Double>

    private let minStep: Double

    /// `nil` when `values` has no finite value.
    public init?(values: some Sequence<Double>, options: AxisOptions) {
        var lowest = Double.infinity
        var highest = -Double.infinity
        for value in values where value.isFinite {
            lowest = Swift.min(lowest, value)
            highest = Swift.max(highest, value)
        }
        guard lowest <= highest else { return nil }

        let minStep = 1 / pow(10, Double(options.labelFractionDigits))
        self.minStep = minStep
        let extent = Self.extent(lowest: lowest, highest: highest, minStep: minStep)
        let pad = Self.padding * (extent.upperBound - extent.lowerBound)
        let lower = extent.lowerBound - pad
        let upper = extent.upperBound + pad

        if let cap = options.upperCap, highest <= cap, upper > cap {
            tickRange = lower...cap
            domain = lower...(lower + (cap - lower) * options.headroom)
        } else {
            tickRange = lower...upper
            domain = lower...upper
        }
    }

    public func normalized(_ value: Double) -> Double {
        (value - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
    }

    public func value(atNormalized normalized: Double) -> Double {
        domain.lowerBound + normalized * (domain.upperBound - domain.lowerBound)
    }

    public func ticks(maxCount: Int = 5) -> [Double] {
        let limit = Swift.max(2, maxCount)
        let start = Int(floor(log10(minStep)))
        for exponent in start..<(start + Self.maxExponentSpan) {
            for mantissa in Self.mantissas {
                let step = Self.step(mantissa: mantissa, exponent: exponent)
                guard step >= minStep - Self.tolerance, isMultipleOfMinStep(step) else { continue }
                if let ticks = ticks(mantissa: mantissa, exponent: exponent, step: step, limit: limit) { return ticks }
            }
        }
        return []
    }

    private func isMultipleOfMinStep(_ step: Double) -> Bool {
        let ratio = step / minStep
        return abs(ratio - ratio.rounded()) < Self.tolerance
    }

    /// `nil` when this step gives more than `limit` ticks or the indices are not exact integers.
    private func ticks(mantissa: Double, exponent: Int, step: Double, limit: Int) -> [Double]? {
        let first = ceil(tickRange.lowerBound / step - Self.tolerance)
        let last = floor(tickRange.upperBound / step + Self.tolerance)
        guard first <= last else { return [] }
        guard last - first + 1 <= Double(limit),
              abs(first) < Self.exactIntegerBound, abs(last) < Self.exactIntegerBound else { return nil }
        return (Int(first)...Int(last)).map { index in
            index == 0 ? 0 : Self.tick(index: index, mantissa: mantissa, exponent: exponent)
        }
    }

    private static func step(mantissa: Double, exponent: Int) -> Double {
        tick(index: 1, mantissa: mantissa, exponent: exponent)
    }

    /// Computed as a product (not a running sum) so that decimal steps do not drift.
    private static func tick(index: Int, mantissa: Double, exponent: Int) -> Double {
        exponent >= 0
            ? Double(index) * mantissa * pow(10, Double(exponent))
            : Double(index) * mantissa / pow(10, Double(-exponent))
    }

    private static func extent(lowest: Double, highest: Double, minStep: Double) -> ClosedRange<Double> {
        guard highest - lowest < 2 * minStep else { return lowest...highest }
        let center = (lowest + highest) / 2
        let widened = (center - minStep)...(center + minStep)
        if lowest >= 0, widened.lowerBound < 0 { return 0...(2 * minStep) }
        return widened
    }
}

/// Scales of both sides of one chart (D-9).
public struct AxisScales: Sendable, Equatable {
    public let leading: AxisScale?
    public let trailing: AxisScale?

    public init<Key: Hashable & Sendable>(content: ChartContent<Key>, leading: AxisOptions, trailing: AxisOptions) {
        var values: [AxisSide: [Double]] = [:]
        switch content {
        case .lines(let series, _):
            for line in series {
                values[line.side, default: []].append(contentsOf: line.segments.flatMap { segment in
                    segment.elements.compactMap(\.value)
                })
            }
        case .bands(let series):
            for band in series {
                values[band.side, default: []].append(contentsOf: band.segments.flatMap { segment in
                    segment.elements.flatMap { [$0.min, $0.max] }
                })
            }
        }
        self.leading = AxisScale(values: values[.leading] ?? [], options: leading)
        self.trailing = AxisScale(values: values[.trailing] ?? [], options: trailing)
    }

    public subscript(side: AxisSide) -> AxisScale? {
        switch side {
        case .leading: leading
        case .trailing: trailing
        }
    }
}
