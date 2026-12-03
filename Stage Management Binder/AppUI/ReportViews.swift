import SwiftUI
import SwiftData

// Rehearsal and performance reports (M2 step 3): list, editor, and preview. The preview draws the same
// `ReportDocument` that step 4 turns into the PDF and email.

struct ReportListView: View {
    let show: Show
    let kind: ReportKind
    @Environment(\.modelContext) private var context
    @State private var editing: Editing<Report>?

    var body: some View {
        let reports = show.reports(kind)
        List {
            ForEach(reports) { report in
                Button { editing = Editing(record: report, isNew: false) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ReportDocument.heading(for: report)).font(.headline)
                        Text(ReportDocument.longDate(report.date)).font(.subheadline)
                    }
                }
                .buttonStyle(.plain)
            }
            .onDelete { offsets in offsets.forEach { context.delete(reports[$0]) } }
        }
        .overlay {
            if reports.isEmpty {
                ContentUnavailableView("No \(kind.name)s", systemImage: "doc.text",
                                       description: Text("Start a report with the + button."))
            }
        }
        .toolbar {
            Button("New \(kind.name)", systemImage: "plus") {
                editing = Editing(record: show.newReport(kind, in: context), isNew: true)
            }
        }
        .sheet(item: $editing) { ReportEditor(report: $0.record, isNew: $0.isNew) }
    }
}

private struct ReportEditor: View {
    @Bindable var report: Report
    let isNew: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isPreviewing = false

    private var isPerformance: Bool { report.kind == .performance }

