// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Lowlight",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Lowlight",
            path: "Sources/Lowlight",
            linkerSettings: [.linkedFramework("ServiceManagement")]
        )
    ]
)
