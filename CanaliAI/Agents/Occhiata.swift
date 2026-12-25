import Foundation

// Cosa si vede in un video mentre scorre: solo NUMERI. Un'immagine arriva, si misura e si butta; niente disco, niente modello.
// Vale per il lettore ufficiale di YouTube (immagini dello schermo) e per i filmati tuoi (fotogrammi letti dal file).

/// Una piccola immagine in memoria: `rgb` ha 3 byte per punto, riga per riga. `t` = secondi del video.
struct Quadro {
    let w: Int, h: Int
    let rgb: [UInt8]
    let t: Double
    init?(w: Int, h: Int, rgb: [UInt8], t: Double) {
        guard w >= 16, h >= 9, rgb.count == w * h * 3, t.isFinite else { return nil }
        (self.w, self.h, self.rgb, self.t) = (w, h, rgb, t)
    }
}

/// Le misure di un'immagine sola.
struct Misura: Hashable {
    static let gx = 16, gy = 9
    var t: Double
    var luce = 0.0, contrasto = 0.0, saturazione = 0.0
    /// Quanta parte dell'immagine ha righe di contorni fitti e ordinati, come le scritte (0...1). E' una stima.
    var scritte = 0.0
    /// Quanta parte e' fatta di zone piatte, come in un disegno o in una grafica.
    var piatto = 0.0
    var griglia: [Float] = []          // luce media in 16x9 caselle, per movimento e tagli
    var colori: [Float] = []           // istogramma 4x4x4
    var nero: Bool { luce < 0.012 && contrasto < 0.012 }
    /// Nero in almeno il 90% delle caselle, e quelle accese stanno solo ai bordi: il marchio o i tasti del lettore, non il video. Un cielo stellato ha luci anche in mezzo.
    var quasiNero: Bool {
        if nero { return true }
        let fondo = griglia.sorted()[griglia.count / 2], accese = griglia.indices.filter { griglia[$0] - fondo > 0.004 }
        return fondo < 0.012 && accese.count * 10 <= griglia.count && accese.allSatisfy { let r = $0 / Self.gx, c = $0 % Self.gx; return r < 2 || r >= Self.gy - 2 || c == 0 || c == Self.gx - 1 }
    }

    init(_ q: Quadro) {
        t = q.t
        let w = q.w, h = q.h, n = w * h
        var y = [Float](repeating: 0, count: n), somma = 0.0, quadrati = 0.0, sat = 0.0
        colori = [Float](repeating: 0, count: 64)
        griglia = [Float](repeating: 0, count: Self.gx * Self.gy)
        var quanti = [Float](repeating: 0, count: Self.gx * Self.gy)
        for r in 0..<h { for c in 0..<w {
            let i = r * w + c, k = i * 3
            let a = Int(q.rgb[k]), b = Int(q.rgb[k + 1]), d = Int(q.rgb[k + 2])
            let l = (0.2126 * Double(a) + 0.7152 * Double(b) + 0.0722 * Double(d)) / 255
            y[i] = Float(l); somma += l; quadrati += l * l
            let mx = max(a, b, d), mn = min(a, b, d)
            if mx > 0 { sat += Double(mx - mn) / Double(mx) }
            colori[(a >> 6) * 16 + (b >> 6) * 4 + (d >> 6)] += 1
            let g = (r * Self.gy / h) * Self.gx + c * Self.gx / w
            griglia[g] += Float(l); quanti[g] += 1
        } }
        luce = somma / Double(n)
        contrasto = max(0, quadrati / Double(n) - luce * luce).squareRoot()
        saturazione = sat / Double(n)
        for i in colori.indices { colori[i] /= Float(n) }
        for i in griglia.indices where quanti[i] > 0 { griglia[i] /= quanti[i] }
        // scritte: in una casella molti salti netti chiaro-scuro lungo la riga, e quasi solo due toni
        let cw = 12, ch = 8
        var caselle = 0, piene = 0, piatte = 0
        for r0 in stride(from: 0, to: h - ch + 1, by: ch) { for c0 in stride(from: 0, to: w - cw + 1, by: cw) {
            var salti = 0, basso = Float(1), alto = Float(0), righe = 0
            for r in r0..<(r0 + ch) {
                var suoi = 0
                for c in c0..<(c0 + cw) {
                    let v = y[r * w + c]
                    basso = min(basso, v); alto = max(alto, v)
                    if c > c0, abs(v - y[r * w + c - 1]) > 0.28 { suoi += 1 }
                }
                salti += suoi
                if suoi >= 2 { righe += 1 }
            }
            caselle += 1
            if alto - basso < 0.035 { piatte += 1 }
            if salti >= ch * 2, righe >= ch / 2, alto - basso > 0.45 {
                var estremi = 0
                for r in r0..<(r0 + ch) { for c in c0..<(c0 + cw) { let v = (y[r * w + c] - basso) / (alto - basso); if v < 0.25 || v > 0.75 { estremi += 1 } } }
                if estremi * 10 >= cw * ch * 7 { piene += 1 }
            }
        } }
        if caselle > 0 { scritte = Double(piene) / Double(caselle); piatto = Double(piatte) / Double(caselle) }
    }
    /// Differenza di luce casella per casella, 0...1.
    func mosso(_ b: Misura) -> Double { zip(griglia, b.griglia).reduce(0) { $0 + Double(abs($1.0 - $1.1)) } / Double(max(1, griglia.count)) }
    /// Differenza fra i colori, 0...1.
    func colore(_ b: Misura) -> Double { zip(colori, b.colori).reduce(0) { $0 + Double(abs($1.0 - $1.1)) } / 2 }
}

