import Foundation

/// Le richieste dell'utente per un video: si leggono dal messaggio, si danno al modello e poi si CONTROLLANO sul copione.
/// Frasi obbligatorie, divieti e durata non si affidano al modello: li sistema l'app.
extension Indicazioni {
    private static let apri = "[\"\u{201C}\u{201D}«]", chiudi = "[\"\u{201C}\u{201D}»]"

    /// Legge le richieste e restituisce anche il testo rimasto (da cui si ricava l'argomento).
    static func leggi(_ messaggio: String) -> (Indicazioni, resto: String) {
        var i = Indicazioni(), t = messaggio
        func prendi(_ modello: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: modello, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let r = Range(m.range, in: t) else { return nil }
            let g = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
            t.replaceSubrange(r, with: " ")
            return g
        }
        let citata = "[^\\d,;\"\u{201C}\u{201D}«»]{0,25}\(apri)([^\"\u{201C}\u{201D}«»]{2,300})\(chiudi)"
        let inizio = "(?:^|[\\s,;.])(?:e\\s+)?"
        if let g = prendi(inizio + "(?:apri|inizia|comincia|prima frase)\\b" + citata) { i.inizio = pulita(g[1]) }
        if let g = prendi(inizio + "(?:chiudi|finisci|termina|concludi|ultima frase)\\b" + citata) { i.fine = pulita(g[1]) }
        while let g = prendi(inizio + "(?:di'|d[iì]|dica|devi dire|deve dire|dovrai dire|metti|includi|inserisci|usa|(?:con )?la frase|frase obbligatoria)(?=[\\s:])" + citata) {
            i.frasi = (i.frasi ?? []) + [pulita(g[1])]
        }
        if let g = prendi(inizio + "(?:di |da |in |durata (?:di )?|lungo )?(?:circa |massimo |max )?(\\d{1,3})\\s*(secondi|sec|minuti|minuto|min)\\b"), let n = Int(g[1]), n > 0 {
            i.secondi = g[2].lowercased().hasPrefix("m") ? n * 60 : n
        } else if prendi(inizio + "(?:di |da |in )?un minuto e mezzo\\b") != nil { i.secondi = 90
        } else if prendi(inizio + "(?:di |da |in )?mezzo minuto\\b") != nil { i.secondi = 30
        } else if prendi(inizio + "(?:di |da |in )un minuto\\b") != nil { i.secondi = 60 }
        if let g = prendi(inizio + "(?:(?:con|usa) )?(?:un )?tono (?:di voce )?([^,.;:\"]{3,60}?)(?=\\s+(?:e\\s+)?(?:evita|senza|non|su|sull'|sul|sulla|sui)\\b|[,.;:]|$)") { i.tono = g[1].trimmingCharacters(in: .whitespaces) }
        while let g = prendi(inizio + "(?:evita(?:ndo)?|non parlare|non nominare|non dire|senza parlare|senza nominare|senza dire)\\s+(?:di |del |della |dei |delle |degli |dell')?([^,.;:]{2,80})") {
            let voci = g[1].components(separatedBy: CharacterSet(charactersIn: "/")).flatMap { $0.components(separatedBy: " e ") }.flatMap { $0.components(separatedBy: " o ") }
            i.evita = (i.evita ?? []) + voci.map { pulita($0) }.filter { !$0.isEmpty }
        }
        t = ScriptParser.replace(#"\s+"#, in: t, with: " ")
        t = ScriptParser.replace(#"\s+([:,.;])"#, in: t, with: "$1")
        t = ScriptParser.replace(#"(?:\s|,|;|:|\.|\b(?:e|con|ma)\b(?=\s*$))+$"#, in: t, with: "").trimmingCharacters(in: .whitespaces)
        i.argomento = argomento(t)
        return (i, t)
    }
    private static func pulita(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{201C}\u{201D}«»\n\t")) }

    /// "uno short su come i gatti cadono su quattro zampe" -> "Come i gatti cadono su quattro zampe" (il primo "su", non l'ultimo).
    static func argomento(_ t: String) -> String? {
        let re = try! NSRegularExpression(pattern: #"\b(?:video|shorts?|puntata|idea|lungo|corto|serie|rubrica)\b[^,;]{0,40}?\s(sull'|sullo |sulla |sulle |sugli |sui |sul |su |riguardo (?:a |al |alla )?|che spiega |che parla di |di come |dedicat[oa] a )(.+)$"#, options: [.caseInsensitive])
        guard let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let k = Range(m.range(at: 1), in: t), let r = Range(m.range(at: 2), in: t) else { return nil }
        var s = String(t[r]).trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".,;:!\"")))
        let chiave = t[k].lowercased()
        if chiave.hasPrefix("di come") { s = "Come " + s }
        if chiave == "sull'" { s = "L'" + s }
        guard s.count >= 3 else { return nil }
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    var obbligatorie: [String] { [inizio].compactMap { $0 } + (frasi ?? []) + [fine].compactMap { $0 } }

    /// Le richieste capite, da ridire a chi le ha fatte.
    var aParole: String {
        [secondi.map { "circa \($0) secondi" }, tono.map { "tono \($0)" }, obbligatorie.isEmpty ? nil : "con " + obbligatorie.map { "\"\($0)\"" }.joined(separator: " e "),
         (evita ?? []).isEmpty ? nil : "senza parlare di " + evita!.joined(separator: ", ")].compactMap { $0 }.joined(separator: "; ")
    }

    /// Il pezzo da aggiungere alla domanda per lo Sceneggiatore.
    var perIlModello: String {
        var r: [String] = []
        if let secondi { r.append("- durata: circa \(secondi) secondi, cioe' circa \(Int(Double(secondi) * Self.parolePerSecondo)) parole in tutto") }
        if let tono { r.append("- tono: \(tono)") }
        if let e = evita, !e.isEmpty { r.append("- NON parlare di: \(e.joined(separator: ", "))") }
        for f in obbligatorie { r.append("- la frase \"\(f)\" la aggiunge l'app: non scriverla, ma il resto deve starci bene insieme") }
        return r.isEmpty ? "" : "\n\nRICHIESTE DEL PROPRIETARIO (da rispettare alla lettera):\n" + r.joined(separator: "\n")
    }

    static let parolePerSecondo = 2.5
    static func stima(_ s: [Shot]) -> Double { s.reduce(0) { $0 + max(RuleBook.minShot, Double(ScriptParser.spoken($1.narration).count) / parolePerSecondo + 0.4) } }

    static func piega(_ s: String) -> String {
        ScriptParser.replace(#"\s+"#, in: s.replacingOccurrences(of: "\u{2019}", with: "'").lowercased(), with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// Il divieto c'e' nel testo? Tutte le sue parole importanti nella stessa frase.
    static func nomina(_ frase: String, _ divieto: String) -> Bool {
        let d = ScriptParser.content(divieto), w = ScriptParser.content(frase)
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
            var s = Shot(style: .orbs, hero: .sphere, narration: f, title: ScriptParser.keyPhrase(f))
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
