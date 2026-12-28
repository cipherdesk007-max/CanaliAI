import Foundation

/// Che cosa c'e' dietro a un link: conta solo l'identificativo del video, il resto dell'indirizzo si butta.
enum LinkVideo: Equatable {
    case video(String, short: Bool)
    case playlist, canale, altroYouTube      // YouTube, ma non un video
    case social(String)                      // TikTok, Instagram...: serve il file
    case sito

    private static func id(_ s: String?) -> String? {
        guard let s, s.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else { return nil }
        return s
    }
    static func leggi(_ u: URL) -> LinkVideo {
        var h = (u.host ?? "").lowercased()
        for p in ["www.", "m.", "music."] where h.hasPrefix(p) { h = String(h.dropFirst(p.count)) }
        let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? [], p = u.pathComponents.filter { $0 != "/" }
        func v(_ n: String) -> String? { q.first { $0.name == n }?.value }
        if h == "youtu.be" { return id(p.first).map { .video($0, short: false) } ?? .altroYouTube }
        if h == "youtube.com" || h == "youtube-nocookie.com" {
            switch p.first?.lowercased() {
            case "watch": return id(v("v")).map { .video($0, short: false) } ?? .altroYouTube
            case "shorts": return id(p.dropFirst().first).map { .video($0, short: true) } ?? .altroYouTube
            case "live", "embed", "v": return id(p.dropFirst().first).map { .video($0, short: false) } ?? .altroYouTube
            case "playlist": return .playlist
            case "channel", "c", "user": return .canale
            case let x? where x.hasPrefix("@"): return .canale
            default: return .altroYouTube
            }
        }
        for (k, nome) in ["tiktok.com": "TikTok", "instagram.com": "Instagram", "facebook.com": "Facebook", "fb.watch": "Facebook", "twitch.tv": "Twitch", "vimeo.com": "Vimeo", "dailymotion.com": "Dailymotion"]
        where h == k || h.hasSuffix("." + k) { return .social(nome) }
        return .sito
    }
    static func indirizzo(_ id: String, short: Bool = false) -> URL { URL(string: short ? "https://www.youtube.com/shorts/\(id)" : "https://www.youtube.com/watch?v=\(id)")! }
}

/// A quali video vale un comando.
enum Quali: Codable, Hashable {
    case daFare, tutti, ultimi(Int), titolo(String), id(String)
}

/// I lavori su YouTube chiesti con parole normali: si capiscono qui, senza modello, anche con errori di battitura o dettati a voce.
/// Nel dubbio NON si capisce: la frase passa alla chat di sempre. Capire non basta mai a fare: prima si mostra l'elenco e si chiede.
enum ComandoYouTube: Equatable {
    enum Cosa: String, Codable, Hashable { case testi, sottotitoli }
    case rifai(URL?, nota: String)
    /// Un video raccontato a parole, scena per scena.
    case descritto([String])
    case canaleNuovo(tema: String?, nome: String?)
    case copertine(Quali)
    case lingue(Quali, Set<Cosa>, lingue: [String])
    case audio(Quali, lingue: [String])
    /// Si e' capito, ma cosi' non si puo' fare: si dice come.
    case spiega(String)

    // MARK: parole

    private static let vocabolario = ["copertina", "copertine", "miniatura", "miniature", "thumbnail", "sottotitoli", "traduzione", "traduzioni", "lingue", "lingua", "canale", "audio", "video", "titoli", "descrizioni", "doppiaggio", "doppiaggi",
                                      "carica", "caricare", "caricami", "metti", "mettere", "mettimi", "aggiungi", "traduci", "ultimi", "tutti", "nuovo", "inglese", "spagnolo", "francese", "tedesco", "portoghese", "ricrea", "rifai", "creiamo", "apriamo"]
    /// Parole vere che somigliano a quelle sopra: non si correggono.
    private static let vere: Set<String> = ["coperta", "coperte", "coperto", "copertura", "coperture", "canile", "canapa", "canali", "banale", "natale", "carico", "carina", "carta", "caccia", "tutto", "tutta", "tutte", "nuova", "nuove", "nuovi", "nuoto", "inglesi", "spagnola", "francesi",
                                            "tedeschi", "lingerie", "ultimo", "ultima", "ultime", "titolo", "gatti", "matti", "fatti", "petti", "letti", "netti", "detti", "metto", "mette", "metta", "adagio", "audace", "carice", "miniera", "miniere", "scarica", "scaricare", "caricato", "caricata", "caricate", "caricati", "traduce", "crediamo", "ricreo", "ricreare", "duetti", "videro", "vide", "viveo", "anale", "canne", "rifa", "ricrealo", "ricreami", "ricrei", "rifallo", "rifammi", "traducili", "traducilo", "caricala", "caricale", "mettile", "mettici", "mettila"]

