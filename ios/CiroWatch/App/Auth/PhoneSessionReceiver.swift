import Foundation
import WatchConnectivity

/// Receives the child's watch session from the iPhone over WatchConnectivity
/// (contracts/watch-connectivity.md §2). Tokens go straight to the Keychain.
nonisolated final class PhoneSessionReceiver: NSObject, WCSessionDelegate, @unchecked Sendable {
    enum Event: Sendable, Equatable {
        case tokensReceived
        case cleared
        case refreshHint(rev: Int)
    }

    private let tokenStore: any TokenStore
    private let onEvent: @Sendable (Event) -> Void

    init(tokenStore: any TokenStore, onEvent: @escaping @Sendable (Event) -> Void) {
        self.tokenStore = tokenStore
        self.onEvent = onEvent
        super.init()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// Asks the phone for tokens when the watch has none. If the phone app is
    /// not running the message is dropped; the watch asks again next time it opens.
    func requestTokensIfNeeded() {
        guard tokenStore.load() == nil, WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        session.sendMessage(["type": "requestTokens"], replyHandler: nil, errorHandler: nil)
    }

    // MARK: - WCSessionDelegate

    func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        guard activationState == .activated else { return }
        apply(context: session.receivedApplicationContext)
        requestTokensIfNeeded()
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(context: applicationContext)
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard message["type"] as? String == "refreshHint",
              let rev = Self.int64(message["rev"])
        else { return }
        onEvent(.refreshHint(rev: Int(rev)))
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        if session.isReachable { requestTokensIfNeeded() }
    }

    // MARK: - Payloads

    /// `{ v: 1, kind: "tokens" | "clear", …, issuedAt }`. The latest context
    /// always wins; a handoff older than the stored one is ignored.
    func apply(context: [String: Any]) {
        guard Self.int64(context["v"]) == 1, let kind = context["kind"] as? String else { return }
        let issuedAt = Self.int64(context["issuedAt"]) ?? 0
        let stored = tokenStore.load()

        switch kind {
        case "tokens":
            guard issuedAt > (stored?.issuedAt ?? 0),
                  let accessToken = context["accessToken"] as? String,
                  let refreshToken = context["refreshToken"] as? String,
                  let userId = context["userId"] as? String,
                  let base = context["apiBaseUrl"] as? String,
                  let apiBaseUrl = URL(string: base)
            else { return }
            tokenStore.save(WatchCredentials(
                accessToken: accessToken, refreshToken: refreshToken, userId: userId,
                apiBaseUrl: apiBaseUrl, issuedAt: issuedAt))
            onEvent(.tokensReceived)
        case "clear":
            guard let stored, issuedAt >= stored.issuedAt else { return }
            tokenStore.clear()
            onEvent(.cleared)
        default:
            return
        }
    }

    private static func int64(_ value: Any?) -> Int64? {
        switch value {
        case let number as NSNumber: number.int64Value
        case let string as String: Int64(string)
        default: nil
        }
    }
}
