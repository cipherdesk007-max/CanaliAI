import Foundation

// Video misti: la figura vera dove la frase parla della cosa, un passo di schema dove la frase dice un'azione che la figura non sa mostrare.
// E la strada intera delle immagini: catalogo, poi un soggetto creato, poi lo schema. "Non lo so mostrare" resta solo se neanche lo schema trova niente da disegnare.

extension Catalogo {
    /// Lo stesso catalogo senza questi soggetti: per un video in cui il nome c'e' ma la cosa e' un'altra.
    func senza(_ nomi: [String]?) -> Catalogo {
        guard let nomi, !nomi.isEmpty else { return self }
        var c = self
        for n in nomi { c.costruttori[n] = nil }
        return c
    }
}

extension Scena {
    /// I1, I2... in ordine: il numero di figure di una frase puo' essere cambiato.
    mutating func rinumera() {
        var n = 0
        for a in atti.indices { for i in atti[a].frasi.indices { for k in atti[a].frasi[i].immagini.indices { n += 1; atti[a].frasi[i].immagini[k].id = "I\(n)" } } }
    }
}

extension SchemaVideo {
    static let nome = "schema"
    static func suo(_ parte: String) -> Bool { parte.hasPrefix(nome + ".") }
}

extension Giro {
    /// Lo stesso giro con un altro catalogo: regole, registro e correttore restano.
    func con(_ c: Catalogo) -> Giro {
        var g = Giro(catalogo: c, controllo: ControlloScena(catalogo: c, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), chiedi: chiedi, log: log)
        g.ignote = ignote; g.regole = regole; g.daSolo = daSolo; g.secondi = secondi; g.massimo = massimo; g.vedere = vedere; g.guai = guai; g.vietata = vietata; g.aggiusta = aggiusta; g.chiusure = chiusure; g.figure = figure; g.ricettario = ricettario
        return g
    }

    // MARK: chi non c'entra

