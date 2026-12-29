import Foundation

/// Un componente fatto nel laboratorio, dentro la scena: solo i suoi fotogrammi (PNG trasparenti). Il programmino resta fuori: cosi' un video vecchio
/// si rifa' uguale anche se il componente e' stato cancellato, e nella pagina 3D non gira niente scritto dal modello.
struct DisegnoVideo: Codable, Hashable, Sendable {
    var genere: String
    /// Il programmino da cui viene (Programmino.id), per sapere quale tenere.
    var programma: String? = nil
    var fotogrammi: [String]

    static let nome = "disegno", evento = "forma", massimo = 3, generi: Set = ["grafico", "crescita", "percento", "sequenza", "animazione", "effetto"]
    static func suo(_ parte: String) -> Bool { parte.hasPrefix(nome + ".") }
    /// Come guastiDisegno della pagina.
    static func guasti(_ d: [String: DisegnoVideo]?, parti: [String]) -> [String] {
        guard let d, (1...massimo).contains(d.count), Set(parti) == Set(d.keys), parti.count == d.count else { return ["disegni e parti diversi"] }
        return d.sorted { $0.key < $1.key }.compactMap { k, x in
            let f = x.fotogrammi
            return k.range(of: "^d[0-9]{1,2}$", options: .regularExpression) != nil && generi.contains(x.genere) && (x.programma?.count ?? 0) <= 40 && (2...48).contains(f.count) && f.allSatisfy { $0.hasPrefix("data:image/png;base64,") && $0.utf8.count <= 400_000 } && f.reduce(0) { $0 + $1.utf8.count } <= 3_200_000 ? nil : "disegno \(k) non valido"
        }
    }
}

extension SoggettoCreato {
    static let chiaveDisegno = "creato_disegno"
    static func disegni(_ d: [String: DisegnoVideo], dice: [String: String]) -> SoggettoCreato {
        .init(nome: "disegno", dice: "un disegno fatto apposta", parole: ["disegno"], via: .disegno, parti: d.keys.sorted().map { .init(id: $0, dice: String((dice[$0] ?? "un disegno").prefix(60)), parole: []) }, disegni: d)
    }
}

extension Giro {
    /// Le frasi che non fanno vedere succedere niente: solo camera, niente figura, o un cartello con un nome. Le domande no.
    func frasiDaRiempire(_ l: Lavoro) -> [(id: String, testo: String)] {
        guard let s = l.scena else { return [] }
        let senza = Set(l.senzaImmagine ?? []), passi = l.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi ?? []
        return s.frasi.filter { f in
            !f.testo.hasSuffix("?") && !f.immagini.contains { DisegnoVideo.suo($0.parte) } && (senza.contains(f.id) || !f.immagini.contains { m in
                // una parte puntata col suo nome fa gia' vedere di che cosa si parla
                if m.evento == "accende", !m.parte.hasSuffix(".insieme"), let c = s.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore, l.creati?[c]?.ritagliata == true { return true }
                guard catalogo.spiega(evento: m.evento) else { return false }
                // un cartello che compare non fa vedere un numero o un'azione
                return !(SchemaVideo.suo(m.parte) && passi.first { SchemaVideo.nome + "." + $0.id == m.parte }.map { [.fa, .elenca].contains($0.azione) } ?? false)
            })
        }.map { ($0.id, $0.testo) }
    }

