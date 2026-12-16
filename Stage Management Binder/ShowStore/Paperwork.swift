import Foundation
import SwiftData

// Props, presets, and the run sheet (M2, brief F-005). Follows the CloudKit schema rules in Models.swift.
//
// Cross-references are relationships, not copied text, so an edit shows up everywhere at once:
// • The preset list isn't stored; it's every prop grouped by its preset scene (Decision 26).
// • A run-sheet entry links to its props; a prop's run-sheet position is the entries that link to it.
// • Deleting a prop or scene removes the link (`.nullify`); nothing else is deleted.

/// An act/scene of the play, e.g. "1.1" (Decision 25). Shared by props, presets, and the run sheet.
/// Named `ShowScene` because `Scene` is a SwiftUI type.
@Model final class ShowScene {
    var number: String = ""
    var title: String = ""
    /// Notes shown with this scene on the preset list.
    var presetNotes: String = ""
    /// Where this act/scene starts in the script, if marked (Decision 72). Line notes use it to fill in the scene.
    var start: ScriptLocation?
    /// See `Cue.goLabel`.
    var startLabel: LabelOffset?
    var show: Show?

    @Relationship(deleteRule: .nullify, inverse: \Prop.presetScene) var presetProps: [Prop]? = []
    @Relationship(deleteRule: .nullify, inverse: \RunSheetEntry.scene) var runSheetEntries: [RunSheetEntry]? = []
    @Relationship(deleteRule: .nullify, inverse: \CallBlock.scene) var callBlocks: [CallBlock]? = []
    @Relationship(deleteRule: .nullify, inverse: \LineNote.scene) var lineNotes: [LineNote]? = []

    init(number: String, title: String = "") {
        self.number = number
        self.title = title
    }

    /// "1.1" or "1.1 The nursery".
    var label: String { title.isEmpty ? number : "\(number) \(title)" }
}

@Model final class Prop {
    var name: String = ""
    /// The brief's `description`, renamed because `description` has a special meaning in Swift.
    var details: String = ""
    /// Raw value of `PropSource` (stored as a string, like `Cue.typeRaw`).
    var sourceRaw: String = PropSource.stock.rawValue
    var presetScene: ShowScene?
    var show: Show?

    @Relationship(deleteRule: .nullify, inverse: \RunSheetEntry.props) var runSheetEntries: [RunSheetEntry]? = []

    var source: PropSource {
        get { PropSource(rawValue: sourceRaw) ?? .stock }
        set { sourceRaw = newValue.rawValue }
    }

    init(name: String) { self.name = name }

    /// Where the prop appears on the run sheet, in run-sheet order, e.g. "1.1 p. 12; 2.3 p. 40".
    var runSheetPosition: String {
        (runSheetEntries ?? []).sorted(by: RunSheetEntry.runOrder).map(\.position).joined(separator: "; ")
    }
}

/// Where a prop comes from. Raw values are persisted — never change them.
nonisolated enum PropSource: String, CaseIterable, Identifiable, Sendable {
    case actorOwned, purchased, borrowed, stock

    var id: Self { self }
    var name: String {
        switch self {
        case .actorOwned: "Actor-owned"
        case .purchased: "Purchased"
        case .borrowed: "Borrowed"
        case .stock: "Stock"
        }
    }
}

/// One line of the run sheet: what happens, where, and who does it.
@Model final class RunSheetEntry {
    var scene: ShowScene?
    var page: String = ""
    var action: String = ""
    var responsible: String = ""
    /// Order within its scene; set when the entry is added and changed by drag-to-reorder.
    var sequence: Int = 0
    var props: [Prop]? = []
    var show: Show?

    init(scene: ShowScene?, sequence: Int) {
        self.scene = scene
        self.sequence = sequence
    }

    /// "1.1 p. 12", or just the scene or page if the other is missing.
    var position: String {
        [scene?.number, page.isEmpty ? nil : "p. \(page)"].compactMap { $0 }.joined(separator: " ")
    }

    /// Run-sheet order: by scene, then by sequence. Entries without a scene go last.
    static func runOrder(_ a: RunSheetEntry, _ b: RunSheetEntry) -> Bool {
        switch (a.scene, b.scene) {
        case let (sa?, sb?) where sa != sb: ShowScene.playOrder(sa, sb)
        case (nil, _?): false
        case (_?, nil): true
        default: a.sequence < b.sequence
        }
    }
}

extension ShowScene {
    /// Play order, comparing numbers the way people read them ("1.2" before "1.10").
    static func playOrder(_ a: ShowScene, _ b: ShowScene) -> Bool {
        a.number.localizedStandardCompare(b.number) == .orderedAscending
    }
}

extension Show {
    var sortedScenes: [ShowScene] { (scenes ?? []).sorted(by: ShowScene.playOrder) }

    /// Acts/scenes whose start is marked in the script, in script order.
    var scenesByStart: [ShowScene] {
        (scenes ?? []).filter { $0.start != nil }.sorted { ($0.start ?? ScriptLocation()) < ($1.start ?? ScriptLocation()) }
    }

    /// The act/scene running at a point in the script: the last one starting at or before it (Decision 72).
    func scene(at location: ScriptLocation) -> ShowScene? {
        scenesByStart.last { ($0.start ?? location) <= location }
    }

    /// Acts/scenes for a page header: the one still running at the top of the page, then any starting on it.
    func actScenes(onPage index: Int) -> [ShowScene] {
        let sorted = scenesByStart
        let carried = sorted.last { ($0.start?.pageIndex ?? 0) < index }
        return (carried.map { [$0] } ?? []) + sorted.filter { $0.start?.pageIndex == index }
    }

    var sortedProps: [Prop] {
        (props ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var runSheet: [RunSheetEntry] { (runSheetEntries ?? []).sorted(by: RunSheetEntry.runOrder) }

    /// The preset list: scenes in play order, each with the props preset in it (by name).
    /// Scenes with no props are left out; props without a preset scene aren't preset.
    var presetList: [(scene: ShowScene, props: [Prop])] {
        sortedScenes.compactMap { scene in
            let props = sortedProps.filter { $0.presetScene == scene }
            return props.isEmpty ? nil : (scene, props)
        }
    }

    /// Adds a run-sheet entry at the end of its scene.
    @discardableResult
    func addRunSheetEntry(scene: ShowScene?, in context: ModelContext) -> RunSheetEntry {
        let next = (runSheetEntries ?? []).filter { $0.scene == scene }.map(\.sequence).max().map { $0 + 1 } ?? 0
        let entry = RunSheetEntry(scene: scene, sequence: next)
        context.insert(entry)
        entry.show = self
        return entry
    }
}
