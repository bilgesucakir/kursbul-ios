import SwiftUI

/// Figtree with Dynamic Type, for our own content. Native controls (navigation bar, tab bar, buttons, pickers) keep the system font
/// (hybrid design, owner 2026-12-27).
enum KursbulFont {
    /// Page title inside the content.
    static let title = Font.custom("Figtree-Black", size: 30, relativeTo: .title)
    /// Section heading.
    static let section = Font.custom("Figtree-ExtraBold", size: 20, relativeTo: .title3)
    /// Name of a course, a kurum, a person in a list.
    static let item = Font.custom("Figtree-Bold", size: 17, relativeTo: .headline)
    static let body = Font.custom("Figtree-Regular", size: 17, relativeTo: .body)
    static let button = Font.custom("Figtree-SemiBold", size: 17, relativeTo: .body)
    /// Facts under a name.
    static let small = Font.custom("Figtree-Regular", size: 15, relativeTo: .subheadline)
    static let smallStrong = Font.custom("Figtree-Bold", size: 15, relativeTo: .subheadline)
    /// Labels on a tint.
    static let label = Font.custom("Figtree-Bold", size: 13, relativeTo: .footnote)
}
