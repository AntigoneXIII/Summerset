// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Summerset",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Summerset",
            path: "Sources/Summerset",
            linkerSettings: [.linkedFramework("ServiceManagement")]
        )
    ]
)
