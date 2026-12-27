import KursbulKit
import SwiftUI

@main
struct KursbulApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appModel = AppModel.live()
    @State private var language = AppLanguage.shared
    @AppStorage(AppTheme.key) private var theme: AppTheme = .device

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .environment(\.locale, language.locale)
                .tint(KursbulColor.primary)
                .onChange(of: theme, initial: true) { theme.apply() }
                .task { await appModel.start() }
        }
    }
}
