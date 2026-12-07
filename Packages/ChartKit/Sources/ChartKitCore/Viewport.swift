import Foundation

/// The chart's time window: the whole axis, the visible part and the zoom limits (A-9, D-1…D-3).
/// Pan, zoom and clamp are pure: each returns a new value, and `visible` always stays within the limits.
public struct Viewport: Sendable, Equatable {
    /// The drawn range is `visible` extended by this share of its length on each side (research №7).
    private static let renderBufferFraction = 0.5

    /// The whole axis. `visible` never leaves it: the limit is the axis, not the data (A-14).
    public let fullDomain: DateInterval
    /// The visible window: `minSpan ≤ duration ≤ maxSpan`, inside `fullDomain`.
    public let visible: DateInterval
    /// The shortest window after normalization: `0 ≤ minSpan ≤ maxSpan`.
    public let minSpan: TimeInterval
    /// The longest window after normalization: `maxSpan ≤ fullDomain.duration`.
    public let maxSpan: TimeInterval

    /// Normalizes the limits (D-2): `maxSpan` is clamped to `0...fullDomain.duration` (`NaN` means the whole axis),
    /// `minSpan` to `0...maxSpan` (`NaN` means 0). `visible` is clamped in length around its center
    /// and moved inside `fullDomain`.
    public init(fullDomain: DateInterval, visible: DateInterval, minSpan: TimeInterval, maxSpan: TimeInterval) {
        let longest = maxSpan.isNaN ? fullDomain.duration : Swift.min(Swift.max(0, maxSpan), fullDomain.duration)
        let shortest = minSpan.isNaN ? 0 : Swift.min(Swift.max(0, minSpan), longest)
        let duration = Self.limited(visible.duration, minSpan: shortest, maxSpan: longest)
        let center = visible.start.addingTimeInterval(visible.duration / 2)
        let start = Self.start(center.addingTimeInterval(-duration / 2), duration: duration, inside: fullDomain)
        self.init(
            fullDomain: fullDomain,
            checkedVisible: DateInterval(start: start, duration: duration),
            minSpan: shortest,
            maxSpan: longest
        )
    }

    private init(fullDomain: DateInterval, checkedVisible: DateInterval, minSpan: TimeInterval, maxSpan: TimeInterval) {
        self.fullDomain = fullDomain
        self.visible = checkedVisible
        self.minSpan = minSpan
        self.maxSpan = maxSpan
    }

    /// The same limits with a new visible window, clamped around its center (resets, «Full Range»).
    public func showing(_ interval: DateInterval) -> Viewport {
        Viewport(fullDomain: fullDomain, visible: interval, minSpan: minSpan, maxSpan: maxSpan)
    }

    /// Moves the window by `offset` seconds (positive is later). Stops at the edges of `fullDomain`;
    /// the length does not change. A non-finite offset changes nothing.
    public func panned(by offset: TimeInterval) -> Viewport {
        guard offset.isFinite else { return self }
        let start = Self.start(visible.start.addingTimeInterval(offset), duration: visible.duration, inside: fullDomain)
        return with(visible: DateInterval(start: start, duration: visible.duration))
    }

    /// Divides the window length by `scale` (pinch magnification: above 1 zooms in) and keeps `anchor`
    /// at the same share of the window. The length is clamped to `minSpan...maxSpan`, then the window is moved
    /// inside `fullDomain`. An anchor outside `visible` is taken at the nearest edge.
    /// A non-positive or non-finite scale, or a window of zero length, changes nothing.
    public func zoomed(by scale: Double, around anchor: Date) -> Viewport {
        guard scale.isFinite, scale > 0, visible.duration > 0 else { return self }
        let duration = Self.limited(visible.duration / scale, minSpan: minSpan, maxSpan: maxSpan)
        let anchorOffset = Swift.min(Swift.max(0, anchor.timeIntervalSince(visible.start)), visible.duration)
        let share = anchorOffset / visible.duration
        let anchorDate = visible.start.addingTimeInterval(anchorOffset)
        let start = Self.start(anchorDate.addingTimeInterval(-share * duration), duration: duration, inside: fullDomain)
        return with(visible: DateInterval(start: start, duration: duration))
    }

    /// The range to draw: `visible` extended by half its length on each side (research №7).
    /// Not cut by `fullDomain`: slicing the data already stops at its ends (D-4).
    public var renderWindow: DateInterval {
        let buffer = visible.duration * Self.renderBufferFraction
        return DateInterval(start: visible.start.addingTimeInterval(-buffer), duration: visible.duration + 2 * buffer)
    }

    private func with(visible: DateInterval) -> Viewport {
        Viewport(fullDomain: fullDomain, checkedVisible: visible, minSpan: minSpan, maxSpan: maxSpan)
    }

    private static func limited(
        _ duration: TimeInterval,
        minSpan: TimeInterval,
        maxSpan: TimeInterval
    ) -> TimeInterval {
        Swift.min(Swift.max(duration, minSpan), maxSpan)
    }

    /// The start of a window of `duration` (not longer than `domain`) moved the least to fit inside `domain`.
    private static func start(_ start: Date, duration: TimeInterval, inside domain: DateInterval) -> Date {
        guard duration < domain.duration else { return domain.start }
        let latest = domain.end.addingTimeInterval(-duration)
        return Swift.min(Swift.max(start, domain.start), latest)
    }
}
