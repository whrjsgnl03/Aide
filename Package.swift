// swift-tools-version:5.9
import PackageDescription

#if os(macOS)
// 맥: 앱 전체 (AideCore + 맥 앱)
let package = Package(
    name: "Aide",
    platforms: [.macOS(.v14)],
    targets: [
        // 내장 로컬 음성(Supertonic)용 ONNX Runtime C API 헤더 (라이브러리는 실행 중 불러온다)
        .target(name: "COnnxRuntime"),
        .target(name: "AideCore", dependencies: ["COnnxRuntime"]),
        // Objective-C 예외 잡기 (installTap 등)
        .target(name: "ObjCCatch"),
        .executableTarget(name: "Aide", dependencies: ["AideCore", "COnnxRuntime", "ObjCCatch"]),
        // 윈도우·리눅스판 두뇌 (맥에서도 빌드해 시험)
        .executableTarget(name: "aide-core", dependencies: ["AideCore"]),
        .testTarget(name: "AideCoreTests", dependencies: ["AideCore"], resources: [.copy("Fixtures")])
    ]
)
#else
// 윈도우·리눅스: OS 상관없는 두뇌(AideCore)와 그 테스트만. 암호는 CryptoKit 대신 swift-crypto.
// 계획: docs/superpowers/plans/2026-12-14-windows-linux.md
let package = Package(
    name: "Aide",
    dependencies: [.package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"5.0.0")],
    targets: [
        .target(name: "COnnxRuntime"),
        .target(name: "AideCore", dependencies: ["COnnxRuntime", .product(name: "Crypto", package: "swift-crypto")]),
        .executableTarget(name: "aide-core", dependencies: ["AideCore"]),
        .testTarget(name: "AideCoreTests", dependencies: ["AideCore", .product(name: "Crypto", package: "swift-crypto")],
                    resources: [.copy("Fixtures")])
    ]
)
#endif
