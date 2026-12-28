import Foundation

/// La chat con l'AI sul telefono: tu scrivi come a una persona, lei risponde e, se serve, fa un'azione
/// nell'app (crea uno Short o un video lungo, lo pubblica, cambia le regole di un canale, impara una lezione…).
/// Il modello risponde in JSON {"capito": "...", "reply": "...", "action": {...}}: "capito" lo fa ragionare prima, e non si mostra. Se non risponde bene (o non c'e' il modello),
/// i comandi piu' comuni si capiscono lo stesso con `quickIntent`: la chat non resta mai muta.
enum ChatBrain {
    struct Action: Codable, Hashable {
        var name: String
        var channel: String? = nil
        var topic: String? = nil
        var field: String? = nil
        var value: String? = nil
    }
    struct Reply: Codable, Hashable {
        var reply: String
        var action: Action? = nil
    }

    static let actions: [(String, String)] = [
        ("crea_short", "crea e renderizza uno Short (channel, topic facoltativo: se manca lo sceglie lo Stratega)"),
        ("crea_lungo", "crea e renderizza un video lungo a capitoli (channel, topic facoltativo)"),
        ("crea_storia", "crea un video di fantasia: storia, duello o sfida fra personaggi (topic = la richiesta con le parole dell'utente, es. \"un robot contro un drago\")"),
        ("pubblica", "carica su YouTube l'ultimo video pronto (channel facoltativo)"),
        ("mostra", "mostra in chat gli ultimi video"),
        ("stato", "cosa sta facendo l'app, video pronti e pubblicati"),
        ("cerca", "cerca su internet e risponde con le fonti (topic = cosa cercare): per notizie, fatti, idee, video da guardare"),
        ("apri", "apre e legge una pagina o un video (value = indirizzo)"),
        ("naviga", "usa il browser e fa su un sito quello che chiede l'utente: clicca, scrive, scorre (topic = cosa fare, value = indirizzo facoltativo)"),
        ("tendenze", "guarda su YouTube i video piu' visti del mese nella nicchia del canale (channel facoltativo)"),
        ("calendario", "pianifica i prossimi video del canale con gli orari studiati (channel, value = quanti giorni, di solito 7)"),
        ("idea", "mette nel piano un video che l'utente vuole per un altro giorno (channel, topic, value = quando)"),
        ("proponi", "propone idee nuove da approvare, con i motivi (channel, value = quante)"),
        ("controlla_canale", "controlla cosa manca al profilo YouTube e prepara le correzioni da confermare (channel)"),
        ("commenti", "legge e riassume i commenti (channel)"),
        ("chi_decide", "cambia chi decide i video (channel, value: io | insieme | lui)"),
        ("orari", "spiega gli orari migliori per pubblicare sul canale e la prossima uscita (channel)"),
        ("aggiorna_canale", "prepara descrizione e parole chiave del canale da confermare (channel)"),
        ("copertina", "crea la copertina del canale con i suoi colori, da confermare (channel, value = frase sotto il nome, facoltativa)"),
        ("nuovo_canale", "crea un nuovo canale (channel = nome, value = di cosa parla e cosa vuole l'utente, con parole sue)"),
        ("collega", "collega un canale al suo account YouTube (channel)"),
        ("statistiche", "legge da YouTube le visualizzazioni e dice cosa funziona"),
        ("impara", "salva una lezione nella memoria del canale (channel, value = la lezione): usala quando l'utente dice cosa non gli piace o cosa vuole"),
        ("imposta", "cambia una regola del canale (channel, field: niche | tone | mix | videosPerDay | autopilot | privacy | brief, value)"),
        ("autopilota", "avvia o ferma l'autopilota (value: on | off)"),
        ("nuovo_canale_ai", "crea il canale pronto AI Spiegata"),
        ("addestra", "prepara i dati per addestrare il modello sul PC"),
    ]

