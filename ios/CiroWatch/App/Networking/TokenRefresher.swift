import Foundation

nonisolated struct RefreshedTokens: Decodable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
}

nonisolated enum RefreshTransportError: Error, Equatable, Sendable {
    /// 401 with one of `TokenRefresher.revocationMessages`.
    case revoked
    /// Anything else: offline, 5xx, unexpected body.
    case transient
}

nonisolated protocol RefreshTransport: Sendable {
    func refresh(baseURL: URL, refreshToken: String) async throws -> RefreshedTokens
}

nonisolated enum TokenRefreshError: Error, Equatable, Sendable {
    /// No tokens in the Keychain.
    case notSignedIn
    /// The server revoked the session. The Keychain has been cleared.
    case revoked
    /// Retries ran out (offline or server trouble). Tokens are kept.
    case unavailable
}

/// Mirrors the phone's `TokenRefreshService` (constitution IV-C): one refresh in
/// flight at a time, only the two revocation messages sign the watch out, and
/// any other failure retries with exponential backoff from 2 s up to 60 s.
actor TokenRefresher {
    static let revocationMessages: Set<String> = [
        "Refresh token revoked",
        "Invalid or expired refresh token",
    ]

    typealias Sleeper = @Sendable (Duration) async throws -> Void

    private let store: any TokenStore
    private let transport: any RefreshTransport
    private let sleep: Sleeper
    private let maxAttempts: Int
    private var inFlight: Task<String, Error>?

    init(
        store: any TokenStore,
        transport: any RefreshTransport,
        maxAttempts: Int = 6,
        sleep: @escaping Sleeper = { try await Task.sleep(for: $0) }
    ) {
        self.store = store
        self.transport = transport
        self.maxAttempts = max(1, maxAttempts)
        self.sleep = sleep
    }

    /// Returns a fresh access token. Concurrent callers share one refresh.
    func refresh() async throws -> String {
        if let inFlight {
            return try await inFlight.value
        }
        let task = Task { try await self.performRefresh() }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    private func performRefresh() async throws -> String {
        var delay: Duration = .seconds(2)
        var attempt = 0
        while true {
            guard let credentials = store.load() else { throw TokenRefreshError.notSignedIn }
            attempt += 1
            do {
                let tokens = try await transport.refresh(
                    baseURL: credentials.apiBaseUrl, refreshToken: credentials.refreshToken)
                if let newer = handoffSince(credentials) { return newer.accessToken }
                store.updateTokens(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken)
                return tokens.accessToken
            } catch RefreshTransportError.revoked {
                // A newer handoff from the phone may have landed meanwhile; keep it.
                if let newer = handoffSince(credentials) { return newer.accessToken }
                store.clear()
                throw TokenRefreshError.revoked
            } catch {
                if attempt >= maxAttempts || Task.isCancelled {
                    throw TokenRefreshError.unavailable
                }
                try await sleep(delay)
                delay = min(delay * 2, .seconds(60))
            }
        }
    }

    private func handoffSince(_ credentials: WatchCredentials) -> WatchCredentials? {
        guard let current = store.load(), current.refreshToken != credentials.refreshToken else {
            return nil
        }
        return current
    }
}
