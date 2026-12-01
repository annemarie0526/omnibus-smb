import SwiftUI
import SwiftData

@main struct ShowBinderApp: App {
    /// Opened once at launch. If the store can't open, show the error rather than crash.
    private let container = Result { try ShowStore.makeContainer() }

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