/// Cosa si e' visto davvero di un video, in numeri. Quello che manca resta nil: non si tira a indovinare.
struct Visione: Codable, Hashable {
    enum Esito: String, Codable { case bene, nero, fermo, poco }
    enum Fattura: String, Codable { case disegno, ripresa, incerta }
    struct Pezzo: Codable, Hashable {
        var inizio: Double, secondi: Double
        /// 0 = fermo, 1 = tutto si muove.
        var movimento: Double
        var luce: Double, saturazione: Double
        var scritte: Bool
        /// Altezza del viso piu' grande sull'altezza dell'immagine; nil = non misurata, 0 = nessun viso.
        var viso: Double? = nil
        /// Nota corta del modello con vista (che tipo di scena e', mai nomi ne' parole lette).
        var nota: String? = nil
        /// La telecamera sta ferma a lungo su qualcosa che cambia poco.
        var fermo: Bool { movimento < 0.012 }
    }
    var esito: Esito
    var pezzi: [Pezzo] = []
    /// Quante immagini, e quanti secondi di video diversi si sono visti.
    var campioni = 0
    var visti = 0.0
    var durata: Double? = nil
    var luce = 0.0, contrasto = 0.0, saturazione = 0.0
    /// Fino a 4 colori, dal piu' presente.
    var tavolozza: [String] = []
    var fattura = Fattura.incerta
    /// true = i tagli piu' rapidi di circa mezzo secondo non si potevano contare.
    var rado = false
    /// Durata tipica di un'inquadratura.
    var taglio: Double? { pezzi.isEmpty ? nil : pezzi.map(\.secondi).sorted()[pezzi.count / 2] }
    var intero: Bool { durata.map { visti >= $0 * 0.85 } ?? false }
    var utile: Bool { esito == .bene }
}

/// Raccoglie le misure una alla volta (le immagini le butta chi chiama) e alla fine dice cosa ha visto.
struct Occhiata {
    private(set) var misure: [Misura] = []
    private var visi: [(t: Double, alto: Double)] = []
    private var visiMisurati = false
    private var note: [(t: Double, testo: String)] = []
    static let massimo = 3000

