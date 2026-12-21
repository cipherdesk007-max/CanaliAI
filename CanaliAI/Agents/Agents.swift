import Foundation

/// Riga di log mostrata nella schermata Agenti.
struct AgentLog: Identifiable, Hashable {
    let id = UUID()
    let date = Date()
    let agent: String
    let message: String
}

/// La squadra di agenti. Ognuno ha un ruolo, istruzioni fisse (RuleBook), un esempio di risposta
/// (i modelli piccoli seguono molto meglio un esempio concreto che una descrizione) e un ripiego
/// deterministico: se il motore AI non c'e' o risponde male, la catena non si blocca mai.
///
///   Analista -> Stratega -> Sceneggiatore <-> Critico -> Regista -> QA -> Editore
struct AgentTeam {
    let engine: (any LLMEngine)?
    let log: @Sendable (String, String) async -> Void
    /// Registra (agente, istruzioni, domanda): servono per l'addestramento LoRA sul Mac.
    var record: (@Sendable (String, PromptRecord) async -> Void)? = nil
    /// Memoria del canale: lezioni imparate e il video migliore da prendere come modello.
    var memory = AgentMemory()

    struct AgentMemory {
        var lessons: [String] = []
        /// JSON del copione del video piu' visto del canale (stesso formato della risposta richiesta).
        var bestScript: String? = nil
        var bestDirection: String? = nil
        var bestViews: Int = 0
        /// Fatti trovati dal Ricercatore sul web per l'argomento di questo video.
        var research: String = ""
        /// I video piu' visti dell'ultimo mese nella nicchia (YouTube): ispirazione per lo Stratega, mai da copiare.
        var trending: [String] = []
        var trendingBlock: String {
            trending.isEmpty ? "" : "\nSu YouTube nell'ultimo mese, in questa nicchia, vanno forte questi video (prendi ispirazione dal tipo di curiosita', NON copiarli): " + trending.prefix(8).joined(separator: "; ")
        }

        var lessonsBlock: String {
            lessons.isEmpty ? "" : "\nLEZIONI IMPARATE SU QUESTO CANALE (rispettale sempre):\n" + lessons.suffix(10).map { "- \($0)" }.joined(separator: "\n")
        }
    }

    /// Chiede JSON al motore e lo decodifica. Se il JSON non va, riprova una volta mostrando l'errore al modello.
    private func ask<T: Decodable>(_ type: T.Type, agent: String, system: String, prompt: String) async -> T? {
        await record?(agent, PromptRecord(system: system, prompt: prompt))
        guard let engine else { return nil }
        var lastError = ""
        for attempt in 0..<2 {
            do {
                let p = attempt == 0 ? prompt : prompt + "\n\nLa tua risposta precedente non era JSON valido (\(lastError.prefix(160))). Rispondi SOLO con il JSON, senza testo prima o dopo."
                let text = try await engine.complete(system: system, prompt: p)
                return try JSONExtract.object(type, from: text)
            } catch let e as LLMError {
                lastError = e.localizedDescription
                if case .unavailable = e { break }
            } catch {
                lastError = error.localizedDescription
                break
            }
        }
        await log(agent, "\(engine.name): \(lastError)")
        return nil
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
        return await ask(Profile.self, agent: "Analista", system: system, prompt: prompt)
    }

