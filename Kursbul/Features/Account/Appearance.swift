import KursbulKit
import SwiftUI
import UIKit

// Görünüm (web and Android: Dil and Tema). Both are kept on this phone and change at once.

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

extension AppLanguage.Choice {
    /// A language is written in itself, so it can be found from any other.
    var title: Text {
        switch self {
        case .device: Text("appearance.device")
        case .tr: Text(verbatim: "Türkçe")
        case .en: Text(verbatim: "English")
        }
    }
}

struct AppearanceSection: View {
    @AppStorage(AppTheme.key) private var theme: AppTheme = .device
    @State private var language = AppLanguage.shared

    var body: some View {
        Section {
            Picker(selection: $theme) {
                ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: { MenuLabel("appearance.theme", symbol: "circle.lefthalf.filled", color: CourseType.education.color) }
            Picker(selection: Binding { language.choice } set: { language.choose($0) }) {
                ForEach(AppLanguage.Choice.allCases, id: \.self) { $0.title.tag($0) }
            } label: { MenuLabel("appearance.language", symbol: "globe", color: CourseType.sports.color) }
        } header: { SectionHeading("appearance.title") }
    }
}
