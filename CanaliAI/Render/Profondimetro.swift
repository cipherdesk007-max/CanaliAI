#if canImport(CoreML) && canImport(ImageIO)
import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Quanto e' vicino ogni punto di una figura disegnata dall'AI: Depth Anything V2 Small (Apache 2.0) convertito da Apple, 50 MB, gia' dentro l'app
/// (ce lo mette tools/inclusi.py, e Xcode lo compila). Lavora sul Neural Engine, non sulla scheda grafica: Apple misura 31-34 ms su iPhone 12 e 15 Pro Max.
/// Se manca o qualcosa non torna esce nil, e la pagina gonfia la sagoma come ha sempre fatto.
enum Profondimetro {
    static var modello: URL? { Bundle.main.url(forResource: "DepthAnythingV2SmallF16", withExtension: "mlmodelc") }

    /// Una mappa (PNG grigia, stessa cornice, chiaro = vicino) per ogni figura, nello stesso ordine. Il modello si apre una volta per tutte e poi si chiude;
    /// intanto il turno dell'AI e' nostro, cosi' in memoria non c'e' mai anche un modello grande.
    static func misura(_ figure: [Scontorno]) async -> [Data?] {
        let niente = [Data?](repeating: nil, count: figure.count)
        guard !figure.isEmpty else { return [] }
        guard let u = modello else { AppStore.diary("Profondita': il modello non e' nell'app"); return niente }
        guard (try? await MLXEngine.shared.cediSeNonFermato()) != nil else { return niente }
        let mappe = await Task.detached(priority: .userInitiated) { tutte(figure, u) }.value
        await MLXEngine.shared.fine3D()
        return mappe
    }

    /// Lo stesso per un'immagine intera, senza sagoma: un fondale (Agents/Giro/Fondali.swift).
    static func intere(_ jpeg: [Data]) async -> [Fondali.Distanza?] {
        let niente = [Fondali.Distanza?](repeating: nil, count: jpeg.count)
        guard jpeg.contains(where: { !$0.isEmpty }), let u = modello, (try? await MLXEngine.shared.cediSeNonFermato()) != nil else { return niente }
        let mappe = await Task.detached(priority: .userInitiated) { ognuna(jpeg, u, intera) }.value
        await MLXEngine.shared.fine3D()
        return mappe
    }

    private static func tutte(_ figure: [Scontorno], _ u: URL) -> [Data?] { ognuna(figure, u, mappa) }
    private static func ognuna<T, R>(_ figure: [T], _ u: URL, _ mappa: (T, MLModel) -> R?) -> [R?] {
        let inizio = Date(), c = MLModelConfiguration()
        c.computeUnits = .cpuAndNeuralEngine
        let m: MLModel
        do { m = try MLModel(contentsOf: u, configuration: c) } catch { AppStore.diary("Profondita': il modello non si apre (\(error.localizedDescription))"); return figure.map { _ in nil } }
        let aperto = Date()
        let mappe = figure.map { f in autoreleasepool { mappa(f, m) } }
        AppStore.diary("Profondita': \(mappe.filter { $0 != nil }.count) immagini su \(figure.count), aperto in \(Int(aperto.timeIntervalSince(inizio) * 1000)) ms, misurate in \(Int(Date().timeIntervalSince(aperto) * 1000)) ms")
        return mappe
    }

    private static func mappa(_ s: Scontorno, _ m: MLModel) -> Data? {
        guard let i = immagine(s.immagine), let k = immagine(s.maschera), let q = MappaProfondita.posto(i.width, i.height), let sagoma = grigi(k, q.w, q.h),
              let b = quadro(i, sagoma, q), let e = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: b)]),
              let d = (try? m.prediction(from: e))?.featureValue(for: "depth")?.imageBufferValue, let stima = legge(d, q),
              let g = MappaProfondita.pulita(stima, sagoma.map { Float($0) / 255 }, q.w, q.h) else { return nil }
        return png(g, q.w, q.h)
    }

    private static func intera(_ d: Data, _ m: MLModel) -> Fondali.Distanza? {
        guard let i = immagine(d), let q = MappaProfondita.posto(i.width, i.height), let b = quadro(i, nil, q), let e = try? MLDictionaryFeatureProvider(dictionary: ["image": MLFeatureValue(pixelBuffer: b)]),
              let z = (try? m.prediction(from: e))?.featureValue(for: "depth")?.imageBufferValue, let stima = legge(z, q),
              let g = MappaProfondita.intera(stima, q.w, q.h), let p = png(g, q.w, q.h) else { return nil }
        return .init(png: p, grigi: g, w: q.w, h: q.h)
    }

    private static func immagine(_ d: Data) -> CGImage? { CGImageSourceCreateWithData(d as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }

    private static func grigi(_ i: CGImage, _ w: Int, _ h: Int) -> [UInt8]? {
        var g = [UInt8](repeating: 0, count: w * h)
        let fatto = g.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return fatto ? g : nil
    }

    /// La figura al suo posto, su bianco pulito: ombre e aloni del fondo il modello li prenderebbe per un pavimento.
    private static func quadro(_ i: CGImage, _ sagoma: [UInt8]?, _ q: (x: Int, y: Int, w: Int, h: Int)) -> CVPixelBuffer? {
        var nuovo: CVPixelBuffer?
        let W = MappaProfondita.larga, H = MappaProfondita.alta
        guard CVPixelBufferCreate(nil, W, H, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary, &nuovo) == kCVReturnSuccess, let b = nuovo else { return nil }
        CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
        let passo = CVPixelBufferGetBytesPerRow(b)
        guard let base = CVPixelBufferGetBaseAddress(b), let c = CGContext(data: base, width: W, height: H, bitsPerComponent: 8, bytesPerRow: passo, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                                          bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: W, height: H))
        c.interpolationQuality = .high
        c.draw(i, in: CGRect(x: q.x, y: H - q.y - q.h, width: q.w, height: q.h))     // CoreGraphics conta dal basso
        guard let sagoma else { return b }
        for y in 0..<q.h {
            let r = (base + (y + q.y) * passo).assumingMemoryBound(to: UInt8.self)
            for x in 0..<q.w { let a = Int(sagoma[y * q.w + x]); for k in 0..<3 { let j = (x + q.x) * 4 + k; r[j] = UInt8((Int(r[j]) * a + 255 * (255 - a)) / 255) } }
        }
        return b
    }

    private static func legge(_ b: CVPixelBuffer, _ q: (x: Int, y: Int, w: Int, h: Int)) -> [Float]? {
        guard CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_OneComponent16Half, CVPixelBufferGetWidth(b) == MappaProfondita.larga, CVPixelBufferGetHeight(b) == MappaProfondita.alta else { return nil }
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(b) else { return nil }
        let passo = CVPixelBufferGetBytesPerRow(b)
        var o: [Float] = []; o.reserveCapacity(q.w * q.h)
        for y in 0..<q.h { let r = (base + (y + q.y) * passo).assumingMemoryBound(to: Float16.self); for x in 0..<q.w { o.append(Float(r[x + q.x])) } }
        return o
    }

    private static func png(_ g: [UInt8], _ w: Int, _ h: Int) -> Data? {
        guard let p = CGDataProvider(data: Data(g) as CFData),
              let i = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: p, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        let d = NSMutableData()
        guard let x = CGImageDestinationCreateWithData(d as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(x, i, nil)
        return CGImageDestinationFinalize(x) ? d as Data : nil
    }
}
#endif