    static let serveSystem = "Rispondi solo con un numero: 1 o 2."
    /// Un soggetto del catalogo che la domanda tocca solo di lato: la pelle in "perche' i serpenti cambiano pelle" e' quella di una persona.
    static func servePrompt(_ domanda: String, _ cosa: String, _ dice: String) -> String {
        "Domanda di un video: \"\(domanda)\"\nLa domanda parla di: \(cosa).\nHo solo questa figura: \(dice).\n1 = la figura fa vedere proprio \(cosa), o il pezzo di \(cosa) di cui parla la domanda\n2 = la figura fa vedere un'altra cosa: un pezzo di un altro essere, una cosa diversa con un nome simile, solo una cosa che c'entra"
    }
    /// La domanda dice che A fa qualcosa a B, A e B sono due pezzi dello stesso soggetto, e nessun suo evento e' quello: la figura farebbe vedere un'altra storia (l'acqua che spegne il fuoco, su una vasca scaldata da una fiamma).
    func altraStoria(_ domanda: String, _ n: String) -> Bool {
        guard let c = catalogo.costruttori[n] else { return false }
        func sua(_ nome: String?) -> String? {
            guard let w = nome.map(ScriptParser.content), !w.isEmpty else { return nil }
            func c_e(_ p: [String]) -> Bool { p.contains { x in w.contains { Catalogo.nomina(ScriptParser.fold(x), $0) } } }
            return c.parti.sorted { $0.key < $1.key }.first { k, q in c_e(k.split(whereSeparator: { "._".contains($0) }).map(String.init) + (q.parole ?? [])) }?.key ?? (c_e(c.parole) ? "insieme" : nil)
        }
        for p in LettoreSchema(domanda).proposte().map(\.passo) where ![.mostra, .fa, .collega, .confronta, .elenca].contains(p.azione) {
            guard let a = sua(p.da), let b = sua(p.cosa ?? p.a ?? p.voci?.first), a != b else { continue }
            if !c.parti.values.contains(where: { q in q.eventi.keys.contains { catalogo.spiega(evento: $0) && catalogo.detto($0, in: domanda, di: q) } }) { return true }
        }
        return false
    }
    /// I soggetti del catalogo che la domanda, o il titolo di una fonte, tira dentro per il nome e che non c'entrano. Si chiede al modello solo quando la cosa nominata dalla domanda non e' una di quelle che il soggetto sa di essere.
    func estranei(_ domanda: String, titoli: [String] = []) async throws -> [String] {
        let suoi = catalogo.scelti(domanda), tutti = suoi.isEmpty ? catalogo.scelti(Set(titoli).sorted().joined(separator: " ")) : suoi
        let N = LettoreSchema(domanda).nomi, cosa = (N.first { $0.prep.isEmpty } ?? N.first)?.testo ?? Creatore.nominata(domanda)
        let w = cosa.map(ScriptParser.content) ?? []
        func suo(_ n: String) -> Bool { let c = catalogo.costruttori[n]; return ((c?.parole ?? []) + (c?.modelli.keys.flatMap { $0.split(separator: "_").map(String.init) } ?? [])).contains { p in w.contains { Catalogo.nomina(ScriptParser.fold(p), $0) } } }
        // la cosa della domanda c'e': gli altri le fanno compagnia ("perche' il sale si scioglie nell'acqua": il cristallo e la vasca)
        let coperta = tutti.contains(where: suo)
        var no: [String] = []
        for n in tutti.prefix(4) {
            guard let c = catalogo.costruttori[n], catalogo.creati?[n] == nil else { continue }
            if altraStoria(domanda, n) { no.append(n); continue }
            // il nome di cui parla la domanda e' il suo: niente da chiedere, a meno di un aggettivo che la scheda non conosce ("virus informatico")
            guard let cosa else { continue }
            if let strano = Self.conAggettivo(domanda, c.parole) {
                if let r = try? await chiedi("Immagini", Self.formaSystem, Self.stessoPrompt(strano, c.dice), .init(tetto: 6, temperatura: 0)), Self.leggiForma(r) == true { no.append(n) }
                continue
            }
            // chiamato solo da un verbo ("come suona una chitarra?") sa far vedere quello che la domanda chiede; se il verbo e' negato, il contrario
            let P = c.parole.map { ScriptParser.fold($0) }, D = ScriptParser.words(domanda).map { ScriptParser.fold($0) }
            let daNome = D.indices.contains { i in ScriptParser.content(D[i]).contains { x in P.contains { Catalogo.nomina($0, x) } } && !(i > 0 && (["come", "perche", "non", "si", "ci", "che", "cosa", "quando"].contains(D[i - 1]) || N.contains { $0.a == i - 1 && $0.prep.isEmpty })) }
            if coperta || w.isEmpty || !daNome && !D.contains("non") { continue }
            // senza una risposta buona resta com'era: il soggetto si usa
            var raw = ""
            do { raw = try await chiedi("Immagini", Self.serveSystem, Self.servePrompt(domanda, cosa, c.dice), .init(tetto: 6, temperatura: 0)) } catch where !(error is CancellationError) && !Task.isCancelled {}
            if Self.leggiForma(raw) == true { no.append(n) }
        }
        if !no.isEmpty { await log("Immagini", "non c'entrano con la domanda: " + no.map { catalogo.costruttori[$0]?.dice ?? $0 }.joined(separator: "; ")) }
        return no
    }

    // MARK: la strada intera

    /// Che cosa fare prima di scrivere: chi non c'entra, se la domanda chiede uno schema, se manca il soggetto.
    struct Avvio: Hashable, Sendable { var esclusi: [String] = [], schema = false, manca = false }
    func avvio(_ domanda: String, titoli: [String] = [], frasi: [String] = []) async throws -> Avvio {
        var a = Avvio()
        a.esclusi = try await estranei(domanda, titoli: titoli)
        let g = a.esclusi.isEmpty ? self : con(catalogo.senza(a.esclusi))
        a.schema = try await g.senzaForma(domanda, frasi: frasi)
        a.manca = !a.schema && g.catalogo.adatti(domanda).isEmpty && g.catalogo.adatti(Set(titoli).sorted().joined(separator: " ")).isEmpty
        return a
    }

