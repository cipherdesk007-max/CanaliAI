import Foundation

/// Una frase del video con le schede che la reggono. `dubbio`: che cosa non torna (nil = passata al controllo).
struct FraseDetta: Codable, Hashable, Sendable { var testo: String, citate: [String], dubbio: String? = nil }

/// Le frasi scritte dall'Autore: lettura, difetti, scelta. Fino a `scelta` e' il riferimento misurato (p1.py: leggi_frasi, stessa, difetti_frasi, tieni),
/// con le stesse soglie e le stesse parole: i difetti tornano al modello nel secondo tentativo.
enum Frasi {
    struct Riga: Hashable, Sendable { var testo: String, fonti: [Int] }        // fonti: da 1, come le vede il modello
    typealias Difetti = (detti: [String], cattive: Set<Int>)

    private static let forma = try! NSRegularExpression(pattern: #"^\s*(?:\d+[.)]\s*|[-*]\s*)?(.+?)\s*\|\s*\[?(\d+(?:\s*[,e]\s*\d+)*)\]?\s*$"#)
    static func leggi(_ raw: String, fonti: Int) -> [Riga] {
        raw.replacingOccurrences(of: "```", with: "").components(separatedBy: "\n").compactMap { l in
            guard let m = forma.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)), let a = Range(m.range(at: 1), in: l), let b = Range(m.range(at: 2), in: l),
                  l[a].range(of: #"\w{2}"#, options: .regularExpression) != nil else { return nil }
            return Riga(testo: l[a].trimmingCharacters(in: CharacterSet(charactersIn: " \"")), fonti: l[b].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.filter { (1...max(1, fonti)).contains($0) })
        }
    }

    /// "Una seconda volta" e' un passo nuovo, non una ripetizione.
    private static let ordine: Set<String> = ["prima", "seconda", "terza", "primo", "secondo", "terzo", "due", "tre", "altra", "altro", "nuovo", "non", "mai", "senza"]
    static func stessa(_ a: String, _ b: String) -> Bool {
        ordine.intersection(ScriptParser.words(a)) == ordine.intersection(ScriptParser.words(b)) && (ScriptParser.similar(a, b) || Grounding.jaccard(ScriptParser.content(a), ScriptParser.content(b)) > 0.5)
    }
    static func parole(_ t: String) -> Int { t.split(whereSeparator: \.isWhitespace).count }
    /// Numeri e nomi che nelle frasi citate non ci sono (senza citazione: in tutte).
    static func fuoriFonte(_ t: String, _ citate: [Int], _ fonti: [String], domanda: String) -> [String] {
        let mie = citate.filter { fonti.indices.contains($0 - 1) }.map { fonti[$0 - 1] }
        return Grounding.verify(t, facts: (mie.isEmpty ? fonti : mie).enumerated().map { .init(title: "", text: $1, article: 0, index: $0, url: "") }, topic: domanda).filter { $0.hasPrefix("numero") || $0.hasPrefix("nome") }
    }

    static func difetti(_ F: [Riga], domanda: String, fonti: [String]) -> Difetti {
        var out: [String] = [], no: Set<Int> = []
        if !(5...ControlloScena.frasi).contains(F.count) { out.append("le frasi sono \(F.count), devono essere da 6 a 18") }
        for (k, r) in F.enumerated() {
            let f = r.testo, n = parole(f), p = fuoriFonte(f, r.fonti, fonti, domanda: domanda)
            if !p.isEmpty { out.append("\(p.joined(separator: ", ")) non sta nella frase della fonte citata: \"\(f)\""); no.insert(k) }
            if n > (k == 0 ? 14 : 20) { out.append("frase troppo lunga (\(n) parole): \"\(f)\"") }
            if k > 0, n < 6 { out.append("frase telegrafica, falla intera e naturale: \"\(f)\"") }
            if Grounding.isInvite(f) { out.append("niente inviti: \"\(f)\""); no.insert(k) }
            if k > 1, (1..<k).contains(where: { stessa(f, F[$0].testo) }) { out.append("ripete un'idea già detta: \"\(f)\""); no.insert(k) }
        }
        if F.count > 3, Double(F.reduce(0) { $0 + parole($1.testo) }) / Double(F.count) < 7.5 { out.append("il testo sembra una lista di appunti: scrivi frasi parlate, legate fra loro") }
        return (out, no)
    }

