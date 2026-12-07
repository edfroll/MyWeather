import SwiftUI
import UIKit

/// Recognizer phase as the chart sees it: `.failed` resets exactly like `.cancelled` (MW-33 reject-fix).
enum ChartGesturePhase {
    case began, changed, ended, cancelled

    init?(_ state: UIGestureRecognizer.State) {
        switch state {
        case .began: self = .began
        case .changed: self = .changed
        case .ended: self = .ended
        case .cancelled, .failed: self = .cancelled
        default: return nil
        }
    }
}

enum ChartGestureEvent {
    case pan(ChartGesturePhase, translationX: CGFloat)
    case press(ChartGesturePhase, locationX: CGFloat)
    case pinch(ChartGesturePhase, scale: CGFloat, anchorX: CGFloat)
    case tap
    case attached(scrollViews: Int)
}

/// Transparent UIKit layer that owns every chart gesture. iOS 17: UIGestureRecognizerRepresentable is iOS 18+.
struct ChartGestureOverlay: UIViewRepresentable {
    let onEvent: (ChartGestureEvent) -> Void

    func makeCoordinator() -> ChartGestureCoordinator { ChartGestureCoordinator() }

    func makeUIView(context: Context) -> ChartGestureView {
        let view = ChartGestureView()
        view.backgroundColor = .clear
        context.coordinator.onEvent = onEvent
        context.coordinator.install(on: view)
        return view
    }

    func updateUIView(_ uiView: ChartGestureView, context: Context) {
        context.coordinator.onEvent = onEvent
    }
}

final class ChartGestureView: UIView {
    var onMoveToWindow: ((Int) -> Void)?

    var ancestorScrollViews: [UIScrollView] {
        sequence(first: self as UIView, next: \.superview).dropFirst().compactMap { $0 as? UIScrollView }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        onMoveToWindow?(ancestorScrollViews.count)
    }
}

final class ChartGestureCoordinator: NSObject, UIGestureRecognizerDelegate {
    var onEvent: (ChartGestureEvent) -> Void = { _ in }

    private let pan = UIPanGestureRecognizer()
    private let press = UILongPressGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private let tap = UITapGestureRecognizer()
    private weak var view: ChartGestureView?

    func install(on view: ChartGestureView) {
        self.view = view
        pan.addTarget(self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        press.addTarget(self, action: #selector(handlePress(_:)))
        press.minimumPressDuration = 0.2
        press.allowableMovement = 10
        pinch.addTarget(self, action: #selector(handlePinch(_:)))
        tap.addTarget(self, action: #selector(handleTap(_:)))
        for recognizer in [pan, press, pinch, tap] as [UIGestureRecognizer] {
            recognizer.delegate = self
            view.addGestureRecognizer(recognizer)
        }
        // Deferred: didMoveToWindow can run inside a SwiftUI update, and the handler writes @State.
        view.onMoveToWindow = { [weak self] count in
            DispatchQueue.main.async { self?.onEvent(.attached(scrollViews: count)) }
        }
    }

    // MARK: UIGestureRecognizerDelegate

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === pan {
            guard !press.isActive, !pinch.isActive else { return false }
            let translation = pan.translation(in: pan.view)
            return abs(translation.x) > abs(translation.y)
        }
        if gestureRecognizer === pinch {
            return !pan.isActive && !press.isActive
        }
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === pan && isAncestorScrollPan(otherGestureRecognizer)
    }

    // MARK: Actions

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        guard let phase = ChartGesturePhase(recognizer.state) else { return }
        onEvent(.pan(phase, translationX: recognizer.translation(in: recognizer.view).x))
    }

    @objc private func handlePress(_ recognizer: UILongPressGestureRecognizer) {
        guard let phase = ChartGesturePhase(recognizer.state) else { return }
        if phase == .began { resetAncestorScrollPans() }
        onEvent(.press(phase, locationX: recognizer.location(in: recognizer.view).x))
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard let phase = ChartGesturePhase(recognizer.state) else { return }
        if phase == .began { resetAncestorScrollPans() }
        let anchorX = recognizer.location(in: recognizer.view).x
        onEvent(.pinch(phase, scale: recognizer.scale, anchorX: anchorX))
    }

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        if recognizer.state == .ended { onEvent(.tap) }
    }

    // MARK: Ancestors (RF-4, RF-5)

    private func isAncestorScrollPan(_ recognizer: UIGestureRecognizer) -> Bool {
        guard let scrollView = recognizer.view as? UIScrollView,
              recognizer === scrollView.panGestureRecognizer,
              let view else { return false }
        return view.isDescendant(of: scrollView)
    }

    /// A recognizer in `.possible` that is disabled and re-enabled ignores the rest of the current touch sequence.
    private func resetAncestorScrollPans() {
        for scrollView in view?.ancestorScrollViews ?? [] {
            scrollView.panGestureRecognizer.isEnabled = false
            scrollView.panGestureRecognizer.isEnabled = true
        }
    }
}

private extension UIGestureRecognizer {
    var isActive: Bool { state == .began || state == .changed }
}
