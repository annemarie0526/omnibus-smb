import Foundation
import SwiftData

// Rehearsal and performance reports (M2 step 3, brief F-007, F-008). Follows the CloudKit schema rules in Models.swift.
// Layout and section lists come from the owner's own reports (Decision 31); see ReportsEngine/ReportTemplate.swift.
// Times are stored as typed ("3:04 pm", "~5:15 pm"), matching how the owner writes them; ReportsEngine reads them
// to calculate the total runtime.

/// One report. Rehearsal and performance reports share most fields, so they are one model with a kind
/// (Decision 41); performance-only fields are simply empty on rehearsal reports.
@Model final class Report {
    /// Raw value of `ReportKind`.
    var kindRaw: String = ReportKind.rehearsal.rawValue
    var number: Int = 1
    /// The day of the rehearsal or performance (time of day ignored).
    var date: Date = Date.now
    var venueName: String = ""
    var venueAddress: String = ""
    /// Heading note after "Today's Schedule", e.g. "adjusted from Daily Call".
    var scheduleNote: String = ""
    var schedule: [ScheduleItem] = []

    // Rehearsal only
    var startTime: String = ""
    var endTime: String = ""

    // Rehearsal timer (F-016, Decision 74; see BreakTimer.swift). Stored here so a running timer survives
    // closing the timer view or quitting the app. `timerPhaseRaw` is "" when no timer is running.
    var timerPhaseRaw: String = ""
    var timerRehearsalStart: Date?
    var timerWorkStart: Date?
    var timerBreakStart: Date?
    /// The current work block is the 1:10 block with a 10-minute break.
    var timerExtended: Bool = false

    // Performance only
    var performanceNumber: Int = 1
    var curtainTime: String = ""
    var personnel: [TitledName] = []
    var houseCount: String = ""
    var houseOpen: String = ""
    var houseOpenDetained: String = ""
    var curtainSpeech: String = ""
    var showStart: String = ""
    var showDetained: String = ""
    var showDown: String = ""
    var runSegments: [RunSegment] = []

    var nextDate: Date?
    /// The line under the next date, e.g. "2:00 pm – 5:30 pm" or "3:00 pm MATINEE PERFORMANCE #4".
    var nextDetails: String = ""
    var show: Show?

    @Relationship(deleteRule: .cascade, inverse: \DepartmentNote.report) var notes: [DepartmentNote]? = []

    var kind: ReportKind {
        get { ReportKind(rawValue: kindRaw) ?? .rehearsal }
        set { kindRaw = newValue.rawValue }
    }

    init(kind: ReportKind, number: Int) {
        self.kindRaw = kind.rawValue
        self.number = number
    }

    /// The typed text for one report section (empty if nothing was entered).
    func noteText(for key: String) -> String {
        notes?.first { $0.sectionKey == key }?.text ?? ""
    }

    /// Sets a section's text, creating its record on first use.
    func setNoteText(_ text: String, for key: String, in context: ModelContext) {
        if let note = notes?.first(where: { $0.sectionKey == key }) {
            note.text = text
        } else {
            let note = DepartmentNote(sectionKey: key, text: text)
            context.insert(note)
            note.report = self
        }
    }
}

nonisolated enum ReportKind: String, CaseIterable, Identifiable, Sendable {
    case rehearsal, performance

    var id: Self { self }
    var name: String { self == .rehearsal ? "Rehearsal Report" : "Performance Report" }
}

/// The notes for one report section, e.g. Props. Each line becomes a numbered item.
/// Independent per report; never carried forward (F-007).
@Model final class DepartmentNote {
    /// Stable key from `ReportTemplate`, so section titles can be reworded without losing notes.
    var sectionKey: String = ""
    var text: String = ""
    var report: Report?

    init(sectionKey: String, text: String) {
        self.sectionKey = sectionKey
        self.text = text
    }
}

/// "Director: Mark Cuddy" — creative team credits and show personnel.
nonisolated struct TitledName: Codable, Hashable, Sendable {
    var title = ""
    var name = ""
}

/// One line of a schedule: "6:00 pm  Notes".
nonisolated struct ScheduleItem: Codable, Hashable, Sendable {
    var time = ""
    var text = ""
}

/// One timed part of a performance: "Act 1" / "34:11".
nonisolated struct RunSegment: Codable, Hashable, Sendable {
    var label = ""
    /// Typed as minutes:seconds (or hours:minutes:seconds).
    var duration = ""
}

extension Show {
    func reports(_ kind: ReportKind) -> [Report] {
        (reports ?? []).filter { $0.kind == kind }.sorted { ($0.date, $0.number) > ($1.date, $1.number) }
    }

    /// Starts the next report of a kind. Numbers continue from the highest so far. The venue (and, for
    /// performances, the personnel) are copied from the latest report of the same kind so only changes need
    /// typing. Notes, schedule, and timing always start empty.
    @discardableResult
    func newReport(_ kind: ReportKind, on date: Date = .now, in context: ModelContext) -> Report {
        let previous = reports(kind)
        let report = Report(kind: kind, number: (previous.map(\.number).max() ?? 0) + 1)
        report.date = date
        if let last = previous.first {
            report.venueName = last.venueName
            report.venueAddress = last.venueAddress
            report.personnel = last.personnel
        } else {
            report.venueName = venue
            report.venueAddress = venueAddress
        }
        if kind == .performance {
            report.performanceNumber = (previous.map(\.performanceNumber).max() ?? 0) + 1
            report.runSegments = runSegmentLabels.map { RunSegment(label: $0) }
        }
        context.insert(report)
        report.show = self
        return report
    }
}