    // 1. STRATEGA: argomenti nuovi e specifici, mai ripetuti
    func strategist(channel: Channel, history: [String], count: Int, performance: [(String, Int)] = [], long: Bool = false) async -> [String] {
        await log("Stratega", "cerco \(count) idee \(long ? "per un video lungo" : "per uno Short") per \(channel.title)")
        struct Ideas: Decodable { let topics: [String] }
        let system = "Sei lo stratega editoriale di un canale YouTube di video brevi. Trovi argomenti che fanno fermare lo scorrimento. " + Self.jsonOnly + "\n" + RuleBook.writerRules
        let prompt = """
        Canale: \(channel.title)
        Nicchia: \(channel.niche)
        Tono: \(channel.tone)
        Lingua delle risposte: \(channel.language)\(channel.brief.map { "\nCosa vuole il proprietario del canale: \($0)" } ?? "")
        Argomenti gia' fatti (NON ripeterli e non fare varianti troppo simili): \(history.suffix(60).joined(separator: "; "))
        \(Self.performanceNote(performance))\(memory.trendingBlock)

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
        \(Self.performanceNote(performance))\(memory.trendingBlock)

        Proponi \(count) argomenti nuovi per un VIDEO LUNGO (4-6 minuti) che spiega bene, a capitoli, a chi parte da zero. Ogni argomento deve essere:
        - una domanda o un tema che la gente si chiede davvero ("come funziona…", "perche'…", "cosa succede se…")
        - abbastanza ricco per 4-6 capitoli, ma su un solo tema
        - vero e verificabile, senza notizie del momento che potresti non conoscere
        Esempio di risposta per un canale sull'intelligenza artificiale:
        {"topics": ["Come fa ChatGPT a scrivere: spiegato da zero", "Perche' l'AI a volte inventa le cose"]}
        """
        if let r = await ask(Ideas.self, agent: long ? "Stratega lungo" : "Stratega", system: long ? system.replacingOccurrences(of: "di video brevi", with: "") : system,
                             prompt: long ? longPrompt : prompt), !r.topics.isEmpty {
            let fresh = r.topics.filter { t in !history.contains { $0.caseInsensitiveCompare(t) == .orderedSame } }
            if !fresh.isEmpty { return Array(fresh.prefix(count)) }
        }
        await log("Stratega", "motore AI non disponibile: uso idee predefinite")
        let angles = ["il fatto che quasi nessuno conosce", "il mito da sfatare", "la domanda che tutti si fanno",
                      "il record piu' incredibile", "l'errore piu' comune", "come funziona davvero"]
        return (0..<count).map { "\(channel.niche.capitalized): \(angles[(history.count + $0) % angles.count])" }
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
    }
    func screenwriter(topic: String, channel: Channel, feedback: String? = nil) async -> Script {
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
        prompt += memory.research + memory.lessonsBlock
        if let feedback { prompt += "\n\nConsigli del Critico da applicare: \(feedback)" }
        if let s = await ask(Script.self, agent: "Sceneggiatore", system: system, prompt: prompt), s.lines.count >= 3 {
            return s
        }
        await log("Sceneggiatore", "uso il copione predefinito")
        return Script(
            youtubeTitle: topic,
            description: "\(topic)\n\nUn nuovo video di \(channel.title).",
            tags: [channel.niche, "3d", "shorts"],
            lines: [
                "\(topic): pronto a scoprirlo?",
                "Ecco la cosa che quasi nessuno conosce.",
                "Guardala da vicino: cambia tutto.",
                "E adesso immagina le conseguenze.",
                "Se ti e' piaciuto, iscriviti al canale.",
            ])
    }

    // 2b. CRITICO: giudica il copione; sotto 7/10 lo rimanda allo Sceneggiatore (una volta)
    struct Review: Decodable { let score: Int; let feedback: String }
    func critic(script: Script, topic: String, channel: Channel) async -> Review? {
        let system = "Sei un critico severo di YouTube Shorts. Valuti gancio, chiarezza, originalita', correttezza e ritmo. " + Self.jsonOnly
        let prompt = """
        Canale: \(channel.title) (\(channel.niche)). Argomento: \(topic)
        Titolo: \(script.youtubeTitle)
        Copione:
        \(script.lines.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))

        Criteri: 1) il gancio ferma lo scorrimento nei primi 2 secondi? 2) ogni frase aggiunge un fatto concreto?
        3) i fatti sono corretti? 4) frasi brevi e facili da dire? 5) chiusura chiara?\(memory.research)\(memory.lessonsBlock)
        Dai un voto da 1 a 10 e, se e' sotto 8, scrivi in una frase cosa cambiare.
        Esempio: {"score": 6, "feedback": "Il gancio e' debole: apri con il numero dei 243 giorni."}
        """
        let r = await ask(Review.self, agent: "Critico", system: system, prompt: prompt)
        if let r { await log("Critico", "voto \(r.score)/10\(r.score < 8 ? ": \(r.feedback)" : "")") }
        return r
    }

    // 3. REGISTA: trasforma le frasi in scene 3D seguendo le regole di cinematic-3d-video
    struct DirectedShot: Decodable { let style: String; let hero: String?; let title: String?; let subtitle: String? }
    struct Direction: Decodable { let shots: [DirectedShot] }
    func director(script: Script, channel: Channel) async -> [Shot] {
        await direct(lines: script.lines, openTitle: script.youtubeTitle, openSubtitle: channel.title, channel: channel,
                     agent: "Regista", best: memory.bestDirection)
    }

