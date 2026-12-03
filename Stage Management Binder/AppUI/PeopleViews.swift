import SwiftUI
import SwiftData

// Contacts and distribution lists (M2 step 2). Editors reuse `EditorSheet` from PaperworkViews.swift.

// MARK: - Contacts

struct ContactListView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<Contact>?

    var body: some View {
        List {
            ForEach(ContactCategory.allCases) { category in
                let contacts = show.contacts(in: category)
                if !contacts.isEmpty {
                    Section(category.name) {
                        ForEach(contacts) { contact in
                            Button { editing = Editing(record: contact, isNew: false) } label: { ContactRow(contact: contact) }
                                .buttonStyle(.plain)
                        }
                        .onDelete { offsets in offsets.forEach { context.delete(contacts[$0]) } }
                    }
                }
            }
        }
        .overlay {
            if show.contacts?.isEmpty != false {
                ContentUnavailableView("No Contacts", systemImage: "person.2",
                                       description: Text("Add cast, crew, design, and production contacts with the + button."))
            }
        }
        .toolbar {
            Menu("Add Contact", systemImage: "plus") {
                ForEach(ContactCategory.allCases) { category in
                    Button(category.name) {
                        let contact = Contact(name: "", category: category)
                        context.insert(contact)
                        contact.show = show
                        editing = Editing(record: contact, isNew: true)
                    }
                }
            }
        }
        .sheet(item: $editing) { ContactEditor(contact: $0.record, isNew: $0.isNew) }
    }
}

private struct ContactRow: View {
    let contact: Contact

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(contact.name).font(.headline)
            if !contact.role.isEmpty { Text(contact.role).font(.subheadline) }
            Text([contact.phone, contact.email].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct ContactEditor: View {
    @Bindable var contact: Contact
    let isNew: Bool
    @Environment(\.modelContext) private var context
    @State private var showMedical = false

    var body: some View {
        EditorSheet(title: isNew ? "New Contact" : "Edit Contact", isNew: isNew, canSave: !isBlank(contact.name),
                    delete: { context.delete(contact) }) {
            TextField("Name", text: $contact.name)
            Picker("Category", selection: $contact.category) {
                ForEach(ContactCategory.allCases) { Text($0.name).tag($0) }
            }
            TextField(contact.category.roleLabel, text: $contact.role)
            if contact.category == .cast {
                Picker("Called as", selection: $contact.honorific) {
                    ForEach(Honorific.allCases) { Text($0.name).tag($0) }
                }
            }
            TextField("Phone", text: $contact.phone)
                #if os(iOS)
                .keyboardType(.phonePad)
                #endif
            TextField("Email", text: $contact.email)
                #if os(iOS)
                .keyboardType(.emailAddress).textInputAutocapitalization(.never)
                #endif
            Section("Emergency Contact") {
                TextField("Name", text: $contact.emergencyContactName)
                TextField("Phone", text: $contact.emergencyContactPhone)
            }
            Section {
                if showMedical {
                    TextField("Medical and allergy notes", text: medicalText, axis: .vertical)
                } else {
                    Button("Show Medical Info", systemImage: "eye") { showMedical = true }
                }
            } header: {
                Text("Medical / Allergies")
            } footer: {
                Text("PSM only. Never included in reports, emails, or shared binders.")
            }
        }
    }

    /// Edits the separate medical record, creating it on first use.
    private var medicalText: Binding<String> {
        Binding(get: { contact.medicalNote?.text ?? "" }, set: { text in
            if let note = contact.medicalNote {
                note.text = text
            } else {
                let note = MedicalNote(text: text)
                context.insert(note)
                contact.medicalNote = note
            }
        })
    }
}

// MARK: - Distribution lists

struct DistributionListsView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<DistributionList>?

    var body: some View {
        let lists = show.sortedDistributionLists
        List {
            ForEach(lists) { list in
                Button { editing = Editing(record: list, isNew: false) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(list.name).font(.headline)
                        Text("\(list.toAddresses.count) To · \(list.ccAddresses.count) Cc").font(.subheadline)
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(lists[$0]) } }
        }
        .overlay {
            if lists.isEmpty {
                ContentUnavailableView("No Distribution Lists", systemImage: "envelope",
                                       description: Text("Create lists like \"Full Company\" or \"Designers\" with the + button."))
            }
        }
        .toolbar {
            Button("Add List", systemImage: "plus") {
                let list = DistributionList(name: "")
                context.insert(list)
                list.show = show
                editing = Editing(record: list, isNew: true)
            }
        }
        .sheet(item: $editing) { DistributionListEditor(list: $0.record, show: show, isNew: $0.isNew) }
    }
}

private struct DistributionListEditor: View {
    @Bindable var list: DistributionList
    let show: Show
    let isNew: Bool
    @Environment(\.modelContext) private var context
    @State private var extraAddress = ""

    var body: some View {
        EditorSheet(title: isNew ? "New List" : "Edit List", isNew: isNew, canSave: !isBlank(list.name),
                    delete: { context.delete(list) }) {
            TextField("List name (e.g. Full Company)", text: $list.name)
            Section("Recipients") {
                ForEach(list.sortedRecipients) { RecipientRow(recipient: $0) }
                if list.recipients?.isEmpty != false {
                    Text("No one yet. Add contacts or addresses below.").foregroundStyle(.secondary)
                }
            }
            Section("Add") {
                HStack {
                    addMenu(cc: false)
                    addMenu(cc: true)
                }
                HStack {
                    TextField("Other email address", text: $extraAddress)
                        #if os(iOS)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        #endif
                    Button("Add", action: addExtraAddress).disabled(!Recipient.looksLikeEmail(extraAddress))
                }
            }
        }
    }

    /// "Add to To" / "Add to Cc": a whole category at once, or one person.
    private func addMenu(cc: Bool) -> some View {
        Menu(cc ? "Add to Cc" : "Add to To") {
            ForEach(ContactCategory.allCases) { category in
                let contacts = show.contacts(in: category)
                if !contacts.isEmpty {
                    Section(category.name) {
                        Button("All \(category.name)") { list.add(contacts, cc: cc, in: context) }
                        ForEach(contacts) { contact in
                            Button(contact.name) { list.add([contact], cc: cc, in: context) }
                        }
                    }
                }
            }
        }
    }

    private func addExtraAddress() {
        let recipient = Recipient(email: extraAddress.trimmingCharacters(in: .whitespaces))
        context.insert(recipient)
        recipient.list = list
        extraAddress = ""
    }
}

private struct RecipientRow: View {
    @Bindable var recipient: Recipient
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(recipient.displayName)
                if let address = recipient.address {
                    if recipient.contact != nil { Text(address).font(.caption).foregroundStyle(.secondary) }
                } else {
                    Label("No email address", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            Picker("Send as", selection: $recipient.isCc) {
                Text("To").tag(false)
                Text("Cc").tag(true)
            }
            .pickerStyle(.segmented).fixedSize().labelsHidden()
            Button("Remove", systemImage: "minus.circle", role: .destructive) { context.delete(recipient) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
    }
}
