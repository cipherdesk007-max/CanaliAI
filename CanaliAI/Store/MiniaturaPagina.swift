import Foundation

/// Quando si puo' fare la miniatura di una pagina, e per quanto si tiene. Nel dubbio non si fa.
enum MiniaturaPagina {
    static let perScheda = 8, schede = 12
    static let tetto: Int64 = 4_000_000
    /// Larghezza in punti: sullo schermo del 15 Pro Max sono 330 pixel, circa 15-25 KB.
    static let larghezza = 110.0

    /// Quello che dice la pagina di se' (browser-agent.js, `stato`).
    struct Pagina { var riservata: Bool; var lettore: Bool; var scritto: Bool }

    /// Accesso, posta, messaggi, banca, pagamenti, documenti personali, YouTube: mai.
    static func permessa(_ u: URL?) -> Bool {
        guard let u, !NavPolicy.blocked(u), !NavPolicy.isLocal(u), !NavPolicy.isYouTube(u), !PausaAI.riservata(u) else { return false }
        let h = (u.host ?? "").lowercased(), tutto = h + u.path.lowercased()
        if h.contains("youtube") || h.contains("ytimg") || h.contains("googlevideo") { return false }
        if NavPolicy.matches(h, #"(^|[.-])(mail|webmail|posta|gmail|outlook|hotmail|messag\w*|messenger|chat|whatsapp|telegram|bank|banca|banking|wallet|paypal|stripe|klarna|satispay|nexi|poste|drive|docs|calendar|contacts|photos|icloud|health|salute|fascicolo\w*|inps|spid|cie)([.-]|$)"#) { return false }
        return !NavPolicy.matches(tutto, #"(^|[/._-])(inbox|webmail|carrello|cart|basket|ordini|orders|conto|account|profilo-utente|fattur\w*|invoice\w*|iban|carta-di-credito)([/._-]|$)"#)
    }
    /// L'indirizzo deve essere buono prima e dopo lo scatto (la pagina puo' cambiare in mezzo), e la pagina deve rispondere.
    static func si(prima: URL?, dopo: URL?, _ p: Pagina?) -> Bool {
        guard let p, !p.riservata, !p.lettore, !p.scritto, let a = prima, let b = dopo else { return false }
        return a == b && permessa(a)
    }

    /// Una per pagina guardata: mai due uguali di fila, mai troppe, mai a telefono caldo.
    struct Giro {
        private(set) var fatte = 0
        private var ultima = ""
        private var quando = -1000.0
        mutating func tocca(_ u: URL, scorsa: Int, ora: Double, calore: Calore) -> Bool {
            let chi = u.absoluteString + "#\(scorsa / 400)"
            guard calore < .caldo, fatte < MiniaturaPagina.perScheda, chi != ultima, ora - quando >= 1.5 else { return false }
            fatte += 1; ultima = chi; quando = ora
            return true
        }
    }

    /// Toglie quelle delle schede vecchie: restano le ultime `schede`, e mai oltre `tetto` byte. I nomi cominciano col numero della scheda.
    @discardableResult static func pulisci(_ dir: URL, vive: [UUID], fm: FileManager = .default) -> Int {
        let tieni = Array(vive.suffix(schede)).map(\.uuidString)
        var tolte = 0, somma: Int64 = 0
        let file = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".jpg") }.map { n -> (String, Int, Int64) in
            (n, tieni.firstIndex { n.hasPrefix($0) } ?? -1, ((try? fm.attributesOfItem(atPath: dir.appendingPathComponent(n).path))?[.size] as? NSNumber)?.int64Value ?? 0)
        }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 > $1.0 }     // dalle schede piu' nuove
        for (n, posto, byte) in file {
            somma += byte
            if posto < 0 || somma > tetto { if (try? fm.removeItem(at: dir.appendingPathComponent(n))) != nil { tolte += 1 } }
        }
        return tolte
    }
}
