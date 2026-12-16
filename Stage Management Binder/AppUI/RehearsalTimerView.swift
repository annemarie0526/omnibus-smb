import SwiftUI
import SwiftData

/// The rehearsal break timer (F-016, Decisions 74–77): a full-screen clock readable across the room.
/// Closing this view doesn't stop the timer; its state is saved on the rehearsal report and the alerts are
/// scheduled with the system.
struct RehearsalTimerView: View {
    let show: Show
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEnd = false
    @State private var alertsOff = false

    /// The report being timed, or `nil` before rehearsal starts.
    private var report: Report? { show.runningTimerReport }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let now = timeline.date
            let reading = report?.timerReading(at: now)
            VStack(spacing: 16) {
                header(now: now)
                Spacer()
                Text(clockText(reading))
                    .font(.system(size: 220, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.3)
                    .lineLimit(1)
                    .foregroundStyle(color(reading?.stage))
                Text(caption(reading))
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(color(reading?.stage))
                Spacer()
                if alertsOff {
                    Text("Alerts are turned off for this app, so you won't hear the break warnings. Turn on notifications for Show Management Binder in Settings.")
                        .font(.headline).foregroundStyle(.orange).multilineTextAlignment(.center)
                }
                buttons
            }
        }
        .padding()
        .background(.black)
        .preferredColorScheme(.dark)
        .confirmationDialog("End rehearsal?", isPresented: $confirmEnd) {
            Button("End Rehearsal", role: .destructive) {
                report?.endRehearsal(at: .now, in: context)
                reschedule(nil)
            }
        } message: {
            Text("This stops the timer. A break in progress is logged, and the report's end time is filled in if it's blank.")
        }
        .onAppear {
            setScreenStaysAwake(true)
            if let report { reschedule(report) }
        }
        .onDisappear { setScreenStaysAwake(false) }
    }

    // MARK: Parts

    private func header(now: Date) -> some View {
        VStack(spacing: 4) {
            Text(phaseTitle).font(.title.bold())
            if let report, let start = report.timerRehearsalStart {
                Text("Rehearsal Report #\(report.number) · started \(ReportTime.clockText(start)) · \(ReportTime.minutesText(now.timeIntervalSince(start))) total")
                    .font(.title3).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var phaseTitle: String {
        guard let report else { return "Rehearsal Timer" }
        let plan = report.breakPlan
        return report.timerPhase == .onBreak ? "On a \(plan.breakMinutes)-minute break" : "Work block: \(plan.workText)"
    }

    @ViewBuilder private var buttons: some View {
        switch report?.timerPhase {
        case nil:
            HStack(spacing: 12) {
                bigButton("Start Rehearsal", systemImage: "play.fill", tint: .green) { start() }
                bigButton("Close", systemImage: "xmark", tint: .gray) { dismiss() }.frame(maxWidth: 200)
            }
        case .working?:
            let extended = report?.timerExtended == true
            HStack(spacing: 12) {
                bigButton(extended ? "Back to \(BreakPlan.standard.workText)" : "Extend to \(BreakPlan.extended.workText)", systemImage: "clock.arrow.circlepath", tint: .indigo) {
                    report?.toggleExtended()
                    reschedule(report)
                }
                bigButton("Take Break", systemImage: "cup.and.saucer.fill", tint: .orange) {
                    report?.takeBreak(at: .now)
                    reschedule(report)
                }
            }
            secondaryButtons
        case .onBreak?:
            bigButton("We're Back", systemImage: "arrow.uturn.backward", tint: .green) {
                report?.endBreak(at: .now, in: context)
                reschedule(report)
            }
            secondaryButtons
        }
    }

    private var secondaryButtons: some View {
        HStack(spacing: 12) {
            bigButton("End Rehearsal", systemImage: "stop.fill", tint: .red) { confirmEnd = true }
            bigButton("Close", systemImage: "xmark", tint: .gray) { dismiss() }
        }
    }

    private func bigButton(_ title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage).font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 64)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
    }

    // MARK: Clock text

    /// "49:59" counting down; "+1:20" once over; "50:00" before rehearsal starts.
    private func clockText(_ reading: TimerReading?) -> String {
        guard let reading else { return ReportTime.format(BreakPlan.standard.workMinutes * 60) }
        if reading.remaining > 0 { return ReportTime.format(Int(reading.remaining.rounded(.up))) }
        return "+" + ReportTime.format(Int(-reading.remaining))
    }

    private func caption(_ reading: TimerReading?) -> String {
        guard let reading, let report else {
            let plan = BreakPlan.standard
            return "\(plan.workMinutes) minutes of work, then a \(plan.breakMinutes)-minute break"
        }
        let plan = report.breakPlan
        let at = ReportTime.clockText(reading.target)
        switch reading.stage {
        case .working: return "until the \(plan.breakMinutes)-minute break at \(at)"
        case .warning: return "Break in \(BreakPlan.warningMinutes) minutes: let the director know"
        case .breakDue: return "The \(plan.breakMinutes)-minute break is due"
        case .onBreak: return "Back at \(at)"
        case .breakOver: return "Break is over: tap We're Back when the company is back"
        }
    }

    private func color(_ stage: TimerReading.Stage?) -> Color {
        switch stage {
        case nil: .gray
        case .working?: .white
        case .warning?: .orange
        case .breakDue?, .breakOver?: .red
        case .onBreak?: .green
        }
    }

    // MARK: Actions

    private func start() {
        let report = show.timerReport(now: .now, in: context)
        report.startRehearsal(at: .now)
        reschedule(report)
    }

    /// Replaces the scheduled alerts with the ones the timer needs now (none once it's stopped).
    private func reschedule(_ report: Report?) {
        let alerts = report?.timerAlerts(at: .now) ?? []
        Task { alertsOff = !(await BreakAlerts.schedule(alerts)) }
    }

    private func setScreenStaysAwake(_ awake: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = awake
        #endif
    }
}
