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
        Dictionary((righe(d) ?? []).compactMap { r in
            guard let id = r["video"] as? String else { return nil }
            return (id, NumeriVideo(viste: numero(r["views"]).map { Int($0) }, percento: numero(r["averageViewPercentage"]), secondi: numero(r["averageViewDuration"]), iscritti: numero(r["subscribersGained"]).map { Int($0) }))
        }, uniquingKeysWith: { a, _ in a })
    }
    /// Il tratto (5% del video) in cui se ne vanno di piu'. Gli ultimi secondi non contano: li' finisce il video.
    static func calo(_ d: Data) -> (dove: Double, quanto: Double)? {
        let p = (righe(d) ?? []).compactMap { r in numero(r["elapsedVideoTimeRatio"]).flatMap { t in numero(r["audienceWatchRatio"]).map { (t, $0) } } }.sorted { $0.0 < $1.0 }
        guard p.count >= 20 else { return nil }
        let passo = max(1, p.count / 20)
        return (0..<(p.count - passo)).filter { p[$0 + passo].0 <= 0.95 }.map { (p[$0].0, p[$0].1 - p[$0 + passo].1) }.max { $0.1 < $1.1 }.flatMap { $0.1 > 0 ? (dove: $0.0, quanto: $0.1) : nil }
    }
    static func cercate(_ d: Data) -> [String] { (righe(d) ?? []).compactMap { $0["insightTrafficSourceDetail"] as? String }.filter { $0.count >= 3 } }

    static func indirizzo(_ q: [String: String], da: Date, adesso: Date = Date()) -> URL {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "America/Los_Angeles"); f.dateFormat = "yyyy-MM-dd"
        var c = URLComponents(string: base + "/v2/reports")!
        c.queryItems = (["ids": "channel==MINE", "startDate": f.string(from: da), "endDate": f.string(from: adesso)].merging(q) { _, b in b }).sorted { $0.key < $1.key }.map { .init(name: $0.key, value: $0.value) }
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
