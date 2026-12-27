import KursbulKit
import SwiftUI

/// Design 3.0 colours from the asset catalog (light and dark), the values of the web `--d3-*` tokens (`src/styles/tokens.css`).
/// Never write a colour literal in a view; add it to `Assets.xcassets` and here.
enum KursbulColor {
    /// Page background.
    static let background = Color("Background")
    /// Cards and grouped rows.
    static let surface = Color("Surface")
    /// A card on a card.
    static let raised = Color("Raised")
    /// Fields and quiet areas.
    static let sunk = Color("Sunk")
    static let ink = Color("Ink")
    static let muted = Color("Muted")
    static let faint = Color("Faint")
    static let line = Color("Line")
    static let control = Color("Control")
    /// Links, icons and selected things; also the app's tint. Readable as text in both themes.
    static let primary = Color("AccentColor")
    /// The fill of a filled button, always with `onPrimary`. The same in both themes.
    static let action = Color("Action")
    static let onPrimary = Color("OnPrimary")
    /// Tinted labels and quiet buttons.
    static let primarySoft = Color("PrimarySoft")
    static let error = Color("Error")
    static let success = Color("Success")
    static let warning = Color("Warning")
    static let warningSoft = Color("WarningSoft")
    /// The heart of a saved course.
    static let saved = Color("Saved")
    /// The navy head behind the navigation bar, the same in both themes. Text on it is white.
    static let band = Color("Band")
    /// Text on a course type colour (never white).
    static let onType = Color("OnType")
}

/// Course types: the colour is a fill with `onType` on it, and the type or branch is always written too.
extension CourseType {
    var color: Color {
        switch self {
        case .sports: Color("TypeSports")
        case .art: Color("TypeArt")
        case .music: Color("TypeMusic")
        case .craftsHobbies: Color("TypeCrafts")
        case .education: Color("TypeEducation")
        case .unknown: KursbulColor.sunk
        }
    }

    var systemImage: String {
        switch self {
        case .sports: "volleyball"
        case .art: "paintbrush.pointed"
        case .music: "music.note"
        case .craftsHobbies: "scissors"
        case .education: "book"
        case .unknown: "questionmark"
        }
    }
}

/// Spacing steps and shapes from `tokens.css`.
enum KursbulSpacing {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 24
    static let s6: CGFloat = 32
    static let s7: CGFloat = 48
    /// Corners of our own cards.
    static let radius: CGFloat = 16
    /// Corners of the square with a kurum's logo or initials.
    static let logoRadius: CGFloat = 14
    static let logo: CGFloat = 52
    /// Minimum size of anything you tap (HIG).
    static let tapTarget: CGFloat = 44
    /// The five-colour stripe at the foot of the navy band (web `--d3-h-stripe`).
    static let stripe: CGFloat = 6
    /// How far the first card rises over the band (web `--d3-overlap-phone`).
    static let overlap: CGFloat = 44
}
