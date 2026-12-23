import SwiftUI
import SwiftData
import PDFKit

/// One script page with its cue and French-scene markers drawn on top. The PDF is never modified;
/// markers are positioned from normalized `ScriptLocation`s, so they line up at any size.
struct ScriptPageView: View {
    let show: Show
    let page: PDFPage
    let pageIndex: Int
    /// Calling mode: inverted page (no white backgrounds in the dark) and larger markers.
    var isCalling = false
    /// Called with the tapped location; `nil` disables tapping.
    var onTap: ((ScriptLocation) -> Void)?
    /// Right-click (long press on iPad) menu actions, called with the pressed location; `nil` disables the menu.
    var onAddCue: ((ScriptLocation) -> Void)?
    var onAddScene: ((ScriptLocation) -> Void)?
    var onAddDot: ((ScriptLocation) -> Void)?
    var onAddLineNote: ((ScriptLocation) -> Void)?
    var onAddActScene: ((ScriptLocation) -> Void)?
    /// Blocking dot actions; `nil` makes dots display-only. Dots are never drawn while calling.
    var onEditDot: ((BlockingDot) -> Void)?
    var onMoveDot: ((BlockingDot, ScriptLocation) -> Void)?
    /// Opens a cue's editor when its label is tapped; `nil` also makes cue, French scene, and act/scene markers
    /// display-only (placing something, or calling the show).
    var onEditCue: ((Cue) -> Void)?
    /// Receives the pointer position (0–1) while it's over the page, for the L and B shortcuts. Not observed, so
    /// moving the pointer doesn't redraw anything.
    var pointer: PointerTracker?
    /// Write mode (iPad, Decision 81): the Pencil writes on the page and each pause hands over the ink; `nil` = off.
    var onHandwriting: ((HandwrittenInk) -> Void)?
    /// Line Notes mode (Decision 92): hands over the strokes of a highlight, in points on the displayed page; a tap
    /// is a stroke of one point. The Pencil highlights on iPad, dragging the pointer does on Mac. `nil` = off.
    var onHighlight: (([[CGPoint]]) -> Void)?
    /// Line-note highlights to draw.
    var highlights: [HighlightBox] = []

    @State private var image: PlatformImage?
    /// The blocking dot or margin note being dragged, so it follows the finger before it's saved.
    @State private var blockingDrag: BlockingDrag?
    /// Measured size of each margin note, used to space notes apart and to start their lines at the right edge.
    @State private var noteSizes: [PersistentIdentifier: CGSize] = [:]
    /// Width of this page's left margin (0–1), where blocking notes are kept.
    @State private var margin = PageGeometry.defaultLeftMargin
    /// The marker part being dragged and how far, so it follows the finger before it's saved.
    @State private var markerDrag: (id: String, part: MarkerPart, translation: CGSize)?
    /// The highlight being dragged on Mac, in on-screen points.
    @State private var highlightDrag: [CGPoint] = []
    /// Last pointer or touch position on the page, so the context menu knows where it was opened.
    @State private var menuPoint = CGPoint.zero

