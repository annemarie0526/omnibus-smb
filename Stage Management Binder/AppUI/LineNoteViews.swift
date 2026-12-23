import SwiftUI
import SwiftData
#if canImport(MessageUI)
import MessageUI
#endif

// Line notes (M3 step 2). Taken from the script reader (ScriptReaderView, "Line Notes" mode), reviewed here,
// and emailed to each actor after rehearsal (Decisions 62–65).

/// A highlighted passage waiting for its line note.
struct PendingLineNote: Identifiable {
    let id = UUID()
    let passage: ScriptPassage
}

/// Quick entry while watching a run (Decision 93). The highlight fills in the character, the correct line, and the
/// act/scene; that leaves the type and what was actually said or done. With the Pencil, writing in the text box is
/// turned into text by the system (Scribble).
struct LineNoteEntry: View {
    let show: Show
    let passage: ScriptPassage
    @Binding var character: ShowCharacter?
    @Binding var scene: ShowScene?
    @State private var type: LineNoteType?
    @State private var details = ""
    @State private var correctLine: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    init(show: Show, passage: ScriptPassage, character: Binding<ShowCharacter?>, scene: Binding<ShowScene?>) {
        self.show = show
        self.passage = passage
        _character = character
        _scene = scene
        _correctLine = State(initialValue: passage.text)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Character", selection: $character) {
                        Text("Choose…").tag(nil as ShowCharacter?)
                        ForEach(show.sortedCharacters) { Text($0.name).tag($0 as ShowCharacter?) }
                    }
                    TextField("Correct line", text: $correctLine, axis: .vertical)
                } footer: {
                    if character == nil { Text(characterHint) }
                }
                Section("Issue") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(LineNoteType.allCases) { option in
                            Button { type = option } label: {
                                VStack(spacing: 2) {
                                    Text(option.rawValue).font(.title2.bold())
                                    Text(option.name).font(.caption)
                                }
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .foregroundStyle(type == option ? Color.white : Color.accentColor)
                                .background(type == option ? Color.accentColor : Color.accentColor.opacity(0.12), in: .rect(cornerRadius: 10))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.name)
                            .accessibilityAddTraits(type == option ? .isSelected : [])
                        }
                    }
                }
                Section("What They Said or Did") {
                    TextField("What they said or did", text: $details, prompt: Text(detailsPrompt), axis: .vertical)
                        .labelsHidden()
                        .lineLimit(3...8)
                }
                Section {
                    // The shared picker (PaperworkViews.swift). An inline Picker here failed to compile for a
                    // real iPad ("ShowScene must conform to Hashable", a compiler quirk with @Model types).
                    ScenePicker(title: "Act.Scene", scenes: show.sortedScenes, selection: $scene)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Line Note · \(PageNumbering.label(pdfIndex: passage.location.pageIndex, offset: show.currentScript?.pageOffset ?? 0))")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(type == nil || character == nil)
                }
            }
        }
        .breakTimerBar()
        .frame(minWidth: 420, minHeight: 600)
        .onAppear(perform: fillIn)
    }

    /// The act/scene comes from where the note is in the script, when its start is marked (Decision 72). The
    /// character comes from the script too; if the script doesn't say, it's left for the owner to choose rather than
    /// guessed, except on a scanned page, where both carry over from the last note.
    private func fillIn() {
        if let here = show.scene(at: passage.location) { scene = here }
        if passage.pageHasText {
            let characters = show.sortedCharacters
            character = passage.speaker?.nameIndex.flatMap { characters.indices.contains($0) ? characters[$0] : nil }
        }
    }

    private var characterHint: String {
        guard let speaker = passage.speaker, speaker.nameIndex == nil else { return "Choose the character to save the note." }
        return "The script says \(speaker.printed), who isn’t in Characters. Choose someone, or add them in Characters first."
    }

    private var detailsPrompt: String {
        guard let example = type?.example, !example.isEmpty else { return "Type or write with the Pencil (optional)" }
        return "e.g. \(example)"
    }

    private func save() {
        guard let type else { return }
        show.addLineNote(at: passage.location, type: type, character: character, scene: scene, details: details,
                         correctLine: correctLine, highlight: passage.boxes, in: context)
        dismiss()
    }
}

