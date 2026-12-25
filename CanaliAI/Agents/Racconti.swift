import Foundation

/// L'autore di storie: chiede al modello un copione in JSON, lo controlla e lascia la coreografia alle regole di Storie.
/// Il testo e' SEMPRE del modello: se non arriva, niente video. Le mosse sbagliate invece le sistema Storie.regia.
extension AgentTeam {
    struct Racconto {
        var titolo: String
        var descrizione: String
        var tag: [String]
        var righe: [Storie.Riga]
        var vince: String
        var fatti: [[Int]]? = nil
    }

    /// Copione letto dalla risposta: accetta anche JSON scritto male o frasi numerate.
    static func leggiRacconto(_ testo: String) -> Racconto? {
        let v = ScriptParser.loose(testo)?.value
        var righe: [Storie.Riga] = []
        if case .list(let xs)? = v?.get(["scene", "scenes", "righe", "lines"]) {
            for x in xs {
                let t = x.get(["testo", "text", "frase", "narrazione"])?.string ?? x.string ?? ""
                var m: [Storie.MossaDetta] = []
                if case .list(let ms)? = x.get(["mosse", "colpi", "azioni"]) {
                    m = ms.map { .init(chi: ScriptParser.fold($0.get(["chi"])?.string ?? ""), mossa: ScriptParser.fold($0.get(["mossa", "azione"])?.string ?? ""), esito: ScriptParser.fold($0.get(["esito"])?.string ?? "")) }
                }
                righe.append(.init(testo: ScriptParser.clean(t), modo: x.get(["tipo", "modo"])?.string, mosse: m))
            }
        }
        let bozza = ScriptParser.script(testo, maximum: 9)
        if righe.filter({ !$0.testo.isEmpty }).count < 4 { righe = (bozza?.lines ?? []).map { .init(testo: $0) } }
        righe = righe.filter { (3...30).contains(ScriptParser.spoken($0.testo).count) }
        guard righe.count >= 4 else { return nil }
        let fine = ScriptParser.fold(v?.get(["vince", "vincitore", "finale"])?.string ?? "")
        return Racconto(titolo: v?.get(["titolo", "title", "youtubetitle"])?.string ?? bozza?.title ?? "", descrizione: v?.get(["descrizione", "description"])?.string ?? bozza?.description ?? "",
                        tag: bozza?.tags ?? [], righe: Array(righe.prefix(9)), vince: ["a", "b", "pari"].contains(fine) ? fine : "")
    }

    private static let esempio = #"{"titolo": "Il faro che non si spegne", "descrizione": "Due rivali, un faro e una notte di tempesta. #storia #azione #animazione", "vince": "a", "scene": [{"testo": "Chi salvera' il faro prima dell'alba?", "tipo": "vs"}, {"testo": "NOME_A attacca per primo con un pugno, ma NOME_B lo para.", "tipo": "azione", "mosse": [{"chi": "a", "mossa": "pugno", "esito": "parata"}]}]}"#

    /// Problemi che rendono inutilizzabile un copione. `vietati`: nomi che una storia originale non deve usare.
    static func difetti(_ r: Racconto, _ q: Storie.Richiesta, nomi: (String, String), vietati: [String]) -> [String] {
        var out: [String] = []
        let tutto = ScriptParser.fold(r.righe.map(\.testo).joined(separator: " ") + " " + r.titolo)
        if ScriptParser.repeats(r.righe.map(\.testo), ["Chi salvera' il faro prima dell'alba?", "NOME_A attacca per primo con un pugno, ma NOME_B lo para."]) || tutto.contains("nome_a") || tutto.contains("nome_b") { out.append("esempio ricopiato") }
        if ScriptParser.isTemplateScript(r.righe.map(\.testo)) || ScriptParser.wrongScript(tutto) { out.append("testo non valido") }
        if Set(r.righe.map { ScriptParser.fold($0.testo) }).count < r.righe.count { out.append("frasi ripetute") }
        for n in [nomi.0, nomi.1].prefix(q.genere == .storia ? 1 : 2) where !ScriptParser.content(n).allSatisfy({ p in tutto.contains(p) }) { out.append("manca \(n)") }
        for v in vietati where ScriptParser.content(v).contains(where: { p in ScriptParser.words(tutto).contains(p) }) { out.append("usa il nome \(v)") }
        if q.genere == .confronto, let v = r.righe.first(where: { Storie.verdetto($0.testo) && !Storie.ipotesi($0.testo) && ScriptParser.find(ScriptParser.callToAction, in: $0.testo) == nil }) { out.append("verdetto dato per certo: \(v.testo)") }
        return out
    }

