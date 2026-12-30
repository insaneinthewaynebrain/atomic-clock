// swift-tools-version: 6.0
import PackageDescription

// Everything the iPhone app knows about watches that isn't a screen: no UI, no Apple-only frameworks,
// so it builds and is tested on Linux as well as in Xcode.
let package = Package(
    name: "WatchCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WatchCore", targets: ["WatchCore"])],
    targets: [
        .target(name: "WatchCore"),
        .testTarget(name: "WatchCoreTests", dependencies: ["WatchCore"], resources: [.copy("Fixtures")]),
    ]
)
