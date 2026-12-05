import SwiftUI

struct HomeView: View {
    @Environment(AllowanceStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var isRequestPresented = false

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    if store.state != .signedOut {
                        ToolbarItem(placement: .topBarTrailing) {
                            NavigationLink {
                                TransactionsView()
                            } label: {
                                Image(systemName: "list.bullet")
                            }
                            .accessibilityLabel(Text("tx.title"))
                        }
                        ToolbarItemGroup(placement: .bottomBar) {
                            Spacer()
                            Button {
                                isRequestPresented = true
                            } label: {
                                Image(systemName: "plus")
                            }
                            .accessibilityLabel(Text("request.button"))
                            .disabled(!(store.summary?.canRequestMore ?? false))
                        }
                    }
                }
        }
        .sheet(isPresented: $isRequestPresented) {
            NavigationStack {
                RequestAmountView(onFinish: { isRequestPresented = false })
            }
            .environment(store)
        }
        .task {
            await store.refresh()
            #if DEBUG
            await store.debugRefreshLoop()
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refresh() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.state == .signedOut {
            SignedOutView(onRetry: store.requestTokensFromPhone)
        } else if let summary = store.summary {
            // Re-render each minute so the server's `nextDay` projection takes
            // over at midnight Riyadh even while the app stays open.
            TimelineView(.everyMinute) { context in
                let figures = summary.projected(to: context.date)
                TabView {
                    TodayPage(summary: figures, staleSince: staleSince)
                    MonthPage(summary: figures, staleSince: staleSince)
                }
                .tabViewStyle(.verticalPage)
            }
        } else if store.state == .offline {
            LoadErrorView { Task { await store.refresh() } }
        } else {
            ProgressView()
        }
    }

    /// When the last refresh failed, the time of the figures on screen (FR-074).
    private var staleSince: Date? {
        store.state == .offline ? store.lastUpdated : nil
    }
}

// MARK: - Today

private struct TodayPage: View {
    let summary: AllowanceSummary
    let staleSince: Date?

    private var isCardUsable: Bool { summary.cardStatus == .active }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                AllowanceRing(progress: isCardUsable ? summary.todayProgress : 0)
                if isCardUsable {
                    VStack(spacing: 0) {
                        Text(Money.text(summary.availableTodayHalalas))
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                            .contentTransition(.numericText())
                        Text("currency.sar")
                            .font(.caption2)
                            .opacity(0.8)
                    }
                    .padding(.horizontal, 14)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.title2)
                }
            }
            .frame(width: 96, height: 96)
            .accessibilityElement(children: .combine)

            switch summary.cardStatus {
            case .active:
                Text("today.ofLimit \(Money.text(summary.effectiveDailyLimitHalalas))")
                    .font(.footnote)
                    .opacity(0.85)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            case .paused:
                Text("card.paused")
                    .font(.footnote.weight(.semibold))
                Text("card.paused.hint")
                    .font(.caption2)
                    .opacity(0.8)
                    .multilineTextAlignment(.center)
            case .inactive:
                Text("card.inactive")
                    .font(.footnote.weight(.semibold))
            }

            if let staleSince {
                LastUpdatedLabel(date: staleSince)
            } else if isCardUsable {
                Text("today.resetsAt \(summary.nextDay.startsAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .opacity(0.75)
                    .lineLimit(1)
            }

            if let request = summary.statusRequest {
                RequestStatusChip(request: request)
            }
        }
        .foregroundStyle(.white)
        .navigationTitle("today.title")
        .containerBackground(
            isCardUsable ? CiroTheme.todayBackground : CiroTheme.frozenBackground,
            for: .tabView)
    }
}

private struct AllowanceRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.25), lineWidth: 9)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.6), value: progress)
        }
    }
}

/// "Updated 5 minutes ago", shown when the figures are not fresh (FR-074).
struct LastUpdatedLabel: View {
    let date: Date