    /// Storia o duello di fantasia con i campioni dell'app (o con i personaggi dell'utente).
    func racconto(_ q: Storie.Richiesta, a: Storie.Campione, b: Storie.Campione, nomi: (String, String), vietati: [String], channel: Channel) async throws -> Racconto {
        await log("Autore", "\(q.genere == .storia ? "scrivo la storia" : "scrivo il duello"): \(nomi.0) e \(nomi.1)")
        // i nomi vietati li ha gia' tolti Storie.ripulita; se ne resta uno, al modello non arriva comunque
        let f = ScriptParser.fold(q.argomento), tema = vietati.contains { f.contains(ScriptParser.fold($0)) } ? "un'avventura d'azione originale" : q.argomento
        let regole = """
        Personaggi, e SOLO questi: a = \(nomi.0) (\(a.aspetto); potere: \(a.elemento)); b = \(nomi.1) (\(b.aspetto); potere: \(b.elemento)).
        Trama tua e originale: niente personaggi, luoghi o trame di film, fumetti, giochi o libri. Niente persone reali. Azione da cartone animato: niente sangue ne' ferite.
        """
        let system = "Sei un autore di cortometraggi animati d'azione. Scrivi frasi da leggere ad alta voce: brevi, visive, con un inizio, uno scontro e un finale. Rispondi solo con un oggetto JSON valido, senza markdown."
        let prompt = """
        Idea: \(tema)
        \(regole)
        Tono: \(channel.tone) · lingua: \(channel.language)

        Scrivi da 6 a 8 scene. "testo" = la frase letta, tra 6 e 18 parole. La prima incuriosisce, la penultima e' il momento decisivo, l'ultima chiude e invita a seguire il canale.
        "tipo": \(DuelScene.Modo.allCases.map(\.rawValue).joined(separator: ", ")).
        "mosse" (solo se tipo e' azione): chi = a o b; mossa = \(DuelScene.Mossa.allCases.map(\.rawValue).joined(separator: ", ")); esito = colpo, parata, schiva.
        "vince": a, b oppure pari.
        Esempio di formato (inventa altro):
        \(Self.esempio)
        """ + memory.lessonsBlock(.copione)
        let semplice = """
        Idea: \(tema)
        \(regole)
        Scrivi una storia di 7 frasi numerate, una per riga, tra 6 e 18 parole, in lingua \(channel.language). Usa i nomi \(nomi.0) e \(nomi.1).
        Prima riga: TITOLO: e un titolo breve. Nella frase 6 uno dei due vince. La 7 chiude e invita a seguire il canale. Nient'altro.
        """
        return try await scelto("Autore", system, prompt, semplice, q) { r in Self.difetti(r, q, nomi: nomi, vietati: vietati) }
    }

    /// Confronto fra personaggi famosi: poteri e regole dai fatti numerati, il finale e' un'ipotesi.
    func confronto(_ q: Storie.Richiesta, fatti: [Grounding.Fact], channel: Channel) async throws -> Racconto {
        let a = q.a ?? "", b = q.b ?? "", tema = "\(a) contro \(b): chi vincerebbe?"
        await log("Autore", "confronto con i fatti: \(tema)")
        let system = "Sei un appassionato che confronta due personaggi in un video. Racconti poteri, limiti e regole con parole tue, senza riassumere le loro storie e senza copiare battute. Rispondi solo con un oggetto JSON valido, senza markdown."
        let regole = """
        Struttura (7 o 8 frasi tra 6 e 20 parole): 1 la domanda; poi un fatto per frase, alternando \(a) e \(b): poteri, armi, limiti; penultima: la tua ipotesi su chi vincerebbe, detta come opinione ("Secondo me…", "potrebbe…"); ultima: chiedi al pubblico cosa ne pensa.
        """
        let prompt = """
        Argomento: \(tema)
        Tono: \(channel.tone) · lingua: \(channel.language)
        \(regole)
        Formato: {"titolo": "...", "descrizione": "2 frasi + 3 hashtag", "scene": [{"testo": "frase [1]"}]}
        """ + Grounding.block(fatti, cite: true) + memory.lessonsBlock(.copione)
        let semplice = "Argomento: \(tema)\nScrivi in lingua \(channel.language) un testo di 7 frasi numerate, una per riga. Prima riga: TITOLO: e il titolo.\n\(regole)" + Grounding.block(fatti, cite: true)
        var cites: [Grounding.Citation] = []
        var r = try await scelto("Autore", system, prompt, semplice, q, prima: { t in
            let c = Grounding.splitCitations(t)
            return (c.text, { cites = c.cites })
        }) { Self.difetti($0, q, nomi: (a, b), vietati: []) }
        // i fatti restano controllati anche qui: numeri e nomi non presenti nelle fonti si correggono o si tolgono
        guard let g = await grounded(r.righe.map(\.testo), cites: cites, facts: fatti, topic: tema, extra: channel.title) else {
            throw AgentError.rejected("Il confronto \"\(tema)\" conteneva troppe cose che non sono nelle fonti. Non ho fatto il video: riprova.")
        }
        r.righe = g.lines.map { .init(testo: $0) }
        r.fatti = g.sources
        if !Grounding.holds(r.titolo, facts: fatti, topic: tema, extra: channel.title) || (Storie.verdetto(r.titolo) && !Storie.ipotesi(r.titolo)) { r.titolo = "" }
        if let d = Grounding.trueText(r.descrizione, facts: fatti, topic: tema, extra: channel.title) { r.descrizione = d } else { r.descrizione = "" }
        r.vince = "pari"
        return r
    }

    private func scelto(_ agente: String, _ system: String, _ prompt: String, _ semplice: String, _ q: Storie.Richiesta,
                        prima: @escaping (String) -> (String, () -> Void) = { ($0, {}) }, difetti: @escaping (Racconto) -> [String]) async throws -> Racconto {
        let facile = Attempt(system: "Scrivi testi per brevi video animati, da leggere ad alta voce. Rispondi solo con le righe richieste, senza JSON e senza commenti.", prompt: semplice)
        var perche = ""
        let r: Racconto? = try await ask(agente, [Attempt(system: system, prompt: prompt), facile, facile]) { t in
            let (testo, tieni) = prima(t)
            guard let r = Self.leggiRacconto(testo) else { perche = "risposta illeggibile"; return nil }
            let d = difetti(r)
            guard d.isEmpty else { perche = d.joined(separator: ", "); return nil }
            tieni()
            return r
        }
        guard let r else { throw AgentError.rejected("Il modello AI non e' riuscito a scrivere \"\(q.argomento)\" (3 tentativi: \(perche)). Non ho fatto il video: niente testi finti. Riprova o cambia parole.") }
        return r
    }
}
