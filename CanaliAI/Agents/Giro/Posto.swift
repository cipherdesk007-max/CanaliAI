import Foundation

/// Il posto dove succede un atto: un cielo, un terreno, una stanza, dietro e sotto le figure. Lo stesso formato lo legge la pagina (posti-out/PIANO.md, sezione 2.1).
/// L'immagine la disegna l'AI (Fondali.swift). Se manca, il posto lo fa il motore con tipo, ora, materia, colori e luce: per questo quelli ci sono sempre.
struct Posto: Codable, Hashable, Sendable {
    enum Tipo: String, Codable, CaseIterable, Sendable { case terra, acqua, sottacqua, cielo, stanza, spazio, dentro }
    enum Ora: String, Codable, CaseIterable, Sendable { case giorno, tramonto, notte }
    enum Materia: String, Codable, CaseIterable, Sendable { case sabbia, erba, roccia, neve, terriccio, asfalto, legno, piastrelle, acqua, nessuna }
    struct Colori: Codable, Hashable, Sendable { var alto: String, orizzonte: String, terra: String }
    /// `az` nel riferimento della camera: 0 = da dietro a chi guarda, positivo = da destra.
    struct Luce: Codable, Hashable, Sendable { var az: Double, el: Double, colore: String, forza: Double }
    var tipo: Tipo, ora: Ora, materia: Materia, dice: String
    var inglese: String? = nil
    var colori: Colori, luce: Luce
    /// Dove sta l'orizzonte nell'immagine, 0...1 dall'alto.
    var orizzonte: Double? = nil
    /// data URL: JPEG verticale, e PNG grigia con la stessa cornice (chiaro = vicino).
    var immagine: String? = nil, profondita: String? = nil, generata: Bool? = nil

    static let largo = 448, alto = 672, massimo = 3, pesoMassimo = 400_000
    static let orizzonti = 0.15...0.75, orizzonteSolito = 0.42

    /// Un posto completo, coi colori e la luce della tabella.
    init(_ tipo: Tipo, _ ora: Ora = .giorno, _ materia: Materia? = nil, dice: String? = nil, inglese: String? = nil, lato: Double = -1) {
        let m = Self.materia(tipo, materia)
        self.tipo = tipo; self.ora = ora; self.materia = m
        self.dice = dice.map { String($0.prefix(90)) }.flatMap { $0.isEmpty ? nil : $0 } ?? Self.nome(tipo, m)
        self.inglese = inglese.map { String($0.prefix(90)) }.flatMap { $0.isEmpty ? nil : $0 }
        colori = Self.colori(tipo, ora, m); luce = Self.luce(tipo, ora, lato: lato)
    }

    // MARK: tabelle: valgono per qualsiasi argomento