    var body: some View {
        let size = PageGeometry.displaySize(of: page)
        Group {
            if let image {
                if isCalling { Image(platformImage: image).resizable().colorInvert() } else { Image(platformImage: image).resizable() }
            } else {
                Rectangle().fill(isCalling ? .black : .white)
            }
        }
        .aspectRatio(size.width / size.height, contentMode: .fit)
        .overlay {
            GeometryReader { geo in
                let location = { (point: CGPoint) in
                    PageGeometry.location(normalized: CGPoint(x: point.x / geo.size.width, y: point.y / geo.size.height),
                                          on: page, pageIndex: pageIndex)
                }
                ForEach(Array(highlights.enumerated()), id: \.offset) { _, box in
                    Rectangle().fill(.yellow.opacity(0.35))
                        .frame(width: box.width * geo.size.width, height: box.height * geo.size.height)
                        .position(x: (box.x + box.width / 2) * geo.size.width, y: (box.y + box.height / 2) * geo.size.height)
                        .allowsHitTesting(false)
                }
                #if os(macOS)
                if onHighlight != nil {
                    Path { $0.addLines(highlightDrag) }
                        .stroke(.yellow.opacity(0.5), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
                        .allowsHitTesting(false)
                }
                #endif
                if let onHighlight {
                    let pagePoint = { (point: CGPoint) in
                        CGPoint(x: point.x * size.width / geo.size.width, y: point.y * size.height / geo.size.height)
                    }
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { onHighlight([[pagePoint($0)]]) }
                        .onContinuousHover {
                            if case .active(let point) = $0 {
                                pointer?.point = CGPoint(x: point.x / geo.size.width, y: point.y / geo.size.height)
                            } else {
                                pointer?.point = nil
                            }
                        }
                        #if os(macOS)
                        .gesture(DragGesture(minimumDistance: 3)
                            .onChanged { highlightDrag.append(contentsOf: highlightDrag.isEmpty ? [$0.startLocation, $0.location] : [$0.location]) }
                            .onEnded { _ in
                                let stroke = highlightDrag.map(pagePoint)
                                highlightDrag = []
                                onHighlight([stroke])
                            })
                        #endif
                } else if let onTap {
                    Color.clear.contentShape(Rectangle()).onTapGesture { onTap(location($0)) }
                        .onContinuousHover {
                            if case .active(let point) = $0 {
                                pointer?.point = CGPoint(x: point.x / geo.size.width, y: point.y / geo.size.height)
                            } else {
                                pointer?.point = nil
                            }
                        }
                } else if let onAddCue, let onAddScene {
                    // SwiftUI context menus don't report where they were opened, so track the pointer (Mac, iPad
                    // trackpad) and touches (iPad) and use the last known position.
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover {
                            switch $0 {
                            case .active(let point):
                                menuPoint = point
                                pointer?.point = CGPoint(x: point.x / geo.size.width, y: point.y / geo.size.height)
                            case .ended:
                                pointer?.point = nil
                            }
                        }
                        #if os(iOS)
                        // Notes the long-pressed spot without claiming the touch, so the page still scrolls and
                        // zooms (a SpatialEventGesture here blocked both on iPad).
                        .gesture(TouchSpot { menuPoint = $0 })
                        #endif
                        .contextMenu {
                            Button("Add Cue Here", systemImage: "plus") { onAddCue(location(menuPoint)) }
                            Button("Add French Scene Here", systemImage: "rectangle.split.3x1") { onAddScene(location(menuPoint)) }
                            if let onAddDot {
                                Button("Add Blocking Dot Here", systemImage: "circle.circle") { onAddDot(location(menuPoint)) }
                            }
                            if let onAddLineNote {
                                Button("Add Line Note Here", systemImage: "text.badge.checkmark") { onAddLineNote(location(menuPoint)) }
                            }
                            if let onAddActScene {
                                Button("Mark Act/Scene Start Here", systemImage: "flag") { onAddActScene(location(menuPoint)) }
                            }
                        }
                }
                markerLayer(size: geo.size, location: location)
                if !isCalling {
                    blockingLayer(size: geo.size, location: location)
                }
                #if os(iOS)
                if let onHandwriting {
                    // On top of everything, so the Pencil writes instead of dragging; a new canvas per page, so
                    // turning the page finishes what was written on the old one.
                    HandwritingCanvas(pageSize: size, onInk: onHandwriting)
                        .id(pageIndex)
                } else if let onHighlight {
                    HandwritingCanvas(pageSize: size, pen: .highlighter, onFingerTap: { onHighlight([[$0]]) }) {
                        onHighlight($0.strokes)
                    }
                    .id(pageIndex)
                }
                #endif
            }
            // Drags are measured against the page, which stays still, not against the marker being moved.
            .coordinateSpace(.named(MarkerGeometry.space))
        }
        .task(id: pageIndex) {
            image = PageGeometry.render(page)
            margin = PageGeometry.leftMargin(of: page)
        }
    }

    /// Blocking: the words locked to the left margin, a small dot at the exact spot, and a line joining them
    /// (Decision 85). Notes run down the margin in the order the actions happen (Decision 87).
    @ViewBuilder
    private func blockingLayer(size: CGSize, location: @escaping (CGPoint) -> ScriptLocation) -> some View {
        let spots = blockingSpots(in: size)
        let noteWidth = max(margin * size.width - BlockingLayout.inset, 0)
        ForEach(spots) { spot in
            Path { path in
                path.move(to: CGPoint(x: BlockingLayout.inset + spot.noteSize.width, y: spot.noteY))
                path.addLine(to: spot.point)
            }
            // See-through, so a line level with its note doesn't look like crossed-out text.
            .stroke(spot.dot.color.opacity(0.5), lineWidth: 1)
            .allowsHitTesting(false)
        }
        ForEach(spots) { spot in
            BlockingNoteView(dot: spot.dot)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { noteSizes[spot.id] = $0 }
                .frame(maxWidth: noteWidth, alignment: .leading)
                .position(x: BlockingLayout.inset + noteWidth / 2, y: spot.noteY)
                .allowsHitTesting(onEditDot != nil)
                .onTapGesture { onEditDot?(spot.dot) }
                .highPriorityGesture(blockingDragGesture(spot, .label, size: size, location: location))
        }
        ForEach(spots) { spot in
            BlockingDotView(dot: spot.dot)
                .position(spot.point)
                .allowsHitTesting(onEditDot != nil)
                .onTapGesture { onEditDot?(spot.dot) }
                .highPriorityGesture(blockingDragGesture(spot, .point, size: size, location: location))
        }
    }

    /// Where each dot and its margin note are drawn, including any drag in progress.
    private func blockingSpots(in size: CGSize) -> [BlockingSpot] {
        let dots = show.blockingDots(onPage: pageIndex)
        let sizes = dots.map { noteSizes[$0.persistentModelID] ?? CGSize(width: margin * size.width - BlockingLayout.inset, height: 22) }
        let centers = dots.map { dot -> Double in
            if let drag = blockingDrag, drag.id == dot.persistentModelID, drag.part == .label { return drag.current.y }
            return dot.preferredNoteY * size.height
        }
        let noteYs = BlockingMargin.stack(centers: centers, heights: sizes.map { Double($0.height) }, pageHeight: size.height)
        return dots.indices.map { i in
            var point = CGPoint(x: dots[i].location.x * size.width, y: dots[i].location.y * size.height)
            if let drag = blockingDrag, drag.id == dots[i].persistentModelID, drag.part == .point { point = drag.current }
            return BlockingSpot(dot: dots[i], point: keepOutOfMargin(point, in: size), noteY: noteYs[i], noteSize: sizes[i])
        }
    }

    /// Keeps a dot on the page and just clear of the margin, so it never hides under the notes.
    private func keepOutOfMargin(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: min(max(point.x, margin * size.width + BlockingLayout.dotClearance), size.width),
                y: min(max(point.y, 0), size.height))
    }

