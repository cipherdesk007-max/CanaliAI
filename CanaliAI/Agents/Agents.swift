import Foundation

/// Riga di log mostrata nella schermata Agenti.
struct AgentLog: Identifiable, Hashable {
    let id = UUID()
    let date = Date()
    let agent: String
    let message: String
}

/// Perche' un video non si puo' fare: testo pronto da mostrare all'utente.
enum AgentError: LocalizedError {
    case noModel
    case engine(String)
    case rejected(String)
    var errorDescription: String? {
        switch self {
        case .noModel:
            "Nessun modello AI attivo, quindi non posso scrivere il video. Scarica o importa il modello in Impostazioni > Intelligenza artificiale (il motore si sceglie in Impostazioni > Avanzate) e riprova."
        case .engine(let why): "Il modello AI non e' partito, il video non e' stato fatto. Motivo: \(why)"
        case .rejected(let why): why
        }
    }
}

/// La squadra di agenti. Ognuno ha un ruolo, istruzioni fisse (RuleBook), un esempio di risposta
/// (i modelli piccoli seguono molto meglio un esempio concreto che una descrizione).
/// Il testo del video lo scrive SOLO il modello: una risposta scritta male si recupera (ScriptParser), poi si
/// richiede in un formato piu' semplice; se non basta la catena si ferma con un errore chiaro (AgentError).
/// Mai un video con frasi gia' pronte. Scene e colori invece hanno sempre un ripiego deterministico.
///
///   Analista -> Stratega -> Sceneggiatore <-> Critico -> Regista -> QA -> Editore
struct AgentTeam {
    let engine: (any LLMEngine)?
    let log: @Sendable (String, String) async -> Void
    /// Registra (agente, istruzioni, domanda): servono per l'addestramento LoRA sul Mac.
    var record: (@Sendable (String, PromptRecord) async -> Void)? = nil
    /// Memoria del canale: lezioni imparate e il video migliore da prendere come modello.
    var memory = AgentMemory()
    /// false = scene e testi a schermo li sceglie il codice (l'app); il modello serve solo se ci sono lezioni di regia da seguire.
    var registaAI = true

    struct AgentMemory {
        var lessons: [String] = []
        /// JSON del copione del video piu' visto del canale (stesso formato della risposta richiesta).
        var bestScript: String? = nil
        var bestDirection: String? = nil
        var bestViews: Int = 0
        /// Fatti trovati dal Ricercatore sul web per l'argomento di questo video.
        var research: String = ""
        /// Tutte le frasi delle fonti (Grounding.library) e quelle numerate scelte per questo video.
        var library: [Grounding.Fact] = []
        var facts: [Grounding.Fact] = []
        /// Testo di una pagina indicata dall'utente: vale come fonte insieme ai fatti.
        var extraResearch: String = ""
        /// Le richieste dell'utente per questo video (Indicazioni.perIlModello).
        var indicazioni: String = ""
        /// Tipo di gancio per questo video (nil = nessuna regola in piu', come nei dati di addestramento).
        var hook: HookType? = nil
        /// Forme d'apertura degli ultimi video (dal piu' nuovo) e seme: servono a non fare video tutti uguali.
        var recentHeroes: [HeroShape] = []
        var seed: Int = 0
        /// I video piu' visti dell'ultimo mese nella nicchia (YouTube): ispirazione per lo Stratega, mai da copiare.
        var trending: [String] = []
        var trendingBlock: String {
            trending.isEmpty ? "" : "\nSu YouTube nell'ultimo mese, in questa nicchia, vanno forte questi video (prendi ispirazione dal tipo di curiosita', NON copiarli): " + trending.prefix(8).joined(separator: "; ")
        }

        /// Quelle scelte per questo argomento, per ruolo (Curatore.scegli). Senza scelta decide il curatore dal solo testo.
        var scelte: [RuoloLezione: [String]]? = nil
        func lessonsBlock(_ r: RuoloLezione) -> String {
            let l = scelte?[r] ?? Curatore.scegli(lessons, nil, ruolo: r)
            return l.isEmpty ? "" : "\nLEZIONI IMPARATE SU QUESTO CANALE (rispettale sempre):\n" + l.map { "- \($0)" }.joined(separator: "\n")
        }
    }

    /// Un tentativo: il primo di ogni agente usa le stesse parole dell'addestramento, i successivi sono piu' semplici.
    struct Attempt {
        var system: String
        var prompt: String
    }

    /// Prova i tentativi finche' `parse` accetta una risposta. nil = il modello ha risposto ma mai in modo utilizzabile.
    /// Lancia solo se il motore non c'e' o non parte: ritentare non servirebbe. `tetto`: token al massimo per questo ruolo.
    func ask<R>(_ agent: String, _ attempts: [Attempt], tetto: Int = 1000, parse: (String) -> R?) async throws -> R? {
        guard let first = attempts.first else { return nil }
        await record?(agent, PromptRecord(system: first.system, prompt: first.prompt))
        guard let engine else { throw AgentError.noModel }
        var answered = false
        for (i, a) in attempts.enumerated() {
            try Task.checkCancellation()
            do {
                let text = try await chiedi(engine, a.system, a.prompt, tetto: tetto)
                answered = true
                if let r = parse(text) {
                    if i > 0 { await log(agent, "risposta buona al tentativo \(i + 1)") }
                    return r
                }
                // la risposta scartata resta nel registro: serve per capire perche'
                let shown = text.replacingOccurrences(of: "\n", with: " ").prefix(500)
                await log(agent, "tentativo \(i + 1) di \(attempts.count) scartato (\(text.count) caratteri): \(shown)")
            } catch let e as LLMError {
                if case .unavailable(let why) = e { throw AgentError.engine(why) }
                await log(agent, "tentativo \(i + 1) non riuscito: \(e.localizedDescription)")
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                await log(agent, "tentativo \(i + 1) non riuscito: \(error.localizedDescription)")
                if i == attempts.count - 1 && !answered { throw AgentError.engine(error.localizedDescription) }
            }
        }
        return nil
    }

    /// Ogni domanda di un lavoro lungo passa di qui: tetto del ruolo e ritmo regolare.
    func chiedi(_ engine: any LLMEngine, _ system: String, _ prompt: String, tetto: Int) async throws -> String {
        try await PassoAI.$lungo.withValue(true) {
            try await PassoAI.$tetto.withValue(tetto) { try await engine.complete(system: system, prompt: prompt) }
        }
    }

    /// Per gli agenti che non scrivono il testo del video: se non rispondono si va avanti senza (nil).
    private func askOptional<R>(_ agent: String, system: String, prompt: String, tries: Int = 2, tetto: Int = 300, parse: (String) -> R?) async -> R? {
        var list = [Attempt(system: system, prompt: prompt)]
        if tries > 1 {
            list.append(Attempt(system: system, prompt: prompt + "\n\nRispondi SOLO con il JSON completo, come nell'esempio, senza testo prima o dopo."))
        }
        do { return try await ask(agent, list, tetto: tetto, parse: parse) } catch {
            await log(agent, error.localizedDescription)
            return nil
        }
    }

