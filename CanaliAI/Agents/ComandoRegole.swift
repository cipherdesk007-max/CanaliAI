import Foundation

/// Le regole dette in chat: "da adesso…", "non usare più…", "regola: …", "che regole hai?", "togli la regola su…".
/// Si capiscono senza modello. Quello che vale per un video solo non diventa mai una regola; se non e' chiaro si chiede.
enum ComandoRegole: Equatable {
    /// Dove vale: nil = non l'ha detto (il canale della conversazione, o tutti dalla chat generale).
    enum Dove: Equatable { case tutti, canale }
    case elenca
    case aggiungi([String], Dove?)
    /// Per tutti i video o solo adesso?
    case incerta(String, Dove?)
    case togli(String, Dove?), togliTutte
    case riaccendi(String, Dove?)
    case cambia(String, String)

    private static func c(_ m: String, _ t: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }

    static func leggi(_ messaggio: String) -> ComandoRegole? {
        let orig = messaggio.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !orig.isEmpty, orig.count <= 4000, orig.range(of: #"https?://"#, options: .regularExpression) == nil else { return nil }
        let t = ScriptParser.foldSame(orig).replacingOccurrences(of: "\n", with: " ")
        let testa = #"^(?:(?:ok|okay|si'?|va bene|bene|perfetto|dai(?! del )|allora|senti|ascolta|ciao|e|poi|ora|scusa|per favore|per piacere)[ ,.!:]+)*"#

        // guardarle
        if t.count < 90, c(testa + #"(?:(?:che|quali|quante)(?: sono)?(?: le)?(?: tue| mie)? regole\b|(?:mostra(?:mi)?|dimmi|elenca(?:mi)?|fammi (?:vedere|leggere)|leggi(?:mi)?|apri|ricordami)(?: tutte)?(?: le| l'elenco delle)?(?: tue| mie)? regole\b|(?:le )?(?:tue |mie )?regole\s*[?.!]*$|(?:hai|ci sono|esistono) (?:delle |altre )?regole\b|(?:lista|elenco)(?: delle)? regole)"#, t), !c(#"\b(?:youtube|gioco|calcio|scacchi|grammatica|copyright)\b"#, t) { return .elenca }

        let dove: Dove? = c(#"\b(?:(?:per|in|su|a) (?:tutti|ogni|qualsiasi)(?: i| i miei| i nostri)? canal[ei]|tutti i canali|regola generale|ovunque)\b"#, t) ? .tutti
            : c(#"\b(?:(?:solo )?(?:per|in|su) questo canale|solo (?:qui|per questo|questo canale)|regola del canale)\b"#, t) ? .canale : nil
        func senzaDove(_ s: String) -> String {
            s.replacingOccurrences(of: #"(?i)[,\s]*\b(?:(?:solo )?(?:per|in|su|a) (?:tutti|ogni|qualsiasi|questo)(?: i| i miei| i nostri)? canal[ei]|solo qui|ovunque)\b[,\s]*"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        }
        func resto(_ m: String) -> String? {
            guard let r = t.range(of: m, options: .regularExpression) else { return nil }
            return String(orig.dropFirst(t.distance(from: t.startIndex, to: r.upperBound)))
        }

        // toglierle, rimetterle, cambiarle
        let regola = #"(?:quella |questa |la mia |la tua |la |le mie |le |l'|una )?(?:ultima )?regol[ae]\b"#
        if c(testa + #"(?:togli|cancella|elimina|leva|rimuovi|spegni|disattiva|azzera|dimentica)(?:re)? (?:tutte )?(?:le )?(?:tue |mie )?regole\s*(?:tutte)?[.!]*$"#, t) { return .togliTutte }
        if c(testa + #"(?:togli|cancella|elimina|leva|rimuovi|annulla) (?:l')?ultima regola\s*[.!]*$"#, t) { return .togli("", dove) }
        if let q = resto(testa + #"(?:(?:puoi )?(?:togli|cancella|elimina|leva|rimuovi|spegni|disattiva|dimentica|togliere|toglimi)|non (?:seguire|usare) piu'?) "# + regola + #"\s*(?:che (?:dice|parla)(?: di)?|:|sull[aoe']\s?|sugli|sui|sul|su|dell[aoe']\s?|degli|dei|del|di|per)?\s*"#) {
            let q = pulisci(senzaDove(q))
            return q.isEmpty ? .elenca : .togli(q, dove)
        }
        if let q = resto(testa + #"(?:rimetti|riaccendi|riattiva|ripristina|accendi|attiva) "# + regola + #"\s*(?:che (?:dice|parla)(?: di)?|:|sull[aoe']\s?|sugli|sui|sul|su|dell[aoe']\s?|degli|dei|del|di|per)?\s*"#) { return .riaccendi(pulisci(senzaDove(q)), dove) }
        if let q = resto(testa + #"(?:cambia|modifica|correggi|sostituisci) "# + regola + #"\s*(?:che (?:dice|parla)(?: di)?|:|sull[aoe']\s?|sugli|sui|sul|su|dell[aoe']\s?|degli|dei|del|di)?\s*"#),
           let r = q.range(of: #"\s+(?:in|con|cosi'?)\s*:\s*|\s+(?:in|con)\s+(?=["«\x{201C}])|\s*:\s*"#, options: .regularExpression) {
            let a = pulisci(String(q[..<r.lowerBound])), b = pulisci(String(q[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: "\"«»\u{201C}\u{201D} ")))
            if !a.isEmpty, !b.isEmpty { return .cambia(a, frase(b)) }
        }

        // detta apposta
        if let r = resto(testa + #"(?:(?:aggiungi|metti|scrivi|segna|salva|crea|fai|ecco)(?: anche)?(?: una| la| questa| queste| le| delle| un'altra)? )?(?:nuov[ae] |altr[ae] )?regol[ae](?: nuov[ae])?(?: general[ei])?(?: (?:per|in|su) (?:tutti|ogni|questo)(?: i)? canal[ei])?\s*[:,]\s*"#) {
            let l = RegoleVive.frasi(r.trimmingCharacters(in: CharacterSet(charactersIn: " "))).map { frase(pulisci(senzaDove($0))) }.filter { !$0.isEmpty }
            return l.isEmpty ? nil : .aggiungi(l, dove)
        }

        // da qui in poi si interpreta: una frase corta, che non e' una domanda, non parla di un video solo e non ne chiede uno
        guard t.count <= 320, !t.contains("?") else { return nil }
        // "tutto tu", "ogni lunedi' un video", autopilota: li capiscono gli altri
        switch ComandoPiano.leggi(orig) { case .decide?, .rubrica?, .serie?, .si?, .no?: return nil; default: break }
        if OrdineChiaro.autopilota(orig) != nil { return nil }
        let durevole = #"(?:da (?:adesso|ora|oggi|questo momento)(?: in (?:poi|avanti))?|d'ora in (?:poi|avanti)|in futuro|per il futuro|(?:per|in|nei|con) (?:tutti )?i prossimi video|nei prossimi video|per sempre|una volta per tutte)"#
        let marcato = c(#"\b"# + durevole + #"\b"#, t)
        // "metti le copertine a tutti i video": un lavoro da fare adesso sui video che ci sono
        // "pubblica il video sui ricci alle 18" anche; "pubblica i video alle 18" invece e' un modo di lavorare
        if !marcato, !c(#"\b(?:sempre|mai|ogni)\b"#, t), ComandoYouTube.leggi(orig) != nil
            || c(testa + #"(?:pubblica|carica|programma|manda)(?:mi)?\b.{0,20}\b(?:il|lo|un|uno|l'ultimo|gli ultimi|tutti (?:i|gli)|quest\w+|quell\w+)\s(?:\w+ )?(?:video|short)"#, t) { return nil }
        // "pubblica alle 23": quel video a quell'ora, come "pubblicalo alle 23". Se finisse fra le regole l'ora andrebbe persa
        if !marcato, !c(#"\b(?:sempre|mai|ogni|tutt[iea]|al giorno|di solito)\b|\b(?:i|gli|dei|degli|miei|nuovi|prossimi) (?:\w+ )?(?:video|shorts?)\b|\be alle \d"#, t), OrdineChiaro.vuoleOnline(orig), OrdineChiaro.momento(orig) != nil || Quando.uscita(orig) != nil { return nil }
        let solo = #"\b(?:(?:in|per|a|di|su|con) (?:questo|quello|quest'ultimo|quel) (?:video|short|copione)?|questo video|questo short|quel video|stavolta|(?:per )?(?:questa|sta) volta|solo (?:per )?(?:adesso|ora|oggi|questo|questa|stavolta|domani)|per (?:adesso|ora|oggi|domani)|(?:nel|per il|il|al) prossimo(?: video| short)?|(?:l'|nell'|all')ultim[oa]|(?:rifallo|rifai|cambialo|toglilo|mettilo|accorcialo|allungalo)|domani|stasera|dopodomani)\b"#
        if c(solo, t) { return nil }
        let video = #"\b(?:fammi|fai|fa'|crea|creami|prepara|preparami|facciamo|genera|realizza|voglio|vorrei|mi serve|scrivi)(?: \w+){0,2}? (?:un|uno|una|il|lo|la|due|tre|quattro|cinque|\d+|altri|qualche)(?: \w+){0,2}? ?(?:video|shorts?|storia|puntata|copione|serie)\b"#
        let comincia = c(testa + durevole, t)
        if c(video, t), !(comincia && c(#"\b(?:al giorno|a settimana|alla settimana|ogni|sempre|di (?:massimo|almeno))\b"#, t)) { return nil }
        // parole di altri: non diventano una regola da sole
        let riferite = c(#"\b(?:dice|dicono|diceva|ha detto|hanno detto|c'e' scritto|ha scritto|hanno scritto|leggo|ho letto|secondo (?:lui|lei|loro|me|il|la)|mi hanno|un commento|nei commenti|il sito|la pagina|l'articolo)\b"#, t)

        // il testo della regola: senza "da adesso" e senza le cortesie
        var r = orig
        for m in [#"(?i)[,\s]*\b"# + durevole + #"\b[,:\s]*"#, #"(?i)^(?:(?:ok|okay|si'?|sì|va bene|bene|perfetto|dai(?! del )|allora|senti|ascolta|ciao|e|poi|ora|scusa|ma)[ ,.!:]+)+"#, #"(?i)[,\s]*\b(?:per favore|per piacere|grazie|mi raccomando)\b[,.!\s]*"#, #"(?i),\s*ok(?:ay)?[.!\s]*$"#,
                  #"(?i)^(?:ricordati|ricorda|tieni a mente|tieni presente|sappi|impara|segnati)(?: sempre)?(?: che| di)?[:,\s]+"#, #"(?i)^(?:voglio|vorrei|preferirei|preferisco|mi piacerebbe) che (?:tu |i video |nei video )?"#] {
            r = r.replacingOccurrences(of: m, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        }
        for (a, b) in [("non usi", "non usare"), ("non dica", "non dire"), ("non dici", "non dire"), ("non metta", "non mettere"), ("non faccia", "non fare"), ("non fai", "non fare"), ("non parli", "non parlare")] {
            r = r.replacingOccurrences(of: #"(?i)^\#(a)\b"#, with: b, options: .regularExpression)
        }
        let ricorda = c(testa + #"(?:ricordati|ricorda|tieni a mente|tieni presente|segnati)\b"#, t)
        // "ricordati di dare del tu": un modo di fare, detto con l'infinito
        if ricorda { for (a, b) in [("dare", "dai"), ("usare", "usa"), ("mettere", "metti"), ("chiudere", "chiudi"), ("finire", "finisci"), ("iniziare", "inizia"), ("parlare", "parla"), ("scrivere", "scrivi"), ("spiegare", "spiega"), ("citare", "cita"), ("tenere", "tieni"), ("salutare", "saluta"), ("chiedere", "chiedi"), ("invitare", "invita"), ("raccontare", "racconta"), ("aggiungere", "aggiungi")] {
            r = r.replacingOccurrences(of: #"(?i)^\#(a)\b"#, with: b, options: .regularExpression)
        } }
        r = pulisci(senzaDove(r))
        // "voglio approvare ogni video", "pubblica solo dopo il mio ok": si legge anche il messaggio com'era. Se togliendo le cortesie si perde, resta la frase intera
        func chiede(_ s: String) -> Bool { RegolaLetta.leggi(s).controlli.contains(.chiediPrima) }
        let prima = chiede(r) || chiede(orig)
        if prima, !chiede(r) { r = pulisci(senzaDove(orig)) }
        let f = ScriptParser.fold(r)
        guard ScriptParser.words(r).count >= 2 else { return nil }
        let letta = RegolaLetta.leggi(r)
        // un ordine: comincia con un verbo che comanda, un divieto, o dice come devono essere i video
        let verbo = #"^(?:tu )?(?:non |mai |niente |nessun|senza |evita|smetti|basta |solo |sempre |usa|metti|chiudi|finisci|inizia|comincia|apri|parla|scrivi|di'|di |dai del|spiega|racconta|cita|chiedi|chiedimi|fai|fa'|tieni|rispondi|salut|invita|aggiungi|pubblica|carica|lascia|cerca|scegli|taglia|accorcia|dura|ripeti|traduci|accendi|togli|chiama|mostra|ignora|copia|inventa|compra|insulta|fammi (?:vedere|leggere)|i video|gli short|i titoli|le frasi|la musica|le scritte|le figure|le immagini|il titolo|i copioni|la prima frase|l'ultima frase|la voce|le descrizioni|il tono|(?:un|uno|due|tre|quattro|\d+) (?:video|short)|video|short|frasi|titoli|colori|musica|tono|massimo|almeno|ogni video|tutti i video|in ogni video|in tutti i video|nei video|negli short|quando |se |alla fine |orari )"#
        // "da adesso voglio piu' ironia", "da adesso titoli piu' corti"
        let desiderio = marcato && c(#"^(?:voglio|vorrei|preferisco|mi serve|mi servono) (?:piu'?|meno|solo|sempre|video|short|titoli|frasi|musica|colori|scene|copioni|un tono|una voce)\b|^(?:piu'?|meno) \w+"#, f)
        let ordine = desiderio || prima || c(verbo, f)
        if ricorda, c(#"^\w+(?:are|ere|ire)\b"#, f) { return nil }     // "ricordati di comprare il latte"
        // la domanda o il racconto non comandano niente
        if !ordine { return nil }
        if c(#"^(?:di|se|quando|i video|gli short|i titoli|le frasi|la musica|il titolo|la voce|tutti i video) "#, f), !c(#"\b(?:dev[eo]\w*|devono|usa\w*|metti|non|mai|sempre|niente|parla|scrivi|chiudi|inizia|fai|massimo|almeno|dai|rispondi|cita|spiega|evita|senza|finiscan\w*|chiudan\w*|termin\w*|inizi\w*|cominc\w*|parlin\w*|durin\w*|abbian\w*|sian\w*|usin\w*)\b"#, f), !(marcato && c(#"\b(?:piu'?|meno)\s+\w+"#, f)) { return nil }
        // "non pubblicarlo", "non fare il video sui gatti", "non mi piace": non sono modi di lavorare
        if c(#"^non (?:mi|ti|ci|so\b|ho\b|hai\b|e'|sono\b|capisco|funziona|va\b|vanno\b|si\b(?! (?:deve|dice|usa))|voglio (?:piu'? )?(?:quest|quel|il video|farlo))|^(?:non )?\w+(?:lo|la|li|le|melo|mela)\b(?! frase| parol| music)"#, f), !c(#"^(?:non )?(?:parla|chiama|sulla|della|usala)\b"#, f) { return nil }
        if c(#"^non (?:fare|voglio|crea\w*)(?: piu'?| mai)*(?: il| quel| questo| un)? (?:video|short)\b"#, f), !c(#"\b(?:su|di|sul|sui|sulla|sulle|sugli|lunghi|piu'? lunghi|oltre)\b"#, f) { return nil }

        let sempre = c(#"\b(?:sempre|mai|ogni video|tutti i video|ogni volta|tutti gli short|tutte le volte|ogni short)\b"#, f) || c(#"^(?:i|gli|le) (?:video|short|titoli|frasi|copioni|scritte|descrizioni)\b.*\bdev"#, f)
        let piu = c(#"^(?:non|mai|basta|smetti)\b.{0,40}\bpiu'?(?=\s|$)"#, f) && !c(#"\bpiu'? (?:di|lung|cort|alt|bass|veloc|lent)"#, f) || c(#"^(?:basta (?:con |usare|dire|mettere)|smetti(?:la)? di)"#, f)
        let testo = frase(r)
        if riferite { return marcato || sempre ? .incerta(testo, dove) : nil }
        if marcato || ricorda || piu || prima || dove != nil && (sempre || !letta.controlli.isEmpty) { return .aggiungi([testo], dove) }
        if sempre, f.count <= 200 { return .aggiungi([testo], dove) }
        // "niente musica", "usa colori caldi": si capisce cosa, non per quanto
        if !letta.controlli.isEmpty, ScriptParser.words(r).count <= 14 { return .incerta(testo, dove) }
        // "non usare parole difficili", "le figure devono essere 3D": un modo di lavorare che capisce solo l'AI. Si chiede, non si ignora
        if ScriptParser.words(r).count <= 14, c(#"^(?:non usare (?:parole|frasi|termini|espressioni|un (?:tono|linguaggio))|dai del (?:tu|voi)|(?:tutte )?le (?:figure|immagini) devono|(?:il tono|la descrizione) dev|usa (?:esempi|parole|un tono|un linguaggio)\b(?!.*\bpiu))"#, f) || !letta.nonSo.isEmpty && ScriptParser.words(r).count <= 14 { return .incerta(testo, dove) }
        return nil
    }

    /// "sempre" / "solo adesso", dopo la domanda "vale per tutti?". nil = parla d'altro.
    static func quanto(_ s: String) -> (sempre: Bool, dove: Dove?)? {
        let t = ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!,"))
        guard t.count < 80, !t.contains("?") else { return nil }
        if c(#"^(?:no\b|solo (?:adesso|ora|per |questo|questa|stavolta|il prossimo|uno)|adesso|per questo|questo\b|stavolta|questa volta|un video solo|solo uno|lascia (?:stare|perdere)|niente|annulla)"#, t) { return (false, nil) }
        let tutti = c(#"\btutti i canali|ogni canale\b"#, t)
        if c(#"^(?:si'?\b|sempre|per sempre|(?:per|in) (?:tutti|ogni)|tutti\b|ogni video|da adesso|ok\b|certo|esatto|va bene|una regola|regola)"#, t) { return (true, tutti ? .tutti : c(#"questo canale"#, t) ? .canale : nil) }
        return nil
    }
    static func ripensa(_ s: String) -> Bool {
        c(#"^(?:no[, ]*)?(?:annulla(?:la|lo)?|toglila|levala|cancellala|torna indietro|come prima|no grazie|non (?:la|metterla|salvarla)\b.*|lascia (?:stare|perdere))(?: la regola)?(?: grazie| per favore)?$"#, ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!")))
    }

    private static func pulisci(_ s: String) -> String {
        s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-")).replacingOccurrences(of: #"\s*[.!]+$"#, with: "", options: .regularExpression)
    }
    static func frase(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    /// Le regole di cui parla "togli la regola su…": quelle con piu' parole in comune. Piu' di una = non e' chiaro.
    static func trova<T>(_ q: String, in l: [(T, String)]) -> [T] {
        let k = LibroRegole.chiave(q)
        if let e = l.first(where: { LibroRegole.chiave($0.1) == k }) { return [e.0] }
        let w = ScriptParser.content(q).filter { !["regola", "regole", "video", "usare", "dice"].contains($0) }
        guard !w.isEmpty else { return [] }
        let punti = l.map { x -> (T, Int) in let y = ScriptParser.content(x.1); return (x.0, w.filter { a in y.contains { ScriptParser.sameWord(a, $0) } }.count) }
        guard let m = punti.map(\.1).max(), m > 0, m * 2 >= w.count else { return [] }
        return punti.filter { $0.1 == m }.map(\.0)
    }
}
