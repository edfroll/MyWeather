import ChartKitCore
import Foundation
import Testing

private let hour: TimeInterval = 3600

private func hours(_ value: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: value * 3600)
}

private func interval(_ start: Double, _ end: Double) -> DateInterval {
    DateInterval(start: hours(start), end: hours(end))
}

private func isClose(_ window: DateInterval, _ start: Double, _ end: Double) -> Bool {
    abs(window.start.timeIntervalSince(hours(start))) <= 1e-6 && abs(window.end.timeIntervalSince(hours(end))) <= 1e-6
}

private func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 1e-9) -> Bool {
    abs(lhs - rhs) <= tolerance
}

private func makeViewport(
    full: DateInterval = interval(0, 168),
    visible: DateInterval = interval(24, 48),
    minSpan: TimeInterval = 6 * hour,
    maxSpan: TimeInterval = 168 * hour
) -> Viewport {
    Viewport(fullDomain: full, visible: visible, minSpan: minSpan, maxSpan: maxSpan)
}

@Suite("Viewport")
struct ViewportTests {
    @Test func validWindowIsUntouched() {
        let viewport = makeViewport()
        #expect(isClose(viewport.visible, 24, 48))
        #expect(viewport.minSpan == 6 * hour)
        #expect(viewport.maxSpan == 168 * hour)
    }

    @Test func longWindowIsClampedAroundCenter() {
        let viewport = makeViewport(visible: interval(24, 120), maxSpan: 48 * hour)
        #expect(isClose(viewport.visible, 48, 96))
    }

    @Test func shortWindowIsExpandedAroundCenter() {
        let viewport = makeViewport(visible: interval(10, 12))
        #expect(isClose(viewport.visible, 8, 14))
    }

    @Test(arguments: [(160.0, 184.0, 144.0, 168.0), (-10.0, 14.0, 0.0, 24.0)])
    func windowBeyondEdgeMovesInside(_ start: Double, _ end: Double, _ expectedStart: Double, _ expectedEnd: Double) {
        let viewport = makeViewport(visible: interval(start, end))
        #expect(isClose(viewport.visible, expectedStart, expectedEnd))
    }

    @Test(arguments: [
        (6.0, 1000.0, 6.0, 168.0),
        (6.0, Double.infinity, 6.0, 168.0),
        (6.0, Double.nan, 6.0, 168.0),
        (-5.0, 48.0, 0.0, 48.0),
        (Double.nan, 48.0, 0.0, 48.0),
        (200.0, 48.0, 48.0, 48.0),
        (6.0, -1.0, 0.0, 0.0),
    ])
    func limitsAreNormalized(_ minHours: Double, _ maxHours: Double, _ expectedMin: Double, _ expectedMax: Double) {
        let viewport = makeViewport(minSpan: minHours * hour, maxSpan: maxHours * hour)
        #expect(isClose(viewport.minSpan, expectedMin * hour))
        #expect(isClose(viewport.maxSpan, expectedMax * hour))
        #expect(viewport.visible.duration >= viewport.minSpan - 1e-6)
        #expect(viewport.visible.duration <= viewport.maxSpan + 1e-6)
        #expect(viewport.visible.start >= viewport.fullDomain.start)
        #expect(viewport.visible.end <= viewport.fullDomain.end)
    }

    @Test func zeroLengthAxis() {
        let viewport = makeViewport(
            full: interval(5, 5),
            visible: interval(0, 24),
            minSpan: 6 * hour,
            maxSpan: 24 * hour
        )
        #expect(viewport.maxSpan == 0)
        #expect(viewport.minSpan == 0)
        #expect(viewport.visible == viewport.fullDomain)
        #expect(viewport.panned(by: hour) == viewport)
        #expect(viewport.zoomed(by: 2, around: hours(5)) == viewport)
    }

    @Test func panInsideAxis() {
        #expect(isClose(makeViewport().panned(by: 10 * hour).visible, 34, 58))
    }

    @Test func panStopsAtEdges() {
        let later = makeViewport().panned(by: 1000 * hour).visible
        let earlier = makeViewport().panned(by: -1000 * hour).visible
        #expect(isClose(later, 144, 168))
        #expect(isClose(earlier, 0, 24))
        #expect(isClose(later.duration, 24 * hour))
        #expect(isClose(earlier.duration, 24 * hour))
    }

    @Test(arguments: [Double.nan, Double.infinity])
    func panWithNonFiniteOffsetChangesNothing(_ offset: Double) {
        let viewport = makeViewport()
        #expect(viewport.panned(by: offset) == viewport)
    }

    @Test func zoomAroundCenter() {
        #expect(isClose(makeViewport().zoomed(by: 2, around: hours(36)).visible, 30, 42))
    }

    @Test func zoomKeepsAnchorShare() {
        #expect(isClose(makeViewport().zoomed(by: 2, around: hours(30)).visible, 27, 39))
    }

    @Test func zoomStopsAtMinSpan() {
        #expect(isClose(makeViewport().zoomed(by: 100, around: hours(36)).visible, 33, 39))
    }

    @Test func zoomStopsAtMaxSpan() {
        #expect(isClose(makeViewport().zoomed(by: 0.01, around: hours(36)).visible, 0, 168))
    }

    @Test func zoomAtEdgeMovesWindowInside() {
        let viewport = makeViewport(visible: interval(0, 24))
        #expect(isClose(viewport.zoomed(by: 0.5, around: hours(12)).visible, 0, 48))
    }

    @Test func anchorOutsideWindowIsTakenAtEdge() {
        #expect(isClose(makeViewport().zoomed(by: 2, around: hours(100)).visible, 36, 48))
        #expect(isClose(makeViewport().zoomed(by: 2, around: hours(0)).visible, 24, 36))
    }

    @Test(arguments: [0, -1, Double.nan, Double.infinity])
    func zoomWithInvalidScaleChangesNothing(_ scale: Double) {
        let viewport = makeViewport()
        #expect(viewport.zoomed(by: scale, around: hours(36)) == viewport)
    }

    @Test func showingFullRange() {
        let viewport = makeViewport()
        #expect(viewport.showing(viewport.fullDomain).visible == viewport.fullDomain)
    }

    @Test func showingClampsAndMoves() {
        #expect(isClose(makeViewport().showing(interval(150, 200)).visible, 118, 168))
    }

    @Test func renderWindowAddsHalfOnEachSide() {
        #expect(isClose(makeViewport().renderWindow, 12, 60))
        #expect(isClose(makeViewport(visible: interval(0, 24)).renderWindow, -12, 36))
    }
}
