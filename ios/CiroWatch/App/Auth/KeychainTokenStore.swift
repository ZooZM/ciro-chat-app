import Foundation
import Security

/// The watch's own device session (research R8), handed over by the iPhone.
nonisolated struct WatchCredentials: Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var userId: String
    var apiBaseUrl: URL
    /// Epoch milliseconds of the phone handoff; older handoffs are ignored.
    var issuedAt: Int64
}

nonisolated protocol TokenStore: Sendable {
    func load() -> WatchCredentials?
    func save(_ credentials: WatchCredentials)
    func updateTokens(accessToken: String, refreshToken: String)
    func clear()
}

/// Tokens live only in the watch Keychain, never in the App Group or
/// UserDefaults. `AfterFirstUnlockThisDeviceOnly` lets background pushes
/// refresh while the watch is locked, and keeps the items off backups.
nonisolated struct KeychainTokenStore: TokenStore {
    static let service = "com.cirochat.zooz.chinaparts.watch.auth"

    enum Account: String, CaseIterable {
        case accessToken, refreshToken, userId, apiBaseUrl, issuedAt
    }

    func load() -> WatchCredentials? {
        guard let accessToken = read(.accessToken),
              let refreshToken = read(.refreshToken),
              let userId = read(.userId),
              let baseString = read(.apiBaseUrl),
              let apiBaseUrl = URL(string: baseString)
        else { return nil }
        let issuedAt = read(.issuedAt).flatMap(Int64.init) ?? 0
        return WatchCredentials(
            accessToken: accessToken, refreshToken: refreshToken, userId: userId,
            apiBaseUrl: apiBaseUrl, issuedAt: issuedAt)
    }

    func save(_ credentials: WatchCredentials) {
        write(credentials.accessToken, for: .accessToken)
        write(credentials.refreshToken, for: .refreshToken)
        write(credentials.userId, for: .userId)
        write(credentials.apiBaseUrl.absoluteString, for: .apiBaseUrl)
        write(String(credentials.issuedAt), for: .issuedAt)
    }

    func updateTokens(accessToken: String, refreshToken: String) {
        write(accessToken, for: .accessToken)
        write(refreshToken, for: .refreshToken)
    }

    func clear() {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
        ]
        SecItemDelete(query as CFDictionary)
    }

    private func baseQuery(_ account: Account) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrAccount: account.rawValue,
        ]
    }

    private func read(_ account: Account) -> String? {
        var query = baseQuery(account)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func write(_ value: String, for account: Account) {
        let query = baseQuery(account)
        let attributes: [CFString: Any] = [
            kSecValueData: Data(value.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = query.merging(attributes) { _, new in new }
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}

/// For previews and tests.
nonisolated final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var credentials: WatchCredentials?

    init(_ credentials: WatchCredentials? = nil) {
        self.credentials = credentials
    }

    func load() -> WatchCredentials? {
        lock.withLock { credentials }
    }

    func save(_ credentials: WatchCredentials) {
        lock.withLock { self.credentials = credentials }
    }

    func updateTokens(accessToken: String, refreshToken: String) {
        lock.withLock {
            credentials?.accessToken = accessToken
            credentials?.refreshToken = refreshToken
        }
    }

    func clear() {
        lock.withLock { credentials = nil }
    }
}
