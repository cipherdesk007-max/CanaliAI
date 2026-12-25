import Foundation

/// Righe del registro: niente indirizzi firmati (lunghi e privati) e niente oggetti d'errore interi.
enum Diario {
    /// Ogni indirizzo web perde parametri e percorso lungo: resta solo il sito.
    static func breve(_ line: String) -> String {
        guard line.contains("?") || line.count > 600 else { return line }
        let s = line.replacingOccurrences(of: #"(https?://[^/\s"<>]+)/[^\s"<>]*\?[^\s"<>]*"#, with: "$1/…", options: .regularExpression)
        return s.count > 2000 ? s.prefix(2000) + "…" : s
    }

    /// Un errore in una frase.
    static func errore(_ e: Error) -> String {
        if let u = e as? URLError {
            switch u.code {
            case .networkConnectionLost: return "la connessione si e' interrotta"
            case .notConnectedToInternet: return "niente internet"
            case .timedOut: return "la rete non risponde"
            case .cancelled: return "fermato"
            default: return "problema di rete (codice \(u.errorCode))"
            }
        }
        return breve(e.localizedDescription)
    }
}
