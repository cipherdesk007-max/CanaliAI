// swift-tools-version: 5.9
import PackageDescription

// ONNX Runtime 1.24.2 di Microsoft (MIT) per iPhone. Da dove viene ogni file: LEGGIMI.md.
let package = Package(
    name: "OnnxRuntime",
    platforms: [.iOS(.v16)],
    products: [.library(name: "OnnxRuntimeBindings", type: .static, targets: ["OnnxRuntimeBindings"])],
    targets: [
        .target(
            name: "OnnxRuntimeBindings",
            dependencies: ["onnxruntime"],
            cxxSettings: [.define("SPM_BUILD")],
            linkerSettings: [.linkedLibrary("c++"), .linkedFramework("CoreML"), .linkedFramework("Accelerate"), .linkedFramework("Foundation")]
        ),
        .binaryTarget(name: "onnxruntime", path: "onnxruntime.xcframework"),
    ],
    cxxLanguageStandard: .cxx20
)
