import Foundation
import SwiftData

// Line notes (M3 step 2, brief F-014), laid out like the owner's Cherry Orchard line-notes sheet
// (Decision 62). Follows the CloudKit rules at the top of Models.swift.

/// One line note: a character got a line wrong at a spot in the script.
@Model final class LineNote {
    /// Where it was tapped or highlighted in the script; gives the page.
    var location = ScriptLocation()
    /// Raw value of `LineNoteType`.
    var typeRaw: String = LineNoteType.dropped.rawValue
    /// The sheet's "Description" column: what the actor said, e.g. "“Reason” instead of “bearing”".
    var details: String = ""
    /// The sheet's "Correct Line" column. Starts as the words highlighted in the script; editable.
    var correctLine: String = ""
    /// The highlight drawn on the script page, one box per line (Decision 94). Empty for notes made before highlighting.
    var highlight: [HighlightBox] = []
    var date: Date = Date.now
    /// Ticked once the actor has reviewed the note (Decision 63).
    var actorReviewed: Bool = false
    /// When this note was emailed to the actor; `nil` until then. Only unsent notes are emailed (Decision 64).
    var sentAt: Date?
    var character: ShowCharacter?
    /// The act/scene ("1.5") from the Scenes list.
    var scene: ShowScene?
    var show: Show?

    init(location: ScriptLocation, type: LineNoteType, date: Date = .now) {
        self.location = location
        self.typeRaw = type.rawValue
        self.correctLine = location.lineText ?? ""
        self.date = date
    }

    var type: LineNoteType {
        get { LineNoteType(rawValue: typeRaw) ?? .review }
        set { typeRaw = newValue.rawValue }
    }
}

/// Part of a line note's highlight: a box on the displayed page, as fractions (0–1) of its width and height from
/// the top left, so it lines up at any zoom.
nonisolated struct HighlightBox: Codable, Hashable, Sendable {
    var x = 0.0
    var y = 0.0
    var width = 0.0
    var height = 0.0
}

/// The owner's 7-code key (Decision 62). Raw values are persisted and printed — never change them.
nonisolated enum LineNoteType: String, CaseIterable, Identifiable, Sendable {
    case dropped = "D", added = "A", paraphrased = "P", skipped = "S", replaced = "R", review = "Rv", calledLine = "L"

    var id: Self { self }

    var name: String {
        switch self {
        case .dropped: "Dropped"
        case .added: "Added"
        case .paraphrased: "Paraphrasing"
        case .skipped: "Skipped"
        case .replaced: "Replaced"
        case .review: "Review"
        case .calledLine: "Called Line"
        }
    }

    /// The key's example of what goes in Description, shown as a hint while typing.
    var example: String {
        switch self {
        case .dropped: "“Hello”"
        case .added: "“First” after “my”"
        case .paraphrased: "“Hi my name happens to be”"
        case .skipped: "Glenn: “I’m Glenn”"
        case .replaced: "“Hello” with “Hi”"
        case .review: "Look over “Hello my name is” or p. ##"
        case .calledLine: ""
        }
    }
}

/// One actor's unsent notes: what one email contains. An actor playing two roles gets one email.
nonisolated struct LineNoteBatch: Identifiable {
    /// `nil` when the role isn't cast yet; those notes can't be emailed.
    let actor: Contact?
    let characters: [ShowCharacter]
    /// Script order (Decision 64).
    let notes: [LineNote]

    var id: String { actor.map { "\($0.persistentModelID)" } ?? "uncast-\(characters.map(\.name))" }

    /// "Firs", or "Stationmaster/Beggar" for an actor with two roles.
    var characterNames: String { characters.map(\.name).joined(separator: "/") }

    /// Why this batch can't be emailed, or `nil` if it can.
    var problem: String? {
        guard let actor else { return "Not cast — choose who plays \(characterNames) in Characters." }
        return Recipient.looksLikeEmail(actor.email) ? nil : "\(actor.name) has no email address in Contacts."
    }

    func markSent(at date: Date = .now) { notes.forEach { $0.sentAt = date } }
}

extension Show {
    /// All line notes in script order; notes on the same spot in the order they were taken.
    var sortedLineNotes: [LineNote] {
        (lineNotes ?? []).sorted { ($0.location, $0.date) < ($1.location, $1.date) }
    }

    /// Highlights to draw on a page: notes not yet emailed, so the script clears once a night's notes go out.
    func lineNoteHighlights(onPage index: Int) -> [HighlightBox] {
        (lineNotes ?? []).filter { $0.sentAt == nil && $0.location.pageIndex == index }.flatMap(\.highlight)
    }

    /// Unsent notes grouped by actor (uncast roles grouped by character), in name order.
    /// Notes with no character are left out; they can't be sent to anyone.
    var unsentLineNoteBatches: [LineNoteBatch] {
        let unsent = sortedLineNotes.filter { $0.sentAt == nil && $0.character != nil }
        var groups: [String: [LineNote]] = [:]
        for note in unsent {
            let key = note.character?.actor.map { "\($0.persistentModelID)" } ?? "uncast-\(note.character.map { "\($0.persistentModelID)" } ?? "")"
            groups[key, default: []].append(note)
        }
        return groups.values.map { notes in
            let characters = Set(notes.compactMap(\.character)).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return LineNoteBatch(actor: notes.first?.character?.actor, characters: characters, notes: notes)
        }
        .sorted { $0.characterNames.localizedStandardCompare($1.characterNames) == .orderedAscending }
    }

    @discardableResult
    func addLineNote(at location: ScriptLocation, type: LineNoteType, character: ShowCharacter?, scene: ShowScene?,
                     details: String, correctLine: String, highlight: [HighlightBox] = [], in context: ModelContext) -> LineNote {
        let note = LineNote(location: location, type: type)
        note.details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        note.correctLine = correctLine.trimmingCharacters(in: .whitespacesAndNewlines)
        note.highlight = highlight
        context.insert(note)
        note.show = self
        note.character = character
        note.scene = scene
        return note
    }
}
