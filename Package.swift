// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "IBooksCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "IBooksCore", targets: ["IBooksCore"])],
    targets: [
        .target(name: "IBooksCore"),
        .testTarget(name: "IBooksCoreTests", dependencies: ["IBooksCore"])
    ]
)