    private func blockingDragGesture(_ spot: BlockingSpot, _ part: MarkerPart, size: CGSize,
                                     location: @escaping (CGPoint) -> ScriptLocation) -> some Gesture {
        /// The drag so far. It starts from where the dot or note is drawn, which is remembered for the whole drag
        /// because `spot` follows the finger.
        func dragged(_ value: DragGesture.Value) -> BlockingDrag {
            var start = part == .point ? spot.point : CGPoint(x: 0, y: spot.noteY)
            if let drag = blockingDrag, drag.id == spot.id, drag.part == part, drag.touchedAt == value.startLocation {
                start = drag.start
            }
            return BlockingDrag(id: spot.id, part: part, touchedAt: value.startLocation, start: start, translation: value.translation)
        }
        return DragGesture(minimumDistance: 3, coordinateSpace: .named(MarkerGeometry.space))
            .onChanged { blockingDrag = dragged($0) }
            .onEnded { value in
                let drag = dragged(value)
                let end = drag.current
                blockingDrag = drag
                // Where the note is really drawn: it can't be dragged past the notes before and after it.
                let noteY = blockingSpots(in: size).first { $0.id == spot.id }?.noteY ?? end.y
                blockingDrag = nil
                if part == .point {
                    onMoveDot?(spot.dot, location(keepOutOfMargin(end, in: size))) // re-reads the line it's now on
                } else {
                    spot.dot.noteY = Double(min(max(noteY / size.height, 0), 1)) // up and down only
                }
            }
    }

