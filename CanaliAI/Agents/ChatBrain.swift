import Foundation

/// La chat con l'AI sul telefono: tu scrivi come a una persona, lei risponde e, se serve, fa un'azione
/// nell'app (crea uno Short o un video lungo, lo pubblica, cambia le regole di un canale, impara una lezione…).
/// Il modello risponde in JSON {"reply": "...", "action": {...}}. Se non risponde bene (o non c'e' il modello),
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
        ("pubblica", "carica su YouTube l'ultimo video pronto (channel facoltativo)"),
        ("mostra", "mostra in chat gli ultimi video"),
        ("stato", "cosa sta facendo l'app, video pronti e pubblicati"),
        ("tendenze", "guarda su YouTube i video piu' visti del mese nella nicchia del canale (channel facoltativo)"),
        ("statistiche", "legge da YouTube le visualizzazioni e dice cosa funziona"),
        ("impara", "salva una lezione nella memoria del canale (channel, value = la lezione): usala quando l'utente dice cosa non gli piace o cosa vuole"),
        ("imposta", "cambia una regola del canale (channel, field: niche | tone | mix | videosPerDay | autopilot | privacy, value)"),
        ("autopilota", "avvia o ferma l'autopilota (value: on | off)"),
        ("nuovo_canale_ai", "crea il canale pronto AI Spiegata"),
        ("addestra", "prepara i dati per addestrare il modello sul PC"),
    ]

    static func system(state: String) -> String {
        """
        Sei l'assistente dell'app CanaliAI sull'iPhone dell'utente. Parli in italiano, in modo breve, chiaro e amichevole.
        Gestisci i canali YouTube dell'utente: crei video 3D con voce sintetica (Shorts e video lunghi), li pubblichi,
        impari dai suoi gusti e dalle statistiche. Non inventi numeri: usi solo lo STATO qui sotto.
        Rispondi SOLO con un oggetto JSON: {"reply": "testo per l'utente", "action": null oppure {"name": "...", ...}}.
        Azioni disponibili:
        \(actions.map { "- \($0.0): \($0.1)" }.joined(separator: "\n"))
        Fai un'azione solo se l'utente la chiede (o se dice cosa non gli piace: allora "impara").
        Esempi:
        Utente: fammi un video lungo su come funziona ChatGPT
        {"reply": "Ci penso io: scaletta, capitoli e 3D. Te lo mando qui appena e' pronto.", "action": {"name": "crea_lungo", "channel": "AI Spiegata", "topic": "Come funziona ChatGPT"}}
        Utente: i ganci sono troppo lenti
        {"reply": "Ricevuto: da ora apro con la frase piu' forte nei primi due secondi.", "action": {"name": "impara", "channel": "AI Spiegata", "value": "Il gancio deve colpire nei primi due secondi: apri con il fatto piu' sorprendente."}}
        Utente: ciao come va?
        {"reply": "Tutto bene! Vuoi che prepari uno Short o un video lungo?", "action": null}

        STATO DELL'APP:
        \(state)
        """
    }

    static func prompt(history: [(Bool, String)], message: String) -> String {
        let past = history.suffix(6).map { ($0.0 ? "Utente: " : "Assistente: ") + $0.1.prefix(300) }.joined(separator: "\n")
        return (past.isEmpty ? "" : "Conversazione finora:\n\(past)\n\n") + "Utente: \(message)"
    }

    /// Risposta del modello -> Reply. Se non e' JSON, il testo stesso e' la risposta.
    static func parse(_ text: String) -> Reply {
        if let r = try? JSONExtract.object(Reply.self, from: text), !r.reply.trimmingCharacters(in: .whitespaces).isEmpty {
            var r = r
            if let a = r.action, !actions.contains(where: { $0.0 == a.name }) { r.action = nil }
            return r
        }
        var t = text
        if let r = t.range(of: "</think>") { t = String(t[r.upperBound...]) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return Reply(reply: t.isEmpty ? "Non ho capito bene: puoi ripetere?" : String(t.prefix(1200)))
    }

    /// Comandi riconosciuti senza AI (sempre affidabili): "fai uno short", "video lungo su…", "pubblica", "stato"…
    static func quickIntent(_ text: String) -> Action? {
        let t = text.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT"))
        func has(_ words: String...) -> Bool { words.contains { t.contains($0) } }
        let topic = extractTopic(text)
        if has("tendenz", "piu' visti", "più visti", "top video", "video top", "cosa va forte", "virali") { return Action(name: "tendenze") }
        if has("statistic", "visualizzazioni", "quante view", "come vanno") { return Action(name: "statistiche") }
        if has("mostra", "fammi vedere", "ultimi video", "fammeli vedere") { return Action(name: "mostra") }
        let wantsMaking = has("fai", "crea", "prepara", "genera", "fammi", "realizza", "nuovo video", "un video")
        if wantsMaking && has("lungo", "lunghi", "capitoli", "spiegato bene", "minuti") { return Action(name: "crea_lungo", topic: topic) }
        if wantsMaking && has("short", "breve", "corto", "video") && !has("canale") { return Action(name: "crea_short", topic: topic) }
        if has("pubblica", "carica su youtube", "caricalo", "pubblicalo", "mettilo su youtube") { return Action(name: "pubblica") }
        if has("ferma l'autopilota", "stop autopilota", "spegni autopilota", "ferma tutto") { return Action(name: "autopilota", value: "off") }
        if has("autopilota") { return Action(name: "autopilota", value: "on") }
        if has("canale ai", "canale sull'ai", "canale di intelligenza", "canale intelligenza") && has("crea", "fai", "nuovo", "apri") {
            return Action(name: "nuovo_canale_ai")
        }
        if has("addestra", "allena", "training") { return Action(name: "addestra") }
        if has("stato", "cosa stai facendo", "a che punto") { return Action(name: "stato") }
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
