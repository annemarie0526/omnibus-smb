import Foundation

/// The sections of each report type, in printed order, copied from the owner's own reports (Decision 31):
/// Cherry Orchard Rehearsal Report 20 and Performance Report 2. The order is fixed (brief §8).
///
/// This is data, not layout code (brief §10): rewording a title only changes `title`. Never change a `key`,
/// because saved notes are filed under it; to retire a section, remove it and its old notes stop printing.
nonisolated struct ReportTemplate: Sendable {
    struct Section: Sendable, Hashable {
        let key: String
        let title: String
    }

    let sections: [Section]
    /// Printed under a section with no notes.
    let emptyText: String
    /// Heading before the next date at the end of the report.
    let nextHeading: String

    static func `for`(_ kind: ReportKind) -> ReportTemplate { kind == .rehearsal ? rehearsal : performance }

    static let rehearsal = ReportTemplate(sections: [
        Section(key: "announcements", title: "General Announcements"),
        Section(key: "lateness", title: "Lateness/In and Out/Breaks"),
        Section(key: "illness", title: "Illness/Injury"),
        Section(key: "rehearsal", title: "Rehearsal Notes"),
        Section(key: "scenery", title: "Scenery (Construction & Paints) & Stage Operations"),
        Section(key: "props", title: "Props"),
        Section(key: "costumes", title: "Costumes/Wardrobe"),
        Section(key: "wham", title: "Wigs, Hair & Makeup"),
        Section(key: "lighting", title: "Lighting/Electrics"),
        Section(key: "sound", title: "Sound & Music"),
        Section(key: "productionManagement", title: "Production Management & Facilities"),
        Section(key: "management", title: "Artistic/Production/General Management/Company Management"),
        Section(key: "literary", title: "Translation/Literary/Education"),
        Section(key: "misc", title: "Miscellaneous"),
    ], emptyText: "Nothing today, thanks!", nextHeading: "Next Rehearsal:")

    static let performance = ReportTemplate(sections: [
        Section(key: "announcements", title: "General Announcements"),
        Section(key: "lateness", title: "Lateness/In and Out/Breaks"),
        Section(key: "illness", title: "Illness/Injury"),
        Section(key: "performance", title: "Performance Notes"),
        Section(key: "departments", title: "Production Department Notes"),
        Section(key: "facilities", title: "Facilities"),
        Section(key: "management", title: "Artistic / Producing / General Management / Company Management"),
        Section(key: "literary", title: "Playwright / Literary / Education"),
        Section(key: "frontOfHouse", title: "Front of House"),
        Section(key: "misc", title: "Miscellaneous"),
    ], emptyText: "Nothing today, thank you!", nextHeading: "Next Performance")
}
