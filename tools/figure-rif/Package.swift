// swift-tools-version: 5.9
import PackageDescription
// Il motore di disegno dell'app su un Mac, con una foto da guardare. Sources/rif lo riempie prepara.py coi file veri.
let package = Package(name: "ProvaRif", platforms: [.macOS("15.0")], products: [.executable(name: "rif", targets: ["rif"])],
    dependencies: [.package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.33.1"), .package(url: "https://github.com/huggingface/swift-transformers", exact: "1.4.0")],
    targets: [.executableTarget(name: "rif", dependencies: [.product(name: "MLX", package: "mlx-swift"), .product(name: "Tokenizers", package: "swift-transformers")])])
