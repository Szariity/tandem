// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TandemCore",
    products: [
        .library(name: "TandemCore", targets: ["TandemCore"]),
    ],
    targets: [
        .target(name: "TandemCore"),
        .testTarget(name: "TandemCoreTests", dependencies: ["TandemCore"]),
    ]
)
