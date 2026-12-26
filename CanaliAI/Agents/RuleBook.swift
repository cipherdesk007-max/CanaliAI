import Foundation

/// Le regole di cinematic-3d-video (SKILL.md + references/cinematography.md) tradotte in
/// (1) istruzioni per gli agenti e (2) controlli deterministici che il QA applica sempre,
/// anche quando il modello locale sbaglia.
enum RuleBook {
    /// Le misure di serie. Le cambiano solo le regole dell'utente (Agents/RegoleVive.swift): senza regole, o negli strumenti del Mac, restano queste.
    struct Parametri: Equatable {
        var gancio = 12, gancioLungo = 16
        var frase = 22, cartello = 6
        var scenaMinima: Double = 2
        /// Parole di uno Short intero.
        var paroleMin = 45, paroleMax = 130
        /// Toglie i saluti dall'inizio e accorcia gli inviti a iscriversi.
        var senzaSaluti = true
        var rivelazione = true, stiliDiversi = true, tagShorts = true, neonRaro = true
    }
    /// Le misure per un canale (nil = quello su cui si sta lavorando).
    nonisolated(unsafe) static var misure: (UUID?) -> Parametri = { _ in Parametri() }
    static var ora: Parametri { misure(nil) }

    static let directorRules = """
    REGOLE DI REGIA (da cinematic-3d-video):
    - Un eroe, un'idea per shot. Sfondo scuro e pulito.
    - La camera si muove sempre, lentamente. Ogni shot dura almeno 2 secondi.
    - Testo a schermo: massimo 6 parole per cartello; il titolo entra dopo l'eroe e resta almeno 2 s.
    - Palette di tre colori: nero bluastro di base, un accento dominante, un accento contrastante.
    - Il primo shot apre con una rivelazione (stile "reveal"); l'ultimo mostra la risposta al gancio.
    - Varia gli stili: non usare lo stesso stile in due shot consecutivi.
    - Formato verticale: niente testo nel 15% in basso e nel 10% in alto (interfaccia di YouTube Shorts).
    Stili disponibili: reveal, turntable, flythrough, city.
    """

