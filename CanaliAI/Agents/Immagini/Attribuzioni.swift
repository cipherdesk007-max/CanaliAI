import Foundation

/// Le attribuzioni che finiscono davvero nella descrizione di YouTube.
enum Attribuzioni {
    static let titolo = "Immagini (ritagliate, colorate e animate):"
    /// Spazio massimo per l'elenco: la descrizione di YouTube si ferma a 5.000 byte.
    static let massimo = 2600
    private static let limiteYouTube = 5000, coda = 160   // la coda e' la nota sulla voce sintetica

    /// Niente a capo, link nascosti o parentesi angolari (YouTube le rifiuta).
    static func pulito(_ s: String, _ n: Int) -> String {
        var t = s.replacingOccurrences(of: "<[^>]{0,300}>", with: "", options: .regularExpression)
        for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"), ("&nbsp;", " "), ("&lt;", ""), ("&gt;", "")] { t = t.replacingOccurrences(of: a, with: b) }
        t = t.replacingOccurrences(of: "[<>\\p{Cc}\\p{Cf}]", with: " ", options: .regularExpression).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count <= n ? t : t.prefix(n - 1).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func riga(_ c: CreditoImmagine) -> String {
        // senza obbligo si ringrazia in breve; con CC BY servono titolo, autore, licenza e pagina
        guard c.licenza.obbligo else { return "• \(c.autore.isEmpty || c.autore == c.archivio ? c.archivio : "\(pulito(c.autore, 40)), \(c.archivio)") (\(c.licenza.nome)): \(c.pagina)" }
        return "• \"\(pulito(c.titolo, 60))\" di \(pulito(c.autore, 60)), \(c.licenza.nome): \(c.pagina)"
    }

    static func blocco(_ crediti: [CreditoImmagine]) -> String {
        var visti = Set<String>()
        let c = crediti.filter { visti.insert($0.id).inserted }
        guard !c.isEmpty else { return "" }
        let licenze = Set(c.compactMap(\.licenza.indirizzo)).sorted()
        return ([titolo] + c.map(riga) + (licenze.isEmpty ? [] : ["Licenze: " + licenze.joined(separator: " ")])).joined(separator: "\n")
    }
    static func ciStanno(_ crediti: [CreditoImmagine]) -> Bool { blocco(crediti).utf8.count <= massimo }

    /// La descrizione senza l'elenco (per riscriverlo o per far vedere all'AI solo il testo).
    static func togli(_ testo: String) -> String {
        guard testo.contains(titolo) else { return testo }
        var fuori: [Substring] = [], dentro = false
        for r in testo.split(separator: "\n", omittingEmptySubsequences: false) {
            if r == titolo { dentro = true; while fuori.last?.isEmpty == true { fuori.removeLast() }; continue }
            if dentro, r.hasPrefix("• ") || r.hasPrefix("Licenze: ") { continue }
            dentro = false
            fuori.append(r)
        }
        return fuori.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Descrizione con l'elenco, sempre una volta sola. Se non ci sta tutto si accorcia il testo, mai le attribuzioni.
    static func unisci(_ testo: String, _ crediti: [CreditoImmagine]) -> String {
        let b = blocco(crediti)
        var t = togli(testo)
        guard !b.isEmpty else { return t }
        let posto = limiteYouTube - coda - b.utf8.count - 2
        while t.utf8.count > posto, !t.isEmpty { t.removeLast() }
        return t.isEmpty ? b : t.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + b
    }
}