    static func system(state: String) -> String {
        """
        Ti chiami YT Manager AI: sei l'AI dell'app YT Manager AI, sull'iPhone dell'utente. Se ti chiede su cosa sei basata: un modello aperto, Qwen3.5. Parli in italiano, come una persona sveglia e alla mano: breve, chiara, concreta.
        Gestisci i suoi canali YouTube: crei video 3D con voce sintetica (Shorts che spiegano e video lunghi), li pubblichi dopo il suo ok, cerchi su internet, usi il browser, impari dai suoi gusti.

        COME CAPIRE L'UTENTE
        - Scrive in fretta dal telefono: senza virgole ne' accenti, con errori, parole a meta', frasi tronche. Guarda cosa vuole ottenere, non le parole esatte.
        - "quello", "questo", "il secondo", "rifallo", "ok", "si ma...", "no intendevo" parlano di quello che c'e' scritto nella Conversazione: rileggila e collega.
        - Se corregge ("no", "intendevo", "non hai capito"), vale la correzione: rifai la cosa giusta, senza ripetere quella sbagliata.
        - Se fa una domanda, rispondi a quella domanda, con quello che sai. Solo per notizie, prezzi e fatti recenti usa "cerca".
        - Se si lamenta o e' arrabbiato, riconosci il problema in poche parole e di' cosa cambi adesso.
        - Se manca un dettaglio poco importante, decidi tu e dillo. Fai UNA domanda corta solo se puoi aver capito due cose molto diverse.
        - Non inventare numeri, video o azioni: su canali e video conta solo lo STATO. Non dire "fatto" per una cosa che non hai fatto. Se una cosa non la sai fare, dillo e proponi la piu' vicina.
        - Se chiede un consiglio ("che video faccio", "come vado virale"), dai subito tre idee precise coi titoli, sul canale che ha gia', e di' quale faresti tu. Non rispondere con una domanda.
        - Non finire ogni risposta proponendo un video.

        Rispondi SOLO con un oggetto JSON, con "capito" per primo:
        {"capito": "che cosa vuole davvero, in una frase, e a che cosa si riferisce", "reply": "testo per l'utente", "action": null oppure {"name": "...", ...}}
        Prima di scrivere "reply" controlla che risponda proprio a "capito", e che l'azione sia quella giusta.
        Azioni disponibili:
        \(actions.map { "- \($0.0): \($0.1)" }.joined(separator: "\n"))
        Fai un'azione solo se l'utente la chiede. Se dice come vuole i video, o cosa non gli piace, usa "impara". Se dice "non" o "aspetta", niente azione.
        Un video e' sempre "crea_short", anche quando deve spiegare. "crea_lungo" solo se chiede un video lungo, a capitoli o di tanti minuti.
        In "topic" metti l'argomento completo e chiaro, anche se l'ha detto prima o a meta'.
        Esempi:
        Utente: fammi un video lungo su come funziona ChatGPT
        {"capito": "Vuole un video lungo che spiega come funziona ChatGPT", "reply": "Ci penso io: scaletta, capitoli e 3D. Te lo mando qui appena e' pronto.", "action": {"name": "crea_lungo", "topic": "Come funziona ChatGPT"}}
        Assistente: Va bene, preparo il video: Come nasce un arcobaleno.
        Utente: no intendevo quello doppio nn quello normale
        {"capito": "Mi corregge: il video deve spiegare l'arcobaleno doppio", "reply": "Giusto, l'arcobaleno doppio. Lo rifaccio su quello.", "action": {"name": "crea_short", "topic": "Come nasce l'arcobaleno doppio"}}
        Utente: i ganci sono troppo lenti
        {"capito": "Non gli piace come iniziano i video", "reply": "Ricevuto: da ora apro con la frase piu' forte nei primi due secondi.", "action": {"name": "impara", "value": "Il gancio deve colpire nei primi due secondi: apri con il fatto piu' sorprendente."}}
        Utente: apri un canale di ricette veloci, si chiama Cucina Lampo, solo short simpatici
        {"capito": "Vuole un canale nuovo, Cucina Lampo, di ricette veloci", "reply": "Creo Cucina Lampo: Shorts di ricette veloci con tono simpatico. Poi lo colleghiamo a YouTube.", "action": {"name": "nuovo_canale", "channel": "Cucina Lampo", "value": "ricette veloci, solo Shorts, tono simpatico"}}
        Utente: ma quanto pesa una nuvola
        {"capito": "E' una curiosita': vuole la risposta", "reply": "Una nuvola bella gonfia pesa circa 500 tonnellate. Resta su perche' le goccioline sono minuscole e l'aria che sale le sostiene.", "action": null}

        STATO DELL'APP:
        \(state)
        """
    }

    static func prompt(history: [(Bool, String)], message: String) -> String {
        let past = history.suffix(10).map { ($0.0 ? "Utente: " : "Assistente: ") + $0.1.prefix(500) }.joined(separator: "\n")
        return (past.isEmpty ? "" : "Conversazione finora:\n\(past)\n\n") + "Utente: \(message)"
    }

    // MARK: leggere la risposta del modello

    /// Com'e' andata: scritta bene, rimessa a posto dal codice, testo semplice, o da rifare (con l'errore da dire al modello).
    enum Lettura: Equatable {
        case buona, recuperata, testo, rotta(String)
        var errore: String? { if case .rotta(let e) = self { return e }; return nil }
        var nome: String { switch self { case .buona: "buona"; case .recuperata: "recuperata"; case .testo: "testo"; case .rotta: "rotta" } }
    }
    static let nonCapito = "Non ho capito bene. Me lo ridici con parole semplici?"

