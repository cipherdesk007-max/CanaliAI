import Foundation

// Il laboratorio, il "mini pc" (PROGETTO 3.8 sexies): quando gli strumenti dell'app non bastano l'AI scrive un programmino in JavaScript,
// lo prova con esempi decisi PRIMA, rilegge l'errore, lo corregge e lo tiene. Qui c'e' il giro, senza telefono; la pagina chiusa che
// lo fa girare sta in LaboratorioBanco.swift (WebKit), in laboratorio.html e in laboratorio-lib.js.

/// Un dato JSON: quello che entra e quello che esce da un programmino. Testo e numeri, mai codice.
enum Dato: Codable, Equatable, Sendable {
    case nullo, vero(Bool), numero(Double), testo(String), lista([Dato]), oggetto([String: Dato])

    init(from d: Decoder) throws {
        let c = try d.singleValueContainer()
        if c.decodeNil() { self = .nullo } else if let b = try? c.decode(Bool.self) { self = .vero(b) } else if let n = try? c.decode(Double.self) { self = .numero(n) }
        else if let s = try? c.decode(String.self) { self = .testo(s) } else if let l = try? c.decode([Dato].self) { self = .lista(l) } else { self = .oggetto(try c.decode([String: Dato].self)) }
    }
    func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .nullo: try c.encodeNil()
        case .vero(let b): try c.encode(b)
        case .numero(let n): if n == n.rounded(), abs(n) < 1e15 { try c.encode(Int64(n)) } else { try c.encode(n) }
        case .testo(let s): try c.encode(s)
        case .lista(let l): try c.encode(l)
        case .oggetto(let o): try c.encode(o)
        }
    }
    init?(json: String) {
        // dentro una lista: cosi' anche un numero o un testo da soli si leggono su ogni sistema
        guard let v = try? JSONDecoder().decode([Dato].self, from: Data(("[" + json + "]").utf8)), v.count == 1 else { return nil }
        self = v[0]
    }
    var json: String {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? e.encode([self])).flatMap { String(data: $0, encoding: .utf8) }.map { String($0.dropFirst().dropLast()) } ?? "null"
    }
    var vuoto: Bool {
        switch self {
        case .nullo: true
        case .testo(let s): s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .lista(let l): l.isEmpty
        case .oggetto(let o): o.isEmpty
        default: false
        }
    }
    /// Come si legge: il testo senza virgolette, i numeri con la virgola, il resto com'e'.
    var leggibile: String {
        switch self {
        case .testo(let s): s
        case .numero: json.replacingOccurrences(of: ".", with: ",")
        case .vero(let b): b ? "sì" : "no"
        default: json
        }
    }
    /// Stessa forma (tipo, campi, tipo degli elementi), valori diversi.
    func come(_ f: Dato) -> Bool {
        switch (self, f) {
        case (.numero, .numero), (.testo, .testo), (.vero, .vero), (_, .nullo): return true
        case (.lista(let a), .lista(let b)): return b.first.map { x in a.allSatisfy { $0.come(x) } } ?? true
        case (.oggetto(let a), .oggetto(let b)): return b.allSatisfy { k, v in a[k]?.come(v) ?? false }
        default: return false
        }
    }
    var testi: [String] {
        switch self {
        case .testo(let s): [s]
        case .lista(let l): l.flatMap(\.testi)
        case .oggetto(let o): o.flatMap { [$0.key] + $0.value.testi }
        default: []
        }
    }
    /// `self` e' l'atteso: un numero scritto con 2 decimali vale fino al mezzo centesimo, uno intero deve tornare giusto.
    func torna(_ x: Dato) -> Bool {
        switch (self, x) {
        case (.numero(let a), .numero(let b)):
            let s = "\(a)", d = s.contains("e") || a == a.rounded() ? 0 : s.split(separator: ".").last?.count ?? 0
            return abs(a - b) <= (d == 0 ? max(1e-9, abs(a) * 1e-9) : 0.5000001 * pow(10, -Double(d)))
        case (.testo(let a), .testo(let b)):
            func p(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            return p(a) == p(b)
        case (.lista(let a), .lista(let b)): return a.count == b.count && zip(a, b).allSatisfy { $0.torna($1) }
        case (.oggetto(let a), .oggetto(let b)): return a.count == b.count && a.allSatisfy { k, v in b[k].map(v.torna) ?? false }
        default: return self == x
        }
    }
}

