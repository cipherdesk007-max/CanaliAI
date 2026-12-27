import AVFoundation
import CoreTransferable
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Una foto o un video mandati in chat. Del video si tengono solo l'anteprima e pochi fotogrammi: e' quello che l'AI
/// guarda, e l'originale resta dov'era senza occupare altro spazio. I percorsi sono dentro Documents.
struct ChatMedia: Codable, Hashable, Identifiable {
    var id = UUID()
    var video: Bool
    var anteprima: String
    var fotogrammi: [String]
    var secondi: Double? = nil
    /// Come sono fatte le sue scene (solo misure): serve per "fanne uno cosi'".
    var visione: Visione? = nil
    var verticale: Bool? = nil

    var descrizione: String {
        guard video else { return "una foto" }
        return "un video di \(max(1, Int((secondi ?? 0).rounded()))) secondi (\(fotogrammi.count) fotogrammi in ordine)"
    }
}

/// Prepara foto e video per l'AI: dritti, ridotti e salvati in Documents/Esempi.
enum MediaFiles {
    /// Lato lungo delle immagini per l'AI: circa 200 "parole" l'una per il modello, abbastanza per stile e colori.
    static let latoAI = 448
    static let latoAnteprima = 1280
    /// Immagini guardate insieme al massimo: di piu' non entrano nella memoria del telefono.
    static let massimo = 6

    enum Errore: LocalizedError {
        case illeggibile, video
        var errorDescription: String? {
            switch self {
            case .illeggibile: return "Non riesco ad aprire questa immagine."
            case .video: return "Non riesco ad aprire questo video (formato non supportato o protetto)."
            }
        }
    }

    static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static func url(_ percorso: String) -> URL { docs.appendingPathComponent(percorso) }

    private static func nuovo(_ fine: String) throws -> String {
        try FileManager.default.createDirectory(at: docs.appendingPathComponent("Esempi", isDirectory: true), withIntermediateDirectories: true)
        return "Esempi/\(fine).jpg"
    }

    static func foto(_ dati: Data) throws -> ChatMedia {
        guard let s = CGImageSourceCreateWithData(dati as CFData, nil) else { throw Errore.illeggibile }
        return try foto(s)
    }

    /// Una foto per la libreria dello Studio: dritta, ridotta e in JPEG, come la vuole la scena 3D (niente posizione ne' altri dati dentro).
    static func perStudio(_ dati: Data) -> Data? {
        guard let s = CGImageSourceCreateWithData(dati as CFData, nil), let i = try? ridotta(s, latoAnteprima) else { return nil }
        let d = NSMutableData()
        guard let w = CGImageDestinationCreateWithData(d as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(w, i, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(w) ? d as Data : nil
    }

    /// Foto o video, dal tipo del file.
    static func file(_ u: URL) async throws -> ChatMedia {
        let tipo = UTType(filenameExtension: u.pathExtension)
        if tipo?.conforms(to: .audiovisualContent) == true { return try await video(u) }
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil) else { throw Errore.illeggibile }
        return try foto(s)
    }

    private static func foto(_ s: CGImageSource) throws -> ChatMedia {
        let id = UUID()
        let grande = try nuovo(id.uuidString), piccola = try nuovo(id.uuidString + "-ai")
        try scrivi(try ridotta(s, latoAnteprima), grande)
        try scrivi(try ridotta(s, latoAI), piccola)
        return ChatMedia(id: id, video: false, anteprima: grande, fotogrammi: [piccola])
    }

    static func video(_ u: URL) async throws -> ChatMedia {
        let asset = AVURLAsset(url: u)
        guard let durata = try? await asset.load(.duration).seconds, durata.isFinite, durata > 0,
              let tracce = try? await asset.loadTracks(withMediaType: .video), !tracce.isEmpty else { throw Errore.video }
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: latoAI, height: latoAI)
        let mezzo = CMTime(seconds: min(1, durata / 10), preferredTimescale: 600)
        g.requestedTimeToleranceBefore = mezzo
        g.requestedTimeToleranceAfter = mezzo
        let id = UUID()
        let quanti = durata < 3 ? 3 : 5
        var foto: [String] = []
        for i in 0..<quanti {
            try Task.checkCancellation()
            let t = CMTime(seconds: durata * (Double(i) + 0.5) / Double(quanti), preferredTimescale: 600)
            guard let img = try? await g.image(at: t).image else { continue }   // un fotogramma rovinato non ferma tutto
            let f = try nuovo("\(id.uuidString)-\(i + 1)")
            try scrivi(img, f)
            foto.append(f)
        }
        guard let prima = foto.first else { throw Errore.video }
        let (v, alto) = await misura(asset, durata)
        await FotogrammiTutorial.tieni(asset, id, durata: durata)      // per "impara da questo video"
        await tieniAudio(asset, id, durata: durata)      // per "trascrivi" (SapereBrowser.swift)
        return ChatMedia(id: id, video: true, anteprima: prima, fotogrammi: foto, secondi: durata, visione: v, verticale: alto)
    }

