/*
 Derivato da TripoSplat (https://github.com/VAST-AI-Research/TripoSplat), riscritto in Swift per MLX. Vale anche per Idol di Speri Labs, che ne usa la stessa rete.

 MIT License - Copyright (c) 2026 VAST
 Il testo intero, con le licenze dei modelli, e' in Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt.
 */

import Foundation
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
#endif

/// Prepara l'immagine come se l'aspettano le reti: l'oggetto ritagliato, al centro di un quadrato, col 20% di aria attorno, sul nero.
/// Gli stessi passaggi (e lo stesso filtro, Lanczos) con cui la rete e' stata allenata. Solo conti sul processore: si prova da solo.
enum ScultoreFoto {
    static let lato = 1024

    /// Una griglia di numeri 0...255, a uno o piu' canali.
    struct Piano { var v: [Float], w: Int, h: Int, c: Int }

    /// I pesi di Lanczos di PIL: per ogni punto nuovo, da dove si comincia e quanto conta ogni punto vecchio.
    private static func pesi(_ da: Int, _ a: Int) -> [(inizio: Int, p: [Float])] {
        func sinc(_ x: Double) -> Double { x == 0 ? 1 : sin(.pi * x) / (.pi * x) }
        let scala = Double(da) / Double(a), f = max(1, scala), raggio = 3 * f
        return (0..<a).map { i in
            let centro = (Double(i) + 0.5) * scala, x0 = max(0, Int(centro - raggio + 0.5)), x1 = min(da, Int(centro + raggio + 0.5))
            let p = (x0..<x1).map { x -> Double in let d = (Double(x) + 0.5 - centro) / f; return abs(d) < 3 ? sinc(d) * sinc(d / 3) : 0 }, s = p.reduce(0, +)
            return (x0, p.map { Float($0 / s) })
        }
    }
    private static func tondo(_ x: Float) -> Float { max(0, min(255, x.rounded())) }

    static func ridimensiona(_ q: Piano, _ w: Int, _ h: Int) -> Piano {
        guard w != q.w || h != q.h else { return q }
        let c = q.c, px = pesi(q.w, w), py = pesi(q.h, h)
        var m = [Float](repeating: 0, count: w * q.h * c), o = [Float](repeating: 0, count: w * h * c)
        q.v.withUnsafeBufferPointer { v in m.withUnsafeMutableBufferPointer { m in o.withUnsafeMutableBufferPointer { o in
            for y in 0..<q.h { for x in 0..<w { for k in 0..<c {
                let da = (y * q.w + px[x].inizio) * c + k
                var s: Float = 0
                px[x].p.withUnsafeBufferPointer { p in for i in 0..<p.count { s += p[i] * v[da + i * c] } }
                m[(y * w + x) * c + k] = tondo(s)
            } } }
            let riga = w * c
            for y in 0..<h {
                let u = o.baseAddress! + y * riga
                for (i, p) in py[y].p.enumerated() { let r = m.baseAddress! + (py[y].inizio + i) * riga; for x in 0..<riga { u[x] += p * r[x] } }
                for x in 0..<riga { u[x] = tondo(u[x]) }
            }
        } } }
        return Piano(v: o, w: w, h: h, c: c)
    }

