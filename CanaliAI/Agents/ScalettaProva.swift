import Foundation

// La scaletta messa sul video nuovo, e il confronto alla fine: le scene che non fanno il loro mestiere si correggono, il resto si dice.
extension Scaletta {
    struct Differenza: Equatable { var scena: Int?; var cosa: String }

    /// Secondi di una frase letta a voce (2,6 parole al secondo e un respiro), o quelli veri se il video e' gia' girato.
    static func dura(_ s: Shot, girato: Bool) -> Double { girato ? s.duration : max(RuleBook.minShot, Double(ScriptParser.spoken(s.narration).count) / 2.6 + 0.5) }

    /// Quale scena dell'esempio corrisponde alla nostra `i` di `n`: stessa posizione nel racconto; la prima e l'ultima restano prima e ultima.
    func pari(_ i: Int, di n: Int) -> Scena? {
        guard !scene.isEmpty else { return nil }
        if i <= 0 { return scene.first }
        if i >= n - 1 { return scene.last }
        guard n > 2, scene.count > 2 else { return scene[min(i, scene.count - 1)] }
        return scene[1 + min(scene.count - 3, (i - 1) * (scene.count - 2) / (n - 2))]
    }

    // MARK: - Metterla sul video

    /// Ritmo, inquadrature, movimento, scritte, colori. Le frasi e i fatti restano quelli scritti da noi: qui si dividono o si uniscono, mai si inventano.
    func applica(_ p: inout VideoProject, lookBloccato: Bool = false) {
        guard !p.shots.isEmpty, !scene.isEmpty else { return }
        if !lookBloccato, let look { p.setLook(look, variant: variante, brand: p.brandPalette == true ? p.palette : nil) }
        if let atmosfera { p.mood = atmosfera }
        if ossatura == .duello, p.shots.contains(where: { $0.duel != nil }) { duello(&p); return }
        ritmo(&p)
        let n = p.shots.count
        for i in p.shots.indices {
            guard let s = pari(i, di: n) else { continue }
            p.shots[i].style = i == 0 ? .reveal : stile(s, prima: p.shots[i - 1].style, i)
            if s.scritte { if p.shots[i].title.isEmpty { p.shots[i].title = Self.scritta(p.shots[i].narration) } }
            else if s.da == .visto, i > 0, !(p.isLong && p.shots[i].chapter != p.shots[i - 1].chapter) { p.shots[i].title = ""; p.shots[i].subtitle = "" }
        }
        numera(&p)
    }

    /// Movimento e campo scelgono la scena 3D, senza ripeterla due volte di fila.
    private func stile(_ s: Scena, prima: ShotStyle, _ i: Int) -> ShotStyle {
        let voglio: [ShotStyle] = switch (s.moto, s.campo) {
        case (.rapido, .largo): [.flythrough, .city, .orbs]
        case (.rapido, _): [.flythrough, .turntable, .city]
        case (_, .largo): [.city, .orbs, .flythrough]
        case (_, .stretto): [.turntable, .orbs, .reveal]
        case (_, .medio): i % 2 == 0 ? [.turntable, .orbs, .city] : [.orbs, .turntable, .city]
        }
        return voglio.first { $0 != prima } ?? .orbs
    }

