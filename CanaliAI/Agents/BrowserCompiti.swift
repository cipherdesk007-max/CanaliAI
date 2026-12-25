import Foundation

// La parte del browser che capisce le parole dell'utente e gli imprevisti della rete: solo logica, si prova su Linux
// (tools/prove/browser). Idee riprese da due progetti MIT, senza copiarne il codice: browser-use (impronta della pagina
// per accorgersi che non cambia niente, elementi nuovi segnati, compito che continua) e alibaba/page-agent (passi che restano).

// MARK: - Istruzioni date mentre l'AI lavora

enum BrowserIstruzione: Equatable {
    case ferma, si, no
    case aspetta      // il compito resta li', ma guida l'utente
    case altro(String)

    static func leggi(_ testo: String) -> BrowserIstruzione {
        let t = BrowserIntent.fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " \n.,!…"))
        func e(_ p: String) -> Bool { NavPolicy.matches(t, "^(?:(?:ok|dai|no|adesso|ora)[ ,]+)?(?:\(p))$") }
        if e(#"ferma(ti|lo|la)?( (tutto|qui|adesso|ora|subito))?|fermo|stop|alt|basta( cosi)?|annulla( tutto)?|smetti(la)?|lascia (stare|perdere)|interrompi"#) { return .ferma }
        if e(#"(aspett|attend)(a|i|ami|imi)( (un )?(attimo|momento|secondo|po'?|qui|li))?|un (attimo|momento|secondo)|non (ripartire|toccare)( (niente|nulla|da sola|da solo|ancora))?|(metti(ti)? in )?pausa|(lascia )?far?(e|ccio)? (a me|io)|(guido|ci penso|continuo) io"#) { return .aspetta }
        if chiedeDiAspettare(t) { return .aspetta }
        if let r = dopoAspetta(t), !r.isEmpty, leggi(r) == .ferma { return .ferma }     // "aspetta, annulla tutto"
        if NavPolicy.matches(t, #"^(si|ok|va bene|conferm\w+|procedi|certo)$"#) { return .si }
        if NavPolicy.matches(t, #"^(no|non farlo|no grazie|meglio di no)$"#) { return .no }
        return .altro(String(testo.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300)))
    }

    /// Comincia con "aspetta": anche se poi c'e' un'istruzione, chi sta guidando non va scavalcato.
    static func iniziaConAspetta(_ testo: String) -> Bool { dopoAspetta(BrowserIntent.fold(testo)) != nil }

    private static let avvio = #"^[\s.,!…]*((ok|dai|no|adesso|ora|ehi|si|per favore)[ ,.!]+)*"#
    private static let tempo = #"((ancora|solo|almeno|circa|per) )*(mezz'?ora|((un'|un|uno|una|due|tre|quattro|cinque|dieci|qualche|pochi|mezzo|\d+) ?)(altr[oi] )?(attimo|attimino|momento|momentino|minut\w*|min|second\w*|sec|po'?|or[ae]))\b( (solo|ancora|per favore|di tempo))*"#
    /// Quello che sta facendo l'utente: "faccio il login", "non ho finito", "che scrivo".
    private static let faLui = #"(che (io )?((mi|ci|vi|lo|la|li|le) )?(?!(lo|uno|solo|sono|quello|questo)\b)\w+o\b|(perche |che |finche |fin quando |fino a (che|quando) |prima |ora |adesso |ancora |io |non |(mi|ci|lo|la|li|le) )*(faccio|finisco|scrivo|metto|inserisco|compilo|accedo|entro|devo|sto|vado|cerco|guardo|leggo|controllo|scelgo|prendo|penso|provo|arrivo|torno|ho (quasi|da|ancora|bisogno)|non (ho|sono|e|ancora|toccare|ripartire|fare|continuare|andare|muoverti)|abbia|ho finito|te lo dic\w*|ti dic\w*|dico io|dica io|decid\w*)\b)"#

    /// Il testo dopo "aspetta" (ripetuto quante volte si vuole), o nil se non comincia cosi'.
    private static func dopoAspetta(_ t: String) -> String? {
        guard let r = t.range(of: avvio + #"((aspett(a|i|ami|ate|atemi)|attend(i|a|imi|ete))\b[\s.,;:!…]*)+"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(t[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " \n.,;:!…'"))
    }

    /// Tutti i modi normali di dire "resta li'". Se dentro c'e' un lavoro per l'AI ("aspetta, prima dimmi...") non lo e'.
    private static func chiedeDiAspettare(_ t: String) -> Bool {
        func intero(_ p: String) -> Bool { NavPolicy.matches(t, avvio + "(?:\(p))$") }
        let coda = #"([ ,]+(qui|li|dove sei|cosi|adesso|ora|per ora|per adesso|per favore|ancora|da sola|da solo|\#(tempo)|((finche|fin quando|fino a|che|mentre|perche|prima)\b|\#(faLui)).*))*"#
        if intero(#"non (ripartire|riprendere|continuare|proseguire|andare avanti|muoverti)\b.*"#) { return true }
        if intero(#"non (fare|toccare|cliccare|scrivere|premere)( (piu|ancora))?( (niente|nulla))"# + coda) { return true }
        if intero(#"((resta|rimani|stai|sta'?|tieniti) (\#(tempo) )?(ferm[ao]|in pausa|in attesa|buon[ao])|(resta|rimani) (li|qui|dove sei))"# + coda) { return true }
        if intero(#"(ferma(ti)?|fermo|stop|alt|pausa)[ ,]+(li |qui )?\#(tempo)"# + coda) { return true }
        if intero(#"((dammi|mi serv(e|ono)|lasciami) )?\#(tempo)"#) || intero(#"(non ho (ancora )?finito|ho quasi finito)( ancora)?"#) { return true }
        guard var r = dopoAspetta(t) else { return false }
        if let x = r.range(of: "^" + tempo + #"[\s.,;:!…]*"#, options: [.regularExpression, .caseInsensitive]) { r = String(r[x.upperBound...]) }
        if r.isEmpty || NavPolicy.matches(r, #"^(no|ok|si|qui|li|per favore|grazie|ancora|me|a me|adesso|ora)$"#) { return true }
        return NavPolicy.matches(r, "^(e |ma )?" + faLui) || chiedeDiAspettare(r)
    }
}

/// Il compito e quello che l'utente ha aggiunto dopo: l'ultima cosa detta conta di piu'.
struct BrowserCompito {
    var testo: String
    private(set) var aggiunte: [String] = []
    /// Le parole dell'utente: solo su queste si decidono i permessi.
    private(set) var parole: String

    init(testo: String, parole: String) { self.testo = testo; self.parole = parole }

    mutating func aggiungi(_ s: String) {
        aggiunte.append(s)
        // "no, non comprare" toglie il permesso dato prima
        parole = BrowserIntent.vieta(s) ? s : parole + "\n" + s
    }

    var prompt: String {
        guard !aggiunte.isEmpty else { return String(testo.prefix(500)) }
        return testo.prefix(300) + "\nPOI L'UTENTE HA AGGIUNTO (vale piu' del resto): " + aggiunte.suffix(3).map { String($0.prefix(200)) }.joined(separator: " / ")
    }
}

// MARK: - Di quale pagina parla l'utente

extension BrowserIntent {
    /// "qui", "in questa pagina", "lavoraci", "riassumi": parla della pagina che ha davanti.
    static func parlaDiQui(_ testo: String) -> Bool {
        let t = fold(testo).trimmingCharacters(in: .whitespacesAndNewlines)
        return vago(t) || soloLettura(t)
            || NavPolicy.matches(t, #"\b(qui|quest[aoi] (pagina|sito|articolo|link|modulo|lista|tabella|cosa)|quest[ao]$|su quest[ao]\b|(la|nella|della|sulla) pagina|(il|nel|del|sul) sito|lavoraci|pensaci tu)\b"#)
    }

    /// Comandi che hanno senso solo su una pagina aperta.
    static func comando(_ testo: String) -> Bool {
        NavPolicy.matches(fold(testo).trimmingCharacters(in: .whitespacesAndNewlines),
                          #"^(ora |adesso |poi |ok |dai )?(clicca|premi|tocca|scorri|compila|torna|leggi|continua|riprendi|scrivi (nel|sul|qui)|apri (il|la|lo|l'|i|le) |scegli|seleziona|filtra|chiudi (il|la|l')|accetta|rifiuta)"#)
    }

    /// Nessun compito preciso: "lavoraci", "continua tu".
    static func vago(_ testo: String) -> Bool {
        NavPolicy.matches(fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " \n.,!?…")),
                          #"^(ora |adesso |ok |dai |allora )?(lavoraci( (su|sopra|tu|qui))?|lavora (qui|su questa pagina|su questo|tu)|pensaci( tu)?|vai avanti( tu)?|fai tu|guarda(ci)?( (qui|tu|un po'?|questa pagina))?|dai un'?occhiata)$"#)
    }

    /// "continua": riprende il compito lasciato a meta'.
    static func continua(_ testo: String) -> Bool {
        NavPolicy.matches(fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " \n.,!…")),
                          #"^(ok |dai |ora |adesso )?(continua|riprendi|prosegui|vai avanti)( (tu|pure|da qui|da li|il lavoro|cosi))*$"#)
    }

    /// Basta leggere: niente clic, quindi niente passi decisi dal modello. Cosi' anche quello piccolo non sbaglia strada.
    static func soloLettura(_ testo: String) -> Bool {
        let t = fold(testo).replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " \n.,!?…:"))
        return NavPolicy.matches(t, #"^(ora |adesso |ok |dai |mi |puoi )*(riassum\w+|riepiloga\w*|sintetizza\w*|spiegami|leggi(mi|la|lo)?|di cosa parla|cosa (dice|c'e|ce)|che (cosa )?(dice|c'e))( (in breve|bene|tutto|tutta|qui|questo|questa|questa pagina|quest'articolo|questo articolo|la pagina|l'articolo|il sito|questo sito|in questa pagina|nella pagina|di cosa parla|cosa dice|in \w+ (righe|punti|parole)))*$"#)
    }

    /// L'utente chiede una ricerca nuova sul web, non dentro la pagina.
    static func ricercaNuova(_ testo: String) -> Bool {
        let t = fold(testo)
        return NavPolicy.matches(t, #"\b(su|in) (internet|google|rete)\b|\b(sul web|online|duckduckgo|nuova ricerca)\b"#)
    }

    private static let negate = #"\b(non|senza|mai|evita di|niente)\b(?! (riesc|trov|cap|so|vedo|funzion|va)\w*)[^.,;:!?\n]{0,40}"#

    /// La frase senza le parti negate: "leggi senza iscriverti" non e' una richiesta di iscrizione.
    static func senzaNegate(_ t: String) -> String {
        t.replacingOccurrences(of: negate, with: " ", options: [.regularExpression, .caseInsensitive])
    }

    /// Un divieto su un'azione delicata ("no, non comprare").
    static func vieta(_ testo: String) -> Bool {
        let t = fold(testo)
        return NavPolicy.matches(t, forti) && !NavPolicy.matches(senzaNegate(t), forti)
    }

    /// "vai su altro.it" detto durante il compito: si va e basta, senza passare dal modello.
    static func destinazione(_ testo: String) -> URL? {
        guard NavPolicy.matches(fold(testo), #"^(no[ ,]+|ok[ ,]+|ora |adesso |poi |invece )*(vai|apri|passa|torna|prova) "#) else { return nil }
        return addresses(in: testo).first
    }
}

/// Quello che l'utente scrive nella barra: un indirizzo o una ricerca.
enum BrowserBarra {
    static func risolvi(_ testo: String) -> URL? {
        let t = testo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if !t.contains(" ") {
            if NavPolicy.matches(t, #"^https?://\S+$"#) { return URL(string: t).flatMap { $0.host == nil ? nil : $0 } ?? ricerca(t) }
            // router e computer di casa rispondono in http; "sito.it", "sito.it:8080/a"
            if NavPolicy.matches(t, #"^(localhost|\d{1,3}(\.\d{1,3}){3}|[a-z0-9-]+\.local)(:\d+)?(/\S*)?$"#) { return URL(string: "http://" + t) }
            if !t.contains("@"), NavPolicy.matches(t, #"^([\p{L}\p{N}-]+\.)+\p{L}{2,}(:\d+)?([/?#]\S*)?$"#), let u = URL(string: "https://" + t), u.host != nil { return u }
        }
        return ricerca(t)
    }
    private static func ricerca(_ t: String) -> URL? {
        var c = URLComponents(string: "https://duckduckgo.com/")
        c?.queryItems = [.init(name: "q", value: String(t.prefix(300))), .init(name: "kl", value: "it-it")]
        return c?.url
    }
    /// La barra a riposo: solo il sito, come fanno i browser del telefono.
    static func mostra(_ u: URL?) -> String {
        guard let u, let h = u.host, u.absoluteString != "about:blank" else { return "" }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }
}

// MARK: - Quando la pagina non si apre

enum BrowserErrori {
    static let scaduto = -1001

    /// Quanti secondi aspettare prima di riprovare; nil = inutile riprovare. `tentativo` parte da 1.
    static func attesa(codice: Int, tentativo: Int) -> Double? {
        guard tentativo <= 2 else { return nil }
        switch codice {
        case -1001, -1005, -1004, -1200, -1017: return Double(tentativo) * 1.0   // scaduto, caduta, rifiutata, TLS interrotto
        case -1009, -1020, -1018: return Double(tentativo) * 2.5                 // rete che manca o che cambia (Wi-Fi <-> cellulare)
        case -1003, -1006: return tentativo == 1 ? 1.5 : nil                     // sito non trovato: una volta puo' essere il DNS
        case 502, 503, 504: return tentativo == 1 ? 2 : nil
        default: return nil
        }
    }

    static func testo(codice: Int, sito: String) -> String {
        let s = sito.isEmpty ? "il sito" : sito
        switch codice {
        case -1009, -1020, -1018: return "Il telefono non e' collegato a internet: controlla Wi-Fi o rete cellulare."
        case -1001: return "\(s) non risponde (troppo lento o fermo)."
        case -1003, -1006: return "Non trovo \(s): controlla che l'indirizzo sia scritto bene."
        case -1004: return "\(s) rifiuta il collegamento: forse e' spento."
        case -1005: return "Il collegamento con \(s) e' caduto."
        case -1022: return "\(s) usa un collegamento non protetto: iOS non lo apre."
        case -1206 ... -1200: return "Il certificato di sicurezza di \(s) non va bene: non apro la pagina."
        case -1007: return "\(s) rimanda sempre a un'altra pagina e non arriva mai."
        case 401, 403: return "\(s) non lascia vedere questa pagina (errore \(codice))."
        case 404, 410: return "Questa pagina su \(s) non esiste piu' (errore \(codice))."
        case 429: return "\(s) dice che ci sono state troppe richieste: meglio aspettare un po'."
        case 400...: return "\(s) ha un problema (errore \(codice)). Riprova piu' tardi."
        default: return "\(s) non si apre (errore \(codice))."
        }
    }
}

// MARK: - Aiuti al modello piccolo

extension PageSnap {
    /// Cambia se cambia qualcosa che si vede: indirizzo, scorrimento, testo, elementi e valori scritti nei campi.
    var impronta: Int {
        var h = Hasher()
        h.combine(url); h.combine(scroll); h.combine(text)
        for e in els { h.combine(e.line) }
        return h.finalize()
    }

    /// La stessa pagina con segnati gli elementi comparsi dopo l'ultima azione (menu aperto, suggerimenti, riquadri).
    func segnaNuovi(rispetto prima: PageSnap?) -> PageSnap {
        guard let prima, NavPolicy.same(prima.url, url), prima.scroll == scroll, !prima.els.isEmpty else { return self }
        let visti = Set(prima.els.map(\.id))
        let nuovi = els.filter { !visti.contains($0.id) }.count
        guard nuovi > 0, nuovi <= 15 else { return self }   // se e' cambiato tutto non aiuta
        let segnati = els.map { visti.contains($0.id) ? $0 : PageElement(id: $0.id, r: $0.r, t: $0.t, h: $0.h, k: $0.k, line: $0.line + " (nuovo)") }
        return PageSnap(url: url, title: title, scroll: scroll, more: more, text: text, els: segnati, umano: umano)
    }

    /// Cos'e' successo dopo un'azione, in parole per il modello.
    func effetto(dopo prima: PageSnap?) -> String {
        guard let prima else { return "" }
        if !NavPolicy.same(prima.url, url) { return " -> ora sei su \"\(title.prefix(60))\"" }
        return impronta == prima.impronta ? " -> non e' cambiato niente" : ""
    }
}

enum PilotScelta {
    private static func norm(_ s: String) -> String {
        BrowserIntent.fold(s).components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Il modello piccolo a volte scrive il nome al posto del numero, o il numero del bottone accanto al campo:
    /// si corregge solo quando non c'e' dubbio. Il rischio si controlla dopo, sull'elemento vero.
    static func sistema(_ a: PilotAction, snap: PageSnap) -> PilotAction {
        var a = a
        let c = a.id.flatMap { id in snap.els.first { $0.id == id } }
        if a.azione == "clicca", c == nil, let nome = (a.nome ?? a.testo).map(norm), nome.count > 1 {
            let uguali = snap.els.filter { norm($0.t) == nome }
            let simili = uguali.isEmpty ? snap.els.filter { norm($0.t).contains(nome) } : uguali
            if simili.count == 1 { a.id = simili[0].id }
        }
        if a.azione == "scrivi", c == nil || c?.r == "bottone" || c?.r == "link" {
            let campi = snap.els.filter { $0.r == "campo" && $0.k.isEmpty }
            let detti = a.nome.map(norm).map { n in campi.filter { norm($0.t) == n } } ?? []
            if detti.count == 1 { a.id = detti[0].id } else if campi.count == 1, a.nome == nil { a.id = campi[0].id }
        }
        return a
    }
}
