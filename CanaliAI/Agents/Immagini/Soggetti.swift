import Foundation

/// La cosa vera da far vedere: voce di Wikipedia, nome inglese (gli archivi parlano inglese) ed elemento Wikidata.
struct Soggetto: Codable, Hashable {
    var nome: String
    var inglese: String
    var elemento: String
    var descrizione: String
    var altri: [String] = []

    /// Cose che si possono fotografare. Un'idea ("energia"), un organo ("cuore") o una persona no: darebbero foto fuori luogo.
    static let visibili = #"\b(?:speci[ei]|gener[ei]|famiglia|ordine|classe|razza|mammifer\w*|uccell\w*|pesc[ei]|mollusc\w*|insett\w*|rettil\w*|anfibi\w*|crostace\w*|aracnid\w*|animal\w*|dinosaur\w*|piant[ae]|alber[oi]|fior[ei]|frutt[oi]|fung[oh]\w*|ortagg\w*|cereal\w*|pianeta|satellite naturale|stella|galassi\w*|nebulos\w*|costellazion\w*|comet\w*|asteroid\w*|luna|citta|citta'|città|comune|capitale|isol[ae]|arcipelago|montagn\w*|monte|catena montuosa|vulcan\w*|fium[ei]|lag[oh]\w*|mar[ei]|acqua salata|oceano|desert\w*|cascat\w*|canyon|ghiacciai\w*|grott[ae]|forest\w*|barriera corallina|parco nazionale|monument\w*|edifici\w*|torr[ei]|castell\w*|cattedral\w*|basilic\w*|chies[ae]|tempi[oi]|pont[ei]|anfiteatro|piramid\w*|sito archeologico|struttura (?:geologica|architettonica)|formazione geologica|treni?|locomotiv\w*|nav[ei]|velier\w*|aere[oi]|aeromobil\w*|elicotter\w*|sottomarin\w*|razz[oi]|sonda spaziale|telescopi\w*|stazione spaziale|strument\w* musical\w*|bevand\w*|aliment\w*|dolc[ei]|mineral\w*|metall[oi]|gemm[ae]|cristall\w*|fenomeno (?:ottico|atmosferico|meteorologico|naturale)|precipitazion\w*|temporal\w*|fulmin\w*|ciclon\w*|nub[ei])\b"#
    static let mai = #"\b(?:organ[oi]|muscol\w*|tessut[oi]|ghiandol\w*|parte del corpo|malatti\w*|patologi\w*|disturb\w*|farmac\w*|calciator\w*|cantant\w*|attor\w*|attric\w*|politic\w*|imprenditor\w*|scrittor\w*|fisic[oa]|regista|giornalista|aziend\w*|casa automobilistica|societa|società|marchi\w*|impresa|film|album|bran[oi]|gruppo musicale|serie televisiva|videogioc\w*|personaggi\w*|fumett\w*|romanz\w*|squadra|partito|programma televisivo|applicazion\w*|sito web|pagina di)\b|\(\d{3,4}\s*[-–]"#
    private static func c(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }
    var visibile: Bool { !Self.c(descrizione, Self.mai) && Self.c(descrizione, Self.visibili) }
    var escluso: Bool { Self.c(descrizione, Self.mai) }
    /// Nomi inconfondibili (specie, luoghi, monumenti): basta che ne parlino descrizione o categorie. Con gli altri si pretende il titolo.
    var preciso: Bool { inglese.contains(" ") || Self.c(descrizione, #"\b(?:speci[ei]|gener[ei]|famiglia|pianeta|monument\w*|citta|città)\b"#) }
    var opera: Bool { Self.c(descrizione, #"\b(?:dipint\w*|scultur\w*|statu[ae]|affresc\w*|monument\w*|fontan\w*|mosaic\w*)\b"#) }
    /// Vale la pena chiedere alla NASA: cielo, spazio e Terra vista dall'alto.
    var spazio: Bool { Self.c(descrizione, #"pianeta|satellite naturale|stella|galassi|nebulos|comet|asteroid|sistema solare|spazial|telescopi|astronom|razz[oi]|aurora|fenomeno ottico|atmosfer|ciclon|vulcan|ghiacciai|luna\b"#) || inglese == "Sun" || inglese == "Earth" || inglese == "Moon" }
}

/// Dalle frasi del video ai soggetti da cercare.
enum Soggetti {
    static let vuote: Set<String> = Set("""
    il lo la i gli le un uno una di a da in con su per tra fra del dello della dei degli delle al allo alla ai agli alle dal dallo dalla dai dagli dalle nel nello nella nei negli nelle sul sullo sulla sui sugli sulle
    e ed o ma se che chi cui non piu meno molto poco tanto tutto tutti tutte ogni quale quanto quanti quante quando dove come perche cosa questo questa questi queste quello quella quelli quelle suo sua suoi sue tuo tua tuoi tue loro mio nostro
    e' ha hanno sono era erano essere avere puo possono fa fanno va vanno sta stanno ecco solo anche ancora mai sempre gia poi ora oggi ieri qui li ci si ne vi mi ti lui lei noi voi io tu
    due tre quattro cinque sei sette otto nove dieci cento mille mila milioni miliardi primo prima secondo seconda terzo anno anni giorno giorni ora ore minuti secondi metri chilometri gradi volte parte modo tipo vero vera grande grandi piccolo piccola nuovo nuova
    video canale short iscriviti segreto segreti curiosita fatto fatti storia motivo numero numeri nome esempio mondo vita persone gente uomo donna
    """.split { $0 == " " || $0 == "\n" }.map(String.init))
    static let pianeti: Set<String> = ["giove", "marte", "venere", "mercurio", "saturno", "urano", "nettuno", "plutone"]

    /// "polpi" -> polpo, polpe...: Wikipedia ha le voci al singolare.
    static func singolari(_ p: String) -> [String] {
        guard p.count > 3 else { return [] }
        let r = String(p.dropLast())
        if p.hasSuffix("chi") || p.hasSuffix("ghi") { return [String(p.dropLast(2)) + "o"] }
        if p.hasSuffix("che") || p.hasSuffix("ghe") { return [String(p.dropLast(2)) + "a"] }
        if p.hasSuffix("i") { return [r + "o", r + "e"] }
        if p.hasSuffix("e") { return [r + "a"] }
        return []
    }

    /// Possibili titoli di una frase, dal piu' lungo al piu' corto. Tengono gli accenti (servono a Wikipedia).
    static func titoli(_ frase: String) -> [String] {
        let w = frase.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: #"\b\p{L}{1,5}'"#, with: " ", options: .regularExpression).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        func vuota(_ s: String) -> Bool { let k = Storpia.parole(s).first ?? ""; return k.count < 3 || vuote.contains(k) || k.allSatisfy(\.isNumber) }
        var out: [String] = []
        for n in [3, 2] where w.count >= n { for i in 0...(w.count - n) where !vuota(w[i]) && !vuota(w[i + n - 1]) { out.append(w[i..<(i + n)].joined(separator: " ")) } }
        for x in w where !vuota(x) {
            let k = x.lowercased()
            if pianeti.contains(k) { out.append("\(k.prefix(1).uppercased())\(k.dropFirst()) (astronomia)") } else { out.append(x); out += singolari(x) }
        }
        return out.map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }

    /// Titoli da chiedere tutti insieme (una richiesta sola): prima l'argomento, poi le frasi.
    static func daChiedere(argomento: String, titolo: String, frasi: [String]) -> [String] {
        var visti = Set<String>(), out: [String] = []
        func metti(_ t: [String]) { for x in t where visti.insert(x).inserted { out.append(x) } }
        metti(titoli(argomento)); metti(titoli(titolo).filter { !$0.contains(" ") || out.count < 20 })
        // nelle frasi le parole singole valgono piu' delle coppie a caso; le coppie solo se hanno una maiuscola in mezzo ("Torre Eiffel")
        for f in frasi { metti(titoli(f).filter { t in !t.contains(" ") || t.contains("(") || t.split(separator: " ").dropFirst().contains { $0.first?.isUppercase == true } }) }
        return Array(out.prefix(50))
    }

    struct Piano: Equatable { var principale: Soggetto?; var scene: [Soggetto?] }
    /// Il soggetto di ogni scena: quello nominato nella frase se si puo' fotografare, altrimenti quello del video.
    static func piano(argomento: String, titolo: String, frasi: [String], voci: [String: Soggetto]) -> Piano {
        func primo(_ testo: String, _ ok: (Soggetto) -> Bool) -> Soggetto? { titoli(testo).lazy.compactMap { voci[$0] }.first(where: ok) }
        var conta: [String: (Soggetto, Int)] = [:]
        for (t, peso) in [(argomento, 4), (titolo, 3)] + frasi.map({ ($0, 1) }) { for s in Set(titoli(t).compactMap { voci[$0] }) where s.visibile { conta[s.elemento, default: (s, 0)].1 += peso } }
        let forte = conta.values.max { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.elemento > $1.0.elemento }?.0
        // un argomento che non e' una cosa ("il sonno") va bene solo se non e' una persona, un marchio o un organo
        let principale = forte ?? primo(argomento) { !$0.escluso && $0.descrizione != "" }
        return Piano(principale: principale, scene: frasi.map { f in primo(f) { $0.visibile } ?? principale })
    }
    /// Parole inglesi della frase, da voci anche non fotografabili ("ventosa" -> "sucker"): servono solo a scegliere tra foto gia' buone.
    static func indizi(_ frase: String, voci: [String: Soggetto], tranne s: Soggetto?) -> [String] {
        Array(Set(titoli(frase).compactMap { voci[$0] }.filter { $0.elemento != s?.elemento }.flatMap { Storpia.parole($0.inglese) }.filter { $0.count > 3 })).sorted()
    }
}
