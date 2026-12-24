// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TKTerminalGrid",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", revision: "2ac12e98beadedc67cd56e622285a38f369075b8")
    ],
    targets: [
        .executableTarget(name: "Grid", dependencies: ["SwiftTerm"]),
        .testTarget(name: "GridTests", dependencies: ["Grid"])
    ],
    swiftLanguageModes: [.v5]
)
