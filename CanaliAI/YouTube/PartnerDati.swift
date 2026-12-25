import Foundation

/// Legge da YouTube i numeri per la pagina "Monetizza". Solo letture, solo API ufficiali, solo il canale dell'utente.
enum PartnerDati {
    static let permesso = "https://www.googleapis.com/auth/yt-analytics.readonly"

    enum Problema: LocalizedError, Equatable {
        case permesso, spenta, altro(Int)
        var errorDescription: String? {
            switch self {
            case .permesso: "Per le ore guardate serve un permesso in piu': tocca \"Leggi anche le ore\"."
            case .spenta: "Nel tuo progetto Google Cloud va accesa \"YouTube Analytics API\": tocca il link qui sotto, premi Abilita e riprova tra qualche minuto."
            case .altro(let c): "YouTube Analytics ha risposto \(c): riprova piu' tardi. Il conto esatto e' in YouTube Studio, alla voce Guadagna."
            }
        }
        static func da(_ codice: Int, _ corpo: Data) -> Problema {
            let t = String(decoding: corpo, as: UTF8.self)
            if t.contains("accessNotConfigured") || t.contains("SERVICE_DISABLED") { return .spenta }
            return codice == 401 || t.contains("insufficientPermissions") || t.contains("SCOPE_INSUFFICIENT") ? .permesso : .altro(codice)
        }
    }

    // MARK: lettura delle risposte (si prova su Linux)

    static func canale(_ d: Data) -> (iscritti: Int?, video: Int?, viste: Int?, caricati: String)? {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let i = (o["items"] as? [[String: Any]])?.first else { return nil }
        let s = i["statistics"] as? [String: Any] ?? [:]
        func n(_ k: String) -> Int? { (s[k] as? String).flatMap { Int($0) } ?? (s[k] as? Int) }
        let lista = ((i["contentDetails"] as? [String: Any])?["relatedPlaylists"] as? [String: Any])?["uploads"] as? String
        return (n("subscriberCount"), n("videoCount"), n("viewCount"), lista ?? "")
    }

    /// Quanti video pubblici sono usciti dopo `da`.
    static func pubblici(_ d: Data, da: Date) -> Int? {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let v = o["items"] as? [[String: Any]] else { return nil }
        let f = ISO8601DateFormatter()
        return v.filter { i in
            guard (i["status"] as? [String: Any])?["privacyStatus"] as? String == "public",
                  let q = (i["contentDetails"] as? [String: Any])?["videoPublishedAt"] as? String, let t = f.date(from: q) else { return false }
            return t >= da
        }.count
    }

    /// Somma di una colonna divisa tra Shorts e resto. nil = la risposta non ha quelle colonne.
    static func somma(_ d: Data, colonna: String) -> (short: Double, resto: Double)? {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let teste = o["columnHeaders"] as? [[String: Any]] else { return nil }
        let nomi = teste.map { $0["name"] as? String ?? "" }
        guard let t = nomi.firstIndex(of: "creatorContentType"), let c = nomi.firstIndex(of: colonna) else { return nil }
        var short = 0.0, resto = 0.0
        for r in o["rows"] as? [[Any]] ?? [] where r.count > max(t, c) {
            let v = (r[c] as? NSNumber)?.doubleValue ?? 0, tipo = "\(r[t])".lowercased()
            if tipo.hasPrefix("short") { short += v } else if !tipo.contains("story") { resto += v }
        }
        return (short, resto)
    }

    static func indirizzo(metrica: String, giorni: Int, adesso: Date = Date()) -> URL {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "America/Los_Angeles"); f.dateFormat = "yyyy-MM-dd"
        var c = URLComponents(string: "https://youtubeanalytics.googleapis.com/v2/reports")!
        c.queryItems = [.init(name: "ids", value: "channel==MINE"), .init(name: "startDate", value: f.string(from: adesso.addingTimeInterval(-Double(giorni) * 86_400))),
                        .init(name: "endDate", value: f.string(from: adesso)), .init(name: "metrics", value: metrica), .init(name: "dimensions", value: "creatorContentType")]
        return c.url!
    }

    // MARK: rete

    private static func leggi(_ u: URL, _ token: String) async throws -> (Int, Data) {
        var q = URLRequest(url: u, timeoutInterval: 30)
        q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (d, r) = try await URLSession.shared.data(for: q)
        Quota.segna(r)
        return ((r as? HTTPURLResponse)?.statusCode ?? 0, d)
    }

    /// 2 unita' di quota. Le ore solo se il permesso c'e' (`conOre`).
    static func scarica(token: String, conOre: Bool, adesso: Date = Date()) async throws -> Partner.Dati {
        let base = "https://www.googleapis.com/youtube/v3/"
        let (c, d) = try await leggi(URL(string: base + "channels?part=statistics,contentDetails&mine=true")!, token)
        guard c == 200, let k = canale(d) else { throw YouTubeAPI.APIError.http(c, String(decoding: d, as: UTF8.self)) }
        var r = Partner.Dati(quando: adesso, iscritti: k.iscritti, video: k.video, viste: k.viste)
        if !k.caricati.isEmpty, let u = URL(string: base + "playlistItems?part=contentDetails,status&maxResults=50&playlistId=\(k.caricati)"),
           let (c2, d2) = try? await leggi(u, token), c2 == 200 { r.recenti = pubblici(d2, da: adesso.addingTimeInterval(-90 * 86_400)) }
        guard conOre else { return r }
        do {
            let (c3, d3) = try await leggi(indirizzo(metrica: "estimatedMinutesWatched", giorni: 365, adesso: adesso), token)
            guard c3 == 200 else { throw Problema.da(c3, d3) }
            r.ore = somma(d3, colonna: "estimatedMinutesWatched").map { $0.resto / 60 }
            // "engagedViews" = le visualizzazioni volute, quelle che valgono per il programma
            let (c4, d4) = try await leggi(indirizzo(metrica: "engagedViews", giorni: 90, adesso: adesso), token)
            guard c4 == 200 else { throw Problema.da(c4, d4) }
            r.short = somma(d4, colonna: "engagedViews").map { Int($0.short) }
        } catch { r.perche = error.localizedDescription }
        return r
    }
}
