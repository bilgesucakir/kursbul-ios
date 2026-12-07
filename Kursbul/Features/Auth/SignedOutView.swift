import SwiftUI

/// The signed-out start screen. Step iOS 2 replaces the placeholder with sign-in: email + password,
/// Sign in with Apple and Google (see docs/architecture.md section 4).
struct SignedOutView: View {
    var body: some View {
        VStack(spacing: KursbulSpacing.s4) {
            Spacer()
            Text("app.name")
                .font(KursbulFont.title)
                .foregroundStyle(KursbulColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text("signedOut.tagline")
                .font(KursbulFont.body)
                .foregroundStyle(KursbulColor.muted)
                .multilineTextAlignment(.center)
            Spacer()
            Text("signedOut.comingSoon")
                .font(KursbulFont.small)
                .foregroundStyle(KursbulColor.muted)
                .multilineTextAlignment(.center)
        }
        .padding(KursbulSpacing.s5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KursbulColor.background)
    }
}
