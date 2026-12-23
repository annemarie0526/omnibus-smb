import Foundation
import SwiftData

// Blocking dots (M3 step 1, F-003). Follows the CloudKit rules at the top of Models.swift.

/// A stage-position dot on a script page: which character is where, at which line.
/// Drawn as an overlay; the PDF is never modified. The dot marks the spot; the written blocking sits in the
/// page's left margin with a line to the dot (Decision 85).
@Model final class BlockingDot {
    /// Where the dot sits on the page. Its `lineText` is the script line the dot is tied to,
    /// re-read whenever the dot is moved.
    var location = ScriptLocation()
    /// How far down the page (0–1) the margin note was left; `nil` = level with the dot.
    var noteY: Double?
    /// Raw value of `StageArea` (Decision 56); "" for none. Optional since Decision 71.
    var stageAreaRaw: String = ""
    /// `nil` if the character was deleted; the dot stays and shows as "No character" (Decision 60).
    var character: ShowCharacter?
    var show: Show?

    // Optional movement details (Decision 71). Any combination can be set; places are typed freely.
    var enters: Bool = false
    var entersFrom: String = ""
    var exits: Bool = false
    var exitsTo: String = ""
    var crosses: Bool = false
    var crossesTo: String = ""
    /// Raw value of `Posture`; "" for none.
    var postureRaw: String = ""

    init(location: ScriptLocation, stageArea: StageArea? = nil) {
        self.location = location
        self.stageAreaRaw = stageArea?.rawValue ?? ""
    }

    /// Where the margin note wants to sit (0–1 down the page), before notes are spaced apart.
    var preferredNoteY: Double { noteY ?? location.y }

    /// Moves the dot. The margin note stays at the height it already had, unless the dot passed another one: then
    /// the action happens in a different order, so the note moves level with its dot (Decision 87).
    func moveDot(to newLocation: ScriptLocation) {
        let page = location.pageIndex
        let before = show?.blockingDots(onPage: page)
        noteY = preferredNoteY
        location = newLocation
        if show?.blockingDots(onPage: page) != before { noteY = nil }
    }

    var stageArea: StageArea? {
        get { StageArea(rawValue: stageAreaRaw) }
        set { stageAreaRaw = newValue?.rawValue ?? "" }
    }

    var posture: Posture? {
        get { Posture(rawValue: postureRaw) }
        set { postureRaw = newValue?.rawValue ?? "" }
    }

    /// What's set, in the order it happens. `short` gives SM shorthand for the page
    /// ("ENT SL door · DSL · X DC · SIT"); otherwise full words for lists ("Enters from SL door · …").
    func details(short: Bool) -> [String] {
        /// "Exits to UR" with a place, just "Exits" without one ("to"/"from" only appear before a place).
        func with(_ verb: String, _ word: String, _ place: String) -> String {
            let place = place.trimmingCharacters(in: .whitespaces)
            if place.isEmpty { return verb }
            return short ? "\(verb) \(place)" : "\(verb) \(word) \(place)"
        }
        var parts: [String] = []
        if enters { parts.append(with(short ? "ENT" : "Enters", "from", entersFrom)) }
        if let stageArea { parts.append(short ? stageArea.rawValue : stageArea.name) }
        if crosses { parts.append(with(short ? "X" : "Crosses", "to", crossesTo)) }
        if let posture { parts.append(short ? posture.shorthand : posture.name) }
        if exits { parts.append(with(short ? "EXIT" : "Exits", "to", exitsTo)) }
        return parts
    }

    /// "Harpagon · ENT SL door · X DSL · SIT", as written in the margin (Decisions 71, 85).
    var pageLabel: String {
        ([character?.name ?? "No character"] + details(short: true)).joined(separator: " · ")
    }
}

/// The order blocking happens in.
nonisolated enum BlockingOrder {
    /// Two dots on the same script line can be this far apart in height (0–1 of the page), because a dot counts as
    /// on a line when it's within `PageGeometry.lineSearchTolerance` above or below it.
    static let sameLine = 0.03

    /// Positions in `locations`, earliest action first: by page, then line, then left to right along a line. On the
    /// same line the dots' small height differences are ignored, so the word each one sits on decides.
    static func sorted(_ locations: [ScriptLocation]) -> [Int] {
        let lineY = locations.map { a in
            guard let line = a.lineText else { return a.y }
            return locations.filter { $0.pageIndex == a.pageIndex && $0.lineText == line && abs($0.y - a.y) <= sameLine }
                .map(\.y).min() ?? a.y
        }
        return locations.indices.sorted {
            (locations[$0].pageIndex, lineY[$0], locations[$0].x, $0) < (locations[$1].pageIndex, lineY[$1], locations[$1].x, $1)
        }
    }
}

