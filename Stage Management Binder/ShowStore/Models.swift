import Foundation
import SwiftData

// Schema rules — every model follows CloudKit's requirements so sync (M3) can be turned on
// without a data migration:
// • every stored property has a default value or is optional
// • every relationship (including to-many) is optional
// • no unique constraints and no `.deny` delete rules
// CloudKit schemas are additive-only once promoted to production: never rename or retype a
// stored property — add a new one instead. See Docs/Architecture.md.

/// A production. Every other record belongs to exactly one show, and deleting a show
/// cascades to all of them (F-013).
@Model final class Show {
    var name: String = ""
    var company: String = ""
    var venue: String = ""
    var createdAt: Date = Date.now
    /// When the show was moved to Trash; `nil` for active shows. See `Trash`.
    var deletedAt: Date?

    // Report header and footer, shared by every report (M2 step 3)
    var venueAddress: String = ""
    /// Creative team lines, in order: "Playwright: Anton Chekhov", "Director: …".
    var credits: [TitledName] = []
    /// Optional logo printed at the top of reports (Decision 35).
    @Attribute(.externalStorage) var logoData: Data?
    /// Whose name, phone, and email close each report ("Please contact … with any questions").
    var reportContact: Contact?
    /// The show's acts and intermissions, copied into each new performance report (Decision 34).
    var runSegmentLabels: [String] = ["Act 1", "Intermission", "Act 2"]

    @Relationship(deleteRule: .cascade, inverse: \Script.show) var scripts: [Script]? = []
    @Relationship(deleteRule: .cascade, inverse: \Cue.show) var cues: [Cue]? = []
    @Relationship(deleteRule: .cascade, inverse: \FrenchScene.show) var frenchScenes: [FrenchScene]? = []
    @Relationship(deleteRule: .cascade, inverse: \ShowScene.show) var scenes: [ShowScene]? = []
    @Relationship(deleteRule: .cascade, inverse: \Prop.show) var props: [Prop]? = []
    @Relationship(deleteRule: .cascade, inverse: \RunSheetEntry.show) var runSheetEntries: [RunSheetEntry]? = []
    @Relationship(deleteRule: .cascade, inverse: \Contact.show) var contacts: [Contact]? = []
    @Relationship(deleteRule: .cascade, inverse: \DistributionList.show) var distributionLists: [DistributionList]? = []
    @Relationship(deleteRule: .cascade, inverse: \Report.show) var reports: [Report]? = []
    @Relationship(deleteRule: .cascade, inverse: \ShowCharacter.show) var characters: [ShowCharacter]? = []
    @Relationship(deleteRule: .cascade, inverse: \DailyCall.show) var dailyCalls: [DailyCall]? = []
    @Relationship(deleteRule: .cascade, inverse: \BlockingDot.show) var blockingDots: [BlockingDot]? = []
    @Relationship(deleteRule: .cascade, inverse: \LineNote.show) var lineNotes: [LineNote]? = []

    init(name: String) { self.name = name }
}

/// An imported script PDF. The PDF bytes are stored untouched; annotations live in their own
/// records and are drawn as an overlay (brief §10, "ink is never flattened").
/// Modelled as to-many from `Show` so script revisions can be kept later without a schema change.
@Model final class Script {
    var fileName: String = ""
    @Attribute(.externalStorage) var pdfData: Data = Data()
    var pageCount: Int = 0
    /// Number of PDF pages before script page 1 (title page, cast list…). See `PageNumbering`.
    var pageOffset: Int = 0
    var importedAt: Date = Date.now
    var show: Show?

    init(fileName: String, pdfData: Data, pageCount: Int, pageOffset: Int = 0) {
        self.fileName = fileName
        self.pdfData = pdfData
        self.pageCount = pageCount
        self.pageOffset = pageOffset
    }
}

