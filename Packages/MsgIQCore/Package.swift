// swift-tools-version:6.0
import PackageDescription

// MsgIQCore is the offline intelligence engine. It uses Foundation only, so it
// builds and is tested on Linux as well as on Apple platforms, and it is linked
// into the app, the SMS filter extension and the widgets.
let package = Package(
    name: "MsgIQCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [
        .library(name: "MsgIQCore", targets: ["MsgIQCore"]),
        .executable(name: "msgiq-bench", targets: ["msgiq-bench"]),
    ],
    targets: [
        .target(name: "MsgIQCore"),
        .executableTarget(name: "msgiq-bench", dependencies: ["MsgIQCore"]),
        .testTarget(name: "MsgIQCoreTests", dependencies: ["MsgIQCore"]),
    ],
    swiftLanguageModes: [.v5]
)
