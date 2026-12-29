#if canImport(Vision)
import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// Il telefono guarda ogni foto con Vision (tutto sul dispositivo): scritte, volti, sagoma del soggetto, dove cade l'occhio, bellezza.
/// Poi taglia la parte che serve e salva un JPEG leggero piu' la sagoma, che nella scena diventa lo strato davanti.
struct OcchioVision: OcchioImmagini {
    private static let altezza = 2160, larghezza = 2560

    // Vision puo' usare la scheda grafica: se l'app esce a meta' il giudizio non vale, e si riguarda
    func foto(_ dati: Data, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)? {
        await LavoroGPU.intero(.modello) { await fotoOra(dati, nome: nome, soggetto: soggetto, verticale: verticale, cassetto: cassetto) }
    }
    func filmato(_ u: URL, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)? {
        await LavoroGPU.intero(.modello) { await filmatoOra(u, nome: nome, soggetto: soggetto, verticale: verticale, cassetto: cassetto) }
    }

    private func fotoOra(_ dati: Data, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)? {
        await Task.detached(priority: .userInitiated) {
            autoreleasepool { () -> (clip: ClipReale, voto: Double)? in
                guard let src = CGImageSourceCreateWithData(dati as CFData, nil), let grande = Self.ridotta(src, 3840), let piccola = Self.scala(grande, 1024) else { return nil }
                let (o, sagoma) = Self.osserva(piccola, conSagoma: true)
                guard let v = Giudizio.voto(o, soggetto) else { return nil }
                let z = Giudizio.principale(o), t = Giudizio.taglio(larga: grande.width, alta: grande.height, soggetto: z, punto: o.punto, verticale: verticale)
                guard let img = Self.taglia(grande, t, massimo: verticale ? Self.altezza : Self.larghezza, inAltezza: verticale), let j = Self.jpeg(img, 0.8), cassetto.scrivi("i-\(nome).jpg", j) else { return nil }
                var c = ClipReale(file: "i-\(nome).jpg", credito: "")
                c.box = z.map { Giudizio.dentro($0, t) }
                c.punto = o.punto.map { p in let d = Giudizio.dentro(.init(x0: p[0], y0: p[1], x1: p[0], y1: p[1]), t); return [d[0], d[1]] }
                if let s = sagoma, let m = Self.taglia(s, t, massimo: 640, inAltezza: verticale), let mj = Self.jpeg(m, 0.85), cassetto.scrivi("m-\(nome).jpg", mj) { c.maschera = "m-\(nome).jpg" }
                return (c, v)
            }
        }.value
    }

