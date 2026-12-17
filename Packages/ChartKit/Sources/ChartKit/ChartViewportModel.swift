import ChartKitCore
import Observation

/// The window of one chart (A-9). The page's view model owns it and passes it to `ChartView`; it resets the
/// window on events by assignment, `model.viewport = model.viewport.showing(interval)` (A-44), never on data.
/// `Viewport` keeps its own invariants (D-2 of MW-36). Gesture state (MW-38) goes here as `@ObservationIgnored`.
@Observable
public final class ChartViewportModel {
    public var viewport: Viewport

    public init(viewport: Viewport) {
        self.viewport = viewport
    }
}