    var body: some View {
        Label {
            Text("status.updated \(date.formatted(.relative(presentation: .named)))")
        } icon: {
            Image(systemName: "wifi.slash")
        }
        .font(.caption2)
        .opacity(0.85)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

// MARK: - Request status (T218)

/// Pending or last-answered request: amount, approved amount, the parent's
/// note, expired and cancelled. A pending request can be cancelled from here.
struct RequestStatusChip: View {
    @Environment(AllowanceStore.self) private var store
    let request: AllowanceRequest
    @State private var isConfirmingCancel = false

    var body: some View {
        if request.status == .pending {
            Button {
                isConfirmingCancel = true
            } label: {
                chip
            }
            .buttonStyle(.plain)
            .disabled(store.isCancellingRequest)
            .accessibilityHint(Text("request.cancel"))
            .confirmationDialog("request.cancel.confirm", isPresented: $isConfirmingCancel) {
                Button("request.cancel", role: .destructive) {
                    Task { _ = await store.cancelRequest(request) }
                }
            }
        } else if request.status != .unknown {
            chip
        }
    }

    private var chip: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label {
                title
            } icon: {
                Image(systemName: symbol)
            }
            if let note = request.parentNote, !note.isEmpty,
               request.status != .pending {
                Text("request.note \(note)")
                    .opacity(0.85)
            }
        }
        .font(.caption2)
        .lineLimit(2)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
    }

    private var title: Text {
        let approved = Money.text(request.approvedAmountHalalas ?? request.amountHalalas)
        switch request.status {
        case .pending:
            return Text("request.status.pending \(Money.text(request.amountHalalas))")
        case .approved:
            return Text("request.status.approved \(approved)")
        case .partiallyApproved:
            return Text("request.status.partiallyApproved \(approved)")
        case .declined:
            return Text("request.status.declined")
        case .expired:
            return Text("request.status.expired")
        case .cancelled:
            return Text("request.status.cancelled")
        case .unknown:
            return Text(verbatim: "")
        }
    }

    private var symbol: String {
        switch request.status {
        case .pending: "hourglass"
        case .approved, .partiallyApproved: "checkmark.circle.fill"
        case .declined: "xmark.circle.fill"
        case .expired: "clock.badge.xmark"
        case .cancelled, .unknown: "minus.circle"
        }
    }
}

// MARK: - Month

private struct MonthPage: View {
    let summary: AllowanceSummary
    let staleSince: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("month.remaining")
                .font(.footnote)
                .opacity(0.85)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Money.text(summary.leftThisMonthHalalas))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("currency.sar")
                    .font(.caption2)
                    .opacity(0.8)
            }

            if summary.allowancePaidThisMonthHalalas > 0 {
                ProgressView(value: summary.monthProgress)
                    .tint(.white)
                Text("month.ofAllowance \(Money.text(summary.allowancePaidThisMonthHalalas))")
                    .font(.caption2)
                    .opacity(0.8)
            } else {
                Text("month.nothingPaid")
                    .font(.caption2)
                    .opacity(0.8)
            }

            Text("month.balance \(Money.text(summary.balanceHalalas))")
                .font(.caption2.weight(.semibold))

            if let staleSince {
                LastUpdatedLabel(date: staleSince)
            }

            Spacer(minLength: 0)

            if summary.cardStatus == .active {
                Label("pay.hint", systemImage: "wave.3.right")
                    .font(.caption2)
                    .opacity(0.9)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .navigationTitle("month.title")
        .containerBackground(CiroTheme.monthBackground, for: .tabView)
    }
}

// MARK: - Error

private struct LoadErrorView: View {
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
                .font(.title2)
            Text("error.load")
                .multilineTextAlignment(.center)
            Button("error.retry", action: retry)
                .buttonStyle(.borderedProminent)
                .tint(CiroTheme.green)
        }
    }
}

#Preview {
    HomeView()
        .environment(AllowanceStore(
            service: MockAllowanceService(),
            tokenStore: InMemoryTokenStore(WatchCredentials(
                accessToken: "preview", refreshToken: "preview", userId: "preview",
                apiBaseUrl: URL(string: "https://example.invalid")!, issuedAt: 1))))
}
