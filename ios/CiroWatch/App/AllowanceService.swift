import Foundation

/// Everything the watch needs from the backend (contracts/watch-connectivity.md §4).
/// `APIAllowanceService` is the real implementation; `MockAllowanceService`
/// stays for previews and tests only.
nonisolated protocol AllowanceService: Sendable {
    func fetchSummary() async throws -> AllowanceSummary
    func fetchTransactions() async throws -> [AllowanceTransaction]
    func requestMore(amountHalalas: Int, reason: AllowanceRequest.Reason) async throws -> AllowanceRequest
    func cancelRequest(id: String) async throws -> AllowanceRequest
    func registerPushToken(_ token: String, locale: String) async throws
}

nonisolated enum AllowanceServiceError: Error, Equatable, Sendable {
    /// No connection. Requests are never queued (FR-073).
    case offline
    /// Session revoked, or the account is no longer a linked child.
    case signedOut
    /// One pending request at a time (FR-051); carries it when the server sent it.
    case requestAlreadyPending(AllowanceRequest?)
    /// Answered, expired or cancelled elsewhere (FR-056).
    case requestAlreadyResolved
    case server(code: String)

    init(_ error: APIError) {
        switch error {
        case .notSignedIn:
            self = .signedOut
        case .offline:
            self = .offline
        case .unavailable, .invalidResponse:
            self = .server(code: "SERVICE_UNAVAILABLE")
        case .server(let status, let code, _, let body):
            switch code {
            case "NOT_A_LINKED_CHILD" where status == 404:
                self = .signedOut
            case "REQUEST_ALREADY_PENDING":
                self = .requestAlreadyPending(Self.pendingRequest(in: body))
            case "REQUEST_ALREADY_RESOLVED":
                self = .requestAlreadyResolved
            default:
                self = .server(code: code)
            }
        }
    }

    /// `409 REQUEST_ALREADY_PENDING` carries `data.pending` (US5-2).
    private static func pendingRequest(in body: Data) -> AllowanceRequest? {
        struct Body: Decodable {
            struct Payload: Decodable { let pending: AllowanceRequest? }
            let data: Payload?
        }
        return (try? APICoding.decoder().decode(Body.self, from: body))?.data?.pending
    }
}

/// In-memory fake backend for previews and tests. A sent request is approved
/// by the "parent" after `approvalDelay` seconds.
actor MockAllowanceService: AllowanceService {
    private var summary: AllowanceSummary
    private var transactions: [AllowanceTransaction]
    private let approvalDelay: TimeInterval

    init(approvalDelay: TimeInterval = 10) {
        self.approvalDelay = approvalDelay
        let now = Date.now
        summary = .preview
        transactions = [
            .init(id: "t1", occurredAt: now.addingTimeInterval(-2 * 3600), kind: .purchase,
                  direction: .outgoing, amountHalalas: 1_250, merchantName: "مقصف المدرسة",
                  declineReason: nil, note: nil),
            .init(id: "t2", occurredAt: now.addingTimeInterval(-5 * 3600), kind: .purchase,
                  direction: .outgoing, amountHalalas: 600, merchantName: "بقالة الحي",
                  declineReason: nil, note: nil),
            .init(id: "t3", occurredAt: now.addingTimeInterval(-26 * 3600), kind: .purchaseDeclined,
                  direction: .neutral, amountHalalas: 12_000, merchantName: "متجر ألعاب إلكترونية",
                  declineReason: .overPerPurchaseLimit, note: nil),
            .init(id: "t4", occurredAt: now.addingTimeInterval(-50 * 3600), kind: .refund,
                  direction: .incoming, amountHalalas: 1_500, merchantName: "مكتبة الحي",
                  declineReason: nil, note: nil),
            .init(id: "t5", occurredAt: now.addingTimeInterval(-10 * 86_400), kind: .allowancePayout,
                  direction: .incoming, amountHalalas: 60_000, merchantName: nil,
                  declineReason: nil, note: nil),
        ]
    }

    func fetchSummary() async throws -> AllowanceSummary {
        try await Task.sleep(for: .milliseconds(400))
        resolvePendingRequestIfDue()
        summary.updatedAt = .now
        return summary
    }

    func fetchTransactions() async throws -> [AllowanceTransaction] {
        try await Task.sleep(for: .milliseconds(300))
        resolvePendingRequestIfDue()
        return transactions
    }

    func requestMore(amountHalalas: Int, reason: AllowanceRequest.Reason) async throws -> AllowanceRequest {
        try await Task.sleep(for: .milliseconds(600))
        if let pending = summary.pendingRequest, pending.status == .pending {
            throw AllowanceServiceError.requestAlreadyPending(pending)
        }
        let now = Date.now
        let request = AllowanceRequest(
            id: UUID().uuidString, amountHalalas: amountHalalas, reason: reason, status: .pending,
            approvedAmountHalalas: nil, parentNote: nil, createdAt: now,
            expiresAt: now.addingTimeInterval(86_400), resolvedAt: nil)
        summary.pendingRequest = request
        summary.rev += 1
        return request
    }

    func cancelRequest(id: String) async throws -> AllowanceRequest {
        guard var request = summary.pendingRequest, request.id == id, request.status == .pending else {
            throw AllowanceServiceError.requestAlreadyResolved
        }
        request.status = .cancelled
        request.resolvedAt = .now
        summary.pendingRequest = nil
        summary.lastResolvedRequest = request
        summary.rev += 1
        return request
    }

    func registerPushToken(_ token: String, locale: String) async throws {}

    private func resolvePendingRequestIfDue() {
        guard var request = summary.pendingRequest,
              request.status == .pending,
              Date.now.timeIntervalSince(request.createdAt) >= approvalDelay
        else { return }

        request.status = .approved
        request.approvedAmountHalalas = request.amountHalalas
        request.resolvedAt = .now
        summary.pendingRequest = nil
        summary.lastResolvedRequest = request
        summary.balanceHalalas += request.amountHalalas
        summary.effectiveDailyLimitHalalas += request.amountHalalas
        summary.availableTodayHalalas = min(
            summary.availableTodayHalalas + request.amountHalalas, summary.balanceHalalas)
        summary.rev += 1
        transactions.insert(
            .init(id: UUID().uuidString, occurredAt: .now, kind: .requestApproved,
                  direction: .incoming, amountHalalas: request.amountHalalas, merchantName: nil,
                  declineReason: nil, note: nil),
            at: 0)
    }
}
