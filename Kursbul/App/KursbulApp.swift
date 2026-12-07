import KursbulKit
import SwiftUI

@main
struct KursbulApp: App {
    @State private var appModel = AppModel.live()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .tint(KursbulColor.primary)
                .task { await appModel.start() }
        }
    }
}
