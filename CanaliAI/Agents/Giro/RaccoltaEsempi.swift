import Foundation

/// Gli esempi fatti bene: quelli dentro l'app (Resources/Esempi, sola lettura) e quelli che la persona ha tenuto (Documents/canaliai-esempi.json).
/// Da un esempio si prendono solo inquadrature, ritmo, luce e colore: testo e fatti non passano mai a un altro video.
struct RaccoltaEsempi: Sendable {
    struct Mio: Codable, Hashable, Sendable { var esempio: EsempioVideo, scena: Scena, tempi: TempiScena?, foto: Data?, video: UUID? }
    static let file = "canaliai-esempi.json", massimo = 40

    var ricette: [RicettaVideo], dentro: [RicettarioVideo.Voce], miei: [Mio]
    /// Quelli dell'app che la persona ha tolto: l'AI non li usa piu'. Si possono rimettere.
    var tolti: Set<String> = []
    var restano: [RicettarioVideo.Voce] { dentro.filter { !tolti.contains($0.esempio.id) } }

    /// Quelli dell'app. Un esempio che non si legge non c'e' e basta: gli altri restano.
    static func dellApp(_ leggi: (String) -> Data?) -> (ricette: [RicettaVideo], esempi: [RicettarioVideo.Voce]) {
        let j = JSONDecoder()
        let voci = leggi("esempi.json").flatMap { try? j.decode([EsempioVideo].self, from: $0) } ?? []
        return (leggi("ricette.json").map(RicettarioVideo.leggiRicette) ?? [], voci.compactMap { e in
            leggi("esempio-\(e.id).scena.json").flatMap { try? j.decode(Scena.self, from: $0) }.map { s in
                .init(esempio: e, scena: s, tempi: leggi("esempio-\(e.id).tempi.json").flatMap { try? j.decode(TempiScena.self, from: $0) })
            }
        })
    }
    /// nil = il file c'e' ma non si legge: non va scritto sopra.
    static func mieiDa(_ u: URL) -> [Mio]? {
        guard FileManager.default.fileExists(atPath: u.path) else { return [] }
        return (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode([Mio].self, from: $0) }
    }

    var ricettario: RicettarioVideo { .init(ricette: ricette, esempi: miei.map { .init(esempio: $0.esempio, scena: $0.scena, tempi: $0.tempi) } + restano) }
    var tutti: [EsempioVideo] { miei.map(\.esempio) + restano.map(\.esempio) }