    mutating func guarda(_ q: Quadro) {
        guard misure.count < Self.massimo else { return }
        misure.append(Misura(q))
    }
    /// `alto`: altezza del viso piu' grande (0 = guardato, nessun viso).
    mutating func viso(_ alto: Double, t: Double) { visiMisurati = true; visi.append((t, alto)) }
    mutating func nota(_ s: String, t: Double) { note.append((t, String(s.prefix(160)))) }

    /// Il telefono sta dando un rettangolo nero al posto del video: almeno 6 immagini, su 4 secondi di video che va avanti, tutte uguali e nere.
    /// Su iOS puo' succedere: il video lo disegna il telefono fuori dall'app. Un video che comincia al buio invece poi si accende.
    var tuttoNero: Bool {
        guard misure.count >= 6, let a = misure.map(\.t).min(), let b = misure.map(\.t).max(), b - a >= 4 else { return false }
        let accese = misure.filter { !$0.quasiNero }.map(\.t)
        // con un segno sopra si aspetta di piu': potrebbe essere una sigla che comincia al buio
        if accese.count * 50 <= misure.count { return b - a >= 8 || misure.allSatisfy(\.nero) }
        // all'inizio sul nero si vedono il titolo e i comandi del lettore, poi spariscono: se dopo resta tutto nero per 10 secondi, e' nero
        return accese.max().map { $0 < a + 6 && b - $0 >= 10 && misure.filter(\.quasiNero).count >= 12 } ?? true
    }

    func esito(durata: Double?) -> Visione {
        // le parti possono arrivare in ordine sparso: conta il tempo del video, e un istante si conta una volta
        var m: [Misura] = []
        for x in misure.sorted(by: { $0.t < $1.t }) where m.last.map({ x.t - $0.t > 0.01 }) ?? true { m.append(x) }
        var v = Visione(esito: .poco, campioni: m.count, durata: durata)
        guard m.count >= 4 else { v.esito = tuttoNero ? .nero : .poco; return v }
        let passi = zip(m, m.dropFirst()).map { $1.t - $0.t }, tipico = passi.sorted()[passi.count / 2]
        let salto = max(1.6, tipico * 4)          // oltre questo buco non si e' visto cosa c'era in mezzo
        v.visti = passi.reduce(0) { $0 + ($1 <= salto ? $1 : 0) } + min(tipico, 1)
        v.rado = tipico > 0.55
        if tuttoNero { v.esito = .nero; return v }
        guard v.visti >= 3 else { return v }
        // un taglio: luci e colori cambiano insieme e di colpo, molto piu' del solito nei dintorni. Una dissolvenza veloce conta come taglio.
        let mossi = zip(m, m.dropFirst()).map { $0.mosso($1) }, colori = zip(m, m.dropFirst()).map { $0.colore($1) }
        var tagli = Set<Int>()                    // indice della prima immagine DOPO il taglio
        for i in mossi.indices {
            if passi[i] > salto { tagli.insert(i + 1); continue }
            let vicini = (max(0, i - 4)...min(mossi.count - 1, i + 4)).filter { $0 != i }.map { mossi[$0] }.sorted()
            let solito = vicini.isEmpty ? 0 : vicini[vicini.count / 2]
            if (mossi[i] > 0.09 && mossi[i] > solito * 2.4 && colori[i] > 0.12) || (colori[i] > 0.42 && mossi[i] > 0.04 && mossi[i] > solito * 1.8) || mossi[i] > 0.3 { tagli.insert(i + 1) }
        }
        var inizio = 0
        for f in Array(tagli).sorted() + [m.count] {
            let g = Array(m[inizio..<f])
            defer { inizio = f }
            guard let a = g.first, let z = g.last else { continue }
            // un lampo o una dissolvenza di una sola immagine non e' un'inquadratura
            let fine = f < m.count && m[f].t - z.t <= salto ? m[f].t : z.t + min(tipico, 1)
            if g.count == 1, tipico < 0.3, let u = v.pezzi.last, a.t - (u.inizio + u.secondi) < 0.05 { v.pezzi[v.pezzi.count - 1].secondi = fine - u.inizio; continue }
            let dentro = zip(g, g.dropFirst()).map { $0.mosso($1) / max(0.5, ($1.t - $0.t) / 0.33) }
            func media(_ k: (Misura) -> Double) -> Double { g.reduce(0) { $0 + k($1) } / Double(g.count) }
            var p = Visione.Pezzo(inizio: a.t, secondi: max(0.05, fine - a.t), movimento: dentro.isEmpty ? 0 : dentro.reduce(0, +) / Double(dentro.count), luce: media(\.luce), saturazione: media(\.saturazione),
                                  scritte: g.filter { $0.scritte > 0.02 }.count * 3 >= g.count)
            if visiMisurati { p.viso = visi.filter { $0.t >= a.t - 0.01 && $0.t < fine }.map(\.alto).max() }
            p.nota = note.first { $0.t >= a.t - 0.01 && $0.t < fine }?.testo
            v.pezzi.append(p)
        }
        func media(_ k: (Misura) -> Double) -> Double { m.reduce(0) { $0 + k($1) } / Double(m.count) }
        v.luce = media(\.luce); v.contrasto = media(\.contrasto); v.saturazione = media(\.saturazione)
        // immagine fissa: il video va avanti ma non cambia niente (una foto con la musica, o il lettore bloccato)
        v.esito = mossi.allSatisfy { $0 < 0.0015 } && colori.allSatisfy { $0 < 0.004 } ? .fermo : .bene
        if v.esito == .fermo && v.luce < 0.02 && v.visti >= 4 { v.esito = .nero; v.pezzi = [] }   // nero con un filo di bordo: non si e' visto niente
        let piatto = media(\.piatto)
        v.fattura = piatto > 0.45 && v.saturazione > 0.12 ? .disegno : piatto < 0.12 && v.contrasto > 0.05 ? .ripresa : .incerta
        v.tavolozza = Self.tavolozza(m)
        return v
    }

