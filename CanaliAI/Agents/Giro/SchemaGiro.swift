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
            if w.count == 2, w[0] == n.testa, !P.contains(where: { Catalogo.nomina($0, w[1]) }) { return n.testo }
        }
        return nil
    }

    /// Serve uno schema? Solo se la domanda non nomina niente del catalogo: una domanda corta a scelta chiusa. Senza risposta buona decide il testo, se c'e': la meta' delle frasi deve dire un'azione che lo schema sa fare.
    func senzaForma(_ domanda: String, frasi: [String] = []) async throws -> Bool {
        if let c = catalogo.scelti(domanda).first {
            // "un virus informatico" porta il nome di una cosa del catalogo ma e' un'altra: lo si chiede solo quando il nome ha accanto un aggettivo che la scheda non conosce
            guard let nome = Self.conAggettivo(domanda, catalogo.costruttori[c]?.parole ?? []), let r = try? await chiedi("Immagini", Self.formaSystem, Self.stessoPrompt(nome, catalogo.costruttori[c]?.dice ?? c), .init(tetto: 6, temperatura: 0)), Self.leggiForma(r) == true else { return false }
        }
        var raw = ""
        do { raw = try await chiedi("Immagini", Self.formaSystem, Self.formaPrompt(domanda), .init(tetto: 6, temperatura: 0)) } catch where !(error is CancellationError) && !Task.isCancelled {}
        let si = Self.leggiForma(raw) ?? (!frasi.isEmpty && frasi.filter { LettoreSchema($0).proposte().contains { $0.passo.azione != .mostra } }.count * 2 >= frasi.count)
        await log("Immagini", si ? "la domanda chiede un procedimento o un'idea senza forma: la spiego con uno schema" : "la domanda parla di una cosa che si puo' vedere")
        return si
    }

    static let schemaSystem = "Scegli il disegno che mostra quello che dice ogni frase. Rispondi solo con righe come: F2 1"
    /// Per ogni frase il passo da disegnare, nil = non nomina niente. Il modello sceglie solo un numero fra quelli che il codice ha letto nella frase.
    func scegliPassi(_ l: Lavoro, _ frasi: [FraseDetta]) async throws -> [LettoreSchema.Proposta?] {
        let tutte = frasi.map { LettoreSchema($0.testo).proposte() }
        var scelte = tutte.map(\.first)
        let dubbie = tutte.indices.filter { tutte[$0].count > 1 }
        guard !dubbie.isEmpty else { return scelte }
        var raw = ""
        do {
            raw = try await chiedi("Immagini", Self.schemaSystem, "Domanda del video: \(l.domanda)\n\n" + dubbie.map { i in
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
    func immaginiSchema(_ l: inout Lavoro) async throws {
        let F = l.frasi ?? [], scelte = try await scegliPassi(l, F)
        guard scelte.contains(where: { $0 != nil }) else { throw ErroreGiro.nonSo("In queste frasi non trovo niente da disegnare: ne' cose con un nome, ne' passaggi.") }
        var passi: [SchemaVideo.Passo] = [], quale: [Int?] = []
        for s in scelte { if let s, passi.count < SchemaVideo.massimo { var p = s.passo; p.id = "p\(passi.count + 1)"; quale.append(passi.count); passi.append(p) } else { quale.append(nil) } }
        let c = SoggettoCreato.schema(passi), suoi = [c.chiave: c], cat = catalogo.con(suoi)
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
                righe.append(.init(testo: "F\(j + 1)", tipo: .frase(testo: f.testo, fatti: f.citate + (n + schede).filter { x in x.valore != nil && (n.contains(x) || (x.da ?? []).contains(where: f.citate.contains)) }.map(\.id).reduce(into: []) { if !$0.contains($1) { $0.append($1) } })))
                func metti(_ p: Int, _ evento: String, _ parola: String, _ prima: String, _ dopo: String) {
                    righe.append(.init(testo: "I", tipo: .immagine(.init(parola: parola, parte: "schema." + passi[p].id, evento: evento, argomenti: [:], prima: String(prima.prefix(80)), dopo: String(dopo.prefix(80)), vista: ["medio", lati[p % 3]]))))
                }
                if let p = quale[j], let s = scelte[j] {
                    let d = LettoreSchema.dice(passi[p])
                    metti(p, passi[p].azione.evento, s.parola, "prima: " + d, d); ultimo = p
                    // una frase lunga: finito il passo la camera si avvicina, invece di restare ferma
                    let w = ControlloScena.taglia(f.testo), qui = w.firstIndex { ControlloScena.norma($0) == ControlloScena.norma(s.parola) } ?? 0
                    if TempiScena.stima([f.testo]) - 1.1 > Compilatore.fermaAlMassimo + 0.6, w.count > qui + 5, let z = ParolaForte.scegli(w[max(qui + 5, w.count * 2 / 3)...].joined(separator: " ")), w.filter({ ControlloScena.norma($0) == ControlloScena.norma(z) }).count == 1 {
                        metti(p, "avvicina", z, d + ", da lontano", d + ", da vicino")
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
}
