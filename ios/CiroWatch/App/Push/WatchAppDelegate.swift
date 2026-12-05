import Foundation
import WatchKit

/// Composition root and push handling (research R9). Watch pushes are
/// background-only (`content-available: 1`, `{ type, childId, rev }`); visible
/// alerts reach the watch by mirroring from the iPhone.
@MainActor
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    let store: AllowanceStore
    private let tokenStore: any TokenStore
    private let service: any AllowanceService
    private let sessionReceiver: PhoneSessionReceiver

    override init() {
        let tokenStore = KeychainTokenStore()
        let refresher = TokenRefresher(store: tokenStore, transport: URLSessionRefreshTransport())
        let client = APIClient(tokenStore: tokenStore, refresher: refresher)
        let service = APIAllowanceService(client: client)
        let store = AllowanceStore(service: service, tokenStore: tokenStore)

        self.tokenStore = tokenStore
        self.service = service
        self.store = store
        sessionReceiver = PhoneSessionReceiver(tokenStore: tokenStore) { event in
            Task { @MainActor in store.handle(event) }
        }
        super.init()

        let receiver = sessionReceiver
        store.onRequestTokens = { receiver.requestTokensIfNeeded() }
        store.onSignedIn = { [weak self] in self?.registerForPush() }
    }

    func applicationDidFinishLaunching() {
        sessionReceiver.activate()
        if tokenStore.load() != nil { registerForPush() }
    }

    /// Called whenever new tokens arrive too: creating a watch session deletes
    /// the user's previous `apns-watch` rows on the server, so the token is
    /// posted again for the new session.
    private func registerForPush() {
        WKApplication.shared().registerForRemoteNotifications()
    }

    func didRegisterForRemoteNotifications(withDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        let locale = Self.pushLocale
        Task {
            do {
                try await service.registerPushToken(token, locale: locale)
                store.isPushRegistered = true
            } catch {
                store.isPushRegistered = false
            }
        }
    }

    func didFailToRegisterForRemoteNotificationsWithError(_ error: Error) {
        store.isPushRegistered = false
    }

    func didReceiveRemoteNotification(_ userInfo: [AnyHashable: Any]) async -> WKBackgroundFetchResult {
        let rev = (userInfo["rev"] as? String).flatMap(Int.init) ?? (userInfo["rev"] as? Int)
        // `refresh` reloads the complication itself, and only when the summary changed.
        let changed = await store.refreshIfNewer(rev: rev)
        return changed ? .newData : .noData
    }

    private static var pushLocale: String {
        let language = Locale.preferredLanguages.first ?? Locale.current.identifier
        return language.hasPrefix("ar") ? "ar" : "en"
    }
}
