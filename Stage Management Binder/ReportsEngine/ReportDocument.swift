import Foundation

/// A report laid out as a list of blocks, in printed order. Built once from a `Report`, then drawn by the in-app
/// preview now and by the PDF and email renderers in step 4, so all three always match.
nonisolated struct ReportDocument: Sendable {
    enum Style: Sendable { case showTitle, subtitle, reportTitle, emphasis, body, bold, small }

    enum Block: Sendable, Hashable {
        case logo(Data)
        case text(String, Style)
        /// Vertical space between groups.
        case gap
        /// A section heading, optionally followed by a smaller note: "Today's Schedule (adjusted from Daily Call)".
        case heading(String, note: String)
        case numbered([String])
        /// Two columns: time, then what happens.
        case schedule([ScheduleItem])
    }

    var blocks: [Block] = []

    /// File and email subject name: "The Cherry Orchard Rehearsal Report 20 - 2.26.26".
    var title = ""
}

extension ReportDocument {
    /// Lays out a report. Medical notes are never read here (Decision 28).
    @MainActor init(report: Report) {
        let show = report.show
        let template = ReportTemplate.for(report.kind)
        let isPerformance = report.kind == .performance
        var b: [Block] = []

        if let logo = show?.logoData { b.append(.logo(logo)) }
        b.append(.text(show?.name ?? "", .showTitle))
        if let company = show?.company, !company.isEmpty { b.append(.text(company, .subtitle)) }
        b.append(.gap)

        b.append(.text(Self.heading(for: report), .reportTitle))
        b.append(.text(Self.longDate(report.date), .emphasis))
        let when = isPerformance
            ? [report.curtainTime, "Performance #\(report.performanceNumber)"].filter { !$0.isEmpty }.joined(separator: " ")
            : [report.startTime, report.endTime].filter { !$0.isEmpty }.joined(separator: " – ")
        if !when.isEmpty { b.append(.text(when, .emphasis)) }
        b.append(.gap)

        let venue = ([report.venueName] + report.venueAddress.components(separatedBy: .newlines)).filter { !$0.isEmpty }
        venue.forEach { b.append(.text($0, .body)) }
        if !venue.isEmpty { b.append(.gap) }

        let credits = (show?.credits ?? []).filter { !$0.name.isEmpty }
        credits.forEach { b.append(.text("\($0.title): \($0.name)", .small)) }
        if !credits.isEmpty { b.append(.gap) }

        if isPerformance {
            let personnel = report.personnel.filter { !$0.name.isEmpty }
            if !personnel.isEmpty {
                b.append(.heading("Show Personnel", note: ""))
                personnel.forEach { b.append(.text("\($0.title): \($0.name)", .body)) }
                b.append(.gap)
            }
            if !report.houseCount.isEmpty {
                b.append(.text("House Count: \(report.houseCount)", .body))
                b.append(.gap)
            }
        }

        let schedule = report.schedule.filter { !$0.time.isEmpty || !$0.text.isEmpty }
        if !schedule.isEmpty {
            b.append(.heading("Today’s Schedule", note: report.scheduleNote))
            b.append(.schedule(schedule))
            b.append(.gap)
        }

        if isPerformance {
            b.append(.heading("Performance Schedule and Timing", note: ""))
            let timing: [(String, String)] = [
                ("House Open", report.houseOpen),
                ("House Open Detained?", report.houseOpen.isEmpty ? "" : Self.orNA(report.houseOpenDetained)),
                ("Curtain Speech", report.curtainSpeech),
                ("Show Start", report.showStart),
                ("Show Detained?", report.showStart.isEmpty ? "" : Self.orNA(report.showDetained)),
                ("Show Down", report.showDown),
            ]
            for (label, value) in timing where !value.isEmpty { b.append(.text("\(label): \(value)", .body)) }
            b.append(.gap)
            for segment in report.runSegments where !segment.duration.isEmpty {
                b.append(.text("\(segment.label): \(segment.duration)", .body))
            }
            if let total = ReportTime.runtime(start: report.showStart, down: report.showDown) {
                b.append(.text("Total Runtime: \(ReportTime.format(total))", .bold))
            }
            b.append(.gap)
        }

        for section in template.sections {
            b.append(.heading(section.title, note: ""))
            let items = Self.items(report.noteText(for: section.key))
            b.append(.numbered(items.isEmpty ? [template.emptyText] : items))
        }
        b.append(.gap)

        if let next = report.nextDate {
            b.append(.heading(template.nextHeading, note: ""))
            b.append(.text(Self.longDate(next), .body))
            if !report.nextDetails.isEmpty { b.append(.text(report.nextDetails, .body)) }
            b.append(.gap)
        }

        if let contact = show?.reportContact {
            b.append(.text("Please contact \(contact.name) with any questions or concerns.", .emphasis))
            [contact.phone, contact.email].filter { !$0.isEmpty }.forEach { b.append(.text($0, .emphasis)) }
        }

        blocks = b
        title = "\(show?.name ?? "") \(report.kind.name) \(report.number) - \(Self.shortDate(report.date))"
    }

    /// "Rehearsal Report 20" / "Performance Report #2", as the owner writes them.
    @MainActor static func heading(for report: Report) -> String {
        report.kind == .performance ? "Performance Report #\(report.number)" : "Rehearsal Report \(report.number)"
    }

    /// One numbered item per non-empty line of typed notes.
    static func items(_ text: String) -> [String] {
        text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// "Thursday, February 26, 2026"
    static func longDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }

    /// "2.26.26", as in the owner's file names.
    nonisolated static func shortDate(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.month, .day, .year], from: date)
        return "\(parts.month ?? 0).\(parts.day ?? 0).\(String(format: "%02d", (parts.year ?? 0) % 100))"
    }

    private static func orNA(_ text: String) -> String { text.isEmpty ? "n/a" : text }
}
