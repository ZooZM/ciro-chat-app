import SwiftUI

/// Step 1: pick the amount with a preset (5/10/20/50 SAR) and fine-tune it with
/// the Digital Crown in 1 SAR steps. No typing (FR-050, SC-002). Kept on its
/// own screen (no ScrollView) so the crown only changes the amount.
struct RequestAmountView: View {
    @Environment(AllowanceStore.self) private var store
    let onFinish: () -> Void

    nonisolated static let presetsHalalas = [500, 1_000, 2_000, 5_000]
    nonisolated private static let stepHalalas = 100
    nonisolated private static let fallbackMaxHalalas = 50_000

    /// Whole riyals; the crown binding needs a Double, but money stays integer.
    @State private var riyals: Double = 20

    private var maxHalalas: Int {
        max(Self.stepHalalas, store.summary?.limits.maxRequestHalalas ?? Self.fallbackMaxHalalas)
    }

    private var maxRiyals: Double { Double(maxHalalas / Self.stepHalalas) }

    private var amountHalalas: Int {
        min(maxHalalas, max(Self.stepHalalas, Int(riyals.rounded()) * Self.stepHalalas))
    }

    var body: some View {
        if let pending = store.summary?.pendingRequest, pending.status == .pending {
            PendingRequestView(request: pending, onFinish: onFinish)
        } else {
            picker
        }
    }

    private var picker: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(Money.text(amountHalalas))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: riyals))
                    .animation(.snappy, value: riyals)
                Text("currency.sar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .focusable()
            .digitalCrownRotation(
                $riyals, from: 1, through: maxRiyals, by: 1,
                sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
            .accessibilityValue(Text(Money.text(amountHalalas)))

            HStack(spacing: 4) {
                ForEach(Self.presetsHalalas.filter { $0 <= maxHalalas }, id: \.self) { preset in
                    Button {
                        riyals = Double(preset / Self.stepHalalas)
                    } label: {
                        Text(verbatim: Money.wholeText(preset))
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .buttonStyle(.bordered)
                    .tint(preset == amountHalalas ? CiroTheme.green : .gray)
                    .accessibilityLabel(Text("request.preset \(Money.wholeText(preset))"))
                }
            }

            NavigationLink {
                RequestReasonView(amountHalalas: amountHalalas, onFinish: onFinish)
            } label: {
                Text("request.next")
            }
            .buttonStyle(.borderedProminent)
            .tint(CiroTheme.green)
        }
        .navigationTitle("request.title")
        .onAppear { riyals = min(riyals, maxRiyals) }
    }
}

/// Step 2: pick a reason and send.
struct RequestReasonView: View {
    @Environment(AllowanceStore.self) private var store
    let amountHalalas: Int
    let onFinish: () -> Void

    private enum Phase: Equatable {
        case form
        case sent
        case pending(AllowanceRequest)
    }

    private enum Failure {
        case offline, generic
    }

    @State private var reason: AllowanceRequest.Reason = .food
    @State private var phase: Phase = .form
    @State private var failure: Failure?

    var body: some View {
        Group {
            switch phase {
            case .form:
                form
            case .sent:
                RequestSentView(onFinish: onFinish)
            case .pending(let request):
                PendingRequestView(request: request, onFinish: onFinish)
            }
        }
        .sensoryFeedback(.success, trigger: phase == .sent)
    }

    private var form: some View {
        ScrollView {
            VStack(spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(AllowanceRequest.Reason.allCases, id: \.self) { item in
                        Button {
                            reason = item
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: item.symbol)
                                Text(item.titleKey)
                                    .font(.caption2)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(item == reason ? CiroTheme.green : .gray)
                        .accessibilityAddTraits(item == reason ? .isSelected : [])
                    }
                }

                if let failure {
                    Text(failure == .offline ? "request.offline" : "request.failed")
                        .font(.caption2)
                        .foregroundStyle(CiroTheme.danger)
                        .multilineTextAlignment(.center)
                }

                Button {
                    Task { await send() }
                } label: {
                    if store.isSendingRequest {
                        ProgressView()
                    } else {
                        Text("request.send \(Money.text(amountHalalas))")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(CiroTheme.green)
                .disabled(store.isSendingRequest)
            }
        }
        .navigationTitle("request.reason")
    }

    /// Online only: an offline attempt is reported and dropped, never queued (FR-073).
    private func send() async {
        failure = nil
        switch await store.requestMore(amountHalalas: amountHalalas, reason: reason) {
        case .sent:
            phase = .sent
        case .offline:
            failure = .offline
        case .alreadyPending(let pending):
            if let pending {
                phase = .pending(pending)
            } else {
                failure = .generic
            }
        case .failed:
            failure = .generic
        }
    }
}

/// One request at a time (FR-051): show the waiting request with a cancel action.
private struct PendingRequestView: View {
    @Environment(AllowanceStore.self) private var store
    let request: AllowanceRequest
    let onFinish: () -> Void
    @State private var didFail = false

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "hourglass")
                    .font(.title2)
                    .foregroundStyle(CiroTheme.greenBright)
                Text("request.alreadyPending")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("request.status.pending \(Money.text(request.amountHalalas))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if didFail {
                    Text("request.failed")
                        .font(.caption2)
                        .foregroundStyle(CiroTheme.danger)
                }
                Button("request.cancel", role: .destructive) {
                    Task {
                        didFail = false
                        if await store.cancelRequest(request) {
                            onFinish()
                        } else {
                            didFail = true
                        }
                    }
                }
                .disabled(store.isCancellingRequest)
                Button("request.done", action: onFinish)
                    .buttonStyle(.borderedProminent)
                    .tint(CiroTheme.green)
            }
        }
        .navigationBarBackButtonHidden()
    }
}

private struct RequestSentView: View {
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(CiroTheme.greenBright)
            Text("request.sent")
                .font(.headline)
            Text("request.sent.hint")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("request.done", action: onFinish)
                .buttonStyle(.borderedProminent)
                .tint(CiroTheme.green)
        }
        .navigationBarBackButtonHidden()
    }
}

extension AllowanceRequest.Reason {
    var titleKey: LocalizedStringKey {
        switch self {
        case .food: "reason.food"
        case .transport: "reason.transport"
        case .school: "reason.school"
        case .other: "reason.other"
        }
    }
}
