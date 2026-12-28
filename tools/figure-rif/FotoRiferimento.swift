import Foundation

/// La foto da far guardare a chi disegna: dal solo nome sbaglia la forma (un motore a scoppio diventa una moto). Qui si cerca e si mette in fila; chi guarda se e' davvero quella cosa e chi la ritaglia sta fuori.
/// Solo CC0 e pubblico dominio: la foto non si vede, ma il disegno le somiglia, e cosi' non si deve niente a nessuno.
enum FotoRiferimento {
    static let licenze = "haswbstatement:P275=Q6938433|P6216=Q19652"
    private static let aperto = #"\b(?:cut-?away|cut away|cross[- ]sections?|sectioned|sectional|cut open|interior view|internals?)\b"#
    private static func c(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }

    /// Le domande a Wikimedia Commons, dalla piu' precisa. Di uno spaccato serve una foto della cosa aperta; di una cosa intera, una dove si vedono i pezzi di cui si parla.
    static func domande(_ s: Soggetto, nome: String, dentro: Bool, pezzi: [String]) -> [(url: URL, ritrae: Bool)] {
        let n = nome.lowercased(), capo = n.split(separator: " ").last.map(String.init) ?? n
        // "cutaway engine" e' come lo scrive chi carica la foto: il nome per intero quasi nessuno
        var q = dentro ? ["cutaway \(capo)", "\"\(n)\" \"cross section\""] : ["intitle:\"\(n)\""]
        if !dentro, let p = pezzi.first(where: { !$0.contains(" ") }) { q.insert("\"\(n)\" \(p)", at: 0) }
        func url(_ cosa: String) -> URL {
            var u = URLComponents(url: Archivi.commons(s, .ritrae), resolvingAgainstBaseURL: false)!
            u.queryItems = u.queryItems!.map { $0.name == "gsrsearch" ? URLQueryItem(name: "gsrsearch", value: "\(cosa) filetype:bitmap filew:>1400 \(licenze)") : $0 }
            u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            return u.url!
        }
        return q.map { (url($0), false) } + (dentro ? [] : [(url("haswbstatement:P180=\(s.elemento)"), true)])
    }

    /// La stessa domanda a Openverse, che di Commons e dei musei tiene un elenco suo: risponde anche quando la ricerca di Commons e' troppo occupata (di giorno succede spesso).
    static let fonti = "wikimedia," + Archivi.fontiOpenverse
    static func openverse(_ s: Soggetto, nome: String, dentro: Bool) -> [URL] {
        let n = nome.lowercased(), capo = n.split(separator: " ").last.map(String.init) ?? n
        return (dentro ? ["\(capo) cutaway", "\(n) cross section"] : [n]).map { q in
            var u = URLComponents(url: Archivi.openverse(s), resolvingAgainstBaseURL: false)!
            u.queryItems = u.queryItems!.map { x in ["q": q, "license": "cc0,pdm", "source": fonti][x.name].map { URLQueryItem(name: x.name, value: $0) } ?? x }
            return u.url!
        }
    }

    static func voto(_ x: Candidata, _ s: Soggetto, nome: String, dentro: Bool, pezzi: [String]) -> Double? {
        let t = x.parole, titolo = String(t.split(separator: "|").first ?? ""), chi = "\(s.inglese) \(s.nome) \(nome)"
        var io = s; io.altri.append(nome)
        guard !x.licenza.obbligo, !c(t, Archivi.vietate), x.raffigura || Archivi.parla(x, di: io) else { return nil }
        var v = 3 - 0.05 * Double(min(x.ordine, 40)) + Double(x.premio) * 0.6 + (Archivi.parla(x, di: io, soloTitolo: true) ? 1.5 : 0)
        if c(t, Archivi.arte), !c(chi, Archivi.arte) { v -= 3 }
        if c(t, Archivi.gente), !c(chi, Archivi.gente) { v -= 3 }
        if dentro { v += c(titolo, aperto) ? 3 : c(t, aperto) ? 1.5 : -3 }
        let w = Storpia.parole(t)
        v += 0.8 * Double(pezzi.filter { p in Storpia.parole(p).last.map { u in w.contains { $0.hasPrefix(u.prefix(6)) } } ?? false }.count)
        return v >= 1.5 ? v : nil
    }
    static func ordina(_ tutte: [Candidata], _ s: Soggetto, nome: String, dentro: Bool, pezzi: [String]) -> [Candidata] {
        var visti = Set<String>(), serie = Set<String>()
        return tutte.compactMap { x -> (Candidata, Double)? in visti.insert(x.credito.id).inserted ? voto(x, s, nome: nome, dentro: dentro, pezzi: pezzi).map { (x, $0) } : nil }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.credito.id < $1.0.credito.id }.map(\.0).filter { serie.insert(Archivi.serie($0)).inserted }
    }

    /// Il ritaglio serve intero o quasi: di una cosa a meta' chi disegna farebbe una cosa a meta'. Meno severo di FotoCreata.voto: qui la foto non si mostra.
    static func difetto(_ s: Scontorno) -> String? {
        if s.volti > 0 || s.persone > 0 { return "c'e' una persona" }
        if s.testo > 0.04 { return "ci sono scritte" }
        if s.area < 0.05 || s.lato < 300 { return "troppo piccola" }
        if s.area > 0.9 || s.bordi > 2 { return "tagliata" }
        return s.unico < 0.6 ? "a pezzi" : nil
    }

    /// La richiesta per chi ha una foto da guardare: la forma viene di li', lo stile resta il nostro.
    static func testo(_ d: FiguraGenerata.Descrizione) -> String {
        let t = FiguraGenerata.testo(d)
        return t.replacingOccurrences(of: "illustration of a single \(d.inglese)", with: "illustration of the same \(d.inglese) as in the reference image, with the same real shape and parts")
            .replacingOccurrences(of: "A single \(d.inglese),", with: "The same \(d.inglese) as in the reference image, redrawn with the same real shape, parts and proportions,")
    }
}
