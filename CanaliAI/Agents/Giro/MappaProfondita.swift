import Foundation

/// La stima della profondita' di una figura ritagliata, resa buona per la pagina (cs-rilievo.js): chiaro = vicino, misurata solo dentro la sagoma.
/// Solo conti su numeri: il modello sta in Render/Profondimetro.swift.
enum MappaProfondita {
    /// Il modello vuole sempre un'immagine larga 518 e alta 392: la figura ci sta intera, senza stirarla (stirata una cosa alta veniva piu' grossa).
    static let larga = 518, alta = 392
    /// Dove si mette un'immagine w x h: al centro, piu' grande che si puo'.
    static func posto(_ w: Int, _ h: Int) -> (x: Int, y: Int, w: Int, h: Int)? {
        guard w > 0, h > 0 else { return nil }
        let k = min(Double(larga) / Double(w), Double(alta) / Double(h)), a = min(larga, Int((Double(w) * k).rounded())), b = min(alta, Int((Double(h) * k).rounded()))
        return a >= 16 && b >= 16 ? ((larga - a) / 2, (alta - b) / 2, a, b) : nil      // sotto i 16 punti la pagina non la legge
    }

    /// `d` = stima grezza (grande = vicino), `m` = sagoma 0...1, stessa misura. Esce un grigio per punto. nil = non c'e' niente da misurare.
    /// Fuori dalla sagoma il valore continua quello del bordo: rimpicciolendo la mappa il nero attorno entrava nella figura e i bordi scappavano indietro.
    static func pulita(_ d: [Float], _ m: [Float], _ w: Int, _ h: Int) -> [UInt8]? {
        let n = w * h
        guard w > 2, h > 2, d.count == n, m.count == n, d.allSatisfy(\.isFinite) else { return nil }
        let dentro = m.map { $0 > 0.5 }, v = mediana(d, w, h), ordine = m.indices.filter { dentro[$0] }.map { v[$0] }.sorted()
        guard ordine.count >= 200, let ultimo = ordine.last else { return nil }
        let lo = ordine[ordine.count / 100], hi = ordine[min(ordine.count - 1, ordine.count * 995 / 1000)]
        // tutto alla stessa distanza (o il modello non ci ha capito niente): il rilievo gonfiato di sempre viene meglio
        guard ultimo > 0, hi - lo > 0.02 * abs(hi) else { return nil }
        let z = v.map { min(1, max(0, ($0 - lo) / (hi - lo))) }
        // sull'orlo la stima cade verso lo sfondo: vale quello che c'e' piu' dentro, lasciando scendere appena, cosi' una palla resta tonda
        let r = max(2, Int((Double(max(w, h)) / 170).rounded()))
        var sano = sottile(m.map { $0 > 0.9 }, w, h, r)
        let vicino = grossa(sano, w, h, r + 2)
        for i in 0..<n where dentro[i] && !vicino[i] { sano[i] = true }      // antenne e zampe: piu' strette dell'orlo, tengono la loro
        let f = allarga(z, sano, w, h)
        var o = z
        for i in 0..<n where !sano[i] { o[i] = max(min(z[i], f[i] + 0.02), f[i] - 0.05) }
        return allarga(o, dentro, w, h).map { UInt8(min(1, max(0, $0)) * 255 + 0.5) }
    }

    /// La stima di un'immagine intera, senza sagoma: un fondale. nil = tutto alla stessa distanza, o numeri storti.
    static func intera(_ d: [Float], _ w: Int, _ h: Int) -> [UInt8]? {
        guard w > 2, h > 2, d.count == w * h, d.allSatisfy(\.isFinite) else { return nil }
        let v = mediana(d, w, h), o = v.sorted(), lo = o[o.count / 100], hi = o[o.count * 99 / 100]
        guard hi > 0, hi - lo > 0.05 * abs(hi) else { return nil }
        return v.map { UInt8(min(1, max(0, ($0 - lo) / (hi - lo))) * 255 + 0.5) }
    }