    /// Un video riuscito diventa un esempio: la domanda dice da sola di che tipo e'.
    func nuovo(_ s: Scena, tempi: TempiScena?, titolo: String, fonti: [String], foto: Data?, video: UUID) -> Mio {
        let r = RicettarioVideo(ricette: ricette).tipo(s.domanda)
        let nomi = ScriptParser.fold(titolo).split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 && !Self.comuni.contains($0) }
        return .init(esempio: .init(id: "mio-" + video.uuidString.lowercased(), titolo: titolo, perche: "L'hai scelto tu." + (r.map { " Tipo di domanda: \($0.nome.lowercased())." } ?? ""), nomi: nomi, ricetta: r?.id, fonti: fonti, mio: true),
                     scena: s.senzaPosti, tempi: tempi, foto: foto, video: video)
    }
    private static let comuni: Set<String> = ["come", "perche", "cosa", "quando", "quello", "quella", "sono", "fatto", "fatta", "forma", "formano", "funziona", "funzionano", "fanno", "hanno", "della", "delle", "dello", "degli", "nella", "video", "short", "anche", "tutti", "sulla"]

    // MARK: "fanne uno come quello del finestrino, sui vulcani"

    enum Chiesto: Equatable { case fallo(esempio: String, tema: String), manca(esempio: String, titolo: String), nonTrovato(String) }
    /// nil = non parla di un esempio.
    func leggi(_ testo: String) -> Chiesto? {
        let t = testo.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
        func r(_ m: String, _ x: String, _ da: String.Index? = nil) -> Range<String.Index>? { x.range(of: m, options: [.regularExpression, .caseInsensitive], range: (da ?? x.startIndex)..<x.endIndex) }
        guard let v = r(#"^(?:ok[, ]+|s[iì][, ]+|ora |adesso )?(?:puoi |mi )?(?:fai|fanne|fammi|fammene|falle|crea|creami|creane|prepara|preparane|voglio|vorrei|facciamo|facciamone)\b"#, t),
              let c = r(#"\b(?:come|tipo|simile a|uguale a)\s+(?:(?:quell[oa]|l'esempio|il video|lo short)\s+(?:(?:su |d)[a-z]*'?|chiamato)?\s*|(?=["«\u201C]))"#, t, v.upperBound) else { return nil }
        let dopo = String(t[c.upperBound...]), testa = String(t[v.upperBound..<c.lowerBound])
        // il nome: il titolo tra virgolette, o la prima parola di un esempio entro le prime sei
        var trovato: EsempioVideo?, fine = dopo.startIndex
        if let q = r(#"["«\u201C][^"»\u201D]{2,120}["»\u201D]"#, dopo), q.lowerBound == dopo.startIndex {
            let n = ScriptParser.fold(String(dopo[q]).trimmingCharacters(in: CharacterSet(charactersIn: "\"«»\u{201C}\u{201D}")))
            trovato = tutti.first { ScriptParser.fold($0.titolo) == n } ?? trova(n.split { !$0.isLetter }.map(String.init))
            fine = q.upperBound
        } else {
            var i = dopo.startIndex, contate = 0
            while contate < 6, let w = r(#"\p{L}+"#, dopo, i) {
                // dopo i due punti o la virgola comincia l'argomento
                if contate > 0, dopo[i..<w.lowerBound].contains(where: { ":,".contains($0) }) { break }
                if let e = trova([ScriptParser.fold(String(dopo[w]))]) {
                    trovato = trovato ?? e; fine = w.upperBound
                    if trovato != e { break }
                } else if trovato != nil { break }
                i = w.upperBound; contate += 1
            }
        }
        guard let e = trovato else { return .nonTrovato(dopo) }
        // "del buco nel finestrino dell'aereo": quello che resta del nome non e' l'argomento
        var resto = String(dopo[fine...])
        while let m = r(#"^\s+(?:del|nel|di|in)[a-z]*'?\s*(?:"# + (e.nomi + ["aereo", "acqua"]).joined(separator: "|") + #")\b"#, resto) { resto = String(resto[m.upperBound...]) }
        for x in [resto, testa] { if let tema = Self.tema(x) { return .fallo(esempio: e.id, tema: tema) } }
        return .manca(esempio: e.id, titolo: e.titolo)
    }
    private func trova(_ parole: [String]) -> EsempioVideo? { tutti.first { e in parole.contains { w in e.nomi.contains { $0 == w } } } }
    /// "ma sui vulcani" -> "vulcani"; "su perche' il mare e' salato" -> "perche' il mare e' salato".
    private static func tema(_ x: String) -> String? {
        var t = x.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.-\n"))
        for m in [#"^(?:un[oa']?|due)?\s*(?:altr[oa] )?(?:video|short|esempio)?\s*(?:breve|corto|nuovo)?\s*(?=su|che|$|:)"#, #"^(?:pero'?|però|ma|e)\s+"#, #"^(?:che (?:parl[ai]|spiegh?i|spiega|raccont[ai])(?: di)?|parla di|sull'|su(?:l|llo|lla|i|gli|lle)?\b)\s*"#, #"^:?\s*"#] {
            if let r = t.range(of: m, options: [.regularExpression, .caseInsensitive]) { t.removeSubrange(r) }
        }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.\n\"«»"))
        guard t.count >= 3, t.count <= 200, !["uno", "una", "un video", "uno short", "per favore", "grazie"].contains(t.lowercased()) else { return nil }
        return t
    }
}
