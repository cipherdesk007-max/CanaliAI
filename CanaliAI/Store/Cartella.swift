import Foundation

/// Dove l'utente trova la cartella dell'app nell'app File: si scrive quello che si vede davvero li'.
enum Cartella {
    static let nomeApp = "YT Manager AI"
    static var inFile: String {
        leggi(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].path, app: Bundle.main.bundlePath)
    }
    /// Da sola la cartella ha il nome dell'app. Dentro LiveContainer sta fra quelle dei suoi programmi, con un nome fatto di lettere e numeri: il nostro e' nel percorso.
    static func leggi(_ documenti: String, app: String) -> String {
        guard documenti.contains("LiveContainer") || app.contains("LiveContainer") || documenti.contains("/Documents/Data/Application/") else { return "File > Sul mio iPhone > \(nomeApp)" }
        let pezzi = documenti.components(separatedBy: "/Data/Application/").last?.split(separator: "/") ?? []
        let nostra = documenti.contains("/Documents/Data/Application/") && pezzi.count == 2 ? String(pezzi[0]) : "la cartella di \(nomeApp)"
        return "File > Sul mio iPhone > LiveContainer > Data > Application > \(nostra) > Documents"
    }
}
