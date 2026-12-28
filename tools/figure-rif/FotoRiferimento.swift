import Foundation

/// La foto da far guardare a chi disegna: dal solo nome sbaglia la forma (un motore a scoppio diventa una moto). Qui si cerca e si mette in fila; chi guarda se e' davvero quella cosa e chi la ritaglia sta fuori.
/// Solo CC0 e pubblico dominio: la foto non si vede, ma il disegno le somiglia, e cosi' non si deve niente a nessuno.
enum FotoRiferimento {
    static let licenze = "haswbstatement:P275=Q6938433|P6216=Q19652"
    private static let aperto = #"\b(?:cut-?away|cut away|cross[- ]sections?|sectioned|sectional|cut open|interior view|internals?)\b"#
    private static func c(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }

    /// Le domande a Wikimedia Commons, dalla piu' precisa. Di uno spaccato serve una foto della cosa aperta; di una cosa intera, una dove si vedono i pezzi di cui si parla.
    static func domande(_ s: Soggetto, nome: String, dentro: Bool, pezzi: [String]) -> [(url: URL, ritrae: Bool)] {
        var nomi = [nome.lowercased()]
        if s.inglese.lowercased() != nomi[0] { nomi.append(s.inglese.lowercased()) }
        let q: [String] = dentro ? nomi.flatMap { n in ["\"\(n)\" cutaway", "\"\(n)\" \"cross section\""] } : nomi.flatMap { n in pezzi.prefix(2).map { "\"\(n)\" \($0)" } + ["intitle:\"\(n)\""] }
        func url(_ cosa: String) -> URL {
            var u = URLComponents(url: Archivi.commons(s, .ritrae), resolvingAgainstBaseURL: false)!
            u.queryItems = u.queryItems!.map { $0.name == "gsrsearch" ? URLQueryItem(name: "gsrsearch", value: "\(cosa) filetype:bitmap filew:>1400 \(licenze)") : $0 }
            u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            return u.url!
        }
        return q.map { (url($0), false) } + (dentro ? [] : [(url("haswbstatement:P180=\(s.elemento)"), true)])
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
}
