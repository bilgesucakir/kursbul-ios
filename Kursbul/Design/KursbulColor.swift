import SwiftUI

/// Colours from the asset catalog (light and dark), same values as the web `src/styles/tokens.css`.
/// Never write a colour literal in a view; add it to `Assets.xcassets` and here.
enum KursbulColor {
    /// Page background. Light #FFFFFF, dark #121519.
    static let background = Color("Background")
    /// Table headers, quiet areas. Light #F4F5F7, dark #0D1013.
    static let sunk = Color("Sunk")
    /// Panels, inputs. Light #FFFFFF, dark #1A1E24.
    static let surface = Color("Surface")
    /// Text. Light #1A1F26, dark #E8EBEF.
    static let ink = Color("Ink")
    /// Secondary text. Light #56606C, dark #A3ACB7.
    static let muted = Color("Muted")
    /// Decorative dividers. Light #DDE1E6, dark #2A3038.
    static let line = Color("Line")
    /// Borders of fields and checkboxes (3:1). Light #7D8691, dark #5F6873.
    static let control = Color("Control")
    /// Cobalt: actions, links, selected. Light #1F448C, dark #9DB8F0. Also the app's accent colour.
    static let primary = Color("AccentColor")
    /// Text on a primary button. Light #FFFFFF, dark #0E1F40.
    static let onPrimary = Color("OnPrimary")
    /// Current item, info message. Light #EAF0FA, dark #1C2A45.
    static let primarySoft = Color("PrimarySoft")
    /// Errors, deleting. Light #B3261E, dark #F2B8B5.
    static let error = Color("Error")
    /// Accepted, saved. Light #1B6E3A, dark #8FD19E.
    static let success = Color("Success")
    /// Warning text. Light #7A4F00, dark #E8C06A.
    static let warning = Color("Warning")
    /// Warning background. Light #FFF4DB, dark #33280F.
    static let warningSoft = Color("WarningSoft")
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
    /// Corner radius of buttons, fields and panels.
    static let radius: CGFloat = 4
    /// Minimum size of anything you tap (HIG).
    static let tapTarget: CGFloat = 44
}