    /// `rgb` e `sagoma` (0 = sfondo, 255 = oggetto) possono avere misure diverse. Torna lato x lato x 3, fra 0 e 1.
    static func prepara(_ rgb: Piano, _ sagoma: Piano, lato: Int = lato) throws -> [Float] {
        guard rgb.c == 3, sagoma.c == 1, rgb.w > 0, rgb.h > 0, sagoma.w > 0, sagoma.h > 0, rgb.v.count == rgb.w * rgb.h * 3, sagoma.v.count == sagoma.w * sagoma.h else { throw ScultoreFermo.immagine }
        let s = Double(lato) / Double(min(rgb.w, rgb.h)), w = max(1, Int((Double(rgb.w) * s).rounded(.toNearestOrEven))), h = max(1, Int((Double(rgb.h) * s).rounded(.toNearestOrEven)))
        guard max(w, h) <= lato * 8 else { throw ScultoreFermo.immagine }
        // colori gia' moltiplicati per la sagoma, cosi' lo sfondo non sbava sull'oggetto. Sotto 8 e' polvere del JPEG
        let a = ridimensiona(sagoma, rgb.w, rgb.h).v.map { $0 < 8 ? 0 : $0 }
        var q = Piano(v: [Float](repeating: 0, count: rgb.w * rgb.h * 4), w: rgb.w, h: rgb.h, c: 4)
        for i in a.indices { for k in 0..<3 { q.v[i * 4 + k] = tondo(rgb.v[i * 3 + k] * a[i] / 255) }; q.v[i * 4 + 3] = a[i] }
        q = ridimensiona(q, w, h)
        // la sagoma si stringe di un punto: via il bordo misto con lo sfondo
        var m = [Float](repeating: 0, count: w * h), (x0, y0, x1, y1) = (w, h, -1, -1)
        for y in 0..<h { for x in 0..<w {
            var n: Float = 255
            for b in max(0, y - 1)...min(h - 1, y + 1) { for c in max(0, x - 1)...min(w - 1, x + 1) { n = min(n, q.v[(b * w + c) * 4 + 3]) } }
            m[y * w + x] = n
            if n > 0 { (x0, y0, x1, y1) = (min(x0, x), min(y0, y), max(x1, x), max(y1, y)) }
        } }
        guard x1 - x0 >= 8 || y1 - y0 >= 8 else { throw ScultoreFermo.vuota }
        let cx = Double(x0 + x1) / 2, cy = Double(y0 + y1) / 2, mezzo = Double(max(x1 - x0, y1 - y0)) / 2 * 1.2
        let sx = Int(cx - mezzo), sy = Int(cy - mezzo), tw = Int(cx + mezzo) - sx, th = Int(cy + mezzo) - sy
        var t = Piano(v: [Float](repeating: 0, count: tw * th * 3), w: tw, h: th, c: 3)
        for y in max(0, -sy)..<min(th, h - sy) { for x in max(0, -sx)..<min(tw, w - sx) {
            let i = (y + sy) * w + x + sx, vecchia = q.v[i * 4 + 3]
            guard m[i] > 0, vecchia > 0 else { continue }
            for k in 0..<3 { t.v[(y * tw + x) * 3 + k] = tondo(min(255, q.v[i * 4 + k] * 255 / vecchia) * m[i] / 255) }
        } }
        return ridimensiona(t, lato, lato).v.map { $0 / 255 }
    }

    #if canImport(ImageIO)
    static func prepara(immagine: Data, maschera: Data) throws -> [Float] { try prepara(leggi(immagine, colori: true), leggi(maschera, colori: false)) }

    private static func leggi(_ d: Data, colori: Bool) throws -> Piano {
        guard let f = CGImageSourceCreateWithData(d as CFData, nil),
              let i = CGImageSourceCreateThumbnailAtIndex(f, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2048, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary),
              let spazio = CGColorSpace(name: CGColorSpace.sRGB) else { throw ScultoreFermo.immagine }
        let w = i.width, h = i.height
        var b = [UInt8](repeating: 0, count: w * h * 4)
        let ok = b.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: spazio, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        guard ok else { throw ScultoreFermo.immagine }
        let c = colori ? 3 : 1
        var v = [Float](repeating: 0, count: w * h * c)
        for j in 0..<(w * h) { for k in 0..<c { v[j * c + k] = Float(b[j * 4 + k]) } }
        return Piano(v: v, w: w, h: h, c: c)
    }
    #endif
}

enum ScultoreFermo: LocalizedError {
    case immagine, vuota
    var errorDescription: String? {
        switch self {
        case .immagine: "Non riesco a leggere l'immagine da scolpire."
        case .vuota: "Nell'immagine non c'e' nessun oggetto da scolpire."
        }
    }
}
