import SwiftUI
import SwiftData

// Characters and Daily Calls (M2 step 5). Editors reuse `EditorSheet` (PaperworkViews.swift) and
// `PDFPreview`/`SendMenu` (ReportSending.swift).

// MARK: - Characters

struct CharacterListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<ShowCharacter>?

    var body: some View {
        let characters = show.sortedCharacters
        List {
            ForEach(characters) { character in
                Button { editing = Editing(record: character, isNew: false) } label: {
                    LabeledContent {
                        Text(character.actor?.name ?? "Not cast")
                    } label: {
                        Label {
                            Text(character.name)
                        } icon: {
                            Circle().fill(character.blockingColor?.color ?? .gray).frame(width: 12, height: 12)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(characters[$0]) } }
        }
        .overlay {
            if characters.isEmpty {
                ContentUnavailableView("No Characters", systemImage: "person.crop.rectangle.stack",
                                       description: Text("Add the play's characters with the + button, and who plays each one."))
            }
        }
        .toolbar {
            Button("Add Character", systemImage: "plus") {
                let character = ShowCharacter(name: "")
                context.insert(character)
                character.show = show
                character.ensureBlockingColor()
                editing = Editing(record: character, isNew: true)
            }
        }
        .sheet(item: $editing) { CharacterEditor(character: $0.record, cast: show.contacts(in: .cast), isNew: $0.isNew) }
    }
}

private struct CharacterEditor: View {
    @Bindable var character: ShowCharacter
    let cast: [Contact]
    let isNew: Bool
    @Environment(\.modelContext) private var context

    var body: some View {
        EditorSheet(title: isNew ? "New Character" : "Edit Character", isNew: isNew, canSave: !isBlank(character.name),
                    delete: { context.delete(character) }) {
            TextField("Character name", text: $character.name)
            Picker("Played by", selection: $character.actor) {
                Text("Not cast yet").tag(nil as Contact?)
                ForEach(cast) { Text($0.name).tag($0 as Contact?) }
            }
            if cast.isEmpty { Text("Add cast members in Contacts to choose who plays this role.").foregroundStyle(.secondary) }
            LabeledContent("On Daily Calls", value: character.callLabel)
            BlockingColorPicker(selection: $character.blockingColor)
        }
    }
}

// MARK: - Daily Calls

struct DailyCallListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<DailyCall>?

    var body: some View {
        let calls = show.sortedDailyCalls
        List {
            ForEach(calls) { call in
                Button { editing = Editing(record: call, isNew: false) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ReportDocument.longDate(call.date)).font(.headline)
                        Text(call.locationName).font(.subheadline)
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(calls[$0]) } }
        }
        .overlay {
            if calls.isEmpty {
                ContentUnavailableView("No Daily Calls", systemImage: "calendar",
                                       description: Text("Start tomorrow's call with the + button."))
            }
        }
        .toolbar {
            Button("New Daily Call", systemImage: "plus") {
                editing = Editing(record: show.newDailyCall(in: context), isNew: true)
            }
        }
        .sheet(item: $editing) { DailyCallEditor(call: $0.record, isNew: $0.isNew) }
    }
}

private struct DailyCallEditor: View {
    @Bindable var call: DailyCall
    let isNew: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isPreviewing = false
    @State private var editingBlock: CallBlock?

