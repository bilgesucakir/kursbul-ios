import KursbulKit
import SwiftUI

@main
struct KursbulApp: App {
    @State private var appModel = AppModel.live()
    @AppStorage(AppTheme.key) private var theme: AppTheme = .device

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .tint(KursbulColor.primary)
                .onChange(of: theme, initial: true) { theme.apply() }
                .task { await appModel.start() }
        }
    }
}
