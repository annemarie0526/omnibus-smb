import SwiftUI
import SwiftData
import OSLog

let log = Logger(subsystem: "ShowBinder", category: "app")

/// Sidebar of active shows plus Trash; the selected show fills the detail area.
struct RootView: View {
    enum Item: Hashable { case show(Show), trash }

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Show> { $0.deletedAt == nil }, sort: \Show.createdAt, order: .reverse)
    private var shows: [Show]
    @State private var selection: Item?
    /// The show whose full-screen timer was opened from the bar.
    @State private var timerShow: Show?

    var body: some View {
        VStack(spacing: 0) {
            binder
            BreakTimerBar { timerShow = $0 }
        }
        .fullScreen(isPresented: Binding(get: { timerShow != nil }, set: { if !$0 { timerShow = nil } })) {
            if let timerShow { RehearsalTimerView(show: timerShow) }
        }
    }

    private var binder: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("Shows") {
                    ForEach(shows) { show in
                        NavigationLink(value: Item.show(show)) { Text(show.name.isEmpty ? "Untitled Show" : show.name) }
                            .contextMenu { trashButton(show) }
                            .swipeActions { trashButton(show) }
                    }
                }
                NavigationLink(value: Item.trash) { Label("Trash", systemImage: "trash") }
            }
            .navigationTitle("Binders")
            .toolbar { Button("New Show", systemImage: "plus", action: addShow) }
        } detail: {
            switch selection {
            case .show(let show): ShowDetailView(show: show).id(show.persistentModelID)
            case .trash: TrashView()
            case nil: ContentUnavailableView("Select a Show", systemImage: "theatermasks")
            }
        }
        .task {
            do { try Trash.purgeExpired(in: context) } catch { log.error("Trash purge failed: \(error)") }
        }
    }

    private func addShow() {
        let show = Show(name: "New Show")
        context.insert(show)
        selection = .show(show)
    }

    private func trashButton(_ show: Show) -> some View {
        Button("Move to Trash", systemImage: "trash", role: .destructive) {
            if selection == .show(show) { selection = nil }
            Trash.move(show)
        }
    }
}

/// Trashed shows, with restore and permanent delete.
struct TrashView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Show> { $0.deletedAt != nil }, sort: \Show.deletedAt) private var trashed: [Show]
    @State private var confirmEmpty = false

    var body: some View {
        List(trashed) { show in
            HStack {
                VStack(alignment: .leading) {
                    Text(show.name.isEmpty ? "Untitled Show" : show.name)
                    if let date = Trash.purgeDate(for: show) {
                        Text("Deletes permanently on \(date.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Restore") { Trash.restore(show) }
            }
        }
        .overlay {
            if trashed.isEmpty {
                ContentUnavailableView("Trash Is Empty", systemImage: "trash",
                                       description: Text("Shows stay here for \(Trash.retentionDays) days before they're permanently deleted."))
            }
        }
        .navigationTitle("Trash")
        .toolbar {
            Button("Empty Trash", role: .destructive) { confirmEmpty = true }.disabled(trashed.isEmpty)
        }
        .confirmationDialog("Permanently delete \(trashed.count) show(s)?", isPresented: $confirmEmpty, titleVisibility: .visible) {
            Button("Delete Permanently", role: .destructive) {
                do { try Trash.empty(in: context) } catch { log.error("Empty trash failed: \(error)") }
            }
        } message: {
            Text("This deletes their scripts, cues, and all other data. It can't be undone.")
        }
    }
}
