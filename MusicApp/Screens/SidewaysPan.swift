import SwiftUI
import UIKit

/// A sideways drag inside a page that scrolls up and down. It starts only when the finger moves
/// sideways, so it never holds up the page's scrolling, as a SwiftUI drag there can.
struct SidewaysPan: UIGestureRecognizerRepresentable {
    /// How far the finger has moved; zero once it lifts.
    let pulled: (CGSize) -> Void
    /// How far it had moved when it lifted.
    let ended: (CGSize) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        // In the window, as the view itself moves with the finger.
        let moved = recognizer.translation(in: nil)
        let distance = CGSize(width: moved.x, height: moved.y)
        switch recognizer.state {
        case .began, .changed:
            pulled(distance)
        case .ended:
            pulled(.zero)
            ended(distance)
        case .cancelled, .failed:
            pulled(.zero)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: nil)
            return abs(speed.x) > abs(speed.y) * 1.5
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
