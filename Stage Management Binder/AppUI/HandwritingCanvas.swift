import SwiftUI
import PencilKit

// Apple Pencil handwriting (M3 step 3, F-002, Decision 81). With Write on, whatever the Pencil writes on the page
// becomes a blocking note at that spot once the Pencil pauses. The ink is kept with the note; the PDF is never touched.

// Line Notes mode uses the same layer with a highlighter instead of a pen (Decision 92).

/// One finished piece of handwriting: the ink in page points (as if written on the printed page, which is what the
/// recognizer expects), and where on the page the writing started (0–1).
struct HandwrittenInk {
    let drawing: PKDrawing
    let start: CGPoint

    /// The path of each stroke in page points, for highlighting.
    var strokes: [[CGPoint]] {
        drawing.strokes.map { stroke in stroke.path.map { $0.location.applying(stroke.transform) } }
    }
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
    /// What the Pencil draws with, and how long it must rest before what was drawn becomes a note.
    enum Pen {
        case ink, highlighter

        var pause: Duration { self == .ink ? .seconds(1.5) : .seconds(0.7) }
        var tool: PKInkingTool {
            self == .ink ? PKInkingTool(.pen, color: .systemIndigo, width: 2) : PKInkingTool(.marker, color: .systemYellow, width: 16)
        }
    }

    /// The page's size in points, so ink can be scaled to page points.
    let pageSize: CGSize
    var pen = Pen.ink
    /// A finger tap, in page points. This layer covers the page, so taps have to be caught here.
    var onFingerTap: ((CGPoint) -> Void)?
    let onInk: (HandwrittenInk) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> InkCanvasView {
        let canvas = InkCanvasView()
        canvas.drawingPolicy = .pencilOnly
        canvas.isScrollEnabled = false
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.tool = pen.tool
        // The page is always white, so the highlighter mustn't switch to its Dark Mode color.
        if pen == .highlighter { canvas.overrideUserInterfaceStyle = .light }
        if onFingerTap != nil {
            let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
            tap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            canvas.addGestureRecognizer(tap)
        }
        canvas.delegate = context.coordinator
        context.coordinator.canvas = canvas
        return canvas
    }

    func updateUIView(_ canvas: InkCanvasView, context: Context) {
        context.coordinator.pageSize = pageSize
        context.coordinator.pause = pen.pause
        context.coordinator.onFingerTap = onFingerTap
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
        var pause: Duration = .seconds(1.5)
        var onInk: ((HandwrittenInk) -> Void)?
        var onFingerTap: ((CGPoint) -> Void)?
        private var waiting: Task<Void, Never>?

        func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
            waiting?.cancel() // still writing
        }

        func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
            waiting?.cancel()
            waiting = Task { [weak self, pause] in
                try? await Task.sleep(for: pause)
                guard !Task.isCancelled else { return }
                self?.finish()
            }
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            guard let canvas, canvas.bounds.width > 0 else { return }
            let point = recognizer.location(in: canvas), scale = pageSize.width / canvas.bounds.width
            onFingerTap?(CGPoint(x: point.x * scale, y: point.y * scale))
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
/// view is told to follow fingers only, and to pass touches on without a delay. Restored when the last canvas goes
/// away: on a page turn the new page's canvas can arrive before the old one leaves.
final class InkCanvasView: PKCanvasView {
    private weak var pageScroller: UIScrollView?
    private struct Saved {
        var canvases: Int
        let touchTypes: [NSNumber]
        let delay: Bool
    }
    private static var saved: [ObjectIdentifier: Saved] = [:]

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, pageScroller == nil else { return }
        var view = superview
        while let current = view, !(current is UIScrollView) { view = current.superview }
        guard let scroller = view as? UIScrollView else { return }
        pageScroller = scroller
        let id = ObjectIdentifier(scroller)
        Self.saved[id, default: Saved(canvases: 0, touchTypes: scroller.panGestureRecognizer.allowedTouchTypes,
                                      delay: scroller.delaysContentTouches)].canvases += 1
        scroller.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        scroller.delaysContentTouches = false
    }

    func releaseScrollView() {
        guard let scroller = pageScroller else { return }
        pageScroller = nil
        let id = ObjectIdentifier(scroller)
        guard var saved = Self.saved[id] else { return }
        saved.canvases -= 1
        Self.saved[id] = saved.canvases > 0 ? saved : nil
        if saved.canvases == 0 {
            scroller.panGestureRecognizer.allowedTouchTypes = saved.touchTypes
            scroller.delaysContentTouches = saved.delay
        }
    }
}
#endif