    /// Scrive e sceglie le immagini. Se nel catalogo non c'e' niente che c'entra si crea il soggetto (`crea`); se non ci si riesce si spiega con uno schema.
    /// `creato`: chi ha chiamato ha gia' provato a crearlo e non ci e' riuscito.
    func scriviComunque(_ inizio: Lavoro, crea: ((_ creati: [String: SoggettoCreato]) async throws -> [String: SoggettoCreato])?, salvato: () -> Lavoro? = { nil }, salva: @Sendable (Lavoro) async throws -> Void) async throws -> Lavoro {
        let mio = con(catalogo.con(inizio.creati))
        do { return try await mio.scrivi(inizio, salva: salva) } catch ErroreGiro.nonSo(let perche) where inizio.schema != true {
            var l = salvato() ?? inizio
            if let crea {
                let c = l.creati ?? [:], nuovi = try await crea(c)
                if nuovi.count > c.count {
                    l.creati = nuovi
                    do { return try await con(catalogo.con(nuovi)).scrivi(l, salva: salva) } catch ErroreGiro.nonSo { l = salvato() ?? l }
                }
            }
            await log("Immagini", "\(perche) Lo spiego con uno schema")
            l.schema = true; l.scena = nil
            return try await scrivi(l, salva: salva)
        }
    }

    /// Le schede di una frase: quelle citate e quelle dei suoi numeri. Rifacendo le immagini la scheda di un numero c'e' gia': vale anche se la frase, come una domanda, non cita niente.
    static func fatti(_ f: FraseDetta, nuove n: [SchedaFatto], _ schede: [SchedaFatto]) -> [String] {
        let sue = (n + schede).filter { x in x.valore != nil && (n.contains(x) || (x.da ?? []).contains(where: f.citate.contains)) }
        let detti = Grounding.numbers(f.testo).compactMap { x -> Double? in if case .value(let v) = x.what { v } else { nil } }.filter { v in !sue.contains { $0.valore == v } }
        let gia = detti.compactMap { v in schede.first { $0.valore == v && !($0.da ?? []).isEmpty } }
        return f.citate + (sue + gia).map(\.id).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    // MARK: i passi nelle frasi senza un evento

    /// I passi che si possono mettere accanto alla figura vera: azioni che la frase dice. Il legame "chi, che cosa fa, a chi" solo dove non c'e' nessuna figura, e solo se ci sono tutti e due.
    static func passi(_ frase: String, vuota: Bool) -> [LettoreSchema.Proposta] {
        guard !frase.hasSuffix("?") else { return [] }
        let p = LettoreSchema(frase).proposte(), veri = p.filter { ![.mostra, .fa].contains($0.passo.azione) }
        return !veri.isEmpty ? veri : vuota ? Array(p.filter { $0.passo.azione == .fa && $0.passo.da != nil && $0.passo.a != nil && legame($0.passo.porta) }.prefix(1)) : []
    }

    /// "rileva", "sincronizza" si'; "avviene ad", "si perde tutto in" no: li' il secondo nome non subisce niente.
    private static func legame(_ porta: String?) -> Bool {
        guard let w = porta.map(ScriptParser.words), let u = w.last else { return false }
        return !["a", "ad", "al", "allo", "alla", "all", "ai", "agli", "alle", "in", "nel", "nello", "nella", "nell", "nei", "negli", "nelle", "su", "sul", "sullo", "sulla", "sull", "sui", "sugli", "sulle", "di", "d", "del", "dello", "della", "dell", "dei", "degli", "delle", "da", "dal", "dalla", "dallo", "dall", "dai", "dagli", "dalle", "con", "per", "tra", "fra", "come", "e", "sono"].contains(u) || w.contains { $0.hasPrefix("dipend") }
    }

    /// Il passo ridisegnerebbe la cosa che nel video c'e' gia' davvero ("la bocca del vulcano" accanto al vulcano aperto): due vulcani confondono, resta la figura vera.
    func giaInScena(_ p: SchemaVideo.Passo, _ s: Scena) -> Bool {
        let veri = s.soggetti.values.filter { $0.costruttore != SoggettoCreato.chiaveSchema }
        func dice(_ n: String, _ P: [String]) -> Bool { ScriptParser.content(n).contains { w in P.contains { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(w)) } } }
        let cosa = veri.flatMap { catalogo.costruttori[$0.costruttore]?.parole ?? [] }.filter { !Catalogo.vaghe.contains($0) }
        // due cose diverse che si fanno qualcosa: nessuna delle due da sola lo fa vedere
        if [.attacca, .blocca, .colpisce, .attira, .spinge, .copre, .nasce, .confronta].contains(p.azione), Set(p.nomi).count > 1, p.nomi.contains(where: { n in !dice(n, cosa) && !veri.contains { v in catalogo.parti(v).contains { x in x != "insieme" && dice(n, x.split(separator: "_").map(String.init) + (catalogo.parte(v, x)?.parole ?? [])) } } }) { return false }
        if p.nomi.contains(where: { dice($0, cosa) }) { return true }
        // parla solo di pezzi che la figura vera ha gia' ("nasce la lava"): da soli diventerebbero dei blocchetti colorati
        let pezzi = veri.flatMap { v in catalogo.parti(v).filter { $0 != "insieme" }.flatMap { [$0.replacingOccurrences(of: "_", with: " ")] + (catalogo.parte(v, $0)?.parole ?? []) } }
        return !p.nomi.isEmpty && p.nomi.allSatisfy { dice($0, pezzi) }
    }

