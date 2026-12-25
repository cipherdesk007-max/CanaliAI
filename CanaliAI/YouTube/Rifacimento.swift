import Foundation

/// Rifare un video: le richieste dell'utente scritte insieme al link e le correzioni dopo l'anti-copia.
extension PianoRifacimento {
    /// Quello che l'utente ha chiesto in piu' ("ma piu' divertente e in inglese"), senza "fammi un video come questo".
    static func richiesta(_ nota: String) -> String? {
        let inizio = #"^[\s,.;:!-]*(?:che (?:ti|vi) ho mandato|di prima|ok|dai|allora|ciao|senti|puoi|potresti|mi|me|lo|fammi|fami|fai|fare|farmi|facciamo|fanne|crea|creami|voglio|vorrei|mi serve|prepara|genera|realizza|rif\w+|ricre\w+|copia\w*|clona\w*|imita\w*|replica\w*|un|uno|una|n|il|lo|la|video|vido|short|shorts|filmato|versione|nostr[oa]|come|tipo|simile|uguale|identico|cosi'?|così|stile|prendi|prendendo|spunto|ispirat[oa]|ispirandoti|partendo|da|a|di|su|quest[oa]|quell[oa]|quel|link|qui|qua|ecco|per favore|per piacere|grazie|ma|per[oò]'?|invece|e)(?=[\s,.;:!?]|$)"#
        var s = nota.replacingOccurrences(of: "\u{2019}", with: "'")
        while let r = s.range(of: inizio, options: [.regularExpression, .caseInsensitive]), !r.isEmpty { s.removeSubrange(r) }
        s = ScriptParser.replace(#"[\s,]*(?:per favore|per piacere|grazie)[\s.!]*$"#, in: s, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?-\n"))
        return ScriptParser.words(s).isEmpty || s.count < 3 ? nil : String(s.replacingOccurrences(of: "\n", with: " ").prefix(240))
    }
    /// Tono, durata e lingua detti dall'utente vincono su quelli presi dal video.
    mutating func ascolta(_ nota: String) {
        guard let r = Self.richiesta(nota) else { return }
        chiesto = r
        let t = ScriptParser.fold(r)
        for (k, v) in [("divertent", "divertente"), ("simpatic", "simpatico e leggero"), ("seri[oa]", "serio e preciso"), ("epic[oa]", "epico"), ("misterios", "misterioso"), ("calm[oa]", "calmo e caldo"), ("energic", "energico e diretto")]
        where t.range(of: #"\b"# + k, options: .regularExpression) != nil && t.range(of: #"\b(?:non|meno) (?:troppo )?"# + k, options: .regularExpression) == nil { tono = v; break }
        if let d = t.range(of: #"\b\d{1,3} ?(?:minut\w*|min)\b"#, options: .regularExpression), let n = Int(t[d].filter(\.isNumber)) { lungo = n > 3 }
        else if t.range(of: #"\b\d{1,3} ?second\w*\b"#, options: .regularExpression) != nil { lungo = false }
        lingua = CanaleGuidato.lingue.first { t.range(of: #"\bin (?:lingua )?"# + $0.0, options: .regularExpression) != nil }.map { String($0.1.prefix(2)) }
    }
}

extension AntiCopia {
    /// Quando il copione non offre un titolo: un pezzo di frase nostra, poi il nome del canale. Sempre ricontrollato; nil = lo scrive l'utente.
    static func titoloDiRiserva(_ righe: [String], canale: String, numero: Int, non vecchio: String) -> String? {
        let pezzi = righe.compactMap { r -> String? in
            let prima = r.split(whereSeparator: { ",;:.!?".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.first { (4...12).contains(ScriptParser.words($0).count) }
            return prima ?? (ScriptParser.words(r).count >= 6 ? r.split(separator: " ").prefix(8).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:")) + "…" : nil)
        }
        return (pezzi.map { ScriptParser.cut($0, 70) } + ["\(canale): video \(numero)"]).first { !titoloCopiato($0, vecchio) }
    }

    /// Le parole della copertina sono il titolo dell'altro? Con 2-4 parole basta che siano tutte sue e ne tengano piu' di meta'.
    static func copertinaCopiata(_ testo: String, _ vecchio: String) -> Bool {
        if titoloCopiato(testo, vecchio) { return true }
        let a = Set(ScriptParser.content(testo)), b = Set(ScriptParser.content(PianoRifacimento.pulito(vecchio)))
        return a.count >= 2 && a.isSubset(of: b) && a.count * 2 > b.count
    }
    /// Via i testi copiati, dentro altri pezzi del nostro copione.
    static func testiCopertina(_ p: VideoProject, non vecchio: String) -> [Copertina.Testo] {
        let righe = p.shots.map(\.narration), titolo = TestoCopertina.pulisci(p.youtubeTitle)
        var out = (p.copertina?.testi ?? []).filter { !copertinaCopiata($0.parole, vecchio) }
        // l'argomento viene dal titolo dell'altro: qui si parte dal titolo nostro
        for t in TestoCopertina.riserva(righe: righe, titolo: titolo, argomento: titolo, quanti: 12) where out.count < 3 && !copertinaCopiata(t.parole, vecchio) && !out.contains(where: { ScriptParser.similar($0.parole, t.parole) }) { out.append(t) }
        return out
    }
}