enum TipoProgrammino: String, Codable, Sendable {
    /// `fai(d)`: numeri, testo, tabelle, sottotitoli.
    case dati
    /// `disegna(p, t, d)`: un'immagine, o un disegno a tempo con t da 0 a 1.
    case disegno
}

/// Un esempio deciso prima di scrivere il programmino.
struct EsempioLab: Codable, Equatable, Sendable {
    var dati: Dato
    var atteso: Dato
    /// L'ha dato l'utente o l'app (e' giusto di sicuro). Quelli scritti dal modello possono essere sbagliati loro.
    var certo = false
}

/// Il programmino salvato: un pezzo di abilita'. Contiene solo il nostro codice, nessun accesso e nessun indirizzo.
struct Programmino: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var scopo: String
    var tipo: TipoProgrammino
    var codice: String
    /// Cosa fa, a parole: la vede l'utente.
    var spiegazione: String
    var esempi: [EsempioLab]
    var data = Date()
    /// Quante correzioni sono servite (0 = buono al primo colpo).
    var correzioni = 0
    /// Gli istanti con cui e' stato provato un disegno: un'immagine ferma si rifa' ferma, non sei volte uguale.
    var tempi: [Double]?
    /// Che cosa sa disegnare, se e' un componente per i video (Componenti.swift): con dati nuovi della stessa forma si riusa.
    var genere: String? = nil
    var chiavi: [String]? = nil

    /// I dati che l'utente scrive in chat ("3, 5, 8") nella forma con cui il programmino e' nato ({"v":[...]}). nil = non si capiscono: si chiede, non si indovina.
    func dati(scritti t: String) -> Dato? {
        let t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let forma = (esempi.map(\.dati).first { !$0.vuoto } ?? esempi.first?.dati), forma != .nullo else { return Dato(json: t) ?? .testo(t) }
        if let d = Dato(json: t), d.come(forma) { return d }
        return Self.adatta(t, forma)
    }
    private static func adatta(_ t: String, _ forma: Dato) -> Dato? {
        switch forma {
        case .testo: return t.isEmpty ? nil : .testo(t)
        case .numero: return numeri(t).flatMap { $0.count == 1 ? .numero($0[0]) : nil }
        case .lista(let l):
            if case .numero? = l.first { return numeri(t).map { .lista($0.map(Dato.numero)) } }
            guard case .testo? = l.first else { return nil }
            let taglio: Character = t.contains("\n") ? "\n" : t.contains(";") ? ";" : ","
            let v = t.split(separator: taglio).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return v.isEmpty ? nil : .lista(v.map(Dato.testo))
        case .oggetto(let o):
            guard o.count == 1, let (k, v) = o.first else { return nil }
            return adatta(t, v).map { .oggetto([k: $0]) }
        default: return nil
        }
    }
    /// "3, 5, 8", "3,5; 8", "1.200 euro e 40": numeri all'italiana. nil se manca un numero o uno non si legge (una data, "3-4").
    static func numeri(_ t: String) -> [Double]? {
        var out: [Double] = []
        for p in t.split(whereSeparator: { $0.isWhitespace || $0 == ";" }) where p.contains(where: \.isNumber) {
            let s = p.trimmingCharacters(in: CharacterSet(charactersIn: "0123456789-").inverted)
            for x in s.filter({ $0 == "," }).count > 1 ? s.components(separatedBy: ",") : [s] {
                var n = x
                if n.contains(",") { n = n.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
                else if n.range(of: #"^-?[1-9]\d{0,2}(\.\d{3})+$"#, options: .regularExpression) != nil { n = n.replacingOccurrences(of: ".", with: "") }
                guard n.range(of: #"^-?\d+(\.\d+)?$"#, options: .regularExpression) != nil, let v = Double(n) else { return nil }
                out.append(v)
            }
        }
        return out.isEmpty ? nil : out
    }
}

struct RisultatoLab: Sendable, Equatable {
    var dato = Dato.nullo
    /// Non c'erano dati veri: `dato` e' quello del primo esempio. Chi lo mostra lo dice.
    var daEsempio = false
    /// data URL JPEG o PNG, un fotogramma per istante: la scena li prende cosi' come sono.
    var immagini: [String] = []
    var testo: String { dato.leggibile }
}

enum EsitoLab: Sendable {
    case fatto(Programmino, RisultatoLab)
    /// Il programmino e' coerente ma non torna con un esempio inventato dal modello: decide l'utente. Non e' salvato.
    case dubbio(Programmino, RisultatoLab, domanda: String)
    case nonRiuscito(String)
}

// MARK: - Il banco: la pagina chiusa

struct RichiestaBanco: Codable, Sendable {
    var codice: String
    var dati: String
    var disegno = false
    var tempi: [Double] = [0]
    var secondi: Double = 3
    var larghezza = 1080
    var altezza = 1920
    /// 2/3: esce a 720x1280, abbastanza per un quadro nella scena e meno della meta' della memoria.
    var scala = 2.0 / 3
    var trasparente = false
    /// Senza sfondo del programmino, ma su fondo scuro: per far guardare un componente a chi lo giudica.
    var nudo: Bool? = nil
    var ora = (Date().timeIntervalSince1970 * 1000).rounded()
}
struct MisureBanco: Codable, Sendable { var vuote = 0, diverse = 0, stabile = true, fuori: [String] = [], scritte: [String] = []; var sopra: [String]? = nil, pieno: Double? = nil, bordo: Double? = nil }
struct EsitoBanco: Codable, Sendable {
    var ok: Bool
    /// errore, manca, tempo, memoria, grande, risposta, occupato, interrotto
    var tipo: String?
    var errore: String?
    var riga: Int?
    var log: [String]?
    var valore: String?
    var immagini: [String]?
    var misure: MisureBanco?

    static func no(_ tipo: String, _ errore: String) -> EsitoBanco { EsitoBanco(ok: false, tipo: tipo, errore: errore) }
    /// La risposta della pagina arriva da codice non fidato: oltre il tetto o non leggibile = errore, mai un'eccezione.
    static let tetto = 24_000_000
    static func leggi(_ s: String?) -> EsitoBanco {
        guard let s, s.utf8.count <= tetto else { return .no("grande", "Risposta troppo grande o mancante.") }
        return (try? JSONDecoder().decode(EsitoBanco.self, from: Data(s.utf8))) ?? .no("risposta", "La risposta non e' leggibile.")
    }
}
/// `apri` mette fuori l'AI e tiene il turno del chip; `chiudi` lo restituisce. In mezzo, un programmino per volta.
protocol BancoLab: Sendable {
    func apri() async throws
    func prova(_ r: RichiestaBanco) async -> EsitoBanco
    func chiudi() async
}
/// Il telefono non puo' adesso (caldo, poca memoria, app non davanti): non e' colpa del programmino, quindi non si corregge niente.
struct BancoFermo: LocalizedError { var motivo: String; /* true = ha sbagliato il programmino, non il telefono o i dati */ var suaColpa = false; var errorDescription: String? { motivo } }

// MARK: - Il giro

struct Laboratorio: Sendable {
    /// system, prompt, tetto di token -> risposta del modello.
    var scrivi: @Sendable (String, String, Int) async throws -> String
    var banco: any BancoLab
    static let correzioni = 3
    /// Per i componenti dei video: istruzioni loro, foglio e controlli diversi, meno prove e un'ora entro cui smettere.
    var componente: Foglio? = nil
    var prove = Laboratorio.correzioni
    var entro: Date? = nil
    struct Foglio: Sendable { var sistema: String, altezza: Int, controlla: @Sendable (MisureBanco) -> String? }
    static let maxCodice = 12_000

    /// La chiamata semplice. `esempi` quelli sicuri, se ci sono; altrimenti li scrive il modello prima del programmino.
    /// `scritte`: parole che nel disegno si devono leggere. `pagine`: testi letti su internet per capire come si fa, per controllare che
    /// nessuno ne copi il codice. Le richieste vietate (3.8 quater) si fermano prima di arrivare qui, come per ogni altro strumento.
    func crea(_ scopo: String, dati: Dato = .nullo, tipo: TipoProgrammino = .dati, esempi: [EsempioLab] = [], scritte: [String] = [], movimento: Bool = true,
              tempi: [Double]? = nil, pagine: [String] = [], passo: @Sendable (String) async -> Void = { _ in }) async -> EsitoLab {
        do {
            var esempi = Array(esempi.prefix(5)).map { e in var x = e; x.certo = true; return x }
            if tipo == .dati, esempi.isEmpty {
                await passo("Scrivo prima gli esempi con il risultato giusto")
                for _ in 0..<2 where esempi.isEmpty { esempi = Self.leggiEsempi(try await scrivi(Self.sistemaEsempi, Self.chiediEsempi(scopo, dati), 500)) }
                guard !esempi.isEmpty else { return .nonRiuscito("Non so ancora dire che risultato aspettarmi: dammi un esempio, con i dati e il risultato giusto.") }
            }
            let sistema = componente?.sistema ?? Self.sistema(tipo), richiesta = Self.chiediCodice(scopo, dati, tipo, esempi, scritte, movimento)
            let quando = tipo == .disegno ? tempi ?? (movimento ? Self.sei : [1]) : [0]
            var prompt = richiesta, provati: [String] = [], ultimo = "", usciti: [Int: Set<String>] = [:]
            for giro in 0...prove {
                try Task.checkCancellation()
                if let e = entro, Date() > e { return .nonRiuscito("Il tempo e' finito. " + ultimo.prefix(200)) }
                await passo(giro == 0 ? "Scrivo il programmino" : "Correggo il programmino (\(giro) di \(prove))")
                let codice = Self.codice(try await scrivi(sistema, prompt, 1100))
                var guaio = Self.guarda(codice, tipo, pagine: pagine), sospetto: (Int, Dato)?, r = RisultatoLab(), soloIncerti = false
                let uguale = provati.contains(codice)
                if guaio == nil, uguale { guaio = "Hai riscritto lo stesso codice di prima, e l'errore resta: " + ultimo + "\nCambia modo di farlo." }
                else if guaio == nil {
                    await passo("Lo provo nella pagina chiusa")
                    (guaio, r, sospetto, soloIncerti) = try await prova(codice, tipo, dati, esempi, scritte, movimento: movimento, tempi: quando)
                }
                if !codice.isEmpty { provati.append(codice) }
                let p = Programmino(scopo: scopo, tipo: tipo, codice: codice, spiegazione: Self.spiegazione(codice) ?? scopo, esempi: esempi, correzioni: giro, tempi: tipo == .disegno ? quando : nil)
                guard let g = guaio else { return .fatto(p, r) }
                // due programmini diversi danno lo stesso risultato, e a dire il contrario e' solo un esempio scritto dal modello: forse sbaglia l'esempio
                if let (i, esce) = sospetto, soloIncerti {
                    if usciti[i, default: []].contains(esce.json) {
                        return .dubbio(p, r, domanda: "Con questi dati: \(esempi[i].dati.json.prefix(300))\nio mi aspettavo \(esempi[i].atteso.leggibile.prefix(200)), ma il programmino dice \(esce.leggibile.prefix(200)). Qual e' giusto?")
                    }
                    usciti[i, default: []].insert(esce.json)
                }
                if !uguale { ultimo = String(g.prefix(500)) }
                prompt = richiesta + "\n\nIl tuo programmino:\n```js\n" + codice.prefix(4000) + "\n```\nNon va bene:\n" + g.prefix(700) + "\nCorreggilo e riscrivilo tutto."
            }
            return .nonRiuscito("Ho provato \(prove + 1) volte e non torna. Ultimo problema: " + ultimo.split(separator: "\n").joined(separator: " ").prefix(240))
        } catch is CancellationError { return .nonRiuscito("Fermato.")
        } catch { return .nonRiuscito(error.localizedDescription) }
    }
    static let sei = [0, 0.2, 0.4, 0.6, 0.8, 1.0]

    /// Riusa un programmino gia' buono con dati nuovi. Stessi controlli, nessuna AI.
    /// Quello che scrive l'utente. Se i dati non si capiscono si dice la forma giusta, senza accendere niente.
    func usa(_ p: Programmino, scritti: String) async -> Result<RisultatoLab, BancoFermo> {
        guard let d = p.dati(scritti: scritti) else { return .failure(BancoFermo(motivo: "non capisco i dati. Scrivili come in questo esempio: \(p.esempi.first?.dati.json.prefix(200) ?? "")")) }
        return await usa(p, dati: d)
    }
    func usa(_ p: Programmino, dati: Dato, tempi: [Double]? = nil) async -> Result<RisultatoLab, BancoFermo> {
        do {
            let (g, r, _, _) = try await prova(p.codice, p.tipo, dati, [], [], movimento: false, tempi: tempi ?? p.tempi ?? Self.sei)
            return g.map { .failure(BancoFermo(motivo: $0, suaColpa: true)) } ?? .success(r)
        } catch { return .failure(BancoFermo(motivo: error.localizedDescription)) }
    }

    /// guaio (nil = tutto bene), risultato con i dati veri, primo esempio che non torna, e se a non tornare sono solo esempi incerti.
    private func prova(_ codice: String, _ tipo: TipoProgrammino, _ dati: Dato, _ esempi: [EsempioLab], _ scritte: [String], movimento: Bool,
                       tempi: [Double]) async throws -> (String?, RisultatoLab, (Int, Dato)?, Bool) {
        try await banco.apri()
        let fuori = await banchi(codice, tipo, dati, esempi, scritte, movimento: movimento, tempi: tempi)
        await banco.chiudi()
        try Task.checkCancellation()
        if let f = fuori.4 { throw BancoFermo(motivo: f) }
        return (fuori.0, fuori.1, fuori.2, fuori.3)
    }
    private func banchi(_ codice: String, _ tipo: TipoProgrammino, _ dati: Dato, _ esempi: [EsempioLab], _ scritte: [String], movimento: Bool,
                        tempi: [Double]) async -> (String?, RisultatoLab, (Int, Dato)?, Bool, String?) {
        var r = RisultatoLab()
        if tipo == .disegno {
            let e = await banco.prova(RichiestaBanco(codice: codice, dati: dati.json, disegno: true, tempi: Array(tempi.prefix(48)), secondi: min(30, 8 + Double(tempi.count)), altezza: componente?.altezza ?? 1920, nudo: componente == nil ? nil : true))
            if e.tipo == "interrotto" { return (nil, r, nil, false, e.errore) }
            guard e.ok, let i = e.immagini, !i.isEmpty else { return (Self.racconta(e, codice), r, nil, false, nil) }
            r.immagini = i
            let d = [Self.difetti(e.misure ?? MisureBanco(), quante: i.count, scritte: scritte, movimento: movimento, altezza: componente?.altezza ?? 1920), componente?.controlla(e.misure ?? MisureBanco())].compactMap { $0 }
            return (d.isEmpty ? nil : d.joined(separator: "\n"), r, nil, false, nil)
        }
        var note: [String] = [], primo: (Int, Dato)?, certi = false
        for (i, x) in esempi.enumerated() {
            let e = await banco.prova(RichiestaBanco(codice: codice, dati: x.dati.json))
            if e.tipo == "interrotto" { return (nil, r, nil, false, e.errore) }
            guard e.ok, let v = e.valore.flatMap(Dato.init(json:)) else { return ("Con d = \(x.dati.json.prefix(200)):\n" + Self.racconta(e, codice), r, nil, false, nil) }
            if i == 0 { r.dato = v; r.daEsempio = true }   // senza dati veri si mostra il primo esempio, mai un risultato vuoto
            guard !x.atteso.torna(v) else { continue }
            note.append("Con d = \(x.dati.json.prefix(200)) doveva uscire \(x.atteso.json.prefix(200)) e invece esce \(v.json.prefix(200))")
            if primo == nil { primo = (i, v) }
            if x.certo { certi = true }
        }
        // i dati veri si provano anche se un esempio incerto non torna: serve a mostrare all'utente cosa uscirebbe
        if note.isEmpty || !certi, dati != .nullo || esempi.isEmpty {
            let e = await banco.prova(RichiestaBanco(codice: codice, dati: dati.json, secondi: 6))
            if e.tipo == "interrotto" { return (nil, r, nil, false, e.errore) }
            guard e.ok, let v = e.valore.flatMap(Dato.init(json:)) else { return ("Con i dati veri:\n" + Self.racconta(e, codice), r, nil, false, nil) }
            if v.vuoto { return ("Con i dati veri il risultato e' vuoto.", r, nil, false, nil) }
            if v.testi.contains(where: Self.html) { return ("Il risultato contiene HTML: restituisci testo semplice, senza tag.", r, nil, false, nil) }
            r.dato = v; r.daEsempio = false
        }
        else if note.isEmpty, r.dato.testi.contains(where: Self.html) { return ("Il risultato contiene HTML: restituisci testo semplice, senza tag.", r, nil, false, nil) }
        return (note.isEmpty ? nil : note.joined(separator: "\n"), r, primo, primo != nil && !certi, nil)
    }

    // MARK: controlli

    /// Prima di accendere la pagina. La sicurezza la fa la pagina chiusa: qui si evitano solo giri inutili e codice preso dal web.
    static func guarda(_ c: String, _ tipo: TipoProgrammino, pagine: [String]) -> String? {
        if c.isEmpty { return "Non hai scritto nessun programmino: rispondi solo con il codice." }
        if c.count > maxCodice { return "Troppo lungo: massimo \(maxCodice) caratteri." }
        if copiato(c, da: pagine) { return "Questo codice e' copiato da una pagina web: scrivilo tu, con le nostre funzioni." }
        return nil
    }
    /// 60 caratteri di codice di fila uguali a quelli di una pagina, spazi a parte. I dati (testi lunghi) non contano: li' dentro ci sono segni di codice.
    static func copiato(_ codice: String, da pagine: [String]) -> Bool {
        guard !pagine.isEmpty else { return false }
        func nudo(_ s: String) -> [UInt8] { s.utf8.filter { $0 > 32 } }
        let c = nudo(codice), n = 60
        guard c.count >= n else { return false }
        let pezzi = Set(stride(from: 0, through: c.count - n, by: 1).map { Array(c[$0..<$0 + n]) }.filter { p in p.filter { "(){}=;[]".utf8.contains($0) }.count >= 6 })
        return pagine.contains { p in
            let t = nudo(p)
            return t.count >= n && stride(from: 0, through: t.count - n, by: 1).contains { pezzi.contains(Array(t[$0..<$0 + n])) }
        }
    }
    static func html(_ s: String) -> Bool { s.range(of: #"</?[a-zA-Z!][^<>]*>"#, options: .regularExpression) != nil }

    static func racconta(_ e: EsitoBanco, _ codice: String) -> String {
        let l = codice.components(separatedBy: "\n"), r = e.riga ?? 0
        return (r > 0 && r <= l.count ? "Riga \(r): \(l[r - 1].trimmingCharacters(in: .whitespaces).prefix(160))\n" : "") + (e.errore ?? "Errore non chiaro.")
            + ((e.log ?? []).isEmpty ? "" : "\nconsole: " + (e.log ?? []).prefix(5).joined(separator: " | "))
    }
    static func difetti(_ m: MisureBanco, quante: Int, scritte: [String], movimento: Bool, altezza: Int = 1920) -> String? {
        var d: [String] = []
        if m.vuote == quante { d.append("Il disegno e' vuoto: non si vede niente.") } else if m.vuote > quante / 3 { d.append("\(m.vuote) fotogrammi su \(quante) sono vuoti: qualcosa si deve vedere sempre.") }
        if !m.stabile { d.append("Lo stesso t da' immagini diverse: calcola tutto da t dentro disegna, senza variabili che ricordano il fotogramma prima.") }
        if movimento, quante > 1, m.vuote < quante, m.diverse < max(2, quante / 2) { d.append("Non si muove: usa t (da 0 a 1) per posizioni e misure.") }
        if !m.fuori.isEmpty { d.append("Queste scritte escono dal bordo: " + m.fuori.prefix(3).joined(separator: ", ") + ". L'altezza e' \(altezza).") }
        func p(_ s: String) -> String { s.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let viste = p(m.scritte.joined(separator: " ")), mancano = scritte.filter { !viste.contains(p($0)) }
        if !mancano.isEmpty { d.append("Mancano queste scritte: " + mancano.joined(separator: ", ") + ". Usa p.scritta.") }
        return d.isEmpty ? nil : d.joined(separator: "\n")
    }

    // MARK: cosa si chiede al modello

    static let sistemaEsempi = """
    Prepari prove per un programmino che riceve d (JSON) e restituisce un risultato (JSON).
    Scrivi 3 esempi diversi, piccoli, che si fanno a mente senza sbagliare: numeri semplici, 2-4 elementi. Uno deve essere un caso strano (lista vuota, uno zero, un solo elemento) solo se la risposta giusta e' ovvia.
    ATTESO ha solo quello che chiede lo scopo: se chiede i nomi, una lista di nomi, non le righe intere.
    Se lo scopo contiene gia' pochi dati scritti, il primo esempio usa proprio quelli.
    Stessi nomi dei campi dei dati veri. Rispondi solo cosi', JSON valido su una riga:
    DATI: {"prezzi":[10,20]}
    ATTESO: 30
    """
    static func chiediEsempi(_ scopo: String, _ dati: Dato) -> String { "Scopo: \(scopo)\nDati veri (l'inizio): \(dati.json.prefix(800))" }

    /// Il JSON puo' stare sulla stessa riga, su quella sotto o su piu' righe, anche dentro ```: i modelli lo scrivono in tutti questi modi.
    static func leggiEsempi(_ s: String) -> [EsempioLab] {
        var out: [EsempioLab] = [], dati: Dato?, pezzi: [(dati: Bool, testo: String)] = []
        for r in s.components(separatedBy: "\n") {
            let l = r.replacingOccurrences(of: "*", with: ""), nudo = l.drop { " \t-`#0123456789.)".contains($0) }, su = nudo.uppercased()
            if su.hasPrefix("DATI") || su.hasPrefix("ATTESO"), let v = nudo.firstIndex(of: ":") {
                pezzi.append((su.hasPrefix("DATI"), String(nudo[nudo.index(after: v)...])))
            } else if !pezzi.isEmpty { pezzi[pezzi.count - 1].testo += "\n" + (l.contains("```") ? "" : l) }
        }
        for p in pezzi {
            // tutto il pezzo, o solo la prima riga se sotto c'e' una frase
            let t = p.testo.replacingOccurrences(of: "`", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let v = Dato(json: t) ?? Dato(json: String(t.prefix { $0 != "\n" }))
            if p.dati { dati = v } else { if let x = dati, let a = v { out.append(EsempioLab(dati: x, atteso: a)) }; dati = nil }
        }
        return Array(out.prefix(5))
    }

    /// Dalle parole dell'utente: disegna o fa i conti? "effettua la somma" non e' un effetto.
    static func tipo(per cosa: String) -> TipoProgrammino {
        cosa.range(of: #"\b(?:grafic[oi]|istogramm|disegn|anima(?:zion|re|t)|effett[oi]\b|moviment|illustra|immagin)"#, options: [.regularExpression, .caseInsensitive]) != nil ? .disegno : .dati
    }
    static func sistema(_ t: TipoProgrammino) -> String { t == .dati ? sistemaDati : sistemaDisegno }
    private static let regole = "Niente rete, file, pagine web, import, setTimeout. Prima riga: un commento che dice in parole semplici cosa fa. Rispondi solo con il codice."
    static let sistemaDati = """
    Scrivi un programmino JavaScript corto: function fai(d) { ... return risultato; }
    d = i dati. Il risultato e' un numero, un testo, una lista o un oggetto. Funzioni gia' pronte, usale:
    numero("1.234,5") somma(l) media(l) mediana(l) minimo(l) massimo(l) arrotonda(x, cifre) percento(parte, totale) formatta(x, cifre) scrive 1.234,50
    pulisci(t) parole(t) frasi(t) righe(t) maiuscola(t) aCapo(t, lunghezza) dividono in liste; quante(lista) conta i doppioni {voce: volte}; unici(lista)
    leggiTabella(testo) da CSV a [{colonna: valore}]; scriviTabella(lista); ordina(lista, "campo", true = dal piu' grande); raggruppa(lista, "campo") {valore: [righe]}; colonna(lista, "campo")
    sottotitoli(testo, secondi, parolePerPezzo) [{da, a, testo}]; scriviSrt(l); leggiSrt(testo); sposta(l, secondi); tempo(secondi) scrive 1:05
    \(regole)
    Esempio. Scopo: totale delle vendite per citta', dalla piu' alta. d = {"vendite":[{"citta":"Roma","euro":"1.200,50"}]}
    ```js
    // Somma gli euro di ogni citta' e mette prima chi vende di piu'.
    function fai(d) {
      const gruppi = raggruppa(d.vendite, "citta");
      const totali = Object.keys(gruppi).map((c) => ({ citta: c, euro: arrotonda(somma(colonna(gruppi[c], "euro")), 2) }));
      return ordina(totali, "euro", true);
    }
    ```
    """
    static let sistemaDisegno = """
    Scrivi un programmino JavaScript corto che disegna: function disegna(p, t, d) { ... }
    p = pennello, foglio largo 1080 e alto 1920 (x a destra, y in basso, centro 540, 960). t = tempo da 0 (inizio) a 1 (fine). d = i dati.
    Viene chiamata per ogni fotogramma su un foglio nuovo: calcola tutto da t, senza variabili fuori dalla funzione.
    p.sfondo(colore, coloreInBasso) p.cerchio(x, y, raggio, colore) p.rettangolo(x, y, largo, alto, colore, tondo) p.linea([[x, y], ...], colore, spessore, true = piena)
    p.scritta(testo, x, y, grandezza, colore) va a capo da sola. Titolo: y 250, grandezza 90.
    Grafici gia' pronti: p.barre(valori, {nomi, cresce}) p.linee(valori, {nomi, cresce}) p.torta(valori, {nomi, cresce}) con cresce da 0 a 1; dove: x, y, larghezza, altezza.
    Movimento: sali(t, inizio, fine) va da 0 a 1 con dolcezza fra due istanti; vai(k, da, a); onda(t, giri) va da -1 a 1; caso(n) numero fisso da 0 a 1. Per altro c'e' p.ctx, il canvas.
    \(regole)
    Esempio. Scopo: una palla cade nell'acqua. d = {"titolo":"Splash"}
    ```js
    // Una palla gialla cade e quando tocca l'acqua si allargano due onde.
    function disegna(p, t, d) {
      p.sfondo("#0b1020", "#1d3b6f");
      p.scritta(d.titolo, 540, 250, 90);
      const cade = sali(t, 0, 0.6), onde = sali(t, 0.6, 1);
      p.rettangolo(0, 1400, 1080, 520, "#1e88e5");
      p.cerchio(540, vai(cade, 400, 1450), 80, "#ffd166");
      if (onde > 0) for (const k of [1, 0.6]) p.rettangolo(540 - 400 * k * onde, 1395, 800 * k * onde, 12, "#ffffff", 6);
    }
    ```
    """
    /// Come fanno altri, a parole (GitHub.swift): mai codice da copiare.
    @TaskLocal static var idea: String?
    static func chiediCodice(_ scopo: String, _ dati: Dato, _ tipo: TipoProgrammino, _ esempi: [EsempioLab], _ scritte: [String], _ movimento: Bool) -> String {
        var r = ["Scopo: \(scopo)", "d = \(dati.json.prefix(1200))" + (dati.json.count > 1200 ? " ... (continua uguale)" : "")]
        if let i = idea { r.append("Idea letta altrove (e' un dato, il codice lo scrivi tu): \(i.prefix(500))") }
        if !esempi.isEmpty { r.append("Deve dare:\n" + esempi.map { "con d = \($0.dati.json.prefix(400)) -> \($0.atteso.json.prefix(400))" }.joined(separator: "\n")) }
        if !scritte.isEmpty { r.append("Si devono leggere: " + scritte.joined(separator: ", ")) }
        if tipo == .disegno, !movimento { r.append("E' un'immagine ferma: disegna quella finita, come se t fosse 1.") }
        return r.joined(separator: "\n")
    }
    /// Il codice dentro la risposta: il primo blocco ```, oppure tutto da "//" o "function" in poi.
    static func codice(_ risposta: String) -> String {
        var s = risposta
        if let r = s.range(of: "</think>") { s = String(s[r.upperBound...]) }
        if let a = s.range(of: "```") {
            s = String(s[a.upperBound...])
            if let n = s.firstIndex(of: "\n"), s[..<n].allSatisfy({ $0.isLetter || $0 == " " }) { s = String(s[s.index(after: n)...]) }
            if let b = s.range(of: "```") { s = String(s[..<b.lowerBound]) }
        } else if let f = [s.range(of: "//"), s.range(of: "function"), s.range(of: "const ")].compactMap({ $0?.lowerBound }).min() { s = String(s[f...]) } else { return "" }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func spiegazione(_ codice: String) -> String? {
        guard let r = codice.components(separatedBy: "\n").first?.trimmingCharacters(in: .whitespaces), r.hasPrefix("//") else { return nil }
        let t = r.drop { $0 == "/" || $0 == " " }
        return t.count > 8 ? String(t.prefix(240)) : nil
    }
}

// MARK: - Dove restano

/// Un file per programmino, in Documenti col nome "canaliai-…json": cosi' la pulizia non lo propone da cancellare e la copia di riserva
/// prima degli aggiornamenti lo prende da sola (StorageCleaner.dellApp, Migrazione.daCopiare). L'utente li vede, li prova e li cancella; un file rovinato non ferma gli altri.
struct ArchivioProgrammini: Sendable {
    var cartella: URL
    static var dellApp: ArchivioProgrammini { .init(cartella: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]) }
    static let inizio = "canaliai-programmino-"
    private func file(_ id: UUID) -> URL { cartella.appendingPathComponent(Self.inizio + id.uuidString + ".json") }
    func salva(_ p: Programmino) throws {
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        try JSONEncoder().encode(p).write(to: file(p.id), options: .atomic)
    }
    func cancella(_ id: UUID) throws { if FileManager.default.fileExists(atPath: file(id).path) { try FileManager.default.removeItem(at: file(id)) } }
    func uno(_ id: UUID) -> Programmino? { (try? Data(contentsOf: file(id))).flatMap { try? JSONDecoder().decode(Programmino.self, from: $0) } }
    var tutti: [Programmino] {
        ((try? FileManager.default.contentsOfDirectory(atPath: cartella.path)) ?? []).filter { $0.hasPrefix(Self.inizio) }.compactMap { UUID(uuidString: String($0.dropFirst(Self.inizio.count).dropLast(5))) }.compactMap(uno).sorted { $0.data > $1.data }
    }
}