    private static func plainSystem(_ channel: Channel) -> String {
        "Sei uno sceneggiatore. Scrivi testi da leggere ad alta voce, frasi brevi e fatti veri. Lingua: \(channel.language). "
            + "Rispondi solo con le righe richieste, senza JSON e senza commenti."
    }

    private static let jsonOnly = "Rispondi solo con un oggetto JSON valido, senza markdown e senza testo prima o dopo."

    // 0. ANALISTA: legge il canale YouTube appena collegato e ne ricava le regole
    struct Profile: Decodable {
        let niche: String
        let tone: String
        let language: String?
        let palette: String?
        let format: String?
    }
    func analyst(title: String, description: String, recentTitles: [String]) async -> Profile? {
        await log("Analista", "studio il canale \(title)")
        let system = "Sei un analista di canali YouTube. Capisci di cosa parla un canale e come comunica. " + Self.jsonOnly
        let prompt = """
        Nome del canale: \(title)
        Descrizione: \(description.prefix(800))
        Ultimi titoli: \(recentTitles.prefix(20).joined(separator: " | "))

        Ricava:
        - niche: l'argomento del canale in poche parole, specifico (es. "astronomia per curiosi", non "video")
        - tone: come parla (es. "ironico e veloce", "calmo e autorevole")
        - language: codice lingua dei titoli (it-IT, en-US, es-ES, fr-FR, de-DE, pt-BR)
        - palette: una tra neon, sunset, royal, forest, adatta al tema
        - format: "vertical" se sembrano Shorts, altrimenti "horizontal"
        Se il canale e' vuoto, deduci tutto dal nome.

        Esempio di risposta:
        {"niche": "misteri della storia antica", "tone": "narrativo e coinvolgente", "language": "it-IT", "palette": "sunset", "format": "vertical"}
        """
        return await askOptional("Analista", system: system, prompt: prompt) { ScriptParser.decode(Profile.self, $0) }
    }

    // 1. STRATEGA: argomenti nuovi e specifici, mai ripetuti. [] = nessuna idea (il motivo e' nel registro)
    func strategist(channel: Channel, history: [String], count: Int, performance: [(String, Int)] = [], long: Bool = false) async -> [String] {
        do { return try await ideas(channel: channel, history: history, count: count, performance: performance, long: long) } catch {
            await log("Stratega", error.localizedDescription)
            return []
        }
    }

    /// Gli esempi dei prompt: se il modello li ricopia su un canale che parla d'altro, si scartano.
    private static let topicExamples = ["Perche' su Venere un giorno dura piu' di un anno", "La stella che si e' spenta prima che la vedessimo",
                                        "Come fa ChatGPT a scrivere: spiegato da zero", "Perche' l'AI a volte inventa le cose"]

    /// Come `strategist`, ma dice perche' non ci sono idee.
    func ideas(channel: Channel, history: [String], count: Int, performance: [(String, Int)] = [], long: Bool = false) async throws -> [String] {
        await log("Stratega", "cerco \(count) idee \(long ? "per un video lungo" : "per uno Short") per \(channel.title)")
        let system = "Sei lo stratega editoriale di un canale YouTube di video brevi. Trovi argomenti che fanno fermare lo scorrimento. " + Self.jsonOnly + "\n" + RuleBook.writerRules
        let prompt = """
        Canale: \(channel.title)
        Nicchia: \(channel.niche)
        Tono: \(channel.tone)
        Lingua delle risposte: \(channel.language)\(channel.brief.map { "\nCosa vuole il proprietario del canale: \($0)" } ?? "")
        Argomenti gia' fatti (NON ripeterli e non fare varianti troppo simili): \(history.suffix(60).joined(separator: "; "))
        \(Self.performanceNote(performance))\(memory.trendingBlock)\(memory.lessonsBlock(.strategia))

        Proponi \(count) argomenti nuovi. Ogni argomento deve essere:
        - specifico (un fatto, un caso, una domanda precisa), non generico
        - spiegabile in 30-45 secondi
        - vero e verificabile
        Esempio di risposta per un canale di astronomia:
        {"topics": ["Perche' su Venere un giorno dura piu' di un anno", "La stella che si e' spenta prima che la vedessimo"]}
        """
        let longPrompt = """
        Canale: \(channel.title)
        Nicchia: \(channel.niche)
        Tono: \(channel.tone)
        Lingua delle risposte: \(channel.language)
        Argomenti gia' fatti (NON ripeterli e non fare varianti troppo simili): \(history.suffix(60).joined(separator: "; "))
        \(Self.performanceNote(performance))\(memory.trendingBlock)\(memory.lessonsBlock(.strategia))

        Proponi \(count) argomenti nuovi per un VIDEO LUNGO (4-6 minuti) che spiega bene, a capitoli, a chi parte da zero. Ogni argomento deve essere:
        - una domanda o un tema che la gente si chiede davvero ("come funziona…", "perche'…", "cosa succede se…")
        - abbastanza ricco per 4-6 capitoli, ma su un solo tema
        - vero e verificabile, senza notizie del momento che potresti non conoscere
        Esempio di risposta per un canale sull'intelligenza artificiale:
        {"topics": ["Come fa ChatGPT a scrivere: spiegato da zero", "Perche' l'AI a volte inventa le cose"]}
        """
        let about = channel.niche + " " + (channel.brief ?? "")
        func usable(_ text: String) -> [String]? {
            let fresh = ScriptParser.topics(text).filter { t in
                !history.contains { ScriptParser.similar($0, t) }
                    && !(Self.topicExamples.contains { ScriptParser.similar($0, t) } && !ScriptParser.overlap(t, about))
            }
            return fresh.isEmpty ? nil : Array(fresh.prefix(count))
        }
        let plain = """
        Canale: \(channel.title)
        Nicchia: \(channel.niche)\(channel.brief.map { "\nCosa vuole il proprietario: \($0)" } ?? "")
        Gia' fatti, da non ripetere: \(history.suffix(20).joined(separator: "; "))

        Scrivi \(max(3, count)) argomenti nuovi per \(long ? "video lunghi" : "video brevi") di questo canale. Uno per riga, numerati, tra 5 e 12 parole, precisi e veri.
        Scrivi solo le righe numerate.
        """
        let main = Attempt(system: long ? system.replacingOccurrences(of: "di video brevi", with: "") : system, prompt: long ? longPrompt : prompt)
        let simple = Attempt(system: Self.plainSystem(channel), prompt: plain)
        if let r = try await ask(long ? "Stratega lungo" : "Stratega", [main, simple, simple], tetto: 150 + 40 * count, parse: usable) { return r }
        throw AgentError.rejected("Lo Stratega non ha trovato un argomento nuovo per \(channel.title). Scrivi tu l'argomento, oppure descrivi meglio la nicchia del canale.")
    }

