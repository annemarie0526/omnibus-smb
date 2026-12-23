import Foundation
import SwiftData

// The rehearsal break timer (F-016, Decisions 74–77). The timer's state lives on the day's rehearsal report,
// so it survives the app being closed; alerts are scheduled with the system by AppUI/BreakAlerts.swift.
//
// A work block is 50 minutes with a 5-minute break, or (extended) 1:10 with a 10-minute break. The SM is
// warned 5 minutes before the break is due. Each break is written as a line in the report's
// "Lateness/In and Out/Breaks" section when the company is back.

/// The two Equity break patterns (Decisions 74 and 78).
nonisolated enum BreakPlan: Sendable {
    case standard, extended

    var workMinutes: Int { self == .standard ? 50 : 70 }
    var breakMinutes: Int { self == .standard ? 5 : 10 }
    /// "1:10" or "50 min", as shown on the Extend button and in alerts.
    var workText: String { ReportTime.minutesText(TimeInterval(workMinutes * 60)) }
    /// How long before the break is due the SM is warned.
    static let warningMinutes = 5
}

/// What the timer is doing. Raw values are persisted — never change them.
nonisolated enum TimerPhase: String, Sendable {
    case working, onBreak
}

/// What the big clock shows at a moment.
nonisolated struct TimerReading: Equatable, Sendable {
    enum Stage: Sendable { case working, warning, breakDue, onBreak, breakOver }

    let stage: Stage
    /// Time left until the break (working) or until the end of the break (on break); negative once over.
    let remaining: TimeInterval
    /// When the break is due, or when the break ends.
    let target: Date

    /// "49:59" counting down; "+1:20" once over.
    var clockText: String {
        remaining > 0 ? ReportTime.format(Int(remaining.rounded(.up))) : "+" + ReportTime.format(Int(-remaining))
    }
}

/// One scheduled system alert.
nonisolated struct BreakAlert: Equatable, Sendable {
    let id: String
    let date: Date
    let title: String
    let body: String
}

extension Report {
    /// The report section break lines are written to.
    static let breakSectionKey = "lateness"

    var timerPhase: TimerPhase? {
        get { TimerPhase(rawValue: timerPhaseRaw) }
        set { timerPhaseRaw = newValue?.rawValue ?? "" }
    }

    var breakPlan: BreakPlan { timerExtended ? .extended : .standard }

    // MARK: Actions

    /// Starts timing rehearsal, and fills in the report's start time if it's blank.
    func startRehearsal(at now: Date) {
        timerPhase = .working
        timerRehearsalStart = now
        timerWorkStart = now
        timerBreakStart = nil
        timerExtended = false
        if startTime.trimmingCharacters(in: .whitespaces).isEmpty { startTime = ReportTime.clockText(now) }
    }

    /// Switches the current work block between 50 minutes and 1:10. Only before the break starts.
    func toggleExtended() {
        guard timerPhase == .working else { return }
        timerExtended.toggle()
    }

    func takeBreak(at now: Date) {
        guard timerPhase == .working else { return }
        timerPhase = .onBreak
        timerBreakStart = now
    }

    /// Logs the break to the report and starts the next 50-minute block.
    func endBreak(at now: Date, in context: ModelContext) {
        guard timerPhase == .onBreak else { return }
        logBreak(endingAt: now, in: context)
        timerPhase = .working
        timerWorkStart = now
        timerBreakStart = nil
        timerExtended = false
    }

    /// Stops the timer (logging a break in progress) and fills in the report's end time if it's blank.
    func endRehearsal(at now: Date, in context: ModelContext) {
        if timerPhase == .onBreak { logBreak(endingAt: now, in: context) }
        timerPhase = nil
        timerRehearsalStart = nil
        timerWorkStart = nil
        timerBreakStart = nil
        timerExtended = false
        if endTime.trimmingCharacters(in: .whitespaces).isEmpty { endTime = ReportTime.clockText(now) }
    }

    /// "5-minute break 3:50–3:56 pm (after 50 min of work; 1:50 total)" (Decision 75).
    func breakLine(endingAt end: Date) -> String? {
        guard let rehearsalStart = timerRehearsalStart, let workStart = timerWorkStart, let breakStart = timerBreakStart
        else { return nil }
        let work = ReportTime.minutesText(breakStart.timeIntervalSince(workStart))
        let total = ReportTime.minutesText(breakStart.timeIntervalSince(rehearsalStart))
        return "\(breakPlan.breakMinutes)-minute break \(ReportTime.clockRange(breakStart, end)) (after \(work) of work; \(total) total)"
    }

