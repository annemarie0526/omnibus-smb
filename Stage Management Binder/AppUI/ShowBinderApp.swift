import SwiftUI
import SwiftData
import UserNotifications

@main struct ShowBinderApp: App {
    /// Opened once at launch. If the store can't open, show the error rather than crash.
    private let container = Result { try ShowStore.makeContainer() }

    init() {
        // Break timer alerts also show (with sound) while the app is in front (Decision 76).
        UNUserNotificationCenter.current().delegate = AlertPresenter.shared
    }

    var body: some Scene {
        WindowGroup {
            switch container {
            case .success(let container):
                RootView().modelContainer(container)
            case .failure(let error):
                ContentUnavailableView("Can't Open Binder Data", systemImage: "exclamationmark.triangle",
                                       description: Text(error.localizedDescription))
            }
        }
    }
}
