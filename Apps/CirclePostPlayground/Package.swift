// swift-tools-version: 6.4
// CirclePost Playground: a macOS app that runs the local CirclePost server and
// two to eight participants in one process. Local development only, no
// conformance claim.
//
// The server and the SDK come by URL. The Rust core inside the SDK is published
// for Apple systems only, so Linux builds the SDK from its sources: run
// Scripts/linux-sdk.sh there first. It uses the same commit.
//
// PlaygroundKit builds and is tested on Linux too. The app is macOS only.
import PackageDescription

// The state of the SDK and the server that this app uses. Linux and
// Scripts/record-scenarios.sh read these two lines too.
let sdkCommit = "9b524507b1f64a3c6e7055531d5a7f4335db61a7"
let serverCommit = "274864fadfbf8b6a8c5792153d9d494b470bdf43"

let crypto: Target.Dependency = .product(name: "Crypto", package: "swift-crypto")

#if os(macOS)
let core: Target.Dependency = .product(name: "CirclePost", package: "CirclePost-SDK")
let chat: Target.Dependency = .product(name: "CirclePostChat", package: "CirclePost-SDK")
let sdkPackage: [Package.Dependency] = [.package(url: "https://github.com/ThorFuchs/CirclePost-SDK.git", revision: sdkCommit)]
var targets: [Target] = [
    .executableTarget(name: "CirclePostPlayground", dependencies: ["PlaygroundKit"]),
]
#else
let sdk = "Dependencies/CirclePost-SDK"
let core: Target.Dependency = "CirclePost"
let chat: Target.Dependency = "CircleChatKit"
let sdkPackage: [Package.Dependency] = []
var targets: [Target] = [
    // The SDK's own sources, as in rust/circlepost-ffi/swift-smoke.
    .systemLibrary(name: "circlepost_ffiFFI", path: "\(sdk)/rust/circlepost-ffi/swift-smoke/Sources/circlepost_ffiFFI"),
    .target(
        name: "CirclePost", dependencies: ["circlepost_ffiFFI", crypto], path: "\(sdk)/Sources/CirclePost",
        linkerSettings: [
            .unsafeFlags(["-L\(Context.packageDirectory)/Dependencies/lib"]),
            .linkedLibrary("circlepost_ffi"),
        ]
    ),
    .target(name: "CircleChatKit", dependencies: ["CirclePost", crypto], path: "\(sdk)/Sources/CircleChatKit"),
]
#endif
targets += [
    .target(
        name: "PlaygroundKit",
        dependencies: [core, chat, .product(name: "CircleMonitorKit", package: "CirclePost-Server")]
    ),
    .testTarget(name: "PlaygroundKitTests", dependencies: ["PlaygroundKit"]),
]

let package = Package(
    name: "CirclePostPlayground",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    dependencies: sdkPackage + [
        .package(url: "https://github.com/ThorFuchs/CirclePost-Server.git", revision: serverCommit),
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0" ..< "6.0.0"),
    ],
    targets: targets
)
