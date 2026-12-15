import Foundation
import SwiftData

// Characters and Daily Calls (M2 step 5, Decisions 38, 48–53). Follows the CloudKit schema rules in Models.swift.
// The layout follows the owner's Three Sisters Daily Call.

/// A character in the play and, if cast, the actor playing them (Decision 49). Named `ShowCharacter` because
/// `Character` is a Swift type (Decision 16). M3 blocking will use the same list.
@Model final class ShowCharacter {
    var name: String = ""
    var actor: Contact?
    var show: Show?
    /// Raw value of `BlockingColor` for this character's blocking dots; "" until assigned (M3).
    var colorRaw: String = ""

    /// Removing a character removes it from Daily Calls.
    @Relationship(deleteRule: .cascade, inverse: \CallEntry.character) var callEntries: [CallEntry]? = []
    /// Removing a character keeps its blocking dots, unassigned (Decision 60).
    @Relationship(deleteRule: .nullify, inverse: \BlockingDot.character) var blockingDots: [BlockingDot]? = []
    /// Removing a character keeps its line notes, with no character.
    @Relationship(deleteRule: .nullify, inverse: \LineNote.character) var lineNotes: [LineNote]? = []

    init(name: String) { self.name = name }

    /// "Irina (Ms. Hulse)", or just "Rode" if the role isn't cast yet (Decision 37).
    var callLabel: String { actor.map { "\(name) (\($0.calledName))" } ?? name }
}

/// How an actor is named on a Daily Call (Decision 48). Raw values are persisted — never change them.
nonisolated enum Honorific: String, CaseIterable, Identifiable, Sendable {
    case none = "", mr = "Mr.", ms = "Ms.", mx = "Mx."

    var id: Self { self }
    var name: String { self == .none ? "Name only" : rawValue }
}

extension Contact {
    var honorific: Honorific {
        get { Honorific(rawValue: honorificRaw) ?? .none }
        set { honorificRaw = newValue.rawValue }
    }

    /// "Ms. Hulse" with an honorific; the full name without one.
    var calledName: String {
        let last = name.split(separator: " ").last.map(String.init) ?? name
        return honorific == .none ? name : "\(honorific.rawValue) \(last)"
    }
}

/// One day's call (Decision 38). Sent as email text to a distribution list (Decision 50).
@Model final class DailyCall {
    /// The day being called.
    var date: Date = Date.now
    var locationName: String = ""
    var locationAddress: String = ""
    /// Printed at the end; one numbered item per line.
    var notes: String = ""
    var show: Show?

    @Relationship(deleteRule: .cascade, inverse: \CallBlock.dailyCall) var blocks: [CallBlock]? = []

    init(date: Date) { self.date = date }

    var sortedBlocks: [CallBlock] { (blocks ?? []).sorted { $0.sequence < $1.sequence } }

    /// Adds a block at the end.
    @discardableResult
    func addBlock(_ kind: CallBlockKind, in context: ModelContext) -> CallBlock {
        let block = CallBlock(kind: kind, sequence: (blocks ?? []).map(\.sequence).max().map { $0 + 1 } ?? 0)
        context.insert(block)
        block.dailyCall = self
        return block
    }
}

nonisolated enum CallBlockKind: String, CaseIterable, Identifiable, Sendable {
    case rehearsal, fitting, crew

    var id: Self { self }
    var name: String {
        switch self {
        case .rehearsal: "Rehearsal"
        case .fitting: "Costume Fitting"
        case .crew: "Crew Call"
        }
    }
}

/// One time slot on a Daily Call: a rehearsal block, costume fitting, or crew call (Decision 52).
@Model final class CallBlock {
    var kindRaw: String = CallBlockKind.rehearsal.rawValue
    /// As typed: "6:30 – 7:15".
    var time: String = ""
    /// Rehearsal only, picked from the Scenes list (Decision 51).
    var scene: ShowScene?
    /// Rehearsal only: "30-35".
    var pages: String = ""
    /// What happens: "Blocking", a fitting note, or the crew task.
    var activity: String = ""
    /// Order on the call; changed by drag-to-reorder.
    var sequence: Int = 0
    var dailyCall: DailyCall?

    @Relationship(deleteRule: .cascade, inverse: \CallEntry.block) var entries: [CallEntry]? = []

    var kind: CallBlockKind {
        get { CallBlockKind(rawValue: kindRaw) ?? .rehearsal }
        set { kindRaw = newValue.rawValue }
    }

    init(kind: CallBlockKind, sequence: Int) {
        self.kindRaw = kind.rawValue
        self.sequence = sequence
    }

    /// Who's called, in the order they were added.
    var sortedEntries: [CallEntry] { (entries ?? []).sorted { $0.sequence < $1.sequence } }

    /// Calls a character or crew member, or changes whether they're optional. `optional: nil` removes them.
    func setCall(character: ShowCharacter? = nil, contact: Contact? = nil, optional: Bool?, in context: ModelContext) {
        let existing = entries?.first { $0.character == character && $0.contact == contact }
        guard let optional else {
            if let existing {
                // Detach first so the block stops listing them immediately, not only after the next save.
                entries?.removeAll { $0 == existing }
                context.delete(existing)
            }
            return
        }
        if let existing {
            existing.isOptional = optional
        } else {
            let entry = CallEntry(isOptional: optional, sequence: (entries ?? []).map(\.sequence).max().map { $0 + 1 } ?? 0)
            context.insert(entry)
            entry.character = character
            entry.contact = contact
            entry.block = self
        }
    }
}

/// One person called in a block: a character (rehearsals, fittings) or a crew contact (crew calls).
@Model final class CallEntry {
    var character: ShowCharacter?
    var contact: Contact?
    /// "May be needed, not required"; printed in parentheses (Decision 37).
    var isOptional: Bool = false
    var sequence: Int = 0
    var block: CallBlock?

    init(isOptional: Bool, sequence: Int) {
        self.isOptional = isOptional
        self.sequence = sequence
    }

    /// "Irina (Ms. Hulse)", "Pat Crew (Deck Crew)", wrapped in parentheses when optional.
    var label: String {
        let text = character?.callLabel ?? contact.map { $0.role.isEmpty ? $0.name : "\($0.name) (\($0.role))" } ?? ""
        return isOptional ? "(\(text))" : text
    }
}

extension Show {
    var sortedCharacters: [ShowCharacter] {
        (characters ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var sortedDailyCalls: [DailyCall] { (dailyCalls ?? []).sorted { $0.date > $1.date } }

    /// Starts a Daily Call for the day after `today`, at the location of the latest call (or the show's venue).
    @discardableResult
    func newDailyCall(today: Date = .now, in context: ModelContext) -> DailyCall {
        let call = DailyCall(date: Calendar.current.date(byAdding: .day, value: 1, to: today) ?? today)
        if let last = sortedDailyCalls.first {
            call.locationName = last.locationName
            call.locationAddress = last.locationAddress
        } else {
            call.locationName = venue
            call.locationAddress = venueAddress
        }
        context.insert(call)
        call.show = self
        return call
    }
}
