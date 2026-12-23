import SwiftUI
import PencilKit

// Apple Pencil handwriting (M3 step 3, F-002, Decision 81). With Write on, whatever the Pencil writes on the page
// becomes a blocking note at that spot once the Pencil pauses. The ink is kept with the note; the PDF is never touched.

/// One finished piece of handwriting: the ink in page points (as if written on the printed page, which is what the
/// recognizer expects), and where on the page the writing started (0–1).
struct HandwrittenInk {
    let drawing: PKDrawing
    let start: CGPoint
}

#if os(iOS)
/// Reads handwriting into text on the device; "" if nothing could be read.
enum Handwriting {
    static func read(_ drawing: PKDrawing) async -> String {
        let recognizer = PKStrokeRecognizer(preferredLanguages: [Locale.Language(identifier: "en")])
        await recognizer.updateDrawing(drawing)
        return await recognizer.recognizedText() ?? ""
    }
}

/// A clear layer over the script page that only the Pencil draws on. Fingers pass through to the page, so they
/// still scroll, zoom, and swipe. After a pause in writing, the ink is handed over and the layer is cleared.
struct HandwritingCanvas: UIViewRepresentable {
    /// The page's size in points, so ink can be scaled to page points.
    let pageSize: CGSize
    let onInk: (HandwrittenInk) -> Void

    /// How long the Pencil must rest before what was written becomes a note.
    static let pause: Duration = .seconds(1.5)

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> InkCanvasView {
        let canvas = InkCanvasView()
        canvas.drawingPolicy = .pencilOnly
        canvas.isScrollEnabled = false
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.tool = PKInkingTool(.pen, color: .systemIndigo, width: 2)
        canvas.delegate = context.coordinator
        context.coordinator.canvas = canvas
        return canvas
    }

    func updateUIView(_ canvas: InkCanvasView, context: Context) {
        context.coordinator.pageSize = pageSize
        context.coordinator.onInk = onInk
    }

    /// Leaving Write mode or the page: don't lose what's half-written.
    static func dismantleUIView(_ canvas: InkCanvasView, coordinator: Coordinator) {
        coordinator.finish()
        canvas.releaseScrollView()
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        weak var canvas: PKCanvasView?
        var pageSize = CGSize(width: 612, height: 792)
        var onInk: ((HandwrittenInk) -> Void)?
        private var waiting: Task<Void, Never>?

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            waiting?.cancel() // still writing
        }

        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            waiting?.cancel()
            waiting = Task { [weak self] in
                try? await Task.sleep(for: HandwritingCanvas.pause)
                guard !Task.isCancelled else { return }
                self?.finish()
            }
        }

        /// Hands over what's been written (if anything) and clears the layer.
        func finish() {
            waiting?.cancel()
            guard let canvas, !canvas.drawing.strokes.isEmpty, canvas.bounds.width > 0 else { return }
            let scale = pageSize.width / canvas.bounds.width
            let drawing = canvas.drawing.transformed(using: CGAffineTransform(scaleX: scale, y: scale))
            // The left edge of the first stroke, at its middle height, so writing that runs onto more lines is still
            // tied to the line it started on.
            let first = drawing.strokes[0].renderBounds
            let start = CGPoint(x: first.minX / pageSize.width, y: first.midY / pageSize.height)
            canvas.drawing = PKDrawing()
            onInk?(HandwrittenInk(drawing: drawing, start: start))
        }
    }
}

/// The canvas, plus a fix for the page's scroll view: while writing, the Pencil must draw, not scroll, so the scroll
/// view is told to follow fingers only, and to pass touches on without a delay. Restored when Write mode ends.
final class InkCanvasView: PKCanvasView {
    private weak var pageScroller: UIScrollView?
    private var savedTouchTypes: [NSNumber]?
    private var savedDelay = true

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, pageScroller == nil else { return }
        var view = superview
        while let current = view, !(current is UIScrollView) { view = current.superview }
        guard let scroller = view as? UIScrollView else { return }
        pageScroller = scroller
        savedTouchTypes = scroller.panGestureRecognizer.allowedTouchTypes
        savedDelay = scroller.delaysContentTouches
        scroller.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        scroller.delaysContentTouches = false
    }

    func releaseScrollView() {
        guard let scroller = pageScroller else { return }
        if let savedTouchTypes { scroller.panGestureRecognizer.allowedTouchTypes = savedTouchTypes }
        scroller.delaysContentTouches = savedDelay
        pageScroller = nil
    }
}
#endif
