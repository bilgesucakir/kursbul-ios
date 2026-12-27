import KursbulKit
import SwiftUI
import UIKit

// Görünüm (web and Android: Dil and Tema). The theme is kept on this phone; the language of an app is iOS's own setting.

enum AppTheme: String, CaseIterable {
    case device, dark, light

    static let key = "appearance.theme"

    var title: LocalizedStringKey {
        switch self {
        case .device: "appearance.device"
        case .dark: "appearance.dark"
        case .light: "appearance.light"
        }
    }

    /// Set on the windows, so an open sheet and every page follow at once, also back to the phone's own.
    @MainActor func apply() {
        let style: UIUserInterfaceStyle = switch self {
        case .device: .unspecified
        case .dark: .dark
        case .light: .light
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}

struct AppearanceSection: View {
    @AppStorage(AppTheme.key) private var theme: AppTheme = .device
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            Picker(selection: $theme) {
                ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: { MenuLabel("appearance.theme", symbol: "circle.lefthalf.filled", color: CourseType.education.color) }
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                HStack {
                    MenuLabel("appearance.language", symbol: "globe", color: CourseType.sports.color)
                    Spacer(minLength: KursbulSpacing.s2)
                    Text("appearance.languageName").foregroundStyle(KursbulColor.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("appearance.language.hint"))
        } header: { SectionHeading("appearance.title") }
    }
}
