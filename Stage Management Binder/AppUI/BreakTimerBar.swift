import SwiftUI
import SwiftData

/// The running break timer, minimized to a strip at the bottom of the screen (Decision 89). It takes no space
/// when no timer is running. It changes color, with larger text, when a break is near, due, or over, and stays that way
/// until the timer is updated, so a missed notification banner can't hide the end of a break.
struct BreakTimerBar: View {
    /// Dark background with colored text, for the calling view.
    let isDimmed: Bool
    /// Opens the full-screen timer. `nil` inside sheets and the calling view, where the bar only displays.
    let onOpen: ((Show) -> Void)?

    @Query(filter: #Predicate<Show> { $0.deletedAt == nil }, sort: \Show.createdAt, order: .reverse)
    private var shows: [Show]
    @Environment(\.scenePhase) private var scenePhase
    @State private var alertsBlocked = false

    init(isDimmed: Bool = false, onOpen: ((Show) -> Void)? = nil) {
        self.isDimmed = isDimmed
        self.onOpen = onOpen
    }

    var body: some View {
        let timed = shows.filter { $0.runningTimerReport != nil }
        if !timed.isEmpty {
            VStack(spacing: 0) {
                ForEach(timed) { show in
                    if let onOpen {
                        Button { onOpen(show) } label: { row(show) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the rehearsal timer")
                    } else {
                        row(show)
                    }
                }
            }
            // Checked again whenever the app comes back to the front, e.g. from Settings.
            .task(id: scenePhase) { alertsBlocked = await BreakAlerts.areBlocked() }
        }
    }

    private func row(_ show: Show) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            if let report = show.runningTimerReport, let reading = report.timerReading(at: timeline.date) {
                let needsAttention = reading.stage != .working && reading.stage != .onBreak
                HStack(spacing: 12) {
                    Image(systemName: report.timerPhase == .onBreak ? "cup.and.saucer.fill" : "timer")
                    Text(report.barCaption(reading)).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    if alertsBlocked {
                        Label("Alerts off", systemImage: "bell.slash.fill").font(.subheadline.bold())
                    }
                    Text(reading.clockText).monospacedDigit()
                    if onOpen != nil { Image(systemName: "chevron.up").font(.subheadline.bold()) }
                }
                .font(needsAttention ? .title2.bold() : .headline)
                .padding(.horizontal)
                // The same height in every state, so the script page doesn't shift while the Pencil is writing.
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(isDimmed ? reading.stage.color : barTextColor(reading.stage))
                .background(isDimmed || reading.stage == .working ? Color.black : reading.stage.color)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// White on black or red; black on orange or green, where white is hard to read.
    private func barTextColor(_ stage: TimerReading.Stage) -> Color {
        switch stage {
        case .working, .breakDue, .breakOver: .white
        case .warning, .onBreak: .black
        }
    }
}

extension TimerReading.Stage {
    /// Shared by the full-screen timer and the bar.
    var color: Color {
        switch self {
        case .working: .white
        case .warning: .orange
        case .breakDue, .breakOver: .red
        case .onBreak: .green
        }
    }
}

extension View {
    /// Puts the running break timer below this view. Used on sheets, which cover the main window's bar; when
    /// the on-screen keyboard is up, the bar sits just above it.
    func breakTimerBar() -> some View {
        VStack(spacing: 0) {
            self
            BreakTimerBar()
        }
    }
}
