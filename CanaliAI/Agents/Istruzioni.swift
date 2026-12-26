import Foundation

/// Le istruzioni del canale: 8 domande, un video di prova, le correzioni, "va bene cosi'". Solo dati e regole, niente schermo.
extension IstruzioniCanale {
    static let domande: [Passo] = [.tema, .pubblico, .esempi, .voce, .aspetto, .ritmo, .evita, .decide]
    var numero: Int? { Self.domande.firstIndex(of: passo).map { $0 + 1 } }
    static func dopo(_ p: Passo) -> Passo { let t = Passo.allCases; return t.firstIndex(of: p).flatMap { $0 + 1 < t.count ? t[$0 + 1] : nil } ?? .fatte }
    static func prima(_ p: Passo) -> Passo { domande.firstIndex(of: p).map { domande[max(0, $0 - 1)] } ?? (p == .prova ? .decide : p) }

    static func titolo(_ p: Passo) -> String {
        switch p {
        case .tema: "Di cosa parla"
        case .pubblico: "Per chi"
        case .esempi: "Esempi che ti piacciono"
        case .voce: "Voce e musica"
        case .aspetto: "Aspetto"
        case .ritmo: "Quanti video e a che ora"
        case .evita: "Cosa evitare"
        case .decide: "Chi decide"
        case .prova: "Video di prova"
        case .giudizio: "Cosa cambiare"
        case .fatte: "Istruzioni finite"
        }
    }
    static func chiede(_ p: Passo) -> String {
        switch p {
        case .tema: "Di cosa parla il canale?"
        case .pubblico: "Per chi sono i video?"
        case .esempi: "Hai 2 o 3 esempi che ti piacciono? Raccontameli a parole, oppure mandami foto o video tuoi con la graffetta. Prendo solo il modo di farli, non copio niente."
        case .voce: "Che voce uso? E la musica di sottofondo?"
        case .aspetto: "Che aspetto devono avere?"
        case .ritmo: "Quanti video pubblico al giorno, e a che ora? Per esempio \"2 al giorno alle 13 e alle 20\"."
        case .evita: "C'e' qualcosa da evitare?"
        case .decide: "Chi decide cosa fare e cosa pubblicare?"
        case .prova: "Le istruzioni ci sono. Adesso faccio un video di prova: non esce su YouTube. Scrivi \"fai la prova\", oppure \"fai la prova su...\" con un argomento."
        case .giudizio: "Guarda il video di prova. Scrivi cosa cambiare, una cosa per volta: diventa una regola di questo canale. Poi \"rifai la prova\", oppure \"va bene cosi'\"."
        case .fatte: "Le istruzioni sono finite."
        }
    }

