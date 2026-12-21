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

    static let maxTitleWords = 6
    static let maxNarrationWords = 22
    static let minShot: Double = 2
    static let maxShots = 12
    static let maxShortsSeconds: Double = 180

    /// Corregge lo spec in place e restituisce l'elenco dei problemi trovati (per il log del QA).
    @discardableResult
    static func enforce(_ p: inout VideoProject, channel: Channel) -> [String] {
        var issues: [String] = []
        if p.shots.isEmpty {
            issues.append("nessuno shot: aggiunto uno shot di apertura")
            p.shots = [Shot(style: .reveal, hero: .knot, narration: p.topic, title: p.topic)]
        }
        if p.shots.count > maxShots {
            issues.append("troppi shot (\(p.shots.count)): tagliati a \(maxShots)")
            p.shots = Array(p.shots.prefix(maxShots))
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
}
