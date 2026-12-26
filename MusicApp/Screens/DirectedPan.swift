import SwiftUI
import UIKit

/// A one-finger drag that starts one way: it opens and closes the side drawer, pulls the player
/// down and changes the song from its artwork, the mini player and car mode. A press it takes over is cancelled, and scrolling
/// waits to hear whether the drag is its own. Told are the state, the way moved and the speed, in
/// screen widths (or heights), positive its own way (sideways: to the right).
struct DirectedPan: UIGestureRecognizerRepresentable {
    enum Way { case right, left, down, sideways }

    let way: Way
    var allowed: () -> Bool = { true }
    let onChange: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(way, allowed) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        context.coordinator.allowed = allowed
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let screen = pan.view?.window?.bounds.size ?? CGSize(width: 1, height: 1)
        let extent = max(way == .down ? screen.height : screen.width, 1)
        onChange(pan.state, way.along(pan.translation(in: nil)) / extent, way.along(pan.velocity(in: nil)) / extent)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let way: Way
        var allowed: () -> Bool

        init(_ way: Way, _ allowed: @escaping () -> Bool) {
            self.way = way
            self.allowed = allowed
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer, let window = pan.view?.window, allowed() else { return false }
            // A flick over in a moment has moved before it has a speed.
            let speed = pan.velocity(in: nil)
            let drag = speed == .zero ? pan.translation(in: nil) : speed
            let along = way == .sideways ? abs(drag.x) : way.along(drag)
            guard along > 0, along > abs(way == .down ? drag.x : drag.y) * 1.5 else { return false }
            // A row of cards or a page scrolled along goes back to its start first.
            var view = window.hitTest(pan.location(in: window), with: nil)
            while let under = view {
                if let scroll = under as? UIScrollView, way.isScrolled(scroll) { return false }
                view = under.superview
            }
            return true
        }

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

private extension DirectedPan.Way {
    func along(_ point: CGPoint) -> CGFloat {
        switch self {
        case .right, .sideways: point.x
        case .left: -point.x
        case .down: point.y
        }
    }

    @MainActor
    func isScrolled(_ scroll: UIScrollView) -> Bool {
        let inset = scroll.adjustedContentInset
        switch self {
        case .right: return scroll.contentSize.width > scroll.bounds.width + 1 && scroll.contentOffset.x > 1 - inset.left
        case .left, .sideways: return false
        case .down: return scroll.contentSize.height > scroll.bounds.height + 1 && scroll.contentOffset.y > 1 - inset.top
        }
    }
}
