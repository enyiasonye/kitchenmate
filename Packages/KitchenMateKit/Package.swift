// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KitchenMateKit",
    platforms: [.iOS("27.0")],
    products: [.library(name: "KitchenMateKit", targets: ["KitchenMateKit"])],
    targets: [
        .target(name: "KitchenMateKit"),
        .testTarget(name: "KitchenMateKitTests", dependencies: ["KitchenMateKit"]),
    ]
)
