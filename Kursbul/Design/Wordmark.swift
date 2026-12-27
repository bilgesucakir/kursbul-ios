import SwiftUI

/// The Kursbul wordmark as on the web (`.brand` in `kursbul-vue-ui/src/styles/main.css`): lowercase, heavy,
/// tight letter spacing; "kurs" in ink and "bul" in the primary blue, in both themes. A brand name, not translated.
struct Wordmark: View {
    var size: CGFloat = 44
    /// On the navy head: white and the light blue of the course type Eğitim.
    var onBand = false

    var body: some View {
        (Text(verbatim: "kurs").foregroundStyle(onBand ? .white : KursbulColor.ink) + Text(verbatim: "bul").foregroundStyle(onBand ? Color("TypeEducation") : KursbulColor.primary))
            .font(.custom("Figtree-Black", size: size))
            .tracking(-0.03 * size)
            .accessibilityLabel(Text(verbatim: "kursbul"))
    }
}
