import Foundation

// Le regole dell'agente: quelle scritte dall'utente (testo libero e righe, per tutti i canali o per uno), quelle di serie che ha cambiato, e
// quelle di sicurezza che restano. Qui c'e' il quaderno (cosa e' scritto, annulla, unione col Mac): cosa vogliono dire lo legge RegolaLetta.swift,
// come si applicano ai video RegoleVive.swift.

/// Una voce del quaderno. Anche il testo libero e una regola di serie cambiata sono voci: cosi' annulla e l'unione col Mac valgono per tutto.
struct Regola: Codable, Hashable, Identifiable {
    enum Tipo: String, Codable { case riga, testo, serie }
    var id: String
    var tipo = Tipo.riga
    /// L'id del canale; nil = tutti i canali.
    var canale: String? = nil
    /// Serve a ritrovare il canale se viene collegato di nuovo.
    var nomeCanale: String? = nil
    var testo: String
    var attiva = true
    var ordine = 0.0
    /// Ultima modifica (secondi dal 1970): fra telefono e Mac vince la piu' recente.
    var cambiata = 0.0
    /// Cancellata: resta come segno, se no l'altro apparecchio la rimetterebbe.
    var tolta: Bool? = nil
    /// Chi l'ha scritta, se non sei stato tu.
    var origine: String? = nil
    static let programmatore = "programmatore"
    /// Arrivata da una risposta incollata: resta sul telefono e non diventa mai un esempio di addestramento.
    var delProgrammatore: Bool { origine == Self.programmatore }
    var viva: Bool { tolta != true }

    init(id: String = UUID().uuidString, tipo: Tipo = .riga, canale: String? = nil, nomeCanale: String? = nil, testo: String, attiva: Bool = true, ordine: Double = 0, cambiata: Double = 0, tolta: Bool? = nil, origine: String? = nil) {
        (self.id, self.tipo, self.canale, self.nomeCanale, self.testo, self.attiva, self.ordine, self.cambiata, self.tolta, self.origine) = (id, tipo, canale, nomeCanale, testo, attiva, ordine, cambiata, tolta, origine)
    }
    /// Un campo che manca o non si legge non fa perdere la regola.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        testo = try c.decode(String.self, forKey: .testo)
        tipo = (try? c.decode(Tipo.self, forKey: .tipo)) ?? .riga
        canale = try? c.decodeIfPresent(String.self, forKey: .canale)
        nomeCanale = try? c.decodeIfPresent(String.self, forKey: .nomeCanale)
        attiva = (try? c.decode(Bool.self, forKey: .attiva)) ?? true
        ordine = (try? c.decode(Double.self, forKey: .ordine)) ?? 0
        cambiata = (try? c.decode(Double.self, forKey: .cambiata)) ?? 0
        tolta = try? c.decodeIfPresent(Bool.self, forKey: .tolta)
        origine = try? c.decodeIfPresent(String.self, forKey: .origine)
        id = (try? c.decode(String.self, forKey: .id)) ?? LibroRegole.idDalTesto(testo, canale)
    }
}

/// Una voce di un elenco che non si legge si salta, le altre restano.
struct VoceTollerante<T: Decodable>: Decodable { let v: T?; init(from d: Decoder) throws { v = try? T(from: d) } }

struct LibroRegole: Codable, Equatable {
    /// Per annullare: com'erano le voci toccate, subito prima.
    struct Passo: Codable, Equatable { var cosa: String; var prima: [Regola] }

    var voci: [Regola] = []
    var passi: [Passo] = []
    /// Le regole arrivate da un programma del Mac vecchio, che manda solo quelle accese: se una sparisce da li' si spegne, non si cancella.
    var dalMac: [String] = []