    private static func mediana(_ d: [Float], _ w: Int, _ h: Int) -> [Float] {
        var o = d, q = [Float](repeating: 0, count: 9)
        for y in 1..<(h - 1) { for x in 1..<(w - 1) {
            var k = 0
            for b in -1...1 { for a in -1...1 { q[k] = d[(y + b) * w + x + a]; k += 1 } }
            for i in 1..<9 { let t = q[i]; var j = i - 1; while j >= 0, q[j] > t { q[j + 1] = q[j]; j -= 1 }; q[j + 1] = t }
            o[y * w + x] = q[4]
        } }
        return o
    }
    /// Toglie `giri` punti tutto attorno. `orlo`: il bordo dell'immagine conta come fuori.
    private static func sottile(_ b: [Bool], _ w: Int, _ h: Int, _ giri: Int, orlo: Bool = true) -> [Bool] {
        var b = b
        for _ in 0..<giri {
            let p = b
            func fuori(_ x: Int, _ y: Int) -> Bool { x < 0 || y < 0 || x >= w || y >= h ? orlo : !p[y * w + x] }
            for y in 0..<h { for x in 0..<w where p[y * w + x] && (fuori(x - 1, y) || fuori(x + 1, y) || fuori(x, y - 1) || fuori(x, y + 1)) { b[y * w + x] = false } }
        }
        return b
    }
    private static func grossa(_ b: [Bool], _ w: Int, _ h: Int, _ giri: Int) -> [Bool] { sottile(b.map { !$0 }, w, h, giri, orlo: false).map { !$0 } }
    /// Riempie i punti che mancano, uno strato alla volta, con la media di quelli gia' buoni attorno.
    private static func allarga(_ z: [Float], _ buoni: [Bool], _ w: Int, _ h: Int) -> [Float] {
        var z = z, ok = buoni, fronte: [Int] = []
        func attorno(_ i: Int, _ f: (Int) -> Void) { let x = i % w, y = i / w; for b in max(0, y - 1)...min(h - 1, y + 1) { for a in max(0, x - 1)...min(w - 1, x + 1) where b * w + a != i { f(b * w + a) } } }
        var visto = ok
        for i in ok.indices where ok[i] { attorno(i) { j in if !visto[j] { visto[j] = true; fronte.append(j) } } }
        while !fronte.isEmpty {
            let nuovi = fronte.map { i -> Float in var s: Float = 0, c: Float = 0; attorno(i) { if ok[$0] { s += z[$0]; c += 1 } }; return s / max(1, c) }
            var poi: [Int] = []
            for (i, v) in zip(fronte, nuovi) { z[i] = v; ok[i] = true }
            for i in fronte { attorno(i) { j in if !visto[j] { visto[j] = true; poi.append(j) } } }
            fronte = poi
        }
        return z
    }
}

/// Larghezza e altezza scritte dentro un PNG o un JPEG in base64, senza aprire l'immagine: servono solo i primi punti del file. nil = non si capisce.
enum LatiImmagine {
    /// I byte di un "data:image/...;base64,".
    static func byte(_ u: String) -> Data? { u.firstIndex(of: ",").flatMap { Data(base64Encoded: String(u[u.index(after: $0)...])) } }
    static func dati(_ u: String) -> (w: Int, h: Int)? {
        guard let v = u.firstIndex(of: ","), u[..<v].hasSuffix(";base64") else { return nil }
        let testo = u[u.index(after: v)...]
        // la misura di un JPEG sta dopo i profili di colore: quasi sempre nei primi punti, se no si cerca piu' avanti
        for quanti in [64, 16_384, 262_144] {
            let p = testo.utf8.prefix(quanti), intero = p.count < quanti
            guard let s = String(p), let d = Data(base64Encoded: s) else { return nil }
            if let l = lati([UInt8](d)) { return l }
            if intero { return nil }
        }
        return nil
    }
    static func lati(_ b: [UInt8]) -> (w: Int, h: Int)? {
        func due(_ i: Int) -> Int { i + 1 < b.count ? Int(b[i]) << 8 | Int(b[i + 1]) : 0 }
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return b.count >= 24 ? (due(16) << 16 | due(18), due(20) << 16 | due(22)) : nil }
        guard b.starts(with: [0xFF, 0xD8]) else { return nil }
        var i = 2
        while i + 9 < b.count {
            guard b[i] == 0xFF else { return nil }
            let m = b[i + 1]
            if m == 0xFF { i += 1; continue }
            if (0xC0...0xCF).contains(m), ![0xC4, 0xC8, 0xCC].contains(m) { return (due(i + 7), due(i + 5)) }
            guard m != 0xDA, due(i + 2) >= 2 else { return nil }
            i += 2 + due(i + 2)
        }
        return nil
    }
}
