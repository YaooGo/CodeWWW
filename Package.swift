// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CodeWWW",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "CodeWWW", targets: ["CodeWWW"])],
    targets: [
        .executableTarget(name: "CodeWWW"),
        .testTarget(name: "CodeWWWTests", dependencies: ["CodeWWW"])
    ]
)
