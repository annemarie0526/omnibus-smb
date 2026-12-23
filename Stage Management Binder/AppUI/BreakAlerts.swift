import Foundation
import OSLog
import UserNotifications

/// Schedules the break timer's alerts as local notifications (Decision 76), so they arrive with the default
/// alert sound even if the app is in the background or the timer view is closed.
enum BreakAlerts {
    /// Counts calls to `schedule`, so an older call that is still waiting on the system can't add its
    /// out-of-date alerts after a newer one.
    private static var latestCall = 0

    /// Replaces any pending break alerts with `alerts` (alerts already in the past are skipped).
    /// Returns `false` if notifications are turned off for the app, so the timer view can say so.
    @discardableResult
    static func schedule(_ alerts: [BreakAlert]) async -> Bool {
        latestCall += 1
        let call = latestCall
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Report.timerAlertIDs)
        let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard allowed else { return false }
        for alert in alerts {
            guard call == latestCall else { break }
            let seconds = alert.date.timeIntervalSinceNow
            guard seconds > 0 else { continue }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
            } catch {
                log.error("Couldn't schedule \(alert.id): \(error)")
            }
        }
        return true
    }

    /// Whether alerts or their banners are turned off for this app in Settings. `false` until the person has
    /// been asked. A Focus such as Do Not Disturb can also hide banners, but the app can't see that.
    nonisolated static func areBlocked() async -> Bool {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                let asked = settings.authorizationStatus != .notDetermined
                let banners = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
                    && settings.alertStyle != .none
                continuation.resume(returning: asked && !banners)
            }
        }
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
