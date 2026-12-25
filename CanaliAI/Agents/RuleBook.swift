import Foundation

/// Le regole di cinematic-3d-video (SKILL.md + references/cinematography.md) tradotte in
/// (1) istruzioni per gli agenti e (2) controlli deterministici che il QA applica sempre,
/// anche quando il modello locale sbaglia.
enum RuleBook {
    static let directorRules = """
    REGOLE DI REGIA (da cinematic-3d-video):
    - Un eroe, un'idea per shot. Sfondo scuro e pulito.
    - La camera si muove sempre, lentamente. Ogni shot dura almeno 2 secondi.
    - Testo a schermo: massimo 6 parole per cartello; il titolo entra dopo l'eroe e resta almeno 2 s.
    - Palette di tre colori: nero bluastro di base, un accento dominante, un accento contrastante.
    - Il primo shot apre con una rivelazione (stile "reveal"); l'ultimo chiude con un invito all'azione.
    - Varia gli stili: non usare lo stesso stile in due shot consecutivi.
    - Formato verticale: niente testo nel 15% in basso e nel 10% in alto (interfaccia di YouTube Shorts).
    Stili disponibili: reveal, turntable, flythrough, city, orbs.
    Forme eroe disponibili: knot, sphere, crystal, cube, torus, capsule.
    """

    static let writerRules = """
    REGOLE DI SCRITTURA:
    - Contenuto originale e utile: fatti verificabili, nessuna promessa ingannevole, nessun clickbait falso.
    - Frasi brevi da leggere ad alta voce, una per shot, massimo 22 parole ciascuna.
    - Gancio forte nella prima frase, chiusura con invito a iscriversi.
    - Ogni video deve essere diverso dai precedenti del canale (YouTube penalizza i contenuti ripetitivi).
    """

    /// Regole del gancio e del ritmo, aggiunte alla DOMANDA (non alle istruzioni fisse, che devono restare
    /// uguali a quelle usate nell'addestramento). Corte: un modello piccolo segue poche regole chiare.
    static func hookRules(_ hook: HookType?, long: Bool) -> String {
        guard let hook else { return "" }
        let start = "\n\nGANCIO (primi 3 secondi): " + (long ? "massimo 16 parole" : "massimo 12 parole") + ", si capisce da solo e mantiene la promessa del titolo. "
            + "Tipo: \(hook.rawValue), per esempio (non copiarlo) \"\(hook.example)\" Mai iniziare con \"Ciao\", \"Oggi\", \"In questo video\"."
        let rhythm = long
            ? "\nRITMO: entro la terza frase di' cosa capira' chi guarda. Chiudi con una curiosita' che si risolve dopo."
            : "\nRITMO: 5-7 frasi, 60-110 parole in tutto. Ogni frase aggiunge un fatto nuovo. L'ultima frase risponde al gancio e invita a seguire in poche parole."
        return start + rhythm
    }

