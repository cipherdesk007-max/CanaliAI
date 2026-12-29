import Foundation

/// Un oggetto 3D vero, visto da ogni lato: lo inventa la rete 3D (Agents/Scultore3D) da un disegno ritagliato. Nella scena viaggiano solo numeri: un file .splat in base64 (Resources/Scene/lib/cs-macchie.js).
extension SoggettoCreato {
    struct Macchie: Codable, Hashable, Sendable {
        /// base64 senza "data:": 32 byte a macchia, le piu' importanti per prime.
        var dati: String
        /// parte -> riquadro sul disegno (4 numeri), stretto attorno all'oggetto.
        var zone: [String: [Double]]? = nil
        /// Da dove guardava il disegno: giro e altezza in radianti.
        var camera: [Double]? = nil
        /// Sta in aria: niente ombra per terra.
        var aria: Bool? = nil
        var credito: Credito? = nil, propria: Bool? = nil, generata: Bool? = nil, inglese: String? = nil

        static let minimo = 256, massimo = 65_536, byte = 32, peso = 2_796_204

        /// Le stesse regole di guastiMacchie e leggiSplat: un oggetto storto fermerebbe tutta la scena sulla pagina.
        func guasti(parti: [String]) -> [String] {
            var e: [String] = []
            if let x = Self.letti.guasto(dati) { e.append("macchie non valide: \(x)") }
            if let c = camera, c.count != 2 || !(-3.15...3.15).contains(c[0]) || !(-1.58...1.58).contains(c[1]) { e.append("camera non valida") }
            if credito == nil, propria != true, generata != true { e.append("oggetto senza provenienza") }
            if generata == true, credito != nil || propria == true { e.append("oggetto dell'AI con la provenienza di una foto") }
            for (k, z) in zone ?? [:] { let h = z.count / 2; if !parti.contains(k) || ![4, 6].contains(z.count) || z.contains(where: { !(0...1).contains($0) }) || (0..<h).contains(where: { z[$0 + h] <= z[$0] }) { e.append("zona non valida") } }
            return e
        }

        /// nil = va bene. Si guarda ogni macchia, non solo la misura del file.
        static func guasto(_ d: Data) -> String? {
            guard !d.isEmpty, d.count % byte == 0 else { return "misura del file" }
            let n = d.count / byte
            guard (minimo...massimo).contains(n) else { return "numero di macchie" }
            return d.withUnsafeBytes { p -> String? in
                func f(_ o: Int) -> Float { Float(bitPattern: UInt32(littleEndian: p.loadUnaligned(fromByteOffset: o, as: UInt32.self))) }
                var pieni = 0, lo = [Float](repeating: 1e9, count: 3), hi = [Float](repeating: -1e9, count: 3)
                for i in 0..<n {
                    let b = i * byte, q = (f(b), f(b + 4), f(b + 8))
                    // NaN e infinito cadono qui
                    guard abs(q.0) < 100, abs(q.1) < 100, abs(q.2) < 100 else { return "posizione" }
                    for k in 3..<6 { let s = f(b + k * 4); if !(s > 0 && s < 50) { return "misura di una macchia" } }
                    var l: Float = 0
                    for k in 28..<32 { let v = (Float(p[b + k]) - 128) / 128; l += v * v }
                    if l.squareRoot() < 0.3 { return "rotazione" }
                    if p[b + 27] > 25 { pieni += 1; for (k, v) in [q.0, q.1, q.2].enumerated() { lo[k] = min(lo[k], v); hi[k] = max(hi[k], v) } }
                }
                if pieni < minimo / 2 { return "quasi tutto trasparente" }
                return zip(hi, lo).map(-).max()! < 1e-3 ? "macchie tutte in un punto" : nil
            }
        }

        /// La stessa scena si controlla decine di volte mentre si compone: due megabyte si rileggono solo quando cambiano.
        private final class Letti: @unchecked Sendable {
            private let chiave = NSLock(); private var visti: [String: String] = [:]
            func guasto(_ s: String) -> String? {
                chiave.lock(); defer { chiave.unlock() }
                if let v = visti[s] { return v.isEmpty ? nil : v }
                let g = s.utf8.count > Macchie.peso ? "troppe" : Data(base64Encoded: s).map { Macchie.guasto($0) } ?? "dati illeggibili"
                if visti.count >= 6 { visti.removeAll() }
                visti[s] = g ?? ""
                return g
            }
        }
        private static let letti = Letti()
    }

    static let eventiMacchie = (insieme: ["propaga", "libera", "assorbe", "ricopre", "scalda", "raffredda", "batte", "forma", "evapora"] + SoggettoCreato.flussi.insieme, parte: ["accende", "scalda", "raffredda", "gonfia", "batte", "libera", "assorbe", "propaga", "ricopre"] + SoggettoCreato.flussi.parte)

    /// Cose che non poggiano per terra.
    private static let inAria = #"\b(?:planets?|moon|sun|stars?|earth|mars|venus|jupiter|saturn|mercury|neptune|uranus|asteroid|comet|meteor\w*|clouds?|airplane|aeroplane|plane|aircraft|jet|helicopter|satellite|space station|spaceship|drone|(?:hot air )?balloon|airship|virus|bacteri\w+|cells?|atom|molecule|blood cell|kite)\b"#

