import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Le statistiche dei video dall'API ufficiale YouTube Analytics (solo lettura, permesso yt-analytics.readonly gia' previsto in Monetizza).
enum NumeriYouTube {
    nonisolated(unsafe) static var base = "https://youtubeanalytics.googleapis.com"   // le prove usano un server finto

    /// Righe per nome di colonna. nil = non e' una risposta di Analytics.
    static func righe(_ d: Data) -> [[String: Any]]? {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let h = o["columnHeaders"] as? [[String: Any]] else { return nil }
        let nomi = h.map { $0["name"] as? String ?? "" }
        return (o["rows"] as? [[Any]] ?? []).filter { $0.count == nomi.count }.map { Dictionary(zip(nomi, $0), uniquingKeysWith: { a, _ in a }) }
    }
    static func numero(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }

    static func video(_ d: Data) -> [String: NumeriVideo] {
        var out: [String: NumeriVideo] = [:]
        for r in righe(d) ?? [] {
            guard let id = r["video"] as? String else { continue }
            var n = NumeriVideo()
            n.viste = numero(r["views"]).map { Int($0) }
            n.percento = numero(r["averageViewPercentage"])
            n.secondi = numero(r["averageViewDuration"])
            n.iscritti = numero(r["subscribersGained"]).map { Int($0) }
            out[id] = n
        }
        return out
    }
    /// Il tratto (5% del video) in cui se ne vanno di piu'. Gli ultimi secondi non contano: li' finisce il video.
    static func calo(_ d: Data) -> (dove: Double, quanto: Double)? {
        var p: [(Double, Double)] = []
        for r in righe(d) ?? [] { if let t = numero(r["elapsedVideoTimeRatio"]), let v = numero(r["audienceWatchRatio"]) { p.append((t, v)) } }
        p.sort { $0.0 < $1.0 }
        guard p.count >= 20 else { return nil }
        let passo = max(1, p.count / 20)
        var meglio: (dove: Double, quanto: Double)?
        for i in 0..<(p.count - passo) where p[i + passo].0 <= 0.95 {
            let q = p[i].1 - p[i + passo].1
            if q > (meglio?.quanto ?? 0) { meglio = (dove: p[i].0, quanto: q) }
        }
        return meglio
    }
    static func cercate(_ d: Data) -> [String] { (righe(d) ?? []).compactMap { $0["insightTrafficSourceDetail"] as? String }.filter { $0.count >= 3 } }

    static func indirizzo(_ q: [String: String], da: Date, adesso: Date = Date()) -> URL {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "America/Los_Angeles"); f.dateFormat = "yyyy-MM-dd"
        var c = URLComponents(string: base + "/v2/reports")!
        var tutto = q
        tutto["ids"] = "channel==MINE"; tutto["startDate"] = f.string(from: da); tutto["endDate"] = f.string(from: adesso)
        c.queryItems = tutto.keys.sorted().map { URLQueryItem(name: $0, value: tutto[$0]) }
        return c.url!
    }
    private static func leggi(_ u: URL, _ token: String) async throws -> Data {
        var q = URLRequest(url: u, timeoutInterval: 30)
        q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (d, r) = try await URLSession.shared.data(for: q)
        let c = (r as? HTTPURLResponse)?.statusCode ?? 0
        guard c == 200 else { throw PartnerDati.Problema.da(c, d) }
        return d
    }
    static func video(_ ids: [String], da: Date, token: String) async throws -> [String: NumeriVideo] {
        video(try await leggi(indirizzo(["metrics": "views,averageViewPercentage,averageViewDuration,subscribersGained", "dimensions": "video", "filters": "video==" + ids.joined(separator: ","), "maxResults": "200", "sort": "-views"], da: da), token))
    }
    static func calo(_ id: String, da: Date, token: String) async throws -> (dove: Double, quanto: Double)? {
        calo(try await leggi(indirizzo(["metrics": "audienceWatchRatio", "dimensions": "elapsedVideoTimeRatio", "filters": "video==" + id], da: da), token))
    }
    static func cercate(da: Date, token: String) async throws -> [String] {
        cercate(try await leggi(indirizzo(["metrics": "views", "dimensions": "insightTrafficSourceDetail", "filters": "insightTrafficSourceType==YT_SEARCH", "maxResults": "25", "sort": "-views"], da: da), token))
    }
}
