import SwiftUI
import SwiftData
import PDFKit

/// Reads the script one page at a time and places cues and French scene starts by tapping,
/// either after choosing from the + menu or from the page's right-click (long press) menu.
struct ScriptReaderView: View {
    /// What a tap on the page does.
    enum Mode: Equatable {
        case reading, standby, go(standby: ScriptLocation), sceneStart

        var instruction: String? {
            switch self {
            case .reading: nil
            case .standby: "Tap where the standby is called."
            case .go: "Now tap where the GO is called. You can change pages first."
            case .sceneStart: "Tap where the French scene starts."
            }
        }
    }

    let show: Show
    let script: Script
    @Environment(\.modelContext) private var context
    @State private var document: PDFDocument?
    @State private var pageIndex = 0
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1
    @State private var mode = Mode.reading
    @State private var newCue: Cue?
    @State private var sceneStart: ScriptLocation?
    @State private var sceneNumber = ""
    @State private var isCalling = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if let document, let page = document.page(at: pageIndex) {
                GeometryReader { geo in
                    ScrollView([.horizontal, .vertical]) {
                        ScriptPageView(show: show, page: page, pageIndex: pageIndex,
                                       onTap: mode == .reading ? nil : { place($0) },
                                       onAddCue: { mode = .go(standby: $0) },
                                       onAddScene: { sceneStart = $0 })
                            .frame(width: geo.size.width * clampZoom(zoom * pinch))
                    }
                    .gesture(MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { zoom = clampZoom(zoom * $0.magnification) })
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
                }
                Button("Call Show", systemImage: "play.circle") { isCalling = true }
            }
        }
        .sheet(item: $newCue) { CueEditor(cue: $0, pageOffset: script.pageOffset, isNew: true) }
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
            Spacer()
            if let instruction = mode.instruction {
                Text(instruction).bold()
                Button("Cancel") { mode = .reading }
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
        }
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
