import SwiftUI
import SwiftData

// Rehearsal and performance reports (M2 step 3): list and editor. Preview and Send are in ReportSending.swift.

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
                    PDFPreview(data: ReportRenderer.pdf(ReportDocument(report: report)))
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
                if let show = report.show {
                    ToolbarItem(placement: .primaryAction) { SendMenu(show: show, document: ReportDocument(report: report)) }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .breakTimerBar()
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
