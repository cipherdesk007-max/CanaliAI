import Foundation

/// Quello che si manda a YouTube DOPO il video: titolo e descrizione nelle altre lingue, sottotitoli, copertina.
/// Solo API ufficiali. Controllato sul documento ufficiale "youtube v3" (dicembre 2026): videos.update 50 unita', captions.insert 400,
/// thumbnails.set 50. Per le tracce audio in altre lingue un comando non c'e': si caricano a mano da YouTube Studio.
enum YouTubeExtra {
    /// Permesso in piu' per i sottotitoli: Google lo chiede solo a chi accende la funzione.
    static let permessoSottotitoli = "https://www.googleapis.com/auth/youtube.force-ssl"
    nonisolated(unsafe) static var base = "https://www.googleapis.com"   // le prove usano un server finto

    enum Esito: Equatable { case fatto, riprova, quota, permesso, rifiutato(String) }

    /// Cosa fare dopo un errore: riprovare piu' tardi, aspettare domani, o lasciar perdere spiegando il motivo.
    static func esito(_ e: Error) -> Esito {
        guard case YouTubeAPI.APIError.http(let c, let b) = e else { return .riprova }   // rete assente, accesso da rinnovare
        if b.contains("quotaExceeded") || b.contains("dailyLimitExceeded") { return .quota }
        if c == 409 { return .fatto }                                                     // c'e' gia'
        if b.contains("insufficientPermissions") || b.contains("SCOPE_INSUFFICIENT") || b.contains("ACCESS_TOKEN_SCOPE") { return .permesso }
        if c == 0 || c == 401 || c == 408 || c == 429 || c >= 500 || b.contains("rateLimitExceeded") || b.contains("uploadRateLimitExceeded") { return .riprova }
        return .rifiutato(e.localizedDescription)
    }

    private static func json(_ metodo: String, _ percorso: String, token: String, corpo: Data? = nil, tipo: String = "application/json; charset=UTF-8") async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: base + percorso)!, timeoutInterval: 60)
        r.httpMethod = metodo
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let corpo { r.setValue(tipo, forHTTPHeaderField: "Content-Type"); r.httpBody = corpo }
        let (d, resp) = try await URLSession.shared.data(for: r)
        Quota.segna(resp)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw YouTubeAPI.APIError.http(code, String(data: d, encoding: .utf8) ?? "") }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }

    /// "processing", "succeeded", "failed", "terminated". La copertina degli Short si mette solo a elaborazione finita,
    /// altrimenti YouTube puo' ignorarla (guida di thumbnails.set).
    /// "public", "unlisted", "private", e quando esce se e' programmato.
    static func visibilita(_ id: String, token: String) async throws -> (visibilita: String, esce: Date?) {
        let j = try await json("GET", "/youtube/v3/videos?part=status&id=\(id)", token: token)
        guard let s = (j["items"] as? [[String: Any]])?.first?["status"] as? [String: Any], let v = s["privacyStatus"] as? String else { throw YouTubeAPI.APIError.http(404, "video non trovato su YouTube") }
        let f = ISO8601DateFormatter(), g = ISO8601DateFormatter()
        g.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return (v, (s["publishAt"] as? String).flatMap { f.date(from: $0) ?? g.date(from: $0) })
    }
    static func elaborazione(_ id: String, token: String) async throws -> String {
        let j = try await json("GET", "/youtube/v3/videos?part=processingDetails&id=\(id)", token: token)
        guard let v = (j["items"] as? [[String: Any]])?.first else { throw YouTubeAPI.APIError.http(404, "video non trovato su YouTube") }
        return (v["processingDetails"] as? [String: Any])?["processingStatus"] as? String ?? "processing"
    }

    /// videos.update sostituisce tutte le traduzioni: prima si leggono quelle che ci sono (anche scritte a mano) e si tengono.
    static func lingue(_ id: String, _ nuove: [String: (titolo: String, descrizione: String)], lingua: String, token: String) async throws {
        let j = try await json("GET", "/youtube/v3/videos?part=snippet,localizations&id=\(id)", token: token)
        guard let v = (j["items"] as? [[String: Any]])?.first else { throw YouTubeAPI.APIError.http(404, "video non trovato su YouTube") }
        let (parti, corpo) = corpoLingue(v, id: id, nuove, lingua: lingua)
        _ = try await json("PUT", "/youtube/v3/videos?part=\(parti)", token: token, corpo: try JSONSerialization.data(withJSONObject: corpo))
    }
    static func corpoLingue(_ video: [String: Any], id: String, _ nuove: [String: (titolo: String, descrizione: String)], lingua: String) -> (parti: String, corpo: [String: Any]) {
        var loc = video["localizations"] as? [String: Any] ?? [:]
        for (l, t) in nuove { loc[l] = ["title": t.titolo, "description": t.descrizione] }
        let sn = video["snippet"] as? [String: Any] ?? [:]
        if let d = sn["defaultLanguage"] as? String, !d.isEmpty { return ("localizations", ["id": id, "localizations": loc]) }
        // senza lingua di partenza YouTube rifiuta le traduzioni: va riscritto tutto lo snippet, altrimenti descrizione e tag si perdono
        var s: [String: Any] = ["defaultLanguage": lingua]
        for k in ["title", "description", "tags", "categoryId", "defaultAudioLanguage"] { if let x = sn[k] { s[k] = x } }
        return ("snippet,localizations", ["id": id, "snippet": s, "localizations": loc])
    }

    /// captions.insert: un file .srt per lingua.
    static func sottotitoli(_ id: String, srt: String, lingua: String, nome: String, token: String) async throws {
        let confine = "canaliai-" + UUID().uuidString
        _ = try await json("POST", "/upload/youtube/v3/captions?uploadType=multipart&part=snippet", token: token,
                           corpo: try corpoSottotitoli(id, srt: srt, lingua: lingua, nome: nome, confine: confine), tipo: "multipart/related; boundary=\(confine)")
    }
    static func corpoSottotitoli(_ id: String, srt: String, lingua: String, nome: String, confine: String) throws -> Data {
        let meta = try JSONSerialization.data(withJSONObject: ["snippet": ["videoId": id, "language": lingua, "name": nome]])
        var d = Data("--\(confine)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8)
        d.append(meta)
        d.append(Data("\r\n--\(confine)\r\nContent-Type: application/octet-stream\r\n\r\n\(srt)\r\n--\(confine)--\r\n".utf8))
        return d
    }

    /// Cosa resta da fare subito dopo il caricamento, nell'ordine giusto. Gli Short aspettano l'elaborazione solo per la copertina.
    static func daFare(_ p: VideoProject, _ c: Channel) -> [String] {
        let buone = Traduttore.buone(p, c)
        var out: [String] = buone.isEmpty ? [] : ["lingue"]
        if c.sottotitoliSuYouTube == true { out += ([String(c.language.prefix(2)).lowercased()] + buone.map(\.lingua)).map { "sottotitoli:" + $0 } }
        return out + (p.thumbnailFile == nil ? [] : ["copertina"])
    }
}
