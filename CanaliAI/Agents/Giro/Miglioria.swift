import Foundation

// "Rifallo meglio": si riparte dal lavoro salvato (domanda, fonti, frasi, scena) e si cambiano solo le cose deboli, con gli strumenti che ci sono gia'.
// Una modifica resta solo se passa gli stessi controlli di prima e non lascia piu' difetti di prima. Se no, quel pezzo torna com'era.

/// Quello che ha chiesto la persona, tradotto in cose che si sanno fare: a che velocita' parlare, quali frasi, testo o figura.
struct RichiestaMeglio: Hashable, Sendable {
    var testo: String
    /// Di quanto cambia la voce (1,1 = un decimo piu' svelta). nil = non l'ha chiesto.
    var passo: Double? = nil
    /// Le frasi di cui parla, le piu' vicine per prime.
    var frasi: [String] = [], suTesto = true, suFigura = true
    /// Vuole figure piu' varie in tutto il video.
    var viste = false
    /// Ha chiesto qualcosa che qui non si riconosce: si dice.
    var nonCapita = false

    private static let svelto = #"(?:piu'?|un po'?(?: piu'?)?) (?:veloc\w*|svelt\w*|rapid\w*|cort\w*|brev\w*|dinamic\w*|ritmo)|meno lent\w*|troppo (?:lent\w*|lung\w*)|accelera\w*|velocizza\w*|accorcia\w*"#
    private static let calmo = #"(?:piu'?|un po'?(?: piu'?)?) (?:lent\w*|calm\w*|distes\w*)|meno (?:veloc\w*|svelt\w*)|troppo (?:veloc\w*|svelt\w*)|rallenta\w*"#
    /// Parole che dicono come, non dove.
    private static let generiche: Set<String> = Set("parte parti punto pezzo video short figura figure immagine immagini scena scene frase frasi testo parole chiaro chiara chiari chiare chiarezza meglio migliore bello bella belle belli brutto brutta semplice semplici capire capisce capiscono vedere vede vedono vedi mostra mostrare mostri spiega spiegare spiegata spiegato bene male far fai fare fammi metti mettere voglio vorrei grande grandi piccolo piccola vicino lontano veloce lento lenta corto corta lungo lunga dove quando rifai rifallo cambia cambiare troppo molto poco piu meno prima ultima primo ultimo inizio fine finale apertura inquadratura inquadrature diverso diversa diverse diversi vario varie altre altra altri altro piace convince sbagliata sbagliato noioso noiosa interessante dice detto voce dell dello della dei degli delle nell nello nella nei nelle sull sullo sulla sui dall dallo dalla all allo alla con senza quell quella quello quest questa questo che non".split(separator: " ").map(String.init))

