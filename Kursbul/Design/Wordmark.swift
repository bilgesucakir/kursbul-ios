import SwiftUI

/// The Kursbul wordmark as on the web (`.brand` in `kursbul-vue-ui/src/styles/main.css`): lowercase, heavy,
/// tight letter spacing; "kurs" in ink and "bul" in the primary blue, in both themes. A brand name, not translated.
struct Wordmark: View {
    var size: CGFloat = 44

    var body: some View {
        (Text(verbatim: "kurs").foregroundStyle(KursbulColor.ink) + Text(verbatim: "bul").foregroundStyle(KursbulColor.primary))
            .font(.system(size: size, weight: .heavy))
            .tracking(-0.03 * size)
            .accessibilityLabel(Text(verbatim: "kursbul"))
    }
}