    private func logBreak(endingAt end: Date, in context: ModelContext) {
        guard let line = breakLine(endingAt: end) else { return }
        appendNoteLine(line, for: Self.breakSectionKey, in: context)
    }

    /// Adds a line under anything already typed in a section (each line prints as a numbered item).
    func appendNoteLine(_ line: String, for key: String, in context: ModelContext) {
        let text = noteText(for: key).trimmingCharacters(in: .newlines)
        setNoteText(text.isEmpty ? line : text + "\n" + line, for: key, in: context)
    }

    // MARK: Reading the clock

    func timerReading(at now: Date) -> TimerReading? {
        switch timerPhase {
        case .working:
            guard let workStart = timerWorkStart else { return nil }
            let due = workStart.addingTimeInterval(TimeInterval(breakPlan.workMinutes * 60))
            let remaining = due.timeIntervalSince(now)
            let stage: TimerReading.Stage = remaining <= 0 ? .breakDue
                : remaining <= TimeInterval(BreakPlan.warningMinutes * 60) ? .warning : .working
            return TimerReading(stage: stage, remaining: remaining, target: due)
        case .onBreak:
            guard let breakStart = timerBreakStart else { return nil }
            let end = breakStart.addingTimeInterval(TimeInterval(breakPlan.breakMinutes * 60))
            let remaining = end.timeIntervalSince(now)
            return TimerReading(stage: remaining <= 0 ? .breakOver : .onBreak, remaining: remaining, target: end)
        case nil:
            return nil
        }
    }

    /// The short text in the minimized timer bar (Decision 83), shown next to the clock.
    func barCaption(_ reading: TimerReading) -> String {
        let minutes = breakPlan.breakMinutes
        return switch reading.stage {
        case .working: "\(minutes)-minute break at \(ReportTime.clockText(reading.target))"
        case .warning: "Break soon: let the director know"
        case .breakDue: "The \(minutes)-minute break is due"
        case .onBreak: "On break, back at \(ReportTime.clockText(reading.target))"
        case .breakOver: "Break is over"
        }
    }

    /// The system alerts the current state needs (Decision 76). Past ones are dropped by the scheduler.
    func timerAlerts(at now: Date) -> [BreakAlert] {
        guard let reading = timerReading(at: now) else { return [] }
        let plan = breakPlan
        switch timerPhase {
        case .working:
            let due = reading.target
            return [
                BreakAlert(id: "breakTimer.warning", date: due.addingTimeInterval(-TimeInterval(BreakPlan.warningMinutes * 60)),
                           title: "Break in \(BreakPlan.warningMinutes) minutes",
                           body: "Let the director know: \(plan.breakMinutes)-minute break due at \(ReportTime.clockText(due))."),
                BreakAlert(id: "breakTimer.due", date: due,
                           title: "Break time",
                           body: "\(plan.workText) of work: the \(plan.breakMinutes)-minute break is due now."),
            ]
        case .onBreak:
            return [BreakAlert(id: "breakTimer.breakOver", date: reading.target,
                               title: "Break is over",
                               body: "The \(plan.breakMinutes)-minute break is up. Tap We're Back when the company is back.")]
        case nil:
            return []
        }
    }

    /// Every alert identifier, so all of them can be cancelled.
    static let timerAlertIDs = ["breakTimer.warning", "breakTimer.due", "breakTimer.breakOver"]
}

extension Show {
    /// The rehearsal report with a running timer, if any.
    var runningTimerReport: Report? { reports(.rehearsal).first { $0.timerPhase != nil } }

    /// The report the timer writes to (Decision 77): the one already timing, else today's newest rehearsal
    /// report, else a new one for today.
    func timerReport(now: Date, calendar: Calendar = .current, in context: ModelContext) -> Report {
        if let running = runningTimerReport { return running }
        if let today = reports(.rehearsal).first(where: { calendar.isDate($0.date, inSameDayAs: now) }) { return today }
        return newReport(.rehearsal, on: now, in: context)
    }
}
