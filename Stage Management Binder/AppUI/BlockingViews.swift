import SwiftUI
import SwiftData
import PencilKit

// Blocking dots (M3 step 1). Dots are placed from the script reader (ScriptReaderView), drawn and
// dragged on the page (ScriptPageView), and edited here.

/// The small dot on the script page marking exactly where the blocking happens. The words are in the left margin
/// (`BlockingNoteView`), joined to the dot by a line (Decision 85).
struct BlockingDotView: View {
    let dot: BlockingDot

    var body: some View {
        Circle()
            .fill(dot.color)
            .stroke(.white, lineWidth: 1)
            .frame(width: 10, height: 10)
            // A larger invisible circle makes it easy to grab with a finger.
            .frame(width: 32, height: 32)
            .contentShape(Circle())
            .accessibilityHidden(true) // The margin note speaks for both.
    }
}

/// The written blocking in the page's left margin ("Harpagon · ENT SL door · X DSL · SIT"), wrapped to fit.
struct BlockingNoteView: View {
    let dot: BlockingDot

    var body: some View {
        Text(dot.pageLabel)
            .font(.caption.bold())
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(dot.color)
            .padding(.horizontal, 4).padding(.vertical, 2)
            .background(.white.opacity(0.9), in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(dot.color, lineWidth: 1))
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel((["Blocking: \(dot.character?.name ?? "No character")"] + dot.details(short: false)).joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
    }
}

extension BlockingDot {
    /// The character's blocking color; gray with no character.
    var color: Color { character?.blockingColor?.color ?? .gray }
}

/// Edits a dot: character (required), then any of stage area, enters, crosses, sits/stands, exits (all optional,
/// Decision 71). A new dot is already inserted, so Cancel deletes it.
struct BlockingDotEditor: View {
    @Bindable var dot: BlockingDot
    let isNew: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        let characters = dot.show?.sortedCharacters ?? []
        let offset = dot.show?.currentScript?.pageOffset ?? 0
        let places = dot.show?.blockingPlaces ?? StageArea.allCases.map(\.rawValue)
        // A dot needs a character, unless it's a note: something written or typed is enough (Decision 81).
        let hasNote = !dot.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || dot.inkData != nil
        EditorSheet(title: isNew ? "New Blocking Dot" : "Edit Blocking Dot", isNew: isNew, canSave: dot.character != nil || hasNote,
                    delete: { context.delete(dot) }) {
            Picker("Character", selection: $dot.character) {
                Text(hasNote ? "None" : "Choose…").tag(nil as ShowCharacter?)
                ForEach(characters) { Text($0.name).tag($0 as ShowCharacter?) }
            }
            .onChange(of: dot.character) { dot.character?.ensureBlockingColor() }
            if characters.isEmpty { Text("Add the play's characters in Characters first.").foregroundStyle(.secondary) }

            Section {
                TextField("Blocking in your own words", text: $dot.note, axis: .vertical)
                if let ink = dot.inkData.flatMap(InkImage.init) {
                    LabeledContent("What you wrote") { ink }
                }
            } header: {
                Text("Note")
            } footer: {
                if dot.inkData != nil { Text("Read from your handwriting. If it was misread, fix the text here.") }
            }

            Section {
                MovementRow(title: "Enters", prompt: "From where (e.g. SL door)", isOn: $dot.enters, place: $dot.entersFrom, places: places)
                MovementRow(title: "Crosses", prompt: "To where (e.g. DS of table)", isOn: $dot.crosses, place: $dot.crossesTo, places: places)
                Picker("Sits or stands", selection: $dot.posture) {
                    Text("Neither").tag(nil as Posture?)
                    ForEach(Posture.allCases) { Text($0.name).tag($0 as Posture?) }
                }
                MovementRow(title: "Exits", prompt: "To where (e.g. UC arch)", isOn: $dot.exits, place: $dot.exitsTo, places: places)
            } header: {
                Text("Movement")
            } footer: {
                if !dot.details(short: true).isEmpty { Text("On the page: \(dot.pageLabel)") }
            }

            Section {
                StageAreaGrid(selection: $dot.stageArea)
            } header: {
                Text("Stage Area")
            } footer: {
                Text("Optional. Tap the chosen area again to clear it.")
            }
            Section("Line") {
                LabeledContent(PageNumbering.label(pdfIndex: dot.location.pageIndex, offset: offset)) {
                    Text(dot.location.lineText ?? "No text at this spot").lineLimit(2)
                }
            }
        }
    }
}

