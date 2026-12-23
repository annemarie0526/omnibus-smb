import SwiftUI
import SwiftData

// Scenes, props, preset list, and run sheet (M2 step 1). New records are inserted before their editor
// opens, so Cancel deletes them (same pattern as `CueEditor`).

/// Sheet chrome shared by the editors below: title, Cancel (new records only), Done, and Delete (existing records only).
struct EditorSheet<Content: View>: View {
    let title: String
    let isNew: Bool
    let canSave: Bool
    let delete: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                content
                if !isNew {
                    Button("Delete", role: .destructive) { delete(); dismiss() }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(title)
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { delete(); dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.disabled(!canSave) }
            }
        }
        .breakTimerBar()
        .interactiveDismissDisabled()
    }
}

/// Which record is open in an editor sheet, and whether it was just added.
struct Editing<Model: PersistentModel>: Identifiable {
    let record: Model
    let isNew: Bool
    var id: PersistentIdentifier { record.persistentModelID }
}

func isBlank(_ text: String) -> Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

// MARK: - Scenes

/// The act/scene list shared by props, presets, and the run sheet.
struct SceneListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<ShowScene>?

    var body: some View {
        let scenes = show.sortedScenes
        List {
            ForEach(scenes) { scene in
                Button { editing = Editing(record: scene, isNew: false) } label: {
                    HStack {
                        Text(scene.number).bold().frame(minWidth: 50, alignment: .leading)
                        Text(scene.title)
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(scenes[$0]) } }
        }
        .overlay {
            if scenes.isEmpty {
                ContentUnavailableView("No Scenes", systemImage: "list.bullet.rectangle",
                                       description: Text("Add the play's acts and scenes (for example 1.1, 1.2, 2.1) with the + button."))
            }
        }
        .toolbar {
            Button("Add Scene", systemImage: "plus") {
                let scene = ShowScene(number: "")
                context.insert(scene)
                scene.show = show
                editing = Editing(record: scene, isNew: true)
            }
        }
        .sheet(item: $editing) { SceneEditor(scene: $0.record, isNew: $0.isNew) }
    }
}

