import Foundation
import SwiftData

// Blocking dots (M3 step 1, F-003). Follows the CloudKit rules at the top of Models.swift.

/// A stage-position dot on a script page: which character is where, at which line.
/// Drawn as an overlay; the PDF is never modified.
@Model final class BlockingDot {
    /// Where the dot sits on the page. Its `lineText` is the script line the dot is tied to,
    /// re-read whenever the dot is moved.
    var location = ScriptLocation()
    /// Raw value of `StageArea` (Decision 56).
    var stageAreaRaw: String = StageArea.center.rawValue
    /// `nil` if the character was deleted; the dot stays and shows as "No character" (Decision 60).
    var character: ShowCharacter?
    var show: Show?

    init(location: ScriptLocation, stageArea: StageArea = .center) {
        self.location = location
        self.stageAreaRaw = stageArea.rawValue
    }

    var stageArea: StageArea {
        get { StageArea(rawValue: stageAreaRaw) ?? .center }
        set { stageAreaRaw = newValue.rawValue }
    }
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

    /// All dots in script order.
    var sortedBlockingDots: [BlockingDot] { (blockingDots ?? []).sorted { $0.location < $1.location } }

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
