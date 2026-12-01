// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "SystemRing",
    platforms: [.macOS("15.0")],
    targets: [
        .target(name: "PadSensor", publicHeadersPath: "include", linkerSettings: [.linkedFramework("CoreFoundation")]),
        .executableTarget(name: "SystemRing", dependencies: ["PadSensor"], exclude: ["Shaders"],
                          resources: [.process("Artwork")], plugins: ["GlassShaderCompiler"]),
        .plugin(name: "GlassShaderCompiler", capability: .buildTool()),
        .testTarget(name: "SystemRingTests", dependencies: ["SystemRing"])
    ]
)