    /// Distanza con scambio di lettere vicine; oltre `max` non interessa.
    static func distanza(_ a: String, _ b: String, max: Int) -> Int {
        let x = Array(a), y = Array(b)
        if abs(x.count - y.count) > max { return max + 1 }
        var d = [[Int]](repeating: [Int](repeating: 0, count: y.count + 1), count: x.count + 1)
        for i in 0...x.count { d[i][0] = i }
        for j in 0...y.count { d[0][j] = j }
        guard !x.isEmpty, !y.isEmpty else { return Swift.max(x.count, y.count) }
        for i in 1...x.count { for j in 1...y.count {
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            if i > 1, j > 1, x[i - 1] == y[j - 2], x[i - 2] == y[j - 1] { d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1) }
        } }
        return d[x.count][y.count]
    }
    private static func corretta(_ w: String) -> String {
        guard w.count >= 5, !vere.contains(w), !vocabolario.contains(w) else { return w }
        let n = w.count >= 8 ? 2 : 1
        // stessa iniziale: gli errori di battitura quasi mai la cambiano, le parole diverse si'
        let c = vocabolario.filter { $0.first == w.first }.map { ($0, distanza(w, $0, max: n)) }.filter { $0.1 <= n }.min { $0.1 < $1.1 }
        return c?.0 ?? w
    }
    /// Minuscole, senza accenti, link e punteggiatura, con gli errori di battitura corretti; uno spazio ai bordi.
    static func piega(_ s: String) -> String {
        let t = s.replacingOccurrences(of: #"(https?://|www\.)\S+"#, with: " LINKLINK ", options: .regularExpression).replacingOccurrences(of: "\u{2019}", with: "'")
        let w = ScriptParser.fold(t).replacingOccurrences(of: #"\b(piu|perche|pero|puo|cosi)'(?!\w)"#, with: "$1 ", options: .regularExpression).replacingOccurrences(of: "'", with: "' ").components(separatedBy: CharacterSet(charactersIn: " \n\t.,;:!?…\"“”«»()"))
            .filter { !$0.isEmpty }.map { $0 == "linklink" ? "link" : corretta($0) }
        return " " + w.joined(separator: " ").replacingOccurrences(of: "you tube", with: "youtube").replacingOccurrences(of: #"\bshort s\b"#, with: "shorts", options: .regularExpression).replacingOccurrences(of: #"\b(piu|perche|pero|puo|cosi)' "#, with: "$1 ", options: .regularExpression) + " "
    }
    private static func c(_ p: String, _ t: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }

    private static let chiedi = #"(?:fammi|fami|fai|fa|fare|facciamo|crea|creami|creare|creiamo|voglio|vorrei|mi serve|realizza|prepara|preparami|genera|fanne|puoi fare|puoi farmi|farmi)"#
    private static let video = #"(?:video|short|shorts|filmato|contenuto)"#
    private static let manda = #"(?:carica|caricare|caricami|caricala|caricale|metti|mettere|mettimi|mettici|mettile|aggiungi|aggiungere|aggiungici|aggiorna|imposta|manda|mandale|cambia|sostituisci|applica|pubblica|inserisci|ricarica|sistema)"#

    /// Domande su come si fa, negazioni, racconti e argomenti di un video: non sono comandi.
    private static func nonComando(_ t: String) -> Bool {
        c(#"^ (?:come|perche|cos'|cosa|che cosa|quando|quanto|quanti|quante|quali|chi|dove|si puo|e' possibile|secondo te|spiegami|dimmi|hai|ho|abbiamo|non|l' ho|le ho|li ho) "#, t)
            || c(" non (?:ti )?(?:mi )?(?:\(manda.dropFirst(3).dropLast())|traduc\\w+|doppi\\w+|rifare|ricreare|creare|aprire) ", t)
            || c(" (?:non voglio|smetti|smettila|evita|senza) ", t)
            || c(" \(chiedi) (?:\\w+ ){0,3}\(video) (?:\\w+ )?(?:su|sul|sullo|sulla|sui|sugli|sulle|sull'|di come|che spiega|che parla) ", t)
    }

    // MARK: lettura

    static func leggi(_ messaggio: String) -> ComandoYouTube? {
        guard let k = capisci(messaggio) else { return nil }
        switch k {
        case .copertine, .lingue, .audio:
            // "a tutti tranne l'ultimo" non deve diventare "a tutti"
            if c(" (?:tranne|eccetto|escluso|esclusa|esclusi|escluse|escludendo|salvo|fuorche|a parte|meno (?:il|l'|la|i|gli|le|quello|quelli|quella)) ", piega(messaggio)) {
                return .spiega("Non so ancora lasciarne fuori qualcuno, e per sicurezza non li tocco tutti. Dimmi quali fare: \"agli ultimi 3\", oppure il titolo di un video fra virgolette.")
            }
        default: break
        }
        return k
    }
    private static let nuovaCopertina = "Quella che posso mandare a YouTube e' la copertina scelta nella scheda Video: rimandarla non la cambia. Ne vuoi una nuova? Apri il video nella scheda Video e in Copertina tocca \"Rifai le copertine\", scrivi altre parole o scegline un'altra delle tre. Poi scrivimi \"metti la copertina all'ultimo video\"."
    private static func capisci(_ messaggio: String) -> ComandoYouTube? {
        guard messaggio.count <= 600 else { return nil }
        let link = LinkReader.links(in: messaggio), t = piega(messaggio)
        let yt = link.first { if case .video = LinkVideo.leggi($0) { return true }; return false }
        // "guarda questo <link>": si propone di rifarlo e intanto lo si guarda davvero
        if let u = yt, vuoleGuardare(messaggio), !c(" (?:\(manda.dropFirst(3).dropLast())|sottotitoli|commenti|statistiche) ", t), !c(nonLoVoglio, t), !c(informarsi, t) {
            return .rifai(u, nota: rifai(t, messaggio, link).flatMap { if case .rifai(_, let n) = $0 { return n }; return nil } ?? "")
        }
        if let r = rifai(t, messaggio, link) { return r }
        if link.isEmpty, c(" \(chiedi) (?:\\w+ ){0,3}(?:\(video.dropFirst(3).dropLast())|uno) (?:(?:\\w+ ){0,2}(?:cosi|fatto cosi)|(?:[\\w']+ ){0,8}(?:dove|in cui)|(?:su\\w*'?) (?:[\\w']+ ){1,6}cosi) ", t), !siParla(messaggio), let p = passi(messaggio) { return .descritto(p) }
        if nonComando(t) { return nil }
        if let r = canale(t, messaggio) { return r }
        guard !c(" (?:canale|profilo|banner|sfondo) ", t.replacingOccurrences(of: #"(?:a|per|di|del|sul|nel) (?:tutto )?(?:il |mio )?canale "#, with: "", options: .regularExpression)) || c(" tutt[ie] i video ", t) else { return nil }
        let quali = yt.map { u -> Quali in if case .video(let id, _) = LinkVideo.leggi(u) { return .id(id) }; return .daFare } ?? Self.quali(t, messaggio)
        let l = codici(t)
        let cop = c(#" (?:copertin[ae]|miniatur[ae]|thumbnail|thumbnails|thumb) "#, t), delCanale = c(#" copertina (?:al|del|nel|sul) canale "#, t)
        if cop, !delCanale, c(" \(manda) ", t) && copertinaDiversa(t) || yt != nil && c(" (?:\(chiedi.dropFirst(3).dropLast())|rif\\w+|ricre\\w+) (?:\\w+ ){0,3}(?:copertin[ae]|miniatur[ae]) ", t) { return .spiega(nuovaCopertina) }
        if cop, !delCanale, c(" \(manda) ", t), !c(#" (?:foto|immagine) (?:di|del) "#, t) {
            return .copertine(quali ?? (c(#" (?:copertina|miniatura|thumbnail) "#, t) ? .ultimi(1) : .daFare))
        }
        // audio nelle altre lingue: non il volume, la musica o un file qualsiasi
        let audio = c(#" (?:audio|tracce|traccia|doppiaggio|doppiaggi|doppiat[oaie]|doppia|doppiami|doppialo|doppiali) "#, t)
        if audio, !c(#" (?:musica|volume|sottofondo|alto|basso|microfono|effetti|rumore|whatsapp|messaggio|vocale|fila) "#, t),
           c(" (?:\(manda.dropFirst(3).dropLast())|doppia|doppiami|doppialo|doppiali|prepara|preparami|genera|crea|fai|fammi) ", t),
           !l.isEmpty || c(#" (?:lingu[ae]|doppi\w+|gli audio|le tracce|audio doppiat\w+) "#, t) {
            return .audio(quali ?? .daFare, lingue: l)
        }
        let sotto = c(#" (?:sottotitoli|sottotitolo|sottotitola|sottotitolali|sottotitolalo|sub) "#, t), testi = c(#" (?:titoli|titolo|descrizioni|descrizione|testi) "#, t)
        let traduci = c(#" (?:traduci|traducili|traducilo|traducimi|tradurre|traduzion[ei]) "#, t)
        let dove = c(#" (?:video|videos|titol[io]|descrizion[ei]|sottotitoli|shorts?|tutti|ultim[oi]|youtube|canale) "#, t) || yt != nil
        let mette = c(" \(manda) ", t) || (yt != nil && sotto && c(" \(chiedi) (?:\\w+ ){0,3}sottotitoli ", t))
        if (mette && (sotto || c(#" (?:lingue|traduzion[ei]) "#, t) || (c(" lingua ", t) && c(" altr[ae] ", t)) || (testi && !l.isEmpty))) || (traduci && dove) || (sotto && c(" (?:sottotitola|sottotitolali|sottotitolalo) ", t)) {
            if c(#" (?:nel|nella|del|della) (?:tuo )?(?:copione|chat|impostazioni|telefono) "#, t) { return nil }
            // "metti il titolo in inglese piu' corto" cambia un titolo, non una traduzione
            if c(#" (?:piu|meno) \w+ $"#, t) { return nil }
            // com'e' fatto il testo, non un file da mandare
            if sotto, c(#" (?:(?:piu|meno|troppo|troppi) (?:grand|piccol|gross|luminos|chiar|scur|alt|bass|vicin|lent|veloc)\w*|grandi|piccoli|giall[oi]|bianch[io]|bianco|ner[oi]|ross[oi]|verd[ei]|blu|colorat[io]|color[ei]|font|carattere|caratteri|grassetto|sfondo|non mi piac\w+|brutt[io]) "#, t) { return nil }
            return .lingue(quali ?? .daFare, sotto && !testi && !c(" (?:lingue|traduzion[ei]) ", t) ? [.sottotitoli] : (testi && !sotto ? [.testi] : [.testi, .sottotitoli]), lingue: l)
        }
        return nil
    }

    /// Vuole un'altra copertina, non rimandare quella che c'e'.
    private static func copertinaDiversa(_ t: String) -> Bool {
        c(#" (?:non mi piac\w+|fa schifo|fanno schifo|brutt[ae]|divers[ae]|un' altra (?:copertina|miniatura)|una (?:copertina|miniatura) nuova|una nuova (?:copertina|miniatura)|un altro colore|altri colori|i colori|il colore|la scritta|le scritte|lo sfondo) "#, t)
            || c(#" (?:metti|mettici|mettimi|mettendo|aggiungi|aggiungici) (?:dentro |sopra )?(?:un|uno|una|un'|dei|delle|degli|piu|meno) (?!copertin|miniatur|thumb)"#, t)
            || c(#" con (?:un|uno|una|un'|dei|delle|degli|piu|meno|scritto) "#, t) || c(#" (?:piu|meno|troppo) (?:grand|piccol|scur|chiar|bell|colorat|luminos|accattivant|semplic|fort|divertent|viv)\w* "#, t)
    }

    /// Chiede un discorso ("in cui spieghi…, poi…"), non delle scene da vedere: lo fa crea_short o crea_lungo. "Cosi':" dice sempre le scene.
    private static func siParla(_ s: String) -> Bool {
        let t = piega(s)
        if s.range(of: #"cos[iì]'?\s*:"#, options: [.regularExpression, .caseInsensitive]) != nil || c(#" (?:si ved\w+|c' e'?|ci sono|compa\w+|appa\w+|inquadr\w+) "#, t) { return false }
        return c(#" (?:dove|in cui) (?:(?:mi|ci|gli|gl'|si) )?(?:parl\w+|spieg\w+|dic[aie]\w*|dite|raccont\w+|\w{3,}i) "#, t)
    }
    /// "fammi un video sul Vesuvio in cui…" -> "Vesuvio".
    static func argomento(_ s: String) -> String? {
        let o = s.replacingOccurrences(of: "\u{2019}", with: "'")
        guard let re = try? NSRegularExpression(pattern: #"\b(?:video|shorts?|filmato)\b(?: \w+){0,2}? (?:sull'|(?:su|sul|sullo|sulla|sui|sugli|sulle|riguardo) )(.{2,80}?)[, ]+(?:dove|in cui|(?:fatto )?cos[iì]'?\s*:)"#, options: .caseInsensitive),
              let m = re.firstMatch(in: o, range: NSRange(o.startIndex..., in: o)), let r = Range(m.range(at: 1), in: o) else { return nil }
        let t = CanaleGuidato.bello(String(o[r]))
        return ScriptParser.content(t).isEmpty ? nil : t
    }
    /// "un video sul Vesuvio in cui parli dell'eruzione, poi di Pompei": l'argomento e le parti nell'ordine detto.
    static func discorso(_ s: String) -> (tema: String, guida: String)? {
        guard s.count <= 600, LinkReader.links(in: s).isEmpty, siParla(s), let p = passi(s) else { return nil }
        let prima = p[0].replacingOccurrences(of: #"^(?:(?:mi|ci|gli) )?\w+i (?:di |del |dei |della |delle |dell')?"#, with: "", options: [.regularExpression, .caseInsensitive])
        // "Uno short su X. Fai vedere..., poi..., infine...": l'argomento e' X, non il pezzo prima di "in cui"
        let d = RichiestaDetta.dividi(s), t = Indicazioni.senzaOrdini((d.richieste.isEmpty ? nil : d.argomento.flatMap { siParla(" " + $0) ? nil : $0 }) ?? argomento(s) ?? CanaleGuidato.bello(prima))
        guard !ScriptParser.content(t).isEmpty else { return nil }
        return (t, "\n\nORDINE CHIESTO DAL PROPRIETARIO (segui le parti in quest'ordine, con parole tue):\n" + p.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: "\n"))
    }

    /// Con un file mandato dal rullino: "fanne uno cosi'", "rifallo", "fai un video come questo ma sui gatti".
    static func rifaFile(_ s: String) -> Bool {
        let t = piega(s)
        return !c(" non (?:lo |ne |mi )?(?:\\w+ )?(?:rif\\w+|copi\\w+|voglio|fare|farmi) ", t)
            && (c(#" (?:rifai|rifallo|rifammi|rifacciamo|rifammelo|ricrea|ricrealo|ricreami|copialo|imitalo|replica|replicalo|fanne|fammene|facciamone) "#, t)
                || c(" \(chiedi) (?:\\w+ ){0,4}(?:\(video.dropFirst(3).dropLast())|uno|una versione) (?:\\w+ ){0,3}(?:cosi|uguale|simile|identico|(?:come|tipo) (?:quest[oaei]|quell[oaei]|(?:(?:il|la|nel|nella|in) )(?:video|foto|immagine|filmato|esempio))) ", t))
    }
    /// "guarda questo", "guardalo con me", "guardiamolo".
    static func vuoleGuardare(_ s: String) -> Bool { c(#"^ (?:ok |dai |si |ora |prima |allora )*(?:guarda|guardalo|guardati|guardatelo|guardiamolo|guardiamo)(?: (?:con|me|insieme|un|attimo|po|bene|prima|questo|questa|quest'|quello|video|short|link|qui|e|poi|tutto|adesso|subito|per|favore|come|e'|fatto|filmato))*(?: | (?:rif|fa|fan|ricre|copi|imit|dim)\w* .*)$"#, piega(s)) }
    /// "prima si vede un bosco, poi un lupo che corre, infine il tramonto": le scene dette dall'utente, in ordine.
    static func passi(_ s: String) -> [String]? {
        let t = s.replacingOccurrences(of: #"^.*?(?:cos[iì]'?\s*:|dove |in cui )"#, with: "", options: [.regularExpression, .caseInsensitive])
        guard t.range(of: #"\b(?:poi|dopo|infine|alla fine|e infine)\b|\n\s*(?:\d+[.)]|-|•)"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let segno = t.replacingOccurrences(of: #"(?:[,;.]\s*|\s+e\s+|\s+)?\b(?:e poi|poi|dopo di che|dopodiche'?|dopo|infine|alla fine|e infine)\b[ ,:]*|\n\s*(?:\d+[.)]|-|•)?\s*"#, with: "\u{1}", options: [.regularExpression, .caseInsensitive])
        let p = segno.components(separatedBy: "\u{1}").map { $0.replacingOccurrences(of: #"^\s*(?:all'inizio|prima|\d+[.)]|-|•)[ ,:]*"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: CharacterSet(charactersIn: " ,;.:\n")) }.filter { ScriptParser.content($0).count >= 1 }
        return p.count >= 3 ? p.prefix(12).map { String($0.prefix(120)) } : nil
    }

    /// Vuole sapere qualcosa del video, non rifarlo.
    private static let informarsi = #" (?:riassunt\w*|riassum\w*|riepilogo|sintesi|trascri\w*|di cosa parla|cosa dice|che ne pensi|spiegami|dimmi|raccontami|(?:fammi|fami|mi fai|farmi|voglio|vorrei|puoi) (?:\w+ ){0,2}(?:vedere|capire|sapere|conoscere|leggere|ascoltare|sentire|guardare)) "#
    private static let nonLoVoglio = #" non (?:lo |li |ne |mi |ti )?(?:voglio|vorrei|fare|farmi|farlo|farne|serve|rifare|ricreare|copiare|rifarlo|ricrearlo|copiarlo)(?: che)? (?:\w+ ){0,3}(?:video|short|shorts|uno|uguale|simile|cosi|come quest|rif\w+|ricre\w+|copi\w+) "#
    /// Un link di YouTube con una domanda o un no: si risponde e basta, nemmeno il comando semplice "fammi un video" deve partire.
    static func soloInfo(_ s: String) -> Bool {
        let t = piega(s)
        guard LinkReader.links(in: s).contains(where: LinkReader.isYouTube), capisci(s) == nil else { return false }
        return c(informarsi, t) || c(nonLoVoglio, t)
    }

    private static func rifai(_ t: String, _ originale: String, _ link: [URL]) -> ComandoYouTube? {
        let u = link.first
        let come = #"(?:come|tipo|uguale a|simile a|simili a|identico a|stile|sullo stile di|nello stile di|ispirato a|ispirandoti a|prendendo spunto da|prendi spunto da|partendo da|sulla base di|a partire da)"#
        let questo = #"(?:quest[oa]|quell[oa]|quel|lui|link)"#
        let verbo = #"(?:rifai|rifallo|rifammi|rifacciamo|rifare|rifaresti|ricrea|ricrealo|ricreami|ricreare|ricreiamo|ricrei|copia|copialo|copiami|clona|clonalo|imita|imitalo|replica|replicalo)"#
        if c(nonLoVoglio, t) || c(#" non (?:lo )?(?:rifare|ricreare|copiare|rifarlo|ricrearlo|copiarlo) "#, t) || c(#"^ (?:come si|cosa|perche|di cosa|di che|cosa ne) "#, t) { return nil }
        let nota = String(originale.replacingOccurrences(of: #"(https?://|www\.)\S+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        if let u {
            let solo = t.trimmingCharacters(in: .whitespaces) == "link"
            // "rifai la copertina di questo": un pezzo solo, non il video
            if c(" \(verbo) (?:(?:mi|solo|soltanto|la|le|il|lo|i|gli|l'|una|un'|un|altra|altre) )*(?:copertin[ae]|miniatur[ae]|thumbnail|sottotitoli|audio|titolo|titoli|descrizion[ei]|musica) ", t) { return nil }
            // la domanda vince, salvo che prima ci sia "rifai" ("rifai questo video e spiegami le scelte")
            let rifa = t.range(of: " \(verbo) ", options: .regularExpression)
            if let i = t.range(of: informarsi, options: .regularExpression), rifa.map({ i.lowerBound < $0.lowerBound }) ?? true { return nil }
            let forma = "(?:\(video.dropFirst(3).dropLast())|uno|una|versione|fanne)"
            guard solo || rifa != nil || c(#"^ (?:\w+ ){0,2}(?:uno|una|video|short) (?:fatto )?cosi "#, t) || c(" \(come) (?:\\w+ ){0,3}\(questo) ", t)
                    || (c(" \(chiedi) ", t) && (c(" (?:uguale|simile|cosi|identico|versione) ", t) || c(" \(forma) (?:\\w+ ){0,2}(?:\(come.dropFirst(3).dropLast())|su|da|dal) (?:\\w+ ){0,2}(?:quest[oa]|quell[oa]|quel|link) ", t))) else { return nil }
            // i comandi sui propri video ("metti la copertina a questo <link>") non sono un rifacimento
            if c(" \(manda) ", t), c(#" (?:copertin[ae]|miniatur[ae]|sottotitoli|lingue|audio|traduzioni) "#, t) { return nil }
            switch LinkVideo.leggi(u) {
            case .sito: return c(" \(verbo) ", t) || c(" \(chiedi) (?:\\w+ ){0,3}(?:video|short) \(come) ", t) ? .rifai(u, nota: nota) : nil   // "fai un video su <articolo>" resta com'era
            default: return .rifai(u, nota: solo ? "" : nota)
            }
        }
        // senza link: vale quello mandato prima
        guard c(" \(chiedi) (?:\\w+ ){0,3}(?:video|short|uno|versione) (?:\\w+ )?\(come) (?:\\w+ ){0,2}(?:quest[oa]|quell[oa]|quel) (?:video |link |che ti ho mandato |di prima |qui |mandato |li )*$", t)
            || c("^ (?:ok |dai |allora |adesso |ora |mi )*\(verbo)(?: (?:mi|me|lo|quel|quello|questo|il|video|short|link|che|ti|ho|mandato|di|prima|qui|li|per|noi|nostro|modo|a))* $", t) && c(" (?:\\w+lo|quest[oa]|quel|quello|link|video) ", t) else { return nil }
        return .rifai(nil, nota: nota)
    }

    private static func canale(_ t: String, _ originale: String) -> ComandoYouTube? {
        let v = #"(?:crea|creami|creare|creiamo|creiamone|apri|aprimi|aprire|apriamo|fai|fammi|fami|fare|facciamo|farmi|iniziamo|inizia|avviamo|avvia|voglio|vorrei|mi serve|lanciamo|partiamo con|apriamone|aggiungiamo|creerei|aprirei)"#
        guard c(" \(v) (?:\\w+ ){0,3}(?:un|n|altro|nuovo|secondo|terzo) (?:\\w+ ){0,2}canale ", t) || c(" \(v) (?:\\w+ ){0,3}canale (?:youtube )?nuovo ", t) else { return nil }
        // un video PER un canale nuovo, il canale di prova gia' pronto, pagine da guardare
        if c(" (?:\(video.dropFirst(3).dropLast())|storia|racconto|post) (?:\\w+ ){0,6}canale ", t) || c(#" canale (?:ai|sull' ai|telegram|whatsapp|discord|tv) $"#, t) || c(#" (?:guarda|telegram|whatsapp|discord) "#, t) { return nil }
        let nome = ChatBrain.quotedOrCalled(originale)
        var tema: String?
        let o = originale.replacingOccurrences(of: "\u{2019}", with: "'")
        if let r = o.range(of: #"canale(?: youtube)?(?: tutto)?(?: nuovo)?(?: su youtube)?(?: nuovo)?[ ,:]+(?:che parl[ai] (?:di|del|dei|delle|della)\s|dedicat[oa] (?:a|al|alla|ai|alle)\s|sull'|dell'|(?:sull[oae]|sugli|sui|sul|su|di|del|dei|della|delle|degli|per|dove parl\w+ di|con)\s)"#, options: [.regularExpression, .caseInsensitive]) {
            var s = String(o[r.upperBound...])
            if let f = s.range(of: #"[,;.!?\n]|\b(?:si chiama|che si chiama|chiamato|chiamalo|per favore|in italiano|in inglese|per bambini|per ragazzi|e lo chiam\w+)\b"#, options: [.regularExpression, .caseInsensitive]) { s = String(s[..<f.lowerBound]) }
            s = s.trimmingCharacters(in: CharacterSet(charactersIn: " \"“”«»"))
            if s.count >= 3, !["me", "noi", "youtube", "favore"].contains(s.lowercased()) { tema = String(s.prefix(120)) }
        }
        return .canaleNuovo(tema: tema, nome: nome)
    }

    // MARK: quali video, quali lingue

    static func quali(_ t: String, _ originale: String) -> Quali? {
        let n = ["due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "quindici": 15, "venti": 20]
        if let r = t.range(of: #" ultim[ie] (?:\d{1,2}|due|tre|quattro|cinque|sei|sette|otto|nove|dieci|quindici|venti) | (?:\d{1,2}|due|tre|quattro|cinque|dieci) ultimi "#, options: .regularExpression) {
            let w = t[r].split(separator: " ").map(String.init)
            if let k = w.compactMap({ Int($0) ?? n[$0] }).first { return .ultimi(max(1, min(50, k))) }
        }
        if c(#" (?:tutti|tutte|ognuno|ogni video|ciascuno) "#, t) { return .tutti }
        if c(#" ultimi "#, t) { return .ultimi(3) }
        if c(#" (?:ultimo|ultima) "#, t) { return .ultimi(1) }
        if let m = originale.range(of: #"["“«]([^"”»]{3,100})["”»]"#, options: .regularExpression) { return .titolo(originale[m].trimmingCharacters(in: CharacterSet(charactersIn: "\"“”«» "))) }
        if let r = originale.range(of: #"\b(?:al|del|sul|nel|per il) (?:video|corto|short) (?:di |su |sul |sulla |sui |sugli |sull'|intitolato |chiamato )(.{3,80})$"#, options: [.regularExpression, .caseInsensitive]) {
            let s = originale[r].replacingOccurrences(of: #"^.*?(?:video|corto|short) (?:di |su |sul |sulla |sui |sugli |sull'|intitolato |chiamato )"#, with: "", options: [.regularExpression, .caseInsensitive])
            return .titolo(s.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)))
        }
        if c(#" (?:a|al|di|del|su|per|in) (?:quest|quel)(?:o|lo)? (?:video |short )?"#, t) || c(#" al video "#, t) { return .ultimi(1) }
        return nil
    }
    private static let nomiLingue: [(String, String)] = [("inglese", "en"), ("english", "en"), ("spagnol[oa]", "es"), ("francese", "fr"), ("tedesc[oa]", "de"), ("portoghese", "pt"), ("brasilian[oa]", "pt"), ("olandese", "nl"), ("polacc[oa]", "pl"),
                                                         ("rumen[oa]", "ro"), ("turc[oa]", "tr"), ("indonesian[oa]", "id"), ("russ[oa]", "ru"), ("arab[oa]", "ar"), ("hindi", "hi"), ("indian[oa]", "hi"), ("giapponese", "ja"), ("corean[oa]", "ko"), ("italian[oa]", "it")]
    static func codici(_ t: String) -> [String] { nomiLingue.reduce(into: []) { out, x in if c(" (?:\(x.0)) ", t), !out.contains(x.1) { out.append(x.1) } } }

    // MARK: risposte a una domanda aperta

    /// Un "no" che vuol dire proprio smettere.
    static func lasciaStare(_ s: String) -> Bool { c(#" (?:annulla|lascia stare|lascia perdere|non farlo|fermati) "#, piega(s)) }

    enum Risposta: Equatable { case si, no, fatto, riprendi }
    /// Solo frasi intere: "si'" e "fatto" non si cercano dentro ad altro.
    static func risposta(_ s: String) -> Risposta? {
        let t = piega(s).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"^si'(?= |$)"#, with: "si", options: .regularExpression)      // "si'", come lo scrive l'app
        func e(_ p: String) -> Bool { t.range(of: "^(?:\(p))$", options: .regularExpression) != nil }
        let ok = #"(?:ok|okay|si|sisi|dai|bene|perfetto|allora|certo)"#
        if e(#"(?:ok |si |ecco |allora |perfetto )*(?:fatto|fatta|ho fatto|ho finito|finito|tutto fatto|fatto tutto|(?:l' |li |le |gli )?ho (?:caricat[oaie]|mess[oaie]|creat[oa]|mandat[oaie]|aggiunt[oaie])(?: tutt[oaie])?|gia fatto|creato|caricati|caricato)(?: grazie| tutto| io)?"#) { return .fatto }
        if e("\(ok)(?: \(ok))*(?: (?:va bene|procedi|vai|fallo|falli|confermo|grazie|mettile|caricale|per me va bene))?|va bene(?: cosi| tutto| procedi| vai)?|procedi|vai(?: pure)?|confermo|fallo|falli|mi piace|si puo fare|approvo|d' accordo") { return .si }
        if e(#"no(?: no)*(?: grazie| lascia stare| lascia perdere| annulla| fermati| aspetta)?|annulla(?: tutto)?|lascia stare|lascia perdere|non farlo|meglio di no|niente"#) { return .no }
        if e(#"(?:ok |dai )?(?:riprendi|continua|riprendiamo|continuiamo|andiamo avanti|a che punto eravamo)(?: (?:il |con il |col )?(?:canale(?: nuovo)?|nuovo canale|lavoro))?"#) { return .riprendi }
        return nil
    }
}
