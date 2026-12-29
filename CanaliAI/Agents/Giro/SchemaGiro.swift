import Foundation

// Quando si usa lo schema, e come si passa dalle frasi ai passi. Prima il catalogo, poi per una cosa fisica il Creatore; lo schema solo per un procedimento o un'idea.
extension Giro {
    static let formaSystem = "Rispondi solo con un numero: 1 o 2."
    /// Si chiede del nome di cui parla la domanda, non di "che cosa far vedere": con quella richiesta il 4B prendeva mulino, orologio, motore e bicicletta per procedimenti (provato col modello vero).
    static func formaPrompt(_ domanda: String) -> String {
        let n = LettoreSchema(domanda).nomi, nome = (n.first { $0.prep.isEmpty } ?? n.first)?.testo
        return """
        La domanda di un video e': "\(domanda)"
        \(nome.map { "In questa domanda, \"\($0)\" e'" } ?? "La cosa da spiegare e'"):
        1 = una cosa che si puo' toccare o fotografare: un animale, un oggetto, una macchina, un edificio, una parte del corpo
        2 = una cosa che non si puo' toccare: un'idea, una regola, dei dati, dei soldi, un fatto della storia, un programma
        """
    }
    /// Il primo numero della risposta, se e' uno dei due. Tutto il resto = non lo so.
    static func leggiForma(_ raw: String) -> Bool? { raw.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) }.flatMap { $0 == 2 ? true : $0 == 1 ? false : nil } }

    static func stessoPrompt(_ nome: String, _ dice: String) -> String { "Ho un modello 3D che fa vedere: \(dice).\nLa domanda parla di: \"\(nome)\".\n1 = e' la stessa cosa\n2 = e' un'altra cosa, che ha solo un nome uguale" }
    /// "virus informatico": il nome del soggetto con l'aggettivo che gli sta attaccato, se la scheda non lo conosce.
    static func conAggettivo(_ domanda: String, _ parole: [String]) -> String? {
        let P = parole.flatMap { ScriptParser.words($0) }
        for n in LettoreSchema(domanda).nomi where P.contains(where: { Catalogo.nomina($0, n.testa) }) {
            let w = n.testo.split(separator: " ").map { ScriptParser.fold(String($0)) }
            if w.count == 2, w[0] == n.testa, !w[1].contains("'"), !w[1].contains("’"), !P.contains(where: { Catalogo.nomina($0, w[1]) }) { return n.testo }
        }
        return nil
    }

    /// Serve uno schema? Solo se la domanda non nomina niente del catalogo: una domanda corta a scelta chiusa. Senza risposta buona decide il testo, se c'e': la meta' delle frasi deve dire un'azione che lo schema sa fare.
    func senzaForma(_ domanda: String, frasi: [String] = []) async throws -> Bool {
        if let c = catalogo.scelti(domanda).first {
            // "un virus informatico" porta il nome di una cosa del catalogo ma e' un'altra: lo si chiede solo quando il nome ha accanto un aggettivo che la scheda non conosce
            guard let nome = Self.conAggettivo(domanda, catalogo.costruttori[c]?.parole ?? []), let r = try? await chiedi("Immagini", Self.formaSystem, Self.stessoPrompt(nome, catalogo.costruttori[c]?.dice ?? c), .init(tetto: 6, temperatura: 0)), Self.leggiForma(r) == true else { return false }
        }
        // "Perche' cadde Pompei?" non nomina il vulcano, ma il racconto si': c'e' una cosa da far vedere
        if catalogo.scelti(domanda).isEmpty, let c = protagonisti(frasi).first { await log("Immagini", "il racconto parla di \(catalogo.costruttori[c]?.dice ?? c): si fa vedere, non serve uno schema"); return false }
        var raw = ""
        do { raw = try await chiedi("Immagini", Self.formaSystem, Self.formaPrompt(domanda), .init(tetto: 6, temperatura: 0)) } catch where !(error is CancellationError) && !Task.isCancelled {}
        let si = Self.leggiForma(raw) ?? (!frasi.isEmpty && frasi.filter { LettoreSchema($0).proposte().contains { ![.mostra, .fa].contains($0.passo.azione) } }.count * 2 >= frasi.count)
        await log("Immagini", si ? "la domanda chiede un procedimento o un'idea senza forma: la spiego con uno schema" : "la domanda parla di una cosa che si puo' vedere")
        return si
    }

    /// I soggetti del catalogo che il racconto nomina per nome in almeno due frasi, e che almeno una volta fanno qualcosa che sappiamo mostrare ("il vulcano continua a esplodere").
    /// "Il pane costa 3 euro, poi il pane costa 4" nomina il pane, ma del pane non succede niente: l'inflazione resta uno schema.
    func protagonisti(_ frasi: [String]) -> [String] {
        guard frasi.count >= 2 else { return [] }
        let nomi = frasi.map { LettoreSchema($0).nomi }
        return catalogo.scelti(frasi.joined(separator: " ")).filter { n in
            guard let c = catalogo.costruttori[n], c.soloSeChiesto != true else { return false }
            let P = c.parole.map { ScriptParser.fold($0) }.filter { !Catalogo.vaghe.contains($0) }
            let dove = frasi.indices.filter { i in nomi[i].contains { x in x.prep.isEmpty && P.contains { Catalogo.nomina($0, x.testa) } } }
            return dove.count >= 2 && dove.contains { i in c.parti.values.contains { q in q.eventi.keys.contains { catalogo.spiega(evento: $0) && catalogo.detto($0, in: frasi[i], di: q) } } }
        }
    }

    static let schemaSystem = "Scegli il disegno che mostra quello che dice ogni frase. Rispondi solo con righe come: F2 1"
    /// Per ogni frase il passo da disegnare, nil = non nomina niente. Il modello sceglie solo un numero fra quelli che il codice ha letto nella frase.
    func scegliPassi(_ l: Lavoro, _ frasi: [FraseDetta], fra date: [[LettoreSchema.Proposta]]? = nil) async throws -> [LettoreSchema.Proposta?] {
        // "l'ansia cala": le colonne che scendono dicono piu' di una freccia. Il legame semplice si offre solo dove il disegno puo' sbagliare verso (misurato: il 4B lo preferiva)
        let sicure: Set<SchemaVideo.Azione> = [.collega, .cresce, .cala, .divide, .ordina, .confronta, .decide, .ripete, .aspetta, .riempie, .rompe, .spinge, .colpisce, .attira, .attacca, .stacca, .copre, .allarga, .stringe, .scalda, .raffredda, .vibra, .gira, .svanisce, .nasce]
        let tutte = date ?? frasi.map { f in let P = LettoreSchema(f.testo).proposte(), b = P.filter { ![.fa, .mostra].contains($0.passo.azione) && conForma($0.passo) }, p = b.isEmpty ? P : b      /* prima i disegni di cose, poi le lastre con un nome */; return p.first.map { sicure.contains($0.passo.azione) } == true ? p.filter { $0.passo.azione != .fa } : p }
        var scelte = tutte.map(\.first)
        let dubbie = tutte.indices.filter { tutte[$0].count > 1 }
        guard !dubbie.isEmpty else { return scelte }
        var raw = ""
        do {
            raw = try await chiedi("Immagini", Self.schemaSystem, "Domanda del video: \(l.domanda)\(daVedere)\n\n" + dubbie.map { i in
                "F\(i + 1)) \(frasi[i].testo)\n" + tutte[i].enumerated().map { "   \($0 + 1) = \(LettoreSchema.dice($1.passo))" }.joined(separator: "\n") }.joined(separator: "\n"), MetodoFrasi.immagini)
        } catch where l.tuo == true && !(error is CancellationError) && !Task.isCancelled {}      // il testo e' della persona: vale la lettura del codice
        for r in LettoreFatti.righe(raw) {
            let n = r.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            guard r.uppercased().hasPrefix("F"), n.count == 2, dubbie.contains(n[0] - 1), tutte[n[0] - 1].indices.contains(n[1] - 1) else { continue }
            scelte[n[0] - 1] = tutte[n[0] - 1][n[1] - 1]
        }
        return scelte
    }

    /// Frasi controllate -> scena fatta di schemi, nello stesso formato di sempre.
    func immaginiSchema(_ l: inout Lavoro, scelte date: [LettoreSchema.Proposta?]? = nil) async throws {
        let F = l.frasi ?? [], scelte: [LettoreSchema.Proposta?]
        if let date, date.count == F.count { scelte = date } else { scelte = try await scegliPassi(l, F) }
        guard scelte.contains(where: { $0 != nil }) else { throw ErroreGiro.nonSo("In queste frasi non trovo niente da disegnare: ne' cose con un nome, ne' passaggi.") }
        var passi: [SchemaVideo.Passo] = [], quale: [Int?] = []
        for s in scelte { if let s, passi.count < SchemaVideo.massimo { var p = s.passo; p.id = "p\(passi.count + 1)"; quale.append(passi.count); passi.append(p) } else { quale.append(nil) } }
        var c = SoggettoCreato.schema(passi)
        // rifatto lo schema, gli oggetti gia' trovati per le parole rimaste non si buttano
        c.schema?.oggetti = Self.tieni(l.creati?[SoggettoCreato.chiaveSchema]?.schema?.oggetti, passi)
        let suoi = [c.chiave: c], cat = catalogo.con(suoi)
        let comp = Compilatore(cat, controllo: controllo, comeScritto: l.tuo == true), sog: Compilatore.Soggetti = [("schema", .init(costruttore: c.chiave, parametri: [:]))]
        l.senzaImmagine = quale.indices.filter { quale[$0] == nil }.map { "F\($0 + 1)" }
        let tagli = Self.atti(quale.map { $0 != nil })
        guard !tagli.isEmpty else { throw ErroreGiro.nonRiuscito("Restano solo \(F.count) frasi sicure: sono poche per un video. Prova una domanda piu' ricca.") }

        let lati = ["davanti", "tre_quarti", "fianco"]
        var righe: [RigaCopione] = [], schede = l.schede ?? [], ultimo: Int?, i = 0
        for k in tagli {
            let causa = F[i..<(i + k)].map(\.testo).first { !$0.hasSuffix("?") } ?? F[i].testo
            righe.append(.init(testo: "A", tipo: .atto(.init(causa: String(causa.prefix(160)), soggetti: [(nome: "schema", costruttore: String?.some(c.chiave), parametri: [String: String]())], daCapo: false))))
            for j in i..<(i + k) {
                let f = F[j], n = l.tuo == true ? TestoTuo.numeri(f.testo, da: f.citate.first ?? "", schede: schede) : LettoreFatti.numeri(f.testo, citate: f.citate, schede: schede, domanda: l.domanda)
                schede += n
                righe.append(.init(testo: "F\(j + 1)", tipo: .frase(testo: f.testo, fatti: Self.fatti(f, nuove: n, schede))))
                func metti(_ p: Int, _ evento: String, _ parola: String, _ prima: String, _ dopo: String) {
                    righe.append(.init(testo: "I", tipo: .immagine(.init(parola: parola, parte: "schema." + passi[p].id, evento: evento, argomenti: [:], prima: String(prima.prefix(80)), dopo: String(dopo.prefix(80)), vista: ["medio", lati[p % 3]]))))
                }
                if let p = quale[j], let s = scelte[j] {
                    let d = LettoreSchema.dice(passi[p])
                    metti(p, passi[p].azione.evento, s.parola, "prima: " + d, d); ultimo = p
                    // una frase lunga: finito il passo la camera gira intorno, invece di restare ferma
                    let w = ControlloScena.taglia(f.testo), qui = w.firstIndex { ControlloScena.norma($0) == ControlloScena.norma(s.parola) } ?? 0
                    if TempiScena.stima([f.testo]) - 1.1 > Compilatore.fermaAlMassimo + 0.6, w.count > qui + 5, let z = ParolaForte.scegli(w[max(qui + 5, w.count * 2 / 3)...].joined(separator: " ")), w.filter({ ControlloScena.norma($0) == ControlloScena.norma(z) }).count == 1 {
                        metti(p, "sorvola", z, d + ", da un lato", d + ", dall'altro lato")
                    }
                } else if j == i, let p = ultimo ?? quale.compactMap({ $0 }).first {
                    // la frase non nomina niente ma l'atto comincia qui: si resta sull'ultimo schema, muovendo la camera
                    metti(p, "sorvola", ParolaForte.scegli(f.testo) ?? ControlloScena.taglia(f.testo).last ?? "", "lo schema di prima, da un lato", "lo schema di prima, dall'altro lato")
                }
            }
            i += k
        }
        let e = comp.compila(righe, soggetti: Dictionary(uniqueKeysWithValues: sog.map { ($0.nome, $0.sog) }), .init(id: l.id, seme: l.seme, domanda: l.domanda, risposta: F.last?.testo ?? ""), schede: schede)
        guard let s = e.scena, e.bloccanti.isEmpty else { throw ErroreGiro.nonRiuscito("Non sono riuscito a fare lo schema: " + (e.bloccanti.first?.errore.messaggio ?? "scena vuota") + ".") }
        l.creati = suoi; l.creatiVisti = nil
        l.immaginiSemplici = Giro(catalogo: cat, controllo: controllo, chiedi: chiedi).immaginiSemplici(s, senza: l.senzaImmagine ?? [])
        l.schede = schede; l.scena = s; l.citate = e.citate
        l.dubbi = Dictionary(uniqueKeysWithValues: F.enumerated().compactMap { k, f in f.dubbio.map { ("F\(k + 1)", $0) } })
        l.note += e.note
        await log("Immagini", "schema: " + passi.map { "\($0.id) \(LettoreSchema.dice($0))" }.joined(separator: "; "))
    }

    static func tieni(_ O: [OggettoCreato]?, _ passi: [SchemaVideo.Passo]) -> [OggettoCreato]? {
        let n = Set(passi.flatMap(\.nomi)), r = (O ?? []).filter { n.contains($0.nome) }
        return r.isEmpty ? nil : r
    }

    // MARK: rifallo meglio

    /// In uno schema il disegno viene dalle parole della frase: una figura debole si cambia con un altro disegno della STESSA frase, mai con quello di un'altra. Le altre frasi restano com'erano.
    func rifaiSchemi(_ P: [Miglioria.Punto], _ x: inout Miglioria) async throws {
        guard let s = x.dopo.scena, let v = x.prima.scena, let passi = x.dopo.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi, var F = x.dopo.frasi, F.count == s.frasi.count, v.frasi.count == s.frasi.count else { return }
        var scelte: [LettoreSchema.Proposta?] = [], toccate: Set<Int> = [], cambi: [Miglioria.Cambio] = []
        for (i, f) in s.frasi.enumerated() {
            F[i].testo = f.testo
            let mio = f.immagini.lazy.compactMap { m in passi.first { "schema." + $0.id == m.parte && $0.azione.evento == m.evento }.map { LettoreSchema.Proposta(passo: $0, parola: m.parola, punti: 0, dove: 0) } }.first
            guard f.testo == v.frasi[i].testo else { scelte.append(LettoreSchema(f.testo).proposte().first); toccate.insert(i); continue }
            scelte.append(mio)
            guard let p = P.first(where: { $0.frase == f.id && $0.immagine != nil && $0.che != .uguali }) else { continue }
            let tutte = LettoreSchema(f.testo).proposte(), ora = tutte.firstIndex { q in var a = q.passo; a.id = mio?.passo.id ?? ""; return a == mio?.passo } ?? -1
            // da quella di adesso in avanti, in tondo: chiedendolo ancora ne arriva un'altra
            let altre = (tutte[(ora + 1)...] + tutte[..<max(0, ora)]).filter { $0.passo.azione != .mostra }
            var trovata: LettoreSchema.Proposta?
            for q in altre {
                if p.che == .chiesto { trovata = q; break }
                if try await meglioCosi(f.testo, nuova: LettoreSchema.dice(q.passo), adesso: mio.map { LettoreSchema.dice($0.passo) } ?? "niente") { trovata = q; break }
            }
            guard let q = trovata else { x.no.append("figura della frase \(i + 1): in quella frase non trovo un altro disegno, resta quella di prima"); continue }
            scelte[i] = q; toccate.insert(i)
            cambi.append(.init(frase: f.id, dice: "figura della frase \(i + 1), \(p.che == .chiesto ? "come hai chiesto" : "prima \(p.perche)"): ora si vede \(LettoreSchema.dice(q.passo))"))
        }
        guard !toccate.isEmpty else { return }
        var y = x.dopo; y.frasi = F; y.scena = nil
        do { try await immaginiSchema(&y, scelte: scelte) } catch is CancellationError { throw CancellationError() } catch {}
        guard var n = y.scena, n.frasi.map(\.testo) == s.frasi.map(\.testo), let nuovi = y.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi else { x.annullaTutto("con quelle modifiche lo schema non si rifa'"); return }
        let cat = catalogo.con(y.creati), comp = Compilatore(cat, controllo: controllo, comeScritto: x.prima.tuo == true)
        // le frasi non toccate tengono le loro figure, ritocchi compresi
        if nuovi.count == passi.count, zip(n.frasi, s.frasi).allSatisfy({ $0.immagini.count == $1.immagini.count }), n.atti.map(\.frasi.count) == s.atti.map(\.frasi.count) {
            var z = n
            for a in z.atti.indices { for k in z.atti[a].frasi.indices { let id = z.atti[a].frasi[k].id; if let i = s.frasi.firstIndex(where: { $0.id == id }), !toccate.contains(i) { z.atti[a].frasi[k] = s.frasi[i] } } }
            if let b = try? comp.verificata(z).get() { n = b }
        }
        y.scena = n; y.dubbi = x.dopo.dubbi; y.citate = x.dopo.citate
        x.dopo = y; x.cambi += cambi
    }
}
