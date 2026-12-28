import Foundation

/// Tono, argomento e visibilita' di un canale, detti in chat: si capiscono senza modello, che su queste frasi sceglieva spesso "impara".
/// Solo quando e' chiaro che si parla del canale o di tutti i suoi video: un video solo, una domanda, un "se" o un "non" li decide il modello.
enum ComandoCanale {
    struct Letto: Equatable {
        /// tone, niche o privacy: i nomi di ChatStore.perform.
        var campo: String
        /// nil = l'ha chiesto senza dire come: si domanda.
        var valore: String?
        /// "parla anche di...": si aggiunge a quello che c'e'.
        var aggiunge = false
        /// Il canale nominato, o "il canale" detto e basta.
        var canale: String?, nominaCanale = false
        var azione: ChatBrain.Action { .init(name: "imposta", channel: canale, field: campo, value: valore) }
    }

    private static func c(_ m: String, _ t: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
    private static let sigle = ["ke": "che", "nn": "non", "x": "per", "xke": "perché", "xche": "perché", "cn": "con", "qsto": "questo", "qst": "questo", "sn": "sono", "cmq": "comunque"]
    /// Il titolo com'e', o senza l'articolo ("Il Mare in Casa" -> "mare in casa") se restano almeno due parole.
    private static func nomi(_ titolo: String) -> [String] {
        let w = ScriptParser.words(titolo)
        guard let p = w.first, w.count > 2, ["il", "lo", "la", "i", "gli", "le", "l"].contains(p) else { return [w.joined(separator: " ")] }
        return [w.joined(separator: " "), w.dropFirst().joined(separator: " ")]
    }
    /// Il canale scritto nel messaggio, anche senza articolo e senza accenti.
    static func nominato(_ s: String, _ titoli: [String]) -> String? {
        let t = " " + ScriptParser.words(s).joined(separator: " ") + " "
        return titoli.compactMap { x in nomi(x).filter { !$0.isEmpty && t.contains(" \($0) ") }.map(\.count).max().map { (x, $0) } }.max { $0.1 < $1.1 }?.0
    }

    static func leggi(_ messaggio: String, titoli: [String] = []) -> Letto? {
        var s = messaggio.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        guard !s.isEmpty, s.count <= 200, !s.contains("?"), !s.contains("://") else { return nil }
        s = s.split(separator: " ").map { sigle[$0.lowercased()] ?? String($0) }.joined(separator: " ")
        s = s.replacingOccurrences(of: #"(?i)\bd ora\b"#, with: "d'ora", options: .regularExpression)
        // il nome del canale diventa "canale": le regole qui sotto non devono leggerne le parole
        let chi = nominato(s, titoli)
        if let chi { for n in nomi(chi) where !n.isEmpty {
            let m = "\\b" + n.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"[^a-z0-9]+"#) + "\\b", t = ScriptParser.foldSame(s)
            guard let r = t.range(of: m, options: .regularExpression) else { continue }
            let a = s.index(s.startIndex, offsetBy: t.distance(from: t.startIndex, to: r.lowerBound)), b = s.index(s.startIndex, offsetBy: t.distance(from: t.startIndex, to: r.upperBound))
            s.replaceSubrange(a..<b, with: "canale"); break
        } }
        s = s.replacingOccurrences(of: #"(?i)\bcanale canale\b"#, with: "canale", options: .regularExpression)
        let t = ScriptParser.foldSame(s)
        func pezzo(_ r: Range<String.Index>) -> String { String(s.dropFirst(t.distance(from: t.startIndex, to: r.lowerBound)).prefix(t.distance(from: r.lowerBound, to: r.upperBound))) }
        /// Quello che viene dopo `m`, com'e' scritto.
        func dopo(_ m: String) -> String? { t.range(of: m, options: .regularExpression).map { pezzo($0.upperBound..<t.endIndex) } }

        // un lamento o una domanda senza "?" ("i miei video non li guarda nessuno, che devo fare"), un rinvio, un'eccezione, due ordini insieme: decide il modello
        if c(#"\b(?:perche'?|come mai|sapere|capire|capisco|spiega\w*|aiut\w+|purtroppo|quando|quasi|che (?:cosa )?(?:devo|posso|dovrei|faccio)|cosa (?:devo|posso|dovrei|faccio)|domani|dopodomani|stasera|stanotte|tranne|eccetto|a parte|(?:e|poi|e poi) pubblica\w*)\b"#, t) { return nil }
        // una domanda, un dubbio, una regola, un video solo o un'altra cosa: non e' per qui
        if OrdineChiaro.domanda(s) || c(#"\b(?:se|magari|forse|chissa|aspetta|regol\w+|voce|voci|musica|copertina|banner|descrizione|calendario|rifai|rifallo|cerca|scrivi|titol[oi])\b"#, t) { return nil }
        if c(#"\b(?:un|uno|una|il|lo|la|questo|quel|quello|quest'|l'ultimo|ultimo|prossimo|altro|due|tre|quattro|\d+) ?(?:video|shorts?|puntata|storia)\b"#, t) { return nil }
        if c(#"\b(?:un|uno|nuovo|altro|secondo|crea\w*|apri\w*|apriamo) (?:nuovo |altro |bel )?canale\b"#, t) { return nil }
        // "non in elenco" e "non li veda nessuno" sono valori, "il tono non va" e' un motivo: gli altri "non" fermano tutto
        let senza = ScriptParser.replace(#"\bnon in elenco\b|\bnon (?:li |lo |la |si )?(?:dev\w+ |dov\w+ |poss\w+ |puo'? )?(?:ved\w+|guard\w+)\b|\bnon (?:va|vanno|mi piace|mi convince)\b"#, in: t, with: " ")
        if c(#"\bnon\b"#, senza) { return nil }
        let vuole = c(#"\b(?:cambi\w*|modific\w*|mett\w*|pass\w*|impost\w*|vogli\w*|vorr\w*|fai|fa'|fall\w*|facci\w*|usa|dev\w*|dovr\w*|dagli|dai|serv\w*|abbia|tien\w*|lasci\w*|diventa\w*|sia|siano|aggiung\w*|spost\w*|port\w*|trasform\w*|rend\w*|caric\w*|da (?:ora|adesso|oggi)|d'ora|basta)\b|:"#, t)
        let cambia = c(#"\b(?:cambi\w*|modific\w*|rived\w*|altr[oa]|divers[oa]|nuov[oa])\b"#, t)
        guard vuole || cambia else { return nil }
        let nomina = c(#"\bcanale\b"#, t)
        func fatto(_ campo: String, _ v: String?, aggiunge: Bool = false) -> Letto? {
            if let v, v.count > 120 || ScriptParser.words(v).count > 16 { return nil }
            return .init(campo: campo, valore: v, aggiunge: aggiunge, canale: chi, nominaCanale: nomina)
        }

        // chi vede i video
        let tuttiIVideo = c(#"\bi (?:miei |nostri |prossimi )?video\b|\bcanale\b|\bvisibilita\b|\bprivacy\b"#, t)
        // "i video che carico sono privati" e "li guardano tutti" raccontano: per cambiare serve un ordine
        let ordina = c(#"\b(?:cambi\w*|modific\w*|mett\w*|pass\w*|impost\w*|vogli\w*|vorr\w*|fai|fa'|fall\w*|facci\w*|dev[eio]\w*|dovr\w*|tien\w*|lasci\w*|diventa\w*|sia|siano|rend\w*|carica(?:li|mi|re)?|da (?:ora|adesso|oggi)|d'ora)\b|:"#, t)
        // "i video privati rendili pubblici": ci sono tutti e due, quello che c'e' adesso e quello che vuole
        let opposti = c(#"\b(?:privat|nascost)[oiae]\b"#, t) && c(#"\bpubblic(?:i|o|a|he)\b"#, t)
        if tuttiIVideo, ordina, !opposti {
            let vede = #"(?:ved\w+|guard\w+)"#
            if c(#"\bnon in elenco\b|\b(?:chi ha|col|con il|avendo|solo con|tramite) (?:il )?link\b"#, t) { return fatto("privacy", "non in elenco") }
            if c(#"\bprivat[oiae]\b|\bnascost[oiae]\b|\b"# + vede + #" (?:solo|soltanto|solamente) io\b|\b(?:solo|soltanto) io\b.{0,20}\b"# + vede + #"|\bnessuno\b.{0,20}\b"# + vede + #"|\bnon\b.{0,20}\b"# + vede + #" nessun"#, t) { return fatto("privacy", "privato") }
            if c(#"\bpubblic(?:i|o|he)\b|\bvisibil\w+(?: \w+){0,3}[ :]+(?:a tutti|pubblica)\b|\b"# + vede + #" (?:da )?tutti\b|\btutti (?:(?!e )\w+ ){0,2}"# + vede, t) { return fatto("privacy", "pubblico") }
            if cambia, c(#"\b(?:visibilita|privacy)\b|\bchi (?:puo'?|possa|deve) "# + vede, t) { return fatto("privacy", nil) }
        }

        // il tono
        if c(#"\btono\b"#, t) {
            let dietro = #"\btono\b(?:[ ,:]+(?:(?:del|al|nel|sul|per il|di questo|questo)? ?canale|dei (?:miei |nostri )?video|nei video|per i video|dev'essere|deve essere|deve diventare|sia|fallo|mettilo|rendilo|cambialo|cambiamolo|lo voglio|lo vorrei|non va|non mi piace|non mi convince|e|in|a|con|uno|un po'|un|invece|adesso|ora|:)(?=[ ,:]|$))*[ ,:]*"#
            var v = dopo(dietro) ?? ""
            // "mettilo piu' allegro come tono"
            if v.isEmpty, let r = t.range(of: #"\bcome tono\b"#, options: .regularExpression) {
                let prima = t[..<r.lowerBound]
                if let k = prima.range(of: #"^.*\b(?:fallo|mettilo|rendilo|lo voglio|lo vorrei|voglio|vorrei|metti|mettici|usa|canale)\b"#, options: .regularExpression) { v = pezzo(k.upperBound..<r.lowerBound) }
            }
            v = coda(v)
            if v.isEmpty { return cambia ? fatto("tone", nil) : nil }
            let f = ScriptParser.fold(v)
            guard ScriptParser.words(v).count <= 9, !c(#"^(?:di|dei|del\w*|degli|musical\w+|che(?! \w+[aeo]\b)|video|canale)\b|\b(?:video|short)\b"#, f), !c(#"\b(?:rest\w+|cosi'?|uguale|stesso|com'e'?)$|^(?:deve|resti|va) "#, f) else { return nil }
            return fatto("tone", ScriptParser.replace(#"^(?:molto |davvero )?piu'? "#, in: v, with: ""))
        }

        // di che cosa parla
        let argomento = #"\b(?:argomento|argomenti|tema|temi|nicchia)\b"#
        // il tema scuro e' dell'app; "cambiamo argomento" da solo e' della chiacchierata; "porta il canale sul Mac" non dice di che cosa parla
        if c(#"\btema (?:\w+ )?(?:scuro|chiaro|dark|light|nero|bianco|notturno|automatico)\b|\b(?:all'|dell'|nell')app\b"#, t) || !nomina && c(#"\bcambiamo (?:argomento|tema)\b|\bparliamo\b"#, t) { return nil }
        func niche(_ v: String, aggiunge: Bool = false) -> Letto? {
            c(#"\b(?:canale|account|mac|macbook|iphone|ipad|telefono|cellulare|computer|pc|google|gmail|invito|app|e-?mail|cartella)\b"#, ScriptParser.fold(v)) ? nil : fatto("niche", v, aggiunge: aggiunge)
        }
        if nomina || c(argomento, t) {
            if let r = t.range(of: #"\baggiung\w+ "#, options: .regularExpression), c(argomento, t) {
                let v = coda(ScriptParser.replace(#"^(?:anche |pure )|[ ,:]*\b(?:a|agl|agli|ai|all'|al|come|negli|nei|tra gli|fra gli) ?(?:argomenti|temi|argomento|tema|nicchia)\b(?: (?:del|di) canale)?[ :]*"#, in: pezzo(r.upperBound..<t.endIndex), with: " "))
                return v.isEmpty ? fatto("niche", nil) : niche(v, aggiunge: true)
            }
            if nomina, let v = dopo(#"\b(?:canale|deve|dovrebbe|adesso|ora|poi|avanti|oggi|che)\b(?: \w+){0,2}? (?:parla\w*|parli|tratta\w*|tratti|occup\w+)(?: (?:adesso|ora|solo|soltanto|un po'|sempre))* (?:anche |pure )?(?:di |d'|del |dello |della |dei |degli |delle |dell')"#).map(coda), !v.isEmpty,
               c(#"\b(?:dev\w*|dovr\w*|vogli\w*|vorr\w*|facci\w+|fai|adesso|ora|oggi)\b"#, t) {
                return niche(v, aggiunge: c(#"\b(?:anche|pure)\b"#, t))
            }
            if nomina, let v = dopo(#"(?:\bspost\w+ (?:il )?canale|\bcanale (?:lo voglio|lo vorrei|spostalo|mettilo|passa|diventa)|\b(?:porta|passa) (?:il )?canale) (?:(?:a parlare di|su|sul|sullo|sulla|sui|sugli|sulle) |sull')"#).map(coda), !v.isEmpty { return niche(v) }
            if c(argomento, t), !c(#"\bvideo\b"#, t) {
                // "come tema metti i vulcani", "cambia argomento: i vulcani"
                if let v = dopo(argomento + #"(?:[ ,:]+(?:(?:del|al|nel|sul|per il|di questo)? ?canale|principale|nuovo|e|in|con|metti|mettici|mettilo|fallo|diventa|sia|deve essere|lo voglio|:)(?=[ ,:]|$))*[ ,:]*"#).map(coda), !v.isEmpty {
                    guard !c(#"^(?:di|dei|del\w*|degli|che)\b"#, ScriptParser.fold(v)) else { return nil }
                    return niche(v)
                }
                if cambia { return fatto("niche", nil) }
            }
        }
        return nil
    }

    /// Via le cortesie e il canale in fondo al valore, e la virgola davanti.
    private static func coda(_ s: String) -> String {
        var v = s
        for _ in 0..<3 {
            v = ScriptParser.replace(#"[ ,]+(?:(?:al|nel|sul|per il|del|su|per|di)? ?(?:questo )?canale|per favore|per piacere|grazie|d'ora in (?:poi|avanti)|da (?:ora|adesso|oggi)(?: in (?:poi|avanti))?|nei video|per i video|dei video|invece)$"#, in: v, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " ,:;.!\"«»"))
        }
        return c(#"^(?:per|del|al|nel|sul|su|di|a|il)$"#, ScriptParser.fold(v)) ? "" : v
    }

    /// Il valore nuovo messo nel canale: "anche di fiori" si aggiunge a quello di cui parla gia'.
    static func unisci(_ vecchio: String, _ nuovo: String) -> String {
        let v = vecchio.trimmingCharacters(in: CharacterSet(charactersIn: " .,;")), n = nuovo.trimmingCharacters(in: .whitespaces)
        if v.isEmpty || ScriptParser.fold(n).contains(ScriptParser.fold(v)) { return n }
        return ScriptParser.fold(v).contains(ScriptParser.fold(n)) ? v : v + ", " + n
    }
    /// "come faccio a cambiare chi vede i video?", "conviene metterli pubblici?": chi scrive vuole sapere, non cambiare. Il modello piccolo a volte li prendeva per ordini.
    static func soloDomanda(_ s: String) -> Bool {
        ScriptParser.find(#"^\W*(?:(?:e|ma|scusa|senti|ciao)\W+)*(?:come (?:faccio|posso|si|mai|funziona)|cosa|che (?:cosa|differenza|succede)|perche|quando|quant[oi]|dove|chi|posso|si puo'?|conviene|e'? meglio)\b|\bsecondo te\b|\bse (?:metto|li metto|metti|lo metto|cambio)\b"#, in: ScriptParser.fold(s)) != nil
    }
    /// "privato", "chi ha il link", "tutti"... nil = non si capisce: si chiede, non si indovina.
    static func visibilita(_ s: String) -> Privacy? {
        let t = ScriptParser.fold(s)
        if c(#"elenco|unlisted|\blink\b"#, t) { return .unlisted }
        if c(#"privat|private|nascost|solo (?:io|a me|per me)|nessuno|non (?:e' |sia )?(?:pubblic|visibil)"#, t) { return .private }
        return c(#"pubblic|public|tutti|chiunque"#, t) ? .public : nil
    }
    /// "short", "lunghi", "tutti e due".
    static func tipo(_ s: String) -> ContentMix? {
        let t = ScriptParser.fold(s), corti = c(#"\bshorts?\b|\bcort|\bbrev"#, t), lunghi = c(#"\blung|\blong\b"#, t)
        if corti && lunghi || c(#"entramb|both|tutti e due|tutte e due|mist|\+"#, t) { return .both }
        return corti ? .shorts : lunghi ? .long : nil
    }
}