    /// Che cosa puo' esserci per terra: il mare ha l'acqua, il cielo niente.
    static func materia(_ t: Tipo, _ m: Materia?) -> Materia {
        switch t {
        case .acqua: return .acqua
        case .cielo, .spazio, .dentro: return .nessuna
        case .terra: return m.flatMap { [.sabbia, .erba, .roccia, .neve, .terriccio, .asfalto].contains($0) ? $0 : nil } ?? .erba
        case .sottacqua: return m.flatMap { [.sabbia, .roccia].contains($0) ? $0 : nil } ?? .sabbia
        case .stanza: return m.flatMap { [.legno, .piastrelle, .roccia, .asfalto].contains($0) ? $0 : nil } ?? .legno
        }
    }
    static func nome(_ t: Tipo, _ m: Materia) -> String {
        switch t {
        case .terra: ["sabbia": "una distesa di sabbia", "erba": "un prato", "roccia": "una distesa di roccia", "neve": "una distesa di neve", "terriccio": "un campo di terra", "asfalto": "una strada"][m.rawValue] ?? "un prato"
        case .acqua: "il mare aperto"
        case .sottacqua: "sott'acqua"
        case .cielo: "in mezzo al cielo"
        case .stanza: "una stanza"
        case .spazio: "lo spazio"
        case .dentro: "dentro la materia"
        }
    }
    static func nomeInglese(_ t: Tipo, _ m: Materia) -> String {
        switch t {
        case .terra: ["sabbia": "sandy desert plain", "erba": "green meadow with rolling hills", "roccia": "rocky highland plain", "neve": "snowy plain with distant mountains", "terriccio": "plain of brown earth", "asfalto": "wide paved square at the edge of town"][m.rawValue] ?? "green meadow with rolling hills"
        case .acqua: "calm open sea"
        case .sottacqua: "clear blue sea with a sandy bottom"
        case .cielo: "bright sky above a sea of clouds"
        case .stanza: m == .piastrelle ? "bright tiled room with a large window" : "bright workshop room with a large window"
        case .spazio: "deep space with a colorful nebula"
        case .dentro: "soft glowing translucent matter in layers"
        }
    }
    static func colori(_ t: Tipo, _ o: Ora, _ m: Materia) -> Colori {
        func c(_ a: String, _ b: String, _ c: String) -> Colori { .init(alto: a, orizzonte: b, terra: c) }
        let cielo = o == .giorno ? ("#2f7fe0", "#bfe3f7") : o == .tramonto ? ("#3f5fc0", "#ffb27a") : ("#10204e", "#4a62b0")
        switch t {
        case .terra:
            let chiara = ["sabbia": "#d9a662", "erba": "#6fae3a", "roccia": "#a07a58", "neve": "#e8f1fb", "terriccio": "#7a4a2c", "asfalto": "#5a5f6b"][m.rawValue] ?? "#6fae3a"
            return c(cielo.0, cielo.1, o == .notte ? scuro(chiara, 0.45) : o == .tramonto ? scuro(chiara, 0.88) : chiara)
        case .acqua: return c(cielo.0, cielo.1, o == .giorno ? "#0f6f9e" : o == .tramonto ? "#24568c" : "#0c2f52")
        case .sottacqua: return o == .notte ? c("#155a9a", "#0a2f62", "#4f5f6a") : c("#38b6e8", "#0f5f9e", "#c9b48a")
        case .cielo: return c(cielo.0, cielo.1, o == .giorno ? "#dcecf8" : o == .tramonto ? "#8f7fa8" : "#26386e")
        case .stanza:
            let p = m == .piastrelle ? ("#2f9f96", "#bfe0d8", "#e3d6c0") : m == .legno ? ("#4f9bd0", "#e9c79a", "#a8683a") : ("#4a7fb0", "#d8cfc0", "#8a8078")
            let k = o == .giorno ? 1 : o == .tramonto ? 0.85 : 0.5
            return c(scuro(p.0, k), scuro(p.1, k), scuro(p.2, k))
        case .spazio: return c("#1b2a7a", "#7a4fc0", "#122a5c")
        case .dentro: return c("#7a1f4e", "#ff8a6a", "#c23a4e")
        }
    }
    static func luce(_ t: Tipo, _ o: Ora, lato: Double = -1) -> Luce {
        let l = lato < 0 ? -1.0 : 1.0
        switch t {
        case .stanza: return .init(az: 45 * l, el: 40, colore: o == .notte ? "#ffd9a0" : "#ffeccb", forza: o == .notte ? 0.8 : 1)
        case .sottacqua: return .init(az: 20 * l, el: 70, colore: "#d8fbff", forza: o == .notte ? 0.7 : 1)
        case .spazio: return .init(az: 60 * l, el: 30, colore: "#fff4e2", forza: 1.2)
        case .dentro: return .init(az: 40 * l, el: 50, colore: "#ffe0cc", forza: 1)
        case .terra, .acqua, .cielo:
            return o == .giorno ? .init(az: 40 * l, el: 45, colore: "#fff1d8", forza: 1.1) : o == .tramonto ? .init(az: 55 * l, el: 20, colore: "#ffd0a0", forza: 1) : .init(az: 40 * l, el: 35, colore: "#b0c6ff", forza: 0.75)
        }
    }
    static func scuro(_ hex: String, _ k: Double) -> String {
        guard hex.count == 7, let n = Int(hex.dropFirst(), radix: 16) else { return hex }
        func f(_ v: Int) -> Int { max(0, min(255, Int((Double(v) * k).rounded()))) }
        return String(format: "#%02x%02x%02x", f(n >> 16 & 255), f(n >> 8 & 255), f(n & 255))
    }

    // MARK: controllo