    /// Cue, French scene, and act/scene markers: a small dot at the exact point, the label beside it or dragged
    /// away with a line back to the point (Decision 70).
    @ViewBuilder
    private func markerLayer(size: CGSize, location: @escaping (CGPoint) -> ScriptLocation) -> some View {
        let movable = onEditCue != nil && !isCalling
        let all = markers
        let placed = all.map { marker in (marker, positions(of: marker, in: size)) }
        // Callout lines first, so labels draw over their ends.
        ForEach(placed.filter { $0.0.label != nil || markerDrag?.id == $0.0.id }, id: \.0.id) { marker, spot in
            Path { path in
                path.move(to: spot.point)
                path.addLine(to: CGPoint(x: spot.labelOrigin.x + MarkerGeometry.gap, y: spot.labelOrigin.y))
            }
            .stroke(marker.color, lineWidth: isCalling ? 2 : 1.5)
            .allowsHitTesting(false)
        }
        ForEach(placed, id: \.0.id) { marker, spot in
            // The exact point; a larger invisible circle makes it easy to grab with a finger.
            Circle().fill(marker.color).frame(width: isCalling ? 10 : 8, height: isCalling ? 10 : 8)
                .frame(width: 28, height: 28).contentShape(Circle())
                .position(spot.point)
                .allowsHitTesting(movable)
                .highPriorityGesture(dragGesture(marker, .point, size: size, location: location))
                .accessibilityHidden(true)
            Color.clear.frame(width: 1, height: 1)
                .overlay(alignment: .leading) {
                    MarkerView(marker: marker, isCalling: isCalling)
                        .fixedSize()
                        .offset(x: MarkerGeometry.gap)
                        .allowsHitTesting(movable)
                        .onTapGesture { marker.onTap?() }
                        .highPriorityGesture(dragGesture(marker, .label, size: size, location: location))
                        .contextMenu {
                            if movable && marker.label != nil {
                                Button("Remove Callout Line", systemImage: "arrow.uturn.backward") { marker.setLabel(nil) }
                            }
                        }
                }
                .position(spot.labelOrigin)
        }
    }

    /// Where a marker's point and label start are drawn, including any drag in progress.
    private func positions(of marker: Marker, in size: CGSize) -> (point: CGPoint, labelOrigin: CGPoint) {
        let point = CGPoint(x: marker.location.x * size.width, y: marker.location.y * size.height)
        let offset = marker.label ?? LabelOffset()
        var origin = CGPoint(x: point.x + offset.dx * size.width, y: point.y + offset.dy * size.height)
        guard let drag = markerDrag, drag.id == marker.id else { return (point, origin) }
        let t = drag.translation
        switch (drag.part, marker.label) {
        case (.label, nil): // label attached: the whole marker moves
            let moved = CGPoint(x: point.x + t.width, y: point.y + t.height)
            return (moved, CGPoint(x: moved.x + offset.dx * size.width, y: moved.y + offset.dy * size.height))
        case (.label, _): // only the label moves
            origin.x += t.width; origin.y += t.height
            return (point, origin)
        case (.point, _): // only the point moves; the label stays
            return (CGPoint(x: point.x + t.width, y: point.y + t.height), origin)
        }
    }

    private func dragGesture(_ marker: Marker, _ part: MarkerPart, size: CGSize,
                             location: @escaping (CGPoint) -> ScriptLocation) -> some Gesture {
        // Measured in the page's coordinate space: the label moves during the drag, so measuring against the label
        // itself made it jitter and fall short (owner's report, 2026-12-16).
        DragGesture(minimumDistance: 3, coordinateSpace: .named(MarkerGeometry.space))
            .onChanged { markerDrag = (marker.id, part, $0.translation) }
            .onEnded { value in
                markerDrag = nil
                let t = value.translation
                let dx = t.width / size.width, dy = t.height / size.height
                func movedPoint() -> ScriptLocation {
                    location(CGPoint(x: min(max(marker.location.x * size.width + t.width, 0), size.width),
                                     y: min(max(marker.location.y * size.height + t.height, 0), size.height)))
                }
                switch (part, marker.label) {
                case (.label, nil):
                    marker.setPoint(movedPoint())
                case (.label, let label?):
                    marker.setLabel(LabelOffset(dx: label.dx + dx, dy: label.dy + dy))
                case (.point, let label):
                    // Keep the label where it is on the page: shift its offset back by what the point moved.
                    let old = label ?? LabelOffset()
                    let moved = movedPoint()
                    marker.setPoint(moved)
                    marker.setLabel(LabelOffset(dx: old.dx - (moved.x - marker.location.x), dy: old.dy - (moved.y - marker.location.y)))
                }
            }
    }