/// Every line note, grouped by character, in script order (the per-actor list, F-014).
struct LineNoteListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: LineNote?
    @State private var characterFilter: ShowCharacter?
    @State private var hideReviewed = false
    @State private var isSending = false

    var body: some View {
        let groups = groupedNotes
        let newCount = show.unsentLineNoteBatches.reduce(0) { $0 + $1.notes.count }
        List {
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.notes) { note in
                        LineNoteRow(note: note, pageOffset: show.currentScript?.pageOffset ?? 0) { editing = note }
                    }
                    .onDelete { offsets in offsets.forEach { context.delete(group.notes[$0]) } }
                }
            }
        }
        .overlay {
            if groups.isEmpty {
                ContentUnavailableView("No Line Notes", systemImage: "text.badge.checkmark",
                                       description: Text("In Script, turn on Line Notes, then highlight what an actor got wrong."))
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Picker("Character", selection: $characterFilter) {
                    Text("All Characters").tag(nil as ShowCharacter?)
                    ForEach(show.sortedCharacters) { Text($0.name).tag($0 as ShowCharacter?) }
                }
                .pickerStyle(.menu)
                Toggle("Hide Reviewed", systemImage: "checkmark.circle", isOn: $hideReviewed)
                Button("Email New Notes (\(newCount))…", systemImage: "paperplane") { isSending = true }
                    .disabled(newCount == 0)
            }
        }
        .sheet(item: $editing) { LineNoteEditor(note: $0) }
        .sheet(isPresented: $isSending) { LineNoteSendSheet(show: show) }
    }

    /// One section per character, in name order; notes with no character last.
    private var groupedNotes: [(title: String, notes: [LineNote])] {
        let notes = show.sortedLineNotes.filter {
            (characterFilter == nil || $0.character == characterFilter) && !(hideReviewed && $0.actorReviewed)
        }
        let byName = Dictionary(grouping: notes) { $0.character?.name ?? "" }
        return byName.keys.sorted { a, b in
            a.isEmpty != b.isEmpty ? !a.isEmpty : a.localizedStandardCompare(b) == .orderedAscending
        }
        .map { (title: $0.isEmpty ? "No Character" : $0, notes: byName[$0] ?? []) }
    }
}

