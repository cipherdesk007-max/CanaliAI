import Foundation

// Quanto ci si fida di un sito quando si cerca una spiegazione (PROGETTO 3.6, punto 5). Lo decide il codice dall'indirizzo, mai quello che la pagina dice di se'.
enum Siti {
    /// L'hai chiesto tu in chat ("cerca sul web"): gli altri siti si guardano subito, insieme a Wikipedia.
    @TaskLocal static var chiesto = false
    /// L'ordine in cui si guardano. `altri`: siti che non conosciamo, mai da soli. `mai`: forum, copie di Wikipedia, negozi, satira.
    enum Grado: Int, Comparable, Sendable { case enti = 1, enciclopedie, stampa, altri, mai
        static func < (a: Grado, b: Grado) -> Bool { a.rawValue < b.rawValue } }

    /// Enti, universita', musei e riviste che non si riconoscono dalla fine dell'indirizzo (.gov, .edu, .ac.uk e .int li conosce gia' Fiducia.punti).
    private static let enti: Set<String> = Set("""
    ingv.it cnr.it infn.it inaf.it asi.it iss.it enea.it isprambiente.it protezionecivile.it museoscienza.org muse.it museogalileo.it musee.it mnhn.fr amnh.org si.edu fieldmuseum.org nhm.ac.uk cern.ch esa.int \
    unibo.it unimi.it unipd.it unipi.it uniroma1.it uniroma2.it uniroma3.it unito.it unina.it unifi.it unige.it unipv.it unipr.it unimore.it unict.it unipa.it uniba.it unitn.it units.it uniud.it unive.it univr.it unisi.it unipg.it polimi.it polito.it sissa.it sns.it santannapisa.it \
    nature.com science.org pnas.org cell.com thelancet.com europepmc.org plos.org royalsociety.org lescienze.it scientificamerican.com humanitas.it airc.it ox.ac.uk
    """.split(whereSeparator: \.isWhitespace).map(String.init))
    /// Siti che ripubblicano Wikipedia: non sono una seconda voce.
    private static let copie = #"(?:^|\.)(?:wikiwand|wikizero|alchetron|everybodywiki|dbpedia|wikibrief|frwiki|qaz|ecured|academic-accelerator|dizionari|sapere-it|thefreedictionary|infogalactic|wiki2|wikimili|hmong|kiddle|knowpia|mywikibiz|peoplepill|definitions|en-academic|academic)\.(?:com|org|net|it|wiki|ru|cu|co)$"#
    private static let forum = #"(?:^|\.)(?:forum\w*|community|board|answers|ask)\.|(?:^|\.)(?:stackexchange|stackoverflow|quora|reddit|answers|forumfree|forumcommunity|4chan|yahoo|wikihow|skuola|studenti|docsity|chegg|brainly|fandom)\."#
    private static let negozi = #"(?:^|\.)(?:amazon|ebay|etsy|aliexpress|temu|walmart|mediaworld|unieuro|decathlon|leroymerlin|zalando|subito|shopify|myshopify|ibs|lafeltrinelli)\.|(?:^|\.)(?:shop|store|negozio|buy)\.|(?:shop|store|negozio)\.(?:it|com|net)$|\.(?:shop|store)$"#
    private static let viaNegozio = #"/(?:shop|store|negozio|prodott[oi]|products?|carrello|cart|checkout|offerte|acquista|dp)(?:/|$)"#
    private static let viaForum = #"/(?:forum|forums|viewtopic|showthread|threads?|topic|community|domande|questions?)(?:[/.]|$)"#
    private static func c(_ s: String, _ p: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }

