// swift-tools-version:5.9
// Pure playback logic for Music App, kept free of UIKit and WebKit so it is tested on Linux.
import PackageDescription

let package = Package(
    name: "MusicCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MusicCore", targets: ["MusicCore"])],
    targets: [
        .target(name: "MusicCore"),
        // Fixtures: anonymous YouTube Music API responses, trimmed (menus and tracking removed).
        .testTarget(name: "MusicCoreTests", dependencies: ["MusicCore"], resources: [.copy("Fixtures")]),
    ]
)