    /// Riempitivi all'inizio del gancio: si tolgono, il resto della frase rimane.
    private static let fillers = [
        #"^(?:ciao|salve|hey|ehi|buongiorno|benvenut[oiae]|hola|hello|hi)\b[^,.!?:]{0,40}[,.!?:]\s*"#,
        #"^(?:allora|dunque|bene|ok|okay)\s*[,.:!]?\s+"#,
        #"^in questo (?:video|short)\s*(?:,|vi|ti)?\s*(?:vedremo|vediamo|parleremo|parliamo|scopriremo|scopriamo|spiego|mostro|spieghero|ti spiego|vi spiego|parlo)?\s*(?:di\s+)?"#,
        #"^oggi\s*(?:,|vi|ti)?\s*(?:vedremo|vediamo|parleremo|parliamo|scopriremo|scopriamo|spiego|mostro|parlo)\s*(?:di\s+)?"#,
    ]
    static func stripFillers(_ s: String) -> String {
        var out = s
        for _ in 0..<3 {
            for f in fillers {
                let same = ScriptParser.foldSame(out)
                guard let r = ScriptParser.find(f, in: same) else { continue }
                let n = same.distance(from: same.startIndex, to: r.upperBound)
                let rest = String(out.dropFirst(n)).trimmingCharacters(in: .whitespaces)
                if n > 0 && ScriptParser.words(rest).count >= 2 { out = rest }
            }
        }
        return ScriptParser.capitalized(out)
    }
    /// Accorcia solo dove la frase resta intera; se non si puo', resta com'e' (lo segnala `hookProblems`).
    static func shortenHook(_ s: String, limit: Int = 12) -> String {
        let ws = ScriptParser.spoken(s)
        if ws.count <= limit { return s }
        if let first = ScriptParser.splitSentences(s).first, (4...limit).contains(ScriptParser.spoken(first).count) { return first }
        var best = 0
        for i in 0..<min(limit, ws.count) where i >= 4 { if let c = ws[i].last, ",;:?!.".contains(c) { best = i + 1 } }
        guard best > 0 else { return s }
        let c = ws.prefix(best).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",;:"))
        return c.hasSuffix(".") || c.hasSuffix("!") || c.hasSuffix("?") ? c : c + "."
    }
    /// "...risposta. Iscriviti al canale e attiva la campanella per non perderti nulla" -> risposta + invito breve.
    static func shortenInvite(_ s: String) -> String {
        guard let m = ScriptParser.find(ScriptParser.callToAction, in: s) else { return s }
        let head = String(s[..<m.lowerBound]), verb = s[m].lowercased()
        if ScriptParser.spoken(String(s[m.lowerBound...])).count <= 8 { return s }
        let short = verb == "subscribe" || verb == "follow" ? "Follow for more." : verb.hasPrefix("segui") ? "Segui per altri." : "Iscriviti per altri."
        guard let p = head.lastIndex(where: { ".!?,;:".contains($0) }) else { return short }
        let keep = String(head[...p]).trimmingCharacters(in: .whitespaces)
        if ScriptParser.spoken(keep).count < 3 { return short }
        return keep.trimmingCharacters(in: CharacterSet(charactersIn: ",;:.")) + (keep.hasSuffix("?") || keep.hasSuffix("!") ? " " : ". ") + short
    }
    /// Sistema apertura e chiusura di uno Short (nei video lunghi si tocca solo il primo capitolo, con `stripFillers`).
    static func fixHook(_ lines: inout [String]) {
        guard !lines.isEmpty else { return }
        lines[0] = shortenHook(stripFillers(lines[0]))
        lines[lines.count - 1] = shortenInvite(lines[lines.count - 1])
    }
    /// Difetti che il codice non puo' correggere da solo: vanno al Critico e fanno ritentare lo Sceneggiatore.
    static func hookProblems(lines: [String], title: String, topic: String = "", long: Bool = false) -> [String] {
        guard let first = lines.first else { return [] }
        var out: [String] = []
        if ScriptParser.spoken(first).count > (long ? 16 : 12) { out.append("gancio troppo lungo") }
        if !ScriptParser.overlap(title, lines.prefix(long ? 3 : 2).joined(separator: " ")) { out.append("il gancio non mantiene il titolo") }
        if !topic.isEmpty && !ScriptParser.overlap(topic, title + " " + lines.joined(separator: " ")) { out.append("il testo non parla dell'argomento") }
        if !long {
            let n = lines.reduce(0) { $0 + ScriptParser.spoken($1).count }
            if n < 45 { out.append("testo troppo corto (\(n) parole)") }
            if n > 130 { out.append("testo troppo lungo (\(n) parole)") }
        }
        return out
    }

    static let maxTitleWords = 6
    static let maxNarrationWords = 22
    static let speechLead = 0.12  // pausa prima di ogni frase (s): breve, ritmo da Short
    static let minShot: Double = 2
    static let maxShots = 12
    static let maxLongShots = 60
    static let maxShortsSeconds: Double = 180

    /// Corregge lo spec in place e restituisce l'elenco dei problemi trovati (per il log del QA).
    @discardableResult
    static func enforce(_ p: inout VideoProject, channel: Channel) -> [String] {
        var issues: [String] = []
        if p.shots.isEmpty {
            // niente testo inventato: senza copione il video non si fa (render lo rifiuta)
            return ["nessuna scena: il copione manca"]
        }
        let limit = p.isLong ? maxLongShots : maxShots
        if p.shots.count > limit {
            issues.append("troppi shot (\(p.shots.count)): tagliati a \(limit)")
            p.shots = Array(p.shots.prefix(limit))
        }
        if p.shots.first?.style != .reveal {
            issues.append("il primo shot deve essere una rivelazione")
            p.shots[0].style = .reveal
        }
        for i in p.shots.indices {
            let words = p.shots[i].title.split(separator: " ")
            if words.count > maxTitleWords {
                issues.append("shot \(i + 1): titolo oltre \(maxTitleWords) parole, accorciato")
                p.shots[i].title = words.prefix(maxTitleWords).joined(separator: " ")
            }
            let nw = p.shots[i].narration.split(separator: " ")
            if nw.count > maxNarrationWords * 2 {
                issues.append("shot \(i + 1): narrazione troppo lunga, accorciata")
                p.shots[i].narration = nw.prefix(maxNarrationWords * 2).joined(separator: " ")
            }
            if p.shots[i].duration < minShot {
                p.shots[i].duration = minShot
                issues.append("shot \(i + 1): durata portata a \(Int(minShot)) s")
            }
            if p.isLong, i > 0, p.shots[i].chapter != p.shots[i - 1].chapter {
                // ogni capitolo si apre con una rivelazione del suo titolo: se la scena prima era gia' reveal, cambia quella
                p.shots[i].style = .reveal
                if p.shots[i - 1].style == .reveal {
                    let avoid = i > 1 ? p.shots[i - 2].style : .reveal
                    p.shots[i - 1].style = [ShotStyle.orbs, .flythrough, .city].first { $0 != avoid } ?? .orbs
                }
                continue
            }
            if i > 0, p.shots[i].style == p.shots[i - 1].style {
                let all = ShotStyle.allCases
                let next = all[(all.firstIndex(of: p.shots[i].style)! + 1) % all.count]
                issues.append("shot \(i + 1): stile ripetuto, cambiato in \(next.rawValue)")
                p.shots[i].style = next
            }
        }
        if p.format == .vertical, p.totalDuration > maxShortsSeconds {
            issues.append("oltre \(Int(maxShortsSeconds)) s: non sarebbe uno Short")
        }
        if p.youtubeTitle.isEmpty { p.youtubeTitle = String(p.topic.prefix(90)) }
        if p.youtubeTitle.count > 100 { p.youtubeTitle = String(p.youtubeTitle.prefix(100)) }
        if p.format == .vertical, !p.youtubeTitle.localizedCaseInsensitiveContains("#shorts") {
            p.youtubeTitle = String((p.youtubeTitle + " #Shorts").prefix(100))
        }
        if !p.description.localizedCaseInsensitiveContains("generat") {
            p.description += "\n\nVideo creato con animazioni 3D generate e voce sintetica."
        }
        return issues
    }

    /// Capitoli di YouTube: "0:00 Titolo" nella descrizione (servono almeno 3 capitoli da 10 s, il primo a 0:00).
    static func withChapters(_ p: VideoProject) -> String {
        let base = p.descriptionWithoutChapters
        guard let titles = p.chapters, titles.count >= 3 else { return base }
        var starts: [(Double, String)] = []
        var t = 0.0
        for (i, s) in p.shots.enumerated() {
            if let c = s.chapter, c < titles.count, i == 0 || p.shots[i - 1].chapter != c { starts.append((t, titles[c])) }
            t += s.duration
        }
        guard starts.count >= 3, starts.first?.0 == 0 else { return base }
        for i in 1..<starts.count where starts[i].0 - starts[i - 1].0 < 10 { return base }
        if t - (starts.last?.0 ?? 0) < 10 { return base }
        let lines = starts.map { String(format: "%d:%02d %@", Int($0.0) / 60, Int($0.0) % 60, $0.1) }
        return base + VideoProject.chaptersMarker + lines.joined(separator: "\n")
    }
}
