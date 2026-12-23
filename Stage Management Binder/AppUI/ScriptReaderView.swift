import SwiftUI
import SwiftData
import PDFKit
import PencilKit

/// Reads the script one page at a time and places cues and French scene starts by tapping,
/// either after choosing from the + menu or from the page's right-click (long press) menu.
struct ScriptReaderView: View {
    /// What a tap on the page does.
    enum Mode: Equatable {
        case reading, standby, go(standby: ScriptLocation), sceneStart, blockingDot, actSceneStart
        /// Stays on until Done, so a run's notes can be taken one after another (Decision 92).
        case lineNotes

        var instruction: String? {
            switch self {
            case .reading: nil
            case .standby: "Tap where the standby is called."
            case .go: "Now tap where the GO is called. You can change pages first."
            case .sceneStart: "Tap where the French scene starts."
            case .blockingDot: "Tap the spot in the script where the blocking happens."
            case .lineNotes: "Line notes: highlight what went wrong, or tap for the whole line."
            case .actSceneStart: "Tap where the act/scene starts."
            }
        }
    }

    let show: Show
    let script: Script
    @Environment(\.modelContext) private var context
    @State private var document: PDFDocument?
    @State private var pageIndex = 0
    @State private var zoom: CGFloat = 1
    /// Mac trackpad pinch in progress.
    @GestureState private var pinch: CGFloat = 1
    /// iPad finger pinch in progress (stays 1 on Mac).
    @State private var touchPinch: CGFloat = 1
    @State private var mode = Mode.reading
    @State private var newCue: Cue?
    @State private var sceneStart: ScriptLocation?
    @State private var sceneNumber = ""
    @State private var isCalling = false
    @State private var editingDot: Editing<BlockingDot>?
    @State private var pendingNote: PendingLineNote?
    /// Carried from one line note to the next, since a run's notes come in runs of the same scene and actor.
    @State private var noteCharacter: ShowCharacter?
    @State private var noteScene: ShowScene?
    @State private var editingCue: Cue?
    /// Where an act/scene start was placed, waiting for the act/scene to be chosen.
    @State private var actSceneSpot: ScriptLocation?
    /// Pointer position over the page, so L and B can add a note right where the pointer is.
    @State private var pointer = PointerTracker()
    /// Write mode (iPad): the Pencil writes blocking notes on the page (Decision 81). Always off on Mac.
    @State private var isWriting = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if let document, let page = document.page(at: pageIndex) {
                GeometryReader { geo in
                    ScrollView([.horizontal, .vertical]) {
                        ScriptPageView(show: show, page: page, pageIndex: pageIndex,
                                       onTap: mode == .reading ? nil : { place($0) },
                                       onAddCue: { mode = .go(standby: $0) },
                                       onAddScene: { sceneStart = $0 },
                                       onAddDot: { addDot(at: $0) },
                                       onAddLineNote: { takeLineNote(at: $0, in: document) },
                                       onAddActScene: { actSceneSpot = $0 },
                                       onEditDot: mode == .reading ? { editingDot = Editing(record: $0, isNew: false) } : nil,
                                       onMoveDot: { $0.moveDot(to: $1) },
                                       onEditCue: mode == .reading ? { editingCue = $0 } : nil,
                                       pointer: pointer,
                                       // The page is captured now, so ink finished after a page turn lands on the
                                       // page it was written on.
                                       onHandwriting: isWriting ? { [pageIndex] in addHandwriting($0, page: page, pageIndex: pageIndex) } : nil,
                                       onHighlight: highlightHandler(document, pageIndex: pageIndex),
                                       highlights: highlights)
                            .frame(width: geo.size.width * clampZoom(zoom * pinch * touchPinch))
                    }
                    #if os(iOS)
                    // Pinch to zoom with fingers (a SwiftUI MagnifyGesture never fired here on iPad).
                    .gesture(PagePinch(onChange: { touchPinch = $0 },
                                       onEnd: { zoom = clampZoom(zoom * $0); touchPinch = 1 }))
                    // Swipe to turn pages (Decision 80), only when not zoomed in; zoomed in, a sideways swipe
                    // moves around the page instead. The calling view has no swipes (brief §8).
                    .gesture(PageSwipe(direction: .left, isEnabled: clampZoom(zoom) == 1) {
                        if pageIndex < script.pageCount - 1 { pageIndex += 1 }
                    })
                    .gesture(PageSwipe(direction: .right, isEnabled: clampZoom(zoom) == 1) {
                        if pageIndex > 0 { pageIndex -= 1 }
                    })
                    #else
                    // Mac trackpad pinch.
                    .gesture(MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { zoom = clampZoom(zoom * $0.magnification) })
                    #endif
                }
                .fullScreen(isPresented: $isCalling) {
                    CallingView(show: show, script: script, document: document, pageIndex: $pageIndex)
                }
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .task { document = PDFDocument(data: script.pdfData) }
        .toolbar {
            ToolbarItemGroup {
                Button("Previous Page", systemImage: "chevron.left") { pageIndex -= 1 }
                    .disabled(pageIndex == 0).keyboardShortcut(.leftArrow, modifiers: [])
                Button("Next Page", systemImage: "chevron.right") { pageIndex += 1 }
                    .disabled(pageIndex >= script.pageCount - 1).keyboardShortcut(.rightArrow, modifiers: [])
                Menu("Add", systemImage: "plus") {
                    Button("Cue") { mode = .standby }
                    Button("French Scene Start") { mode = .sceneStart }
                    Button("Act/Scene Start") { mode = .actSceneStart }
                    Button("Blocking Dot (B)") { mode = .blockingDot }
                }
                // A mode of its own (Decision 92), so it's one tap to start and to stop.
                Toggle("Line Notes", systemImage: "highlighter", isOn: Binding(get: { mode == .lineNotes }, set: { on in
                    mode = on ? .lineNotes : .reading
                    if on { isWriting = false }
                }))
                #if os(iOS)
                Toggle("Write", systemImage: "pencil.tip", isOn: Binding(get: { isWriting }, set: { on in
                    isWriting = on
                    if on { mode = .reading }
                }))
                #endif
                Button("Call Show", systemImage: "play.circle") { isCalling = true }
            }
        }
        .background {
            // Single-key shortcuts (Decision 73). Hidden buttons, so they work whether or not the + menu is open.
            Group {
                Button("New Line Note") { shortcut(.lineNotes) }.keyboardShortcut("l", modifiers: [])
                Button("New Blocking Dot") { shortcut(.blockingDot) }.keyboardShortcut("b", modifiers: [])
            }
            .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
        }
        .sheet(item: $newCue) { CueEditor(cue: $0, pageOffset: script.pageOffset, isNew: true) }
        .sheet(item: $editingCue) { CueEditor(cue: $0, pageOffset: script.pageOffset, isNew: false) }
        .sheet(isPresented: Binding(get: { actSceneSpot != nil }, set: { if !$0 { actSceneSpot = nil } })) {
            if let spot = actSceneSpot { ActSceneStartPicker(show: show, location: spot) }
        }
        .sheet(item: $editingDot) { BlockingDotEditor(dot: $0.record, isNew: $0.isNew) }
        .sheet(item: $pendingNote) {
            LineNoteEntry(show: show, passage: $0.passage, character: $noteCharacter, scene: $noteScene)
        }
        .alert("French Scene Number", isPresented: Binding(get: { sceneStart != nil }, set: { if !$0 { sceneStart = nil } })) {
            TextField("Number", text: $sceneNumber)
            Button("Add", action: addScene)
            Button("Cancel", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            Picker("Page", selection: $pageIndex) {
                ForEach(0..<script.pageCount, id: \.self) { Text(PageNumbering.label(pdfIndex: $0, offset: script.pageOffset)).tag($0) }
            }
            .fixedSize()
            let scenes = show.frenchScenes(onPage: pageIndex).map(\.number)
            if !scenes.isEmpty { Text("FS \(scenes.joined(separator: ", "))").foregroundStyle(.secondary) }
            let actScenes = show.actScenes(onPage: pageIndex).map(\.number)
            if !actScenes.isEmpty { Text("Sc. \(actScenes.joined(separator: ", "))").foregroundStyle(.secondary) }
            Spacer()
            if isWriting {
                Text("Writing: write blocking with the Pencil (e.g. HARP X DSL), then pause.").bold()
                Button("Done") { isWriting = false }
            } else if let instruction = mode.instruction {
                Text(instruction).bold()
                Button(mode == .lineNotes ? "Done" : "Cancel") { mode = .reading }
            }
        }
        .padding(.horizontal).padding(.vertical, 6)
    }

    private func clampZoom(_ value: CGFloat) -> CGFloat { min(max(value, 1), 4) }

    private func place(_ location: ScriptLocation) {
        switch mode {
        case .reading: break
        case .standby: mode = .go(standby: location)
        case .go(let standby):
            let cue = Cue(number: "", type: .lights, standby: standby, go: location)
            context.insert(cue)
            cue.show = show
            newCue = cue
            mode = .reading
        case .sceneStart:
            sceneStart = location
            mode = .reading
        case .blockingDot:
            addDot(at: location)
            mode = .reading
        case .lineNotes: break // the page hands over highlights instead of taps
        case .actSceneStart:
            actSceneSpot = location
            mode = .reading
        }
    }

    /// L or B: with the pointer over the page, add the note right there; otherwise switch to tap-to-place.
    private func shortcut(_ kind: Mode) {
        guard let point = pointer.point, let document, let page = document.page(at: pageIndex) else {
            mode = kind
            isWriting = false
            return
        }
        let location = PageGeometry.location(normalized: point, on: page, pageIndex: pageIndex)
        if kind == .lineNotes { takeLineNote(at: location, in: document) } else { addDot(at: location) }
    }

    /// In Line Notes mode: the notes not yet emailed, plus the one being written.
    private var highlights: [HighlightBox] {
        guard mode == .lineNotes else { return [] }
        let pending = pendingNote.map(\.passage).flatMap { $0.location.pageIndex == pageIndex ? $0.boxes : nil } ?? []
        return show.lineNoteHighlights(onPage: pageIndex) + pending
    }

    /// What to do with a highlight on this page; `nil` outside Line Notes mode.
    private func highlightHandler(_ document: PDFDocument, pageIndex: Int) -> (([[CGPoint]]) -> Void)? {
        guard mode == .lineNotes else { return nil }
        return { strokes in
            // In a task, because an unfinished highlight is handed over in the middle of a page turn, when the
            // view's state can't be changed.
            Task { takeLineNote(strokes, in: document, pageIndex: pageIndex) }
        }
    }

    /// Opens a line note for the whole line at a point.
    private func takeLineNote(at location: ScriptLocation, in document: PDFDocument) {
        guard let page = document.page(at: location.pageIndex) else { return }
        let size = PageGeometry.displaySize(of: page)
        takeLineNote([[CGPoint(x: location.x * size.width, y: location.y * size.height)]], in: document, pageIndex: location.pageIndex)
    }

    /// Opens a line note for highlighted words, with the character read from the script.
    private func takeLineNote(_ strokes: [[CGPoint]], in document: PDFDocument, pageIndex: Int) {
        guard pendingNote == nil else { return } // never replace a note that's being written
        pendingNote = PendingLineNote(passage: ScriptPassage(strokes: strokes, in: document, pageIndex: pageIndex,
                                                             characterNames: show.sortedCharacters.map(\.name), showName: show.name))
    }

    private func addDot(at location: ScriptLocation) {
        editingDot = Editing(record: show.addBlockingDot(at: location, in: context), isNew: true)
    }

    /// Turns handwriting into a blocking note right away, with no confirmation (Decision 81). The dot goes
    /// where the first stroke started, tied to that line, and the text goes in the margin (Decision 91); the ink is
    /// kept. The text is read in the background: a first word naming a character ("HARP X DSL") links that character
    /// and is dropped from the note.
    private func addHandwriting(_ ink: HandwrittenInk, page: PDFPage, pageIndex: Int) {
        let dot = show.addBlockingDot(at: PageGeometry.location(normalized: ink.start, on: page, pageIndex: pageIndex), in: context)
        dot.inkData = ink.drawing.dataRepresentation()
        #if os(iOS)
        Task {
            let text = await Handwriting.read(ink.drawing)
            guard dot.modelContext != nil else { return } // deleted while being read
            let (character, note) = show.characterAndNote(from: text)
            character?.ensureBlockingColor()
            dot.character = character
            dot.note = note
        }
        #endif
    }

    private func addScene() {
        let number = sceneNumber.trimmingCharacters(in: .whitespaces)
        if let start = sceneStart, !number.isEmpty {
            let scene = FrenchScene(number: number, start: start)
            context.insert(scene)
            scene.show = show
        }
        sceneNumber = ""
    }
}

/// Chooses which act/scene starts at a spot in the script. Choosing one that's already marked moves its start here.
private struct ActSceneStartPicker: View {
    let show: Show
    let location: ScriptLocation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let offset = show.currentScript?.pageOffset ?? 0
        NavigationStack {
            List(show.sortedScenes) { scene in
                Button {
                    scene.start = location
                    scene.startLabel = nil
                    dismiss()
                } label: {
                    LabeledContent(scene.label, value: scene.start.map { "now starts \(PageNumbering.label(pdfIndex: $0.pageIndex, offset: offset))" } ?? "")
                }
            }
            .overlay {
                if show.sortedScenes.isEmpty {
                    ContentUnavailableView("No Acts or Scenes", systemImage: "list.bullet.rectangle",
                                           description: Text("Add the play's acts and scenes (1.1, 1.2…) in Scenes first."))
                }
            }
            .navigationTitle("Which Act/Scene Starts Here?")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .breakTimerBar()
        .frame(minWidth: 380, minHeight: 420)
    }
}

extension View {
    /// Full screen on iPad; a large sheet on Mac (which has no full-screen cover).
    func fullScreen<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, content: content)
        #else
        sheet(isPresented: isPresented) { content().frame(minWidth: 700, minHeight: 850) }
        #endif
    }
}
