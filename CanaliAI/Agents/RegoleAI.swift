import Foundation

/// Le regole sul copione: prima il codice guarda quelle che sa controllare, poi l'AI giudica una volta le altre; quello che non va si ritocca
/// una volta sola, e quello che resta si dice nella scheda del video.
extension AgentTeam {
    /// Torna, per id di regola, cosa l'AI dice che non va ancora (vuoto = tutto bene, o nessuna regola per l'AI).
    func rispetta(_ p: inout VideoProject, regole: RegoleVive, richieste: Indicazioni? = nil, channel: Channel) async -> [String: String] {
        guard !regole.voci.isEmpty, !p.shots.isEmpty else { return [:] }
        let sue = regole.voci.filter { $0.letta.anchAI && !RegoleVive.soloChat($0.testo) && RegoleVive.sulTesto($0) && !(richieste?.tono != nil && ScriptParser.fold($0.testo).contains("tono ")) }
        var restano: [String: String] = [:]
        // un video lungo si guarda un capitolo alla volta
        let gruppi = p.isLong ? Dictionary(grouping: p.shots.indices, by: { p.shots[$0].chapter ?? 0 }).sorted { $0.key < $1.key }.map(\.value) : [Array(p.shots.indices)]
        for g in gruppi.prefix(8) {
            if Task.isCancelled { return restano }
            var pezzo = p
            pezzo.shots = g.map { p.shots[$0] }
            let primo = g.first == 0, ultimo = g.last == p.shots.count - 1
            // le frasi fisse le mette l'app, e la durata la sistema `applica`: il modello non deve provarci
            var consigli: [String] = []
            for v in regole.voci { for c in v.letta.controlli {
                switch c {
                case .parole, .temi, .parolePerFrase, .tu, .voi: break
                case .nonIniziare, .paroleGancio, .domanda(.inizio): if !primo { continue }
                case .domanda: if !ultimo { continue }
                case .numero: if p.isLong { continue }
                default: continue
                }
                if RegoleVive.guasto(c, pezzo) != nil, !regole.lascia(c, richieste) { consigli.append(v.testo) }
            } }
            let no = await giudica(pezzo.shots.map(\.narration), sue)
            for (id, perche) in no { if let v = regole.voci.first(where: { $0.id == id }) { consigli.append(v.testo + (perche.isEmpty ? "" : " (\(perche))")) } }
            guard !consigli.isEmpty else { continue }
            var visti = Set<String>()
            let detto = "rispetta queste regole del proprietario: " + consigli.filter { visti.insert($0).inserted }.prefix(5).joined(separator: "; ")
            let prima = Script(youtubeTitle: p.youtubeTitle, description: p.description, tags: p.tags, lines: pezzo.shots.map(\.narration), sources: pezzo.shots.map { $0.facts ?? [] })
            let dopo = await ritocca(prima, consiglio: detto, topic: p.topic, channel: channel)
            var cambiate = false
            for (k, i) in g.enumerated() where dopo.lines.indices.contains(k) && dopo.lines[k] != p.shots[i].narration {
                cambiate = true
                p.shots[i].narration = dopo.lines[k]
                if let f = dopo.sources, f.indices.contains(k), !f[k].isEmpty { p.shots[i].facts = f[k] }
                // il titolo del capitolo e della prima scena restano; una scritta che non c'entra piu' si rifa' dalla frase nuova
                if k > 0, !p.shots[i].title.isEmpty, !ScriptParser.overlap(p.shots[i].title, dopo.lines[k]) { p.shots[i].title = ScriptParser.keyPhrase(dopo.lines[k]) }
                if let d = p.shots[i].data, d.type != "none", !ScriptParser.numeriUguali(prima.lines[k], dopo.lines[k]) { p.shots[i].data = nil }
            }
            // ritoccato: l'app non puo' dire se adesso va bene (nil). Non ritoccato: resta com'era, e si dice
            if !cambiate { restano.merge(no) { a, _ in a } }
        }
        return restano
    }

    /// Una domanda sola per tutte le regole che non si controllano in codice. Nel dubbio il copione va bene.
    private func giudica(_ righe: [String], _ regole: [RegoleVive.Voce]) async -> [String: String] {
        guard let engine, !regole.isEmpty else { return [:] }
        let l = Array(regole.prefix(8))
        await log("Regole", "l'AI controlla \(l.count == 1 ? "una tua regola" : "\(l.count) tue regole") sul testo")
        let system = "Controlli se un copione rispetta delle regole. Sei preciso e non inventi difetti. Rispondi solo con una riga per regola."
        let domanda = """
        Copione:
        \(righe.enumerated().map { "\($0.offset + 1)| \($0.element)" }.joined(separator: "\n"))

        Regole:
        \(l.enumerated().map { "R\($0.offset + 1). \($0.element.testo)" }.joined(separator: "\n"))

        Per ogni regola scrivi: R1| SI   se il copione la rispetta o se non lo riguarda, oppure R1| NO| la frase sbagliata e cosa cambiare, in poche parole.
        """
        let r = try? await RegoleVive.$ruolo.withValue(.tecnico) { try await chiedi(engine, system, domanda, tetto: 40 + 45 * l.count) }
        let no = Self.leggiGiudizio(r ?? "", quante: l.count)
        // "tutto sbagliato" da un modello piccolo e' quasi sempre una risposta capita male
        if l.count >= 3, no.count == l.count { return [:] }
        return Dictionary(uniqueKeysWithValues: no.map { (l[$0.key].id, $0.value) })
    }
    static func leggiGiudizio(_ s: String, quante: Int) -> [Int: String] {
        var out: [Int: String] = [:]
        for riga in ScriptParser.stripNoise(s).split(whereSeparator: \.isNewline) {
            let t = String(riga)
            guard let m = Regex_.di(#"^\W*R?\s*(\d{1,2})\s*[|.):\-]+\s*(?:NO\b)\s*[|:,.\-]*\s*(.*)$"#)?.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
                  let a = Range(m.range(at: 1), in: t), let b = Range(m.range(at: 2), in: t), let n = Int(t[a]), (1...quante).contains(n) else { continue }
            out[n - 1] = String(t[b].prefix(160)).trimmingCharacters(in: CharacterSet(charactersIn: " |."))
        }
        return out
    }
}
extension ScriptParser {
    static func numeriUguali(_ a: String, _ b: String) -> Bool { words(a).filter { $0.contains(where: \.isNumber) } == words(b).filter { $0.contains(where: \.isNumber) } }
}
