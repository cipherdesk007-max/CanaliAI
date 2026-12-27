import Foundation

/// Quando le fonti non rispondono, l'app chiede un link o un testo: qui si riconosce la risposta.
enum FonteMandata {
    /// L'indirizzo di un testo senza pagina: non finisce mai fra le fonti della descrizione.
    static let incollato = "incollato:testo"
    /// Il messaggio che arriva dopo l'avviso e' la fonte chiesta: un link con poche parole intorno, o un testo lungo di piu' frasi. Il resto e' un messaggio come gli altri.
    static func riconosci(_ messaggio: String, link: Int) -> Bool {
        if link > 0 { return messaggio.split(whereSeparator: \.isWhitespace).filter { !$0.contains("/") && !$0.contains("www.") }.count <= 8 }
        return messaggio.count >= 300 && messaggio.last != "?" && ScriptParser.splitSentences(messaggio).count >= 3
    }
}