    static let writerRules = """
    REGOLE DI SCRITTURA:
    - Contenuto originale e utile: fatti verificabili, nessuna promessa ingannevole, nessun clickbait falso.
    - Frasi brevi da leggere ad alta voce, una per shot, massimo 22 parole ciascuna.
    - Gancio forte nella prima frase; l'ultima gli risponde. Niente saluti e niente inviti a iscriversi.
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
            : "\nRITMO: 5-7 frasi, 60-110 parole in tutto. Ogni frase aggiunge un fatto nuovo. L'ultima frase risponde al gancio."
        return start + rhythm
    }

    /// Riempitivi all'inizio del gancio: si tolgono, il resto della frase rimane.
    private static let fillers = [
        #"^(?:ciao|salve|hey|ehi|buongiorno|benvenut[oiae]|hola|hello|hi)\b[^,.!?:]{0,40}[,.!?:]\s*"#,
        #"^(?:allora|dunque|bene|ok|okay)\s*[,.:!]\s+"#,
        #"^in questo (?:video|short)\s*(?:,|vi|ti)?\s*(?:vedremo|vediamo|parleremo|parliamo|scopriremo|scopriamo|spiego|mostro|spieghero|ti spiego|vi spiego|parlo)?\s*(?:di\s+)?"#,
        #"^oggi\s*(?:,|vi|ti)?\s*(?:vedremo|vediamo|parleremo|parliamo|scopriremo|scopriamo|spiego|mostro|parlo)\s*(?:di\s+)?"#,
    ]
    static func stripFillers(_ s: String) -> String {
        guard ora.senzaSaluti else { return s }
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
    /// Accorcia solo dove finisce una frase vera (. ! ? …). Mai a una virgola: "Se bevi acqua di mare" da solo non dice niente.
    /// Se non si puo', il gancio resta com'e' e `hookProblems` lo segnala: lo riscrive il modello.
    static func shortenHook(_ s: String, limit voluto: Int? = nil) -> String {
        let limit = max(4, voluto ?? ora.gancio)
        if ScriptParser.spoken(s).count <= limit { return s }
        if let first = ScriptParser.splitSentences(s).first, (4...limit).contains(ScriptParser.spoken(first).count) { return first }
        return s
    }
    /// "...risposta. Iscriviti al canale e attiva la campanella per non perderti nulla" -> "...risposta. Iscriviti al canale."
    /// Restano le parole del modello, nella sua lingua: si toglie solo la coda dell'invito. Senza un punto dove tagliare, resta intero.
    static func shortenInvite(_ s: String) -> String {
        guard ora.senzaSaluti, let m = ScriptParser.find(ScriptParser.callToAction, in: s) else { return s }
        let head = String(s[..<m.lowerBound]), verb = String(s[m])
        var tail = String(s[m.lowerBound...]), rest = ""
        if let e = tail.firstIndex(where: { ".!?…".contains($0) }) {
            rest = String(tail[tail.index(after: e)...])
            tail = String(tail[...e])
        }
        if ScriptParser.spoken(tail).count <= 8 { return s }
        let after = String(tail.dropFirst(verb.count))
        guard let c = ScriptParser.find(inviteTail, in: after) else { return s }
        var short = verb + String(after[..<c.lowerBound])
        if short.count == verb.count {
            switch verb.lowercased() {   // il verbo da solo resta appeso
            case "segui": short += " il canale"
            case "iscriviti", "iscrivetevi": short += " al canale"
            case "follow": short += " the channel"
            default: break
            }
        }
        return head + short + (tail.hasSuffix("!") ? "!" : ".") + rest
    }
    /// Dove comincia la parte dell'invito che si puo' togliere ("per scoprire...", "e attiva la campanella...").
    private static let inviteTail = #"\s*[,;:]\s|\s+(?:per|e|ed|cosi'?|così|se|para|y|si|pour|et|for|to(?!\s+(?:the|our|my|this))|and|so|um|für|und|damit)\s"#

    /// Sistema apertura e chiusura di uno Short (nei video lunghi si tocca solo il primo capitolo, con `stripFillers`).
    static func fixHook(_ lines: inout [String]) {
        guard !lines.isEmpty else { return }
        lines[0] = shortenHook(stripFillers(lines[0]))
        lines[lines.count - 1] = shortenInvite(lines[lines.count - 1])
    }
    /// Difetti che stanno solo nella prima frase: basta riscrivere quella.
    static func siRitocca(_ difetto: String) -> Bool { difetto.contains("gancio") }

    /// Difetti che il codice non puo' correggere da solo: vanno al Critico e fanno ritentare lo Sceneggiatore.
    static func hookProblems(lines: [String], title: String, topic: String = "", long: Bool = false) -> [String] {
        guard let first = lines.first else { return [] }
        var out: [String] = []
        if ScriptParser.spoken(first).count > (long ? ora.gancioLungo : ora.gancio) { out.append("gancio troppo lungo") }
        if !ScriptParser.overlap(title, lines.prefix(long ? 3 : 2).joined(separator: " ")) { out.append("il gancio non mantiene il titolo") }
        if isOffTopic(lines: lines, title: title, topic: topic) { out.append(offTopic) }
        if !long {
            let n = lines.reduce(0) { $0 + ScriptParser.spoken($1).count }
            if n < ora.paroleMin { out.append("testo troppo corto (\(n) parole)") }
            if n > ora.paroleMax { out.append("testo troppo lungo (\(n) parole)") }
        }
        return out
    }

    /// Difetto che blocca: un video che parla d'altro non si fa.
    static let offTopic = "il testo non parla dell'argomento"
    /// Guarda le frasi, non solo il titolo: quando il titolo del modello non va, al suo posto c'e' l'argomento stesso.
    /// Argomento e testo in lingue diverse (argomento scritto in italiano per un canale inglese) non si possono confrontare.
    static func isOffTopic(lines: [String], title: String, topic: String) -> Bool {
        let text = lines.joined(separator: " ")
        if ScriptParser.content(topic).isEmpty || ScriptParser.overlap(topic, text) { return false }
        if ScriptParser.overlap(topic, title) && ScriptParser.overlap(title, text) { return false }
        if let a = ScriptParser.language(topic), let b = ScriptParser.language(text), a != b { return false }
        return true
    }

    static var maxTitleWords: Int { ora.cartello }
    static var maxNarrationWords: Int { ora.frase }
    static let speechLead = 0.12  // pausa prima di ogni frase (s): breve, ritmo da Short
    static var minShot: Double { ora.scenaMinima }
    static let maxShots = 12
    static let maxLongShots = 60
    static let maxShortsSeconds: Double = 180

    /// Corregge lo spec in place e restituisce l'elenco dei problemi trovati (per il log del QA).
    @discardableResult
    static func enforce(_ p: inout VideoProject, channel: Channel) -> [String] {
        var issues: [String] = []
        let m = misure(channel.id), maxTitleWords = m.cartello, maxNarrationWords = m.frase, minShot = m.scenaMinima
        if p.shots.isEmpty {
            // niente testo inventato: senza copione il video non si fa (render lo rifiuta)
            return ["nessuna scena: il copione manca"]
        }
        let limit = p.isLong ? maxLongShots : maxShots
        if p.shots.count > limit {
            issues.append("troppi shot (\(p.shots.count)): tagliati a \(limit)")
            p.shots = Array(p.shots.prefix(limit))
        }
        if m.rivelazione, p.shots.first?.style != .reveal {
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
                    p.shots[i - 1].style = [ShotStyle.flythrough, .city, .turntable].first { $0 != avoid } ?? .flythrough
                }
                continue
            }
            if m.stiliDiversi, i > 0, p.shots[i].style == p.shots[i - 1].style {
                let all = ShotStyle.nuovi
                let next = all[((all.firstIndex(of: p.shots[i].style) ?? 0) + 1) % all.count]
                issues.append("shot \(i + 1): stile ripetuto, cambiato in \(next.rawValue)")
                p.shots[i].style = next
            }
        }
        if p.format == .vertical, p.totalDuration > maxShortsSeconds {
            issues.append("oltre \(Int(maxShortsSeconds)) s: non sarebbe uno Short")
        }
        if p.youtubeTitle.isEmpty { p.youtubeTitle = String(p.topic.prefix(90)) }
        if p.youtubeTitle.count > 100 { p.youtubeTitle = String(p.youtubeTitle.prefix(100)) }
        if m.tagShorts, p.format == .vertical, !p.youtubeTitle.localizedCaseInsensitiveContains("#shorts") {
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
