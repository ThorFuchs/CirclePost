// swift-tools-version: 6.4
// CirclePost Playground: a macOS app that runs the local CirclePost server and
// two to eight participants in one process. Local development only, no
// conformance claim.
//
// The SDK and the server are packages by version. The SDK's package has its
// Rust core only for Apple systems. On Linux, where PlaygroundKit is tested,
// Scripts/bootstrap.sh therefore fetches the sources of the same version into
// Dependencies/ and builds the core.
import PackageDescription

let sdk: Version = "0.1.0"
let server: Version = "0.1.0"
let crypto: Target.Dependency = .product(name: "Crypto", package: "swift-crypto")

#if os(macOS)
let packages: [Package.Dependency] = [.package(url: "https://github.com/ThorFuchs/CirclePost-SDK.git", exact: sdk)]
let circlePost: [Target.Dependency] = [
    .product(name: "CirclePost", package: "CirclePost-SDK"),
    .product(name: "CirclePostChat", package: "CirclePost-SDK"),
]
let system: [Target] = [
    .executableTarget(name: "CirclePostPlayground", dependencies: ["PlaygroundKit"])
]
#else
let packages: [Package.Dependency] = []
let sources = "Dependencies/CirclePost-SDK"
let circlePost: [Target.Dependency] = ["CirclePost", "CircleChatKit"]
let system: [Target] = [
    // As in rust/circlepost-ffi/swift-smoke of the SDK.
    .systemLibrary(name: "circlepost_ffiFFI", path: "\(sources)/rust/circlepost-ffi/swift-smoke/Sources/circlepost_ffiFFI"),
    .target(
        name: "CirclePost", dependencies: ["circlepost_ffiFFI", crypto], path: "\(sources)/Sources/CirclePost",
        linkerSettings: [
            .unsafeFlags(["-L\(Context.packageDirectory)/Dependencies/lib"]),
            .linkedLibrary("circlepost_ffi"),
        ]
    ),
    .target(name: "CircleChatKit", dependencies: ["CirclePost", crypto], path: "\(sources)/Sources/CircleChatKit"),
]
#endif

let package = Package(
    name: "CirclePostPlayground",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    dependencies: packages + [
        .package(url: "https://github.com/ThorFuchs/CirclePost-Server.git", revision: "274864fadfbf8b6a8c5792153d9d494b470bdf43"),
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0" ..< "6.0.0"),
    ],
    targets: system + [
        .target(
            name: "PlaygroundKit",
            dependencies: circlePost + [.product(name: "CircleMonitorKit", package: "CirclePost-Server")]
        ),
        .testTarget(name: "PlaygroundKitTests", dependencies: ["PlaygroundKit"]),
    ]
)
