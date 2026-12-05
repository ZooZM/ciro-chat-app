import SwiftUI

@main
struct CiroWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(appDelegate.store)
        }
    }
}
