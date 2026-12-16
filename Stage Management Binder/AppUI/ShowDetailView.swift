import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// One show's binder, split into sections picked from a menu in the toolbar.
struct ShowDetailView: View {
    enum BinderSection: String {
        case script = "Script", cues = "Cues", frenchScenes = "French Scenes", blocking = "Blocking", lineNotes = "Line Notes"
        case scenes = "Scenes", props = "Props", presets = "Preset List", runSheet = "Run Sheet"
        case contacts = "Contacts", characters = "Characters", distribution = "Distribution Lists"
        case dailyCalls = "Daily Calls", rehearsalReports = "Rehearsal Reports", performanceReports = "Performance Reports"
        case info = "Show Info"

        /// Menu groups, separated by dividers.
        static let groups: [[Self]] = [[.script, .cues, .frenchScenes, .blocking, .lineNotes],[.scenes, .props, .presets, .runSheet],
                                       [.contacts, .characters, .distribution],
                                       [.dailyCalls, .rehearsalReports, .performanceReports], [.info]]
    }

    let show: Show
    @State private var section = BinderSection.script
    @State private var showingTimer = false

    var body: some View {
        Group {
            switch section {
            case .script:
                if let script = show.currentScript {
                    ScriptReaderView(show: show, script: script).id(script.persistentModelID)
                } else {
                    ContentUnavailableView {
                        Label("No Script", systemImage: "doc")
                    } description: {
                        Text("Import the script PDF to start.")
                    } actions: {
                        ScriptImportButton(show: show)
                    }
                }
            case .cues: CueListView(show: show)
            case .frenchScenes: FrenchSceneListView(show: show)
            case .blocking: BlockingListView(show: show)
            case .lineNotes: LineNoteListView(show: show)
            case .scenes: SceneListView(show: show)
            case .props: PropListView(show: show)
            case .presets: PresetListView(show: show)
            case .runSheet: RunSheetView(show: show)
            case .contacts: ContactListView(show: show)
            case .characters: CharacterListView(show: show)
            case .distribution: DistributionListsView(show: show)
            case .dailyCalls: DailyCallListView(show: show)
            case .rehearsalReports: ReportListView(show: show, kind: .rehearsal).id(ReportKind.rehearsal)
            case .performanceReports: ReportListView(show: show, kind: .performance).id(ReportKind.performance)
            case .info: ShowInfoView(show: show)
            }
        }
        .navigationTitle(show.name)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $section) {
                    ForEach(BinderSection.groups, id: \.self) { group in
                        Section { ForEach(group, id: \.self) { Text($0.rawValue).tag($0) } }
                    }
                }
                .pickerStyle(.menu)
            }
            ToolbarItem(placement: .primaryAction) {
                // Filled icon while a rehearsal is being timed.
                Button("Rehearsal Timer", systemImage: show.runningTimerReport == nil ? "timer" : "timer.circle.fill") {
                    showingTimer = true
                }
            }
        }
        .fullScreen(isPresented: $showingTimer) { RehearsalTimerView(show: show) }
    }
}

/// Show details and script settings.
struct ShowInfoView: View {
    @Bindable var show: Show

    var body: some View {
        Form {
            Section("Show") {
                TextField("Name", text: $show.name)
                TextField("Company", text: $show.company)
                TextField("Venue", text: $show.venue)
                TextField("Venue address", text: $show.venueAddress, axis: .vertical)
            }
            Section("Script") {
                if let script = show.currentScript { ScriptSettings(script: script) }
                ScriptImportButton(show: show)
            }
            Section {
                TitledNameList(items: $show.credits, titlePrompt: "Title (e.g. Director)", namePrompt: "Name")
            } header: {
                Text("Creative Team")
            } footer: {
                Text("Printed near the top of every report, in this order.")
            }
            Section {
                Picker("Contact at the end of reports", selection: $show.reportContact) {
                    Text("None").tag(nil as Contact?)
                    ForEach(ContactCategory.allCases) { category in
                        ForEach(show.contacts(in: category)) { Text($0.name).tag($0 as Contact?) }
                    }
                }
                LogoPicker(show: show)
            } header: {
                Text("Reports")
            } footer: {
                Text("Reports end with “Please contact … with any questions or concerns.” and that person’s phone and email from Contacts.")
            }
            Section {
                ForEach(show.runSegmentLabels.indices, id: \.self) { index in
                    HStack {
                        TextField("e.g. Act 1", text: Binding(
                            get: { index < show.runSegmentLabels.count ? show.runSegmentLabels[index] : "" },
                            set: { if index < show.runSegmentLabels.count { show.runSegmentLabels[index] = $0 } }))
                        RemoveButton { show.runSegmentLabels.remove(at: index) }
                    }
                }
                Button("Add Act or Intermission", systemImage: "plus") { show.runSegmentLabels.append("") }
            } header: {
                Text("Acts and Intermissions")
            } footer: {
                Text("Used for run times in new performance reports.")
            }
        }
        .formStyle(.grouped)
    }
}

/// Chooses, shows, or removes the show's report logo. Images over 2 MB are refused to keep report emails small.
private struct LogoPicker: View {
    @Bindable var show: Show
    @State private var isPicking = false
    @State private var error: String?

    static let maxBytes = 2_000_000

    var body: some View {
        HStack {
            if let data = show.logoData, let image = PlatformImage(data: data) {
                Image(platformImage: image).resizable().scaledToFit().frame(height: 50)
                Spacer()
                Button("Remove Logo", role: .destructive) { show.logoData = nil }
            } else {
                Text("Logo")
                Spacer()
            }
            Button(show.logoData == nil ? "Choose Logo…" : "Replace…") { isPicking = true }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url), PlatformImage(data: data) != nil else {
                error = "That file couldn't be read as an image."
                return
            }
            guard data.count <= Self.maxBytes else {
                error = "That image is larger than 2 MB. Please use a smaller version of the logo."
                return
            }
            show.logoData = data
        }
        .alert("Can't Use This Logo", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: {
            Text(error ?? "")
        }
    }
}

private struct ScriptSettings: View {
    @Bindable var script: Script

    var body: some View {
        LabeledContent("File", value: script.fileName)
        LabeledContent("PDF pages", value: "\(script.pageCount)")
        Stepper(value: $script.pageOffset, in: 0...max(script.pageCount - 1, 0)) {
            VStack(alignment: .leading) {
                Text("Page offset: \(script.pageOffset)")
                Text("Script page 1 is PDF page \(script.pageOffset + 1).").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Picks a PDF and imports (or replaces) the show's script, showing a specific error on failure.
struct ScriptImportButton: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @State private var isPicking = false
    @State private var error: ScriptImportError?

    var body: some View {
        Button(show.currentScript == nil ? "Import Script…" : "Replace Script…", systemImage: "doc.badge.plus") { isPicking = true }
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.pdf]) { result in
                do throws(ScriptImportError) {
                    guard case .success(let url) = result else { throw .unreadable }
                    let pdf = try ScriptImporter.readPDF(at: url)
                    show.replaceScript(data: pdf.data, fileName: url.lastPathComponent, pageCount: pdf.pageCount, in: context)
                } catch {
                    self.error = error
                }
            }
            .alert(isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } }), error: error) { _ in
                Button("OK") {}
            } message: { error in
                Text(error.recoverySuggestion ?? "")
            }
    }
}