    /// Regia di un gruppo di frasi: tutto lo Short, oppure un capitolo di un video lungo (agent "Regia N").
    func direct(lines: [String], openTitle: String, openSubtitle: String, channel: Channel, agent: String, best: String?) async -> [Shot] {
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
        Devono esserci esattamente \(script.lines.count) scene.\(best.map { "\nRegia del video piu' visto del canale (prendila come riferimento di stile): \($0)" } ?? "")

        Esempio per 3 righe:
        {"shots": [{"style": "reveal", "hero": "sphere", "title": "Un giorno su Venere", "subtitle": "dura piu' di un anno"}, {"style": "flythrough", "title": "", "subtitle": ""}, {"style": "orbs", "title": "Iscriviti", "subtitle": ""}]}
        """
        var directed: [DirectedShot] = []
        if let d = await ask(Direction.self, agent: agent, system: system, prompt: prompt) {
            directed = d.shots
        } else {
            await log("Regista", "uso la regia predefinita")
        }
        let cycle: [ShotStyle] = [.reveal, .flythrough, .turntable, .city, .orbs]
        let heroes: [HeroShape] = [.knot, .crystal, .sphere, .torus, .cube, .capsule]
        return script.lines.enumerated().map { i, line in
            let d = i < directed.count ? directed[i] : nil
            let isLast = i == script.lines.count - 1
            return Shot(
                style: d.flatMap { ShotStyle(rawValue: $0.style) } ?? (isLast ? .orbs : cycle[i % cycle.count]),
                hero: d?.hero.flatMap(HeroShape.init(rawValue:)) ?? heroes[i % heroes.count],
                narration: line,
                title: d?.title ?? (i == 0 ? openTitle : (isLast && agent == "Regista" ? "Iscriviti" : "")),
                subtitle: d?.subtitle ?? (i == 0 ? openSubtitle : ""))
        }
    }

    // 2L. VIDEO LUNGHI: Scaletta (capitoli) -> un capitolo alla volta (frasi brevi, come negli Shorts).
    // Un pezzo alla volta perche' un modello piccolo sul telefono scrive bene 6-8 frasi, non 40 di fila.
    struct Outline: Decodable {
        let youtubeTitle: String
        let description: String
        let tags: [String]
        let chapters: [String]
    }
    func outliner(topic: String, channel: Channel) async -> Outline {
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
        """ + memory.research + memory.lessonsBlock
        if let o = await ask(Outline.self, agent: "Scaletta", system: system, prompt: prompt) {
            let ch = o.chapters.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if ch.count >= 3 {
                return Outline(youtubeTitle: o.youtubeTitle, description: o.description, tags: o.tags, chapters: Array(ch.prefix(6)))
            }
        }
        await log("Sceneggiatore", "uso la scaletta predefinita")
        return Outline(youtubeTitle: topic, description: "\(topic): spiegato da zero, passo per passo.", tags: [channel.niche, "spiegato", "3d"],
                       chapters: ["Perche' ti riguarda", "Come funziona", "Un esempio concreto", "Errori comuni", "Cosa significa per te"])
    }

    struct ChapterLines: Decodable { let lines: [String] }
    func chapterWriter(topic: String, outline: Outline, index: Int, previous: String?, channel: Channel) async -> [String] {
        let n = outline.chapters.count
        let chapter = outline.chapters[index]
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
        """ + memory.research + memory.lessonsBlock
        if let r = await ask(ChapterLines.self, agent: "Capitolo \(index + 1)", system: system, prompt: prompt) {
            let lines = r.lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if lines.count >= 3 { return Array(lines.prefix(10)) }
        }
        await log("Sceneggiatore", "capitolo \(index + 1): uso il testo predefinito")
        return ["\(chapter).", "Ecco il punto che quasi nessuno spiega.", "Guardiamolo con un esempio concreto.",
                index == n - 1 ? "Se ti e' stato utile, iscriviti al canale." : "E adesso il passo successivo."]
    }

    // 0b. RICERCATORE: fatti veri dal web sull'argomento (Wikipedia), prima di scrivere
    func researcher(topic: String, channel: Channel) async -> String {
        guard WebResearch.enabled else { return "" }
        let facts = await WebResearch.facts(topic: topic, language: channel.language)
        await log("Ricercatore", facts.isEmpty ? "nessuna fonte trovata (o niente rete): scrivo con quello che so"
                  : "letto su Wikipedia: " + facts.map(\.title).joined(separator: ", "))
        return WebResearch.block(facts)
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
        return await ask(Brand.self, agent: "Brand", system: system, prompt: prompt)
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
