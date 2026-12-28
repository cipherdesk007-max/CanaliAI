// swift-tools-version: 5.9
import PackageDescription
// Prova dell'AI che scolpisce su un Mac: i file di Sources/scultura sono quelli dell'app (li ricopia aggiorna.py), piu' Finti.swift e main.swift.
let package = Package(name: "ProvaScultura", platforms: [.macOS("15.0")],
    dependencies: [.package(url: "https://github.com/ml-explore/mlx-swift", exact: "0.33.1")],
    targets: [.executableTarget(name: "scultura", dependencies: [.product(name: "MLX", package: "mlx-swift")])])
