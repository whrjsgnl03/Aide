// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Aide",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "AideCore"),
        .executableTarget(name: "Aide", dependencies: ["AideCore"]),
        .testTarget(name: "AideCoreTests", dependencies: ["AideCore"], resources: [.copy("Fixtures")])
    ]
)
