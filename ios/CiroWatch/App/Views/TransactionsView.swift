import SwiftUI

struct TransactionsView: View {
    @Environment(AllowanceStore.self) private var store

    var body: some View {
        Group {
            if store.transactions.isEmpty {
                if store.state == .offline {
                    Text("error.loadActivity")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    Text("tx.empty")
                        .foregroundStyle(.secondary)
                }
            } else {
                List {
                    if store.state == .offline, let lastUpdated = store.lastUpdated {
                        LastUpdatedLabel(date: lastUpdated)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(store.transactions) { transaction in
                        TransactionRow(transaction: transaction)
                    }
                }
            }
        }
        .navigationTitle("tx.title")
        .task {
            if store.transactions.isEmpty { await store.refresh() }
        }
    }
}

private struct TransactionRow: View {
    let transaction: AllowanceTransaction

    private var isDeclined: Bool { transaction.kind == .purchaseDeclined }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.footnote)
                    .lineLimit(1)
                if let detail {
                    detail
                        .font(.caption2)
                        .foregroundStyle(isDeclined ? CiroTheme.danger : .secondary)
                        .lineLimit(2)
                }
                if let note = transaction.note, !note.isEmpty {
                    Text("request.note \(note)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Text(transaction.occurredAt, format: .dateTime.day().month().hour().minute())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(amountText)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(amountColor)
                .strikethrough(isDeclined)
        }
        .accessibilityElement(children: .combine)
    }

    /// Merchant for card activity, otherwise what happened.
    private var title: Text {
        if let merchant = transaction.merchantName, !merchant.isEmpty {
            return Text(verbatim: merchant)
        }
        return Text(transaction.kind.titleKey)
    }

    private var detail: Text? {
        if isDeclined {
            let reason = transaction.declineReason ?? .unknown
            return Text("tx.kind.purchaseDeclined") + Text(verbatim: " · ") + Text(reason.titleKey)
        }
        guard transaction.merchantName?.isEmpty == false, transaction.kind != .purchase else { return nil }
        return Text(transaction.kind.titleKey)
    }

    private var amountText: String {
        let amount = Money.text(transaction.amountHalalas)
        switch transaction.direction {
        case .outgoing: return "−\(amount)"
        case .incoming: return "+\(amount)"
        case .neutral: return amount
        }
    }

    private var amountColor: Color {
        switch transaction.direction {
        case .outgoing: .primary
        case .incoming: CiroTheme.greenBright
        case .neutral: .secondary
        }
    }
}

extension AllowanceTransaction.Kind {
    var titleKey: LocalizedStringKey {
        switch self {
        case .purchase: "tx.kind.purchase"
        case .purchaseDeclined: "tx.kind.purchaseDeclined"
        case .refund: "tx.kind.refund"
        case .purchaseReversal: "tx.kind.purchaseReversal"
        case .allowancePayout: "tx.kind.allowancePayout"
        case .payoutFailed: "tx.kind.payoutFailed"
        case .topUp: "tx.kind.topUp"
        case .pullBack: "tx.kind.pullBack"
        case .requestApproved: "tx.kind.requestApproved"
        case .requestDeclined: "tx.kind.requestDeclined"
        case .requestExpired: "tx.kind.requestExpired"
        case .requestCancelled: "tx.kind.requestCancelled"
        case .unlinkReturn: "tx.kind.unlinkReturn"
        case .unknown: "tx.kind.unknown"
        }
    }
}

extension AllowanceTransaction.DeclineReason {
    var titleKey: LocalizedStringKey {
        switch self {
        case .cardInactive: "decline.cardInactive"
        case .cardPaused: "decline.cardPaused"
        case .blockedCategory: "decline.blockedCategory"
        case .overPerPurchaseLimit: "decline.overPerPurchaseLimit"
        case .overDailyLimit: "decline.overDailyLimit"
        case .insufficientBalance: "decline.insufficientBalance"
        case .serviceUnavailable: "decline.serviceUnavailable"
        case .unknown: "decline.unknown"
        }
    }
}