    /// Risposte pronte da toccare. La prima e' la proposta dell'app, ricavata dal canale e dai video gia' pubblicati.
    static func pronte(_ p: Passo, canale c: Channel, letti d: DatiCanale? = nil) -> [String] {
        switch p {
        case .tema:
            let parole = temi(d?.video.filter { $0.visibilita == "public" }.map(\.titolo) ?? [])
            return ([c.niche] + (parole.isEmpty ? [] : [parole.joined(separator: ", ")])).filter { !$0.isEmpty }
        case .pubblico: return uniche([c.istruzioni?.risposte["pubblico"], "Tutti", "Ragazzi", "Chi parte da zero", "Appassionati"])
        case .esempi: return ["Nessun esempio", "Racconti con un inizio forte e un fatto per volta", "Spiegazioni calme con immagini grandi"]
        case .voce: return ["Lascia com'e' adesso", "Donna, con musica", "Uomo, con musica", "Donna, senza musica", "Uomo, senza musica"]
        case .aspetto: return ["Decidi tu per ogni video"] + VideoLook.allCases.map(\.label)
        case .ritmo: return ["1 al giorno, orario scelto da te", "2 al giorno alle 13 e alle 20", "3 al giorno alle 12, alle 17 e alle 21"]
        case .evita: return ["Niente da evitare", "Politica e cronaca nera", "Parolacce", "Toni da allarme"]
        case .decide: return [ChiDecide.insieme, .io, .lui].map(\.label)
        case .prova: return ["Fai la prova"]
        case .giudizio: return ["Va bene cosi'", "Rifai la prova"]
        case .fatte: return []
        }
    }
    private static func uniche(_ l: [String?]) -> [String] { l.compactMap { $0 }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    /// Le parole che tornano in almeno due titoli gia' pubblicati.
    static func temi(_ titoli: [String]) -> [String] {
        var n: [(parola: String, volte: Int)] = []
        for t in titoli {
            for w in Set(ScriptParser.content(t)).sorted() where w.count >= 4 && w != "shorts" {
                if let i = n.firstIndex(where: { ScriptParser.sameWord($0.parola, w) }) { n[i].volte += 1 } else { n.append((w, 1)) }
            }
        }
        return n.filter { $0.volte >= 2 }.sorted { ($1.volte, $0.parola) < ($0.volte, $1.parola) }.prefix(4).map(\.parola)
    }

    // MARK: risposte

    enum Esito: Equatable { case bene(String), riprova(String) }

    /// Mette una risposta nel canale. Vale subito, e tocca solo questo canale.
    static func applica(_ p: Passo, _ detto: String, a c: inout Channel) -> Esito {
        let s = detto.trimmingCharacters(in: .whitespacesAndNewlines), t = ScriptParser.fold(s)
        guard !s.isEmpty else { return .riprova("Scrivi una risposta, o scegline una pronta.") }
        func c_(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        let tua = c_(#"^(?:decidi|scegli|fai|pensaci) tu\b"#), salta = tua || c_(#"^(?:salta|avanti|non (?:lo )?so|boh)$"#)
        var x = c.istruzioni ?? IstruzioniCanale(), detta = String(s.prefix(400)), dico = ""
        switch p {
        case .tema:
            if !salta {
                guard !ScriptParser.content(s).isEmpty, s.contains(where: \.isLetter) else { return .riprova("Bastano poche parole, per esempio \"storia di Roma\".") }
                c.niche = String(s.prefix(300))
            } else if c.niche.isEmpty { return .riprova("Il tema devi dirmelo tu.") }
            detta = c.niche
        case .pubblico:
            if salta { detta = "tutti" }
            if let l = CanaleGuidato.lingue.first(where: { t.contains("in \($0.0)") }) { c.language = l.1; dico = "Lingua: \(l.2)." }
        case .esempi:
            if salta || Self.nessuno(t) { detta = "" }
        case .voce:
            if c_(#"\b(?:donna|femminile|ragazza)\b"#) { c.voiceIdentifier = "" }
            else if c_(#"\b(?:uomo|maschile|ragazzo)\b"#) { c.voiceIdentifier = "supertonic:M1" }
            else if !salta, !c_(#"\b(?:lascia|com'?e'?|adesso|cosi|stessa|solita|music\w*)\b"#) { return .riprova("Dimmi \"donna\" o \"uomo\", con o senza musica. Tutte le voci si provano in Canali > \(c.title) > Voce.") }
            if c_(#"\b(?:senza|niente|no) (?:la )?musica\b"#) { c.music = false } else if c_(#"\bmusica\b"#) { c.music = true }
        case .aspetto:
            if salta || c_(#"^decidi|automatic"#) { c.look = nil; c.lookLocked = nil; detta = "" }
            else if let l = VideoLook.allCases.first(where: { t == ScriptParser.fold($0.label) }) ?? VideoLook.parse(s) { c.look = l; c.lookLocked = true; dico = "Uso sempre \"\(l.label)\"." }
            else { dico = "Lo passo a chi fa le immagini, con le tue parole." }
        case .ritmo:
            if !salta {
                guard let r = QuantiVideo.leggi(t) else { return .riprova("Dimmi quanti video al giorno e, se vuoi, a che ora: \"2 al giorno alle 13 e alle 20\", con le ore precise. Conto a giorni: se ne vuoi meno di uno al giorno scegli \"Decido io\" alla fine.") }
                c.videosPerDay = min(QuantiVideo.massimo, r.quanti)
                c.orariUscita = r.orari.isEmpty ? nil : r.orari
                dico = (r.quanti > QuantiVideo.massimo ? "Ne metto \(QuantiVideo.massimo): di piu' in un giorno non riesco a distanziarli. " : "") + (QuantiVideo.avviso(c.videosPerDay) ?? "")
            }
        case .evita:
            if let v = x.risposte["evita"], !v.isEmpty { Regolino.togli("Evita: " + v, c); Curatore.togli("Evita: " + v, lezioni: &c.lessons, quaderno: &c.quaderno); c.quaderno?.tolte.removeAll { $0.testo == "Evita: " + v } }
            if salta || Self.nessuno(t) { detta = "" }
            else {      // "niente parolacce" -> "parolacce"
                detta = ScriptParser.replace(#"(?i)^(?:evita(?:re)?|niente|no|nessun[oa]?|non voglio|mai)[ ,:]+(?=\S)"#, in: detta, with: "")
                if case .no(let k) = Regolino.scrivi("Evita: " + detta, a: &c) { return .riprova("Questa non posso metterla fra le regole: \(k).") }
            }
        case .decide:
            if tua { return .riprova("Vuoi dire che faccio tutto io? Scegli \"\(ChiDecide.lui.label)\"; oppure \"\(ChiDecide.insieme.label)\": propongo e tu dici si' o no.") }
            guard let d = salta ? .insieme : ChiDecide.allCases.first(where: { t == ScriptParser.fold($0.label) || t.contains(["io": "decido io", "insieme": "insieme", "lui": "tutto"][$0.rawValue]!) }) else { return .riprova("Scegli: \"Insieme\", \"Decido io\" o \"Fa tutto lui\".") }
            c.decide = d; detta = d.label; dico = d.spiega + (d == .lui ? " Parte solo quando accendi il pilota." : "")
        case .prova, .giudizio, .fatte: return .riprova(chiede(p))
        }
        x.risposte[p.rawValue] = detta
        if x.passo == p { x.passo = dopo(p) }
        c.istruzioni = x
        return .bene(dico)
    }

    /// "niente", "nessun esempio", "no grazie": non c'e' niente da segnare. "Niente parolacce" invece e' una risposta.
    private static func nessuno(_ t: String) -> Bool {
        t.range(of: #"^(?:no|niente|nulla|nessun[oa]?|non (?:ne )?ho|non saprei)(?:[ ,]+(?:da evitare|di particolare|in particolare|grazie|esempi|esempio|niente|preferenz[ae]|per (?:ora|adesso)))*[ .!]*$"#, options: .regularExpression) != nil
    }

    // MARK: video di prova, correzioni, va bene cosi'

    /// La correzione resta come regola di questo canale. Quello che e' gia' un'impostazione si cambia li'.
    static func correggi(_ detto: String, a c: inout Channel) -> String {
        let senzaOk = ScriptParser.replace(#"(?i)^(?:ok|si'?|sì|bello|bellissimo|(?:va bene|va benissimo|mi piace)(?: cos[iì]'?)?)[ ,]+(?:ma|pero'?|però|solo che)[ ,]+"#, in: detto.trimmingCharacters(in: .whitespacesAndNewlines), with: "")
        let s = String(senzaOk.prefix(Curatore.massimoTesto))
        var resto = s
        func e(_ m: String) -> Bool {
            guard ScriptParser.fold(s).range(of: m, options: .regularExpression) != nil else { return false }
            resto = ScriptParser.replace("(?i)" + m, in: resto, with: ""); return true
        }
        var x = c.istruzioni ?? IstruzioniCanale(), fatto: [String] = []
        x.correzioni = Array((x.correzioni + [s]).suffix(30))
        c.istruzioni = x
        if e(#"\b(?:senza|niente|togli la|via la|basta) musica\b"#) { c.music = false; fatto.append("musica tolta") }
        if e(#"\b(?:metti|aggiungi|rimetti|voglio) (?:la |un po' di |della )?musica\b"#) { c.music = true; fatto.append("musica accesa") }
        if e(#"\bvoce (?:da |di )?(?:uomo|maschile)\b"#) { c.voiceIdentifier = "supertonic:M1"; fatto.append("voce da uomo") }
        if e(#"\bvoce (?:da |di )?(?:donna|femminile)\b"#) { c.voiceIdentifier = ""; fatto.append("voce da donna") }
        if !fatto.isEmpty {
            // "togli la musica e fai frasi piu' corte": la seconda parte e' una regola
            resto = ScriptParser.replace(#"(?i)^[\s,;.]*(?:(?:e|poi|anche|metti|usa|voglio|una|la|con|ma)\b[\s,;.]*)*|[\s,;.]+(?:e|con|metti|usa|voglio|una|la)?[\s,;.]*$"#, in: resto, with: "")
            var dico = "Fatto per questo canale: \(fatto.joined(separator: ", "))."
            if ScriptParser.spoken(resto).count >= 2 {
                switch Regolino.scrivi(resto, a: &c) {
                case .nuova: dico += " Regola di \(c.title): \"\(resto)\"."
                case .no(let k): dico += " \"\(resto)\" invece non la posso mettere: \(k)."
                case .cera: break
                }
            }
            return dico
        }
        let gia = c.lessons.contains { Curatore.chiave($0) == Curatore.chiave(s) }
        switch Regolino.scrivi(s, a: &c) {
        case .nuova: break
        case .no(let k): return "Questa non la posso mettere fra le regole: \(k)."
        case .cera: return gia || Regolino.libro != nil ? "Questa regola c'e' gia'." : "Scrivimelo con qualche parola in piu', per esempio \"frasi piu' corte\"."
        }
        return "Regola di \(c.title): \"\(s)\"." + (Curatore.ruoli(s).isEmpty ? " Attenzione: voce e musica si regolano in Canali > \(c.title); la regola resta scritta ma chi scrive il testo non puo' applicarla." : "")
    }

    /// "Va bene cosi'": serve un video di prova finito. nil = fatto; se no, che cosa manca.
    static func approva(_ c: inout Channel, prova: VideoProject?, adesso: Date = Date()) -> String? {
        guard var x = c.istruzioni else { return "Prima rispondi alle domande sul canale." }
        guard let prova, prova.id == x.prova, prova.channelId == c.id, prova.status == .rendered || prova.status == .uploaded else { return "Prima serve un video di prova finito: cosi' decidi guardandolo. Scrivi \"fai la prova\"." }
        x.passo = .fatte; x.approvate = adesso; x.messaggio = nil
        c.istruzioni = x
        return nil
    }

    /// Si rifa' da capo: le risposte di prima restano come proposte, e chi aveva gia' detto "va bene" non perde il pilota.
    static func ricomincia(_ c: inout Channel) {
        var x = c.istruzioni ?? IstruzioniCanale()
        x.passo = .tema; x.prova = nil; x.messaggio = nil
        c.istruzioni = x
    }

    // MARK: copia da un altro canale

    enum Parte: String, CaseIterable, Identifiable {
        case pubblico, tono, voce, aspetto, ritmo, evita, decide
        var id: String { rawValue }
        var nome: String { ["pubblico": "per chi", "tono": "tono", "voce": "voce e musica", "aspetto": "aspetto", "ritmo": "quanti video e orari", "evita": "cosa evitare", "decide": "chi decide"][rawValue]! }
    }
    /// Solo le parti scelte. Argomento, memoria, video di prova e pilota non si copiano mai.
    static func copia(_ parti: Set<Parte>, da a: Channel, a c: inout Channel) {
        guard a.id != c.id else { return }
        var x = c.istruzioni ?? IstruzioniCanale()
        let r = a.istruzioni?.risposte ?? [:], come = "come \(a.title)"
        for p in parti {
            switch p {
            case .pubblico: if let v = r["pubblico"] { x.risposte["pubblico"] = v }
            case .tono: c.tone = a.tone
            case .voce: c.voiceIdentifier = a.voiceIdentifier; c.music = a.music; x.risposte["voce"] = r["voce"] ?? come
            case .aspetto: c.look = a.look; c.lookLocked = a.lookLocked; c.allowedLooks = a.allowedLooks; x.risposte["aspetto"] = r["aspetto"] ?? a.look?.label ?? ""
            case .ritmo: c.videosPerDay = a.videosPerDay; c.orariUscita = a.orariUscita; c.produzione = a.produzione; x.risposte["ritmo"] = r["ritmo"] ?? "\(a.videosPerDay) al giorno"
            case .evita: if let e = r["evita"], !e.isEmpty { c.istruzioni = x; _ = applica(.evita, e, a: &c); x = c.istruzioni ?? x }
            case .decide: if let d = a.decide { c.decide = d; x.risposte["decide"] = d.label }
            }
        }
        c.istruzioni = x
    }
}

/// "2 al giorno alle 13 e alle 20"
enum QuantiVideo {
    private static let numeri = ["un": 1, "uno": 1, "una": 1, "due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "quindici": 15, "venti": 20]
    static let massimo = 50
    /// `orari`: minuti dalla mezzanotte (13:30 = 810).
    static func leggi(_ s: String) -> (quanti: Int, orari: [Int])? {
        let t = ScriptParser.fold(s)
        if t.range(of: #"\bsettiman|\bmese\b|\bogni (?:due|tre|2|3) giorni|\b(?:tra|fra) le \d|\bdalle \d"#, options: .regularExpression) != nil { return nil }
        func tutti(_ m: String, _ t: String) -> [[String]] {
            let re = try! NSRegularExpression(pattern: m)
            return re.matches(in: t, range: NSRange(t.startIndex..., in: t)).map { r in (0..<r.numberOfRanges).map { Range(r.range(at: $0), in: t).map { String(t[$0]) } ?? "" } }
        }
        // "alle 13, 17:30 e 8 di sera": dopo "alle" o "ore" contano tutti i numeri di fila
        let una = #"\d{1,2}(?!\d)(?:[:.]\d{2})?(?: e mezza)?(?: d(?:i|el) (?:mattina|mattino|pomeriggio|sera))?"#
        let fila = una + #"(?:\s*(?:,|e)\s*(?:e )?(?:alle |ore )?"# + una + #"(?!\s*(?:video|shorts?|al giorno)))"#
        let pezzi = tutti(#"\b(?:alle|ore|all')\s*("# + fila + "*)", t).map { $0[1] } + tutti("^(" + fila + "+)[ .]*$", t).map { $0[1] }
        var orari: [Int] = []
        for p in pezzi {
            for g in tutti(#"(\d{1,2})(?:[:.](\d{2}))?( e mezza)?(?: d(?:i|el) (mattina|mattino|pomeriggio|sera))?"#, p) {
                guard var h = Int(g[1]), h < 24 else { continue }
                if h < 12, g[4] == "sera" || g[4] == "pomeriggio" { h += 12 }
                let m = h * 60 + (g[3].isEmpty ? min(59, Int(g[2]) ?? 0) : 30)
                if !orari.contains(m) { orari.append(m) }
            }
        }
        let nomi = numeri.keys.joined(separator: "|"), soloOre = !tutti("^(" + fila + "+)[ .]*$", t).isEmpty
        let q = tutti(#"\b(\d{1,3}|\#(nomi))\s*(?:video|shorts?)?\s*(?:al|ogni|per) giorno"#, t).first?[1] ?? (soloOre ? nil : tutti(#"^(?:solo |circa )?(\d{1,3}|\#(nomi))(?:\s*(?:video|shorts?))?(?=$|[ ,.])(?!:|\.\d)"#, t).first?[1])
        guard let quanti = q.flatMap({ Int($0) ?? numeri[$0] }) ?? (orari.isEmpty ? nil : orari.count), quanti >= 1 else { return nil }
        return (quanti, orari.sorted())
    }
    /// Una volta sola, quando si sceglie: poi si fa come dici tu.
    static func avviso(_ n: Int) -> String? {
        n > 3 ? "Va bene, \(n) al giorno. Una cosa sola: tanti video simili in un giorno possono sembrare spam a YouTube. Io li tengo diversi e distanziati." : nil
    }
}

extension Channel {
    /// Il pilota si puo' accendere: hai detto "va bene cosi'" dopo un video di prova, oppure era gia' acceso prima delle istruzioni.
    var pilotaPermesso: Bool { istruzioni?.approvate != nil || pilotaConcesso == true }
    static func mancaPilota(_ c: Channel) -> String {
        "Il pilota automatico di \(c.title) si accende dopo le istruzioni: poche domande, un video di prova e il tuo \"va bene cosi'\". Scrivi \"istruisci \(c.title)\" per farle adesso."
    }
    /// Passa da qui ogni canale salvato: nessuna schermata, chat o lavoro puo' accendere il pilota prima del tuo "va bene cosi'". Chi l'aveva acceso lo tiene.
    mutating func custodisciPilota(prima: Channel?) {
        if prima?.autopilot == true || prima?.pilotaConcesso == true { pilotaConcesso = true }
        if autopilot, prima?.autopilot != true, !pilotaPermesso { autopilot = false }
    }
}

/// Le risposte e le correzioni che valgono come regola del canale finiscono nel libro delle regole, uno solo (Store/RulesStore.swift lo collega).
/// Senza libro (prove della sola logica) restano fra le lezioni del canale, come prima.
enum Regolino {
    enum Esito { case nuova, cera, no(String) }
    struct Libro { var scrivi: (String, Channel) -> Esito, togli: (String, Channel) -> Void }
    nonisolated(unsafe) static var libro: Libro?

    static func scrivi(_ t: String, a c: inout Channel) -> Esito {
        if let libro { return libro.scrivi(t, c) }
        let prima = c.lessons
        c.learn(t)
        return c.lessons == prima ? .cera : .nuova
    }
    static func togli(_ t: String, _ c: Channel) { libro?.togli(t, c) }
}
