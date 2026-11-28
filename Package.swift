// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "QuickEpubCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "QuickEpubCore", targets: ["QuickEpubCore"])],
    dependencies: [.package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")],
    targets: [
        .target(name: "QuickEpubCore", dependencies: ["ZIPFoundation"]),
        .testTarget(name: "QuickEpubCoreTests", dependencies: ["QuickEpubCore", "ZIPFoundation"])
    ]
)
