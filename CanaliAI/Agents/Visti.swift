import Foundation

// Quello che l'utente VEDE del lavoro dell'AI: miniature delle pagine e fotogrammi guardati. Solo logica e file (prove in tools/prove/consegna).
// Piccole, poche e a scadenza: non devono pesare su memoria, calore o spazio.

/// Un fotogramma che l'app ha guardato davvero, con quello che ha trovato e corretto.
struct FotogrammaVisto: Codable, Hashable {
    /// Percorso dentro Documents.
    var file: String
    /// Secondo del video.
    var t: Double? = nil
    /// Prima scena = 0.
    var scena: Int? = nil
    /// Com'era prima della correzione.
    var prima: Bool? = nil
    /// Quello che si vede, per i file dati dall'utente (misure, mai indovinato).
    var visto: String? = nil
    var trovato: String? = nil
    var corretto: String? = nil
    /// Il controllo delle immagini l'ha guardato davvero. nil = non ancora, o non ha risposto.
    var controllato: Bool? = nil

    var dove: String { [scena.map { "Scena \($0 + 1)" }, t.map { String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) }].compactMap { $0 }.joined(separator: " · ") }
    var didascalia: String {
        var r: [String] = []
        if let visto { r.append(visto) }
        if let trovato { r.append((prima == true ? "prima: " : "trovato: ") + trovato) }
        if let corretto { r.append("corretto: \(corretto)") }
        return r.isEmpty ? (controllato == true ? "nessun difetto trovato" : "non ancora controllato") : r.joined(separator: "; ")
    }
}

/// Quali fotogrammi del nostro video si tengono da mostrare, mentre il video si disegna. Le immagini passano comunque (servono al video): qui si sceglie.
struct FotogrammiDelVideo {
    /// In tutto, compreso il "prima" delle scene rifatte.
    static let massimo = 12
    /// Quello che scrive SceneRenderer se il controllo non ha risposto.
    static let nonGuardato = "controllo non riuscito: guarda il video prima di pubblicarlo"
    /// Durata di ogni scena.
    let durate: [Double]
    private(set) var visti: [FotogrammaVisto] = []
    /// Il disegno ricomincia da capo quando si corregge: da li' in poi e' il "dopo".
    private(set) var giro = 0
    private var ultimo = 0.0

    init(durate: [Double]) { self.durate = durate.map { $0.isFinite ? max(0, $0) : 0 } }

    /// Dove cade il secondo `t`: la scena, e a che punto della scena (0...1).
    func scena(_ t: Double) -> (Int, Double)? {
        var da = 0.0
        for (i, d) in durate.enumerated() {
            if t < da + d || i == durate.count - 1 { return d > 0 ? (i, min(1, max(0, (t - da) / d))) : nil }
            da += d
        }
        return nil
    }
    /// Quali scene si mostrano: tutte se sono poche, altrimenti sparse su tutto il video.
    private var scelte: Set<Int> {
        let n = durate.count, m = Self.massimo - 4
        return n <= m ? Set(0..<n) : Set((0..<m).map { $0 * (n - 1) / max(1, m - 1) })
    }
    /// Si disegna il secondo `t`: nome del file se questo fotogramma va tenuto (uno per scena, non quello appena entrato), nil = lascia stare.
    mutating func vuole(_ t: Double) -> String? {
        if t + 1 < ultimo { giro += 1 }
        ultimo = t
        guard let (s, p) = scena(t), scelte.contains(s), p >= 0.3 || (durate[s] < 3.2 && p >= 0.1) else { return nil }
        // rifatto: si rifotografa tutto, poi `conclude` tiene tutti e due solo dove c'era un difetto
        if visti.contains(where: { $0.scena == s && $0.file.contains("-\(giro).jpg") }) { return nil }
        guard visti.count < Self.massimo || giro > 0 else { return nil }
        return "s\(s + 1)-\(giro).jpg"
    }
    mutating func tieni(_ file: String, t: Double) {
        guard let (s, _) = scena(t) else { return }
        visti.append(FotogrammaVisto(file: file, t: (t * 10).rounded() / 10, scena: s))
    }