    /// Mette un disegno al posto della figura di una frase. nil = la scena non passerebbe i controlli, e allora resta com'era.
    func mettiDisegno(_ l: Lavoro, frase id: String, _ d: DisegnoVideo, dice: String) -> Lavoro? {
        guard var s = l.scena, let f = s.frasi.first(where: { $0.id == id }) else { return nil }
        let chiave = SoggettoCreato.chiaveDisegno, usati = Set(s.frasi.filter { $0.id != id }.flatMap(\.immagini).map(\.parte))
        let prima = l.creati?[chiave]
        var D = (prima?.disegni ?? [:]).filter { usati.contains(DisegnoVideo.nome + "." + $0.key) }
        var nomi = Dictionary((prima?.parti ?? []).map { ($0.id, $0.dice) }) { a, _ in a }
        guard D.count < DisegnoVideo.massimo, let n = (1...99).map({ "d\($0)" }).first(where: { D[$0] == nil }) else { return nil }
        D[n] = d; nomi[n] = dice
        let mio = SoggettoCreato.disegni(D, dice: nomi)
        // parte con la frase: il disegno ha tutto il tempo della voce
        let w = f.testo.split(whereSeparator: \.isWhitespace).map(String.init), parola = f.immagini.first?.parola ?? w.first { ScriptParser.content($0).isEmpty == false } ?? w.first ?? ""
        let m = Scena.Immagine(id: "I0", parola: parola, parte: DisegnoVideo.nome + "." + n, evento: DisegnoVideo.evento, prima: String(("prima: " + dice).prefix(80)), dopo: String(dice.prefix(80)), taglio: "frase",
                               vista: .init(piano: "medio", ambiente: "vuoto", lato: D.count % 2 == 1 ? "tre_quarti" : "davanti", mossa: "entra"))
        s.soggetti[DisegnoVideo.nome] = .init(costruttore: chiave, parametri: [:])
        for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == id {
            s.atti[a].frasi[i].immagini = [m]
            s.atti[a].frasi[i].sottotitoli = []; s.atti[a].frasi[i].sottotitoli = RigheSchermo.fai(s.atti[a].frasi[i])
        } }
        return chiudi(l, s, creati: (l.creati ?? [:]).merging([chiave: mio]) { $1 }, frase: id)
    }
    /// Una foto (della persona, o libera col suo credito) al posto della figura di una frase.
    func mettiFoto(_ l: Lavoro, frase id: String, _ c: SoggettoCreato) -> Lavoro? {
        guard var s = l.scena, let f = s.frasi.first(where: { $0.id == id }), c.ritagliata else { return nil }
        let nome = s.soggetti.first { $0.value.costruttore == c.chiave }?.key ?? c.chiave, w = f.testo.split(whereSeparator: \.isWhitespace).map(String.init)
        let parola = f.immagini.first?.parola ?? w.first { !ScriptParser.content($0).isEmpty } ?? w.first ?? ""
        let m = Scena.Immagine(id: "I0", parola: parola, parte: nome + ".insieme", evento: "avvicina", prima: c.generata ? "la figura da lontano" : "la foto da lontano", dopo: String(("si vede " + c.dice).prefix(80)), taglio: "frase", vista: .init(piano: "intero", ambiente: "vuoto", lato: "tre_quarti", mossa: "entra"))
        s.soggetti[nome] = .init(costruttore: c.chiave, parametri: [:])
        for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == id {
            s.atti[a].frasi[i].immagini = [m]
            s.atti[a].frasi[i].sottotitoli = []; s.atti[a].frasi[i].sottotitoli = RigheSchermo.fai(s.atti[a].frasi[i])
        } }
        var x = l; x.creatiVisti = nil
        return chiudi(x, s, creati: (l.creati ?? [:]).merging([c.chiave: c]) { $1 }, frase: id)
    }
    /// La frase torna con le figure che aveva in `prima` (il lavoro di prima del disegno).
    func togliDisegno(_ l: Lavoro, frase id: String, prima: Lavoro) -> Lavoro? {
        guard var s = l.scena, let p = prima.scena, let f = p.frasi.first(where: { $0.id == id }), s.frasi.first(where: { $0.id == id })?.testo == f.testo else { return nil }
        for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == id { s.atti[a].frasi[i].immagini = f.immagini; s.atti[a].frasi[i].sottotitoli = f.sottotitoli } }
        for m in f.immagini { let k = String(m.parte.prefix { $0 != "." }); if s.soggetti[k] == nil { s.soggetti[k] = p.soggetti[k] } }
        for a in s.atti.indices where p.atti.indices.contains(a) { for (k, v) in p.atti[a].stato where s.atti[a].stato[k] == nil && s.soggetti[k] != nil { s.atti[a].stato[k] = v } }
        var x = l
        if prima.senzaImmagine?.contains(id) == true { x.senzaImmagine = (l.senzaImmagine ?? []).filter { $0 != id } + [id] }
        return chiudi(x, s, creati: (prima.creati ?? [:]).merging(l.creati ?? [:]) { $1 }, frase: nil)
    }
    private func chiudi(_ l: Lavoro, _ s0: Scena, creati: [String: SoggettoCreato], frase: String?) -> Lavoro? {
        var x = l, s = s0
        s.rinumera()
        // un soggetto che non si vede piu' lascia il posto: al massimo quattro nella scena, tre creati
        for k in s.soggetti.keys.sorted() where !s.immagini.contains(where: { m in m.parte.hasPrefix(k + ".") || m.insieme.contains { $0.parte.hasPrefix(k + ".") } }) { if s.soggetti.count > ControlloScena.soggetti || k == DisegnoVideo.nome { s.soggetti[k] = nil; for a in s.atti.indices { s.atti[a].stato[k] = nil } } }
        x.creati = creati
        s.creati = creati.filter { k, _ in s.soggetti.values.contains { $0.costruttore == k } }
        if s.creati?.isEmpty == true { s.creati = nil }
        guard (s.creati?.count ?? 0) <= SoggettoCreato.maxCreati, s.soggetti.count <= ControlloScena.soggetti else { return nil }
        let cat = catalogo.con(creati), g = con(cat)
        guard case .success(let y) = Compilatore(cat, controllo: g.controllo, comeScritto: l.tuo == true).verificata(s) else { return nil }
        x.scena = y
        if let frase { x.senzaImmagine?.removeAll { $0 == frase } }
        x.immaginiSemplici = g.immaginiSemplici(y, senza: x.senzaImmagine ?? [])
        return x
    }
}
