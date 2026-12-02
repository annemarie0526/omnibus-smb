import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// One show's binder, split into sections picked from a menu in the toolbar.
struct ShowDetailView: View {
    enum BinderSection: String {
        case script = "Script", cues = "Cues", frenchScenes = "French Scenes"
        case scenes = "Scenes", props = "Props", presets = "Preset List", runSheet = "Run Sheet"
        case contacts = "Contacts", distribution = "Distribution Lists"
        case info = "Show Info"

        /// Menu groups, separated by dividers.
        static let groups: [[Self]] = [[.script, .cues, .frenchScenes], [.scenes, .props, .presets, .runSheet],
                                       [.contacts, .distribution], [.info]]
    }

    let show: Show
    @State private var section = BinderSection.script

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
            case .scenes: SceneListView(show: show)
            case .props: PropListView(show: show)
            case .presets: PresetListView(show: show)
            case .runSheet: RunSheetView(show: show)
            case .contacts: ContactListView(show: show)
            case .distribution: DistributionListsView(show: show)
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
        }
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
            }
            Section("Script") {
                if let script = show.currentScript { ScriptSettings(script: script) }
                ScriptImportButton(show: show)
            }
        }
        .formStyle(.grouped)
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