private struct LineNoteRow: View {
    @Bindable var note: LineNote
    let pageOffset: Int
    let edit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { note.actorReviewed.toggle() } label: {
                Image(systemName: note.actorReviewed ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(note.actorReviewed ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(note.actorReviewed ? "Actor reviewed" : "Not reviewed by actor")
            .accessibilityHint("Toggles whether the actor has reviewed this note")

            Button(action: edit) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(note.type.rawValue).bold()
                        Text([note.scene?.number, PageNumbering.label(pdfIndex: note.location.pageIndex, offset: pageOffset),
                              note.date.formatted(.dateTime.month(.defaultDigits).day())]
                            .compactMap { $0 }.joined(separator: " · "))
                        if note.sentAt == nil { Text("New").font(.caption.bold()).foregroundStyle(.orange) }
                    }
                    .font(.subheadline)
                    if !note.details.isEmpty { Text(note.details) }
                    if !note.correctLine.isEmpty { Text(note.correctLine).font(.caption).italic().foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Edits a note after it was taken: everything, plus whether it's been sent.
private struct LineNoteEditor: View {
    @Bindable var note: LineNote
    @Environment(\.modelContext) private var context

    var body: some View {
        let show = note.show
        EditorSheet(title: "Line Note", isNew: false, canSave: true, delete: { context.delete(note) }) {
            Picker("Type", selection: $note.type) {
                ForEach(LineNoteType.allCases) { Text("\($0.rawValue) — \($0.name)").tag($0) }
            }
            Picker("Character", selection: $note.character) {
                Text("None").tag(nil as ShowCharacter?)
                ForEach(show?.sortedCharacters ?? []) { Text($0.name).tag($0 as ShowCharacter?) }
            }
            ScenePicker(title: "Act.Scene", scenes: show?.sortedScenes ?? [], selection: $note.scene)
            TextField("Description", text: $note.details, axis: .vertical)
            TextField("Correct line", text: $note.correctLine, axis: .vertical)
            Toggle("Actor has reviewed it", isOn: $note.actorReviewed)
            LabeledContent("Emailed", value: note.sentAt?.formatted(date: .abbreviated, time: .shortened) ?? "Not yet")
            if note.sentAt != nil {
                Button("Send Again with the Next Notes") { note.sentAt = nil }
            }
        }
    }
}

/// Emails each actor their new notes: one Mail message per actor, each reviewed and sent by hand
/// ("semi-automatic", Decision 64).
private struct LineNoteSendSheet: View {
    let show: Show
    @Environment(\.dismiss) private var dismiss
    @State private var problem: String?
    /// Mac: drafts were opened in Mail; ask whether they were sent before marking the notes.
    @State private var openedInMail: [LineNoteBatch] = []
    #if os(iOS)
    /// iPad: actors still to compose, one Mail screen at a time.
    @State private var queue: [LineNoteBatch] = []
    @State private var isComposing = false
    #endif

    var body: some View {
        let batches = show.unsentLineNoteBatches
        let ready = batches.filter { $0.problem == nil }
        NavigationStack {
            List {
                Section {
                    ForEach(batches) { batch in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(batch.characterNames).font(.headline)
                            Text("\(batch.notes.count) new \(batch.notes.count == 1 ? "note" : "notes")" +
                                 (batch.actor.map { " · \($0.name) · \($0.email)" } ?? ""))
                                .font(.subheadline)
                            if let problem = batch.problem {
                                Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                            }
                        }
                    }
                } footer: {
                    Text("Each actor gets one email with only the notes taken since their last one, in script order. You review each email in Mail and press Send.")
                }
            }
            .overlay {
                if batches.isEmpty { ContentUnavailableView("No New Line Notes", systemImage: "checkmark") }
            }
            .navigationTitle("Email Line Notes")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create \(ready.count) \(ready.count == 1 ? "Email" : "Emails")") { send(ready) }
                        .disabled(ready.isEmpty)
                }
            }
        }
        .breakTimerBar()
        .frame(minWidth: 460, minHeight: 420)
        #if os(iOS)
        .sheet(isPresented: $isComposing, onDismiss: next) {
            if let batch = queue.first {
                MailComposer(draft: draft(for: batch)) { sent in if sent { batch.markSent() } }.ignoresSafeArea()
            }
        }
        #endif
        .alert("Did You Send the Emails?", isPresented: Binding(get: { !openedInMail.isEmpty }, set: { if !$0 { openedInMail = [] } })) {
            Button("Yes, Mark as Sent") { openedInMail.forEach { $0.markSent() } }
            Button("Not Yet", role: .cancel) {}
        } message: {
            Text("Mail opened one new message per actor. Once you’ve sent them, mark the notes as sent so they aren’t emailed again.")
        }
        .alert("Can't Create the Emails", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func draft(for batch: LineNoteBatch) -> MailDraft {
        LineNoteEmail(batch: batch, show: show).draft(to: batch.actor?.email.trimmingCharacters(in: .whitespaces) ?? "")
    }

    private func send(_ batches: [LineNoteBatch]) {
        #if os(iOS)
        guard MFMailComposeViewController.canSendMail() else {
            problem = "Mail isn’t set up on this iPad. Add an account in the Mail app first."
            return
        }
        queue = batches
        isComposing = true
        #else
        MacMail.open(batches.map(draft(for:))) { problem = $0 }
        // Only ask "did you send them?" if Mail actually got the drafts.
        if problem == nil { openedInMail = batches }
        #endif
    }

    #if os(iOS)
    /// After each Mail screen closes, open the next actor's.
    private func next() {
        if !queue.isEmpty { queue.removeFirst() }
        if !queue.isEmpty { isComposing = true }
    }
    #endif
}