    var body: some View {
        NavigationStack {
            Group {
                if isPreviewing {
                    ReportPreview(document: ReportDocument(report: report))
                } else {
                    form
                }
            }
            .navigationTitle(isNew ? "New \(report.kind.name)" : report.kind.name)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("View", selection: $isPreviewing) {
                        Text("Edit").tag(false)
                        Text("Preview").tag(true)
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
                if isNew {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { context.delete(report); dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .interactiveDismissDisabled()
        .presentationSizing(.page)
    }

    private var form: some View {
        Form {
            Section("Report") {
                Stepper("Report number: \(report.number)", value: $report.number, in: 1...999)
                DatePicker("Date", selection: $report.date, displayedComponents: .date)
                if isPerformance {
                    TextField("Curtain time (e.g. 3:00 pm)", text: $report.curtainTime)
                    Stepper("Performance #\(report.performanceNumber)", value: $report.performanceNumber, in: 1...999)
                } else {
                    TextField("Start time (e.g. 6:00 pm)", text: $report.startTime)
                    TextField("End time (e.g. 9:30 pm)", text: $report.endTime)
                }
            }
            Section("Venue") {
                TextField("Venue", text: $report.venueName)
                TextField("Address", text: $report.venueAddress, axis: .vertical)
            }
            if isPerformance {
                Section("Show Personnel") {
                    TitledNameList(items: $report.personnel, titlePrompt: "Position", namePrompt: "Name")
                }
                Section("House Count") {
                    TextField("e.g. 70 (42 for prologue)", text: $report.houseCount)
                }
            }
            Section("Today’s Schedule") {
                TextField("Heading note (e.g. adjusted from Daily Call)", text: $report.scheduleNote)
                ScheduleList(items: $report.schedule)
            }
            if isPerformance { timing }
            ForEach(ReportTemplate.for(report.kind).sections, id: \.key) { section in
                Section {
                    TextField(section.title, text: noteBinding(section.key), axis: .vertical).lineLimit(2...)
                } header: {
                    Text(section.title)
                } footer: {
                    Text("Each line becomes a numbered item. Left empty, it prints “\(ReportTemplate.for(report.kind).emptyText)”")
                }
            }
            Section(ReportTemplate.for(report.kind).nextHeading.replacingOccurrences(of: ":", with: "")) {
                Toggle("Include next date", isOn: Binding(
                    get: { report.nextDate != nil },
                    set: { report.nextDate = $0 ? Calendar.current.date(byAdding: .day, value: 1, to: report.date) : nil }))
                if let next = report.nextDate {
                    DatePicker("Date", selection: Binding(get: { next }, set: { report.nextDate = $0 }), displayedComponents: .date)
                    TextField(isPerformance ? "e.g. 3:00 pm MATINEE PERFORMANCE #4" : "e.g. 2:00 pm – 5:30 pm", text: $report.nextDetails)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var timing: some View {
        Section {
            TextField("House Open", text: $report.houseOpen)
            TextField("House Open Detained? (blank = n/a)", text: $report.houseOpenDetained)
            TextField("Curtain Speech", text: $report.curtainSpeech)
            TextField("Show Start", text: $report.showStart)
            TextField("Show Detained? (blank = n/a)", text: $report.showDetained)
            TextField("Show Down", text: $report.showDown)
            ForEach(report.runSegments.indices, id: \.self) { index in
                let segment = report.runSegments[index]
                HStack {
                    Text(segment.label)
                    TextField("m:ss", text: $report.runSegments.element(index, \.duration)).multilineTextAlignment(.trailing)
                    if !segment.duration.isEmpty && ReportTime.durationSeconds(segment.duration) == nil {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                            .accessibilityLabel("Can't read this length; use minutes:seconds")
                    }
                }
            }
            LabeledContent("Total Runtime") {
                if let total = ReportTime.runtime(start: report.showStart, down: report.showDown) {
                    Text(ReportTime.format(total)).bold()
                } else {
                    Text("Enter Show Start and Show Down").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Performance Schedule and Timing")
        } footer: {
            Text("Type times like 3:04 pm (add seconds as 3:04:10 pm for an exact runtime). Total runtime is Show Down minus Show Start.")
        }
    }

    private func noteBinding(_ key: String) -> Binding<String> {
        Binding(get: { report.noteText(for: key) }, set: { report.setNoteText($0, for: key, in: context) })
    }
}

/// Editable "Title: Name" rows, for show personnel and creative-team credits.
struct TitledNameList: View {
    @Binding var items: [TitledName]
    let titlePrompt: String
    let namePrompt: String

    var body: some View {
        ForEach(items.indices, id: \.self) { index in
            HStack {
                TextField(titlePrompt, text: $items.element(index, \.title))
                TextField(namePrompt, text: $items.element(index, \.name))
                RemoveButton { items.remove(at: index) }
            }
        }
        Button("Add Line", systemImage: "plus") { items.append(TitledName()) }
    }
}

private struct ScheduleList: View {
    @Binding var items: [ScheduleItem]

    var body: some View {
        ForEach(items.indices, id: \.self) { index in
            HStack {
                TextField("Time", text: $items.element(index, \.time)).frame(maxWidth: 110)
                TextField("What happens", text: $items.element(index, \.text))
                RemoveButton { items.remove(at: index) }
            }
        }
        Button("Add Schedule Line", systemImage: "plus") { items.append(ScheduleItem()) }
    }
}

extension Binding {
    /// A binding to one field of one row, safe to use while rows are being removed: SwiftUI can briefly redraw
    /// a row after its element is gone, and a plain `$items[index]` would crash then.
    func element<Element, Field>(_ index: Int, _ field: WritableKeyPath<Element, Field>) -> Binding<Field>
    where Value == [Element], Field: ExpressibleByStringLiteral {
        Binding<Field>(
            get: { index < wrappedValue.count ? wrappedValue[index][keyPath: field] : "" },
            set: { if index < wrappedValue.count { wrappedValue[index][keyPath: field] = $0 } })
    }
}

struct RemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button("Remove", systemImage: "minus.circle", role: .destructive, action: action)
            .labelStyle(.iconOnly).buttonStyle(.borderless)
    }
}

/// Draws a `ReportDocument` as a white page, close to how the PDF will look.
struct ReportPreview: View {
    let document: ReportDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, block in
                    view(for: block)
                }
            }
            .frame(maxWidth: 612, alignment: .leading) // US Letter width in points
            .padding(48)
            .background(.white)
            .foregroundStyle(.black)
            .shadow(radius: 2)
            .padding()
        }
        .background(Color.gray.opacity(0.2))
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private func view(for block: ReportDocument.Block) -> some View {
        switch block {
        case .logo(let data):
            if let image = PlatformImage(data: data) {
                Image(platformImage: image).resizable().scaledToFit().frame(maxHeight: 80, alignment: .leading)
            }
        case .text(let text, let style):
            Text(text).font(Self.font(style))
        case .gap:
            Spacer().frame(height: 12)
        case .heading(let title, let note):
            (Text(title).font(.headline) + Text(note.isEmpty ? "" : " (\(note))").font(.caption.bold()))
                .padding(.top, 6)
        case .numbered(let items):
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(index + 1).").frame(width: 24, alignment: .trailing)
                    Text(item)
                }
                .padding(.leading, 12)
            }
        case .schedule(let items):
            Grid(alignment: .leading, verticalSpacing: 1) {
                ForEach(items, id: \.self) { item in
                    GridRow {
                        Text(item.time).frame(minWidth: 80, alignment: .leading)
                        Text(item.text)
                    }
                }
            }
        }
    }

    private static func font(_ style: ReportDocument.Style) -> Font {
        switch style {
        case .showTitle: .title2.bold()
        case .subtitle: .title3
        case .reportTitle: .headline
        case .emphasis: .body.italic()
        case .body: .body
        case .bold: .body.bold()
        case .small: .callout
        }
    }
}
