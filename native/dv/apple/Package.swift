// swift-tools-version: 6.1
import PackageDescription

let package = Package(
  name: "PlezyNGDVRuntime",
  platforms: [.macOS(.v15), .iOS(.v18), .tvOS(.v18)],
  // The build driver owns the final dynamic framework and its two C exports.
  // Linking this implementation statically into that framework lets the linker
  // discard unreachable Aether APIs without exporting their entire Swift ABI.
  // The shared DVRuntimeAPI and FFmpeg dependencies remain separate dylibs.
  products: [
    .library(
      name: "PlezyNGDVRuntimeImplementation", type: .static,
      targets: ["PlezyNGDVRuntimeImplementation"])
  ],
  dependencies: [
    .package(path: "../../../shared/apple/DVRuntimeAPI"),
    // This trait is always built into the shipped runtime. Settings controls
    // LoadOptions.preferDualLayerDolbyVision; users never need a custom build.
    .package(
      url: "https://github.com/superuser404notfound/AetherEngine.git",
      revision: "e6f785a96ab68336966f8d01305d289f87b59752",
      traits: ["DualLayerDolbyVision"]
    ),
  ],
  targets: [
    .target(
      name: "PlezyNGDVRuntimeImplementation",
      dependencies: [
        .product(name: "PlezyNGDVRuntimeAPI", package: "DVRuntimeAPI"),
        .product(name: "AetherEngine", package: "AetherEngine"),
      ],
      path: "Sources/PlezyNGDVRuntime")
  ],
  swiftLanguageModes: [.v5]
)
