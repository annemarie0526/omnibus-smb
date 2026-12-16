#if os(iOS)
import SwiftUI
import UIKit

// iPad touch helpers for the script page, built on UIKit gesture recognizers so they can share touches with the
// page's scrolling and pinch-to-zoom instead of claiming them (Decision 80).

/// Notes where a finger or Pencil comes to rest on the page, so the long-press menu ("Add Cue Here") knows the
/// spot. It never claims the touch: scrolling, zooming, and the menu itself all still get it.
struct TouchSpot: UIGestureRecognizerRepresentable {
    let onRest: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        // Shorter than the menu's own long press, so the spot is known before the menu opens.
        recognizer.minimumPressDuration = 0.2
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        if recognizer.state == .began { onRest(context.converter.location(in: .local)) }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// Two-finger pinch to zoom the page. A SwiftUI MagnifyGesture on the scroll view never fired on iPad (the scroll
/// view keeps two-finger touches), so this UIKit pinch shares touches with it instead.
struct PagePinch: UIGestureRecognizerRepresentable {
    /// The pinch scale so far (1 = no change), while the fingers are down.
    let onChange: (CGFloat) -> Void
    /// The final scale when the fingers lift (1 if the pinch was cancelled).
    let onEnd: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let recognizer = UIPinchGestureRecognizer()
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPinchGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChange(recognizer.scale)
        case .ended: onEnd(recognizer.scale)
        case .cancelled, .failed: onEnd(1)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}

/// A one-finger swipe to turn the page. Finger only, so the Pencil can't turn pages by accident.
/// It works alongside the page's scrolling, but not alongside dragging a marker or dot, so a quick drag
/// never turns the page.
struct PageSwipe: UIGestureRecognizerRepresentable {
    let direction: UISwipeGestureRecognizer.Direction
    let isEnabled: Bool
    let action: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UISwipeGestureRecognizer {
        let recognizer = UISwipeGestureRecognizer()
        recognizer.direction = direction
        recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        recognizer.cancelsTouchesInView = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UISwipeGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UISwipeGestureRecognizer, context: Context) {
        if recognizer.state == .ended { action() }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Share the touch with the scroll view (so a slightly diagonal swipe still works), but not with
        /// SwiftUI drags such as moving a cue label or blocking dot.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
    }
}
#endif