private struct SceneEditor: View {
    @Bindable var scene: ShowScene
    let isNew: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        EditorSheet(title: isNew ? "New Scene" : "Edit Scene", isNew: isNew, canSave: !isBlank(scene.number),
                    delete: { context.delete(scene) }) {
            TextField("Number (e.g. 1.1)", text: $scene.number)
            TextField("Title (optional)", text: $scene.title)
            if let start = scene.start {
                LabeledContent("Starts in script", value: PageNumbering.label(pdfIndex: start.pageIndex, offset: scene.show?.currentScript?.pageOffset ?? 0))
                Button("Clear Script Start") { scene.start = nil; scene.startLabel = nil }
            } else {
                Text("To fill in line notes automatically, mark where this starts: in Script, + ▸ Act/Scene Start.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !isNew {
                Text("Deleting a scene removes it from props and run-sheet entries; they aren't deleted.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Picker for an optional scene, used by props and run-sheet entries.
struct ScenePicker: View {
    let title: String
    let scenes: [ShowScene]
    @Binding var selection: ShowScene?

    var body: some View {
        Picker(title, selection: $selection) {
            Text("None").tag(nil as ShowScene?)
            ForEach(scenes) { Text($0.label).tag($0 as ShowScene?) }
        }
    }
}

// MARK: - Props

struct PropListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<Prop>?

    var body: some View {
        let props = show.sortedProps
        List {
            ForEach(props) { prop in
                Button { editing = Editing(record: prop, isNew: false) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(prop.name).font(.headline)
                        Text([prop.source.name, prop.presetScene.map { "Preset \($0.number)" }].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline)
                        if !prop.runSheetPosition.isEmpty {
                            Text("Run sheet: \(prop.runSheetPosition)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(props[$0]) } }
        }
        .overlay {
            if props.isEmpty {
                ContentUnavailableView("No Props", systemImage: "cup.and.saucer",
                                       description: Text("Add props with the + button."))
            }
        }
        .toolbar {
            Button("Add Prop", systemImage: "plus") {
                let prop = Prop(name: "")
                context.insert(prop)
                prop.show = show
                editing = Editing(record: prop, isNew: true)
            }
        }
        .sheet(item: $editing) { PropEditor(prop: $0.record, scenes: show.sortedScenes, isNew: $0.isNew) }
    }
}

private struct PropEditor: View {
    @Bindable var prop: Prop
    let scenes: [ShowScene]
    let isNew: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        EditorSheet(title: isNew ? "New Prop" : "Edit Prop", isNew: isNew, canSave: !isBlank(prop.name),
                    delete: { context.delete(prop) }) {
            TextField("Name", text: $prop.name)
            TextField("Description", text: $prop.details, axis: .vertical)
            Picker("Source", selection: $prop.source) {
                ForEach(PropSource.allCases) { Text($0.name).tag($0) }
            }
            ScenePicker(title: "Preset scene", scenes: scenes, selection: $prop.presetScene)
            Section("Run Sheet") {
                Text(prop.runSheetPosition.isEmpty ? "Not on the run sheet. Link props from a run-sheet entry." : prop.runSheetPosition)
                    .foregroundStyle(prop.runSheetPosition.isEmpty ? .secondary : .primary)
            }
        }
    }
}

// MARK: - Preset list

/// Built from the props' preset scenes; nothing here is typed twice except the per-scene notes.
struct PresetListView: View {
    let show: Show

    var body: some View {
        let groups = show.presetList
        List {
            ForEach(groups, id: \.scene.persistentModelID) { group in
                PresetSceneSection(scene: group.scene, props: group.props)
            }
        }
        .overlay {
            if groups.isEmpty {
                ContentUnavailableView("Nothing Preset", systemImage: "shippingbox",
                                       description: Text("Choose a preset scene for a prop in Props and it appears here."))
            }
        }
    }
}

private struct PresetSceneSection: View {
    @Bindable var scene: ShowScene
    let props: [Prop]

    var body: some View {
        Section(scene.label) {
            ForEach(props) { prop in
                VStack(alignment: .leading, spacing: 2) {
                    Text(prop.name)
                    if !prop.details.isEmpty { Text(prop.details).font(.caption).foregroundStyle(.secondary) }
                }
            }
            TextField("Notes for this scene", text: $scene.presetNotes, axis: .vertical)
        }
    }
}

// MARK: - Run sheet

struct RunSheetView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<RunSheetEntry>?

    var body: some View {
        let entries = show.runSheet
        // One section per scene, in play order; entries without a scene last.
        let groups = Dictionary(grouping: entries, by: \.scene)
        let sceneOrder: [ShowScene?] = show.sortedScenes.filter { groups[$0] != nil } + (groups[nil] == nil ? [] : [nil])
        List {
            ForEach(sceneOrder, id: \.self) { scene in
                let rows = groups[scene] ?? []
                Section(scene?.label ?? "No Scene") {
                    ForEach(rows) { entry in
                        Button { editing = Editing(record: entry, isNew: false) } label: { RunSheetRow(entry: entry) }
                            .buttonStyle(.plain)
                    }
                    .onMove { from, to in
                        var reordered = rows
                        reordered.move(fromOffsets: from, toOffset: to)
                        for (index, entry) in reordered.enumerated() { entry.sequence = index }
                    }
                    .onDelete { offsets in offsets.forEach { context.delete(rows[$0]) } }
                }
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView("Empty Run Sheet", systemImage: "list.number",
                                       description: Text("Add run-sheet entries with the + button."))
            }
        }
        .toolbar {
            Button("Add Entry", systemImage: "plus") {
                // Start in the same scene as the last entry, since entries are usually added in order.
                let entry = show.addRunSheetEntry(scene: entries.last?.scene, in: context)
                editing = Editing(record: entry, isNew: true)
            }
        }
        .sheet(item: $editing) { RunSheetEditor(entry: $0.record, show: show, isNew: $0.isNew) }
    }
}

private struct RunSheetRow: View {
    let entry: RunSheetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.action).font(.headline)
            Text([entry.page.isEmpty ? nil : "p. \(entry.page)", entry.responsible.isEmpty ? nil : entry.responsible]
                .compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline)
            let props = (entry.props ?? []).map(\.name).sorted()
            if !props.isEmpty { Text("Props: \(props.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary) }
        }
    }
}

private struct RunSheetEditor: View {
    @Bindable var entry: RunSheetEntry
    let show: Show
    let isNew: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        EditorSheet(title: isNew ? "New Entry" : "Edit Entry", isNew: isNew, canSave: !isBlank(entry.action),
                    delete: { context.delete(entry) }) {
            ScenePicker(title: "Scene", scenes: show.sortedScenes, selection: $entry.scene)
            TextField("Page", text: $entry.page)
            TextField("Action", text: $entry.action, axis: .vertical)
            TextField("Responsible", text: $entry.responsible)
            Section("Props") {
                let props = show.sortedProps
                if props.isEmpty { Text("Add props in Props first.").foregroundStyle(.secondary) }
                ForEach(props) { prop in
                    Toggle(prop.name, isOn: Binding(
                        get: { entry.props?.contains(prop) == true },
                        set: { isOn in
                            if isOn { entry.props = (entry.props ?? []) + [prop] } else { entry.props?.removeAll { $0 == prop } }
                        }))
                }
            }
        }
    }
}