    /// Lo stesso soggetto di una figura disegnata, ma in 3D. nil = la rete ha dato una cosa che la pagina non accetterebbe.
    static func tondo(_ f: SoggettoCreato, _ o: Oggetto3D) -> SoggettoCreato? {
        guard let foto = f.foto, f.generata else { return nil }
        var x = f
        x.via = .macchie; x.foto = nil
        let stretto = LatiImmagine.dati(foto.immagine).map { Self.stretto($0.w, $0.h) } ?? [0, 0, 1, 1]
        func su(_ v: Double, _ k: Int) -> Double { let t: Double = (v - stretto[k]) / (stretto[k + 2] - stretto[k]); return min(1, max(0, t)) }
        let zone = (foto.zone ?? [:]).compactMapValues { (z: [Double]) -> [Double]? in
            let q: [Double] = [su(z[0], 0), su(z[1], 1), su(z[2], 0), su(z[3], 1)]
            return q[2] > q[0] && q[3] > q[1] ? q : nil
        }
        let en = foto.inglese ?? ""
        x.macchie = .init(dati: o.splat.base64EncodedString(), zone: zone.isEmpty ? nil : zone, camera: [min(3.14, max(-3.14, o.camera.first ?? 0)), min(1.57, max(-1.57, o.camera.last ?? 0))],
                          aria: en.range(of: inAria, options: [.regularExpression, .caseInsensitive]) != nil ? true : nil, generata: true, inglese: foto.inglese)
        return guasti([x.chiave: x]).isEmpty ? x : nil
    }
    /// Il ritaglio ha attorno un margine del 3% del lato lungo dell'oggetto (OcchioVision.scontorna): qui il riquadro senza margine.
    static func stretto(_ w: Int, _ h: Int) -> [Double] {
        let m = 0.03 / 1.06 * Double(max(w, h)), a = m / Double(w), b = m / Double(h)
        return a < 0.3 && b < 0.3 ? [a, b, 1 - a, 1 - b] : [0, 0, 1, 1]
    }
}

/// Quello che esce dalla rete 3D (Statua, ScultoreMacchie.swift): qui senza MLX, cosi' si prova senza telefono.
struct Oggetto3D: Sendable { var splat: Data, camera: [Double] = [0, 0] }

/// Le figure e gli oggetti dell'AI gia' fatti e non ancora approvati: ognuno costa minuti e calore, quindi si fa una volta sola. Quelli approvati stanno in LibreriaCreati.
struct CreatiInProva: Sendable {
    let cartella: URL
    /// Vedi LibreriaCreati.rete.
    var rete = ""
    static let nome = "In prova"
    private static let cassetti = ["tagliati", "interi", "dietro"]
    /// Una cosa vista da dietro non e' la stessa figura di quella vista davanti.
    private func lib(_ d: FiguraGenerata.Descrizione) -> LibreriaCreati { lib(d.dentro ? "tagliati" : d.dietro ? "dietro" : "interi") }
    private func lib(_ nome: String) -> LibreriaCreati { .init(cartella: cartella.appendingPathComponent(nome, isDirectory: true), tetto: 12, rete: rete) }

    /// Vale solo la stessa cosa, con lo stesso significato e la stessa vista: "albero" di un motore e "albero" di un bosco sono due oggetti.
    /// `finita` = il 3D c'e', o l'occhio l'ha scartato, o si e' gia' provato abbastanza: rifarlo non serve.
    func gia(_ d: FiguraGenerata.Descrizione) -> (s: SoggettoCreato, finita: Bool)? {
        // lo spaccato di una coppia puo' essere quello che un altro video usava da solo: sta nello stesso cassetto, col nome semplice
        guard let s = lib(d).prendi(chiave: SoggettoCreato.chiave(d.id)) ?? (d.coppia ? lib(d).prendi(chiave: SoggettoCreato.chiave(d.cosa)) : nil), s.generata, let en = s.inglese, FotoCreata.inglese(en, d.inglese) else { return nil }
        return (s, s.via == .macchie || tentativi(d) >= LibreriaCreati.tentativi3D)
    }
    func conserva(_ d: FiguraGenerata.Descrizione, _ s: SoggettoCreato) { try? lib(d).salva(s) }
    func tentativi(_ d: FiguraGenerata.Descrizione) -> Int { lib(d).tentativi(SoggettoCreato.chiave(d.id)) }
    func segna(_ d: FiguraGenerata.Descrizione, _ n: Int) { lib(d).segna(SoggettoCreato.chiave(d.id), n) }
    func togli(_ chiave: String) { for x in Self.cassetti { lib(x).togli(chiave) } }
    /// Piace alla persona: passa nella libreria, coi tentativi di 3D gia' fatti da quel disegno.
    func approva(_ s: SoggettoCreato, in l: LibreriaCreati) throws {
        let n = Self.cassetti.map { lib($0) }.filter { $0.ha(s) }.map { $0.tentativi(s.chiave) }.max() ?? 0
        try l.salva(s)
        if n > l.tentativi(s.chiave) { l.segna(s.chiave, n) }
        togli(s.chiave)
    }
}
