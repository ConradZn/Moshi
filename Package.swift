// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Moshi",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Moshi", targets: ["Moshi"])
    ],
    targets: [
        .executableTarget(
            name: "Moshi",
            path: "Sources/Moshi",
            linkerSettings: [
                .linkedFramework("Carbon")
            ]
        )
    ]
)
