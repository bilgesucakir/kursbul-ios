import SwiftUI
import UIKit

/// Alegreya Sans with Dynamic Type. Every font scales with the text style it is `relativeTo`.
/// Until the .ttf files are in `Resources/Fonts` (see the README there) the system font of the same
/// text style is used, so the app works without them.
///
/// Alegreya Sans looks small, so sizes are a little above the system defaults (the web base is 18 px).
enum KursbulFont {
    private static let regular = "AlegreyaSans-Regular"
    private static let medium = "AlegreyaSans-Medium"
    private static let bold = "AlegreyaSans-Bold"

    /// Page title (web `--fs-title`).
    static let title = font(bold, size: 34, relativeTo: .largeTitle, fallbackWeight: .bold)
    /// Section heading (web `--fs-section`).
    static let section = font(bold, size: 26, relativeTo: .title2, fallbackWeight: .bold)
    /// List item title (web `--fs-item`).
    static let item = font(medium, size: 21, relativeTo: .headline, fallbackWeight: .semibold)
    /// Running text.
    static let body = font(regular, size: 19, relativeTo: .body, fallbackWeight: .regular)
    /// Button labels.
    static let button = font(medium, size: 19, relativeTo: .body, fallbackWeight: .semibold)
    /// Notes, captions (web `--fs-small`).
    static let small = font(regular, size: 16, relativeTo: .footnote, fallbackWeight: .regular)

    private static func font(_ name: String, size: CGFloat, relativeTo style: Font.TextStyle,
                             fallbackWeight: Font.Weight) -> Font {
        if UIFont(name: name, size: size) != nil {
            return .custom(name, size: size, relativeTo: style)
        }
        return .system(style, weight: fallbackWeight)
    }
}