    /// Cosa ha funzionato sul canale: i video piu' visti guidano le idee nuove (stesso tipo di curiosita', non stesso argomento).
    static func performanceNote(_ perf: [(String, Int)]) -> String {
        guard perf.count >= 3 else { return "" }
        let sorted = perf.sorted { $0.1 > $1.1 }
        let top = sorted.prefix(5).map { "\($0.0) (\($0.1) visualizzazioni)" }.joined(separator: "; ")
        let low = sorted.suffix(3).map { "\($0.0) (\($0.1))" }.joined(separator: "; ")
        return "I video che sono andati MEGLIO su questo canale: \(top). Proponi argomenti con lo stesso tipo di fascino.\nQuelli andati PEGGIO (evita quel genere): \(low)."
    }

    // 2. SCENEGGIATORE: narrazione per scena + metadati YouTube
    struct Script: Decodable {
        let youtubeTitle: String
        let description: String
        let tags: [String]
        let lines: [String]
        /// Per ogni frase i numeri dei fatti usati (nil = scritto senza fonti).
        var sources: [[Int]]? = nil
    }
    /// Lancia AgentError se il modello non scrive un copione vero: il video non si fa.
    func screenwriter(topic: String, channel: Channel, feedback: String? = nil) async throws -> Script {
        await log("Sceneggiatore", feedback == nil ? "scrivo il copione: \(topic)" : "riscrivo il copione con i consigli del Critico")
        let system = "Sei uno sceneggiatore di YouTube Shorts di successo. Scrivi testi da leggere ad alta voce: ritmo, frasi corte, nessuna parola inutile. " + Self.jsonOnly + "\n" + RuleBook.writerRules
        var prompt = """
        Argomento: \(topic)
        Canale: \(channel.title) · nicchia: \(channel.niche) · tono: \(channel.tone) · lingua: \(channel.language)\(channel.brief.map { "\nCosa vuole il proprietario del canale: \($0)" } ?? "")

        Struttura (5-7 frasi, una per scena, 25-45 secondi in tutto):
        1. gancio: una domanda o un fatto sorprendente, max 12 parole
        2-5. sviluppo: un'informazione concreta per frase, con numeri o esempi quando possibile
        ultima: chiusura con un invito a iscriversi legato all'argomento
        Titolo YouTube: max 70 caratteri, chiaro e incuriosente, vero (niente clickbait falso).
        Descrizione: 2-3 frasi + 3 hashtag pertinenti. Tag: 5-8 parole chiave.

        Esempio di risposta:
        {"youtubeTitle": "Su Venere un giorno dura piu' di un anno", "description": "Venere ruota cosi' lentamente che... #spazio #venere #scienza", "tags": ["venere", "pianeti", "spazio"], "lines": ["Su Venere un giorno dura piu' di un anno. Sembra impossibile?", "Venere impiega 243 giorni terrestri per ruotare su se stessa.", "Ma ne bastano 225 per girare intorno al Sole.", "E ruota al contrario: li' il Sole sorge a ovest.", "Segui il canale per altri segreti del sistema solare."]}
        """
        if let best = memory.bestScript {
            prompt += "\n\nIl video piu' visto di questo canale (\(memory.bestViews) visualizzazioni) aveva questo copione: imitane ritmo e stile, NON l'argomento:\n\(best)"
        }
        prompt += RuleBook.hookRules(memory.hook, long: false) + writingFacts(memory.facts) + memory.lessonsBlock(.copione)
        if let feedback { prompt += "\n\nConsigli del Critico da applicare: \(feedback)" }
        let plain = """
        Argomento: \(topic)
        Canale: \(channel.title) · nicchia: \(channel.niche) · tono: \(channel.tone)

        Scrivi il testo di un video di 35 secondi su questo argomento: 6 frasi numerate, una per riga, tra 8 e 16 parole l'una.
        La frase 1 incuriosisce. Le frasi da 2 a 5 dicono ognuna un fatto diverso e concreto. La frase 6 conclude e invita a seguire il canale.
        Prima riga: TITOLO: e un titolo breve. Poi le frasi da 1. a 6. Nient'altro.
        """ + writingFacts(memory.facts)
        let simple = Attempt(system: Self.plainSystem(channel), prompt: plain)
        // si tiene la risposta con meno difetti; una con difetti leggeri vale solo se non arriva di meglio
        var best: (script: ScriptParser.Draft, problems: [String])?
        var bestCites: [Grounding.Citation] = [], missing: String?
        let facts = memory.facts, extra = [channel.title, channel.niche, memory.extraResearch].joined(separator: " ")
        let imitated = memory.bestScript.flatMap { ScriptParser.script($0)?.lines } ?? []
        var offTopic = false, copied = false
        var daRitoccare: [String] = []
        var perfect: Bool?
        do {
            perfect = try await ask("Sceneggiatore", [Attempt(system: system, prompt: prompt), simple, simple], tetto: 700) { text in
                if let m = Grounding.declined(text) { missing = m; return best == nil ? false : nil }
                let c = Grounding.splitCitations(text)
                let draft = ScriptParser.script(c.text)
                // l'esempio del prompt (o il video migliore del canale) ricopiato al posto dell'argomento
                if let d = draft, ScriptParser.copiesExample(d.lines, title: d.title, topic: topic) || ScriptParser.repeats(d.lines, imitated) { copied = true; return nil }
                guard var r = ScriptParser.accept(draft, topic: topic) else { return nil }
                // un copione che parla d'altro non e' "il meno peggio": non si usa mai
                if r.problems.contains(RuleBook.offTopic) { offTopic = true; return nil }
                // ogni frase con numeri o nomi inventati conta come un difetto: si preferisce il tentativo piu' vero
                let forma = r.problems
                var sicure = r.script.lines   // quelle che restano anche se nessuna correzione riesce
                if !facts.isEmpty {
                    let a = Grounding.audit(r.script.lines, cites: c.cites, facts: facts, topic: topic, extra: extra)
                    r.problems += Array(repeating: "frase non nei fatti", count: a.filter(\.isFalse).count)
                    sicure = a.filter { !$0.isFalse && !Fiducia.copiata($0.line, fatti: facts) }.map(\.line)
                }
                // poche cose da sistemare in un copione buono: si riscrivono solo quelle frasi (ritocca e grounded), non tutto da capo.
                // Vale solo se il gancio e' vero e se il testo regge anche senza le frasi da correggere: la correzione puo' non riuscire
                if sicure.first == r.script.lines.first, r.script.lines.count - sicure.count <= 2, sicure.count >= 4,
                   RuleBook.hookProblems(lines: sicure, title: r.script.title, topic: topic).allSatisfy(RuleBook.siRitocca), forma.allSatisfy(RuleBook.siRitocca) {
                    best = r; bestCites = c.cites; daRitoccare = forma     // proprio questo, anche se quello di prima aveva gli stessi difetti
                    return true
                }
                if best.map({ r.problems.count < $0.problems.count }) ?? true { best = r; bestCites = c.cites }
                return r.problems.isEmpty ? true : nil
            }
        } catch {
            // il motore si e' fermato dopo aver gia' dato una bozza buona: si usa quella
            if best == nil || error is CancellationError || Task.isCancelled { throw error }
            await log("Sceneggiatore", "il motore si e' fermato (\(error.localizedDescription)): uso la bozza gia' scritta")
        }
        if best == nil, let missing { throw AgentError.rejected("Le fonti che ho trovato non bastano per \"\(topic)\": \(missing). Non invento: prova un argomento piu' preciso o cambia parole.") }
        guard let best else {
            throw AgentError.rejected("Il modello AI non e' riuscito a scrivere un copione valido su \"\(topic)\" (3 tentativi\(copied ? ": ricopiava un esempio" : offTopic ? ": il testo parlava d'altro" : "")). Non ho fatto il video: niente frasi gia' pronte. Riprova, oppure scrivi un argomento piu' preciso.")
        }
        if perfect == nil { await log("Sceneggiatore", "copione accettato con difetti: \(best.problems.joined(separator: ", "))") }
        var d = best.script, sources: [[Int]]?
        if !facts.isEmpty {
            guard let g = await grounded(d.lines, cites: bestCites, facts: facts, topic: topic, extra: extra) else {
                throw AgentError.rejected("Il copione su \"\(topic)\" conteneva troppe cose che non sono nelle fonti. Non ho fatto il video. Riprova, oppure scrivi un argomento piu' preciso.")
            }
            d.lines = g.lines
            sources = g.sources
            // titolo e descrizione si leggono su YouTube: anche loro solo cose vere
            let library = memory.library.isEmpty ? facts : memory.library
            if !Grounding.holds(d.title, facts: library, topic: topic, extra: extra) { d.title = ScriptParser.youtubeTitle("", lines: d.lines, topic: topic) }
            d.description = Grounding.trueText(d.description, facts: library, topic: topic, extra: extra) ?? d.lines.prefix(2).joined(separator: " ")
        }
        d.title = Grounding.accents(d.title)
        d.description = Grounding.accents(d.description)
        let script = Script(youtubeTitle: d.title, description: d.description, tags: d.tags, lines: d.lines, sources: sources)
        guard !daRitoccare.isEmpty else { return script }
        return await ritocca(script, consiglio: "Sistema la frase 1: " + daRitoccare.joined(separator: ", ") + ". Massimo 12 parole.", topic: topic, channel: channel)
    }

    // 2b. CRITICO: giudica il copione; sotto 7/10 lo rimanda allo Sceneggiatore (una volta)
    struct Review: Decodable { let score: Int; let feedback: String }
    func critic(script: Script, topic: String, channel: Channel) async -> Review? {
        let system = "Sei un critico severo di YouTube Shorts. Valuti gancio, chiarezza, originalita', correttezza e ritmo. " + Self.jsonOnly
        let problems = RuleBook.hookProblems(lines: script.lines, title: script.youtubeTitle, topic: topic)
        let hookNote = (memory.hook.map { "Il gancio doveva essere di tipo \($0.rawValue), massimo 12 parole, e mantenere il titolo.\n" } ?? "")
            + (problems.isEmpty ? "" : "Difetti gia' trovati: \(problems.joined(separator: "; ")).\n")
        let prompt = """
        Canale: \(channel.title) (\(channel.niche)). Argomento: \(topic)
        Titolo: \(script.youtubeTitle)
        Copione:
        \(script.lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))

        \(hookNote)Criteri: 1) il gancio ferma lo scorrimento nei primi 2 secondi? 2) ogni frase aggiunge un fatto concreto?
        3) i fatti sono corretti? 4) frasi brevi e facili da dire? 5) chiusura chiara?\(fattiUsati(script, topic: topic))\(memory.lessonsBlock(.copione))
        Dai un voto da 1 a 10 e, se e' sotto 8, scrivi in una frase cosa cambiare.
        Esempio: {"score": 6, "feedback": "Il gancio e' debole: apri con il numero dei 243 giorni."}
        """
        let r: Review? = await askOptional("Critico", system: system, prompt: prompt) { text in
            guard let v = ScriptParser.loose(text)?.value, let raw = v.get(["score", "voto", "punteggio"])?.string,
                  let n = Int(raw.prefix(while: { $0.isNumber })), (0...10).contains(n) else { return nil }
            return Review(score: n, feedback: v.get(["feedback", "consiglio", "commento"])?.string ?? "")
        }
        if let r { await log("Critico", "voto \(r.score)/10\(r.score < 8 ? ": \(r.feedback)" : "")") }
        return r
    }

    /// Solo i fatti che il copione usa (e quelli piu' vicini alle frasi senza fonte): per giudicarlo non serve rileggerli tutti.
    private func fattiUsati(_ script: Script, topic: String) -> String {
        guard !memory.facts.isEmpty, let fonti = script.sources else { return memory.research }
        var usati = Set<Int>()
        for (i, l) in script.lines.enumerated() {
            let ids = (i < fonti.count ? fonti[i] : []).filter { memory.facts.indices.contains($0 - 1) }
            if !ids.isEmpty { usati.formUnion(ids.map { $0 - 1 }) }
            else if let f = Grounding.closest(l, ids: [], facts: memory.facts), let k = memory.facts.firstIndex(where: { $0.text == f.text }) { usati.insert(k) }
        }
        return Grounding.block(usati.sorted().map { memory.facts[$0] }, cite: false) + memory.extraResearch
    }

    /// Riscrive solo le frasi indicate dal consiglio, non tutto il copione. Ogni frase nuova passa gli stessi controlli; quella che non li passa
    /// resta com'era. Se non cambia niente di buono torna il copione di prima.
    func ritocca(_ script: Script, consiglio: String, topic: String, channel: Channel) async -> Script {
        guard let engine, !consiglio.trimmingCharacters(in: .whitespaces).isEmpty else { return script }
        await log("Sceneggiatore", "ritocco solo le frasi indicate: \(consiglio.prefix(160))")
        let facts = memory.facts, extra = [channel.title, channel.niche, memory.extraResearch].joined(separator: " ")
        let system = "Migliori un copione gia' scritto cambiando solo le frasi che servono. Rispondi solo con le righe richieste, senza commenti. Lingua: \(channel.language)."
        let prompt = """
        Argomento: \(topic)
        Titolo: \(script.youtubeTitle)
        Copione:
        \(script.lines.enumerated().map { "\($0.offset + 1)| \($0.element)" }.joined(separator: "\n"))

        Consiglio: \(consiglio)\(writingFacts(facts))\(memory.lessonsBlock(.copione))

        Riscrivi solo le frasi da cambiare, al massimo 3, una per riga, con il loro numero: N| frase nuova. La frase 1 ha al massimo 12 parole, le altre 20.
        """
        guard let raw = try? await chiedi(engine, system, prompt, tetto: 200) else { return script }
        var lines = script.lines, sources = script.sources, cambiate = 0
        for riga in ScriptParser.stripNoise(raw).split(whereSeparator: \.isNewline) where cambiate < 3 {
            guard let m = riga.range(of: #"^\s*\d+\s*[|.):]\s*"#, options: .regularExpression), let n = Int(riga[m].filter(\.isNumber)), lines.indices.contains(n - 1) else { continue }
            let c = Grounding.splitCitations(String(riga[m.upperBound...]))
            guard var nuova = ScriptParser.tidy([c.text], truncated: false, maximum: 1, minimum: 0).first, !ScriptParser.isExample(nuova) else { continue }
            var prova = lines
            if n == 1 { nuova = RuleBook.stripFillers(nuova) }
            prova[n - 1] = nuova
            var ids: [Int] = []
            if !facts.isEmpty {
                let a = Grounding.audit([nuova], cites: c.cites, facts: facts, topic: topic, extra: extra)[0]
                if a.isFalse || Fiducia.copiata(nuova, fatti: facts) { continue }
                ids = a.ids
                prova = Fiducia.attribuisci(prova, fatti: facts, tema: topic, extra: extra)
            }
            // non deve ripetere un'altra frase, e il copione non deve avere piu' difetti di prima
            if lines.enumerated().contains(where: { $0.offset != n - 1 && ScriptParser.similar($0.element, nuova) }) { continue }
            func difetti(_ l: [String]) -> Int { RuleBook.hookProblems(lines: l, title: script.youtubeTitle, topic: topic).count }
            if prova.count != lines.count || difetti(prova) > difetti(lines) { continue }
            lines = prova
            lines[n - 1] = Grounding.accents(lines[n - 1])
            if sources?.indices.contains(n - 1) == true { sources?[n - 1] = ids }
            cambiate += 1
        }
        await log("Sceneggiatore", cambiate == 0 ? "nessun ritocco migliore: resta il copione di prima" : "frasi ritoccate: \(cambiate)")
        return Script(youtubeTitle: script.youtubeTitle, description: script.description, tags: script.tags, lines: lines, sources: sources)
    }

    // 3. REGISTA: trasforma le frasi in scene 3D seguendo le regole di cinematic-3d-video
    struct DirectedShot { let style: String; let hero: String?; let title: String?; let subtitle: String? }
    func director(script: Script, channel: Channel) async -> [Shot] {
        await direct(lines: script.lines, openTitle: script.youtubeTitle, openSubtitle: channel.title, channel: channel,
                     agent: "Regista", best: memory.bestDirection, sources: script.sources)
    }

    /// Regia di un gruppo di frasi: tutto lo Short, oppure un capitolo di un video lungo (agent "Regia N").
    func direct(lines: [String], openTitle: String, openSubtitle: String, channel: Channel, agent: String, best: String?, sources: [[Int]]? = nil) async -> [Shot] {
        await log("Regista", agent == "Regista" ? "scelgo scene, camera e testi a schermo" : "\(agent.replacingOccurrences(of: "Regia", with: "capitolo")): scene e testi a schermo")
        let script = (lines: lines, count: lines.count)
        let system = "Sei il regista di animazioni 3D cinematografiche per video brevi. " + Self.jsonOnly + "\n" + RuleBook.directorRules
        let numbered = script.lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        let prompt = """
        Narrazione (una riga = una scena):
        \(numbered)

        Per ogni riga scegli:
        - style: reveal (apertura/titolo), turntable (un oggetto da mostrare), flythrough (viaggio, movimento, spazio),
          city (societa', dati, tecnologia, citta'), orbs (concetti astratti, energia, chiusura)
        - hero (solo per reveal e turntable): knot, sphere, crystal, cube, torus, capsule
        - title: la parola chiave della scena, max 6 parole, oppure "" (non tutte le scene hanno un titolo)
        - subtitle: facoltativo, max 5 parole
        Devono esserci esattamente \(script.lines.count) scene.\(best.map { "\nRegia del video piu' visto del canale (prendila come riferimento di stile): \($0)" } ?? "")\(memory.lessonsBlock(.regia))

        Esempio per 3 righe:
        {"shots": [{"style": "reveal", "hero": "sphere", "title": "Un giorno su Venere", "subtitle": "dura piu' di un anno"}, {"style": "flythrough", "title": "", "subtitle": ""}, {"style": "orbs", "title": "Iscriviti", "subtitle": ""}]}
        """
        var directed: [DirectedShot] = []
        // le scelte sono poche e fisse: le fa il codice, tranne quando ci sono lezioni di regia da interpretare
        guard registaAI || !memory.lessonsBlock(.regia).isEmpty else {
            return monta(lines, SceltaScene.scene(lines, seme: abs(memory.seed)), openTitle, openSubtitle, channel, agent, sources)
        }
        let answer: [DirectedShot]? = await askOptional(agent, system: system, prompt: prompt, tetto: 150 + 60 * lines.count) { text in
            guard let v = ScriptParser.loose(text)?.value else { return nil }
            let list: [ScriptParser.Loose]
            if case .list(let xs) = v.get(["shots", "scene", "scenes", "inquadrature"]) ?? v { list = xs } else { return nil }
            let shots = list.map { x in
                DirectedShot(style: ScriptParser.fold(x.get(["style", "stile"])?.string ?? ""), hero: (x.get(["hero", "eroe", "forma"])?.string).map { ScriptParser.fold($0) },
                             title: x.get(["title", "titolo"])?.string, subtitle: x.get(["subtitle", "sottotitolo"])?.string)
            }
            return shots.filter { ShotStyle(rawValue: $0.style) != nil }.count * 2 >= max(2, lines.count) ? shots : nil
        }
        if let answer { directed = answer } else { await log("Regista", "scelgo io le scene (il testo resta quello scritto dal modello)") }
        return monta(lines, directed, openTitle, openSubtitle, channel, agent, sources)
    }

    /// Dalle scelte (del modello o del codice) alle scene: forme mai ripetute, testi a schermo solo con parole che si sentono.
    private func monta(_ lines: [String], _ directed: [DirectedShot], _ openTitle: String, _ openSubtitle: String, _ channel: Channel, _ agent: String, _ sources: [[Int]]?) -> [Shot] {
        let script = (lines: lines, count: lines.count)
        let turn = abs(memory.seed)
        let middle: [ShotStyle] = [.flythrough, .turntable, .city, .orbs]
        let heroes: [HeroShape] = [.knot, .crystal, .sphere, .torus, .cube, .capsule]
        var lastHero = memory.recentHeroes.first
        var shots: [Shot] = []
        for (i, line) in script.lines.enumerated() {
            let d = i < directed.count ? directed[i] : nil
            let isLast = i == script.lines.count - 1
            let invite = isLast && ScriptParser.find(ScriptParser.callToAction, in: line) != nil
            let style = d.flatMap { ShotStyle(rawValue: $0.style) } ?? (i == 0 ? .reveal : isLast ? .orbs : middle[(i + turn) % middle.count])
            var hero = d?.hero.flatMap { HeroShape(rawValue: $0) } ?? heroes[(i + turn) % heroes.count]
            // mai la stessa forma due volte di fila (nemmeno quella che apriva il video prima)
            if style == .reveal || style == .turntable {
                if hero == lastHero, let k = heroes.firstIndex(of: hero) { hero = heroes[(k + 1 + turn % (heroes.count - 1)) % heroes.count] }
                lastHero = hero
            }
            // testo a schermo: solo parole che si sentono nella frase, altrimenti si ricava dalla frase
            var title: String, subtitle: String
            if i == 0 {
                let opening = ScriptParser.spoken(openTitle).count <= RuleBook.maxTitleWords ? openTitle : ScriptParser.keyPhrase(openTitle)
                title = ScriptParser.screenTitle(d?.title ?? opening, line: line, extra: openTitle)
                if title.isEmpty { title = opening.isEmpty ? ScriptParser.keyPhrase(line) : opening }
                subtitle = openSubtitle
                if let own = d?.subtitle, !own.isEmpty, ScriptParser.allFrom(own, line + " " + openTitle), !ScriptParser.allFrom(own, title) { subtitle = own }
            } else {
                title = ScriptParser.screenTitle(d?.title ?? "", line: line, extra: invite ? "iscriviti segui canale subscribe follow" : "")
                if invite && agent == "Regista" && title.isEmpty { title = channel.language.hasPrefix("it") ? "Iscriviti" : ScriptParser.keyPhrase(line) }
                subtitle = d?.subtitle ?? ""
                if ScriptParser.content(subtitle).isEmpty || !ScriptParser.allFrom(subtitle, line) || ScriptParser.allFrom(subtitle, title) { subtitle = "" }
            }
            title = ScriptParser.spoken(title).prefix(RuleBook.maxTitleWords).joined(separator: " ")
            subtitle = ScriptParser.spoken(subtitle).prefix(6).joined(separator: " ")
            shots.append(Shot(style: style, hero: hero, narration: line, title: title, subtitle: subtitle,
                              facts: sources.flatMap { i < $0.count ? $0[i] : nil }))
        }
        return shots
    }

    /// Quante idee si chiedono insieme: leggere le istruzioni costa quasi uguale per una o per quattro, le altre servono ai prossimi video.
    static let scortaIdee = 4

    // 2L. VIDEO LUNGHI: Scaletta (capitoli) -> un capitolo alla volta (frasi brevi, come negli Shorts).
    // Un pezzo alla volta perche' un modello piccolo sul telefono scrive bene 6-8 frasi, non 40 di fila.
    struct Outline: Decodable {
        let youtubeTitle: String
        let description: String
        let tags: [String]
        let chapters: [String]
    }
    /// Lancia AgentError se la scaletta non e' utilizzabile.
    func outliner(topic: String, channel: Channel) async throws -> Outline {
        await log("Sceneggiatore", "preparo la scaletta del video lungo: \(topic)")
        let system = "Sei l'autore di video YouTube divulgativi che spiegano le cose bene, passo per passo, a chi parte da zero. " + Self.jsonOnly + "\n" + RuleBook.writerRules
        let prompt = """
        Argomento: \(topic)
        Canale: \(channel.title) · nicchia: \(channel.niche) · tono: \(channel.tone) · lingua: \(channel.language)

        Prepara la scaletta di un video lungo (4-6 minuti) che spiega bene l'argomento.
        - chapters: da 4 a 6 capitoli in ordine logico: perche' ti riguarda, come funziona, un esempio concreto, limiti o errori comuni, cosa significa per te. Titoli di massimo 5 parole.
        - youtubeTitle: max 70 caratteri, chiaro e incuriosente, vero (niente clickbait falso)
        - description: 3-4 frasi su cosa si impara nel video + 3 hashtag pertinenti
        - tags: 8-12 parole chiave
        Non inventare notizie, date o numeri che non conosci con certezza.

        Esempio di risposta:
        {"youtubeTitle": "Come fa ChatGPT a scrivere? Spiegato da zero", "description": "Cosa succede davvero quando scrivi a ChatGPT: parole, probabilita' e allenamento, senza formule. #intelligenzaartificiale #chatgpt #tecnologia", "tags": ["chatgpt", "intelligenza artificiale", "come funziona", "modelli linguistici", "AI spiegata", "reti neurali", "tecnologia", "divulgazione"], "chapters": ["Una parola alla volta", "Il gioco delle probabilita'", "Come si allena", "Perche' a volte sbaglia", "Usarlo nel modo giusto"]}
        """ + memory.research + memory.lessonsBlock(.copione)
        let plain = """
        Argomento: \(topic)
        Nicchia: \(channel.niche)

        Scrivi la scaletta di un video di 5 minuti che spiega questo argomento a chi parte da zero: 5 capitoli in ordine logico.
        Prima riga: TITOLO: e il titolo del video. Poi 5 righe numerate, ognuna con il titolo di un capitolo, massimo 5 parole. Nient'altro.
        """ + memory.research
        let simple = Attempt(system: Self.plainSystem(channel), prompt: plain)
        let copied = ["Una parola alla volta", "Il gioco delle probabilita'", "Come si allena", "Perche' a volte sbaglia", "Usarlo nel modo giusto"]
        let found: ScriptParser.Draft? = try await ask("Scaletta", [Attempt(system: system, prompt: prompt), simple, simple], tetto: 600) { text in
            var d = ScriptParser.chapters(text)
            let echo = d.lines.filter { c in copied.contains { ScriptParser.similar($0, c) } }.count
            if echo >= 3 && !ScriptParser.overlap(topic, "ChatGPT intelligenza artificiale modelli linguistici AI") { return nil }
            guard d.lines.count >= 3 else { return nil }
            d.title = ScriptParser.youtubeTitle(d.title, lines: d.lines, topic: topic)
            return d
        }
        guard var d = found else {
            throw AgentError.rejected("Il modello AI non e' riuscito a preparare la scaletta su \"\(topic)\" (3 tentativi). Non ho fatto il video. Riprova, oppure scrivi un argomento piu' preciso.")
        }
        if !memory.library.isEmpty {
            // numeri e nomi della scaletta devono stare nelle fonti: finiscono a schermo e su YouTube
            let extra = [channel.title, channel.niche, memory.extraResearch].joined(separator: " ")
            let good = d.lines.filter { Grounding.holds($0, facts: memory.library, topic: topic, extra: extra) }
            guard good.count >= 3 else {
                throw AgentError.rejected("La scaletta su \"\(topic)\" conteneva troppe cose che non sono nelle fonti. Non ho fatto il video. Riprova, oppure scrivi un argomento piu' preciso.")
            }
            d.lines = good.map(Grounding.accents)
            if !Grounding.holds(d.title, facts: memory.library, topic: topic, extra: extra) { d.title = ScriptParser.youtubeTitle("", lines: d.lines, topic: topic) }
            d.title = Grounding.accents(d.title)
            d.description = Grounding.accents(Grounding.trueText(d.description, facts: memory.library, topic: topic, extra: extra) ?? "")
        }
        var tags: [String] = []
        for t in d.tags + ScriptParser.content(topic) where t.count <= 40 && !tags.contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) { tags.append(t) }
        let known = ScriptParser.words(d.description).count >= 4 && !ScriptParser.wrongScript(d.description)
        return Outline(youtubeTitle: d.title, description: known ? d.description : "\(d.title). In questo video: \(d.lines.joined(separator: ", ")).",
                       tags: Array(tags.prefix(12)), chapters: d.lines)
    }

    /// Lancia AgentError se il capitolo non e' utilizzabile: un video lungo con un capitolo finto non si fa.
    func chapterWriter(topic: String, outline: Outline, index: Int, previous: String?, channel: Channel) async throws -> Grounded {
        let n = outline.chapters.count
        let chapter = outline.chapters[index]
        // fatti scelti apposta per questo capitolo
        let facts = Grounding.pick(memory.library, topic: topic, focus: chapter)
        var cites: [Grounding.Citation] = [], missing: String?
        await log("Sceneggiatore", "capitolo \(index + 1)/\(n): \(chapter)")
        let system = "Sei l'autore di video YouTube divulgativi. Scrivi testi da leggere ad alta voce: frasi corte, un concetto alla volta, esempi di tutti i giorni. " + Self.jsonOnly + "\n" + RuleBook.writerRules
        let first = index == 0
            ? "prima frase: un gancio forte su tutto il video (una domanda o un fatto sorprendente), max 14 parole"
            : "prima frase: collega in modo naturale al capitolo prima e presenta questo"
        let last = index == n - 1
            ? "ultima frase: riassumi il video in una frase e invita a iscriversi al canale"
            : "ultima frase: crea curiosita' per il capitolo dopo (\(outline.chapters[index + 1]))"
        let prompt = """
        Video: \(outline.youtubeTitle)
        Argomento: \(topic)
        Canale: \(channel.title) · nicchia: \(channel.niche) · tono: \(channel.tone) · lingua: \(channel.language)
        Capitoli: \(outline.chapters.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: " | "))
        \(previous.map { "Il capitolo prima finiva con: \"\($0)\"\n" } ?? "")
        Scrivi SOLO il capitolo \(index + 1): \(chapter)
        Struttura (6-8 frasi, una per scena, circa 45-60 secondi):
        - \(first)
        - poi un concetto per frase, con un esempio concreto; ogni termine tecnico spiegato con parole semplici
        - \(last)
        Massimo 22 parole per frase. Non inventare notizie, date o numeri che non conosci con certezza.

        Esempio di risposta:
        {"lines": ["Quando scrivi a ChatGPT, lui non cerca la risposta in un archivio.", "Indovina la parola successiva, una alla volta, come il completamento del telefono.", "Solo che ha letto una quantita' enorme di testi.", "Cosi' ha imparato quali parole stanno bene insieme.", "Ogni parola nuova dipende da tutte quelle prima.", "Ma come fa a scegliere proprio quella giusta?"]}
        """ + (index == 0 ? RuleBook.hookRules(memory.hook, long: true) : "") + writingFacts(facts) + memory.lessonsBlock(.copione)
        let plain = """
        Video: \(outline.youtubeTitle)
        Capitolo \(index + 1) di \(n): \(chapter)
        Nicchia: \(channel.niche) · tono: \(channel.tone)

        Scrivi il testo di questo capitolo: 7 frasi numerate, una per riga, tra 8 e 18 parole l'una. Ogni frase spiega un concetto diverso con parole semplici.
        \(first). \(last).
        Scrivi solo le righe numerate.
        """ + writingFacts(facts)
        let simple = Attempt(system: Self.plainSystem(channel), prompt: plain)
        let context = topic + " " + outline.youtubeTitle + " " + chapter
        var problems: [String] = []
        let found: [String]? = try await ask("Capitolo \(index + 1)", [Attempt(system: system, prompt: prompt), simple, simple], tetto: 700) { text in
            if let m = Grounding.declined(text) { missing = m; return nil }
            let c = Grounding.splitCitations(text)
            guard let r = ScriptParser.accept(ScriptParser.script(c.text, maximum: 10), topic: context, long: true),
                  !r.problems.contains(RuleBook.offTopic) else { return nil }
            // gancio e titolo contano solo nel capitolo che apre il video
            problems = index == 0 ? r.problems : []
            cites = c.cites
            return r.script.lines
        }
        if found != nil && !problems.isEmpty { await log("Sceneggiatore", "capitolo accettato con difetti: \(problems.joined(separator: ", "))") }
        if found == nil, let missing { throw AgentError.rejected("Per il capitolo \"\(chapter)\" le fonti non bastano: \(missing). Non invento: prova un altro argomento.") }
        guard var lines = found else {
            throw AgentError.rejected("Il modello AI non e' riuscito a scrivere il capitolo \"\(chapter)\" (3 tentativi). Non ho fatto il video: niente frasi gia' pronte. Riprova.")
        }
        if index == 0 { lines[0] = RuleBook.stripFillers(lines[0]) }
        // titolo e capitoli li ha scritti il modello: outliner li ha gia' controllati sulle fonti
        let extra = [channel.title, channel.niche, memory.extraResearch, outline.youtubeTitle, chapter].joined(separator: " ")
        guard let g = await grounded(lines, cites: cites, facts: facts, topic: topic, extra: extra) else {
            throw AgentError.rejected("Il capitolo \"\(chapter)\" conteneva troppe cose che non sono nelle fonti. Non ho fatto il video. Riprova.")
        }
        return g
    }

    /// Blocco per chi scrive: fatti numerati + come citarli. Senza fatti (ricerca spenta) resta il testo passato in `research`.
    private func writingFacts(_ facts: [Grounding.Fact]) -> String {
        (facts.isEmpty ? memory.research : Grounding.block(facts, cite: true) + memory.extraResearch) + memory.indicazioni
    }

    // 0b. RICERCATORE: legge le fonti sull'argomento (Fonti.cerca) e tiene solo frasi utili, prima di scrivere
    func researcher(topic: String, channel: Channel, pagine: [LinkReader.Page] = []) async -> [Grounding.Fact] {
        guard WebResearch.enabled else {
            await log("Ricercatore", "le ricerche sul web sono spente: scrivo senza fonti, il video resta da controllare")
            return []
        }
        let e = await Fonti.cerca(tema: topic, lingua: channel.language, pagine: pagine.filter { !$0.isVideo }.map(Fonti.pagina))
        await log("Ricercatore", e.fatti.isEmpty ? "non ho trovato abbastanza fatti" : (e.daMemoria ? "senza rete, uso i fatti in memoria: " : "letto su: ") + e.siti.prefix(8).joined(separator: ", "))
        for s in e.scartate.prefix(4) { await log("Ricercatore", "pagina scartata, \(s)") }
        return e.fatti
    }

    // 6. BRAND: descrizione del canale e parole chiave per YouTube (SEO), dal tema e dai video che vanno
    struct Brand: Decodable { let description: String; let keywords: [String] }
    func brand(channel: Channel, bestTitles: [String], trending: [String]) async -> Brand? {
        await log("Brand", "scrivo descrizione e parole chiave di \(channel.title)")
        let system = "Sei un esperto di crescita di canali YouTube (SEO e community). " + Self.jsonOnly
        let prompt = """
        Canale: \(channel.title)
        Nicchia: \(channel.niche)
        Tono: \(channel.tone) · lingua: \(channel.language)
        \(channel.brief.map { "Cosa vuole il proprietario: \($0)\n" } ?? "")Video migliori del canale: \(bestTitles.prefix(5).joined(separator: "; "))
        Video che vanno forte nella nicchia: \(trending.prefix(5).joined(separator: "; "))

        Scrivi:
        - description: 3-5 frasi (max 900 caratteri). Prima frase: cosa trova chi arriva e perche' iscriversi. Poi ogni quanto escono i video (Shorts e video lunghi), le parole chiave della nicchia in modo naturale, e un invito a commentare con le domande per i prossimi video. Niente promesse false.
        - keywords: 10-15 parole chiave o frasi brevi per cui il canale deve essere trovato
        Esempio: {"description": "L'intelligenza artificiale spiegata semplice...", "keywords": ["intelligenza artificiale", "AI spiegata", "ChatGPT"]}
        """
        return await askOptional("Brand", system: system, prompt: prompt, tetto: 600) { ScriptParser.decode(Brand.self, $0) }
    }

    // 4. QA: controlli deterministici del RuleBook (sempre)
    func qa(_ project: inout VideoProject, channel: Channel) async {
        let issues = RuleBook.enforce(&project, channel: channel)
        if issues.isEmpty { await log("QA", "tutte le regole rispettate") }
        for i in issues { await log("QA", i) }
    }

    // 5. EDITORE: programma le uscite nelle fasce orarie migliori, a partire da domani
    func publisher(_ project: inout VideoProject, channel: Channel, all: [VideoProject]) async {
        // studio degli orari: le ore che rendono di piu' su questo canale, senza sovrapporsi agli altri canali
        project.publishAt = channel.privacy == .public ? ScheduleStudy.nextSlot(channel: channel, long: project.isLong, all: all) : nil
        await log("Editore", project.publishAt.map { "programmato per \($0.formatted(date: .abbreviated, time: .shortened))" }
                  ?? "caricamento come \(channel.privacy.label.lowercased())")
    }
}

/// La regia fatta dal codice: stile della scena dalle parole della frase, testo a schermo con la parte piu' importante della frase.
enum SceltaScene {
    private static let citta = ["societ", "citta", "paes", "stat", "dat", "tecnolog", "internet", "rete", "comput", "telefon", "aziend", "sold", "mercat", "stor", "secol", "guerr", "persone", "case", "strad"]
    private static let viaggio = ["viagg", "spazi", "fium", "mare", "fond", "ocean", "stell", "pianet", "corr", "vol", "veloc", "chilometr", "attravers", "arriv", "port", "strat", "profond", "tunnel", "vent"]
    private static let astratto = ["energ", "luc", "calor", "idea", "pensier", "mente", "sogn", "emozion", "atom", "particell", "ond", "suon", "tempo", "mister", "eletric", "elettr"]
    private static func stile(_ frase: String) -> ShotStyle? {
        let p = ScriptParser.content(frase)
        func quante(_ radici: [String]) -> Int { p.filter { w in radici.contains { w.hasPrefix($0) } }.count }
        let voti: [(ShotStyle, Int)] = [(.flythrough, quante(viaggio)), (.city, quante(citta)), (.orbs, quante(astratto))]
        guard let m = voti.max(by: { $0.1 < $1.1 }), m.1 > 0 else { return nil }
        return m.0
    }

