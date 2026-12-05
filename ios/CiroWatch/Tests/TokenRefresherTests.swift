import XCTest
@testable import CiroWatch_Watch_App

nonisolated final class TokenRefresherTests: XCTestCase {
    private let credentials = WatchCredentials(
        accessToken: "access-0", refreshToken: "refresh-0", userId: "child-1",
        apiBaseUrl: URL(string: "https://api.example.test")!, issuedAt: 1_700_000_000_000)

    func testConcurrentCallersShareOneRefresh() async throws {
        let store = InMemoryTokenStore(credentials)
        let transport = ScriptedTransport([.success(.init(accessToken: "access-1", refreshToken: "refresh-1"))],
                                          delay: .milliseconds(50))
        let refresher = TokenRefresher(store: store, transport: transport, sleep: { _ in })

        async let first = refresher.refresh()
        async let second = refresher.refresh()
        async let third = refresher.refresh()
        let tokens = try await [first, second, third]

        XCTAssertEqual(tokens, ["access-1", "access-1", "access-1"])
        let calls = await transport.calls
        XCTAssertEqual(calls, ["refresh-0"])
        XCTAssertEqual(store.load()?.refreshToken, "refresh-1")
        XCTAssertEqual(store.load()?.accessToken, "access-1")
    }

    func testRevocationClearsKeychainAndSignalsSignedOut() async {
        let store = InMemoryTokenStore(credentials)
        let transport = ScriptedTransport([.failure(.revoked)])
        let refresher = TokenRefresher(store: store, transport: transport, sleep: { _ in })

        do {
            _ = try await refresher.refresh()
            XCTFail("expected revocation")
        } catch {
            XCTAssertEqual(error as? TokenRefreshError, .revoked)
        }
        XCTAssertNil(store.load())
    }

    func testTransientErrorsRetryWithBackoffThenSucceed() async throws {
        let store = InMemoryTokenStore(credentials)
        let transport = ScriptedTransport([
            .failure(.transient),
            .failure(.transient),
            .success(.init(accessToken: "access-1", refreshToken: "refresh-1")),
        ])
        let sleeps = SleepRecorder()
        let refresher = TokenRefresher(store: store, transport: transport, sleep: { await sleeps.record($0) })

        let token = try await refresher.refresh()

        XCTAssertEqual(token, "access-1")
        let durations = await sleeps.durations
        XCTAssertEqual(durations, [.seconds(2), .seconds(4)])
        XCTAssertNotNil(store.load(), "transient failures must never clear the Keychain")
    }

    func testBackoffIsCappedAtSixtySecondsAndKeepsTokensWhenRetriesRunOut() async {
        let store = InMemoryTokenStore(credentials)
        let transport = ScriptedTransport(Array(repeating: .failure(.transient), count: 8))
        let sleeps = SleepRecorder()
        let refresher = TokenRefresher(
            store: store, transport: transport, maxAttempts: 8, sleep: { await sleeps.record($0) })

        do {
            _ = try await refresher.refresh()
            XCTFail("expected unavailable")
        } catch {
            XCTAssertEqual(error as? TokenRefreshError, .unavailable)
        }
        let durations = await sleeps.durations
        XCTAssertEqual(durations, [2, 4, 8, 16, 32, 60, 60].map { Duration.seconds($0) })
        XCTAssertEqual(store.load(), credentials)
    }

    func testRevocationDoesNotWipeNewerHandoff() async throws {
        let store = InMemoryTokenStore(credentials)
        let newer = WatchCredentials(
            accessToken: "access-new", refreshToken: "refresh-new", userId: credentials.userId,
            apiBaseUrl: credentials.apiBaseUrl, issuedAt: credentials.issuedAt + 1)
        let transport = ScriptedTransport([.failure(.revoked)], beforeReply: { store.save(newer) })
        let refresher = TokenRefresher(store: store, transport: transport, sleep: { _ in })

        let token = try await refresher.refresh()

        XCTAssertEqual(token, "access-new")
        XCTAssertEqual(store.load(), newer)
    }

    func testNotSignedInWithoutTokens() async {
        let refresher = TokenRefresher(
            store: InMemoryTokenStore(), transport: ScriptedTransport([]), sleep: { _ in })
        do {
            _ = try await refresher.refresh()
            XCTFail("expected notSignedIn")
        } catch {
            XCTAssertEqual(error as? TokenRefreshError, .notSignedIn)
        }
    }
}

// MARK: - Fakes

private actor ScriptedTransport: RefreshTransport {
    private var script: [Result<RefreshedTokens, RefreshTransportError>]
    private let delay: Duration
    private let beforeReply: @Sendable () -> Void
    private(set) var calls: [String] = []

    init(
        _ script: [Result<RefreshedTokens, RefreshTransportError>],
        delay: Duration = .zero,
        beforeReply: @escaping @Sendable () -> Void = {}
    ) {
        self.script = script
        self.delay = delay
        self.beforeReply = beforeReply
    }

    func refresh(baseURL: URL, refreshToken: String) async throws -> RefreshedTokens {
        calls.append(refreshToken)
        if delay > .zero { try await Task.sleep(for: delay) }
        beforeReply()
        guard !script.isEmpty else { throw RefreshTransportError.transient }
        return try script.removeFirst().get()
    }
}

private actor SleepRecorder {
    private(set) var durations: [Duration] = []

    func record(_ duration: Duration) {
        durations.append(duration)
    }
}