    /// Dopo le figure: dove la frase dice un'azione e si muoverebbe solo la camera, si vede l'azione. `puntate`: la figura fa gia' vedere quello che la frase dice. `ripetute`: frasi in cui si rivede l'evento di quella prima, perche' la loro non ne aveva uno.
    func conSchemi(_ l: inout Lavoro, ripetute: Set<String> = [], tranne puntate: Set<String> = []) async throws {
        guard !figure.senzaSchemi, let s = l.scena, !(daSolo && (l.immaginiSemplici ?? [:]).isEmpty && l.creatiUsati.isEmpty) else { return }
        let pronto = temaPronto(l.domanda, s)
        let senza = Set(l.senzaImmagine ?? []), F = s.frasi
        let posti = F.filter { f in !f.testo.hasSuffix("?") && !puntate.contains(f.id) && (ripetute.contains(f.id) || senza.contains(f.id) || !f.immagini.contains { catalogo.spiega(evento: $0.evento) }) }
        let tutte = posti.map { f in passi(f.testo, vuota: f.immagini.isEmpty || senza.contains(f.id), in: s).filter { !giaInScena($0.passo, s) && !(pronto && Self.soloParole($0.passo)) } }
        guard tutte.contains(where: { !$0.isEmpty }) else { return }
        let scelte = try await scegliPassi(l, posti.map { .init(testo: $0.testo, citate: []) }, fra: tutte)
        for (f, q) in zip(posti, scelte) { if let q, let n = mettiPasso(l, f.id, q) { l = n } }
        guard let s = l.scena, s.soggetti[SchemaVideo.nome] != nil else { return }
        let g = con(catalogo.con(l.creati))
        l.immaginiSemplici = g.immaginiSemplici(s, senza: l.senzaImmagine ?? [])
        await log("Immagini", "passi di schema: " + s.immagini.filter { SchemaVideo.suo($0.parte) }.map { "\($0.id) \($0.dopo)" }.joined(separator: "; "))
    }

