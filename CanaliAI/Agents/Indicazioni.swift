import Foundation

/// Le richieste dell'utente per un video: si leggono dal messaggio, si danno al modello e poi si CONTROLLANO sul copione.
/// Frasi obbligatorie, divieti e durata non si affidano al modello: li sistema l'app.
extension Indicazioni {
    private static let apri = "[\"\u{201C}\u{201D}«]", chiudi = "[\"\u{201C}\u{201D}»]"

    /// Legge le richieste e restituisce anche il testo rimasto (da cui si ricava l'argomento).
    /// Una parola come "evita" o "tono" e' una richiesta solo dove si puo' dare un ordine: all'inizio, dopo la punteggiatura, dopo "e/ma/con".
    /// Dentro "su come si evita la carie" e' l'argomento, e resta li'.
    static func leggi(_ messaggio: String) -> (Indicazioni, resto: String) {
        let messaggio = RichiestaDetta.senzaCortesia(messaggio)
        let u = RichiestaDetta.senzaUscita(messaggio.replacingOccurrences(of: "\u{2019}", with: "'"))
        var i = Indicazioni(uscita: u.quando), t = u.resto, libere: [String] = [], t0 = t
        /// `salvo`: quello che si riconosce ma non e' una frase da dire ("chiudi con una domanda"): resta dov'e', e' una richiesta per chi scrive.
        func prendi(_ modello: String, tieni: Int? = nil, salvo: ([String]) -> Bool = { _ in false }) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: modello, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let r = Range(m.range, in: t) else { return nil }
            let g = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
            if salvo(g) { return nil }
            t.replaceSubrange(r, with: (tieni.map { g[$0] } ?? "") + " ")
            return g
        }
        // "di 70 o 80 secondi", "fra 60 e 90 secondi": una misura larga, non un numero da rispettare
        let largo = "(\\d{1,3})\\s*(?:o|a|e|-|–|/)\\s*(\\d{1,3})\\s*(secondi|sec|minuti|min)\\b", unisce = "\\s+(?:(?:di|da|lungo|lunga|sui|circa|tra|fra|tra i|fra i|dai|che duri|che dura)\\s+)+"
        if let g = prendi("(\\b(?:video(?: lungo| corto)?|shorts?|puntata|lungo|fallo|falla))" + unisce + largo, tieni: 1) ?? prendi("()" + unisce + largo + "(?=\\s*(?:$|[,.;:!\\n]|(?:e|con|su|sul\\w*|sui|sugli)\\b))") {
            i.circa = (Int(g[3]) ?? 0) * (g[4].lowercased().hasPrefix("m") ? 60 : 1); libere.append("Può durare \(g[2]) o \(g[3]) \(g[4].lowercased())")
        }
        // argomento che e' gia' una frase ("su come…", "su cosa…"): dentro ci sono verbi suoi, si taglia solo alla punteggiatura
        let frase = t.range(of: #"\b(?:su|di|spiega|racconta|:)\s+(?:come|cosa|che cosa|chi|perch[eé]'?|quando|quanto|dove|se|un[ao]? \p{L}+ (?:senza|che))\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        let forte = "(?:^|[,;.:]\\s*(?:(?:e|ma|poi|pero')\\s+)?|\\n\\s*)"
        let ordine = frase ? forte : "(?:^|[,;.:]\\s*(?:(?:e|ma|poi|pero')\\s+)?|\\s+(?:e|ma|poi)\\s+|\\n\\s*)"
        let spazio = "(?:^|[\\s,;.])(?:e\\s+)?"                                  // basta uno spazio solo dove dopo ci sono le virgolette
        let citata = "[^\\d,;\"\u{201C}\u{201D}«»]{0,25}\(apri)([^\"\u{201C}\u{201D}«»]{2,300})\(chiudi)"
        if let g = prendi(spazio + "(?:apri|inizia|comincia|prima frase)\\b" + citata) { i.inizio = pulita(g[1]) }
        if let g = prendi(spazio + "(?:chiudi|finisci|termina|concludi|ultima frase)\\b" + citata) { i.fine = pulita(g[1]) }
        while let g = prendi("(?:\(spazio)(?:di'|dì|dica|devi dire|deve dire|dovrai dire|metti|includi|inserisci|usa|(?:con )?la frase|frase obbligatoria)|\(ordine)(?:di|con))(?=[\\s:])" + citata) {
            i.frasi = (i.frasi ?? []) + [pulita(g[1])]
        }
        // senza virgolette: solo dopo i due punti, o "chiudi/inizia con"
        // "con una domanda che incuriosisce", "con un riassunto": dice com'e' la frase, non quale
        func descritta(_ g: [String]) -> Bool {
            g[1].range(of: #"^(?:(?:un|uno|una|un'|il|lo|la|l'|le|i|qualche)\s*)(?:\p{L}+ )?(?:domanda|gancio|frase|esempio|curiosit\S*|battuta|riassunto|riepilogo|sintesi|saluto|invito|scena|immagin\S*|figur\S*|fatt\S+|numero|dato|risposta|conclusione|morale|consiglio|dubbio|mistero|problema|sorpresa|colpo|confronto|paragone|spiegazione|definizione|storia|aneddoto|parte|cosa|punto|momento|inquadratura|vista|schema|disegno)\b(?!\s*[:"])"#, options: [.regularExpression, .caseInsensitive]) != nil
        }
        let verbi = "evita|non|niente|senza|chiudi|finisci|termina|apri|inizia|comincia|metti|usa|con|di'|tono|parla|spiega"
        let libera = "([^,;.\"]{3,160}?)(?=\\s+e\\s+(?:\(verbi))\\b|[,;.]|$)"
        if let g = prendi(ordine + "(?:chiudi|finisci|termina|concludi)\\s+(?:con|dicendo)\\b(?:\\s+la frase)?\\s*:?\\s*" + libera, salvo: descritta) { i.fine = i.fine ?? pulita(g[1]) }
        if let g = prendi(ordine + "(?:apri|inizia|comincia)\\s+(?:con|dicendo)\\b(?:\\s+la frase)?\\s*:?\\s*" + libera, salvo: descritta) { i.inizio = i.inizio ?? pulita(g[1]) }
        while let g = prendi("(?:\(spazio)(?:con la frase|di'|devi dire|deve dire)|\(ordine)(?:metti la frase|frase obbligatoria))\\s*:\\s*" + libera) { i.frasi = (i.frasi ?? []) + [pulita(g[1])] }
        // divieti
        let da = "(?:di |del |della |dei |delle |degli |dell'|il |lo |la |i |gli |le |l')?"
        let nega = "(?:evita(?:ndo)?(?: di (?:parlare|nominare|citare|dire|usare)(?: di)?)?|(?:non|senza) (?:mai )?(?:parlare|nominare|citare|dire|usare|menzionare)(?: mai)?|non (?:voglio|metterci|mettere))"
        let cosa = "\\s+(?:di |del |della |dei |delle |degli |dell')?([^,.;:]{2,80}?)(?=\\s+e\\s+(?:\(verbi)|fai|fallo)\\b|\\s+ma\\s|[,.;:]|$)"
        // "senza paroloni", "non usare termini tecnici", "evita di correre": e' il modo, non un argomento da non nominare
        func modo(_ g: [String]) -> Bool {
            g[1].range(of: #"^(?:troppi? |troppe |tante |tanti )?(?:paroloni|tecnicismi|gergo|(?:parole|termini|frasi|concetti|spiegazioni)\s+(?:troppo |molto |poco |cosi' )?(?:difficil|complicat|complicat|tecnic|lung|compless|vuot|inutil|astratt|strani?)\S*|giri di parole|fretta|saltare\b.*|correre\b.*|dilungar\S*|tagliare\b.*|annoiare\b.*|introduzion\S*|preamboli|saluti|sigla)"#, options: [.regularExpression, .caseInsensitive]) != nil
        }
        func vieta(_ g: [String]) {
            if modo(g) { libere.append(g[0]); return }
            let voci = g[1].components(separatedBy: CharacterSet(charactersIn: "/")).flatMap { $0.components(separatedBy: " e ") }.flatMap { $0.components(separatedBy: " o ") }
            i.evita = (i.evita ?? []) + voci.map { divieto($0) }.filter { !$0.isEmpty }
        }
        if !frase { while let g = prendi("\\s+(?:evitando(?: di parlare di)?|senza (?:mai )?(?:parlare|nominare|citare|menzionare))" + cosa) { vieta(g) } }
        while let g = prendi(ordine + nega + cosa) { vieta(g) }
        while let g = prendi(ordine + "(?:niente|nessun[ao]?|senza)" + cosa.replacingOccurrences(of: "(?:di |del |della |dei |delle |degli |dell')?", with: da)) { vieta(g) }
        let qui = frase ? forte : "(?:\(ordine)|\\s+)"
        if let g = prendi("(?:\(qui)(?:con|usa|in)(?: un)?|\(ordine)) ?tono (?:di voce )?([^,.;:\"]{3,60}?)(?=\\s+e\\s+(?:\(verbi))\\b|\\s+(?:e\\s+)?(?:evita|senza|non|di \\d|su|sull'|sul|sulla|sui)\\b|[,.;:]|$)") { i.tono = g[1].trimmingCharacters(in: .whitespaces) }
        // durata: accanto a video/short, dopo la punteggiatura, o "di/da/massimo…" in fondo. "In 5 minuti" dentro l'argomento no
        let tempo = "(?:(\\d{1,3})\\s*(secondi|sec|minuti|minuto|min)|(un minuto e mezzo)|(mezzo minuto)|(un minuto))\\b", circa = "(?:circa |massimo |max |al massimo |lungo |non piu' di )*"
        let nome = "(\\b(?:video(?: lungo| corto)?|shorts?|puntata|lungo|uno|falla|fallo|fammelo))\\s+"
        let coda = "(?=\\s*(?:$|[,.;:]|(?:e|per|entro|con|ma)\\b))"
        if let g = prendi(nome + "(?:di |da |in |lungo |che duri )?" + circa + tempo, tieni: 1) ?? prendi("()" + forte + "(?:di |da |in |dura |durata (?:di )?|deve durare |lungo )?" + circa + tempo) ?? prendi("()\\s(?:di |da |lungo |durata (?:di )?)" + circa + tempo + coda) ?? prendi("()\\s(?:massimo |max |circa )" + tempo + coda) {
            if let n = Int(g[2]), n > 0 { i.secondi = g[3].lowercased().hasPrefix("m") ? n * 60 : n } else if !g[4].isEmpty { i.secondi = 90 } else if !g[5].isEmpty { i.secondi = 30 } else if !g[6].isEmpty { i.secondi = 60 }
        }
        // un pezzo in fondo che pare un ordine e non e' stato capito: si dice, non si lascia nell'argomento
        let d = RichiestaDetta.dividi(t)
        t = d.ordine; libere = d.richieste + libere.compactMap(RichiestaDetta.ripulita)
        while let g = prendi((frase ? "[,;]\\s*(?:(?:e|ma|poi)\\s+)?" : "(?:[,;]\\s*(?:(?:e|ma|poi)\\s+)?|\\s+(?:e|ma)\\s+|\\s+(?=con (?:la |una )?(?:voce|musica|copertina)))") + "((?:non|niente|senza|metti|mettici|usa|chiudi|finisci|inizia|parla|evita|voce|musica|con (?:la |una |un |il )?(?:voce|musica|frase|titolo|copertina)|piu'|meno|fallo|falla|deve|voglio)\\b[^,;]{2,120})$") { libere.insert(pulita(g[1]), at: 0) }
        // quello che chi scrive non puo' fare (musica, voce, copertina, pubblicare) si dice; il resto gli arriva con le tue parole
        for r in libere { if Self.nonDiChiScrive(r) { i.nonCapite = (i.nonCapite ?? []) + [t0.range(of: r, options: .caseInsensitive).map { String(t0[$0]) } ?? r] } else if !RichiestaDetta.chiusure(r).isEmpty { i.chiusure = (i.chiusure ?? []) + [r] } else if i.richieste?.contains(r) != true { i.richieste = Array(((i.richieste ?? []) + [r]).prefix(8)) } }
        i.circa = i.circa ?? (i.richieste ?? []).lazy.compactMap(Self.quantoLargo).first
        t = ScriptParser.replace(#"\s+"#, in: t, with: " ")
        t = ScriptParser.replace(#"\s+([:,.;])"#, in: t, with: "$1")
        t = ScriptParser.replace(#"(?:\s|,|;|:|\.|\b(?:e|con|ma)\b(?=\s*$))+$"#, in: t, with: "").trimmingCharacters(in: .whitespaces)
        // argomento rimasto vuoto ("cosa", "come si"): erano parole sue, la frase resta intera
        let tutto = argomento(messaggio)
        i.argomento = argomento(t) ?? d.argomento.map { senzaOrdini($0) }
        if let a = tutto, !ScriptParser.content(a).isEmpty, ScriptParser.content(i.argomento ?? "").isEmpty { return (Indicazioni(argomento: a, uscita: u.quando), messaggio) }
        return (i, t)
    }
    private static func nonDiChiScrive(_ r: String) -> Bool {
        let t = ScriptParser.fold(r)
        if daVedere(r) { return false }
        return t.range(of: #"\b(?:musica|musichetta|sottofondo|canzone|copertina|miniatura)\b|(?<!a )\bvoce\b|^(?:pubblica|carica|programma)(?:lo|la)?\b"#, options: .regularExpression) != nil
    }
    private static let vedere = #"\b(?:fai(?:mi|ci)? vedere|fammi vedere|facci vedere|far vedere|mostra(?:mi|ci|lo|la|re|ndo)?|si (?:veda|vedano|deve vedere|devono vedere)|voglio vedere|vorrei vedere|disegna|inquadra|illustra|anima)\b"#
    private static func daVedere(_ r: String) -> Bool { ScriptParser.fold(r).range(of: vedere, options: .regularExpression) != nil }
    /// "anche se dura 70 o 80 secondi", "puo' durare un minuto e mezzo" -> i secondi, quelli piu' lunghi.
    private static func quantoLargo(_ r: String) -> Int? {
        let t = ScriptParser.fold(r)
        guard let re = try? NSRegularExpression(pattern: #"\b(?:dura|duri|durare|durata|lung[oa]|arriva|arrivare|supera|superare|viene|di|circa|sui)\b[^.;!?\d]{0,25}(?:(\d{1,3})\s*(?:o|a|e|-|–|/)\s*)?(?:(\d{1,3})\s*(secondi|sec|minuti|minuto|min)|(un minuto e mezzo)|(un minuto))\b"#), let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        func g(_ k: Int) -> String? { Range(m.range(at: k), in: t).map { String(t[$0]) } }
        if let n = g(2).flatMap({ Int($0) }), n > 0 { return g(3)?.hasPrefix("m") == true ? n * 60 : n }
        return g(4) != nil ? 90 : 60
    }
    /// Le richieste che parlano di quello che si deve vedere: servono anche a chi sceglie i passi e le figure.
    var figure: [String] { (richieste ?? []).filter(Self.daVedere) }

    private static func pulita(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}«»\n\t:")) }
    /// "mai la parola felino" -> "felino"
    static func divieto(_ s: String) -> String {
        pulita(ScriptParser.replace(#"^\s*(?:mai\s+|di\s+|anche\s+)*(?:(?:la|le|il|i|l')\s*)?(?:(?:parol[ae]|termin[ei]|nom[ei])\s*:?\s+)(?:di\s+)?|^\s*mai\s+"#, in: s, with: ""))
    }


    /// "Perche' la cifratura non basta (Short ShowGamers)" -> senza la nota: formato e canale non sono argomento, e la voce li leggerebbe. `canali` = i nomi dei canali che ci sono.
    /// Una parentesi che spiega ("la fusione (nucleare)", "(short squeeze)") resta.
    static func senzaNote(_ s: String, canali: [String] = []) -> String {
        let s = senzaOrdini(s)
        func unito(_ x: String) -> String { x.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT")).lowercased().filter { $0.isLetter || $0.isNumber } }
        let noti = canali.map(unito).filter { $0.count >= 3 }
        let formati: Set<String> = ["short", "shorts", "video", "lungo", "corto", "breve", "verticale", "orizzontale", "formato", "youtube", "916", "169", "canale", "per", "il", "lo", "uno", "un", "di", "del", "su", "sul", "da", "secondi", "minuti", "sec", "min"], forti: Set<String> = ["short", "shorts", "video", "formato", "canale", "youtube", "verticale", "orizzontale", "916", "169"]
        func nota(_ x: String) -> Bool {
            let tutta = unito(x)
            if noti.contains(tutta) { return true }
            var w = x.split(whereSeparator: { " ,;-–—|·/".contains($0) }).map(String.init)
            guard (1...8).contains(w.count), w.contains(where: { forti.contains(unito($0)) }) else { return false }
            w.removeAll { formati.contains(unito($0)) || Int(unito($0)) != nil }
            let resto = unito(w.joined())
            // quello che avanza deve essere un canale: uno dei tuoi, o un nome scritto come un canale (ShowGamers, @tizio)
            return w.isEmpty || noti.contains(resto) || w.count == 1 && (w[0].hasPrefix("@") || w[0].dropFirst().contains(where: \.isUppercase) && w[0].contains(where: \.isLowercase))
        }
        var t = s
        for re in [#"\s*[(\[]([^()\[\]]{1,60})[)\]]"#, #"\s+[-–—|·]\s+([^-–—|·]{1,60})$"#] {
            let r = try! NSRegularExpression(pattern: re)
            for m in r.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
                guard let tutto = Range(m.range, in: t), let g = Range(m.range(at: 1), in: t), nota(String(t[g])) else { continue }
                t.removeSubrange(tutto)
            }
        }
        t = ScriptParser.replace(#"\s+([,.;:?!])"#, in: ScriptParser.replace(#"\s+"#, in: t, with: " "), with: "$1").trimmingCharacters(in: .whitespaces)
        return ScriptParser.content(t).isEmpty ? s : t
    }

    /// "Come si formano i fulmini. Spiega tutti i passaggi, con parole semplici." -> "Come si formano i fulmini". Sono cose che gli agenti fanno gia' per ogni Short: nell'argomento finirebbero nel titolo e nelle ricerche.
    static func senzaOrdini(_ s: String) -> String {
        var t = s
        for _ in 0..<4 {
            // "in" e "con" sono un ordine solo dopo un segno ("..., con parole semplici") o dietro un verbo che spiega: "l'uomo parla in modo semplice ai neonati" e' l'argomento
            let modo = #"\b(?:passagg\w+|passo (?:per|dopo) passo|(?:tutti )?i passi|parole (?:semplici|facili|chiare)|modo (?:semplice|facile|chiaro)|risposta completa|(?:alla|la) fine(?=\s*[.!]?\s*$))\b[^.!?;,]{0,60}[.!]?\s*$"#
            var n = ScriptParser.replace(#"(?i)(?<=[\p{L}\p{N}")»?])\s*(?:(?:[.!;,:]|(?<=\?))\s*(?:e\s+|ma\s+|poi\s+)?(?:con|in|fino|usa|usando|dimmi|fallo|falla|(?:spieg|raccont)(?:a|alo|ala|ami|amelo|ando))|\s(?:(?:e|ma|poi)\s+)?(?:(?:spieg|raccont)(?:alo|ala|ami|amelo|ando)|fallo|falla|usando))\b[^.!?;,]{0,60}"# + modo, in: t, with: "")
            // "... e spiega i passaggi", "spiegati in modo semplice": qui il verbo c'e'
            n = ScriptParser.replace(#"(?i)(?<=[\p{L}\p{N}")»])\s+(?:(?:e|ma|poi)\s+(?:spiega|racconta|dimmi|usa)|(?:spiegat|raccontat)[oaie])\b[^.!?;,]{0,60}"# + modo, in: n, with: "")
            if n == t { break }
            t = n
        }
        // "... e a risalire. Fai vedere le casse. Parti con una domanda": le frasi che danno ordini non sono l'argomento
        t = RichiestaDetta.soloArgomento(t.trimmingCharacters(in: .whitespacesAndNewlines))
        return ScriptParser.content(t).isEmpty ? s : t
    }

    /// "uno short su come i gatti cadono su quattro zampe" -> "Come i gatti cadono su quattro zampe" (il primo "su", non l'ultimo).
    static func argomento(_ x: String) -> String? {
        guard let a = RichiestaDetta.dividi(x).argomento else { return nil }
        let s = senzaOrdini(a).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,;:!\"\u{201C}\u{201D}«»")))
        return s.count >= 3 ? s.prefix(1).uppercased() + s.dropFirst() : nil
    }

    var obbligatorie: [String] { [inizio].compactMap { $0 } + (frasi ?? []) + [fine].compactMap { $0 } }

    /// Le richieste capite, da ridire a chi le ha fatte.
    var aParole: String {
        let come: [String] = (richieste ?? []) + (chiusure ?? [])
        return [secondi.map { "circa \($0) secondi" }, tono.map { "tono \($0)" }, obbligatorie.isEmpty ? nil : "con " + obbligatorie.map { "\"\($0)\"" }.joined(separator: " e "),
         (evita ?? []).isEmpty ? nil : "senza nominare: " + evita!.joined(separator: ", "), come.isEmpty ? nil : come.joined(separator: ". ")].compactMap { $0 }.joined(separator: "; ")
    }

    /// Il pezzo da aggiungere alla domanda per lo Sceneggiatore.
    var perIlModello: String {
        var r: [String] = []
        if let secondi { r.append("- durata: circa \(secondi) secondi, cioe' circa \(Int(Double(secondi) * Self.parolePerSecondo)) parole in tutto") }
        if let tono { r.append("- tono: \(tono)") }
        if let e = evita, !e.isEmpty { r.append("- NON parlare di: \(e.joined(separator: ", "))") }
        for f in obbligatorie { r.append("- la frase \"\(f)\" la aggiunge l'app: non scriverla, ma il resto deve starci bene insieme") }
        let come = (richieste ?? []).map { "- " + $0 } + (figure.isEmpty ? [] : ["- quello che vuole vedere dillo chiaro in una frase sua, coi nomi delle cose e il verbo di quello che succede: le figure nascono dalle frasi"]) + (circa == nil ? [] : ["- la durata e' indicativa: racconta tutta la spiegazione, senza tagliarla e senza allungarla"])
        return (r.isEmpty ? "" : "\n\nRICHIESTE DEL PROPRIETARIO (da rispettare alla lettera):\n" + r.joined(separator: "\n"))
            + (come.isEmpty ? "" : "\n\nCOME LO VUOLE IL PROPRIETARIO (dice come raccontare: i fatti restano solo quelli delle fonti, e queste righe non si leggono ad alta voce):\n" + come.joined(separator: "\n"))
    }

    /// Per la strada di prima, dove le chiusure non le mette l'app: le scrive lo Sceneggiatore.
    var conChiusure: String { var x = self; x.richieste = (richieste ?? []) + (chiusure ?? []); return x.perIlModello }

    static let parolePerSecondo = 2.5
    static func stima(_ s: [Shot]) -> Double { s.reduce(0) { $0 + max(RuleBook.minShot, Double(ScriptParser.spoken($1.narration).count) / parolePerSecondo + 0.4) } }

    static func piega(_ s: String) -> String {
        ScriptParser.replace(#"\s+"#, in: s.replacingOccurrences(of: "\u{2019}", with: "'").lowercased(), with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// Il divieto c'e' nel testo? Tutte le sue parole importanti nella stessa frase.
    static func nomina(_ frase: String, _ divieto: String) -> Bool {
        let divieto = Self.divieto(divieto), d = ScriptParser.content(divieto), w = ScriptParser.content(frase)
        if d.isEmpty { return piega(frase).contains(piega(divieto)) }
        return d.allSatisfy { x in w.contains { ScriptParser.sameWord(x, $0) } }
    }

    /// Mette le frasi obbligatorie parola per parola, toglie le frasi vietate, accorcia se il video verrebbe troppo lungo.
    func applica(_ p: inout VideoProject) {
        guard !p.shots.isEmpty else { return }
        let vietate = evita ?? [], mie = Set(obbligatorie.map(Self.piega))
        func mia(_ s: Shot) -> Bool { mie.contains(Self.piega(s.narration)) }
        func vietata(_ s: String) -> Bool { vietate.contains { Self.nomina(s, $0) } }
        let buone = p.shots.filter { !vietata($0.narration) }
        if buone.count >= 3 { p.shots = buone }                            // se no resta com'era e lo segnala `problemi`
        for i in p.shots.indices where vietata(p.shots[i].title) { p.shots[i].title = "" }
        if vietata(p.youtubeTitle) { p.youtubeTitle = ScriptParser.youtubeTitle("", lines: p.shots.map(\.narration), topic: vietata(p.topic) ? "" : p.topic) }
        p.description = p.description.components(separatedBy: "\n").map { riga in
            vietata(riga) ? ScriptParser.splitSentences(riga).filter { !vietata($0) }.joined(separator: " ") : riga
        }.joined(separator: "\n")
        p.tags.removeAll { vietata($0) }

        func scena(_ f: String, vicino i: Int) -> Shot {
            var s = Shot(style: i == 0 ? .reveal : .flythrough, narration: f, title: ScriptParser.keyPhrase(f))
            s.chapter = p.shots[min(i, p.shots.count - 1)].chapter
            return s
        }
        func manca(_ f: String) -> Bool { !p.shots.contains { Self.piega($0.narration).contains(Self.piega(f)) } }
        if let f = inizio, Self.piega(p.shots[0].narration) != Self.piega(f) { p.shots.removeAll { Self.piega($0.narration) == Self.piega(f) }; p.shots.insert(scena(f, vicino: 0), at: 0) }
        for f in frasi ?? [] where manca(f) { let i = max(1, p.shots.count - 1); p.shots.insert(scena(f, vicino: i), at: i) }
        if let f = fine, Self.piega(p.shots.last!.narration) != Self.piega(f) { p.shots.removeAll { Self.piega($0.narration) == Self.piega(f) }; p.shots.append(scena(f, vicino: p.shots.count)) }
        if let secondi {
            while Self.stima(p.shots) > Double(secondi) * 1.15, p.shots.count > 4,
                  let i = p.shots.indices.dropFirst().dropLast().reversed().first(where: { !mia(p.shots[$0]) }) { p.shots.remove(at: i) }
        }
    }

    /// Cosa non torna rispetto alle richieste; [] = tutto rispettato (il tono lo puo' giudicare solo una persona).
    func problemi(_ p: VideoProject) -> [String] {
        var out: [String] = []
        let testo = Self.piega(p.shots.map(\.narration).joined(separator: " "))
        for f in obbligatorie where !testo.contains(Self.piega(f)) { out.append("manca la frase \"\(f)\"") }
        if let f = inizio, let a = p.shots.first, !Self.piega(a.narration).hasPrefix(Self.piega(f)) { out.append("non inizia con \"\(f)\"") }
        if let f = fine, let z = p.shots.last, !Self.piega(z.narration).hasSuffix(Self.piega(f)) { out.append("non finisce con \"\(f)\"") }
        for e in evita ?? [] {
            let righe = p.shots.map(\.narration) + p.shots.map(\.title) + [p.youtubeTitle] + ScriptParser.splitSentences(p.description)
            if let r = righe.first(where: { r in !obbligatorie.contains { Self.piega(r) == Self.piega($0) } && Self.nomina(r, e) }) { out.append("parla di \"\(e)\": \(r)") }
        }
        if let secondi {
            let vera = p.shots.contains { $0.speech > 0 }, d = vera ? p.totalDuration : Self.stima(p.shots)
            if abs(d - Double(secondi)) > max(5, Double(secondi) * 0.25) { out.append("dura \(vera ? "" : "circa ")\(Int(d.rounded())) secondi, ne avevi chiesti \(secondi)") }
        }
        return out
    }
}