    /// Everything that starts on this page: cue standbys, cue GOs, French scene starts, and act/scene starts.
    /// While calling, cues only.
    private var markers: [Marker] {
        var result: [Marker] = []
        for cue in show.cues ?? [] {
            // Notes are hidden while calling to keep the page uncluttered.
            let name = "\(cue.type.rawValue) \(cue.number)" + (isCalling || cue.note.isEmpty ? "" : " · \(cue.note)")
            let edit = onEditCue.map { open in { open(cue) } }
            if cue.standby.pageIndex == pageIndex {
                result.append(Marker(id: "\(cue.persistentModelID)-sb", text: "SB \(name)", location: cue.standby, label: cue.standbyLabel,
                                     color: cue.type.color, filled: false, onTap: edit,
                                     setPoint: { cue.standby = $0 }, setLabel: { cue.standbyLabel = $0 }))
            }
            if cue.go.pageIndex == pageIndex {
                result.append(Marker(id: "\(cue.persistentModelID)-go", text: "GO \(name)", location: cue.go, label: cue.goLabel,
                                     color: cue.type.color, filled: true, onTap: edit,
                                     setPoint: { cue.go = $0 }, setLabel: { cue.goLabel = $0 }))
            }
        }
        // Only cues matter while calling (Decision 83).
        if isCalling { return result }
        for scene in show.frenchScenes ?? [] where scene.start.pageIndex == pageIndex {
            result.append(Marker(id: "\(scene.persistentModelID)", text: "FS \(scene.number)", location: scene.start, label: scene.startLabel,
                                 color: .gray, filled: true, onTap: nil,
                                 setPoint: { scene.start = $0 }, setLabel: { scene.startLabel = $0 }))
        }
        for scene in show.scenes ?? [] {
            guard let start = scene.start, start.pageIndex == pageIndex else { continue }
            result.append(Marker(id: "\(scene.persistentModelID)", text: "Sc. \(scene.number)", location: start, label: scene.startLabel,
                                 color: .indigo, filled: false, onTap: nil,
                                 setPoint: { scene.start = $0 }, setLabel: { scene.startLabel = $0 }))
        }
        return result
    }
}

/// Which part of a marker is being dragged.
enum MarkerPart { case label, point }

private enum BlockingLayout {
    /// Space between the page's left edge and the margin notes.
    static let inset: CGFloat = 4
    /// How far right of the margin a dot's center stays.
    static let dotClearance: CGFloat = 8
}

/// Where one blocking dot and its margin note are drawn.
private struct BlockingSpot: Identifiable {
    let dot: BlockingDot
    let point: CGPoint
    /// Vertical center of the margin note.
    let noteY: CGFloat
    let noteSize: CGSize
    var id: PersistentIdentifier { dot.persistentModelID }
}

/// A blocking dot (`.point`) or margin note (`.label`) being dragged.
private struct BlockingDrag {
    let id: PersistentIdentifier
    let part: MarkerPart
    /// Where the finger went down, which tells one drag from the next.
    let touchedAt: CGPoint
    /// Where the dot or note was drawn when the drag began.
    let start: CGPoint
    let translation: CGSize
    var current: CGPoint { CGPoint(x: start.x + translation.width, y: start.y + translation.height) }
}

private enum MarkerGeometry {
    /// Space between a marker's point and the start of its label.
    static let gap: CGFloat = 8
    /// Name of the page's coordinate space, which every drag is measured in.
    static let space = "scriptPage"
}

/// The pointer's last position over the page (0–1), or `nil` when it's elsewhere. A plain class, not observed,
/// so updates on every mouse move don't redraw the page.
final class PointerTracker {
    var point: CGPoint?
}

struct Marker: Identifiable {
    let id: String
    let text: String
    /// The exact point the cue is called on (or the scene starts at).
    let location: ScriptLocation
    /// Where the label was dragged to, relative to the point; `nil` = beside the point.
    let label: LabelOffset?
    let color: Color
    /// GO and French scene markers are filled; standby and act/scene markers are outlined.
    let filled: Bool
    var onTap: (() -> Void)?
    let setPoint: (ScriptLocation) -> Void
    let setLabel: (LabelOffset?) -> Void
}

private struct MarkerView: View {
    let marker: Marker
    let isCalling: Bool

    var body: some View {
        Text(marker.text)
            .font(isCalling ? .title3.bold() : .caption.bold())
            .lineLimit(1).frame(maxWidth: 240)
            .foregroundStyle(marker.filled ? .white : marker.color)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(marker.filled ? marker.color : (isCalling ? .black : .white), in: .capsule)
            .overlay(Capsule().stroke(marker.color, lineWidth: 2))
            .accessibilityLabel(marker.text.replacingOccurrences(of: "SB ", with: "Standby ")
                .replacingOccurrences(of: "FS ", with: "French scene ").replacingOccurrences(of: "Sc. ", with: "Act and scene "))
    }
}

extension CueType {
    /// Marker colors: one per type, chosen to read on both the white page and the inverted dark page.
    var color: Color {
        switch self {
        case .lights: .orange
        case .sound: .blue
        case .fly: .purple
        case .deck: .green
        case .projection: .teal
        case .spot: .pink
        case .other: .brown
        }
    }
}

extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #else
        self.init(nsImage: platformImage)
        #endif
    }
}
