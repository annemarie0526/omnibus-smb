import SwiftUI
import SwiftData

/// All cues in calling order. Cues are added from the script; this list is for reviewing and editing.
struct CueListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Cue?

    private var offset: Int { show.currentScript?.pageOffset ?? 0 }

    var body: some View {
        let cues = show.sortedCues
        List {
            ForEach(cues) { cue in
                Button { editing = cue } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(cue.type.rawValue) \(cue.number)").font(.headline).foregroundStyle(cue.type.color)
                        Text("Standby \(PageNumbering.label(pdfIndex: cue.standby.pageIndex, offset: offset)) · GO \(PageNumbering.label(pdfIndex: cue.go.pageIndex, offset: offset))")
                            .font(.subheadline)
                        if !cue.note.isEmpty { Text(cue.note).font(.subheadline).italic() }
                        if let line = cue.go.lineText { Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(cues[$0]) } }
        }
        .overlay {
            if cues.isEmpty {
                ContentUnavailableView("No Cues", systemImage: "list.number",
                                       description: Text("Add cues from the Script section with the + button."))
            }
        }
        .sheet(item: $editing) { CueEditor(cue: $0, pageOffset: offset, isNew: false) }
    }
}

/// Edits a cue's number, type, and note. A new cue is already inserted, so Cancel deletes it.
struct CueEditor: View {
    @Bindable var cue: Cue
    let pageOffset: Int
    let isNew: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Cue number", text: $cue.number)
                Picker("Type", selection: $cue.type) {
                    ForEach(CueType.allCases) { Text("\($0.name) (\($0.rawValue))").tag($0) }
                }
                TextField("Note (e.g. Preshow)", text: $cue.note, axis: .vertical)
                Section("Standby") { LocationText(location: cue.standby, pageOffset: pageOffset) }
                Section("GO") { LocationText(location: cue.go, pageOffset: pageOffset) }
                if !isNew {
                    Button("Delete Cue", role: .destructive) { context.delete(cue); dismiss() }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "New Cue" : "Edit Cue")
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { context.delete(cue); dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(cue.number.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .breakTimerBar()
        .interactiveDismissDisabled()
    }
}

private struct LocationText: View {
    let location: ScriptLocation
    let pageOffset: Int

    var body: some View {
        LabeledContent(PageNumbering.label(pdfIndex: location.pageIndex, offset: pageOffset)) {
            Text(location.lineText ?? "No text at this spot").lineLimit(2)
        }
    }
}

/// French scenes in script order. Numbers can be edited in place; starts are placed from the script.
struct FrenchSceneListView: View {
    let show: Show
    @Environment(\.modelContext) private var context

    var body: some View {
        let scenes = show.sortedFrenchScenes
        List {
            ForEach(scenes) { scene in
                FrenchSceneRow(scene: scene, pageOffset: show.currentScript?.pageOffset ?? 0)
            }
            .onDelete { offsets in offsets.forEach { context.delete(scenes[$0]) } }
        }
        .overlay {
            if scenes.isEmpty {
                ContentUnavailableView("No French Scenes", systemImage: "rectangle.split.3x1",
                                       description: Text("Mark where each French scene starts from the Script section with the + button."))
            }
        }
    }
}

private struct FrenchSceneRow: View {
    @Bindable var scene: FrenchScene
    let pageOffset: Int

    var body: some View {
        HStack {
            TextField("Number", text: $scene.number).frame(maxWidth: 120)
            Text("starts \(PageNumbering.label(pdfIndex: scene.start.pageIndex, offset: pageOffset))")
            if let line = scene.start.lineText { Text(line).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
}