/// Spaces the blocking notes in a page's left margin so they never cover each other.
nonisolated enum BlockingMargin {
    static let gap: Double = 4

    /// Takes each note's preferred center and its height, in the order the actions happen, and returns the centers
    /// to draw at. Notes always run down the margin in that order (Decision 87): one that would overlap or sit above the previous note is pushed down, and notes that
    /// would run off the bottom are pushed back up. (Only a margin too full to hold every note can overlap.)
    static func stack(centers: [Double], heights: [Double], pageHeight: Double) -> [Double] {
        var tops = centers
        var free = 0.0
        for i in centers.indices {
            tops[i] = max(centers[i] - heights[i] / 2, free)
            free = tops[i] + heights[i] + gap
        }
        var limit = pageHeight
        for i in centers.indices.reversed() {
            tops[i] = max(min(tops[i], limit - heights[i]), 0)
            limit = tops[i] - gap
        }
        return centers.indices.map { tops[$0] + heights[$0] / 2 }
    }
}

/// Sitting down or standing up. Raw values are persisted — never change them.
nonisolated enum Posture: String, CaseIterable, Identifiable, Sendable {
    case sits, stands

    var id: Self { self }
    var name: String { self == .sits ? "Sits" : "Stands" }
    var shorthand: String { self == .sits ? "SIT" : "STAND" }
}

/// The nine stage areas (Decision 56). Left and right are the actor's, facing the audience.
/// Raw values are persisted — never change them.
nonisolated enum StageArea: String, CaseIterable, Identifiable, Sendable {
    case downLeft = "DSL", downCenter = "DC", downRight = "DSR"
    case centerLeft = "CSL", center = "CS", centerRight = "CSR"
    case upLeft = "USL", upCenter = "UC", upRight = "USR"

    var id: Self { self }

    var name: String {
        switch self {
        case .downLeft: "Downstage Left"
        case .downCenter: "Downstage Center"
        case .downRight: "Downstage Right"
        case .centerLeft: "Center Stage Left"
        case .center: "Center Stage"
        case .centerRight: "Center Stage Right"
        case .upLeft: "Upstage Left"
        case .upCenter: "Upstage Center"
        case .upRight: "Upstage Right"
        }
    }

    /// Rows as seen from the house (audience at the bottom), so stage right is on the left.
    static let groundPlan: [[StageArea]] = [[.upRight, .upCenter, .upLeft],
                                            [.centerRight, .center, .centerLeft],
                                            [.downRight, .downCenter, .downLeft]]
}

/// The blocking-dot palette: 8 colors max, readable on the white page (brief §8).
/// Raw values are persisted on `ShowCharacter.colorRaw` — never change them.
nonisolated enum BlockingColor: String, CaseIterable, Identifiable, Sendable {
    case red, orange, green, teal, blue, indigo, purple, pink

    var id: Self { self }
    var name: String { rawValue.capitalized }
}

extension ShowCharacter {
    /// `nil` until a color is assigned (characters made before M3 have none).
    var blockingColor: BlockingColor? {
        get { BlockingColor(rawValue: colorRaw) }
        set { colorRaw = newValue?.rawValue ?? "" }
    }

    /// Gives the character the show's least-used color if it doesn't have one yet.
    func ensureBlockingColor() {
        if blockingColor == nil { blockingColor = show?.nextBlockingColor ?? .red }
    }
}

extension Show {
    /// The color used by the fewest characters, earliest in the palette on a tie. Repeats once
    /// a show has more than 8 characters; dots also carry the character's name.
    var nextBlockingColor: BlockingColor {
        let used = (characters ?? []).compactMap(\.blockingColor)
        return BlockingColor.allCases.min { a, b in
            used.count { $0 == a } < used.count { $0 == b }
        } ?? .red
    }

    /// Places to suggest while typing where someone enters from, exits to, or crosses to: every place already
    /// used in this show, plus the nine stage areas.
    var blockingPlaces: [String] {
        let typed = (blockingDots ?? []).flatMap { [$0.entersFrom, $0.exitsTo, $0.crossesTo] }
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let unique = Set(typed).subtracting(StageArea.allCases.map(\.rawValue))
        return unique.sorted { $0.localizedStandardCompare($1) == .orderedAscending } + StageArea.allCases.map(\.rawValue)
    }

    /// All dots in the order the actions happen.
    var sortedBlockingDots: [BlockingDot] {
        let dots = blockingDots ?? []
        return BlockingOrder.sorted(dots.map(\.location)).map { dots[$0] }
    }

    func blockingDots(onPage index: Int) -> [BlockingDot] {
        sortedBlockingDots.filter { $0.location.pageIndex == index }
    }

    /// Adds a dot at a location. The caller opens the editor to choose the character.
    func addBlockingDot(at location: ScriptLocation, in context: ModelContext) -> BlockingDot {
        let dot = BlockingDot(location: location)
        context.insert(dot)
        dot.show = self
        return dot
    }
}