    /// Tagli piu' fitti: le frasi lunghe si dividono dove c'e' una pausa vera. Piu' radi: due frasi corte stanno nella stessa scena.
    private func ritmo(_ p: inout VideoProject) {
        let vista = scene.contains { $0.da == .visto }
        guard vista || scene.count > p.shots.count, ossatura != .duello else { return }
        let voluta = max(RuleBook.minShot, secondi / Double(max(1, scene.count)))
        func media() -> Double { p.shots.reduce(0) { $0 + Self.dura($1, girato: false) } / Double(p.shots.count) }
        let massimo = min(Self.massimo(p.isLong), max(scene.count, p.shots.count))
        var ferme: Set<UUID> = []
        while media() > voluta * 1.35, p.shots.count < massimo {
            guard let i = p.shots.indices.filter({ !ferme.contains(p.shots[$0].id) }).max(by: { ScriptParser.spoken(p.shots[$0].narration).count < ScriptParser.spoken(p.shots[$1].narration).count }) else { break }
            guard let (a, b) = Self.dividi(p.shots[i].narration) else { ferme.insert(p.shots[i].id); continue }
            var due = p.shots[i]
            due.id = UUID(); due.narration = b; due.title = ""; due.subtitle = ""; due.data = nil; due.wordTimes = nil; due.speech = 0
            p.shots[i].narration = a; p.shots[i].wordTimes = nil; p.shots[i].speech = 0
            p.shots.insert(due, at: i + 1)
        }
        while vista, media() < voluta / 1.8, p.shots.count > max(4, scene.count) {
            let coppie = (1..<(p.shots.count - 2)).filter { p.shots[$0].chapter == p.shots[$0 + 1].chapter && p.shots[$0].media == nil && p.shots[$0 + 1].media == nil }
            guard let i = coppie.min(by: { parole(p, $0) < parole(p, $1) }), parole(p, i) <= RuleBook.maxNarrationWords * 3 / 2 else { break }
            p.shots[i].narration += " " + p.shots[i + 1].narration
            p.shots[i].facts = p.shots[i].facts.map { $0 + (p.shots[i + 1].facts ?? []) } ?? p.shots[i + 1].facts
            p.shots.remove(at: i + 1)
        }
    }
    private func parole(_ p: VideoProject, _ i: Int) -> Int { ScriptParser.spoken(p.shots[i].narration).count + ScriptParser.spoken(p.shots[i + 1].narration).count }

