import SwiftUI

// The frame of the signed-out pages (Giriş yap, Kayıt ol, Şifremi unuttum): a navy head and one card rising over it, as on the web.
// Every field and button in the card has the same round shape.

struct AuthPage<Card: View, Footer: View>: View {
    let lead: LocalizedStringKey
    /// Giriş yap: the large wordmark is the page's heading. The others show it smaller under their title.
    var isStart = false
    @ViewBuilder let card: Card
    @ViewBuilder let footer: Footer

    /// How far the card rises over the navy head.
    private let overlap = KursbulSpacing.overlap

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    head
                    VStack(alignment: .leading, spacing: KursbulSpacing.s3) { card }
                        .padding(KursbulSpacing.s5)
                        .frame(maxWidth: .infinity)
                        .background(KursbulColor.surface, in: RoundedRectangle(cornerRadius: KursbulSpacing.s6, style: .continuous))
                        .padding(.horizontal, KursbulSpacing.s4)
                        .padding(.top, -overlap)
                    footer
                }
                .padding(.bottom, KursbulSpacing.s4)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(KursbulColor.background)
        .navyBar()
    }

    private var head: some View {
        VStack(spacing: KursbulSpacing.s3) {
            Wordmark(size: isStart ? 44 : 34, onBand: true).accessibilityAddTraits(isStart ? .isHeader : [])
            Text(lead)
                .font(KursbulFont.body)
                .foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, KursbulSpacing.s5)
        .padding(.top, isStart ? KursbulSpacing.s4 : KursbulSpacing.s2)
        .padding(.bottom, overlap + KursbulSpacing.s5)
        .overlay(alignment: .bottom) { TypeStripe() }
        // Goes on far above, so pulling the page down shows no gap under the navigation bar.
        .background(KursbulColor.band.padding(.top, -1000))
    }
}

extension View {
    /// The round box of one field in an `AuthPage`.
    func authField() -> some View {
        font(KursbulFont.body)
            .foregroundStyle(KursbulColor.ink)
            .padding(.horizontal, KursbulSpacing.s4)
            .padding(.vertical, KursbulSpacing.s2)
            .frame(maxWidth: .infinity, minHeight: AuthShape.height, alignment: .leading)
            .background(KursbulColor.sunk, in: AuthShape.shape)
    }

    /// White button of Google and Apple: the same shape and border.
    func providerButton() -> some View {
        clipShape(AuthShape.shape)
            .overlay(AuthShape.shape.strokeBorder(KursbulColor.control, lineWidth: 1))
    }
}

enum AuthShape {
    static let height: CGFloat = 50
    static let shape = RoundedRectangle(cornerRadius: height / 2, style: .continuous)
}

/// The placeholder of a field, readable on the field colour.
func fieldPrompt(_ key: LocalizedStringKey) -> Text {
    Text(key).foregroundStyle(KursbulColor.muted)
}

/// The problem of the field above it.
struct FieldProblem: View {
    let text: LocalizedStringResource?

    var body: some View {
        if let text {
            // As plain text: an example address in a message must not turn into a link.
            Text(verbatim: String(localized: text))
                .font(KursbulFont.small)
                .foregroundStyle(KursbulColor.error)
                .padding(.horizontal, KursbulSpacing.s4)
        }
    }
}

/// The one filled button of an `AuthPage`.
struct AuthSubmitButton: View {
    let title: LocalizedStringKey
    let isWorking: Bool
    let action: () async -> Void

    init(_ title: LocalizedStringKey, isWorking: Bool, action: @escaping () async -> Void) {
        self.title = title
        self.isWorking = isWorking
        self.action = action
    }

    var body: some View {
        Button { Task { await action() } } label: {
            Group {
                if isWorking { ProgressView() } else { Text(title).font(KursbulFont.button) }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(KursbulColor.action)
        .disabled(isWorking)
    }
}