    /// Filmato in rete: si leggono solo i pezzi che servono. Si cerca un tratto di tre secondi senza stacchi, scritte e volti.
    private func filmatoOra(_ u: URL, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)? {
        let asset = AVURLAsset(url: u, options: [AVURLAssetAllowsConstrainedNetworkAccessKey: false])
        guard let durata = try? await asset.load(.duration).seconds, durata.isFinite, durata > 6 else { return nil }
        func gen(_ lato: CGFloat, _ tolleranza: Double) -> AVAssetImageGenerator {
            let g = AVAssetImageGenerator(asset: asset); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: lato, height: lato)
            let t = CMTime(seconds: tolleranza, preferredTimescale: 600); g.requestedTimeToleranceBefore = t; g.requestedTimeToleranceAfter = t
            return g
        }
        let prova = gen(640, 0.15)
        for parte in [0.42, 0.6, 0.25, 0.75] {
            if Task.isCancelled { return nil }
            let da = min(durata - 4, durata * parte)
            var viste: [CGImage] = []
            for k in 0..<4 { if let i = try? await prova.image(at: CMTime(seconds: da + Double(k), preferredTimescale: 600)).image { viste.append(i) } }
            guard viste.count == 4, Giudizio.continuo(viste.compactMap(Self.luci)) else { continue }
            let o = Self.osserva(viste[1], conSagoma: false).0, u2 = Self.osserva(viste[3], conSagoma: false).0
            guard let v = Giudizio.voto(o, soggetto), Giudizio.voto(u2, soggetto) != nil else { continue }
            let z = Giudizio.principale(o), fermo = gen(1920, 0.02), fps = 12.0
            var file: [String] = [], t: Osservazione.Zona?
            for k in 0..<36 {
                guard let i = try? await fermo.image(at: CMTime(seconds: da + Double(k) / fps, preferredTimescale: 600)).image else { break }
                let taglio = t ?? Giudizio.taglio(larga: i.width, alta: i.height, soggetto: z, punto: o.punto, verticale: verticale); t = taglio
                let f = "v-\(nome)-\(k).jpg"
                guard let img = Self.taglia(i, taglio, massimo: verticale ? 1080 : 1600, inAltezza: verticale), let j = Self.jpeg(img, 0.7), cassetto.scrivi(f, j) else { break }
                file.append(f)
            }
            guard file.count == 36, let t else { continue }
            return (ClipReale(file: file[0], box: z.map { Giudizio.dentro($0, t) }, fotogrammi: file, fps: fps, credito: ""), v)
        }
        return nil
    }

    // MARK: - Vision

    private static func zona(_ r: CGRect) -> Osservazione.Zona { .init(x0: r.minX, y0: 1 - r.maxY, x1: r.maxX, y1: 1 - r.minY) }   // Vision conta dal basso

    /// Ogni domanda va per conto suo: se una non e' disponibile (simulatore, modello vecchio) le altre valgono lo stesso.
    static func osserva(_ img: CGImage, conSagoma: Bool) -> (Osservazione, CGImage?) {
        var o = Osservazione(), sagoma: CGImage?
        let h = VNImageRequestHandler(cgImage: img, options: [:])
        func fai(_ r: VNRequest) -> Bool { (try? h.perform([r])) != nil }
        let testo = VNRecognizeTextRequest(); testo.recognitionLevel = .fast; testo.usesLanguageCorrection = false
        if fai(testo) { for r in testo.results ?? [] where r.confidence > 0.4 { o.testo += Double(r.boundingBox.width) * Double(r.boundingBox.height) } }
        let volti = VNDetectFaceRectanglesRequest(); if fai(volti) { o.volti = (volti.results ?? []).filter { $0.confidence > 0.6 }.map { zona($0.boundingBox) } }
        let persone = VNDetectHumanRectanglesRequest(); persone.upperBodyOnly = false; if fai(persone) { o.persone = (persone.results ?? []).filter { $0.confidence > 0.6 }.map { zona($0.boundingBox) } }
        let occhio = VNGenerateAttentionBasedSaliencyImageRequest()
        if fai(occhio), let r = occhio.results?.first { o.attenzione = (r.salientObjects ?? []).map { zona($0.boundingBox) }; o.punto = picco(r.pixelBuffer) }
        let etichette = VNClassifyImageRequest(); if fai(etichette) { for x in etichette.results ?? [] where x.confidence > 0.15 { o.etichette[x.identifier] = Double(x.confidence) } }
        let bella = VNCalculateImageAestheticsScoresRequest(); if fai(bella), let r = bella.results?.first { o.estetica = Double(r.overallScore); o.utilita = r.isUtility }
        if conSagoma {
            let s = VNGenerateForegroundInstanceMaskRequest()
            if fai(s), let r = s.results?.first, let b = try? r.generateScaledMaskForImage(forInstances: r.allInstances, from: h) { (sagoma, o.soggetti) = maschera(b) }
        }
        if let l = luci(img) {
            let n = Double(l.count), m: Double = l.reduce(0, +) / n
            let v: Double = l.map { ($0 - m) * ($0 - m) }.reduce(0, +)
            o.luce = m / 255; o.contrasto = (v / n).squareRoot() / 255
        }
        return (o, sagoma)
    }

    private static func picco(_ b: CVPixelBuffer) -> [Double]? {
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_OneComponent32Float else { return nil }
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(b) else { return nil }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), passo = CVPixelBufferGetBytesPerRow(b)
        var max: Float = 0, x0 = w / 2, y0 = h / 2
        for y in 0..<h { let r = (base + y * passo).assumingMemoryBound(to: Float.self); for x in 0..<w where r[x] > max { max = r[x]; x0 = x; y0 = y } }
        return max > 0 ? [(Double(x0) + 0.5) / Double(w), (Double(y0) + 0.5) / Double(h)] : nil
    }
    /// Sagoma 0...1 -> immagine grigia e riquadro.
    private static func maschera(_ b: CVPixelBuffer) -> (CGImage?, [Osservazione.Zona]) {
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_OneComponent32Float else { return (nil, []) }
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(b) else { return (nil, []) }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), passo = CVPixelBufferGetBytesPerRow(b)
        var g = [UInt8](repeating: 0, count: w * h), x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h { let r = (base + y * passo).assumingMemoryBound(to: Float.self); for x in 0..<w { let v = min(1, max(0, r[x])); g[y * w + x] = UInt8(v * 255); if v > 0.5 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } } }
        guard x1 >= 0, let p = CGDataProvider(data: Data(g) as CFData) else { return (nil, []) }
        let i = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        return (i, [.init(x0: Double(x0) / Double(w), y0: Double(y0) / Double(h), x1: Double(x1 + 1) / Double(w), y1: Double(y1 + 1) / Double(h))])
    }

    // MARK: - Immagini

    private static func ridotta(_ s: CGImageSource, _ lato: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: lato, kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
    private static func disegna(_ i: CGImage, _ w: Int, _ h: Int, grigio: Bool = false) -> CGImage? {
        guard let c = CGContext(data: nil, width: max(1, w), height: max(1, h), bitsPerComponent: 8, bytesPerRow: 0, space: grigio ? CGColorSpaceCreateDeviceGray() : CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: grigio ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }
    private static func scala(_ i: CGImage, _ lato: Int) -> CGImage? {
        let k = min(1, Double(lato) / Double(max(i.width, i.height)))
        return disegna(i, Int(Double(i.width) * k), Int(Double(i.height) * k))
    }
    private static func taglia(_ i: CGImage, _ t: Osservazione.Zona, massimo: Int, inAltezza: Bool) -> CGImage? {
        let r = CGRect(x: t.x0 * Double(i.width), y: t.y0 * Double(i.height), width: (t.x1 - t.x0) * Double(i.width), height: (t.y1 - t.y0) * Double(i.height)).integral
        guard let c = i.cropping(to: r) else { return nil }
        let k = min(1, Double(massimo) / Double(inAltezza ? c.height : c.width))
        return disegna(c, Int(Double(c.width) * k), Int(Double(c.height) * k), grigio: i.colorSpace?.model == .monochrome && massimo == 640)
    }
    private static func jpeg(_ i: CGImage, _ q: Double) -> Data? {
        let d = NSMutableData()
        guard let x = CGImageDestinationCreateWithData(d as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(x, i, [kCGImageDestinationLossyCompressionQuality: q] as CFDictionary)
        return CGImageDestinationFinalize(x) ? d as Data : nil
    }
    /// Per i soggetti creati da una foto (Agents/Giro/FotoCreata.swift): il soggetto tagliato con la sua sagoma, e le misure per sapere se si riconoscera'.
    /// `disegno`: l'ha fatto l'AI su un fondo tutto uguale. Allora la sagoma si ripulisce dall'ombra per terra e dai buchi (Agents/Giro/RitaglioPulito.swift): in una foto vera quelle regole non valgono.
    static func scontorna(_ dati: Data, disegno: Bool = false) -> Scontorno? {
        guard let src = CGImageSourceCreateWithData(dati as CFData, nil), let grande = ridotta(src, 2400), let piccola = scala(grande, 1024) else { return nil }
        let (o, vista) = osserva(piccola, conSagoma: true), pulita = disegno ? vista.flatMap { ripulita(piccola, $0) } : nil, sagoma = pulita?.sagoma ?? vista
        let w = 200, h = max(20, Int(200 * Double(grande.height) / Double(grande.width)))
        guard let s = sagoma, let g = disegna(s, w, h, grigio: true), let d = g.dataProvider?.data as Data? else { return nil }
        var dentro = [Bool](repeating: false, count: w * h)
        for y in 0..<h { for x in 0..<w { dentro[y * w + x] = d[y * g.bytesPerRow + x] > 127 } }
        let m = Scontorno.misura(dentro, w, h)
        guard m.area > 0 else { return nil }
        let margine = 0.03 * max(m.box[2] - m.box[0], m.box[3] - m.box[1])
        let t = Osservazione.Zona(x0: max(0, m.box[0] - margine), y0: max(0, m.box[1] - margine), x1: min(1, m.box[2] + margine), y1: min(1, m.box[3] + margine))
        let alta = (t.y1 - t.y0) * Double(grande.height) > (t.x1 - t.x0) * Double(grande.width)
        guard let i = taglia(grande, t, massimo: 1280, inAltezza: alta), let ij = jpeg(i, 0.84), let k = taglia(s, t, massimo: 640, inAltezza: alta), let kj = jpeg(k, 0.88) else { return nil }
        let n = Scontorno.passo
        var griglia: [Double] = []
        if let q = disegna(k, n, n, grigio: true), let e = q.dataProvider?.data as Data? { for y in 0..<n { for x in 0..<n { griglia.append(Double(e[y * q.bytesPerRow + x]) / 255) } } }
        let lato = max((m.box[2] - m.box[0]) * Double(grande.width), (m.box[3] - m.box[1]) * Double(grande.height))
        return Scontorno(immagine: ij, maschera: kj, area: m.area, bordi: m.bordi, unico: m.unico, lato: Int(lato), volti: o.volti.count, persone: o.persone.count, testo: o.testo, griglia: griglia, ritaglio: sulNero(i, k).flatMap { jpeg($0, 0.85) }, guasto: pulita?.guasto)
    }
    /// Un fondale disegnato (Agents/Giro/Fondali.swift): verticale alla misura giusta, JPEG che sta nel tetto, i colori in piccolo e quello che ci vede Vision.
    static func fondale(_ dati: Data) -> Fondali.Visto? {
        guard let s = CGImageSourceCreateWithData(dati as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil),
              abs(Double(i.width * Posto.alto) / Double(i.height * Posto.largo) - 1) < 0.03, let g = disegna(i, Posto.largo, Posto.alto), let p = disegna(i, Fondali.Visto.w, Fondali.Visto.h), let d = p.dataProvider?.data as Data? else { return nil }
        let tetto = (Posto.pesoMassimo - 100) / 4 * 3      // in base64 pesa un terzo di piu'
        guard let j = [0.88, 0.75, 0.6, 0.4].lazy.compactMap({ q in jpeg(g, q).flatMap { $0.count <= tetto ? $0 : nil } }).first else { return nil }
        var rgb: [UInt8] = []; rgb.reserveCapacity(p.width * p.height * 3)
        for y in 0..<p.height { for x in 0..<p.width { let k = y * p.bytesPerRow + x * 4; rgb += [d[k], d[k + 1], d[k + 2]] } }
        let (o, _) = osserva(g, conSagoma: false)
        return .init(jpeg: j, rgb: rgb, volti: o.volti.count, persone: o.persone.count, testo: o.testo, etichette: o.etichette)
    }
    private static func ripulita(_ i: CGImage, _ sagoma: CGImage) -> (sagoma: CGImage, guasto: RitaglioPulito.Guasto?)? {
        let w = i.width, h = i.height
        guard let a = disegna(i, w, h), let b = disegna(sagoma, w, h, grigio: true), let p = a.dataProvider?.data as Data?, let q = b.dataProvider?.data as Data? else { return nil }
        var rgb = [UInt8](repeating: 0, count: w * h * 3), m = [UInt8](repeating: 0, count: w * h)
        p.withUnsafeBytes { (p: UnsafeRawBufferPointer) in q.withUnsafeBytes { (q: UnsafeRawBufferPointer) in
            for y in 0..<h { for x in 0..<w {
                let da = y * a.bytesPerRow + x * 4, k = y * w + x
                rgb[k * 3] = p[da]; rgb[k * 3 + 1] = p[da + 1]; rgb[k * 3 + 2] = p[da + 2]; m[k] = q[y * b.bytesPerRow + x]
            } }
        } }
        let e = RitaglioPulito.pulisci(rgb, m, w, h)
        guard let d = CGDataProvider(data: Data(e.maschera) as CFData), let s = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: d, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return (s, e.guasto)
    }
    /// Un pezzo della foto con un po' di margine: per farlo riguardare da solo.
    static func ritaglia(_ d: Data, _ b: [Double]) -> Data? {
        guard b.count == 4, let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return nil }
        let m = 0.03, z = Osservazione.Zona(x0: max(0, b[0] - m), y0: max(0, b[1] - m), x1: min(1, b[2] + m), y1: min(1, b[3] + m))
        return taglia(i, z, massimo: 320, inAltezza: false).flatMap { jpeg($0, 0.85) }
    }
    /// L'immagine dove la sagoma e' chiara, nero altrove.
    private static func sulNero(_ i: CGImage, _ sagoma: CGImage) -> CGImage? {
        let w = min(640, i.width), h = max(1, i.height * w / max(1, i.width)), r = CGRect(x: 0, y: 0, width: w, height: h)
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(red: 0, green: 0, blue: 0, alpha: 1); c.fill(r)
        c.clip(to: r, mask: sagoma)          // immagine grigia senza canale alfa: il chiaro lascia passare
        c.draw(i, in: r)
        return c.makeImage()
    }
    /// Luminanze 16x9.
    private static func luci(_ i: CGImage) -> [Double]? {
        guard let g = disegna(i, 16, 9, grigio: true), let d = g.dataProvider?.data as Data? else { return nil }
        var l: [Double] = []
        for y in 0..<9 { for x in 0..<16 { l.append(Double(d[y * g.bytesPerRow + x])) } }
        return l
    }
}
#endif