    /// Il tentativo con meno difetti, senza le frasi bocciate e mai riempito. nil = restano meno di quattro frasi buone.
    static func scelta(_ tentativi: [(righe: [Riga], difetti: Difetti)]) -> [Riga]? {
        func voto(_ t: (righe: [Riga], difetti: Difetti)) -> (Int, Int, Int) { (t.difetti.cattive.count + (t.righe.count < 5 ? 9 : 0), t.difetti.detti.count, perOrecchio(t.righe).count) }
        guard var m = tentativi.first else { return nil }
        for t in tentativi.dropFirst() where voto(t) < voto(m) { m = t }
        var out: [Riga] = [], tagliata = false
        for (i, r) in m.righe.enumerated() {
            if m.difetti.cattive.contains(i) { tagliata = true; continue }
            out.append(tagliata && !out.isEmpty ? Riga(testo: sciolta(r.testo), fonti: r.fonti) : r); tagliata = false
        }
        return out.count >= 4 ? out : nil
    }

    /// Difetti per chi ascolta: si dicono al modello, ma fra due tentativi pesano solo a parita' di fatti. Mai una frase tolta per questo.
    static let paroleOrecchio = 14
    static func perOrecchio(_ F: [Riga]) -> [String] {
        F.dropFirst().compactMap { r in
            let n = parole(r.testo)
            if n > paroleOrecchio { return "frase lunga da dire a voce (\(n) parole), dividila in due senza perdere niente: \"\(r.testo)\"" }
            // "Quando la differenza supera la rigidita' dell'aria." e punto: manca il resto, o la virgola che lo divide
            if !r.testo.hasSuffix("?"), !r.testo.contains(","), r.testo.range(of: #"^(?:Quando|Se|Mentre|Poiché|Siccome|Sebbene|Anche se|Appena|Dopo che|Prima che)\b"#, options: .regularExpression) != nil { return "dopo la prima parte ci vuole la virgola, e poi che cosa succede: \"\(r.testo)\"" }
            return r.testo.contains(where: "()[]{}".contains) ? "niente parentesi, a voce non si sentono: \"\(r.testo)\"" : nil
        }
    }

    // MARK: controlli in piu' (dopo la prova P1b: i difetti che restavano)

    /// Una frase tolta porta via la causa: "Per questo il latte caglia" diventerebbe falso. Resta il fatto, senza il legame.
    static func sciolta(_ t: String) -> String {
        guard let r = t.range(of: #"^(?:Così|Allora|Quindi|Perciò|Pertanto|Per questo(?: motivo)?|Di conseguenza|Ma|Però|Infatti|Inoltre|E|Ecco perché)\b,?\s+"#, options: .regularExpression) else { return t }
        let x = t[r.upperBound...]
        return parole(String(x)) < 3 ? t : x.prefix(1).uppercased() + x.dropFirst()
    }
    /// Parla del testo e non della cosa ("Questa osservazione..."), rimanda a una frase tolta, o finisce a meta'.
    static func senzaSenso(_ t: String, prima: String?, dopoTaglio: Bool = false) -> Bool {
        let f = ScriptParser.fold(t).trimmingCharacters(in: CharacterSet(charactersIn: " .!?…\""))
        if f.range(of: #"\b(?:il|lo|la|gli|i|un|uno|una|di|del|della|dei|a|al|alla|da|dal|in|nel|nella|con|su|per|tra|fra|che|e|o|ma|se|quando|perche)$"#, options: .regularExpression) != nil { return true }
        // "Poiche' su questa i processi di erosione...": il nome e' rimasto nella pagina copiata
        if f.range(of: #"\b(?:su|in|di|da|a|per|con) (?:quest|quell)[aoie] (?:il|lo|la|i|gli|le|l|un|una|non|si|e|sono)\b"#, options: .regularExpression) != nil { return true }
        // "man mano che la clorofilla inizia": che cosa? Un verbo che vuole altro non chiude una frase
        if f.range(of: #"\b(?:inizia(?:no)?|comincia(?:no)?|produc(?:e|ono)|rend(?:e|ono)|provoca(?:no)?|permett(?:e|ono)|consent(?:e|ono)|contien(?:e|gono)|divent(?:a|ano)|fornisc(?:e|ono)|impedisc(?:e|ono)|riguarda(?:no)?)$"#, options: .regularExpression) != nil { return true }
        // "La loro struttura...", "Il suo colore...": di chi, se prima non c'e' nessuno? "Loro" vuole anche piu' di uno
        if let m = f.range(of: #"^(?:il|la|i|gli|le) (?:loro|suo|sua|suoi|sue)\b"#, options: .regularExpression) {
            if prima == nil || dopoTaglio { return true }
            if f[m].hasSuffix("loro"), prima?.hasSuffix("?") == true, !ScriptParser.words(prima ?? "").contains(where: { ["i", "gli", "le", "dei", "degli", "delle", "ai", "agli", "alle", "nei", "negli", "nelle"].contains($0) }) { return true }
        }
        guard let r = f.range(of: #"^(?:quest[oaie]?|quell[oaie]?|quel|quei|tal[ei]|tutto quest[oa])\b['’ ]*"#, options: .regularExpression) else {
            return (prima == nil || dopoTaglio) && f.range(of: #"^(?:ess[oaie]|egli|ella)\b"#, options: .regularExpression) != nil
        }
        guard let nome = ScriptParser.words(String(f[r.upperBound...])).first, let prima else { return true }
        let detto = ScriptParser.words(prima).contains { ScriptParser.sameWord($0, nome) }
        let delTesto = nome.range(of: #"^(?:osservazion[ei]|stud[io]+|ricerc\w+|teori[ae]|scopert[ae]|definizion[ei]|voce|voci|articol[oi]|test[oi]|fras[ei]|figur[ae]|immagin[ei]|tabell[ae]|sezion[ei]|elenc\w+|notizi[ae]|affermazion[ei]|informazion[ei]|spiegazion[ei]|esperiment[oi]|ipotesi|dat[oi]|citazion[ei]|ultim[oaie])$"#, options: .regularExpression) != nil
        // "Tale forza..." subito dopo la domanda: quale?
        return !detto && (delTesto || dopoTaglio || prima.hasSuffix("?"))
    }
    /// Parla del compito o della fonte, non della cosa: "Riscrivi tutte le frasi", "Nessuna informazione specifica su...", "la fonte dice che...".
    /// "La fonte di calore" e "la voce cambia" restano: ci vuole un verbo che dica che la fonte racconta.
    static func parlaDelCompito(_ t: String) -> Bool {
        let f = ScriptParser.fold(t).replacingOccurrences(of: "’", with: "'")
        return f.range(of: #"\b(?:riscriv(?:i|ere|iamo|ete|o)|(?:la|le|una|dalla|nella) fras[ei] (?:della fonte|citat\w+|corrett\w+|numero)|(?:secondo|come (?:dice|dicono|spiega|spiegano|scrive|riporta|riportano|indica)|dice|dicono) (?:la fonte|le fonti|il testo|il documento|l'articolo|il paragrafo)|(?:la fonte|le fonti|il testo|il documento|il paragrafo|l'articolo) (?:non )?(?:lo |ne |ci )?(?:dic|spieg|parla|menzion|specific|indic|descriv|cita|riport|fornisc|conferm|sottoline|afferm)\w*|(?:nella|nelle|dalla|dalle) font[ei] (?:non|si|c'e|fornit\w+|citat\w+|disponibil\w+)|(?:nessun\w*|non (?:ci sono|c'e|abbiamo|ho|trovo|esistono)|mancano) (?:\w+ ){0,2}informazion[ei]|informazion[ei] (?:specific|disponibil|fornit|riportat)\w+|non (?:e|viene|sono|vengono) (?:\w+ )?(?:specificat|menzionat|fornit|riportat)\w+|primo tentativo|come richiesto|ecco (?:le frasi|il testo|la spiegazione|il video)|in questo (?:video|testo)|questo (?:video|testo) (?:spiega|racconta|parla))\b"#, options: .regularExpression) != nil
    }

    // MARK: di chi si parla

    private static let uno: Set<String> = Set("il lo la l un uno una del dello della dell al allo alla all dal dallo dalla dall nel nello nella nell sul sullo sulla sull questo questa quest quel quella quello ogni tale".split(separator: " ").map(String.init))
    private static let tanti: Set<String> = Set("i gli le dei degli delle ai agli alle dai dagli dalle nei negli nelle sui sugli sulle questi queste quei quegli quelle molti molte tanti tante alcuni alcune pochi poche tutti tutte altri altre vari varie due tre quattro cinque dieci cento mille milioni miliardi migliaia centinaia noi".split(separator: " ").map(String.init))
    private static let nomiInAno: Set<String> = Set("lontano piano invano umano vulcano grano mano sovrano strano italiano oceano uragano cristiano dono suono tono trono ozono ognuno sono buono".split(separator: " ").map(String.init))
    /// Verbi che stanno bene senza un soggetto: quello che succede e' tutta la frase prima.
    private static let diNessuno = #"^(?:succede|accade|avviene|capita|basta|bastano|bisogna|serve|servono|esist\w+|manca|mancano|sembra|pare|conviene|piove|nevica|fa (?:caldo|freddo|male|bene))\b"#
    /// "Si uniscono tra loro" dopo "Il vapore incontra impurita' nell'aria": piu' di uno, e prima ce n'e' uno solo. Il soggetto si puo' sottintendere solo se la frase prima ne ha uno dello stesso numero.
    static func senzaSoggetto(_ t: String, prima: String?) -> Bool {
        let f = ScriptParser.fold(sciolta(t)).replacingOccurrences(of: "’", with: "'")
        if f.range(of: #"^(?:(?:secondo|per|con|tra|fra|di|a|da) (?:loro|lui|lei|costoro)|loro)\b"#, options: .regularExpression) != nil { return true }
        guard f.range(of: diNessuno, options: .regularExpression) == nil else { return false }
        var w = ScriptParser.words(f)
        while let x = w.first, ["non", "poi", "infine", "spesso", "ci", "ne", "qui", "subito", "ora", "adesso"].contains(x) { w.removeFirst() }
        let riflessivo = w.first == "si"
        if riflessivo { w.removeFirst() }
        guard let v = w.first, w.count > 1 else { return false }
        let molti: Bool
        if ["sono", "hanno", "fanno", "vanno", "danno", "stanno"].contains(v) || v.count >= 6 && !nomiInAno.contains(v) && (v.hasSuffix("ano") || v.hasSuffix("ono")) { molti = true }
        else if ["ha", "viene", "puo", "deve", "va", "genera", "crea", "produce", "provoca", "permette", "rende", "diventa", "contiene", "assorbe", "cresce", "inizia", "comincia", "rimane", "resta", "riesce", "usa", "trasforma"].contains(v) || riflessivo && (v.hasSuffix("a") || v.hasSuffix("e")) { molti = false }
        else { return false }
        // "Si forma quindi un canale", "Sono i muscoli che", "Si pensa che": il soggetto viene dopo, o non serve
        if riflessivo || ["sono", "viene", "vengono", "nascono", "arrivano", "escono", "restano", "cadono"].contains(v) {
            for x in w.dropFirst().prefix(3) { if uno.union(tanti).union(["che", "piu", "come", "perche", "proprio", "cosi"]).contains(x) || x.range(of: #"(?:are|ere|ire|rsi)$"#, options: .regularExpression) != nil { return false }; if ["di", "a", "da", "in", "con", "su", "per", "tra", "fra"].contains(x) { break } }
        }
        guard let prima else { return true }
        let p = ScriptParser.words(prima), soli = p.filter(uno.contains).count
        // "Usano la luce... Catturano l'energia...": continua lo stesso soggetto sottinteso
        if molti, let q = p.first, q.count >= 5, !nomiInAno.contains(q), q.hasSuffix("ano") || q.hasSuffix("ono") { return false }
        if molti { return !p.contains(where: tanti.contains) && p.indices.allSatisfy({ i in p[i] != "e" || i + 1 >= p.count || i < 2 || !uno.contains(p[i + 1]) || !uno.contains(p[i - 2]) }) }
        return soli == 0
    }

    /// Nomi che riprendono tutta una cosa gia' detta, o la chiamano con una parola piu' larga ("questo fenomeno", "questi animali"): non serve averli gia' nominati.
    private static let riprende = #"^(?:\w+(?:zion[ei]|sion[ei]|ment[oi]|enz[ae]|anz[ae]|tur[ae]|aggi[o]?|ism[oi]|ta|tudin[ei])|cos[ae]|cas[oi]|mod[oi]|motiv[oi]|punt[oi]|part[ei]|temp[oi]|period[oi]|moment[oi]|volt[ae]|giorn[oi]|ann[oi]|stagion[ei]|fas[ei]|passagg\w+|process[oi]|fenomen[oi]|effett[oi]|caus[ae]|ciclo|cicli|sistem[ai]|meccanism[oi]|trucc[oh]\w*|legg[ei]|regol[ae]|principi[o]?|lavor[oi]|compit[oi]|ruol[oi]|segnal[ei]|messagg\w+|comand[oi]|stimol[oi]|forz[ae]|spint[ae]|energi[ae]|calore|luc[ei]|suon[oi]|rumor[ei]|ond[ae]|color[ei]|animal[ei]|insett[oi]|uccell[oi]|mammifer[oi]|rettil[ei]|creatur[ae]|esser[ei]|speci[e]?|organism[oi]|piant[ae]|fior[ei]|pianet[ai]|satellit[ei]|stell[ae]|astr[oi]|corp[oi]|cellul[ae]|molecol[ae]|atom[oi]|particell[ae]|sostanz[ae]|material[ei]|liquid[oi]|gas|miscel[ae]|metall[oi]|oggett[oi]|strument[oi]|macchin[ae]|apparecchi[o]?|dispositiv[oi]|organ[oi]|strat[oi]|zon[ae]|luog\w+|post[oi]|aree?|area|lat[oi]|form[ae]|insiem[ei]|grupp[oi]|numer[oi]|element[oi]|pezz[oi]|percors[oi]|stato|stati|tipo|tipi|calo|scontr[oi]|urt[oi]|impatt[oi]|scoppi[o]?|somm[ae]|apparat[oi]|bord[oi]|antic[oa]|antich[ie]|salt[oi]|gir[oi]|squilibri[o]?|equilibri[o]?|scambi[o]?|ultim[oaie]|due|tre|quattro|picco\w+|grand[ei]|stess[oaie]|sottil[ei]|strat[oi]|semplic[ei]|enorm[ei]|minuscol[oaie]|gross[oaie]|lung[oa]|speciali?|continu[oaie]|nuov[oaie]|prim[oaie]|second[oaie]|process[oi]|reazion[ei])$"#
    /// "Questa arteria" quando nessuna arteria e' stata nominata. `prime`: tutto quello che si e' gia' detto, domanda compresa.
    static func maiNominata(_ t: String, prime: [String]) -> String? {
        let w = ScriptParser.words(t), detto = prime.flatMap(ScriptParser.words)
        for i in w.indices.dropLast() where ["questo", "questa", "questi", "queste", "quest", "quel", "quello", "quella", "quei", "quegli", "quelle"].contains(w[i]) {
            let n = w[i + 1]
            // "questo fa contrarre", "quella che": non e' seguito da un nome
            guard n.count >= 4, n.range(of: riprende, options: .regularExpression) == nil, ScriptParser.content(n).count == 1, concorda(w[i], n) else { continue }
            if (detto + w[..<i]).contains(where: { ScriptParser.sameWord($0, n) }) { continue }
            return n
        }
        return nil
    }
    /// "Questa arteria" si', "questo permette" no: un nome finisce quasi sempre come il suo "questo".
    private static func concorda(_ q: String, _ n: String) -> Bool {
        guard let u = n.last else { return false }
        return switch q { case "questa", "quella": u == "a"; case "queste", "quelle": u == "e"; case "questi", "quei", "quegli": u == "i"; case "questo", "quel", "quello": u == "o"; default: "aeio".contains(u) && n.range(of: #"(?:a|o)$"#, options: .regularExpression) != nil }
    }

    /// Parole che non spiegano: complimenti all'argomento, promesse, o solo la domanda detta di nuovo.
    static func riempitivo(_ t: String, domanda: String) -> Bool {
        let f = ScriptParser.fold(t)
        if f.hasSuffix("?") { return false }
        let vuote = #"\b(?:incredibil\w*|affascinant\w*|straordinari\w*|sorprendent\w*|meravigli\w*|stupefacent\w*|magi[ae]|magic\w*|scopriamo\w*|vediamo\w*|andiamo a|non finisce qui|non e tutto|al caso|come (?:abbiamo visto|sai|sapete|vedi|vedete)|e (?:importante|interessante|bello|curioso) (?:capire|sapere|notare|ricordare|vedere)|la risposta e (?:semplice|chiara)|c'e un (?:motivo|segreto|trucco)|ecco (?:il segreto|la risposta|svelato)|tutto (?:qui|chiaro))\b"#
        if f.range(of: vuote, options: .regularExpression) != nil, ScriptParser.content(t).count < 9 { return true }
        let q = ScriptParser.content(domanda), w = ScriptParser.content(t)
        return w.count < 6 && !w.isEmpty && w.allSatisfy { x in q.contains { ScriptParser.sameWord($0, x) } }
    }
    /// Dice la risposta dello Spiegatore (almeno un terzo delle sue parole, senza quelle della domanda), o torna sulla domanda dicendo un motivo.
    static func risponde(_ frase: String, domanda: String, risposta: String) -> Bool {
        guard !frase.hasSuffix("?") else { return false }
        let w = ScriptParser.content(frase), q = Set(Grounding.keywords(domanda)), dq = ScriptParser.content(domanda)
        func quante(_ t: Set<String>) -> Int { t.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count }
        let sue = Set(ScriptParser.content(risposta)).filter { k in !dq.contains { ScriptParser.sameWord(k, $0) } }
        if !sue.isEmpty, quante(sue) * 3 >= sue.count { return true }
        return quante(q) * 2 >= max(1, q.count) && ScriptParser.fold(frase).range(of: #"\b(?:perche|per questo|per (?:quest[aeio]|via|effetto|colpa)|cosi|ecco|quindi|grazie (?:a|al|allo|alla|ai|agli|alle)|serve|servono|a causa|causat\w+|provoc\w+|dovut\w+|insomma|permett\w+|dipend\w+)\b"#, options: .regularExpression) != nil
    }
    /// Quale frase da' la risposta: quella con piu' parole della risposta dello Spiegatore; se nessuna ne ha, l'ultima che torna sulla domanda dicendo un motivo.
    static func laRisposta(_ F: [String], domanda: String, risposta: String) -> Int? {
        let dq = ScriptParser.content(domanda), sue = Set(ScriptParser.content(risposta)).filter { k in !dq.contains { ScriptParser.sameWord(k, $0) } }
        let q = F.indices.dropFirst().filter { !F[$0].hasSuffix("?") }.map { i in let w = ScriptParser.content(F[i]); return (i, sue.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count) }
        if let m = q.max(by: { $0.1 < $1.1 }), m.1 > 0 { return m.0 }
        return F.indices.dropFirst().last { risponde(F[$0], domanda: domanda, risposta: risposta) }
    }
    /// Le parole da cercare nel vocabolario: minuscole, senza cifre e che nella fonte non ci sono.
    static func daCercare(_ t: String, fonte: String) -> [String] {
        let note = ScriptParser.words(fonte), pezzi = t.split(whereSeparator: { !$0.isLetter }).map(String.init)
        return pezzi.enumerated().filter { i, p in p.count >= 4 && (i == 0 || p.first?.isLowercase == true) }.map { $1.lowercased() }.filter { p in !note.contains { ScriptParser.fold(p) == $0 || ScriptParser.sameWord(ScriptParser.fold(p), $0) } }
    }

    /// Gli stessi controlli su tutto il testo, nella forma che torna all'Autore. `ignote`: le parole che il vocabolario non conosce.
    static func difettiInPiu(_ F: [Riga], domanda: String, risposta: String, ignote: Set<String>, secondi: Double = ControlloScena.durate.lowerBound) -> Difetti {
        var out: [String] = [], no: Set<Int> = []
        for (k, r) in F.enumerated() {
            let f = r.testo
            if let p = f.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).first(where: ignote.contains) { out.append("la parola \"\(p)\" non esiste in italiano: \"\(f)\""); no.insert(k) }
            if senzaSenso(f, prima: k > 0 ? F[k - 1].testo : nil) { out.append("frase che da sola non si capisce, di' la cosa col suo nome: \"\(f)\""); no.insert(k) }
            if parlaDelCompito(f) { out.append("parla della fonte o del compito, non della cosa: \"\(f)\""); no.insert(k) }
            if k > 0, senzaSoggetto(f, prima: F[k - 1].testo) { out.append("non si capisce chi lo fa, metti il soggetto col suo nome: \"\(f)\""); no.insert(k) }
            if k > 0, let n = maiNominata(f, prime: [domanda] + F[..<k].map(\.testo)) { out.append("\"\(n)\" non e' mai stato nominato prima: di' che cos'e', o togli la frase: \"\(f)\""); no.insert(k) }
            if k > 0, riempitivo(f, domanda: domanda) { out.append("frase che non spiega niente: \"\(f)\""); no.insert(k) }
        }
        // cinque frasi corte passano il conto ma non fanno un video
        if F.count >= 5, TempiScena.stima(F.map(\.testo)) < secondi { out.append("le frasi sono troppo poche e corte: aggiungi altre cose della fonte che servono a capire") }
        if let u = F.last?.testo, F.count > 1, !risponde(u, domanda: domanda, risposta: risposta) { out.append("l'ultima frase non risponde alla domanda: \"\(u)\"") }
        return (out, no)
    }
}

extension Frasi {
    /// Il passo e' raccontato: almeno meta' delle sue parole stanno in una frase, o in due vicine.
    static func racconta(_ F: [Riga], _ passo: String) -> Int? {
        let p = Set(ScriptParser.content(passo)); guard !p.isEmpty else { return 0 }
        let w = F.map { ScriptParser.content($0.testo) }
        func quante(_ i: Int) -> Int { let t = i > 0 ? w[i] + w[i - 1] : w[i]; return p.filter { k in t.contains { ScriptParser.sameWord(k, $0) } }.count }
        return F.indices.first { quante($0) * 2 >= p.count }
    }
    /// I passi della spiegazione che nel testo non ci sono: finche' ce n'e' uno lo Short non e' finito.
    static func mancano(_ F: [Riga], _ s: Spiegazione?) -> [Spiegazione.Anello] { (s?.anelli ?? []).filter { !$0.fatti.isEmpty && racconta(F, $0.testo) == nil } }

    /// Un passo saltato anche al secondo tentativo entra con le parole dello Spiegatore, al suo posto: dopo quello di prima e mai dopo la risposta. Passa poi dal Controllore come le altre.
    static func finita(_ F: [Riga], _ s: Spiegazione?, domanda: String, fonti: [String], secondi: Double) -> (righe: [Riga], aggiunte: [String]) {
        var out = F, dette: [String] = [], dopo = 0
        for a in s?.anelli ?? [] {
            if let i = racconta(out, a.testo) { dopo = max(dopo, i); continue }
            let n = a.fatti.compactMap { Int($0.dropFirst()) }, r = Riga(testo: a.testo.hasSuffix(".") ? a.testo : a.testo + ".", fonti: n)
            guard !n.isEmpty, out.count > 1, out.count < ControlloScena.frasi, (6...ControlloScena.paroleFrase).contains(parole(r.testo)), fuoriFonte(r.testo, n, fonti, domanda: domanda).isEmpty, !senzaSenso(r.testo, prima: nil),
                  !out.contains(where: { stessa($0.testo, r.testo) }), TempiScena.stima((out + [r]).map(\.testo)) <= secondi else { continue }
            let i = min(dopo + 1, out.count - 1)
            out.insert(r, at: i); dopo = i; dette.append(r.testo)
        }
        return (out, dette)
    }
}

/// La spiegazione dello Spiegatore: la risposta e i passi, ognuno col numero della frase che lo dice.
extension Spiegazione {
    static func leggi(_ raw: String, fonti: Int) -> Spiegazione {
        var s = Spiegazione(risposta: "", mostra: [], anelli: [])
        for r in LettoreFatti.righe(raw) {
            let numeri = r.components(separatedBy: "[").dropFirst().flatMap { $0.prefix { $0 != "]" }.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }.filter { (1...max(1, fonti)).contains($0) }
            let t = Grounding.accents(r.replacingOccurrences(of: #"\s*\[[\d\s,e]*\]"#, with: "", options: .regularExpression))
            if let m = t.range(of: #"^RISPOSTA\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) { s.risposta = String(t[m.upperBound...]) }
            else if let m = t.range(of: #"^\d\s*[.):]\s*"#, options: .regularExpression), t[m.upperBound...].count > 8 { s.anelli.append(.init(testo: String(t[m.upperBound...]), fatti: numeri.map { "S\($0)" })) }
            // a volte la risposta arriva senza la parola RISPOSTA: e' la frase prima dei passi
            else if s.risposta.isEmpty, s.anelli.isEmpty, t.split(separator: " ").count > 5 { s.risposta = t }
        }
        return s
    }
}
