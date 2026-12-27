import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Prende da un file di video pochi fotogrammi dove l'immagine cambia. Una passata su quadretti 12 x 20 in memoria, poi solo quelli scelti in JPEG.
enum FotogrammiTutorial {
    static let lato = 768      // si devono leggere i tasti
    struct Fermo: LocalizedError { var errorDescription: String? }

    /// La chiama MediaFiles.video: dopo, il file del video non c'e' piu'. Se qualcosa va storto restano i fotogrammi di prima.
    static func tieni(_ asset: AVURLAsset, _ id: UUID, durata: Double) async {
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 120, height: 120)
        let passo = max(0.5, durata / 360), larga = CMTime(seconds: passo / 3, preferredTimescale: 600)
        g.requestedTimeToleranceBefore = larga; g.requestedTimeToleranceAfter = larga
        var q: [QuadroTutorial] = []
        for await r in g.images(for: stride(from: 0, to: durata, by: passo).map { CMTime(seconds: $0, preferredTimescale: 600) }) {
            if Task.isCancelled { return }
            guard case .success(_, let img, let vero) = r, let b = grigi(img) else { continue }
            q.append(.init(t: vero.seconds, grigi: b))
        }
        let f = AVAssetImageGenerator(asset: asset)
        f.appliesPreferredTrackTransform = true
        f.maximumSize = CGSize(width: lato, height: lato)
        f.requestedTimeToleranceBefore = CMTime(seconds: 0.15, preferredTimescale: 600); f.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
        for (i, t) in Tutorial.tempi(q.sorted { $0.t < $1.t }, durata: durata).enumerated() {
            if Task.isCancelled { return }
            guard let img = try? await f.image(at: CMTime(seconds: t, preferredTimescale: 600)).image,
                  let d = CGImageDestinationCreateWithURL(MediaFiles.url(Tutorial.nomeFile(id, i, t)) as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(d, img, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
            CGImageDestinationFinalize(d)
        }
    }
    static func togli(_ id: UUID) { for x in Tutorial.tenuti(id, docs: MediaFiles.docs) { try? FileManager.default.removeItem(at: MediaFiles.url(x.file)) } }

    private static func grigi(_ i: CGImage) -> [UInt8]? {
        var b = [UInt8](repeating: 0, count: Tutorial.colonne * Tutorial.righe)
        let ok = b.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: Tutorial.colonne, height: Tutorial.righe, bitsPerComponent: 8, bytesPerRow: Tutorial.colonne, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(i, in: CGRect(x: 0, y: 0, width: Tutorial.colonne, height: Tutorial.righe)); return true
        }
        return ok ? b : nil
    }

    /// Prima di ogni fotogramma: batteria, caldo, e un respiro. Troppo caldo dopo l'attesa = ci si ferma.
    static func respira(_ i: Int) async throws {
        try await RitmoVivo.pronto()
        if i > 0 { try await PassoAI.$lungo.withValue(true) { try await RitmoVivo.riposa() } }
        if Livelli.calore == .caldo { try await Task.sleep(nanoseconds: 20_000_000_000) }
        if Livelli.calore == .critico { throw Fermo(errorDescription: "il telefono e' troppo caldo.") }
    }

    /// Una risposta piccola di un archivio (la licenza), non un video.
    static func pagina(_ u: URL) async -> Data? {
        var r = URLRequest(url: u, timeoutInterval: 20); r.setValue("CanaliAI/1.0", forHTTPHeaderField: "User-Agent")
        guard let (d, h) = try? await URLSession.shared.data(for: r), (h as? HTTPURLResponse)?.statusCode == 200, d.count < 4_000_000 else { return nil }
        return d
    }
    /// Il file intero in una cartella temporanea, poi solo i fotogrammi: il video si cancella subito.
    static func scarica(_ u: URL) async throws -> ChatMedia {
        var t = URLRequest(url: u, timeoutInterval: 30); t.httpMethod = "HEAD"
        let (_, capo) = try await URLSession.shared.data(for: t)
        guard capo.expectedContentLength > 0, capo.expectedContentLength <= Int64(VideoLibero.tetto) else { throw Fermo(errorDescription: "e' troppo grande (al massimo 150 MB), o il sito non dice quanto pesa.") }
        let (file, r) = try await URLSession.shared.download(for: URLRequest(url: u, timeoutInterval: 120))
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(u.pathExtension)
        defer { try? FileManager.default.removeItem(at: file); try? FileManager.default.removeItem(at: dest) }
        guard (r as? HTTPURLResponse)?.statusCode == 200, let fine = r.url, ReteFonti.pubblico(fine) != nil, (r.mimeType ?? "").hasPrefix("video/") else { throw Fermo(errorDescription: "il sito non manda un video.") }
        try FileManager.default.moveItem(at: file, to: dest)
        return try await MediaFiles.video(dest)
    }
}
