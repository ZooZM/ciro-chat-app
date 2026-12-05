import Foundation

/// The real backend (contracts/watch-connectivity.md §4, contracts/rest-api.md).
nonisolated struct APIAllowanceService: AllowanceService {
    let client: APIClient

    func fetchSummary() async throws -> AllowanceSummary {
        try await call { try await client.get("allowance/me/summary") }
    }

    func fetchTransactions() async throws -> [AllowanceTransaction] {
        try await call {
            let page: Page<AllowanceTransaction> = try await client.get(
                "allowance/me/transactions", query: [URLQueryItem(name: "limit", value: "30")])
            return page.items
        }
    }

    func requestMore(amountHalalas: Int, reason: AllowanceRequest.Reason) async throws -> AllowanceRequest {
        struct Body: Encodable, Sendable {
            let amountHalalas: Int
            let reason: String
            let source = "watch"
        }
        return try await call {
            try await client.post(
                "allowance-requests", body: Body(amountHalalas: amountHalalas, reason: reason.rawValue))
        }
    }

    func cancelRequest(id: String) async throws -> AllowanceRequest {
        try await call { try await client.post("allowance-requests/\(id)/cancel") }
    }

    func registerPushToken(_ token: String, locale: String) async throws {
        struct Body: Encodable, Sendable {
            let token: String
            let platform = "apns-watch"
            let locale: String
        }
        _ = try await call {
            try await client.post("auth/device-token", body: Body(token: token, locale: locale), as: EmptyResponse.self)
        }
    }

    private func call<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch let error as APIError {
            throw AllowanceServiceError(error)
        }
    }
}
