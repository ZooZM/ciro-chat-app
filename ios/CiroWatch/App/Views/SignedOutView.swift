import SwiftUI

/// No watch session: logged out on the phone, unlinked, or not a child account.
struct SignedOutView: View {
    let onRetry: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "iphone")
                    .font(.title2)
                    .foregroundStyle(CiroTheme.greenBright)
                Text("signedOut.title")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("signedOut.hint")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("signedOut.retry", action: onRetry)
                    .buttonStyle(.borderedProminent)
                    .tint(CiroTheme.green)
            }
        }
    }
}

#Preview {
    SignedOutView(onRetry: {})
}
