// swift-tools-version: 5.9
import PackageDescription
// Il disegnatore vero dell'app su un Mac. Sources/posti lo riempie prepara.py coi file veri.
let package = Package(name: "ProvaPosti", platforms: [.macOS("15.0")], products: [.executable(name: "posti", targets: ["posti"])],
    dependencies: [.package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.33.1"), .package(url: "https://github.com/huggingface/swift-transformers", exact: "1.4.0")],
    targets: [.executableTarget(name: "posti", dependencies: [.product(name: "MLX", package: "mlx-swift"), .product(name: "Tokenizers", package: "swift-transformers")])])