/// A called cue: a standby point and a GO point in the script.
@Model final class Cue {
    var number: String = ""
    /// Raw value of `CueType`, stored as a string so a type added in a later app version
    /// reads as `.other` on older versions instead of failing to decode.
    var typeRaw: String = CueType.lights.rawValue
    var standby = ScriptLocation()
    var go = ScriptLocation()
    /// What the cue is for (e.g. "Preshow", "internal"). Shown in the editor, cue list, and script reader — not while calling.
    var note: String = ""
    /// Where each label was dragged to, relative to its exact point; `nil` = label sits at the point (Decision 70).
    var standbyLabel: LabelOffset?
    var goLabel: LabelOffset?
    var show: Show?

    var type: CueType {
        get { CueType(rawValue: typeRaw) ?? .other }
        set { typeRaw = newValue.rawValue }
    }

    init(number: String, type: CueType, standby: ScriptLocation, go: ScriptLocation) {
        self.number = number
        self.typeRaw = type.rawValue
        self.standby = standby
        self.go = go
    }
}

/// The start of a French scene. A scene runs until the next one starts, so a page can hold
/// more than one.
@Model final class FrenchScene {
    var number: String = ""
    var start = ScriptLocation()
    /// See `Cue.goLabel`.
    var startLabel: LabelOffset?
    var show: Show?

    init(number: String, start: ScriptLocation) {
        self.number = number
        self.start = start
    }
}

/// Departments a cue can belong to. Raw values are persisted — never change them.
nonisolated enum CueType: String, CaseIterable, Identifiable, Sendable {
    case lights = "LX", sound = "SQ", fly = "FLY", deck = "DECK", projection = "PROJ", spot = "SPOT", other = "OTHER"

    var id: Self { self }
    var name: String {
        switch self {
        case .lights: "Lights"
        case .sound: "Sound"
        case .fly: "Fly"
        case .deck: "Deck"
        case .projection: "Projection"
        case .spot: "Spot"
        case .other: "Other"
        }
    }
}

/// A point in the script. Used by cues, French scenes, and (later) blocking and line notes.
nonisolated struct ScriptLocation: Codable, Hashable, Comparable, Sendable {
    /// Zero-based PDF page index (not the script page number — see `PageNumbering`).
    var pageIndex = 0
    /// Position on the displayed page, 0–1 from the left edge.
    var x = 0.0
    /// Position on the displayed page, 0–1 from the top edge.
    var y = 0.0
    /// The line of script text at this point. `nil` on image-only pages until OCR (v2).
    var lineText: String?

    /// Script reading order: page, then top to bottom, then left to right.
    static func < (a: Self, b: Self) -> Bool {
        (a.pageIndex, a.y, a.x) < (b.pageIndex, b.y, b.x)
    }
}

/// How far a marker's label has been dragged from its exact point, as a fraction of the page's width and height,
/// so a cue can be called mid-word with its label out in the margin and a line between them (Decision 70).
nonisolated struct LabelOffset: Codable, Hashable, Sendable {
    var dx = 0.0
    var dy = 0.0
}

extension Show {
    /// The script in use: the most recent import.
    var currentScript: Script? { scripts?.max { $0.importedAt < $1.importedAt } }

    /// Cues in calling order (by GO position).
    var sortedCues: [Cue] { (cues ?? []).sorted { $0.go < $1.go } }

    var sortedFrenchScenes: [FrenchScene] { (frenchScenes ?? []).sorted { $0.start < $1.start } }

    /// French scenes to show for a page: the one still running at the top of the page,
    /// followed by any that start on it.
    func frenchScenes(onPage index: Int) -> [FrenchScene] {
        let sorted = sortedFrenchScenes
        let carried = sorted.last { $0.start.pageIndex < index }
        return (carried.map { [$0] } ?? []) + sorted.filter { $0.start.pageIndex == index }
    }

    /// Replaces the script with a newly imported PDF. The old page offset is kept as a starting
    /// guess. Cues and French scenes keep their saved positions.
    func replaceScript(data: Data, fileName: String, pageCount: Int, in context: ModelContext) {
        let offset = min(currentScript?.pageOffset ?? 0, pageCount - 1)
        for old in scripts ?? [] { context.delete(old) }
        let script = Script(fileName: fileName, pdfData: data, pageCount: pageCount, pageOffset: offset)
        context.insert(script)
        script.show = self
    }
}