    static func grado(_ u: URL) -> Grado {
        let h = (u.host ?? "").lowercased(), d = Fiducia.dominio(h), via = u.path, brutto = c(h, copie) || c(h, forum) || c(h, negozi) || c(via, viaNegozio) || c(via, viaForum)
        // scelto da te: vale come un ente; un forum o un negozio scelto da te si legge, ma non basta da solo
        if mio(h) { return brutto ? .altri : .enti }
        if brutto { return .mai }
        let p = Fiducia.punti(h)
        if enti.contains(d) || p >= 90 { return .enti }
        if d == "treccani.it" || d == "britannica.com" || d == "wikipedia.org" { return .enciclopedie }
        if p >= 75 { return .stampa }
        return p >= 40 ? .altri : .mai
    }
    /// Il testo di una pagina che vende: prezzi e carrello, qualunque sia l'indirizzo.
    static func vende(_ testo: String) -> Bool {
        let t = String(testo.prefix(20_000)), n = t.components(separatedBy: "€").count + t.components(separatedBy: "$").count - 2
        func quante(_ p: String) -> Int { (try? NSRegularExpression(pattern: p, options: .caseInsensitive))?.numberOfMatches(in: t, range: NSRange(t.startIndex..., in: t)) ?? 0 }
        let m = quante(#"\b(?:aggiungi al carrello|acquista (?:ora|subito|online)|compra (?:ora|subito|online)|spedizione gratuita|sconto del|codice sconto|add to (?:cart|basket)|buy now|free shipping|order now|in stock)\b"#)
        return m >= 2 || m >= 1 && n >= 2 || n >= 8
    }

    // MARK: i siti di cui ti fidi tu

    static let chiave = "sitiFidati", massimo = 12
    /// "https://www.museo.it/pagina, focus.it" -> ["museo.it", "focus.it"]. Solo nomi pubblici.
    static func leggi(_ s: String) -> [String] {
        s.split(whereSeparator: { $0.isWhitespace || ",;".contains($0) }).compactMap { x -> String? in
            let t = x.contains("://") ? String(x) : "https://" + x
            guard let u = URL(string: t).flatMap(ReteFonti.pubblico), let h = u.host else { return nil }
            return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
        }.reduce(into: []) { if !$0.contains($1), $0.count < massimo { $0.append($1) } }
    }
    static var miei: [String] {
        get { leggi(UserDefaults.standard.string(forKey: chiave) ?? "") }
        set { UserDefaults.standard.set(newValue.joined(separator: " "), forKey: chiave) }
    }
    static func mio(_ host: String) -> Bool { let h = host.lowercased(); return miei.contains { h == $0 || h.hasSuffix("." + $0) } }
}

extension Fiducia {
    /// Salute, soldi, legge, politica: il video si fa, ma lo guardi tu sulla scheda. Mai il pilota automatico.
    static func delicata(_ tema: String) -> String? {
        let t = ScriptParser.fold(tema)
        func ha(_ p: String) -> Bool { t.range(of: "\\b(?:\(p))\\b", options: .regularExpression) != nil }
        if ha(#"salute|malatt\w+|malat[oaie]|cur(?:a|e|are|arsi) (?!di\b)\w+|si cura(?:no)?|guarir\w*|medicin\w+|medic[oi]|farmac\w+|vaccin\w+|antibiotic\w+|diet[ae]|dimagr\w+|ingrass\w+|tumor\w+|cancro|diabet\w+|sintom\w+|terapi\w+|chemioterapi\w+|gravidanz\w+|incint\w+|depression\w+|ansia|vitamin\w+|integrator\w+|infart\w+|ictus|virus|covid\w*|influenza|febbre|allergi\w+|psicolog\w+|suicid\w+|drog(?:a|he)|alcol\w*|fum(?:are|o fa)|aborto|contraccett\w+|pillol[ae]|mal di \w+|disturb[oi]"#) { return "salute" }
        if ha(#"soldi|denaro|invest\w+|borsa valori|in borsa|azioni in|azionari\w*|mutu[oi]|bitcoin|cripto\w*|criptovalut\w+|tass[ae]|fisco|fiscal\w+|pension\w+|inflazion\w+|banc(?:a|he)|prestit[oi]|stipendi\w*|guadagn\w+|trading|debit[oi]|risparmi\w*|economia|interessi"#) { return "soldi" }
        // "la legge di gravita'" e' fisica
        if ha(#"legal[ei]|illegal[ei]|avvocat\w+|reat[oi]|mult[ae]|contratt[oi]|tribunal\w+|processo penale|licenziament\w+|ereditare|sentenz[ae]|diritt[oi]|costituzion\w+|divorzi\w+|leggi (?:italian\w+|sul\w*|contro)|legge (?:italian\w+|sul\w*|contro|dello stato)|per legge|carcere"#) { return "legge" }
        if ha(#"politic\w+|elezion\w+|elettoral\w+|vot(?:o|are|i)|govern[oi]|president[ei]|premier|partit[oi] (?!a|di (?:calcio|tennis))\w+|parlament\w+|referendum|ministr[oi]|senat\w+|dittat\w+|comunis\w+|fascis\w+|migrant\w+|immigra\w+|guerra (?:in|fra|tra)|israel\w*|palestin\w+|ucrain\w+|putin|trump"#) { return "politica" }
        return nil
    }
}