    var body: some View {
        NavigationStack {
            Group {
                if isPreviewing {
                    PDFPreview(data: ReportRenderer.pdf(ReportDocument(dailyCall: call)))
                } else {
                    form
                }
            }
            .navigationTitle(isNew ? "New Daily Call" : "Daily Call")
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("View", selection: $isPreviewing) {
                        Text("Edit").tag(false)
                        Text("Preview").tag(true)
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
                if isNew {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { context.delete(call); dismiss() } }
                }
                if let show = call.show {
                    ToolbarItem(placement: .primaryAction) {
                        SendMenu(show: show, document: ReportDocument(dailyCall: call), attachPDF: false)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $editingBlock) { CallBlockEditor(block: $0).breakTimerBar() }
        }
        .breakTimerBar()
        .interactiveDismissDisabled()
        .presentationSizing(.page)
    }

    private var form: some View {
        Form {
            Section("Day") {
                DatePicker("Date", selection: $call.date, displayedComponents: .date)
            }
            Section("Location") {
                TextField("Location", text: $call.locationName)
                TextField("Address", text: $call.locationAddress, axis: .vertical)
            }
            Section {
                let blocks = call.sortedBlocks
                ForEach(blocks) { block in
                    Button { editingBlock = block } label: { CallBlockRow(block: block) }
                        .buttonStyle(.plain)
                }
                .onMove { from, to in
                    var reordered = blocks
                    reordered.move(fromOffsets: from, toOffset: to)
                    for (index, block) in reordered.enumerated() { block.sequence = index }
                }
                .onDelete { offsets in offsets.forEach { context.delete(blocks[$0]) } }
                Menu("Add", systemImage: "plus") {
                    ForEach(CallBlockKind.allCases) { kind in
                        Button(kind.name) { editingBlock = call.addBlock(kind, in: context) }
                    }
                }
            } header: {
                Text("Schedule")
            } footer: {
                Text("Blocks print in this order. Drag to reorder.")
            }
            Section {
                TextField("Notes", text: $call.notes, axis: .vertical).lineLimit(2...)
            } header: {
                Text("Notes")
            } footer: {
                Text("Each line becomes a numbered item at the end of the call.")
            }
        }
        .formStyle(.grouped)
    }
}

private struct CallBlockRow: View {
    let block: CallBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text([block.time, block.kind == .rehearsal ? nil : block.kind.name].compactMap { $0 }.filter { !$0.isEmpty }
                .joined(separator: " · ")).font(.headline)
            Text(block.sortedEntries.map(\.label).joined(separator: ", ")).font(.subheadline).lineLimit(2)
            Text([block.scene?.number, block.pages.isEmpty ? nil : "Pages \(block.pages)", block.activity]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Edits one block. Each character (or crew member) can be Not called, Called, or May be needed.
private struct CallBlockEditor: View {
    @Bindable var block: CallBlock
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private var show: Show? { block.dailyCall?.show }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $block.kind) {
                    ForEach(CallBlockKind.allCases) { Text($0.name).tag($0) }
                }
                TextField("Time (e.g. 6:30 – 7:15)", text: $block.time)
                if block.kind == .rehearsal {
                    ScenePicker(title: "Scene", scenes: show?.sortedScenes ?? [], selection: $block.scene)
                    TextField("Pages (e.g. 30-35)", text: $block.pages)
                }
                TextField(activityPrompt, text: $block.activity, axis: .vertical)
                if block.kind == .crew {
                    Section("Crew Called") {
                        let crew = show?.contacts(in: .crew) ?? []
                        if crew.isEmpty { Text("Add crew in Contacts first.").foregroundStyle(.secondary) }
                        ForEach(crew) { contact in
                            CallStatusPicker(label: contact.role.isEmpty ? contact.name : "\(contact.name) (\(contact.role))",
                                             status: status(contact: contact)) { block.setCall(contact: contact, optional: $0, in: context) }
                        }
                    }
                } else {
                    Section("Called") {
                        let characters = show?.sortedCharacters ?? []
                        if characters.isEmpty { Text("Add characters in Characters first.").foregroundStyle(.secondary) }
                        ForEach(characters) { character in
                            CallStatusPicker(label: character.callLabel, status: status(character: character)) {
                                block.setCall(character: character, optional: $0, in: context)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            // Crew calls list crew contacts; other blocks list characters. Drop whichever no longer applies.
            .onChange(of: block.kind) {
                block.entries?.filter { ($0.contact != nil) != (block.kind == .crew) }.forEach(context.delete)
            }
            .navigationTitle(block.kind.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var activityPrompt: String {
        switch block.kind {
        case .rehearsal: "Work (e.g. Blocking)"
        case .fitting: "Note (e.g. with wardrobe, costume shop)"
        case .crew: "What happens (e.g. Load-in, Preset)"
        }
    }

    /// `nil` = not called, `false` = called, `true` = may be needed.
    private func status(character: ShowCharacter? = nil, contact: Contact? = nil) -> Bool? {
        block.entries?.first { $0.character == character && $0.contact == contact }?.isOptional
    }
}

private struct CallStatusPicker: View {
    let label: String
    let status: Bool?
    let set: (Bool?) -> Void

    var body: some View {
        Picker(label, selection: Binding(get: { status }, set: set)) {
            Text("—").tag(nil as Bool?)
            Text("Called").tag(false as Bool?)
            Text("May be needed").tag(true as Bool?)
        }
    }
}
