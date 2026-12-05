import Foundation

/// Last known summary and activity, shared with the complication through the
/// App Group. Never holds tokens: those live only in the watch Keychain.
/// Target membership: CiroWatch Watch App + CiroComplication.
nonisolated enum SnapshotStore {
    /// Must match the App Group capability on BOTH watch targets.
    static let appGroup = "group.com.cirochat.zooz.chinaparts.watch"
    /// Must match `AllowanceComplication.kind`.
    static let complicationKind = "AllowanceComplication"

    private static let summaryKey = "allowance.snapshot.v2"
    private static let transactionsKey = "allowance.transactions.v2"
    /// The v1 snapshot used Decimal money and client-side figures. It is never
    /// decoded; it is only removed.
    private static let legacyKeys = ["allowance.snapshot.v1"]

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static func save(_ summary: AllowanceSummary) {
        guard let data = try? APICoding.encoder().encode(summary) else { return }
        defaults.set(data, forKey: summaryKey)
    }

    static func load() -> AllowanceSummary? {
        guard let data = defaults.data(forKey: summaryKey) else { return nil }
        return try? APICoding.decoder().decode(AllowanceSummary.self, from: data)
    }

    static func saveTransactions(_ transactions: [AllowanceTransaction]) {
        guard let data = try? APICoding.encoder().encode(transactions) else { return }
        defaults.set(data, forKey: transactionsKey)
    }

    static func loadTransactions() -> [AllowanceTransaction] {
        guard let data = defaults.data(forKey: transactionsKey) else { return [] }
        return (try? APICoding.decoder().decode([AllowanceTransaction].self, from: data)) ?? []
    }

    static func clear() {
        let defaults = defaults
        for key in [summaryKey, transactionsKey] + legacyKeys {
            defaults.removeObject(forKey: key)
        }
    }
}
