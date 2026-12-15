import SwiftUI
import SwiftData

// Blocking dots (M3 step 1). Dots are placed from the script reader (ScriptReaderView), drawn and
// dragged on the page (ScriptPageView), and edited here.

/// A dot on the script page: a colored circle centered on its location, with "Name · DSL" beside it.
struct BlockingDotView: View {
    let dot: BlockingDot

    var body: some View {
        let color = dot.character?.blockingColor?.color ?? .gray
        Circle()
            .fill(color)
            .stroke(.white, lineWidth: 2)
            .frame(width: 22, height: 22)
            .overlay(alignment: .leading) {
                Text("\(dot.character?.name ?? "No character") · \(dot.stageArea.rawValue)")
                    .font(.caption.bold())
                    .lineLimit(1).fixedSize()
                    .foregroundStyle(color)
                    .padding(.horizontal, 4)
                    .background(.white.opacity(0.85), in: .rect(cornerRadius: 4))
                    .offset(x: 26)
            }
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("Blocking: \(dot.character?.name ?? "No character"), \(dot.stageArea.name)")
            .accessibilityAddTraits(.isButton)
    }
}

/// Chooses a dot's character and stage area. A new dot is already inserted, so Cancel deletes it.
struct BlockingDotEditor: View {
    @Bindable var dot: BlockingDot
    let isNew: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        let characters = dot.show?.sortedCharacters ?? []
        let offset = dot.show?.currentScript?.pageOffset ?? 0
        EditorSheet(title: isNew ? "New Blocking Dot" : "Edit Blocking Dot", isNew: isNew, canSave: dot.character != nil,
                    delete: { context.delete(dot) }) {
            Picker("Character", selection: $dot.character) {
                Text("Choose…").tag(nil as ShowCharacter?)
                ForEach(characters) { Text($0.name).tag($0 as ShowCharacter?) }
            }
            .onChange(of: dot.character) { dot.character?.ensureBlockingColor() }
            if characters.isEmpty { Text("Add the play's characters in Characters first.").foregroundStyle(.secondary) }
            Section("Stage Area") { StageAreaGrid(selection: $dot.stageArea) }
            Section("Line") {
                LabeledContent(PageNumbering.label(pdfIndex: dot.location.pageIndex, offset: offset)) {
                    Text(dot.location.lineText ?? "No text at this spot").lineLimit(2)
                }
            }
        }
    }
}

/// The nine stage areas as a ground plan seen from the house: upstage at the top, audience below.
private struct StageAreaGrid: View {
    @Binding var selection: StageArea

    var body: some View {
        VStack(spacing: 6) {
            ForEach(StageArea.groundPlan, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row) { area in
                        Button { selection = area } label: {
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
                            Text("\(dot.character?.name ?? "No character") · \(dot.stageArea.rawValue)").font(.headline)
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
    var color: Color {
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
