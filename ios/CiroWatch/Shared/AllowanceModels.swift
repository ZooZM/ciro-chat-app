import Foundation

// Shared between the watch app and the complication extension.
// Target membership: CiroWatch Watch App + CiroComplication.
//
// All money is integer halalas (1 SAR = 100 halalas). Every figure comes from
// the server (contracts/rest-api.md `ChildSummary`); the watch never derives
// spending figures itself. Unknown enum values from a newer backend decode to a
// safe fallback instead of failing the whole summary.

nonisolated enum CardStatus: String, Codable, Sendable {
    case active, paused, inactive

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = CardStatus(rawValue: raw) ?? .inactive
    }
}

nonisolated struct AllowanceLimits: Codable, Equatable, Sendable {
    var dailyLimitHalalas: Int
    var perPurchaseMaxHalalas: Int
    var maxRequestHalalas: Int
}

/// Server projection of the next Riyadh day, so the complication can reset at
/// midnight without a network call (FR-091).
nonisolated struct NextDay: Codable, Equatable, Sendable {
    var startsAt: Date
    var availableTodayHalalas: Int
}

nonisolated struct AllowanceSummary: Codable, Equatable, Sendable {
    var childId: String
    var childName: String
    var rev: Int
    var balanceHalalas: Int
    var availableTodayHalalas: Int
    var effectiveDailyLimitHalalas: Int
    var leftThisMonthHalalas: Int
    var allowancePaidThisMonthHalalas: Int
    var cardStatus: CardStatus
    var pendingRequest: AllowanceRequest?
    var lastResolvedRequest: AllowanceRequest?
    var limits: AllowanceLimits
    var nextDay: NextDay
    var updatedAt: Date

    var todayProgress: Double {
        Self.ratio(availableTodayHalalas, of: effectiveDailyLimitHalalas)
    }

    var monthProgress: Double {
        Self.ratio(leftThisMonthHalalas, of: allowancePaidThisMonthHalalas)
    }

    /// Requests are allowed while the card is paused; the server decides.
    var canRequestMore: Bool {
        cardStatus != .inactive && pendingRequest?.status != .pending
    }

    /// The request the status chip shows: the pending one, else the last answer.
    var statusRequest: AllowanceRequest? {
        pendingRequest ?? lastResolvedRequest
    }

    /// Figures as they will be at `date`. After the server's `nextDay.startsAt`
    /// the day's boost and spending reset, so the server-provided `nextDay`
    /// values apply.
    func projected(to date: Date) -> AllowanceSummary {
        guard date >= nextDay.startsAt else { return self }
        var copy = self
        copy.availableTodayHalalas = nextDay.availableTodayHalalas
        copy.effectiveDailyLimitHalalas = limits.dailyLimitHalalas
        return copy
    }

    /// Equality that ignores the fetch timestamp, so the complication is only
    /// reloaded when something the child can see actually changed.
    func hasSameContent(as other: AllowanceSummary) -> Bool {
        var copy = other
        copy.updatedAt = updatedAt
        return copy == self
    }

    private static func ratio(_ part: Int, of whole: Int) -> Double {
        guard whole > 0 else { return 0 }
        return min(1, max(0, Double(part) / Double(whole)))
    }
}

nonisolated struct AllowanceRequest: Codable, Equatable, Identifiable, Sendable {
    enum Status: String, Codable, Sendable {
        case pending
        case approved
        case partiallyApproved = "partially_approved"
        case declined
        case expired
        case cancelled
        case unknown

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Status(rawValue: raw) ?? .unknown
        }
    }

    enum Reason: String, Codable, CaseIterable, Sendable {
        case food, transport, school, other

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Reason(rawValue: raw) ?? .other
        }

        var symbol: String {
            switch self {
            case .food: "fork.knife"
            case .transport: "bus.fill"
            case .school: "book.fill"
            case .other: "ellipsis.circle"
            }
        }
    }

    let id: String
    var amountHalalas: Int
    var reason: Reason
    var status: Status
    var approvedAmountHalalas: Int?
    var parentNote: String?
    var createdAt: Date
    var expiresAt: Date?
    var resolvedAt: Date?
}

