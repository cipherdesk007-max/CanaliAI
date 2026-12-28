// swift-tools-version: 5.9
import PackageDescription
// Prova del motore di disegno dell'app su un Mac: i file di Sources/bonsai sono quelli veri. Le altre due cartelle le fa prepara.py.
let p: [Target.Dependency] = [.product(name: "MLX", package: "mlx-swift"), .product(name: "Tokenizers", package: "swift-transformers")]
let package = Package(name: "ProvaDisegno", platforms: [.macOS("14.0")], products: ["bonsai", "bonsai512", "klein"].map { .executable(name: $0, targets: [$0]) },
    dependencies: [.package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.33.1"), .package(url: "https://github.com/huggingface/swift-transformers", exact: "1.4.0")],
    targets: ["bonsai", "bonsai512", "klein"].map { .executableTarget(name: $0, dependencies: p) })
