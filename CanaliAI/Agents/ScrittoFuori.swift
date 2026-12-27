import Foundation

/// Il copione scritto da un'altra AI col tuo account (Claude o un'altra): l'app prepara la domanda, la invii tu, la risposta torna qui.
/// L'app non entra nel sito, non scrive e non preme niente li'. La risposta e' un testo da leggere, mai un comando.
enum ScrittoFuori {
    static let pagina = URL(string: "https://claude.ai/new")!

    static func domanda(_ argomento: String, canale: String, lingua: String, gancio: Int, frase: Int) -> String {
        """
        Scrivi il testo parlato di uno Short di YouTube che spiega: \(argomento.trimmingCharacters(in: .whitespacesAndNewlines))
        Canale: \(canale). Lingua: \(lingua).
        - Fra 75 e 100 parole in tutto, frasi brevi e complete.
        - La prima frase incuriosisce e ha al massimo \(gancio) parole; ogni altra frase al massimo \(frase).
        - Rispondi subito alla domanda, poi spiega le cause in ordine, un passo per frase. Nomina cose che si possono vedere.
        - Solo fatti sicuri: controllali e, se di uno non sei certo, non metterlo.
        - Niente emoji, elenchi, grassetti o indicazioni di regia.
        Rispondi esattamente cosi':
        Titolo: (il titolo)
        (il testo da leggere)
        FONTI:
        (un link per riga)
        """
    }

    struct Risposta: Equatable { var testo: String; var fonti: [String] }

    /// Dalla risposta copiata: titolo e testo da una parte, link dall'altra. nil = non c'e' un testo.
    static func leggi(_ r: String) -> Risposta? {
        var righe = r.replacingOccurrences(of: "**", with: "").components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        // quello che viene prima del titolo ("Ecco il testo:") non si legge
        if let i = righe.firstIndex(where: { $0.range(of: #"^#*\s*titolo\s*:"#, options: [.regularExpression, .caseInsensitive]) != nil }) {
            righe.removeFirst(i)
            righe[0] = righe[0].replacingOccurrences(of: #"^#+\s*"#, with: "", options: .regularExpression)
        }
        var coda: [String] = []
        if let i = righe.firstIndex(where: { $0.range(of: #"^#*\s*font[ei]\s*:"#, options: [.regularExpression, .caseInsensitive]) != nil }) {
            coda = Array(righe[i...]); righe = Array(righe[..<i])
        }
        let testo = righe.filter { !$0.isEmpty && $0 != "---" && !$0.hasPrefix("```") }.joined(separator: "\n")
        let fonti = coda.flatMap { riga -> [String] in
            var out: [String] = [], da = riga.startIndex
            while let m = riga.range(of: #"https?://[^\s)\]>"]+"#, options: .regularExpression, range: da..<riga.endIndex) { out.append(String(riga[m]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))); da = m.upperBound }
            return out
        }
        guard testo.split(whereSeparator: \.isWhitespace).count >= 20 else { return nil }
        return Risposta(testo: testo, fonti: fonti)
    }
}