    private static func tavolozza(_ m: [Misura]) -> [String] {
        var c = [Double](repeating: 0, count: 64)
        for x in m { for i in 0..<64 { c[i] += Double(x.colori[i]) } }
        let tot = max(1e-9, c.reduce(0, +))
        return c.enumerated().filter { $0.element / tot > 0.06 }.sorted { $0.element != $1.element ? $0.element > $1.element : $0.offset < $1.offset }.prefix(4).map { i, _ in
            String(format: "#%02x%02x%02x", (i / 16) * 64 + 32, (i / 4 % 4) * 64 + 32, (i % 4) * 64 + 32)
        }
    }
}

extension Occhiata {
    /// Per il modello con vista: solo che tipo di immagine e'. Niente nomi, niente testo letto.
    static func domanda(_ quante: Int) -> String {
        """
        Sono \(quante) immagini in ordine dallo stesso video. Per ognuna scrivi UNA riga: "1. tipo; inquadratura; cosa si vede".
        tipo = disegno animato, animazione 3D, ripresa vera, videogioco oppure grafica. inquadratura = da lontano, a mezza figura oppure da vicino.
        Se una persona parla in camera scrivi "persona che parla". Massimo 12 parole per riga. Niente nomi, niente testi da copiare. Se non si capisce scrivi "non si capisce".
        """
    }
    /// "1. ripresa vera; da vicino; una persona che parla": riga -> immagine. Quello che non torna si butta.
    static func note(_ s: String, quante: Int) -> [(Int, String)] {
        var t = s
        if let r = t.range(of: "</think>") { t = String(t[r.upperBound...]) }
        return t.components(separatedBy: .newlines).compactMap { riga in
            guard let r = riga.range(of: #"^\W*\d+[.):]\s*"#, options: .regularExpression), let n = Int(riga[r].filter(\.isNumber)), (1...max(1, quante)).contains(n) else { return nil }
            let x = riga[r.upperBound...].filter { $0.isLetter || $0.isNumber || " ;,'".contains($0) }.trimmingCharacters(in: .whitespaces)
            return x.count < 4 || x.contains("non si capisce") ? nil : (n - 1, String(x.prefix(120)))
        }
    }
}
