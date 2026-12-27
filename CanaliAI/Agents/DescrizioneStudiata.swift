import Foundation

/// Descrizione, titolo e tag ricavati dal copione e dalle fonti, controllati in codice. Viene dopo TestiYouTube.sistema (limiti e promesse);
/// i capitoli con i minuti li scrive RuleBook.withChapters quando la durata e' quella vera.
enum DescrizioneStudiata {
    private static func parla(_ parole: [String], di fonte: [String]) -> Int { parole.filter { w in fonte.contains { ScriptParser.sameWord(w, $0) } }.count }
    private static func pulita(_ s: String) -> String { ScriptParser.replace(#"\s*\[[\d, ]+\]"#, in: s, with: "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// La frase del copione che risponde alla domanda del video: parole del titolo, il motivo ("perche'"), le parole che la gente cerca.
    static func risposta(_ p: VideoProject, cercate: [String] = []) -> String? {
        let frasi = p.shots.flatMap { ScriptParser.splitSentences(pulita($0.narration)) }.filter { !$0.hasSuffix("?") && ScriptParser.find(ScriptParser.callToAction, in: $0.lowercased()) == nil && (5...40).contains(ScriptParser.spoken($0).count) }
        let tema = ScriptParser.content(p.topic + " " + p.youtubeTitle), voglio = ScriptParser.content(cercate.joined(separator: " "))
        let voti = frasi.enumerated().map { i, f -> (String, Double) in
            let c = ScriptParser.content(f), t = ScriptParser.fold(f)
            var v = Double(min(3, parla(Array(Set(tema)), di: c))) + 0.5 * Double(min(2, parla(Array(Set(voglio)), di: c)))
            if t.range(of: #"\b(?:perche'?|a causa di|grazie a|serve a|servono a|cosi'?|quindi|because)\b"#, options: .regularExpression) != nil { v += 1.5 }
            if i == frasi.count - 1 { v += 1 }                                   // l'ultima frase risponde al gancio
            if t.range(of: #"^(?:ma|e|quest[oaie]|ess[oaie]|loro|lui|lei|cosi|quell[oaie])\b"#, options: .regularExpression) != nil { v -= 1.5 }    // da sola non si capisce
            return (f, v)
        }
        guard let m = voti.max(by: { $0.1 < $1.1 }), m.1 >= 1.5 else { return nil }
        return TestiYouTube.accorcia(m.0, 200)
    }

    /// Una riga fatta solo di parole messe in fila.
    static func elencoDiParole(_ r: String) -> Bool {
        let t = r.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("- ") || t.contains("://") { return false }
        if ScriptParser.fold(t).range(of: #"^(?:parole chiave|tag|keywords?)\s*:"#, options: .regularExpression) != nil { return true }
        let v = t.split(whereSeparator: { ",|;•·".contains($0) })
        return v.count >= 6 && Double(v.filter { ScriptParser.spoken(String($0)).count <= 3 }.count) >= Double(v.count) * 0.8
    }

    /// Restituisce cosa ha cambiato. Rifarlo due volte non cambia niente.
    @discardableResult static func studia(_ p: inout VideoProject, canale c: Channel, studio: StudioTendenze? = nil) -> [String] {
        guard !p.shots.isEmpty else { return [] }
        var fatto: [String] = []
        let copione = p.shots.map(\.narration).joined(separator: " "), dentro = ScriptParser.content(p.topic + " " + copione)
        // solo le parole cercate di cui il video parla davvero: prima quelle con cui trovano il canale, poi quelle dello studio delle tendenze
        let cercate = ((c.cercate?.parole ?? []) + (studio?.parole ?? []).prefix(20).map(\.nome)).filter { let w = ScriptParser.content($0); return !w.isEmpty && parla(w, di: dentro) == w.count }

        // titolo: un numero che il video non dice e' una promessa falsa
        let cifre = numeri(p.youtubeTitle).filter { !dice($0, copione + " " + p.topic, c.language) }
        if !cifre.isEmpty, p.fiction != true {
            let corto = p.youtubeTitle.lowercased().contains("#shorts")
            let t = ScriptParser.youtubeTitle("", lines: p.shots.map(\.narration), topic: p.topic)
            if !t.isEmpty { p.youtubeTitle = t + (corto && !t.lowercased().contains("#shorts") ? " #Shorts" : ""); fatto.append("titolo rifatto: diceva \(cifre.joined(separator: ", ")), il video no") }
        }

        let pezzi = p.description.components(separatedBy: VideoProject.chaptersMarker), coda = pezzi.count > 1 ? VideoProject.chaptersMarker + pezzi[1] : ""
        let intero = pezzi[0], corpo = intero.range(of: Fonti.segno).map { String(intero[..<$0.lowerBound]) } ?? intero, fonti = String(intero.dropFirst(corpo.count))
        var righe = corpo.components(separatedBy: "\n")
        let n = righe.count
        righe.removeAll(where: elencoDiParole)
        if righe.count != n { fatto.append("tolto un elenco di parole a caso") }
        while righe.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { righe.removeFirst() }
        // le storie non si raccontano nella prima riga
        if p.fiction != true, let r = risposta(p, cercate: cercate), !prima(righe.first ?? "", risponde: r) {
            let k = ScriptParser.fold(r)
            righe = righe.map { x in ScriptParser.fold(x).contains(k) ? ScriptParser.splitSentences(x).filter { ScriptParser.fold($0) != k }.joined(separator: " ") : x }
            while righe.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { righe.removeFirst() }
            righe = [r] + (righe.isEmpty ? [] : [""] + righe)
            fatto.append("prima riga: la risposta del video")
        }
        // sotto la prima riga serve un riassunto: se l'agente non l'ha scritto, le frasi del copione (senza la risposta, che c'e' gia')
        let resto = righe.dropFirst().joined(separator: " ")
        if p.fiction != true, !righe.isEmpty, ScriptParser.content(ScriptParser.replace(#"#[\p{L}\p{N}_]+"#, in: resto, with: "")).count < 4 {
            let gia = ScriptParser.fold(righe[0])
            let frasi = p.shots.flatMap { ScriptParser.splitSentences(pulita($0.narration)) }.filter { let k = ScriptParser.fold($0); return !k.hasSuffix("?") && !gia.contains(k) && ScriptParser.spoken($0).count >= 5 && ScriptParser.find(ScriptParser.callToAction, in: k) == nil }.prefix(2)
            if !frasi.isEmpty { righe.insert(contentsOf: ["", frasi.joined(separator: " ")], at: 1); fatto.append("riassunto dal copione") }
        }
        let limite = TestiYouTube.massimoDescrizione - coda.utf8.count - fonti.utf8.count - TestiYouTube.spazioVoce
        var d = righe.joined(separator: "\n")
        while d.utf8.count > max(0, limite) { d.removeLast() }
        p.description = d + fonti + coda

        let tag = TestiYouTube.tagBuoni(p.tags + cercate, fonte: dentro + ScriptParser.content(c.niche + " " + c.title))
        if !cercate.isEmpty, tag.count > p.tags.count { fatto.append("tag: aggiunte \(tag.count - p.tags.count) parole che la gente cerca"); p.tags = tag }
        return fatto
    }
    /// Il testo dice quel numero, in cifre o a parole? I copioni sono da leggere ad alta voce: "tre cuori" vale 3.
    static func dice(_ n: String, _ testo: String, _ lingua: String) -> Bool {
        if numeri(testo).contains(n) { return true }
        guard let v = Int(n) else { return false }
        func piana(_ s: String) -> String { ScriptParser.fold(s.replacingOccurrences(of: "\u{AD}", with: "")).filter { $0.isLetter || $0 == " " } }
        let f = NumberFormatter(); f.numberStyle = .spellOut; f.locale = Locale(identifier: lingua)
        guard let p = f.string(from: NSNumber(value: v)).map(piana), !p.isEmpty else { return false }
        let parole = piana(testo.map { $0.isLetter || $0 == "\u{AD}" ? String($0) : " " }.joined()).split(separator: " ").joined(separator: " ")
        if " \(parole) ".contains(" \(p) ") { return true }
        return v == 1 && parole.split(separator: " ").contains { ["un", "una", "uno"].contains($0) } || v >= 100 && parole.replacingOccurrences(of: " ", with: "").contains(p.replacingOccurrences(of: " ", with: ""))
    }
    static func numeri(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"\d+(?:[.,]\d+)*"#)
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { s[$0].filter(\.isNumber) } }
    }
    /// La prima riga dice gia' la risposta?
    static func prima(_ riga: String, risponde r: String) -> Bool {
        let a = Set(ScriptParser.content(r)).sorted(), b = ScriptParser.content(riga)
        return !a.isEmpty && parla(a, di: b) * 2 >= a.count
    }

    /// Quello che resta da guardare, per l'anteprima.
    static func problemi(_ p: VideoProject) -> [String] {
        guard !p.shots.isEmpty else { return [] }
        var r: [String] = []
        let d = p.descriptionWithoutChapters
        if p.fiction != true, let x = risposta(p), !prima(d.components(separatedBy: "\n").first ?? "", risponde: x) { r.append("la prima riga della descrizione non dice la risposta") }
        if d.components(separatedBy: "\n").contains(where: elencoDiParole) { r.append("nella descrizione c'e' un elenco di parole a caso") }
        if let f = p.fonti, !f.isEmpty, !d.contains(Fonti.segno) { r.append("nella descrizione mancano le fonti") }
        return r + TestiYouTube.capitoli(p.description, durata: p.totalDuration)
    }
}
