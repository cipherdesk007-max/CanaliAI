import Foundation

/// Cosa ha visto il telefono in una foto (Vision). Rettangoli in frazioni, y verso il basso.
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

/// Decisioni sulle foto: solo conti, provate senza telefono.
enum Giudizio {
    /// Voto da sommare a quello dell'archivio; nil = scartata (e il motivo va nel registro).
    static func voto(_ o: Osservazione, _ s: Soggetto) -> Double? {
        let gente = "\(s.inglese) \(s.descrizione)".range(of: Archivi.gente, options: [.regularExpression, .caseInsensitive]) != nil
        if o.utilita || o.testo > 0.05 { return nil }
        if !gente {
            // chi si riconosce non ha dato il permesso di stare in un video: niente volti in primo piano
            if o.volti.contains(where: { $0.area > 0.004 }) || o.persone.reduce(0, { $0 + $1.area }) > 0.10 { return nil }
        }
        if o.luce < 0.03 || o.luce > 0.93 || o.contrasto < 0.04 { return nil }
        let brutte = ["document", "screenshot", "diagram", "chart", "map", "printed_page", "receipt", "illustrations", "cartoon", "painting", "drawing", "logo", "text"]
        if !s.opera, brutte.contains(where: { (o.etichette[$0] ?? 0) > 0.6 }) { return nil }
        var v = (o.estetica ?? 0) * 3
        if let e = o.estetica, e < -0.45 { return nil }
        let radici = Archivi.radici(s).flatMap { $0 }
        if o.etichette.contains(where: { k, c in c > 0.3 && Storpia.parole(k.replacingOccurrences(of: "_", with: " ")).contains { p in radici.contains { p.hasPrefix($0) } } }) { v += 2 }
        if let a = principale(o)?.area { v += a < 0.02 ? -0.8 : a < 0.6 ? 0.5 : 0 }
        return v
    }

    /// Riquadro del soggetto: la sagoma piu' grande (o l'insieme, se sono vicine), altrimenti la zona che attira l'occhio.
    static func principale(_ o: Osservazione) -> Osservazione.Zona? {
        func insieme(_ z: [Osservazione.Zona]) -> Osservazione.Zona? {
            guard let g = z.max(by: { $0.area < $1.area }), g.area > 0.004 else { return nil }
            return z.filter { $0.area > g.area * 0.25 }.reduce(g) { .init(x0: min($0.x0, $1.x0), y0: min($0.y0, $1.y0), x1: max($0.x1, $1.x1), y1: max($0.y1, $1.y1)) }
        }
        return insieme(o.soggetti) ?? insieme(o.attenzione)
    }

    /// Parte della foto da tenere: abbastanza larga per il movimento di camera, senza portarsi dietro pixel che non si vedranno.
    static func taglio(larga: Int, alta: Int, soggetto z: Osservazione.Zona?, punto: [Double]?, verticale: Bool) -> Osservazione.Zona {
        let ia = Double(larga) / Double(alta), ar = verticale ? 9.0 / 16 : 16.0 / 9
        func fascia(_ a: Double, _ b: Double, _ c: Double, _ ritaglio: Double) -> (Double, Double) {
            let l = min(1, max(ritaglio * 1.75, min(b - a, ritaglio * 2.1) + ritaglio * 0.35)), m = min(max(c, l / 2), 1 - l / 2)
            return (m - l / 2, m + l / 2)
        }
        let b = z ?? .init(x0: 0.3, y0: 0.3, x1: 0.7, y1: 0.7)
        func centro(_ i: Int, _ a: Double, _ c: Double, _ r: Double) -> Double { let m = (a + c) / 2; guard c - a > r, let p = punto, p.count == 2 else { return m }; return m * 0.4 + p[i] * 0.6 }
        if ia > ar { let r = ar / ia, x = fascia(b.x0, b.x1, centro(0, b.x0, b.x1, r), r); return .init(x0: x.0, y0: 0, x1: x.1, y1: 1) }
        let r = ia / ar, y = fascia(b.y0, b.y1, centro(1, b.y0, b.y1, r), r)
        return .init(x0: 0, y0: y.0, x1: 1, y1: y.1)
    }
    /// Un riquadro della foto intera visto dentro al taglio.
    static func dentro(_ z: Osservazione.Zona, _ t: Osservazione.Zona) -> [Double] {
        func f(_ v: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (v - a) / max(1e-6, b - a))) }
        return [f(z.x0, t.x0, t.x1), f(z.y0, t.y0, t.y1), f(z.x1, t.x0, t.x1), f(z.y1, t.y0, t.y1)]
    }

    /// Filmato: quattro fotogrammi a un secondo l'uno dall'altro (luminanze 16x9, 0...255). Buono se si muove senza stacchi e senza cartelli neri.
    static func continuo(_ f: [[Double]]) -> Bool {
        guard f.count >= 3 else { return false }
        for x in f {
            let n = Double(max(1, x.count)), m: Double = x.reduce(0, +) / n
            if m < 12 || m > 235 { return false }
            let scarto: Double = x.map { abs($0 - m) }.reduce(0, +)
            if scarto / n < 6 { return false }
        }
        var d: [Double] = []
        for (a, b) in zip(f, f.dropFirst()) { let s: Double = zip(a, b).map { abs($0 - $1) }.reduce(0, +); d.append(s / Double(max(1, a.count))) }
        return d.allSatisfy { $0 < 26 } && d.reduce(0, +) > 0.6
    }
}