    static let massimoRiga = 600, massimoTesto = 12_000, massimoPassi = 30

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        voci = try c.decode([VoceTollerante<Regola>].self, forKey: .voci).compactMap(\.v)
        passi = ((try? c.decode([VoceTollerante<Passo>].self, forKey: .passi)) ?? []).compactMap(\.v)
        dalMac = (try? c.decode([String].self, forKey: .dalMac)) ?? []
    }

    // MARK: leggere

    static func chiave(_ s: String) -> String { ScriptParser.fold(s).filter { $0.isLetter || $0.isNumber } }
    /// Sempre uguale per lo stesso testo, anche sul Mac (FNV-1a a 64 bit).
    static func idDalTesto(_ t: String, _ canale: String? = nil) -> String {
        "t" + String((chiave(t) + "|" + (canale ?? "")).utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 16)
    }
    static func pulita(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    func righe(_ canale: String?) -> [Regola] { voci.filter { $0.viva && $0.tipo == .riga && $0.canale == canale }.sorted { ($0.ordine, $0.id) < ($1.ordine, $1.id) } }
    private static func idTesto(_ c: String?) -> String { "testo" + (c.map { "@" + $0 } ?? "") }
    static func idSerie(_ s: String, _ c: String?) -> String { "serie." + s + (c.map { "@" + $0 } ?? "") }
    func voce(_ id: String) -> Regola? { voci.first { $0.id == id && $0.viva } }
    func testo(_ canale: String?) -> String { voce(Self.idTesto(canale))?.testo ?? "" }
    /// Com'e' una regola di serie per questo canale: la sua scelta, se no quella generale. nil = com'e' nata.
    func serie(_ id: String, _ canale: String?) -> Regola? { canale.flatMap { voce(Self.idSerie(id, $0)) } ?? voce(Self.idSerie(id, nil)) }

    // MARK: cambiare (ogni cambio si puo' annullare)

    private func dopo(_ v: Regola?, _ adesso: Date) -> Double { max(adesso.timeIntervalSince1970, (v?.cambiata ?? 0) + 0.001) }

    /// Mette le voci nuove al posto di quelle con lo stesso id e ricorda com'erano.
    private mutating func scrivi(_ nuove: [Regola], _ cosa: String, _ adesso: Date, passo: Bool = true) {
        var prima: [Regola] = []
        for var n in nuove {
            let v = voci.firstIndex { $0.id == n.id }
            prima.append(v.map { voci[$0] } ?? { var x = n; x.tolta = true; return x }())
            n.cambiata = dopo(v.map { voci[$0] }, adesso)
            if let v { voci[v] = n } else { voci.append(n) }
        }
        if passo { passi = Array((passi + [Passo(cosa: cosa, prima: prima)]).suffix(Self.massimoPassi)) }
        // i segni delle cancellate piu' vecchi non servono piu' a nessuno
        let morte = voci.filter { !$0.viva }.sorted { $0.cambiata > $1.cambiata }.dropFirst(400)
        if !morte.isEmpty { let via = Set(morte.map(\.id)); voci.removeAll { via.contains($0.id) } }
    }

    /// Piu' cambi chiesti con una frase sola: "annulla" li disfa tutti insieme.
    @discardableResult
    mutating func unPasso<T>(_ cosa: String, _ f: (inout LibroRegole) -> T) -> T {
        let v = Dictionary(voci.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), p = passi
        let r = f(&self)
        let prima = voci.compactMap { n -> Regola? in guard v[n.id] != n else { return nil }; return v[n.id] ?? { var x = n; x.tolta = true; return x }() }
        passi = prima.isEmpty ? p : Array((p + [Passo(cosa: passi.count == p.count + 1 ? passi.last!.cosa : cosa, prima: prima)]).suffix(Self.massimoPassi))
        return r
    }

    /// In cima: in alto comanda di piu', e quello che hai detto per ultimo vince finche' non sposti le righe.
    private func inCima(_ canale: String?) -> Double { (righe(canale).first?.ordine ?? 1) - 1 }
    /// Aggiunge una riga, in cima. Se c'e' gia' (anche spenta) la riaccende e la porta in cima invece di fare un doppione. nil = vuota.
    @discardableResult
    mutating func aggiungi(_ testo: String, canale: String? = nil, nome: String? = nil, origine: String? = nil, adesso: Date = Date()) -> Regola? {
        let t = String(Self.pulita(testo).prefix(Self.massimoRiga))
        guard !Self.chiave(t).isEmpty else { return nil }
        if var r = righe(canale).first(where: { Self.chiave($0.testo) == Self.chiave(t) }) {
            let spenta = !r.attiva, sotto = righe(canale).first?.id != r.id
            if sotto { r.ordine = inCima(canale) }
            r.attiva = true
            if spenta || sotto { scrivi([r], "\(spenta ? "riaccesa" : "portata in cima") \"\(t)\"", adesso) }
            return voce(r.id)
        }
        let r = Regola(testo: t, ordine: inCima(canale))
        var n = r; n.canale = canale; n.nomeCanale = nome; n.origine = origine
        scrivi([n], "aggiunta \"\(t)\"", adesso)
        return voce(n.id)
    }
    /// Cambia il testo di una riga. Vuoto = si cancella.
    mutating func cambia(_ id: String, in testo: String, adesso: Date = Date()) {
        guard var r = voce(id) else { return }
        let t = String(Self.pulita(testo).prefix(Self.massimoRiga))
        guard !Self.chiave(t).isEmpty else { togli(id, adesso: adesso); return }
        guard t != r.testo else { return }
        let prima = r.testo
        r.testo = t; r.attiva = true
        scrivi([r], "cambiata \"\(prima)\"", adesso)
    }
    mutating func accendi(_ id: String, _ si: Bool, adesso: Date = Date()) {
        guard var r = voce(id), r.attiva != si else { return }
        r.attiva = si
        scrivi([r], "\(si ? "accesa" : "spenta") \"\(r.testo)\"", adesso)
    }
    mutating func togli(_ id: String, adesso: Date = Date()) { togli([id], adesso: adesso) }
    mutating func togli(_ ids: [String], adesso: Date = Date()) {
        let v = ids.compactMap(voce)
        guard !v.isEmpty else { return }
        scrivi(v.map { var x = $0; x.tolta = true; return x }, v.count == 1 ? "tolta \"\(v[0].testo)\"" : "tolte \(v.count) regole", adesso)
    }
    /// Il nuovo ordine delle righe di una pagina.
    mutating func ordina(_ ids: [String], adesso: Date = Date()) {
        var nuove: [Regola] = []
        for (i, id) in ids.enumerated() { if var r = voce(id), r.ordine != Double(i + 1) { r.ordine = Double(i + 1); nuove.append(r) } }
        if !nuove.isEmpty { scrivi(nuove, "spostata una regola", adesso) }
    }
    mutating func scriviTesto(_ t: String, canale: String?, nome: String? = nil, adesso: Date = Date()) {
        guard t != testo(canale) else { return }
        let id = Self.idTesto(canale), t = String(t.prefix(Self.massimoTesto))
        var r = Regola(id: id, tipo: .testo, canale: canale, nomeCanale: nome, testo: t)
        if t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { r.tolta = true }
        // scrivere e' un passo solo, non uno per ogni pausa
        let segue = passi.last.map { $0.cosa == "istruzioni cambiate" && $0.prima.first?.id == id } == true && adesso.timeIntervalSince1970 - (voci.first { $0.id == id }?.cambiata ?? 0) < 60
        scrivi([r], "istruzioni cambiate", adesso, passo: !segue)
    }
    /// Una regola di serie cambiata o spenta. `testo` nil = resta il suo.
    mutating func cambiaSerie(_ s: RegolaDiSerie, canale: String?, nome: String? = nil, testo: String? = nil, attiva: Bool, adesso: Date = Date()) {
        let t = testo.map { String(Self.pulita($0).prefix(Self.massimoRiga)) }.flatMap { $0.isEmpty ? nil : $0 } ?? serie(s.id, canale)?.testo ?? s.testo
        if attiva, t == s.testo, canale == nil || voce(Self.idSerie(s.id, nil)) == nil { comePrima(s, canale: canale, adesso: adesso); return }
        scrivi([Regola(id: Self.idSerie(s.id, canale), tipo: .serie, canale: canale, nomeCanale: nome, testo: t, attiva: attiva)], "\(attiva ? "cambiata" : "spenta") \"\(s.testo)\"", adesso)
    }
    mutating func comePrima(_ s: RegolaDiSerie, canale: String?, adesso: Date = Date()) {
        guard var r = voce(Self.idSerie(s.id, canale)) else { return }
        r.tolta = true
        scrivi([r], "rimessa com'era \"\(s.testo)\"", adesso)
    }
    /// Disfa l'ultimo cambio. Restituisce cosa era.
    @discardableResult
    mutating func annulla(adesso: Date = Date()) -> String? {
        guard let p = passi.popLast() else { return nil }
        scrivi(p.prima, p.cosa, adesso, passo: false)
        return p.cosa
    }

    // MARK: unire (telefono, Mac, copia di riserva)

    /// Unisce le voci di un altro quaderno: per ogni regola vale la modifica piu' recente, nessuna si perde. Unire due volte non cambia niente.
    mutating func unisci(_ altre: [Regola]) {
        for a in altre where !a.id.isEmpty {
            guard let i = voci.firstIndex(where: { $0.id == a.id }) else { voci.append(a); continue }
            let v = voci[i]
            if a.cambiata > v.cambiata || a.cambiata == v.cambiata && a != v && Self.peso(a) > Self.peso(v) { voci[i] = a }
        }
        senzaDoppioni()
    }
    /// A pari ora si sceglie nello stesso modo dalle due parti.
    private static func peso(_ r: Regola) -> String { (r.viva ? "0" : "1") + (r.attiva ? "1" : "0") + r.testo }

    /// La stessa frase scritta sul telefono e sul Mac e' una regola sola: resta l'id piu' piccolo, con lo stato piu' recente.
    private mutating func senzaDoppioni() {
        for (_, g) in Dictionary(grouping: voci.filter { $0.viva && $0.tipo == .riga }, by: { ($0.canale ?? "") + "|" + Self.chiave($0.testo) }) where g.count > 1 {
            let resta = g.min { $0.id < $1.id }!, ultima = g.max { ($0.cambiata, $0.id) < ($1.cambiata, $1.id) }!
            for i in voci.indices where g.contains(where: { $0.id == voci[i].id }) {
                if voci[i].id == resta.id { voci[i].attiva = ultima.attiva; voci[i].cambiata = ultima.cambiata }
                else { voci[i].tolta = true; voci[i].cambiata += 0.001 }
            }
        }
    }
    /// Il file di un programma del Mac vecchio: solo i testi delle regole accese.
    mutating func unisciVecchio(_ testi: [String], adesso: Date = Date()) {
        let chiavi = testi.map(Self.chiave)
        for t in testi where !Self.chiave(t).isEmpty {
            if let i = voci.firstIndex(where: { $0.viva && $0.tipo == .riga && $0.canale == nil && Self.chiave($0.testo) == Self.chiave(t) }) {
                if !voci[i].attiva, !dalMac.contains(Self.chiave(t)) { voci[i].attiva = true; voci[i].cambiata = dopo(voci[i], adesso) }     // l'ha riaccesa sul Mac
            } else if !dalMac.contains(Self.chiave(t)) {     // se c'era e non c'e' piu', l'hai tolta tu dal telefono
                voci.append(Regola(id: Self.idDalTesto(t), testo: Self.pulita(t), ordine: inCima(nil), cambiata: adesso.timeIntervalSince1970))
            }
        }
        for i in voci.indices where voci[i].viva && voci[i].attiva && voci[i].tipo == .riga && voci[i].canale == nil {
            let k = Self.chiave(voci[i].testo)
            if dalMac.contains(k), !chiavi.contains(k) { voci[i].attiva = false; voci[i].cambiata = dopo(voci[i], adesso) }
        }
        dalMac = chiavi
        senzaDoppioni()
    }
    /// Un canale collegato di nuovo ha un id nuovo: le sue regole lo seguono per nome.
    mutating func adotta(_ canali: [(id: String, nome: String)], adesso: Date = Date()) {
        let vivi = Set(canali.map(\.id))
        for v in voci where v.viva && v.canale.map({ !vivi.contains($0) }) == true {
            guard let c = canali.first(where: { Self.chiave($0.nome) == Self.chiave(v.nomeCanale ?? "") && !Self.chiave($0.nome).isEmpty }) else { continue }
            var n = v; n.canale = c.id; n.cambiata = dopo(v, adesso)
            if v.tipo == .testo { n.id = Self.idTesto(c.id) } else if v.tipo == .serie { n.id = v.id.components(separatedBy: "@")[0] + "@" + c.id }
            guard let i = voci.firstIndex(where: { $0.id == v.id }), n.id == v.id || voce(n.id) == nil else { continue }
            if n.id == v.id { voci[i] = n } else { voci[i].tolta = true; voci[i].cambiata = dopo(v, adesso); voci.removeAll { $0.id == n.id }; voci.append(n) }
        }
    }
}