    static func leggi(_ testo: String, _ s: Scena, _ cat: Catalogo) -> RichiestaMeglio? {
        let detto = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !detto.isEmpty else { return nil }
        var r = RichiestaMeglio(testo: String(detto.prefix(300))), t = ScriptParser.fold(detto).replacingOccurrences(of: "\u{2019}", with: "'")
        func c(_ p: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
        for (p, x) in [(svelto, 1.1), (calmo, 0.92)] where r.passo == nil && c(p) { r.passo = x; t = t.replacingOccurrences(of: p, with: " ", options: .regularExpression) }
        let T = c(#"\b(?:fras[ei]|parole|testo|dice|detto|spieg\w*|capi(?:re|sce|scono))\b"#), F = c(#"\b(?:figur[ae]|immagin[ei]|scen[ae]|inquadratur[ae]|ved(?:e|ere|ono|i)|mostr\w*|disegn\w*)\b"#)
        if T != F { r.suTesto = T; r.suFigura = F }
        r.viste = c(#"\b(?:divers[ei]|vari[ae]?|altre (?:viste|figure|immagini|inquadrature)|inquadrature|sempre (?:uguali|le stesse)|tutte uguali|ripetitiv\w*)\b"#)
        let tutte = s.frasi
        // "la prima figura", "l'inizio", "la frase 3", "l'ultima"
        if c(#"\bprim[ao] (?:figura|immagine|scena|frase|parte|secondi?)\b|\b(?:inizio|apertura)\b|\bprimi secondi\b"#), let f = tutte.first { r.frasi = [f.id] }
        if c(#"\bultim[ao] (?:figura|immagine|scena|frase|parte)\b|\b(?:alla|la|il) fin(?:e|ale)\b"#), let f = tutte.last { r.frasi.append(f.id) }
        if let m = t.range(of: #"\bfrase (?:numero )?\d{1,2}\b"#, options: .regularExpression), let n = Int(t[m].filter(\.isNumber)), tutte.indices.contains(n - 1) { r.frasi.append(tutte[n - 1].id) }
        if let m = t.range(of: #"\b(?:figura|immagine|scena) (?:numero )?\d{1,2}\b"#, options: .regularExpression), let n = Int(t[m].filter(\.isNumber)), s.immagini.indices.contains(n - 1), let f = tutte.first(where: { $0.immagini.contains { $0.id == s.immagini[n - 1].id } }) { r.frasi.append(f.id) }
        let w = ScriptParser.content(t).filter { !generiche.contains($0) && !$0.allSatisfy(\.isNumber) }
        guard r.frasi.isEmpty else { return r }
        func quante(_ x: String) -> Int { let y = ScriptParser.content(x); return Set(w).filter { k in y.contains { Catalogo.nomina(k, $0) || ScriptParser.sameWord(k, $0) } }.count }
        let comp = Compilatore(cat)
        let voti = tutte.enumerated().map { i, f -> (id: String, punti: Int, i: Int) in
            // vale quello che la frase dice e quello che la sua figura mostra: "la parte del cuore" puo' essere solo disegnata
            let figure = f.immagini.map { m -> String in
                let n = String(m.parte.prefix { $0 != "." }), p = String(m.parte.dropFirst(n.count + 1)), x = s.soggetti[n]
                return [p.replacingOccurrences(of: "[._]", with: " ", options: .regularExpression), x.flatMap { cat.parte($0, p) }.map { comp.chiama($0, p) } ?? "", m.dopo].joined(separator: " ")
            }.joined(separator: " ")
            return (f.id, quante(f.testo) * 2 + quante(figure), i)
        }
        if let m = voti.map(\.punti).max(), m > 0 {
            // la domanda iniziale nomina quasi sempre il soggetto: non e' "la parte" di cui si parla, se ce n'e' un'altra
            let v = voti.filter { $0.punti == m }, senza = v.filter { $0.i > 0 }
            r.frasi = (senza.isEmpty ? v : senza).prefix(2).map(\.id)
        }
        r.nonCapita = r.frasi.isEmpty && r.passo == nil && !r.viste && !w.isEmpty
        return r
    }
}

struct Miglioria: Sendable {
    /// Una cosa debole da sistemare, in ordine d'importanza.
    struct Punto: Hashable, Sendable {
        enum Che: String, Sendable { case chiesto, dubbio, creato, nonSiVede, semplice, uguali, prima }
        var che: Che, frase: String
        /// nil = riguarda le parole.
        var immagine: String? = nil
        var perche: String
    }
    struct Cambio: Hashable, Sendable {
        var frase: String? = nil
        var dice: String
        /// Il video va rigirato (una frase solo ricontrollata no).
        var siVede = true
    }
    let prima: Giro.Lavoro
    var dopo: Giro.Lavoro
    var cambi: [Cambio] = [], no: [String] = []
    /// Le frasi la cui figura non passava i conti della pagina: li' la modifica vale solo se ora passa.
    var daGuarire: Set<String> = []
    /// Le frasi cambiate per volere della persona.
    var chieste: Set<String> = []
    static let massimo = 4

    var daRigirare: Bool { cambi.contains(where: \.siVede) }

    /// Quel pezzo torna com'era: parole, figure, fonti e dubbi insieme.
    mutating func annulla(_ f: String, _ comp: Compilatore, perche: String?) {
        guard let v = prima.scena, var s = dopo.scena else { return }
        for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == f { if let x = v.frasi.first(where: { $0.id == f }) { s.atti[a].frasi[i] = x } } }
        s.rinumera()
        guard let x = try? comp.verificata(s).get() else { annullaTutto(perche); return }
        dopo.scena = x
        dopo.dubbi?[f] = prima.dubbi?[f]; dopo.citate?[f] = prima.citate?[f]
        if let i = s.frasi.firstIndex(where: { $0.id == f }), let a = prima.frasi, let b = dopo.frasi, a.count == b.count, a.indices.contains(i) { dopo.frasi?[i] = a[i] }
        let tolti = cambi.contains { $0.frase == f }
        cambi.removeAll { $0.frase == f }
        if tolti, let perche { no.append("frase \(f.dropFirst()): \(perche), resta com'era") }
    }
    /// Tutto quello che si vede torna com'era; la velocita' della voce non c'entra con le figure.
    mutating func annullaTutto(_ perche: String?) {
        let passo = dopo.passo, voce = cambi.filter { $0.frase == nil && passo != prima.passo && $0.dice.hasPrefix("la voce") }
        dopo = prima; dopo.passo = passo; cambi = voce
        if let perche { no.append(perche) }
    }
}

extension Giro {
    // MARK: che cosa e' debole

    /// Due figure di fila con la stessa cosa, lo stesso evento e la stessa vista: sembra un fermo immagine. Torna la seconda.
    static func uguali(_ s: Scena) -> [String] {
        zip(s.immagini, s.immagini.dropFirst()).filter { a, b in a.parte == b.parte && a.evento == b.evento && a.argomenti == b.argomenti && a.vista.piano == b.vista.piano && a.vista.lato == b.vista.lato }.map(\.1.id)
    }
    /// La prima figura non fa succedere niente, e il suo soggetto saprebbe farlo.
    func primaDebole(_ s: Scena) -> Bool {
        guard let m = s.immagini.first, !catalogo.spiega(evento: m.evento), let x = s.soggetti[String(m.parte.prefix { $0 != "." })] else { return false }
        return catalogo.parti(x).contains { catalogo.parte(x, $0)?.eventi.keys.contains { catalogo.spiega(evento: $0) && $0 != "trasforma" } == true }
    }
    private func ferme(_ s: Scena) -> Int { s.frasi.filter { !$0.testo.hasSuffix("?") && !$0.immagini.contains { catalogo.spiega(evento: $0.evento) } }.count }
    /// Quanti difetti vede il codice: una modifica non li puo' aumentare. `chiesta`: quello che vuole la persona puo' anche essere una vista ferma.
    func difettiCodice(_ s: Scena, chiesta: Bool = false) -> Int {
        Self.uguali(s).count + (chiesta ? 0 : ferme(s) + (primaDebole(s) ? 1 : 0)) + controllo.controlla(s).filter { $0.codice != "fatto_non_letto" && $0.codice != "non_pronto" }.count
    }
    /// Le frasi scritte o corrette dalla persona: non si riscrivono mai.
    static func sue(_ l: Lavoro) -> Set<String> {
        guard let s = l.scena else { return [] }
        if l.tuo == true { return Set(s.frasi.map(\.id)) }
        var out = Set(l.mie ?? []).union((l.dubbi ?? [:]).filter { $0.value.hasPrefix("l'hai scritta tu") }.keys)
        // corrette prima che si tenesse l'elenco: nel copione c'e' ancora la frase di partenza
        if let f = l.frasi, f.count == s.frasi.count { for (a, b) in zip(f, s.frasi) where ScriptParser.words(a.testo) != ScriptParser.words(b.testo) { out.insert(b.id) } }
        return out
    }
    /// La lista corta. `difetti`: i conti della pagina sull'ultima scheda. Prima quello che hai chiesto tu.
    func punti(_ l: Lavoro, chiesto r: RichiestaMeglio?, difetti: [ErroreScena]) -> [Miglioria.Punto] {
        guard let s = l.scena else { return [] }
        var out: [Miglioria.Punto] = [], suoi: [Miglioria.Punto] = []
        func metti(_ p: Miglioria.Punto) { if !(suoi + out).contains(where: { $0.frase == p.frase && ($0.immagine == nil) == (p.immagine == nil) }) { out.append(p) } }
        let mie = Self.sue(l)
        for f in s.frasi where r?.frasi.contains(f.id) == true {
            if r?.suTesto == true, !mie.contains(f.id), !f.testo.hasSuffix("?") { suoi.append(.init(che: .chiesto, frase: f.id, perche: r!.testo)) }
            if r?.suFigura == true, let m = f.immagini.first(where: { !catalogo.spiega(evento: $0.evento) }) ?? f.immagini.first { suoi.append(.init(che: .chiesto, frase: f.id, immagine: m.id, perche: r!.testo)) }
        }
        for f in s.frasi { if let d = l.dubbi?[f.id], !mie.contains(f.id), !f.testo.hasSuffix("?") { metti(.init(che: .dubbio, frase: f.id, perche: d)) } }
        for e in difetti where e.blocca { if let f = s.frasi.first(where: { $0.immagini.contains { $0.id == e.dove } }) { metti(.init(che: .nonSiVede, frase: f.id, immagine: e.dove, perche: e.messaggio)) } }
        for f in s.frasi { if let d = l.immaginiSemplici?[f.id], let m = f.immagini.first(where: { !catalogo.spiega(evento: $0.evento) }) { metti(.init(che: .semplice, frase: f.id, immagine: m.id, perche: d)) } }
        for i in Self.uguali(s) { if let f = s.frasi.first(where: { $0.immagini.contains { $0.id == i } }) { metti(.init(che: .uguali, frase: f.id, immagine: i, perche: "e' uguale a quella prima")) } }
        if primaDebole(s), let f = s.frasi.first, let m = f.immagini.first { metti(.init(che: .prima, frase: f.id, immagine: m.id, perche: "e' la prima figura e non succede niente")) }
        // in fondo: il video nell'insieme spiega, ma qui si muove solo la camera. Se c'e' un evento che c'entra e' meglio
        for f in s.frasi where !f.testo.hasSuffix("?") && !f.immagini.contains(where: { catalogo.spiega(evento: $0.evento) }) { if let m = f.immagini.first { metti(.init(che: .semplice, frase: f.id, immagine: m.id, perche: "si muove solo la camera")) } }
        return suoi + out.prefix(Miglioria.massimo)
    }

    // MARK: migliora

    func migliora(_ l: Lavoro, chiesto testo: String = "", difetti: [ErroreScena] = []) async throws -> Miglioria {
        guard let s0 = l.scena else { throw ErroreGiro.nonRiuscito("Il copione di questo video non c'e' piu': crealo di nuovo.") }
        var comp = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true)
        var x = Miglioria(prima: l, dopo: l)
        switch comp.verificata(s0) {
        case .success(let s): if s.catalogo != s0.catalogo { x.dopo.scena = s }
        case .failure(let p): throw ErroreGiro.nonRiuscito("L'app e' cambiata e questa scena non va piu' bene cosi'. \(p.testo)")
        }
        let r = RichiestaMeglio.leggi(testo, s0, catalogo), P = punti(x.dopo, chiesto: r, difetti: difetti)
        x.chieste = Set(P.filter { $0.che == .chiesto }.map(\.frase))
        x.daGuarire = Set(P.filter { $0.che == .nonSiVede }.map(\.frase))
        if !P.isEmpty { await log("Riparatore", "da migliorare: " + P.map { "\($0.immagine ?? $0.frase) (\($0.che.rawValue)) \($0.perche)" }.joined(separator: "; ")) }
        if let r { velocita(r, &x); if r.nonCapita { x.no.append("\"\(r.testo)\": nel video non trovo di che cosa parli, o e' una cosa che da solo non so cambiare") } }
        if let r, r.suTesto, r.frasi.contains(where: Self.sue(l).contains) { x.no.append(r.suFigura ? "le parole di quella frase sono tue: ho guardato solo la figura" : "le parole di quella frase sono tue e non le tocco: cambiale tu, toccandole nella scheda") }
        try await parole(P.filter { $0.immagine == nil }, &x, comp)
        let schema = l.schema == true && l.creati?[SoggettoCreato.chiaveSchema] != nil
        if schema { try await rifaiSchemi(P, &x); comp = Compilatore(catalogo.con(x.dopo.creati), controllo: controllo, comeScritto: l.tuo == true) }
        if r?.viste == true { varie(&x, comp) }
        stesse(&x, comp)
        if !schema {
            // prima un'altra figura vera; dove non si trova, e si muove ancora solo la camera, un passo di schema
            let restano = try await rifaiPassi(P.filter { $0.immagine != nil && $0.che != .uguali }, &x), g = con(catalogo.con(x.dopo.creati)), prima = x.dopo.scena
            try await g.figure(restano, &x, Compilatore(g.catalogo, controllo: g.controllo, comeScritto: l.tuo == true))
            try await g.passiNuovi(restano.filter { p in x.dopo.scena?.frasi.first { $0.id == p.frase }?.immagini == prima?.frasi.first { $0.id == p.frase }?.immagini }, &x)
        }
        if let s = x.dopo.scena { x.dopo.immaginiSemplici = con(catalogo.con(x.dopo.creati)).immaginiSemplici(s, senza: x.dopo.senzaImmagine ?? []) }
        return x
    }

    /// Voce piu' svelta o piu' distesa, dentro ai 20-100 secondi di uno Short e ai limiti in cui si capisce ancora.
    private func velocita(_ r: RichiestaMeglio, _ x: inout Miglioria) {
        guard let k = r.passo, let s = x.dopo.scena else { return }
        let ora = x.dopo.passo ?? 1, d = TempiScena.stima(s).durata, nuovo = min(1.15, max(0.88, ora * k))
        if abs(nuovo - ora) < 0.02 { x.no.append(k > 1 ? "la voce e' gia' svelta: di piu' non si capirebbe" : "la voce e' gia' distesa: di piu' suonerebbe strana"); return }
        guard ControlloScena.durate.contains(d / nuovo) else { x.no.append(k > 1 ? "la voce non la accelero: il video durerebbe meno di 20 secondi" : "la voce non la rallento: il video durerebbe piu' di 100 secondi"); return }
        x.dopo.passo = nuovo
        x.cambi.append(.init(frase: nil, dice: "la voce va un po' piu' \(k > 1 ? "svelta" : "calma"): da circa \(Int((d / ora).rounded())) a \(Int((d / nuovo).rounded())) secondi"))
    }

    // MARK: parole

    /// Riscrive le frasi deboli con la loro fonte, una volta sola, e le ricontrolla come il Controllore.
    private func parole(_ P: [Miglioria.Punto], _ x: inout Miglioria, _ comp: Compilatore) async throws {
        guard !P.isEmpty, let s0 = x.dopo.scena else { return }
        var F = s0.frasi.map { FraseDetta(testo: $0.testo, citate: x.dopo.citate?[$0.id] ?? []) }
        let id = s0.frasi.map(\.id), l = x.dopo
        var restano = P
        // quella su cui il Controllore non aveva risposto forse va bene cosi': si richiede, senza riscriverla
        let mute = P.filter { $0.che == .dubbio && $0.perche == Self.muta }
        if !mute.isEmpty {
            let no = try await confronta(mute.map { ($0.frase, F[id.firstIndex(of: $0.frase)!]) }, l)
            for m in mute where no[m.frase] == nil {
                x.dopo.dubbi?[m.frase] = nil; segna(&x, m.frase) { $0.dubbio = nil }
                x.cambi.append(.init(frase: m.frase, dice: "frase \(m.frase.dropFirst()): l'ho ricontrollata, e' nella fonte", siVede: false)); restano.removeAll { $0 == m }
            }
        }
        // la fonte giusta: quella citata, o quella che la regge davvero
        let fonti = Dictionary(uniqueKeysWithValues: restano.map { p in let f = F[id.firstIndex(of: p.frase)!], q = prova(f.testo, f.citate, l).schede; return (p.frase, q.isEmpty ? f.citate : q) })
        for p in restano where fonti[p.frase]!.isEmpty { x.no.append("frase \(p.frase.dropFirst()): non ho una fonte da cui riscriverla") }
        restano.removeAll { fonti[$0.frase]!.isEmpty }
        guard !restano.isEmpty else { return }
        let raw = try await chiedi("Riparatore", MetodoFrasi.riparatoreSystem, "Domanda del video: \(l.domanda)\n\n" + restano.map { p in
            let perche = p.che == .chiesto ? "chi guarda ha chiesto: \"\(p.perche)\". Di' la stessa cosa in modo piu' chiaro e semplice, senza aggiungere niente" : p.perche
            return "\(p.frase)) \(F[id.firstIndex(of: p.frase)!].testo)\n   non va: \(perche)\n   fonte: \(fonteDi(fonti[p.frase]!, l))" }.joined(separator: "\n") + MetodoFrasi.riparatoreAncora(restano.map(\.frase)), MetodoFrasi.riparatore)
        await log("Riparatore", raw)
        var nuove: [String: FraseDetta] = [:], no: [String: String] = [:]
        let righe = LettoreFatti.righe(raw)
        for r in righe {
            // una frase chiesta e una sola riga di risposta: e' quella, anche se il modello ha sbagliato il numero (i controlli sono gli stessi)
            guard let m = r.range(of: #"^F\d{1,2}\s*[).:]\s*"#, options: .regularExpression), let p = restano.first(where: { $0.frase == r[m].filter { $0.isLetter || $0.isNumber } }) ?? (restano.count == 1 && righe.count == 1 ? restano[0] : nil) else { continue }
            nuove[p.frase] = .init(testo: Grounding.accents(String(r[m.upperBound...]).components(separatedBy: "|")[0].trimmingCharacters(in: CharacterSet(charactersIn: " \""))), citate: fonti[p.frase]!)
        }
        let ignote = await sconosciute(nuove.values.map(\.testo), l)
        for p in restano {
            let i = id.firstIndex(of: p.frase)!
            guard var n = nuove[p.frase] else { no[p.frase] = "non mi e' venuta una frase migliore"; continue }
            n.testo = conForse(n.testo, n.citate, l)
            if let q = rifiuta(n, i, F, l, ignote) { no[p.frase] = q; continue }
            F[i] = n
        }
        let daVedere = restano.filter { no[$0.frase] == nil }.map { (id: $0.frase, f: F[id.firstIndex(of: $0.frase)!]) }
        for (f, q) in try await confronta(daVedere, l) { no[f] = "la frase nuova non passa il controllo (\(q))" }
        for p in restano where no[p.frase] == nil {
            let i = id.firstIndex(of: p.frase)!, n = F[i], schede = x.dopo.schede ?? [], numeri = LettoreFatti.numeri(n.testo, citate: n.citate, schede: schede, domanda: l.domanda)
            guard case .success(let (s, _)) = comp.cambia(x.dopo.scena!, frase: p.frase, testo: n.testo, schede: schede + numeri), ControlloScena.durate.contains(TempiScena.stima(s).durata / (x.dopo.passo ?? 1)) else { no[p.frase] = "la frase nuova non sta nel video"; continue }
            x.dopo.scena = s; x.dopo.schede = schede + numeri
            x.dopo.citate = (x.dopo.citate ?? [:]).merging([p.frase: n.citate]) { $1 }; x.dopo.dubbi?[p.frase] = nil
            segna(&x, p.frase) { $0 = n }
            x.cambi.append(.init(frase: p.frase, dice: "frase \(p.frase.dropFirst()), \(p.che == .chiesto ? "come hai chiesto" : "era da controllare"): ora dice \"\(s.frasi[i].testo)\""))
        }
        for (f, q) in no.sorted(by: { $0.key < $1.key }) { x.no.append("frase \(f.dropFirst()): \(q), resta com'era") }
    }
    private func segna(_ x: inout Miglioria, _ f: String, _ fai: (inout FraseDetta) -> Void) {
        guard let s = x.dopo.scena, let i = s.frasi.firstIndex(where: { $0.id == f }), let n = x.dopo.frasi?.count, n == s.frasi.count else { return }
        fai(&x.dopo.frasi![i])
    }
    /// Gli stessi motivi per cui il Controllore toglie una frase. nil = va bene (manca solo il confronto col modello).
    private func rifiuta(_ n: FraseDetta, _ i: Int, _ F: [FraseDetta], _ l: Lavoro, _ ignote: Set<String>) -> String? {
        let t = n.testo, v = F[i].testo, w = Frasi.parole(t), u = i == F.count - 1
        if ScriptParser.words(t) == ScriptParser.words(v) { return "non mi e' venuta una frase migliore" }
        if !(6...ControlloScena.paroleFrase).contains(w) { return "la frase nuova e' troppo \(w < 6 ? "corta" : "lunga")" }
        if u ? Self.causaNuova(t, v) || !Frasi.risponde(t, domanda: l.domanda, risposta: l.spiegazione?.risposta ?? "") : !Self.stessaIdea(t, v) { return "la frase nuova diceva un'altra cosa" }
        if let q = prova(t, n.citate, l).problema { return "la frase nuova non sta nella fonte (\(q))" }
        if !Frasi.difettiInPiu([.init(testo: t, fonti: [])], domanda: l.domanda, risposta: "", ignote: ignote).detti.filter({ $0.hasPrefix("la parola") }).isEmpty { return "la frase nuova aveva una parola che non esiste" }
        if Frasi.senzaSenso(t, prima: i > 0 ? F[i - 1].testo : nil) || Frasi.riempitivo(t, domanda: l.domanda) { return "la frase nuova da sola non si capiva" }
        if i + 1 < F.count, Frasi.senzaSenso(F[i + 1].testo, prima: t), !Frasi.senzaSenso(F[i + 1].testo, prima: v) { return "con la frase nuova quella dopo non si capiva" }
        if F.indices.contains(where: { $0 != i && $0 > 0 && (Frasi.stessa(F[$0].testo, t) || Self.giaDetto(t, F[$0].testo) >= 0.8) }) { return "la frase nuova ripeteva un'altra" }
        if CandidatiWeb.copiata(t, (l.schede ?? []).filter { n.citate.contains($0.id) }) { return "la frase nuova era copiata dalla fonte" }
        return nil
    }

    // MARK: figure

    /// Figure piu' varie: posti, lati e luce, mai quello che succede.
    private func varie(_ x: inout Miglioria, _ comp: Compilatore) {
        guard let s = x.dopo.scena else { return }
        let d = comp.diversa(s, da: [s]).scena
        if d != s, difettiCodice(d) <= difettiCodice(s) { x.dopo.scena = d; x.cambi.append(.init(frase: nil, dice: "le figure si guardano da punti diversi e con un'altra luce")) } else { x.no.append("inquadrature piu' varie di cosi', con questi soggetti, non ne ho") }
    }
    /// Due figure di fila uguali: la seconda si guarda da un'altra distanza o da un altro lato. Qui il modello non serve.
    private func stesse(_ x: inout Miglioria, _ comp: Compilatore) {
        for i in x.dopo.scena.map(Self.uguali) ?? [] {
            guard let s = x.dopo.scena, let m = s.immagini.first(where: { $0.id == i }), let f = s.frasi.first(where: { $0.immagini.contains { $0.id == i } }) else { continue }
            let camera = !catalogo.spiega(evento: m.evento)
            var prove = comp.piani(s, i).filter { $0 != m.vista.piano && ["intero", "medio", "macro"].contains($0) }.map { ($0, m.vista.lato) }
            if camera { prove += ["alto", "davanti", "basso", "tre_quarti"].filter { $0 != m.vista.lato }.map { (m.vista.piano, $0) } }
            for (piano, lato) in prove {
                guard let n = try? comp.cambia(s, i, { $0.vista.piano = piano; $0.vista.lato = lato }).get(), difettiCodice(n) < difettiCodice(s) else { continue }
                x.dopo.scena = n
                x.cambi.append(.init(frase: f.id, dice: "figura della frase \(f.id.dropFirst()): era uguale a quella prima, ora si guarda \(piano != m.vista.piano ? Compilatore.nome(piano: piano) : "da un altro lato")"))
                break
            }
        }
    }

    /// Una domanda per figura (tutte insieme il modello piccolo ricopiava l'esempio), e a confronto con quella di adesso.
    /// Si chiede nei due ordini: vale solo se vince tutte e due le volte, cosi' "1 per abitudine" non passa (misurato col 4B su 12 coppie: 12 giuste, col "va bene si' o no?" 11).
    static let guardaSystem = "Una frase di un video ha due figure possibili. Scegli quella che fa capire meglio la frase. Rispondi solo con un numero: 1 o 2."
    func meglioCosi(_ frase: String, nuova: String, adesso: String) async throws -> Bool {
        for (a, b, due) in [(nuova, adesso, false), (adesso, nuova, true)] {
            let raw = try await chiedi("Controllore", Self.guardaSystem, "Frase: \(frase)\n1 = \(a)\n2 = \(b)", MetodoFrasi.porta)
            await log("Controllore", "\(nuova): \(raw)")
            if Self.leggiForma(raw) != due { return false }      // leggiForma: 1 = false, 2 = true
        }
        return true
    }
    /// Le figure rifatte dal modello, una sola richiesta per tutte. Restano quelle che fanno vedere quello che dice la frase.
    private func figure(_ P: [Miglioria.Punto], _ x: inout Miglioria, _ comp: Compilatore) async throws {
        guard !P.isEmpty, let s0 = x.dopo.scena else { return }
        let R = P.map { p -> (id: String, perche: String) in (p.immagine!, {
            switch p.che {
            case .chiesto: "chi guarda ha chiesto: \"\(p.perche)\""
            case .prima: "e' la prima figura del video e si muove solo la camera: fai succedere subito qualcosa che c'entra con la domanda"
            case .nonSiVede: "\(p.perche): cambia piano o evento"
            default: "si muove solo la camera: scegli un evento che faccia vedere quello che dice la frase mentre succede"
            }
        }()) }
        let (s1, falliti) = try await ridisegna(x.dopo, s0, R)
        func di(_ s: Scena, _ i: String) -> Scena.Immagine? { s.immagini.first { $0.id == i } }
        // "tutto il soggetto: rimbalza" si legge "ora tutto il soggetto rimbalza"
        func dice(_ m: Scena.Immagine) -> String { m.dopo.contains(": ") ? "ora " + m.dopo.replacingOccurrences(of: ": ", with: " ") : "ora si vede \(m.dopo)" }
        var no = falliti.mapValues { _ in "non ho trovato una figura migliore" }, dubbie: [(p: Miglioria.Punto, n: Scena.Immagine, f: Scena.Frase)] = [], buone: [(p: Miglioria.Punto, n: Scena.Immagine)] = []
        for p in P where no[p.immagine!] == nil {
            guard let n = di(s1, p.immagine!), let v = di(s0, p.immagine!), n != v, let f = s1.frasi.first(where: { $0.id == p.frase }) else { no[p.immagine!] = "non ho trovato una figura migliore"; continue }
            if p.che == .chiesto || p.che == .nonSiVede && n.evento == v.evento && n.parte == v.parte { buone.append((p, n)); continue }
            guard catalogo.spiega(evento: n.evento) || p.che == .nonSiVede else { no[p.immagine!] = "anche nella figura nuova non succedeva niente"; continue }
            let nome = String(n.parte.prefix { $0 != "." }), q = s1.soggetti[nome].flatMap { catalogo.parte($0, String(n.parte.dropFirst(nome.count + 1))) }
            // un cambio di colore all'inizio, o su un soggetto che diventa altro, cambierebbe il resto del video: va bene solo se lo dice la frase ("la clorofilla si interrompe")
            if p.che != .nonSiVede, n.evento == "trasforma" || q?.diventa != nil && !catalogo.detto(n.evento, in: f.testo, di: q) { no[p.immagine!] = "la figura nuova avrebbe cambiato anche le altre"; continue }
            if p.che != .prima, catalogo.detto(n.evento, in: f.testo, di: q) { buone.append((p, n)) } else { dubbie.append((p, n, f)) }
        }
        // dove il modello non ha trovato niente si prova con quello che il soggetto sa fare davvero: scegliere tra due cose gli riesce meglio che inventarne una
        for p in P where no[p.immagine!] != nil {
            if let n = proposta(p, s0, comp), let f = s0.frasi.first(where: { $0.id == p.frase }) { no[p.immagine!] = nil; dubbie.append((p, n, f)) }
        }
        for d in dubbie {
            func chi(_ m: Scena.Immagine) -> String { let n = String(m.parte.prefix { $0 != "." }), r = String(m.parte.dropFirst(n.count + 1)); return s1.soggetti[n].flatMap { catalogo.parte($0, r) }.map { comp.chiama($0, r) } ?? r }
            let adesso = di(s0, d.n.id).map { v in chi(v) + (catalogo.spiega(evento: v.evento) ? ": \(Self.nome(evento: v.evento)) (\(v.dopo))" : ", ferma: si muove solo la camera") } ?? "niente"
            if try await meglioCosi(d.f.testo, nuova: "\(chi(d.n)): \(Self.nome(evento: d.n.evento)) (\(d.n.dopo))", adesso: adesso) { buone.append((d.p, d.n)) } else { no[d.n.id] = "la figura nuova non mostrava quello che dice la frase" }
        }
        for (p, n) in buone {
            let s = x.dopo.scena!
            guard let y = try? comp.cambia(s, n.id, { $0 = n }).get(), difettiCodice(y, chiesta: p.che == .chiesto) <= difettiCodice(s, chiesta: p.che == .chiesto) else { no[n.id] = "la figura nuova aveva piu' difetti di quella di prima"; continue }
            x.dopo.scena = y
            let era = switch p.che { case .chiesto: "come hai chiesto"; case .nonSiVede: "prima \(p.perche)"; case .prima: "all'inizio non succedeva niente"; default: "prima si muoveva solo la camera" }
            x.cambi.append(.init(frase: p.frase, dice: "figura della frase \(p.frase.dropFirst()), \(era): \(dice(n))"))
        }
        for p in P { if let q = no[p.immagine!] { x.no.append("figura della frase \(p.frase.dropFirst()): \(q), resta quella di prima") } }
    }

    /// Un evento vero, tra quelli che i pezzi del soggetto di quella figura sanno fare: prima quello che la frase dice, poi quello sulla stessa parte. Se c'entra lo dice il Controllore.
    private func proposta(_ p: Miglioria.Punto, _ s: Scena, _ comp: Compilatore) -> Scena.Immagine? {
        guard let id = p.immagine, let v = s.immagini.first(where: { $0.id == id }), let f = s.frasi.first(where: { $0.id == p.frase }) else { return nil }
        let nome = String(v.parte.prefix { $0 != "." })
        guard let sog = s.soggetti[nome] else { return nil }
        func punti(_ c: Compilatore.Scelta) -> Int {
            (catalogo.detto(c.evento, in: f.testo, di: catalogo.parte(sog, String(c.parte.dropFirst(nome.count + 1)))) ? 2 : 0) + (c.parte == v.parte ? 1 : 0)
        }
        let buone = comp.scelte(s, id).filter { catalogo.spiega(evento: $0.evento) && $0.evento != "trasforma" && catalogo.parte(sog, String($0.parte.dropFirst(nome.count + 1)))?.diventa == nil }
        for c in buone.enumerated().sorted(by: { (-punti($0.element), $0.offset) < (-punti($1.element), $1.offset) }).map(\.element) {
            if let x = try? comp.cambia(s, id, scelta: c).get(), difettiCodice(x, chiesta: p.che == .chiesto) <= difettiCodice(s, chiesta: p.che == .chiesto) { return x.immagini.first { $0.id == id } }
        }
        return nil
    }

    // MARK: soggetto creato

    /// Un altro soggetto creato al posto di quello che non si riconosceva. Le figure che non lo mostrano restano quelle di prima, insieme a dubbi e fonti.
    /// Va chiamata sul giro col catalogo gia' nuovo.
    func scambia(_ l: Lavoro, _ chiave: String, _ nuovo: SoggettoCreato) async throws -> Lavoro {
        guard let vecchia = l.scena else { throw ErroreGiro.nonRiuscito("Manca il copione.") }
        var x = l
        x.creati?[chiave] = nuovo; x.creatiVisti = nil; x.creatiGuardati?[chiave] = nil
        // le frasi corrette a mano sulla scheda restano quelle
        if let f = x.frasi, f.count == vecchia.frasi.count { for i in f.indices { x.frasi?[i].testo = vecchia.frasi[i].testo } }
        x.scena = nil
        try await immagini(&x)
        guard let s = x.scena, s.frasi.map(\.testo) == vecchia.frasi.map(\.testo) else { throw ErroreGiro.nonRiuscito("Col soggetto nuovo non riesco a tenere le stesse frasi.") }
        let k = catalogo.con(x.creati), comp = Compilatore(k, controllo: ControlloScena(catalogo: k, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l.tuo == true)
        func suo(_ m: Scena.Immagine) -> Bool { vecchia.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore == chiave }
        var buona = s
        for f in vecchia.frasi where !f.immagini.contains(where: { suo($0) || SchemaVideo.suo($0.parte) }) && buona.frasi.first(where: { $0.id == f.id })?.immagini.contains(where: { SchemaVideo.suo($0.parte) }) != true {
            var y = buona
            for a in y.atti.indices { for i in y.atti[a].frasi.indices where y.atti[a].frasi[i].id == f.id { y.atti[a].frasi[i].immagini = f.immagini } }
            // i nomi I1, I2... si rifanno in ordine: il numero di figure di una frase puo' essere cambiato
            y.rinumera()
            if let z = try? comp.verificata(y).get() { buona = z }
        }
        x.scena = buona; x.dubbi = l.dubbi; x.citate = l.citate
        x.immaginiSemplici = con(k).immaginiSemplici(buona, senza: x.senzaImmagine ?? [])
        return x
    }
}

// MARK: - I conti della pagina, prima e dopo

extension Officina {
    /// La scena di prima e quella nuova nello stesso motore 3D: una modifica che porta piu' difetti di prima, o che non guarisce quello che doveva, si annulla.
    func paragona(_ m: Miglioria, _ pagina: @Sendable () async throws -> any PaginaScena) async throws -> Miglioria {
        var x = m
        guard let v0 = m.prima.scena, m.dopo.scena != v0 else { return x }
        let comp = Compilatore(giro.catalogo.con(m.dopo.creati), controllo: giro.controllo, comeScritto: m.prima.tuo == true), v = try comp.verificata(v0).get()
        let p = try await pagina()
        do {
            _ = try await apri(p, v, .stima(v))
            let prima = try await p.conti(nil).difetti
            func quanti(_ d: [ErroreScena], _ s: Scena, _ f: String) -> Int { let ids = s.frasi.first { $0.id == f }?.immagini.map(\.id) ?? []; return d.filter { ids.contains($0.dove) }.count }
            for _ in 0..<Miglioria.massimo + 2 {
                guard let s = x.dopo.scena, s != v else { break }
                guard (try? await apri(p, s, .stima(s))) != nil else { x.annullaTutto("il motore 3D non ha accettato le figure nuove: restano quelle di prima"); break }
                let ora = try await p.conti(nil).difetti, cambiate = Array(Set(x.cambi.filter(\.siVede).compactMap(\.frase))).sorted()
                let peggio = cambiate.filter { f in let a = quanti(prima, v, f), b = quanti(ora, s, f); return b > a || (m.daGuarire.contains(f) && a > 0 && b >= a) }
                if !peggio.isEmpty { for f in peggio { x.annulla(f, comp, perche: m.daGuarire.contains(f) ? "anche la figura nuova non si vedeva bene" : "la figura nuova aveva un difetto che prima non c'era") }; continue }
                if ora.count > prima.count { x.annullaTutto("con le modifiche il video aveva piu' difetti di prima: ho lasciato tutto com'era") }
                break
            }
            await p.libera()
        } catch { await p.libera(); throw error }
        if let s = x.dopo.scena { x.dopo.immaginiSemplici = giro.immaginiSemplici(s, senza: x.dopo.senzaImmagine ?? []) }
        return x
    }
}

// MARK: - La versione di prima

extension CartellaGiro {
    /// Una sola versione di prima, in "prima/": lavoro, figure, il progetto e, se c'era, il video. Il video e' lo stesso file con un altro nome (collegamento): finche' non si rigira non occupa niente.
    var prima: URL { file("prima") }
    var haPrima: Bool { FileManager.default.fileExists(atPath: prima.appendingPathComponent("lavoro.json").path) && FileManager.default.fileExists(atPath: prima.appendingPathComponent("progetto.json").path) }
    private var daTenere: [String] { ["lavoro.json", "scena.json", "conti.json"] + ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).filter { $0.range(of: #"^I\d{1,2}\.jpg$"#, options: .regularExpression) != nil } }

    func conserva(progetto: Data, altri: [String: URL] = [:]) throws {
        let fm = FileManager.default, n = file("prima.nuova")
        try? fm.removeItem(at: n)
        do {
            try fm.createDirectory(at: n, withIntermediateDirectories: true)
            for f in daTenere where c_e(f) { try fm.copyItem(at: file(f), to: n.appendingPathComponent(f)) }
            try progetto.write(to: n.appendingPathComponent("progetto.json"))
            // se il collegamento non riesce il video non si copia: si potra' sempre rigirare
            for (nome, u) in altri where fm.fileExists(atPath: u.path) { try? fm.linkItem(at: u, to: n.appendingPathComponent(nome)) }
            try? fm.removeItem(at: prima)
            try fm.moveItem(at: n, to: prima)
        } catch { try? fm.removeItem(at: n); throw error }
    }
    /// Rimette lavoro e figure di prima e torna il progetto com'era. Il video e la miniatura li riprende chi chiama (`diPrima`), poi `scordaPrima`.
    func riprendi() throws -> Data {
        let fm = FileManager.default
        let p = try Data(contentsOf: prima.appendingPathComponent("progetto.json")), l = try Data(contentsOf: prima.appendingPathComponent("lavoro.json"))
        _ = try JSONDecoder().decode(Giro.Lavoro.self, from: l)      // rovinato: si ferma qui e resta quello di adesso
        for f in daTenere where f.hasPrefix("I") { togli(f) }
        for f in (try? fm.contentsOfDirectory(atPath: prima.path)) ?? [] where f.hasPrefix("I") || ["scena.json", "conti.json"].contains(f) { togli(f); try fm.copyItem(at: prima.appendingPathComponent(f), to: file(f)) }
        try scrivi(l, "lavoro.json")
        return p
    }
    func diPrima(_ nome: String) -> URL? { let u = prima.appendingPathComponent(nome); return FileManager.default.fileExists(atPath: u.path) ? u : nil }
    func scordaPrima() { try? FileManager.default.removeItem(at: prima); togli("prima.nuova") }
}