/// One row of the child's activity list (`ActivityItem` in the contract).
nonisolated struct AllowanceTransaction: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case purchase
        case purchaseDeclined = "purchase_declined"
        case refund
        case purchaseReversal = "purchase_reversal"
        case allowancePayout = "allowance_payout"
        case payoutFailed = "payout_failed"
        case topUp = "top_up"
        case pullBack = "pull_back"
        case requestApproved = "request_approved"
        case requestDeclined = "request_declined"
        case requestExpired = "request_expired"
        case requestCancelled = "request_cancelled"
        case unlinkReturn = "unlink_return"
        case unknown

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Kind(rawValue: raw) ?? .unknown
        }
    }

    /// From the child's point of view; `neutral` means no money moved.
    enum Direction: String, Codable, Sendable {
        case incoming = "in"
        case outgoing = "out"
        case neutral = "none"

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = Direction(rawValue: raw) ?? .neutral
        }
    }

    enum DeclineReason: String, Codable, Sendable {
        case cardInactive = "CARD_INACTIVE"
        case cardPaused = "CARD_PAUSED"
        case blockedCategory = "BLOCKED_CATEGORY"
        case overPerPurchaseLimit = "OVER_PER_PURCHASE_LIMIT"
        case overDailyLimit = "OVER_DAILY_LIMIT"
        case insufficientBalance = "INSUFFICIENT_BALANCE"
        case serviceUnavailable = "SERVICE_UNAVAILABLE"
        case unknown

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode(String.self)
            self = DeclineReason(rawValue: raw) ?? .unknown
        }
    }

    let id: String
    var occurredAt: Date
    var kind: Kind
    var direction: Direction
    var amountHalalas: Int
    var merchantName: String?
    var declineReason: DeclineReason?
    var note: String?
}

/// `{ items, nextCursor }` pagination envelope.
nonisolated struct Page<Item: Decodable & Sendable>: Decodable, Sendable {
    let items: [Item]
    let nextCursor: String?
}

// MARK: - Money

nonisolated enum Money {
    static func amount(_ halalas: Int) -> Decimal {
        Decimal(halalas) / 100
    }

    /// Always 2 decimals (US4-1), in the given locale's digits and separators.
    static func text(_ halalas: Int, locale: Locale = .autoupdatingCurrent) -> String {
        amount(halalas).formatted(.number.precision(.fractionLength(2)).locale(locale))
    }

    /// Whole riyals, for the preset chips (5, 10, 20, 50).
    static func wholeText(_ halalas: Int, locale: Locale = .autoupdatingCurrent) -> String {
        amount(halalas).formatted(.number.precision(.fractionLength(0)).locale(locale))
    }

    /// 1250.00 -> "1.3K" style. Only for the small complication slots.
    static func compactText(_ halalas: Int, locale: Locale = .autoupdatingCurrent) -> String {
        amount(halalas).formatted(
            .number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
    }
}

// MARK: - JSON

/// The backend sends ISO-8601 dates with milliseconds ("2026-11-18T15:04:05.000Z").
nonisolated enum APICoding {
    static func parseDate(_ string: String) -> Date? {
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
            return date
        }
        return try? Date.ISO8601FormatStyle().parse(string)
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parseDate(string) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Invalid ISO-8601 date: \(string)")
            }
            return date
        }
        return decoder
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return encoder
    }
}

// MARK: - Previews

nonisolated enum RiyadhCalendar {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh") ?? .current
        return calendar
    }()

    static func nextMidnight(after date: Date) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))
            ?? date.addingTimeInterval(86_400)
    }
}

extension AllowanceSummary {
    nonisolated static var preview: AllowanceSummary {
        AllowanceSummary(
            childId: "preview-child",
            childName: "سارة",
            rev: 1,
            balanceHalalas: 36_000,
            availableTodayHalalas: 3_150,
            effectiveDailyLimitHalalas: 5_000,
            leftThisMonthHalalas: 36_000,
            allowancePaidThisMonthHalalas: 60_000,
            cardStatus: .active,
            pendingRequest: nil,
            lastResolvedRequest: nil,
            limits: AllowanceLimits(
                dailyLimitHalalas: 5_000, perPurchaseMaxHalalas: 3_000, maxRequestHalalas: 50_000),
            nextDay: NextDay(
                startsAt: RiyadhCalendar.nextMidnight(after: .now), availableTodayHalalas: 5_000),
            updatedAt: .now
        )
    }
}
