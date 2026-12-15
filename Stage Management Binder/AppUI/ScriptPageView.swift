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
    /// Blocking dot actions; `nil` makes dots display-only. Dots are never drawn while calling.
    var onEditDot: ((BlockingDot) -> Void)?
    var onMoveDot: ((BlockingDot, ScriptLocation) -> Void)?

    @State private var image: PlatformImage?
    /// The dot being dragged and how far it has moved, so it follows the finger before it's saved.
    @State private var drag: (dot: PersistentIdentifier, offset: CGSize)?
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
                if let onTap {
                    Color.clear.contentShape(Rectangle()).onTapGesture { onTap(location($0)) }
                } else if let onAddCue, let onAddScene {
                    // SwiftUI context menus don't report where they were opened, so track the pointer (Mac, iPad
                    // trackpad) and touches (iPad) and use the last known position.
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover { if case .active(let point) = $0 { menuPoint = point } }
                        #if os(iOS)
                        .simultaneousGesture(SpatialEventGesture().onChanged { if let event = $0.first { menuPoint = event.location } })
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
                        }
                }
                ForEach(markers) { marker in
                    MarkerView(marker: marker, isCalling: isCalling)
                        .position(x: marker.location.x * geo.size.width, y: marker.location.y * geo.size.height)
                }
                if !isCalling {
                    ForEach(show.blockingDots(onPage: pageIndex)) { dot in
                        let offset = drag?.dot == dot.persistentModelID ? drag?.offset ?? .zero : .zero
                        let point = CGPoint(x: dot.location.x * geo.size.width + offset.width,
                                            y: dot.location.y * geo.size.height + offset.height)
                        BlockingDotView(dot: dot)
                            .position(point)
                            .allowsHitTesting(onEditDot != nil)
                            .onTapGesture { onEditDot?(dot) }
                            .gesture(DragGesture(minimumDistance: 4)
                                .onChanged { drag = (dot.persistentModelID, $0.translation) }
                                .onEnded { value in
                                    drag = nil
                                    // Keep the dot on the page, then re-read the line it now sits on.
                                    let end = CGPoint(x: dot.location.x * geo.size.width + value.translation.width,
                                                      y: dot.location.y * geo.size.height + value.translation.height)
                                    onMoveDot?(dot, location(CGPoint(x: min(max(end.x, 0), geo.size.width),
                                                                     y: min(max(end.y, 0), geo.size.height))))
                                })
                    }
                }
            }
        }
        .task(id: pageIndex) { image = PageGeometry.render(page) }
    }

    /// Everything that starts on this page: cue standbys, cue GOs, and French scene starts.
    private var markers: [Marker] {
        var result: [Marker] = []
        for cue in show.cues ?? [] {
            // Notes are hidden while calling to keep the page uncluttered.
            let name = "\(cue.type.rawValue) \(cue.number)" + (isCalling || cue.note.isEmpty ? "" : " · \(cue.note)")
            if cue.standby.pageIndex == pageIndex {
                result.append(Marker(id: "\(cue.persistentModelID)-sb", text: "SB \(name)", location: cue.standby, color: cue.type.color, filled: false))
            }
            if cue.go.pageIndex == pageIndex {
                result.append(Marker(id: "\(cue.persistentModelID)-go", text: "GO \(name)", location: cue.go, color: cue.type.color, filled: true))
            }
        }
        for scene in show.frenchScenes ?? [] where scene.start.pageIndex == pageIndex {
            result.append(Marker(id: "\(scene.persistentModelID)", text: "FS \(scene.number)", location: scene.start, color: .gray, filled: true))
        }
        return result
    }
}

struct Marker: Identifiable {
    let id: String
    let text: String
    let location: ScriptLocation
    let color: Color
    /// GO and scene markers are filled; standby markers are outlined.
    let filled: Bool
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
            .accessibilityLabel(marker.text.replacingOccurrences(of: "SB ", with: "Standby ").replacingOccurrences(of: "FS ", with: "French scene "))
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
