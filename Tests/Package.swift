// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "MilieuTests",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "t_milieu",
            targets: ["MilieuTestFlows"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-tooling/TestFlows.git", branch: "master"),
        .package(path: ".."),
        .package(url: "https://github.com/swift-lco/Writers.git", branch: "master"),
    ],
    targets: [
        .executableTarget(
            name: "MilieuTestFlows",
            dependencies: [
                .product(name: "Milieu", package: "Milieu"),
                .product(name: "Writers", package: "Writers"),
                .product(name: "TestFlows", package: "TestFlows"),
            ]
        ),
    ]
)
