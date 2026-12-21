// swift-tools-version: 5.9
// Genera dati di addestramento usando GLI STESSI agenti e le stesse regole dell'app
// (i file in Sources/distill sono collegamenti ai sorgenti dell'app, quindi i prompt non vanno mai fuori sincrono).
import PackageDescription

let package = Package(
    name: "distill",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "distill", path: "Sources/distill")]
)
