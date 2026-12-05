import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class AllowanceStore {
    enum LoadState: Equatable {
        /// No watch session: show "Open Ciro on your iPhone".
        case signedOut
        /// Signed in, nothing cached yet.
        case loading
        case loaded
        /// The last refresh failed; cached figures show with their update time (FR-074).
        case offline
    }

    enum RequestOutcome: Equatable {
        case sent(AllowanceRequest)
        /// Not sent and not queued (FR-073).
        case offline
        case alreadyPending(AllowanceRequest?)
        case failed
    }

    private(set) var summary: AllowanceSummary?
    private(set) var transactions: [AllowanceTransaction] = []
    private(set) var state: LoadState
    private(set) var isSendingRequest = false
    private(set) var isCancellingRequest = false
    /// Set once the backend has this watch's APNs token. Until then, DEBUG
    /// builds refresh on a timer while the app is on screen (research R9).
    var isPushRegistered = false

    /// Server time of the cached summary (FR-074 "last updated").
    var lastUpdated: Date? { summary?.updatedAt }

    /// Wired by `WatchAppDelegate`: register for pushes once tokens exist.
    @ObservationIgnored var onSignedIn: (@MainActor () -> Void)?
    /// Wired by `WatchAppDelegate`: ask the phone for tokens.
    @ObservationIgnored var onRequestTokens: (@MainActor () -> Void)?

    @ObservationIgnored private let service: any AllowanceService
    @ObservationIgnored private let tokenStore: any TokenStore
    @ObservationIgnored private var refreshTask: Task<Bool, Never>?

    init(service: any AllowanceService, tokenStore: any TokenStore) {
        self.service = service
        self.tokenStore = tokenStore
        if tokenStore.load() == nil {
            state = .signedOut
        } else {
            // Show the last known numbers instantly, then refresh.
            let cached = SnapshotStore.load()
            summary = cached
            transactions = SnapshotStore.loadTransactions()
            state = cached == nil ? .loading : .loaded
        }
    }

    /// Fetches the summary and activity. Returns true when anything the child
    /// can see changed. Concurrent callers share one fetch.
    @discardableResult
    func refresh() async -> Bool {
        if let refreshTask {
            return await refreshTask.value
        }
        let task = Task { await performRefresh() }
        refreshTask = task
        defer { refreshTask = nil }
        return await task.value
    }

    private func performRefresh() async -> Bool {
        guard tokenStore.load() != nil else {
            if state != .signedOut { signOut() }
            return false
        }
        if summary == nil { state = .loading }
        do {
            async let summaryResult = service.fetchSummary()
            async let transactionsResult = service.fetchTransactions()
            let (newSummary, newTransactions) = try await (summaryResult, transactionsResult)

            let summaryChanged = summary.map { !$0.hasSameContent(as: newSummary) } ?? true
            let transactionsChanged = newTransactions != transactions
            summary = newSummary
            transactions = newTransactions
            state = .loaded

            SnapshotStore.save(newSummary)
            SnapshotStore.saveTransactions(newTransactions)
            // Complication reloads are budgeted by watchOS: only ask when needed.
            if summaryChanged { reloadComplication() }
            return summaryChanged || transactionsChanged
        } catch AllowanceServiceError.signedOut {
            signOut()
            return true
        } catch {
            if state != .signedOut { state = .offline }
            return false
        }
    }

    /// Refreshes when the phone or a push reports a newer `rev` than cached.
    func refreshIfNewer(rev: Int?) async -> Bool {
        if let rev, let current = summary?.rev, rev <= current { return false }
        return await refresh()
    }

    func handle(_ event: PhoneSessionReceiver.Event) {
        switch event {
        case .tokensReceived:
            didReceiveTokens()
        case .cleared:
            signOut()
        case .refreshHint(let rev):
            Task { await refreshIfNewer(rev: rev) }
        }
    }

    func didReceiveTokens() {
        if summary == nil { state = .loading }
        onSignedIn?()
        Task { await refresh() }
    }

    func requestTokensFromPhone() {
        onRequestTokens?()
    }

    /// Phone logout, unlink (404 `NOT_A_LINKED_CHILD`) or a revoked session:
    /// wipe the Keychain and the snapshot, and show the signed-out state (T234).
    func signOut() {
        tokenStore.clear()
        SnapshotStore.clear()
        summary = nil
        transactions = []
        isPushRegistered = false
        state = .signedOut
        reloadComplication()
    }

    // MARK: - Requests (FR-050..057, FR-073)

    func requestMore(amountHalalas: Int, reason: AllowanceRequest.Reason) async -> RequestOutcome {
        isSendingRequest = true
        defer { isSendingRequest = false }
        do {
            let request = try await service.requestMore(amountHalalas: amountHalalas, reason: reason)
            setPending(request)
            return .sent(request)
        } catch let error as AllowanceServiceError {
            switch error {
            case .offline:
                return .offline
            case .requestAlreadyPending(let pending):
                if let pending { setPending(pending) }
                return .alreadyPending(pending)
            case .signedOut:
                signOut()
                return .failed
            case .requestAlreadyResolved, .server:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// Returns true when the request is no longer pending.
    func cancelRequest(_ request: AllowanceRequest) async -> Bool {
        isCancellingRequest = true
        defer { isCancellingRequest = false }
        do {
            let cancelled = try await service.cancelRequest(id: request.id)
            summary?.pendingRequest = nil
            summary?.lastResolvedRequest = cancelled
            if let summary { SnapshotStore.save(summary) }
            await refresh()
            return true
        } catch AllowanceServiceError.requestAlreadyResolved {
            await refresh()
            return true
        } catch AllowanceServiceError.signedOut {
            signOut()
            return false
        } catch {
            return false
        }
    }

    private func setPending(_ request: AllowanceRequest) {
        summary?.pendingRequest = request
        if let summary { SnapshotStore.save(summary) }
    }

    private func reloadComplication() {
        WidgetCenter.shared.reloadTimelines(ofKind: SnapshotStore.complicationKind)
    }

    #if DEBUG
    /// Development fallback only (research R9): with no push registration,
    /// refresh every 15 s while the app is on screen. Compiled out of Release.
    func debugRefreshLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            if !isPushRegistered && state != .signedOut {
                await refresh()
            }
        }
    }
    #endif
}