/// The original Pencil ink of a handwritten note, drawn dark on white so it reads in dark mode too.
private struct InkImage: View {
    let image: PlatformImage

    init?(data: Data) {
        guard let drawing = try? PKDrawing(data: data), !drawing.strokes.isEmpty else { return nil }
        image = drawing.image(from: drawing.bounds.insetBy(dx: -4, dy: -4), scale: 2)
    }

    var body: some View {
        Image(platformImage: image)
            .resizable().scaledToFit()
            .frame(maxWidth: 320, maxHeight: 120)
            .padding(4)
            .background(.white, in: .rect(cornerRadius: 6))
            .accessibilityLabel("Your handwriting")
    }
}

/// A toggle for one kind of movement, with a place field (suggesting places used before) when it's on.
private struct MovementRow: View {
    let title: String
    let prompt: String
    @Binding var isOn: Bool
    @Binding var place: String
    let places: [String]

    /// Places matching what's typed so far (all of them before anything is typed).
    private var matches: [String] {
        let typed = place.trimmingCharacters(in: .whitespaces)
        return places.filter { typed.isEmpty || $0.localizedCaseInsensitiveContains(typed) }
    }

    var body: some View {
        Toggle(title, isOn: $isOn)
        if isOn {
            #if os(macOS)
            // The Mac's own suggestion list under the field.
            TextField(prompt, text: $place)
                .autocorrectionDisabled()
                .textInputSuggestions {
                    ForEach(matches, id: \.self) { Text($0).textInputCompletion($0) }
                }
            #else
            // iPad has no built-in suggestion list, so show matching places as a row of buttons to tap.
            TextField(prompt, text: $place)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            let shown = matches.filter { $0 != place }
            if !shown.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(shown, id: \.self) { suggestion in
                            Button(suggestion) { place = suggestion }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            #endif
        }
    }
}

/// The nine stage areas as a ground plan seen from the house: upstage at the top, audience below.
/// Tapping the chosen area again clears it.
private struct StageAreaGrid: View {
    @Binding var selection: StageArea?

    var body: some View {
        VStack(spacing: 6) {
            ForEach(StageArea.groundPlan, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row) { area in
                        Button { selection = selection == area ? nil : area } label: {
                            Text(area.rawValue).bold().frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(area == selection ? .accentColor : .secondary)
                        .accessibilityLabel(area.name)
                        .accessibilityAddTraits(area == selection ? .isSelected : [])
                    }
                }
            }
            Text("Audience").font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A row of the 8 blocking colors; the chosen one has a check mark.
struct BlockingColorPicker: View {
    @Binding var selection: BlockingColor?

    var body: some View {
        LabeledContent("Blocking color") {
            HStack(spacing: 8) {
                ForEach(BlockingColor.allCases) { color in
                    Button { selection = color } label: {
                        Circle().fill(color.color).frame(width: 26, height: 26)
                            .overlay { if color == selection { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(color.name)
                    .accessibilityAddTraits(color == selection ? .isSelected : [])
                }
            }
        }
    }
}

/// Every blocking dot in script order. Dots are placed from the script; this list is for reviewing and editing.
struct BlockingListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: BlockingDot?

    var body: some View {
        let dots = show.sortedBlockingDots
        let offset = show.currentScript?.pageOffset ?? 0
        List {
            ForEach(dots) { dot in
                Button { editing = dot } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Circle().fill(dot.character?.blockingColor?.color ?? .gray).frame(width: 12, height: 12)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dot.character?.name ?? (dot.note.isEmpty && dot.inkData == nil ? "No character" : "Note"))
                                .font(.headline)
                            let details = dot.details(short: false)
                            if !details.isEmpty { Text(details.joined(separator: " · ")).font(.subheadline) }
                            Text(PageNumbering.label(pdfIndex: dot.location.pageIndex, offset: offset)).font(.subheadline)
                            if let line = dot.location.lineText { Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(dots[$0]) } }
        }
        .overlay {
            if dots.isEmpty {
                ContentUnavailableView("No Blocking", systemImage: "circle.circle",
                                       description: Text("Add blocking dots from the Script section with the + button."))
            }
        }
        .sheet(item: $editing) { BlockingDotEditor(dot: $0, isNew: false) }
    }
}

extension BlockingColor {
    /// Usable anywhere (not just the main thread): `BlockingDot.color` reads it from the data model.
    nonisolated var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .green: .green
        case .teal: .teal
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        }
    }
}