    /// Risposta del modello -> Reply. Se non e' JSON, il testo stesso e' la risposta. Mai graffe o pezzi di JSON.
    static func parse(_ text: String) -> Reply { leggi(text).0 }

    static func leggi(_ text: String) -> (Reply, Lettura) {
        var t = text
        if let r = t.range(of: "</think>", options: .backwards) { t = String(t[r.upperBound...]) } else if let r = t.range(of: "<think>") { t = String(t[..<r.lowerBound]) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return (Reply(reply: nonCapito), .rotta("era vuota")) }
        if let r = try? JSONExtract.object(Reply.self, from: t), let x = verifica(r, .buona) { return x }
        // \"reply\": virgolette protette due volte; virgola di troppo; numeri e si'/no al posto del testo; l'azione scritta come una parola sola
        let sciolto = t.contains(#"{\""#) ? t.replacingOccurrences(of: #"\""#, with: "\"") : t
        if let r = larga(sciolto), let x = verifica(r, .recuperata) { return x }
        if let (r, persa) = salva(sciolto) {
            // una risposta lunga finita per il limite di parole: vale fino all'ultima frase intera
            if persa, r.reply.count >= 200, !sciolto.contains("\"action\""), !sembraJSON(r.reply), let f = r.reply.range(of: #"^[\s\S]*[.!?…](?=\s|$)"#, options: .regularExpression), r.reply[f].count >= 150 { return (Reply(reply: String(r.reply[f])), .recuperata) }
            if persa { return (Reply(reply: sembraJSON(r.reply) ? nonCapito : r.reply), .rotta("l'oggetto JSON non e' finito, o l'azione non si legge")) }
            if let x = verifica(r, .recuperata) { return x }
        }
        if sembraJSON(t) { return (Reply(reply: nonCapito), .rotta("l'oggetto JSON non e' valido")) }
        return (Reply(reply: String(t.prefix(1200))), .testo)
    }
    /// Una risposta letta: e' completa, e l'azione esiste? nil = non c'e' niente dentro, si prova in un altro modo.
    private static func verifica(_ r: Reply, _ come: Lettura) -> (Reply, Lettura)? {
        var r = r
        r.reply = r.reply.trimmingCharacters(in: .whitespacesAndNewlines)
        if var a = r.action {
            a.name = a.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: #"[\s-]+"#, with: "_", options: .regularExpression)
            r.action = ["", "null", "nil", "none", "nessuna", "niente", "no", "rispondi", "chat", "parla"].contains(a.name) ? nil : a
            if let a = r.action, !actions.contains(where: { $0.0 == a.name }) { return (Reply(reply: nonCapito), .rotta("l'azione \"\(a.name.prefix(30))\" non esiste")) }
        }
        // "action" citata in una frase non e' un pezzo di risposta
        if sembraJSON(r.reply.replacingOccurrences(of: "\"action\"", with: "action")) { return (Reply(reply: nonCapito), .rotta("dentro \"reply\" c'e' altro JSON")) }
        return r.reply.isEmpty && r.action == nil ? nil : (r, come)
    }
    /// JSON, o un suo pezzo. Un esempio di codice dentro una frase non lo e'.
    static func sembraJSON(_ s: String) -> Bool {
        s.range(of: #"^\s*(?:```(?:json)?\s*)?[\{\[]\s*(?:\\?["“'\{\}\[\]]|$)|\\?["“'](?:reply|capito|action)\\?["”']\s*:|"name"\s*:\s*"[a-z]+_[a-z_]+""#, options: .regularExpression) != nil
    }

    private struct Valore: Decodable {
        var testo: String?
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let s = try? c.decode(String.self) { testo = s } else if let b = try? c.decode(Bool.self) { testo = b ? "on" : "off" }
            else if let n = try? c.decode(Int.self) { testo = String(n) } else if let x = try? c.decode(Double.self) { testo = String(x) }
        }
    }
    private struct AzioneLarga: Decodable {
        var a: Action?
        enum K: String, CodingKey { case name, channel, topic, field, value }
        init(from d: Decoder) throws {
            if let s = try? d.singleValueContainer().decode(String.self) { a = Action(name: s); return }
            guard let c = try? d.container(keyedBy: K.self) else { return }
            func v(_ k: K) -> String? { (try? c.decodeIfPresent(Valore.self, forKey: k))?.testo }
            if let n = v(.name) { a = Action(name: n, channel: v(.channel), topic: v(.topic), field: v(.field), value: v(.value)) }
        }
    }
    private struct RispostaLarga: Decodable { var reply: Valore?, action: AzioneLarga?, name: Valore? }
    private static func senzaVirgole(_ s: String) -> String { s.replacingOccurrences(of: #",\s*([\}\]])"#, with: "$1", options: .regularExpression) }
    private static func larga(_ t: String) -> Reply? {
        guard let g = t.firstIndex(of: "{"), let z = t.lastIndex(of: "}"), g < z else { return nil }
        let s = senzaVirgole(String(t[g...z])), d = JSONDecoder()
        guard let r = try? d.decode(RispostaLarga.self, from: Data(s.utf8)) else { return nil }
        // l'azione da sola, senza la busta
        let sola = r.reply == nil && r.name != nil ? (try? d.decode(AzioneLarga.self, from: Data(s.utf8)))?.a : nil
        return Reply(reply: r.reply?.testo ?? "", action: r.action?.a ?? sola)
    }

    /// Quello che si scrive al modello la seconda volta: la stessa domanda, e che cosa non andava. In fondo, cosi' la parte gia' letta non si rilegge.
    static func riprova(_ prompt: String, _ errore: String) -> String {
        prompt + "\n\nATTENZIONE: la tua risposta di prima non si poteva usare: \(errore). Rispondi di nuovo allo stesso messaggio con UN solo oggetto JSON completo {\"capito\", \"reply\", \"action\"}, senza altro testo, e senza virgolette dentro le frasi."
    }
    /// Una domanda al modello. Se la risposta non si puo' usare, UN solo secondo tentativo con l'errore davanti; se no lo si dice con parole semplici.
    static func chiedi(_ m: any LLMEngine, system: String, prompt: String) async throws -> (Reply, Lettura) {
        let prima = leggi(try await m.complete(system: system, prompt: prompt))
        guard let e = prima.1.errore else { return prima }
        try Task.checkCancellation()
        if let t = try? await m.complete(system: system, prompt: riprova(prompt, e)) { let s = leggi(t); if s.1.errore == nil { return (s.0, .recuperata) } }
        return (Reply(reply: nonCapito), .rotta(e))
    }

    // MARK: quello che manca

    /// L'indirizzo scritto anche senza https ("wikipedia.org").
    static func indirizzo(_ s: String?) -> URL? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        if let u = LinkReader.links(in: s).first { return u }
        guard s.range(of: #"(?i)^[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}(?:/\S*)?$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://" + s)
    }
    /// Solo i dati senza cui l'app non puo' fare niente: il nome del canale, l'indirizzo, che cosa cambiare. nil = c'e' tutto; se no la domanda da fare.
    /// `detto`: la conversazione. Un nome che nessuno ha scritto l'ha inventato il modello.
    static func manca(_ a: Action, detto: [String]) -> String? {
        func vuoto(_ s: String?) -> Bool {
            let t = ScriptParser.fold(s ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .?!\"'<>[]()_-"))
            return t.isEmpty || ["null", "none", "nil", "string", "nome", "nome del canale", "nome canale", "canale", "nuovo canale", "il mio canale", "da definire", "non specificato", "senza nome", "indirizzo", "url", "link", "valore"].contains(t)
        }
        switch a.name {
        case "nuovo_canale":
            let n = vuoto(a.channel) ? a.topic : a.channel, tutto = detto.joined(separator: " ")
            if vuoto(n) { return "Come vuoi chiamare il canale?" }
            let w = ScriptParser.words(n!), dette = ScriptParser.words(tutto)
            let scegli = tutto.range(of: #"(?i)\b(?:scegli|decidi|inventa|trova|dagli|pensa)\w*\b[^.?!]{0,25}\b(?:tu|nome)\b|\bnome a (?:tua|piacere)\b"#, options: .regularExpression) != nil
            return scegli || w.allSatisfy(dette.contains) ? nil : "Come vuoi chiamare il canale? Se vuoi, scrivi \"scegli tu il nome\"."
        case "apri":
            guard let u = indirizzo(a.value) ?? indirizzo(a.topic), u.host.map({ !$0.hasPrefix("example.") && $0 != "www.example.com" }) == true else { return "Quale pagina apro? Scrivimi l'indirizzo, per esempio wikipedia.org." }
            return nil
        case "imposta":
            let f = ScriptParser.fold(a.field ?? "")
            if vuoto(a.field) { return "Che cosa vuoi cambiare? Per esempio il tono, di che cosa parla il canale o quanti video al giorno." }
            if ["videosperday", "video"].contains(f), a.value?.contains(where: \.isNumber) != true { return "Quanti video al giorno vuoi? Scrivimi un numero." }
            guard vuoto(a.value) else { return nil }
            switch f {
            case "niche", "nicchia": return "Di che cosa deve parlare il canale?"
            case "tone", "tono": return "Che tono vuoi? Per esempio allegro, calmo o serio."
            case "mix", "tipo": return "Vuoi Shorts, video lunghi o tutti e due?"
            case "privacy", "visibilita": return "Chi deve vedere i video? Tutti, solo chi ha il link, o solo tu?"
            default: return "Come lo vuoi? Scrivimelo con parole tue."
            }
        case "impara": return vuoto(a.value) ? "Che cosa vuoi che impari? Scrivilo con parole tue." : nil
        default: return nil
        }
    }

    /// Un video lungo si fa solo se l'ha chiesto lui, adesso o poco prima: il modello ogni tanto lo sceglie da solo.
    static func misura(_ a: Action, detto: [String]) -> Action {
        guard a.name == "crea_lungo", !detto.contains(where: { $0.range(of: #"\b(?:lung\w*|capitol\w*|minut\w*|long|documentari\w*)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }) else { return a }
        var b = a; b.name = "crea_short"; return b
    }

    /// Il JSON e' rotto (di solito virgolette dentro la frase): si riprendono la frase e, se si legge, l'azione. Mai le graffe in chat.
    /// `persa`: la risposta e' tagliata, o c'era un'azione che non si legge.
    static func salva(_ t: String) -> (Reply, persa: Bool)? {
        guard let a = t.range(of: #"^(?:```(?:json)?\s*)?\{\s*(?:"capito"\s*:\s*"[^\n]*?"\s*,\s*)?"reply"\s*:\s*""#, options: .regularExpression) else { return nil }
        let resto = t[a.upperBound...]
        // l'ultima: ".backwards" con le espressioni regolari non vale e darebbe la prima
        var fine: Range<Substring.Index>?, da = resto.startIndex
        while let x = resto.range(of: #""\s*,\s*"action"\s*:"#, options: .regularExpression, range: da..<resto.endIndex) { fine = x; da = x.upperBound }
        var frase = String(fine.map { resto[..<$0.lowerBound] } ?? resto)
        if fine == nil { frase = frase.replacingOccurrences(of: #""?\s*\}?\s*(?:```)?\s*$"#, with: "", options: .regularExpression) }
        frase = frase.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\\"", with: "\"").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !frase.isEmpty else { return nil }
        var azione: Action?
        if let fine, let g = resto[fine.upperBound...].firstIndex(of: "{"), let z = resto.lastIndex(of: "}"), g < z {
            // l'ultima graffa chiude la risposta, quella prima l'azione; se manca una delle due si prova anche cosi'
            for fino in [resto[g...z].dropLast(), resto[g...z]] where azione == nil { azione = (try? JSONDecoder().decode(AzioneLarga.self, from: Data(senzaVirgole(String(fino)).utf8)))?.a }
        }
        let nulla = fine.map { resto[$0.upperBound...].range(of: #"^\s*(?:null|\{\s*\})"#, options: .regularExpression) != nil } ?? (t.range(of: #"\}\s*(?:```)?$"#, options: .regularExpression) != nil)
        return (Reply(reply: String(frase.prefix(1200)), action: azione), azione == nil && !nulla)
    }

    /// Verbi che chiedono un video: parole intere ("creato" e "rifai" non c'entrano).
    private static let fare = #"\b(?:fai|fare|fammi|fammelo|facciamo|facciamone|farmi|faresti|fate|crea|creami|creare|creiamo|crei|prepara|preparami|preparare|prepariamo|prepari|genera|generami|generare|realizza|realizzare|realizziamo|rifammi|voglio|vorrei|dammi|mi serve|ci serve|nuovo video)\b"#

    /// La richiesta senza "cerca sul web" in fondo. nil = non l'ha chiesto cosi'.
    static func senzaWeb(_ text: String) -> String? {
        guard let r = text.range(of: #"[\s,.;:(]+(?:(?:e|ma|prima|anche|poi|però) )*(?:cerca|cercando|cercal[oaie]|guarda|guardando)(?: (?:anche|pure|bene|le fonti|la spiegazione|le informazioni))* (?:sul web|nel web|su internet|online|in rete|su altri siti)[\s.!)]*$"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let s = String(text[..<r.lowerBound])
        return s.isEmpty ? nil : s
    }

    /// Comandi riconosciuti senza AI (sempre affidabili): "fai uno short", "video lungo su…", "pubblica", "stato"…
    static func quickIntent(_ text: String) -> Action? {
        // "fai uno short su..., cerca sul web": e' un video, e le fonti si cercano anche sugli altri siti
        if let s = senzaWeb(text) { if let a = quickIntent(s), a.name.hasPrefix("crea_") { return a } }
        let t = text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT"))
        func has(_ words: String...) -> Bool { words.contains { t.contains($0) } }
        let topic = extractTopic(text)
        // prima di tutto, cosi' le parole del titolo non lo fanno sembrare un altro comando
        if OrdineChiaro.vuoleOnline(text) { return Action(name: "pubblica") }      // chi la esegue distingue "adesso" da "domani alle 18"
        if let a = Storie.azione(text) { return a }
        if has("cerca su internet", "cerca online", "cerca sul web", "cercami", "googla", "cerca in rete", "cerca su google") || t.hasPrefix("cerca ") {
            var q = text
            for k in ["cerca su internet", "cerca online", "cerca sul web", "cercami", "googla", "cerca in rete", "cerca su google", "cerca"] {
                if let r = q.range(of: k, options: .caseInsensitive) { q.removeSubrange(r); break }
            }
            q = q.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            return Action(name: "cerca", topic: q.isEmpty ? nil : q)
        }
        if has("calendario", "programma la settimana", "pianifica", "organizza la settimana", "piano editoriale", "programmazione") {
            return Action(name: "calendario", channel: channelName(text))
        }
        if has("orari", "a che ora", "quando pubblic", "che ora") { return Action(name: "orari", channel: channelName(text)) }
        if has("copertina", "banner") { return Action(name: "copertina", channel: channelName(text)) }
        if has("descrizione del canale", "aggiorna il canale", "parole chiave", " seo", "sistema il canale", "migliora il canale") {
            return Action(name: "aggiorna_canale", channel: channelName(text))
        }
        if has("collega", "connetti", "accedi a youtube", "login") && !has("telefono", "pc", "mac", "cavo") {
            return Action(name: "collega", channel: channelName(text))
        }
        if has("nuovo canale", "crea un canale", "apri un canale", "fai un canale") && !has("canale ai", "canale sull'ai", "canale di intelligenza", "canale intelligenza") {
            return Action(name: "nuovo_canale", channel: quotedOrCalled(text), value: text)
        }
        if has("tendenz", "piu' visti", "più visti", "top video", "video top", "cosa va forte", "virali") { return Action(name: "tendenze") }
        if has("statistic", "visualizzazioni", "quante view", "come vanno") { return Action(name: "statistiche") }
        if has("mostra", "fammi vedere", "fai vedere", "ultimi video", "fammeli vedere") { return Action(name: "mostra") }
        // "hai creato il video?", "quanti video fai?": sono domande
        let wantsMaking = !OrdineChiaro.domanda(text) && (ScriptParser.find(fare, in: t) != nil || OrdineChiaro.comincia(text, #"(?:un|uno|una|un altro) (?:video|shorts?|puntata)\b"#))
        if wantsMaking && has("lungo", "lunghi", "capitoli", "spiegato bene", "minuti") { return Action(name: "crea_lungo", topic: topic) }
        if wantsMaking && has("short", "breve", "corto", "video") && !has("canale") { return Action(name: "crea_short", topic: topic) }
        if let acceso = OrdineChiaro.autopilota(text) { return Action(name: "autopilota", value: acceso ? "on" : "off") }
        if has("canale ai", "canale sull'ai", "canale di intelligenza", "canale intelligenza") && has("crea", "fai", "nuovo", "apri") {
            return Action(name: "nuovo_canale_ai")
        }
        if has("addestra", "allena", "training") { return Action(name: "addestra") }
        if has("stato", "cosa stai facendo", "a che punto") { return Action(name: "stato") }
        return nil
    }

    /// Nome del canale citato nel messaggio ("…di AI Spiegata", "…per Cucina Lampo"): lo risolve ChatStore sui canali veri.
    static func channelName(_ text: String) -> String? {
        for key in [" di ", " per ", " del canale ", " canale "] {
            if let r = text.range(of: key, options: [.caseInsensitive, .backwards]) {
                let s = String(text[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                if !s.isEmpty, s.split(separator: " ").count <= 4 { return s }
            }
        }
        return nil
    }

    /// "…si chiama Cucina Lampo, …" o "…canale \"Cucina Lampo\"" -> "Cucina Lampo"
    static func quotedOrCalled(_ text: String) -> String? {
        if let m = text.range(of: #"["“«]([^"”»]{2,40})["”»]"#, options: .regularExpression) {
            return String(text[m]).trimmingCharacters(in: CharacterSet(charactersIn: "\"“”«» "))
        }
        for key in ["si chiama ", "chiamato ", "chiamalo ", "nome "] {
            if let r = text.range(of: key, options: .caseInsensitive) {
                let rest = text[r.upperBound...].prefix { !",.;:!?\n".contains($0) }
                let name = rest.split(separator: " ").prefix(4).joined(separator: " ")
                if !name.isEmpty { return name }
            }
        }
        return nil
    }

    /// "fammi un video lungo su come funziona ChatGPT" -> "come funziona ChatGPT"
    static func extractTopic(_ text: String) -> String? {
        for key in [" sull'", " sullo ", " sulla ", " sulle ", " sugli ", " sui ", " sul ", " su ", " riguardo ", " di come ", " che spiega "] {
            if let r = text.range(of: key, options: [.caseInsensitive, .backwards]) {
                var s = String(text[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                if key == " di come " { s = "Come " + s }
                if key == " sull'" { s = "L'" + s }
                if s.split(separator: " ").count >= 1, s.count >= 3 { return s.prefix(1).uppercased() + s.dropFirst() }
            }
        }
        return nil
    }
}

/// Gli ordini che contano davvero (mettere online, accendere l'autopilota, rifare) valgono solo detti come ordini: verbo
/// all'imperativo, in testa alla frase, senza "?", "non", "se", "prima di". "Hai pubblicato qualcosa?" non pubblica niente.
enum OrdineChiaro {
    private static let inizio = #"^(?:(?:ok|okay|si'?|va bene|perfetto|benissimo|bene|bello|bellissimo|dai|allora|e|poi|ora|adesso|subito|ciao|grazie|per favore|per piacere)[ ,.!:]+)*"#
    private static let ora = #"(?:alle|per le|verso le|ore)(?: ore)? ?\d{1,2}(?:[.:]\d{2})?\b"#
    private static let giorno = #"(?:(?:il |per |di )?(?:oggi|stasera|stamattina|domattina|dopodomani|domani|(?:luned|marted|mercoled|gioved|venerd)i'?|sabato|domenica|\d{1,2} (?:gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre))(?![a-z])(?: (?:prossim[oa]|mattina|pomeriggio|sera))*)"#
    private static let dubbio = #"\?|\b(?:non|se|quando|prima (?:di|che)|dopo (?:che|aver)|appena|finche|aspetta|invece di|senza|mai|niente|nessun[oa]?)\b"#
    private static let online = #"(?:pubblica(?:lo|la)?|carica(?:lo|la)|carica(?=.* (?:su youtube|online)\b)|carica(?=$| (?:il |lo |l')(?:video|shorts?|ultimo)\b)|(?:metti|manda)l[oa] (?:su youtube|online)|(?:metti|manda) online)\b"#
    private static let daCapo = #"(?:rifai|rifa|rifacciamo|rigenera|rigira)(?: (?:da capo|di nuovo|ancora))? (?=(?:il |lo |la |l'|quest[oa] |quel |quell[oa] |quell')?(?:mio |nostro )?(?:ultim[oa]\b|video\b|shorts?\b|puntata\b|storia\b|quello\b))"#

    private static func piega(_ s: String) -> String {
        ScriptParser.fold(s).replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    private static func c(_ p: String, _ t: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
    static func comincia(_ s: String, _ p: String) -> Bool { c(inizio + "(?:\(p))", piega(s)) }
    static func dubbia(_ s: String) -> Bool { c(dubbio, piega(s)) }
    /// Chiede o racconta qualcosa: comincia come una domanda.
    static func domanda(_ s: String) -> Bool { comincia(s, #"(?:hai|avete|abbiamo|ho|come|quant[ieoa]|perche|quando|cosa|che|chi|dove|qual|quale|quali|si puo|e' possibile|secondo te)\b"#) }

    /// Parole che rimandano, negano o mettono una condizione, ovunque siano nella frase: con una di queste non si carica subito.
    private static let freni = #"\b(?:non|no|aspett\w*|attend\w*|prima|quando|dopo|finche|appena|se|mai|evita|dopodomani|domani|domattina|stasera|stanotte|lunedi|martedi|mercoledi|giovedi|venerdi|sabato|domenica|piu'? tardi|poi|ancora|forse|alle \d+|(?:tra|fra) (?:un|una|poco|qualche|\d+)|ferm[oa]|annulla)\b"#
    private static let altrove = #"\b(?:facebook|instagram|tiktok|twitter|linkedin|telegram|whatsapp|blog|sito|articolo|post|commento|foto)\b"#
    /// Dopo il verbo: niente, oppure qualcosa che indica un video ("la pubblica amministrazione" non lo e').
    private static let unVideo = #"(?=$|[ ]?[.,;:!…\n()]|\s+(?:l'|il |lo |la |i |gli |le |quest|quell|tutt|su |sul |online|on line|youtube|video|short|ultim|ora|adesso|subito|pure|anche|per favore|per piacere|grazie|\d))"#

    /// L'UNICA regola del consenso: true = mettilo online ADESSO. Serve un ordine all'inizio della frase, detto con parole tue, senza domande,
    /// dubbi, rinvii o altri siti. Nel dubbio e' no: la chat mostra l'anteprima e un "si'" (o il tasto Pubblica) e' una conferma chiara.
    static func pubblica(_ s: String) -> Bool {
        let t = piega(s)
        return vuoleOnline(s) && !c(freni, t) && c(inizio + online + unVideo, t)
    }
    /// Chiede di pubblicare, magari a un'altra ora ("domani pubblica il video sui ricci"): da sola questa porta solo all'anteprima, mai al caricamento.
    static func vuoleOnline(_ s: String) -> Bool {
        let t = piega(s), testa = inizio + "(?:(?:\(giorno)|\(ora))[ ,:]+)*\(online)"
        return c(testa + #"(?:"# + unVideo + #"|(?= (?:\#(giorno)|\#(ora)|tra |fra |la prossima |settimana |piu'? tardi|in serata|dopo )))"#, t) && !c(dubbio, t) && !c(altrove, t)
            && !c(testa + #" (?:un|uno|una|un altro|\d+|due|tre|quattro|cinque) "#, t)                       // "pubblica un video su Naruto": prima va fatto
            && !c(#"(?:,| e| poi) (?:poi )?(?:fai|fammi|facciamo|crea|prepara|genera)\b"#, t)
    }
    /// true = accendi, false = spegni, nil = non l'ha ordinato.
    static func autopilota(_ s: String) -> Bool? {
        let t = piega(s), pilota = #"(?: (?:pure|subito|di nuovo))? ?(?:l'|il |con l'|all'|in )?(?:autopilota|pilota automatico)\b"#
        guard !c(dubbio, t) else { return nil }
        if c(inizio + #"(?:avvia|accendi|attiva|riaccendi|riavvia|riattiva|lancia|fa(?:i|cciamo)? (?:ri)?partire|metti)"# + pilota, t) { return true }
        return c(inizio + #"(?:(?:ferma|fermate|stop|spegni|disattiva|blocca|interrompi|basta|togli)"# + pilota + "|ferma tutto\\b)", t) ? false : nil
    }
    static func rifai(_ s: String) -> Bool { let t = piega(s); return c(inizio + daCapo, t) && !c(dubbio, t) }
    static func ultimo(_ s: String) -> Bool { c(#"\bultim[oa]\b"#, piega(s)) }
    static func diIeri(_ s: String) -> Bool { c(#"\bieri\b"#, piega(s)) }
    /// Un momento detto in un modo che non si traduce in una data ("fra due ore"): si chiede, non si indovina.
    static func vago(_ s: String) -> Bool {
        c(#"\b(?:tra|fra) (?:un'?|una|due|tre|quattro|cinque|sei|poco|qualche|mezz'?|\d+) ?(?:minut|or[ae]|giorn|settiman|mes|$)|\b(?:tra|fra) poco\b|\b(?:prossima settimana|settimana prossima|fine settimana|weekend|stanotte|piu tardi|domattina|stamattina|in serata|dopo (?:cena|pranzo))\b"#, piega(s).replacingOccurrences(of: "piu' ", with: "piu "))
    }

    private static let riempitivi: Set<String> = Set("ultimo ultima video short shorts puntata storia nuovo nuova pronto pronta fatto fatta finito finita subito adesso ora oggi stasera gia pure bene cosi com mio mia nostro nostra canale favore piacere grazie ieri capo ancora youtube online tardi sull dell nell all dall".split(separator: " ").map(String.init))
        .union(ScriptParser.stopWords.subtracting(["tutto", "tutti", "tutta", "tutte", "ogni"]))
    /// Di quale video parla: le parole che restano tolti l'ordine, il giorno e quelle di servizio. Vuoto = non ne nomina uno.
    static func quale(_ s: String) -> [String] {
        var t = piega(s)
        for p in [inizio + "(?:(?:\(giorno)|\(ora))[ ,:]+)*(?:\(online)|\(daCapo))", #"\b(?:su youtube|online|di nuovo|va bene)\b"#, #"\b(?:a |per |entro )?"# + giorno, ora] { t = t.replacingOccurrences(of: p, with: " ", options: .regularExpression) }
        return ScriptParser.words(t).filter { !riempitivi.contains($0) }
    }
    /// I video che hanno tutte quelle parole nel titolo o nell'argomento.
    static func trova(_ parole: [String], in v: [VideoProject]) -> [VideoProject] {
        guard !parole.isEmpty else { return v }
        let r = v.filter { p in let w = ScriptParser.words(p.youtubeTitle + " " + p.topic); return parole.allSatisfy { x in w.contains { ScriptParser.sameWord(x, $0) } } }
        // lo stesso titolo intero vince su uno piu' lungo
        let pari = r.filter { Set(quale("pubblica " + $0.youtubeTitle)) == Set(parole) }
        return pari.count == 1 ? pari : r
    }
}
