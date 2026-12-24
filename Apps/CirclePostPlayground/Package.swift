// swift-tools-version: 6.4
// CirclePost Playground: a macOS app that runs the local CirclePost server and
// two to eight participants in one process. Local development only, no
// conformance claim.
//
// Run Scripts/bootstrap.sh first. It puts the SDK and the server at the
// commits in pins.json into Dependencies/, with the SDK's Rust core as a
// static library. The SDK has no published binary yet, and SwiftPM cannot
// take a package from a subdirectory of a repository by URL. Once both are
// solved, ordinary package dependencies replace this.
//
// PlaygroundKit builds and is tested on Linux too. The app is macOS only.
import PackageDescription

let sdk = "Dependencies/CirclePost-SDK"
let crypto: Target.Dependency = .product(name: "Crypto", package: "swift-crypto")

var targets: [Target] = [
    // The SDK's own sources, as in rust/circlepost-ffi/swift-smoke.
    .systemLibrary(name: "circlepost_ffiFFI", path: "\(sdk)/rust/circlepost-ffi/swift-smoke/Sources/circlepost_ffiFFI"),
    .target(
        name: "CirclePost", dependencies: ["circlepost_ffiFFI", crypto], path: "\(sdk)/Sources/CirclePost",
        linkerSettings: [
            .unsafeFlags(["-L\(Context.packageDirectory)/Dependencies/lib"]),
            .linkedLibrary("circlepost_ffi"),
            // On Apple the Rust core uses the SQLite of the system (SDK-D23).
            .linkedLibrary("sqlite3", .when(platforms: [.macOS])),
        ]
    ),
    .target(name: "CircleChatKit", dependencies: ["CirclePost", crypto], path: "\(sdk)/Sources/CircleChatKit"),

    .target(
        name: "PlaygroundKit",
        dependencies: ["CirclePost", "CircleChatKit", .product(name: "CircleMonitorKit", package: "monitor")]
    ),
    .testTarget(name: "PlaygroundKitTests", dependencies: ["PlaygroundKit"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "CirclePostPlayground", dependencies: ["PlaygroundKit"]))
#endif

let package = Package(
    name: "CirclePostPlayground",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: "Dependencies/CirclePost-Server/monitor"),
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0" ..< "6.0.0"),
    ],
    targets: targets
)
