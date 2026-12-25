import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Quanta quota di YouTube ha usato l'app oggi. Dal calcolatore ufficiale (developers.google.com/youtube/data/determine_quota_cost)
/// e dal documento "youtube v3" rev. 20261204: 10.000 unita' al giorno per quasi tutto (leggere 1, scrivere 50, sottotitoli 400);
/// caricamenti e ricerche hanno un conto a parte, 100 al giorno ciascuno. Il giorno finisce a mezzanotte del Pacifico (di solito le 9 in Italia).
/// Vale per tutto il progetto Google, quindi per tutti i canali insieme. Questo e' il conto dell'app: quello vero e' nella console di Google.
enum Quota {
    static let massimo = 10_000, caricamenti = 100, ricerche = 100
    struct Giorno: Codable, Equatable { var giorno: String; var unita = 0; var video = 0; var cerca = 0 }
    enum Costo: Equatable { case unita(Int), video, cerca, niente }

    /// Il costo si capisce dall'indirizzo: chi legge ha sempre un filtro (id, mine, ...), chi scrive ha solo `part`.
    static func costo(_ u: URL) -> Costo {
        guard let c = URLComponents(url: u, resolvingAgainstBaseURL: false), let r = c.path.range(of: "/youtube/v3/") else { return .niente }
        let cosa = String(c.path[r.upperBound...]), chiavi = Set((c.queryItems ?? []).map(\.name))
        if c.path.hasPrefix("/upload/") || c.path.hasPrefix("/resumable/") {
            if chiavi.contains("upload_id") { return .niente }                 // un pezzo dello stesso caricamento
            return cosa == "videos" ? .video : .unita(cosa == "captions" ? 400 : 50)
        }
        if cosa == "search" { return .cerca }
        let filtri: Set = ["id", "mine", "playlistId", "channelId", "videoId", "allThreadsRelatedToChannelId", "parentId", "chart", "forHandle", "regionCode"]
        return .unita(chiavi.isDisjoint(with: filtri) ? 50 : 1)
    }

    static func chiave(_ d: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        let x = cal.dateComponents([.year, .month, .day], from: d)
        return "\(x.year!)-\(x.month!)-\(x.day!)"
    }
    static func somma(_ g: Giorno, _ c: Costo, adesso: Date = Date()) -> Giorno {
        var g = g.giorno == chiave(adesso) ? g : Giorno(giorno: chiave(adesso))
        switch c { case .unita(let n): g.unita += n; case .video: g.video += 1; case .cerca: g.cerca += 1; case .niente: break }
        return g
    }

    private static let fila = NSLock()
    static var oggi: Giorno {
        let g = UserDefaults.standard.data(forKey: "quotaYouTube").flatMap { try? JSONDecoder().decode(Giorno.self, from: $0) }
        return g?.giorno == chiave() ? g! : Giorno(giorno: chiave())
    }
    /// Da chiamare a ogni risposta di YouTube: contano anche quelle andate male.
    static func segna(_ r: URLResponse) {
        guard let u = r.url else { return }
        let c = costo(u)
        guard c != .niente else { return }
        fila.lock(); defer { fila.unlock() }
        UserDefaults.standard.set(try? JSONEncoder().encode(somma(oggi, c)), forKey: "quotaYouTube")
    }
    static func basta(_ unita: Int) -> Bool { oggi.unita + unita <= massimo }

    static var spiega: String {
        let g = oggi
        return "Oggi l'app ha usato \(g.unita) unita' su \(massimo.formatted()), \(g.video) caricamenti su \(caricamenti) e \(g.cerca) ricerche su \(ricerche). "
            + "Leggere costa 1, cambiare un testo, una playlist o rispondere a un commento 50. Vale per tutti i canali insieme e si azzera di solito alle 9 di mattina. "
            + "E' il conto dell'app: se il tuo progetto Google ha limiti diversi, li vedi nella console di Google."
    }
}