    static func scene(_ frasi: [String], seme: Int) -> [AgentTeam.DirectedShot] {
        let giro: [ShotStyle] = [.flythrough, .turntable, .city, .orbs]
        var ultimo = ShotStyle.reveal, vuoto = false, out: [AgentTeam.DirectedShot] = []
        for (i, f) in frasi.enumerated() {
            var s = i == 0 ? .reveal : i == frasi.count - 1 ? .orbs : stile(f) ?? giro[(i + seme) % giro.count]
            // mai due scene uguali di fila (e la penultima lascia "orbs" alla chiusura)
            if i > 0, i < frasi.count - 1, s == ultimo || (i == frasi.count - 2 && s == .orbs) {
                s = giro.indices.map { giro[($0 + i + seme) % giro.count] }.first { $0 != ultimo && !(i == frasi.count - 2 && $0 == .orbs) } ?? s
            }
            // un testo a schermo dove c'e' un numero, altrimenti una scena si' e una no
            let chiave = ScriptParser.keyPhrase(f), numero = chiave.contains(where: \.isNumber)
            let titolo = i > 0 && i < frasi.count - 1 && (numero || vuoto || i == 1) ? chiave : ""
            vuoto = titolo.isEmpty
            out.append(.init(style: s.rawValue, hero: nil, title: i == 0 ? nil : titolo, subtitle: nil))
            ultimo = s
        }
        return out
    }
}

/// Le idee in piu' dello Stratega, tenute da parte per i prossimi video dello stesso canale. Solo in memoria e per due giorni: se cambia
/// qualcosa nel canale (nicchia, richieste, lezioni) si chiedono di nuovo.
struct ScorteIdee {
    private var idee: [String: (quando: Date, lista: [String])] = [:]
    static func chiave(_ c: Channel, lungo: Bool, lezioni: String) -> String { [c.id.uuidString, lungo ? "lungo" : "short", c.niche, c.tone, c.language, c.brief ?? "", lezioni].joined(separator: "\u{1}") }
    mutating func metti(_ l: [String], _ chiave: String, adesso: Date = Date()) { idee[chiave] = l.isEmpty ? nil : (adesso, l) }
    /// La prossima idea che non somiglia a niente di gia' fatto.
    mutating func prendi(_ chiave: String, storia: [String], adesso: Date = Date()) -> String? {
        guard var s = idee[chiave], adesso.timeIntervalSince(s.quando) < 2 * 86_400 else { idee[chiave] = nil; return nil }
        s.lista.removeAll { t in storia.contains { ScriptParser.similar($0, t) } }
        let prima = s.lista.isEmpty ? nil : s.lista.removeFirst()
        idee[chiave] = s.lista.isEmpty ? nil : s
        return prima
    }
}
