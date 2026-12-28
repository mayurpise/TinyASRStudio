// swift-tools-version: 5.10
import Foundation
import PackageDescription

let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let nativeLibDir = "\(packageDir)/native/lib"

let package = Package(
    name: "TinyASRStudio",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "TinyASRStudio", targets: ["TinyASRStudio"]),
        .library(name: "CTinyASR", targets: ["CTinyASR"])
    ],
    targets: [
        .target(
            name: "CTinyASR",
            path: "Sources/CTinyASR",
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("include")
            ],
            linkerSettings: [
                .unsafeFlags(["-L\(nativeLibDir)"]),
                .linkedLibrary("tinyasr"),
                .linkedLibrary("z")
            ]
        ),
        .executableTarget(
            name: "TinyASRStudio",
            dependencies: ["CTinyASR"],
            path: "Sources/TinyASRStudio",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .testTarget(
            name: "TinyASRStudioTests",
            dependencies: ["TinyASRStudio"],
            path: "Tests/TinyASRStudioTests"
        )
    ]
)