    /// Quello che non va nell'immagine: si toglie lei e il posto resta. nil = va bene, o non c'e'.
    var guastoImmagine: String? {
        guard let i = immagine else { return profondita == nil ? nil : "profondita' senza immagine" }
        guard i.hasPrefix("data:image/jpeg;base64,"), i.utf8.count <= Self.pesoMassimo, let l = LatiImmagine.dati(i), min(l.w, l.h) >= 64, l.w * l.h <= 5_000_000, abs(Double(l.w) / Double(l.h) - 2.0 / 3) < 0.03 else { return "immagine non valida" }
        guard generata == true else { return "immagine senza provenienza" }
        guard let n = inglese, (1...90).contains(n.count), let o = orizzonte, Self.orizzonti.contains(o) else { return "immagine senza descrizione o senza orizzonte" }
        return nil
    }
    var guastaProfondita: Bool { profondita.map { p in immagine.map { p.utf8.count > Self.pesoMassimo || !SoggettoCreato.mappaBuona(p, $0) } ?? true } ?? false }
    var guasti: [String] {
        var out: [String] = []
        if !(1...90).contains(dice.count) || inglese.map({ !(1...90).contains($0.count) }) == true { out.append("nome non valido") }
        if [colori.alto, colori.orizzonte, colori.terra, luce.colore].contains(where: { $0.range(of: #"^#[0-9a-f]{6}$"#, options: .regularExpression) == nil }) { out.append("colore non valido") }
        if !(-180...180).contains(luce.az) || !(0...80).contains(luce.el) || !(0.4...1.6).contains(luce.forza) { out.append("luce non valida") }
        if let o = orizzonte, !Self.orizzonti.contains(o) { out.append("orizzonte fuori misura") }
        if let g = guastoImmagine { out.append(g) } else if guastaProfondita { out.append("profondita' non valida") }
        return out
    }
    /// Lo stesso posto senza quello che non si puo' disegnare. nil = non si salva nemmeno il resto.
    var sano: Posto? {
        var p = self
        if let o = p.orizzonte, !Self.orizzonti.contains(o) { p.orizzonte = nil }
        if p.guastoImmagine != nil { p.immagine = nil; p.profondita = nil; p.generata = nil }
        if p.guastaProfondita { p.profondita = nil }
        return p.guasti.isEmpty ? p : nil
    }
}

/// I posti di un video e quale tocca a ogni atto. Stanno nel lavoro (Giro.Lavoro.posti): la scena ne porta una copia, e chi la riscrive la riprende da qui.
struct PostiVideo: Codable, Hashable, Sendable {
    var voci: [String: Posto], atti: [String: String]
    /// Il disegno e' gia' stato provato: riaprendo il lavoro non si rifa'.
    var disegnati: Bool? = nil
    init(voci: [String: Posto], atti: [String: String]) { self.voci = voci; self.atti = atti }

    private enum Chiavi: String, CodingKey { case voci, atti, disegnati }
    private struct Forse: Decodable { let p: Posto?; init(from d: Decoder) throws { p = try? Posto(from: d) } }
    /// Un posto che non si legge si salta: il video, le frasi e le figure non si perdono per un fondale.
    init(from d: Decoder) throws {
        let c = try? d.container(keyedBy: Chiavi.self)
        voci = ((try? c?.decode([String: Forse].self, forKey: .voci)) ?? [:])?.compactMapValues(\.p) ?? [:]
        atti = (try? c?.decode([String: String].self, forKey: .atti)) ?? [:]
        disegnati = try? c?.decode(Bool.self, forKey: .disegnati)
    }
}

extension Scena {
    /// La scena coi suoi posti: ogni atto ha il suo, o quello dell'atto prima; restano solo i posti usati e sani. Rifatta due volte da' la stessa scena.
    func con(_ P: PostiVideo?) -> Scena {
        guard let P else { return self }
        var s = self
        let buoni = P.voci.filter { $0.key.range(of: #"^P[1-3]$"#, options: .regularExpression) != nil }.compactMapValues(\.sano)
        guard !buoni.isEmpty, !atti.isEmpty else { return senzaPosti }
        var ora = atti.lazy.compactMap { P.atti[$0.id].flatMap { buoni[$0] == nil ? nil : $0 } }.first ?? buoni.keys.sorted()[0]
        for a in s.atti.indices {
            if let n = P.atti[s.atti[a].id], buoni[n] != nil { ora = n }
            s.atti[a].posto = ora
        }
        let usati = Set(s.atti.compactMap(\.posto))
        s.posti = buoni.filter { usati.contains($0.key) }
        return s
    }
    var senzaPosti: Scena { var s = self; s.posti = nil; for a in s.atti.indices { s.atti[a].posto = nil }; return s }
    /// Per i controlli di forma: le immagini le ha gia' guardate Posto.guasti, e leggerle come testo costa secondi.
    var senzaFondali: Scena { var s = self; s.posti = posti?.mapValues { var p = $0; p.immagine = nil; p.profondita = nil; return p }; return s }

    /// Le stesse regole della pagina: ogni posto nominato c'e', ogni posto e' usato, le immagini si leggono.
    var guastiPosti: [ErroreScena] {
        func no(_ d: String, _ m: String) -> ErroreScena { .init("posto_non_valido", d, m) }
        let P = posti ?? [:], usati = Set(atti.compactMap(\.posto))
        var e: [ErroreScena] = atti.filter { $0.posto.map { P[$0] == nil } ?? false }.map { no($0.id, "il posto \($0.posto ?? "") non c'e'") }
        if posti != nil, !(1...Posto.massimo).contains(P.count) { e.append(no("posti", "ne servono da 1 a \(Posto.massimo)")) }
        for (n, p) in P.sorted(by: { $0.key < $1.key }) {
            if n.range(of: #"^P[1-3]$"#, options: .regularExpression) == nil { e.append(no(n, "nome non valido")) }
            if !usati.contains(n) { e.append(no(n, "nessun atto lo usa")) }
            e += p.guasti.map { no(n, $0) }
        }
        return e
    }
}