    /// Guarda il TUO file: fotogrammi piccoli letti in memoria, misurati e buttati. Fino a 3 al secondo, al massimo 400.
    private static func misura(_ asset: AVURLAsset, _ durata: Double) async -> (Visione?, Bool?) {
        let g = AVAssetImageGenerator(asset: asset)
        g.appliesPreferredTrackTransform = true
        g.maximumSize = CGSize(width: 160, height: 160)
        let passo = max(1 / 3, durata / 400), larga = CMTime(seconds: passo / 3, preferredTimescale: 600)
        g.requestedTimeToleranceBefore = larga
        g.requestedTimeToleranceAfter = larga
        var o = Occhiata(), n = 0, alto: Bool?
        for await r in g.images(for: stride(from: 0, to: durata, by: passo).map { CMTime(seconds: $0, preferredTimescale: 600) }) {
            if Task.isCancelled { return (nil, alto) }
            guard case .success(_, let img, let vero) = r, let q = Fotogramma.quadro(img, vero.seconds) else { continue }
            alto = img.height > img.width
            o.guarda(q)
            if n % 6 == 0, let v = await Fotogramma.viso(img) { o.viso(v, t: vero.seconds) }
            n += 1
        }
        return (n == 0 ? nil : o.esito(durata: durata), alto)
    }

    /// Sceglie quali immagini far guardare: tutte se sono poche, altrimenti alcune per ogni allegato.
    static func scelte(_ media: [ChatMedia]) -> [(media: ChatMedia, file: [String])] {
        guard !media.isEmpty else { return [] }
        let presi = media.prefix(massimo)
        let perUno = max(1, massimo / presi.count)
        return presi.map { m in
            let n = m.fotogrammi.count
            guard n > perUno else { return (m, m.fotogrammi) }
            return (m, (0..<perUno).map { m.fotogrammi[(2 * $0 + 1) * n / (2 * perUno)] })
        }
    }

    static func elimina(_ m: ChatMedia) {
        FotogrammiTutorial.togli(m.id)
        for f in Set(m.fotogrammi + [m.anteprima]) { try? FileManager.default.removeItem(at: url(f)) }
        try? FileManager.default.removeItem(at: audio(m))
    }

    private static func ridotta(_ s: CGImageSource, _ lato: Int) throws -> CGImage {
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                  kCGImageSourceThumbnailMaxPixelSize: lato]
        guard let i = CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary) else { throw Errore.illeggibile }
        return i
    }

    private static func scrivi(_ i: CGImage, _ percorso: String) throws {
        guard let d = CGImageDestinationCreateWithURL(url(percorso) as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw Errore.illeggibile }
        CGImageDestinationAddImage(d, i, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(d) else { throw Errore.illeggibile }
    }
}

/// Un video scelto dal rullino: iOS lo passa come file temporaneo, se ne fa una copia che si cancella subito dopo l'uso.
struct VideoScelto: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { ricevuto in
            let ext = ricevuto.file.pathExtension.isEmpty ? "mov" : ricevuto.file.pathExtension
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            try FileManager.default.copyItem(at: ricevuto.file, to: dest)
            return VideoScelto(url: dest)
        }
    }
}

/// Misure di un fotogramma letto da un file tuo: quadro piccolo e altezza del viso. L'immagine non si salva.
enum Fotogramma {
    static func quadro(_ i: CGImage, _ t: Double) -> Quadro? {
        let v = i.height > i.width, w = v ? 90 : 160, h = v ? 160 : 90
        var b = [UInt8](repeating: 0, count: w * h * 4)
        guard let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .medium
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        var rgb = [UInt8](); rgb.reserveCapacity(w * h * 3)
        for p in stride(from: 0, to: b.count, by: 4) { rgb += b[p..<(p + 3)] }
        return Quadro(w: w, h: h, rgb: rgb, t: t)
    }
    /// Quanto e' alto il viso piu' grande (0 = nessuno). Solo la misura: non si riconosce chi e'.
    static func viso(_ i: CGImage) async -> Double? {
        await Task.detached(priority: .utility) {
            let r = VNDetectFaceRectanglesRequest()
            guard (try? VNImageRequestHandler(cgImage: i).perform([r])) != nil else { return nil }
            return (r.results ?? []).map { Double($0.boundingBox.height) }.max() ?? 0
        }.value
    }
}