    /// Mette accanto a ogni fotogramma le note del controllo (SceneQA.notes) e dice quali file non servono piu'.
    mutating func conclude(_ note: [String]) -> (visti: [FotogrammaVisto], via: [String]) {
        let n = note.compactMap(NotaScena.leggi), si = !note.isEmpty && !note.contains(Self.nonGuardato)
        for i in visti.indices { visti[i].controllato = si ? true : nil }
        var out: [FotogrammaVisto] = [], via: [String] = []
        for s in Set(visti.compactMap(\.scena)).sorted() {
            let suoi = visti.filter { $0.scena == s }, mie = n.filter { $0.scena == s }
            let difetti = mie.compactMap(\.trovato), rimedi = mie.compactMap(\.corretto)
            // le correzioni fatte prima di disegnare sono gia' nel primo giro; quelle dopo stanno solo nel secondo
            guard var u = suoi.last else { continue }
            if suoi.count > 1, difetti.isEmpty { via += suoi.dropLast().map(\.file) } else {
                for var a in suoi.dropLast() { a.prima = true; a.trovato = difetti.joined(separator: ", "); out.append(a) }
                if suoi.count == 1, !difetti.isEmpty { u.trovato = difetti.joined(separator: ", ") }
            }
            if !rimedi.isEmpty { u.corretto = rimedi.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ") }
            out.append(u)
        }
        if out.count > Self.massimo {
            // si tolgono per primi quelli a posto
            for i in out.indices.reversed() where out.count > Self.massimo && out[i].trovato == nil && out[i].corretto == nil { via.append(out[i].file); out.remove(at: i) }
            via += out.dropFirst(Self.massimo).map(\.file); out = Array(out.prefix(Self.massimo))
        }
        visti = out
        return (out, via)
    }
    /// Una riga per la chat.
    static func riassunto(_ v: [FotogrammaVisto]) -> String {
        guard !v.isEmpty else { return "" }
        guard v.contains(where: { $0.controllato == true }) else { return "\(v.count) fotogrammi da guardare: il controllo automatico non ha risposto" }
        let male = Set(v.filter { $0.trovato != nil }.compactMap(\.scena)).count, bene = Set(v.filter { $0.corretto != nil }.compactMap(\.scena)).count
        return "guardati \(v.count) fotogrammi" + (male == 0 && bene == 0 ? ": nessun difetto trovato" : (male > 0 ? ", difetti in \(male) \(male == 1 ? "scena" : "scene")" : "") + (bene > 0 ? ", \(bene) \(bene == 1 ? "corretta" : "corrette")" : ""))
    }
}

/// Una riga del controllo immagini ("scena 3 corretta: piu' luce", "scena 2, trovato: troppo buia"), come la scrive SceneQA.notes.
struct NotaScena: Equatable {
    var scena: Int
    var trovato: String?
    var corretto: String?
    static func leggi(_ s: String) -> NotaScena? {
        guard s.hasPrefix("scena "), let due = s.range(of: ": ") else { return nil }
        let testa = s[..<due.lowerBound].dropFirst(6), n = testa.prefix { $0.isNumber }
        guard let i = Int(n), i > 0 else { return nil }
        let cosa = String(s[due.upperBound...]), resto = testa.dropFirst(n.count)
        if resto == " corretta" { return .init(scena: i - 1, corretto: cosa) }
        return resto == ", trovato" || resto == ", resta" ? .init(scena: i - 1, trovato: cosa) : nil
    }
}

extension Visione {
    /// Cosa si e' misurato nel punto `t` di un filmato dell'utente. nil = li' non si e' visto niente.
    func parole(_ t: Double) -> String? {
        guard utile, let p = pezzi.first(where: { t >= $0.inizio - 0.05 && t < $0.inizio + $0.secondi + 0.05 }) else { return nil }
        var r = [p.fermo ? "scena quasi ferma" : p.movimento > 0.06 ? "molto movimento" : "movimento calmo", p.luce < 0.12 ? "buia" : p.luce > 0.75 ? "molto chiara" : p.saturazione < 0.15 ? "colori spenti" : p.saturazione > 0.55 ? "colori forti" : "luce normale"]
        if p.scritte { r.append("scritte") }
        if let v = p.viso, v > 0.08 { r.append(v > 0.35 ? "viso in primo piano" : "una persona") }
        r.append(String(format: "inquadratura di %.1f s", p.secondi).replacingOccurrences(of: ".", with: ","))
        return r.joined(separator: ", ")
    }
}

/// Dove stanno su disco i percorsi scritti nelle schede: "Miniature/..." nella cache (iOS puo' svuotarla), il resto in Documents.
enum Immagini {
    static let miniature = "Miniature"
    static func url(_ p: String, documenti: URL, cache: URL) -> URL? {
        guard !p.isEmpty, !p.hasPrefix("/"), !p.split(separator: "/").contains("..") else { return nil }
        return (p.hasPrefix(miniature + "/") ? cache : documenti).appendingPathComponent(p)
    }
    static func url(_ p: String) -> URL? {
        let f = FileManager.default
        return url(p, documenti: f.urls(for: .documentDirectory, in: .userDomainMask)[0], cache: f.urls(for: .cachesDirectory, in: .userDomainMask)[0])
    }
}