    /// Solo a fine frase, ai due punti, al punto e virgola o a una virgola seguita da una congiunzione: i due pezzi devono reggere da soli.
    /// Un punto che non chiude la frase: "dott. Rossi", "753 a.C. sulle rive", "J. Verne".
    static func abbreviato(_ prima: String, _ dopo: String) -> Bool {
        if dopo.first?.isLowercase == true { return true }
        let w = ScriptParser.fold(prima.split(separator: " ").last.map(String.init) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "(\"'“”«»"))
        return w.contains(".") || w.count == 1 && w.first?.isLetter == true
            || ["dott", "dottssa", "dr", "sig", "sigg", "sigra", "prof", "profssa", "ing", "avv", "arch", "geom", "gen", "col", "cap", "ecc", "etc", "nn", "pag", "pagg", "art", "vol", "fig", "tab", "es", "st", "ss", "mr", "mrs", "ms", "jr", "vs", "ca", "tel"].contains(w)
    }
    static func dividi(_ s: String) -> (String, String)? {
        let meta = s.count / 2
        var meglio: (Int, String, String)?
        for (p, forte) in [(#"[.!?;:]\s+"#, true), (#",\s+(?=(?:ma|pero'|però|mentre|poi|cosi'|così|quindi|perche'|perché|but|while|then|so)\s)"#, false)] {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
                guard let r = Range(m.range, in: s) else { continue }
                var a = String(s[..<r.lowerBound]), b = String(s[r.upperBound...])
                let segno = String(s[r]).trimmingCharacters(in: .whitespaces)
                if segno == ".", abbreviato(a, b) { continue }
                guard ScriptParser.spoken(a).count >= 4, ScriptParser.spoken(b).count >= 4 else { continue }
                a += ["?", "!"].contains(segno) ? segno : "."
                b = ScriptParser.capitalized(b)
                let lontano = abs(s.distance(from: s.startIndex, to: r.lowerBound) - meta) + (forte ? 0 : 6)
                if meglio == nil || lontano < meglio!.0 { meglio = (lontano, a, b) }
            }
        }
        return meglio.map { ($0.1, $0.2) }
    }
    /// Un cartello dalle nostre parole: prima un numero con la sua unita', poi le parole che contano.
    static func scritta(_ frase: String) -> String {
        let parole = frase.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?\"“”«»()")) }.filter { !$0.isEmpty }
        if let i = parole.firstIndex(where: { $0.first?.isNumber == true }) { return ScriptParser.capitalized(parole[i..<min(parole.count, i + 3)].joined(separator: " ")) }
        let utili = Set(ScriptParser.content(frase))
        guard let i = parole.firstIndex(where: { utili.contains(ScriptParser.fold($0)) }) else { return "" }
        var fine = min(parole.count, i + 4)
        // un cartello non finisce su un articolo o una preposizione
        while fine > i + 1, !utili.contains(ScriptParser.fold(parole[fine - 1])) { fine -= 1 }
        return ScriptParser.capitalized(parole[i..<fine].joined(separator: " "))
    }

    /// I numeri di un elenco sono i NOSTRI: si mettono solo se sono d'accordo con quelli detti nel testo o promessi dal titolo.
    private func numera(_ p: inout VideoProject) {
        guard [.elenco, .passi].contains(ossatura), !p.isLong, p.shots.count >= 4 else { return }
        let n = p.shots.count, f: Funzione = ossatura == .elenco ? .punto : .passo
        let miei = p.shots.indices.filter { pari($0, di: n)?.funzione == f }
        let detto = p.shots.contains { ScriptParser.fold($0.narration).range(of: #"\b(?:primo|secondo|terzo|quarto|quinto|numero \w+|al \w+ posto|first|second|third)\b"#, options: .regularExpression) != nil }
        let promesso = Self.numero(ScriptParser.fold(p.youtubeTitle + " " + p.shots[0].narration))
        guard miei.count >= 2, !detto, promesso == nil || promesso == miei.count, scene.contains(where: \.scritte) else { return }
        for (k, i) in miei.enumerated() {
            let x = rovescia ? miei.count - k : k + 1, t = p.shots[i].title.isEmpty ? Self.scritta(p.shots[i].narration) : p.shots[i].title
            p.shots[i].title = "\(x). " + t.split(separator: " ").prefix(RuleBook.maxTitleWords - 1).joined(separator: " ")
        }
    }

    /// Un duello: stesso posto dall'inizio alla fine, primo piano e colpo piu' grande dove li ha l'esempio.
    private func duello(_ p: inout VideoProject) {
        let n = p.shots.count, primo = p.shots.compactMap(\.duel).first?.arena ?? .foresta
        let arena = arena ?? primo
        // la svolta puo' cadere fra due nostre scene: vale quella piu' vicina, ma dentro allo scontro
        let k = scene.firstIndex { $0.funzione == .svolta } ?? scene.count * 7 / 10, giusto = Double(k) / Double(max(1, scene.count - 1)) * Double(n - 1)
        let svolta = p.shots.indices.filter { !(p.shots[$0].duel?.beats.isEmpty ?? true) && $0 < n - 1 }.min { abs(Double($0) - giusto) < abs(Double($1) - giusto) }
        for i in p.shots.indices {
            guard var d = p.shots[i].duel, let s = pari(i, di: n) else { continue }
            d.arena = arena
            if i == svolta {
                d.beats[d.beats.count - 1].mossa = .energia
                d.beats[d.beats.count - 1].forte = true
            } else if s.moto == .rapido, d.beats.count > 1 { for k in d.beats.indices.dropLast() { d.beats[k].forte = false } }
            p.shots[i].duel = d
        }
    }
    /// Il posto dai colori visti: verde bosco, marrone rocce, scuro e freddo tetti. nil = resta quello scelto dalla storia.
    private var arena: DuelScene.Arena? { colori.flatMap { c in c == "verde" ? .foresta : c == "terra" ? .canyon : c == "notte" ? .tetto : nil } }

    // MARK: - Confronto

    /// Cosa non somiglia all'esempio, scena per scena, per FUNZIONE: non conta se le immagini sono diverse, quello e' voluto.
    func differenze(_ p: VideoProject, girato: Bool = false) -> [Differenza] {
        guard !p.shots.isEmpty else { return [Differenza(scena: nil, cosa: "non ci sono scene")] }
        var out: [Differenza] = []
        let n = p.shots.count, tot = p.shots.reduce(0) { $0 + Self.dura($1, girato: girato) }, voluta = secondi / Double(max(1, scene.count)), media = tot / Double(n)
        if tot > secondi * 1.5 || tot < secondi * 0.6 { out.append(.init(scena: nil, cosa: String(format: "dura %.0f secondi invece di %.0f", tot, secondi))) }
        if media > voluta * 1.6 || media < voluta * 0.5 { out.append(.init(scena: nil, cosa: String(format: "cambia scena ogni %.1f secondi, l'esempio ogni %.1f", media, voluta))) }
        for i in p.shots.indices {
            guard let s = pari(i, di: n) else { continue }
            let x = p.shots[i], t = ScriptParser.fold(x.narration)
            if s.funzione == .gancio, domanda, !x.narration.contains("?"), !x.title.contains("?") { out.append(.init(scena: i, cosa: "l'inizio non e' una domanda")) }
            if s.funzione == .gancio, ossatura != .duello, ScriptParser.spoken(x.narration).count > (p.isLong ? 16 : 14) { out.append(.init(scena: i, cosa: "l'inizio e' troppo lungo")) }
            if s.scritte, x.title.isEmpty, x.duel == nil { out.append(.init(scena: i, cosa: "manca la scritta")) }
            if s.da == .visto, !s.scritte, i > 0, !x.title.isEmpty, !(p.isLong && x.chapter != p.shots[i - 1].chapter) { out.append(.init(scena: i, cosa: "c'e' una scritta che l'esempio non ha")) }
            if i > 0, x.duel == nil, x.media == nil, s.moto == .rapido, [.orbs, .turntable].contains(x.style), p.shots[i - 1].style != .flythrough { out.append(.init(scena: i, cosa: "e' troppo lenta")) }
            if ossatura == .duello, x.duel == nil { out.append(.init(scena: i, cosa: "non e' una scena del duello")) }
            if s.funzione == .finale, i == n - 1, ossatura != .duello, !Grounding.isInvite(x.narration), t.range(of: ScriptParser.callToAction, options: .regularExpression) == nil { out.append(.init(scena: i, cosa: "manca la chiusura")) }
        }
        if ossatura == .confronto, let v = p.topicDue {
            let testo = ScriptParser.fold(p.shots.map(\.narration).joined(separator: " "))
            for x in [v.0, v.1] where !ScriptParser.overlap(x, testo) { out.append(.init(scena: nil, cosa: "non parla di \(x)")) }
        }
        return out
    }
    /// Quanto somiglia per costruzione, 0...100.
    func somiglianza(_ p: VideoProject, girato: Bool = false) -> Int {
        let d = differenze(p, girato: girato), generali = d.filter { $0.scena == nil }.count
        let sbagliate = Set(d.compactMap { $0.scena }).count
        return max(0, 100 - generali * 15 - sbagliate * 60 / max(1, p.shots.count))
    }

    /// Confronta e sistema, al massimo tre giri. Quello che resta e' da dire all'utente.
    @discardableResult
    func correggi(_ p: inout VideoProject, channel: Channel) -> [Differenza] {
        for _ in 0..<3 {
            let d = differenze(p)
            if d.isEmpty { break }
            let prima = p
            for x in d {
                guard let i = x.scena, p.shots.indices.contains(i), let s = pari(i, di: p.shots.count) else { continue }
                switch x.cosa {
                case "manca la scritta": p.shots[i].title = Self.scritta(p.shots[i].narration)
                case "c'e' una scritta che l'esempio non ha": p.shots[i].title = ""; p.shots[i].subtitle = ""
                case "e' troppo lenta": p.shots[i].style = stile(s, prima: p.shots[i - 1].style, i)
                case "l'inizio e' troppo lungo": p.shots[i].narration = RuleBook.shortenHook(RuleBook.stripFillers(p.shots[i].narration), limit: p.isLong ? 16 : 14)
                case "l'inizio non e' una domanda":
                    // se una delle prime frasi e' gia' una domanda va davanti; se no resta com'e' e si dice
                    if let q = p.shots.indices.prefix(3).dropFirst().first(where: { p.shots[$0].narration.hasSuffix("?") && ScriptParser.spoken(p.shots[$0].narration).count <= 14 }), !p.isLong {
                        let a = p.shots[i].narration, fa = p.shots[i].facts
                        p.shots[i].narration = p.shots[q].narration; p.shots[i].facts = p.shots[q].facts
                        p.shots[q].narration = a; p.shots[q].facts = fa
                    }
                default: break
                }
            }
            RuleBook.enforce(&p, channel: channel)
            if p == prima { break }
        }
        return differenze(p)
    }
    /// Una riga per la chat dopo il rendering.
    func esito(_ p: VideoProject) -> String {
        let d = differenze(p, girato: p.status == .rendered)
        let sue = p.shots.isEmpty ? 0 : p.totalDuration / Double(p.shots.count)
        var t = "Confrontato con l'esempio: \(p.shots.count) scene (l'esempio \(scene.count)), una ogni \(String(format: "%.1f", sue).replacingOccurrences(of: ".", with: ",")) secondi."
        if d.isEmpty { t += " La sequenza torna." } else { t += " Non torna del tutto: " + Array(Set(d.map(\.cosa))).sorted().prefix(3).joined(separator: "; ") + "." }
        return t
    }
}

extension VideoProject {
    /// I due nomi di "A contro B".
    var topicDue: (String, String)? { Storie.sfidanti(topic) }
}