    /// Un nome che non ha una forma ("zone", "differenza"): disegnato diventa un cartello o un simbolo.
    static func soloParole(_ p: SchemaVideo.Passo) -> Bool {
        p.nomi.contains { n in
            guard let w = ScriptParser.content(n).first.map(ScriptParser.fold) else { return true }
            return w.range(of: #"^(?:zon[ae]|part[ei]|cos[ae]|mod[oi]|cas[oi]|tip[oi]|punt[oi]|fas[ei]|stat[oi]|caus[ae]|effett[oi]|process[oi]|fenomen[oi]|livell[oi]|quantita|differenz[ae]|cambiament[oi]|aument[oi]|moment[oi]|temp[oi]|condizion[ei]|risultat[oi]|.{3,}(?:enz[ae]|anz[ae]|ismo|ismi|bilita))$"#, options: .regularExpression) != nil
        }
    }
    /// Il soggetto della domanda ha gia' la sua figura vera: fra una figura e l'altra cartelli e simboli confondono e basta.
    func temaPronto(_ domanda: String, _ s: Scena) -> Bool {
        let d = ScriptParser.content(domanda).map { ScriptParser.fold($0) }
        return s.soggetti.values.contains { v in
            guard !v.costruttore.hasPrefix("creato_"), let c = catalogo.costruttori[v.costruttore] else { return false }
            return (c.parole + catalogo.parti(v).flatMap { catalogo.parte(v, $0)?.parole ?? [] }).filter { !Catalogo.vaghe.contains($0) }.contains { p in d.contains { Catalogo.nomina(ScriptParser.fold(p), $0) } }
        }
    }

    /// Mette un passo di schema in una frase, al posto della camera o del passo di prima. Se la frase e' lunga la figura vera resta, dove la frase la nomina. nil = la scena non passerebbe i controlli.
    func mettiPasso(_ l: Lavoro, _ id: String, _ q: LettoreSchema.Proposta) -> Lavoro? {
        guard let s0 = l.scena, let f = s0.frasi.first(where: { $0.id == id }) else { return nil }
        let chiave = SoggettoCreato.chiaveSchema, usati = Set(s0.frasi.filter { $0.id != id }.flatMap(\.immagini).map(\.parte))
        // quelli che non si vedono piu' restano finche' c'e' posto: "annulla" rimette la frase com'era, e il suo passo deve esserci ancora
        var passi = l.creati?[chiave]?.schema?.passi ?? []
        if passi.count >= SchemaVideo.massimo { passi.removeAll { !usati.contains(SchemaVideo.nome + "." + $0.id) } }
        guard passi.count < SchemaVideo.massimo, let nuovo = (1...99).map({ "p\($0)" }).first(where: { n in !passi.contains { $0.id == n } }) else { return nil }
        var p = q.passo; p.id = nuovo; passi.append(p)
        var schema = SoggettoCreato.schema(passi); schema.schema?.oggetti = Self.tieni(l.creati?[chiave]?.schema?.oggetti, passi)
        let d = LettoreSchema.dice(p), vista = p.azione == .fa && p.esito.map(SchemaVideo.Esito.visibili.contains) == true     // un'azione fra cose vere: di faccia, e per tutta la frase
        let passo = Scena.Immagine(id: "I0", parola: q.parola, parte: SchemaVideo.nome + "." + nuovo, evento: p.azione.evento, prima: String(("prima: " + d).prefix(80)), dopo: String(d.prefix(80)), taglio: "frase",
                                   vista: .init(piano: "medio", ambiente: "vuoto", lato: vista ? "davanti" : ["davanti", "tre_quarti", "fianco"][passi.count % 3], mossa: "entra"))
        let w = ControlloScena.taglia(f.testo).map(ControlloScena.norma)
        func dove(_ x: String) -> Int { w.firstIndex(of: ControlloScena.norma(x)) ?? 0 }
        // "Il ciclone tropicale si forma quando il vapore condensa e rilascia calore": prima la figura, poi il passo; o il contrario
        let figura = vista ? nil : f.immagini.first { !SchemaVideo.suo($0.parte) }.flatMap { m in TempiScena.stima([f.testo]) - 1.1 > Compilatore.fermaAlMassimo + 0.6 && abs(dove(m.parola) - dove(q.parola)) >= 5 && !(l.senzaImmagine ?? []).contains(id) ? m : nil }
        for con in figura == nil ? [nil] : [figura, nil] {
            var x = l, s = s0
            s.soggetti[SchemaVideo.nome] = .init(costruttore: chiave, parametri: [:])
            for a in s.atti.indices { for i in s.atti[a].frasi.indices {
                if s.atti[a].frasi[i].id == id {
                    s.atti[a].frasi[i].immagini = con.map { dove($0.parola) < dove(q.parola) ? [$0, passo] : [passo, $0] } ?? [passo]
                    s.atti[a].frasi[i].sottotitoli = []; s.atti[a].frasi[i].sottotitoli = RigheSchermo.fai(s.atti[a].frasi[i])
                }
            } }
            s.rinumera()
            // al massimo quattro soggetti: uno che non si vede mai lascia il posto
            for k in s.soggetti.keys.sorted() where s.soggetti.count > ControlloScena.soggetti && !s.immagini.contains(where: { $0.parte.hasPrefix(k + ".") }) { s.soggetti[k] = nil; for a in s.atti.indices { s.atti[a].stato[k] = nil } }
            x.creati = (l.creati ?? [:]).merging([chiave: schema]) { $1 }
            s.creati = x.creati!.filter { k, _ in s.soggetti.values.contains { $0.costruttore == k } }
            let cat = catalogo.con(x.creati)
            guard case .success(let y) = Compilatore(cat, controllo: ControlloScena(catalogo: cat, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l.tuo == true).verificata(s) else { continue }
            x.scena = y; x.senzaImmagine?.removeAll { $0 == id }
            return x
        }
        return nil
    }

    /// La frase e' cambiata e il suo passo diceva quella di prima: un passo dalla frase nuova, o la figura vera piu' vicina con la sola camera. nil = non c'era un passo, o non c'e' niente di meglio.
    func passoNuovo(_ l: Lavoro, _ id: String) -> Lavoro? {
        guard let s0 = l.scena, let k = s0.frasi.firstIndex(where: { $0.id == id }), let i = s0.frasi[k].immagini.firstIndex(where: { SchemaVideo.suo($0.parte) }) else { return nil }
        let f = s0.frasi[k], ora = l.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi.first { SchemaVideo.nome + "." + $0.id == f.immagini[i].parte }
        let tutte = passi(f.testo, vuota: true, in: s0)
        if tutte.contains(where: { var a = $0.passo; a.id = ora?.id ?? ""; return a == ora }) { return nil }
        for q in tutte { if let n = mettiPasso(l, id, q) { return n } }
        let vere = s0.frasi.enumerated().sorted { abs($0.offset - k) < abs($1.offset - k) }.flatMap { $0.element.immagini }.filter { !SchemaVideo.suo($0.parte) }
        for v in vere.prefix(3) {
            var s = s0, m = v
            m.evento = "avvicina"; m.argomenti = [:]; m.etichette = []; m.misura = nil; m.insieme = []; m.volta = 1; m.parola = f.immagini[i].parola; m.taglio = "frase"
            for a in s.atti.indices { for j in s.atti[a].frasi.indices where s.atti[a].frasi[j].id == id { if f.immagini.count > 1 { s.atti[a].frasi[j].immagini.remove(at: i) } else { s.atti[a].frasi[j].immagini = [m] } } }
            s.rinumera()
            if case .success(let y) = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true).verificata(s) { var x = l; x.scena = y; return x }
        }
        return nil
    }

    // MARK: rifallo meglio, nei video misti

    /// Le frasi in cui c'e' uno schema: un altro disegno della STESSA frase, mai di un'altra. Torna i punti che restano da fare con le figure vere.
    func rifaiPassi(_ P: [Miglioria.Punto], _ x: inout Miglioria) async throws -> [Miglioria.Punto] {
        // le figure si riconoscono dal posto: se una frase ne prende un'altra i numeri scorrono
        var restano: [(p: Miglioria.Punto, k: Int)] = []
        let posto = Dictionary((x.dopo.scena?.frasi ?? []).flatMap { f in f.immagini.enumerated().map { ($0.element.id, $0.offset) } }, uniquingKeysWith: { a, _ in a })
        // la frase e' cambiata: il passo di prima diceva la frase vecchia
        for f in x.dopo.scena?.frasi ?? [] where f.immagini.contains(where: { SchemaVideo.suo($0.parte) }) && x.prima.scena?.frasi.first(where: { $0.id == f.id })?.testo != f.testo {
            if let n = passoNuovo(x.dopo, f.id) { x.dopo = n } else if !diceAncora(x.dopo, f) { x.annulla(f.id, Compilatore(catalogo.con(x.dopo.creati), controllo: controllo), perche: "con la frase nuova lo schema non si rifa'") }
        }
        for p in P {
            let k = p.immagine.flatMap { posto[$0] } ?? 0
            guard let f = x.dopo.scena?.frasi.first(where: { $0.id == p.frase }), let suo = passo(x.dopo, f), p.che != .prima else { restano.append((p, k)); continue }
            let tutte = passi(f.testo, vuota: true, in: x.dopo.scena), ora = tutte.firstIndex { var a = $0.passo; a.id = suo.id; return a == suo } ?? -1
            if try await !metti(Array(tutte[(ora + 1)...]) + Array(tutte[..<max(0, ora)]), p, al: LettoreSchema.dice(suo), prima: "prima \(p.perche)", &x) {
                if p.che == .chiesto { restano.append((p, k)) } else { x.no.append("figura della frase \(f.id.dropFirst()): in quella frase non trovo un altro disegno, resta quella di prima") }
            }
        }
        return restano.compactMap { p, k in
            guard let f = x.dopo.scena?.frasi.first(where: { $0.id == p.frase }), f.immagini.indices.contains(k) else { return nil }
            var q = p; q.immagine = f.immagini[k].id
            return q
        }
    }
    /// Non si e' trovata un'altra figura vera: se la frase dice un'azione e si muove solo la camera, l'azione.
    func passiNuovi(_ P: [Miglioria.Punto], _ x: inout Miglioria) async throws {
        if daSolo, (x.dopo.immaginiSemplici ?? [:]).isEmpty, x.dopo.creatiUsati.isEmpty { return }
        for p in P where [.chiesto, .semplice, .creato].contains(p.che) {
            guard let f = x.dopo.scena?.frasi.first(where: { $0.id == p.frase }), let m = f.immagini.first, passo(x.dopo, f) == nil, !f.immagini.contains(where: { catalogo.spiega(evento: $0.evento) }) else { continue }
            if try await metti(passi(f.testo, vuota: false, in: x.dopo.scena), p, al: "\(m.dopo): si muove solo la camera", prima: "prima si muoveva solo la camera", &x) { x.no.removeAll { $0.hasPrefix("figura della frase \(f.id.dropFirst()):") } }
        }
    }
    private func passo(_ l: Lavoro, _ f: Scena.Frase) -> SchemaVideo.Passo? {
        f.immagini.lazy.compactMap { i in l.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi.first { SchemaVideo.nome + "." + $0.id == i.parte } }.first
    }
    private func diceAncora(_ l: Lavoro, _ f: Scena.Frase) -> Bool {
        guard let s = passo(l, f) else { return true }
        return Self.passi(f.testo, vuota: true).contains { var a = $0.passo; a.id = s.id; return a == s }
    }
    /// Il primo disegno che va meglio di quello di adesso.
    private func metti(_ Q: [LettoreSchema.Proposta], _ p: Miglioria.Punto, al: String, prima: String, _ x: inout Miglioria) async throws -> Bool {
        guard let f = x.dopo.scena?.frasi.first(where: { $0.id == p.frase }) else { return false }
        for q in Q {
            let d = LettoreSchema.dice(q.passo)
            if p.che != .chiesto, try await !meglioCosi(f.testo, nuova: d, adesso: al) { continue }
            guard let n = mettiPasso(x.dopo, f.id, q) else { continue }
            x.dopo = n
            x.cambi.append(.init(frase: f.id, dice: "figura della frase \(f.id.dropFirst()), \(p.che == .chiesto ? "come hai chiesto" : prima): ora si vede \(d)"))
            return true
        }
        return false
    }
}
