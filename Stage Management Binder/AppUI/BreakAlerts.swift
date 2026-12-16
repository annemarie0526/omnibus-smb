import Foundation
import UserNotifications

/// Schedules the break timer's alerts as local notifications (Decision 76), so they arrive with the default
/// alert sound even if the app is in the background or the timer view is closed.
enum BreakAlerts {
    /// Replaces any pending break alerts with `alerts` (alerts already in the past are skipped).
    /// Returns `false` if notifications are turned off for the app, so the timer view can say so.
    @discardableResult
    static func schedule(_ alerts: [BreakAlert]) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Report.timerAlertIDs)
        let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard allowed else { return false }
        for alert in alerts {
            let seconds = alert.date.timeIntervalSinceNow
            guard seconds > 0 else { continue }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
        }
        return true
    }
}

/// Lets alerts show as a banner with sound while the app is open, not only when it's in the background.
/// Set as the notification center's delegate at launch.
nonisolated final class AlertPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = AlertPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
