// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KitchenMateKit",
    platforms: [.iOS("27.0")],
    products: [.library(name: "KitchenMateKit", targets: ["KitchenMateKit"])],
    dependencies: [.package(url: "https://github.com/supabase/supabase-swift", from: "2.0.0")],
    targets: [
        .target(name: "KitchenMateKit", dependencies: [.product(name: "Supabase", package: "supabase-swift")]),
        .testTarget(name: "KitchenMateKitTests", dependencies: ["KitchenMateKit"]),
    ]
)
