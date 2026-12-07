// swift-tools-version: 6.0
// Pure logic shared by the app: API client, auth session, models, validation.
// No SwiftUI, UIKit or Security imports, so it builds and tests on Windows and Linux too.
import PackageDescription

let package = Package(
    name: "KursbulKit",
    defaultLocalization: "tr",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "KursbulKit", targets: ["KursbulKit"]),
    ],
    targets: [
        .target(name: "KursbulKit"),
        .testTarget(name: "KursbulKitTests", dependencies: ["KursbulKit"]),
    ],
    swiftLanguageModes: [.v6]
)
