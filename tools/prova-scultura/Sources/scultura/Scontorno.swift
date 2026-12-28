// Fatto da aggiorna.py: pezzi veri di OcchioVision, FotoCreata e Giudizio.
import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

struct Osservazione: Equatable {
    struct Zona: Codable, Hashable { var x0, y0, x1, y1: Double; var area: Double { max(0, x1 - x0) * max(0, y1 - y0) } }
    var testo = 0.0                 // parte della foto coperta da scritte
    var volti: [Zona] = []
    var persone: [Zona] = []
    var soggetti: [Zona] = []       // sagome trovate
    var attenzione: [Zona] = []     // dove cade l'occhio
    var punto: [Double]? = nil
    var etichette: [String: Double] = [:]
    var estetica: Double? = nil     // -1...1
    var utilita = false             // ricevute, documenti, schermate
    var luce = 0.5                  // media 0...1
    var contrasto = 0.2
}

struct Scontorno: Sendable {
    var immagine: Data, maschera: Data                // JPEG, stesse proporzioni
    /// Quanto della foto occupa il soggetto; quanti bordi della foto tocca (0...4); quanta parte sta nel pezzo piu' grande; lato lungo del soggetto in punti.
    var area: Double, bordi: Int, unico: Double, lato: Int
    var volti = 0, persone = 0, testo = 0.0
    /// La sagoma in piccolo, 24x24 riga per riga: per sapere se il riquadro di una parte cade sul soggetto.
    var griglia: [Double] = []
    /// Il soggetto ritagliato sul nero, cosi' come si vedra' nel video: e' questo che si fa guardare al modello. nil = l'immagine intera.
    var ritaglio: Data? = nil
    /// Solo per un disegno dell'AI: perche' la sagoma non e' sicura (RitaglioPulito.swift).
    var guasto: RitaglioPulito.Guasto? = nil
    var daGuardare: Data { ritaglio ?? immagine }
    static let passo = 24

    /// Area, bordi toccati, peso del pezzo piu' grande e riquadro (0...1) di una sagoma in bianco e nero.
    static func misura(_ m: [Bool], _ w: Int, _ h: Int) -> (area: Double, bordi: Int, unico: Double, box: [Double]) {
        var visti = [Bool](repeating: false, count: m.count), tutto = 0, grosso = 0, x0 = w, x1 = 0, y0 = h, y1 = 0
        for i in m.indices where m[i] && !visti[i] {
            var pila = [i], n = 0
            visti[i] = true
            while let k = pila.popLast() {
                n += 1
                let x = k % w, y = k / w
                x0 = min(x0, x); x1 = max(x1, x + 1); y0 = min(y0, y); y1 = max(y1, y + 1)
                for (a, b) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where a >= 0 && b >= 0 && a < w && b < h && m[b * w + a] && !visti[b * w + a] { visti[b * w + a] = true; pila.append(b * w + a) }
            }
            tutto += n; grosso = max(grosso, n)
        }
        guard tutto > 0 else { return (0, 0, 0, [0, 0, 1, 1]) }
        let righe = [0, h - 1].map { y in Double((0..<w).filter { m[y * w + $0] }.count) / Double(w) }, colonne = [0, w - 1].map { x in Double((0..<h).filter { m[$0 * w + x] }.count) / Double(h) }
        return (Double(tutto) / Double(m.count), (righe + colonne).filter { $0 > 0.03 }.count, Double(grosso) / Double(tutto), [Double(x0) / Double(w), Double(y0) / Double(h), Double(x1) / Double(w), Double(y1) / Double(h)])
    }
}

struct OcchioVision {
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
