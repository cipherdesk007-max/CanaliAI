import Foundation
@testable import App

/// Le schede su Swift: solo quando si parla di programmare per Apple, e si dice sempre che qui non si compila.
func schedeSwift() {
    for (s, t) in [("in swift cos'è un optional?", "Valori che possono mancare"), ("Perché la mia vista SwiftUI non si aggiorna?", "Stato in SwiftUI"), ("come salvo i dati con SwiftData?", "Salvare i dati"), ("scrivimi il codice swift per leggere un json da internet", "Leggere da internet"),
                   ("come si usa NavigationStack con una lista?", "Elenchi e pagine"), ("async await in swift: a cosa serve MainActor?", "async/await"), ("differenza fra struct e class in Swift", "struct o class"), ("la mia app iOS va in crash: codice con index out of range", "L'app si chiude"),
                   ("come pubblico un'app fatta con Xcode su TestFlight?", "Provare e pubblicare")] {
        prova("swift: \(s)", SchedeSwift.riguarda(s) && SchedeSwift.scegli(s).first?.titolo.hasPrefix(t) == true, SchedeSwift.scegli(s).map(\.titolo))
    }
    for s in ["le canzoni di Taylor Swift", "che cos'è il codice SWIFT della banca?", "bonifico swift: quanto ci mette?", "fai uno short su Swift", "come sta il mio iPhone?", "fai uno short sulla storia di Apple", "la mia Suzuki Swift va usata con cautela?", "come programmo i video della settimana?", "perché il cielo è blu?"] {
        prova("non e' Swift: \(s)", !SchedeSwift.riguarda(s) && SchedeSwift.blocco(s).isEmpty && SchedeSwift.coda(s, risposta: "ok").isEmpty)
    }
    let d = "scrivi il codice swift per un optional", c = SchedeSwift.coda(d, risposta: "```swift\nlet a: Int? = nil\n```")
    prova("swift: dice sempre che non puo' compilare, con i link ufficiali", c.contains(SchedeSwift.avviso) && c.contains("https://developer.apple.com/documentation/swift/optional") && !SchedeSwift.coda(d, risposta: "Non posso compilare Swift qui.").contains(SchedeSwift.avviso))
    prova("swift: il blocco e' corto", SchedeSwift.tutte.allSatisfy { $0.testo.count < 700 } && SchedeSwift.blocco(d).count < 1900 && Set(SchedeSwift.tutte.map(\.pagina)).count == SchedeSwift.tutte.count, SchedeSwift.blocco(d).count)
}
