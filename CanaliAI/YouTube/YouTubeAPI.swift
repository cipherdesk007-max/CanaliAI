import Foundation

/// YouTube Data API v3: info del canale e caricamento "resumable".
/// Quota predefinita: 10.000 unita'/giorno per progetto Google Cloud; un caricamento costa ~1.600 unita'
/// (circa 6 video al giorno in totale su tutti i canali, finche' Google non aumenta la quota).
enum YouTubeAPI {
    struct ChannelInfo {
        let id: String
        let title: String
        let thumbnail: String
        let description: String
        let uploadsPlaylist: String
    }

    enum APIError: LocalizedError {
        case http(Int, String)
        var errorDescription: String? {
            switch self {
            case .http(let c, let b):
                if b.contains("quotaExceeded") { return "Quota giornaliera dell'API YouTube esaurita: riprova domani." }
                if b.contains("uploadLimitExceeded") { return "Limite di caricamenti del canale raggiunto." }
                return "YouTube ha risposto \(c): \(b.prefix(300))"
            }
        }
    }

    static func myChannel(token: String) async throws -> ChannelInfo {
        var req = URLRequest(url: URL(string: "https://www.googleapis.com/youtube/v3/channels?part=snippet,contentDetails&mine=true")!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        try check(resp, data)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let item = (json?["items"] as? [[String: Any]])?.first,
              let id = item["id"] as? String,
              let sn = item["snippet"] as? [String: Any]
        else { throw APIError.http(404, "Questo account non ha un canale YouTube: crealo prima su youtube.com.") }
        let thumb = ((sn["thumbnails"] as? [String: Any])?["default"] as? [String: Any])?["url"] as? String ?? ""
        let uploads = (((item["contentDetails"] as? [String: Any])?["relatedPlaylists"] as? [String: Any])?["uploads"] as? String) ?? ""
        return ChannelInfo(id: id, title: sn["title"] as? String ?? "Canale", thumbnail: thumb,
                           description: sn["description"] as? String ?? "", uploadsPlaylist: uploads)
    }

    /// Titoli degli ultimi video caricati (1 unita' di quota): li legge l'Analista per capire il canale.
    static func recentTitles(playlist: String, token: String) async -> [String] {
        guard !playlist.isEmpty,
              let url = URL(string: "https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&maxResults=25&playlistId=\(playlist)")
        else { return [] }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return [] }
        return items.compactMap { ($0["snippet"] as? [String: Any])?["title"] as? String }
    }

    /// Carica il video e restituisce l'ID YouTube.
    static func upload(file: URL, project: VideoProject, channel: Channel, token: String,
                       progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        var status: [String: Any] = [
            "selfDeclaredMadeForKids": false,
            // Dichiarazione obbligatoria per contenuti realistici alterati o sintetici (voce AI).
            "containsSyntheticMedia": true,
        ]
        if let publishAt = project.publishAt {
            status["privacyStatus"] = "private" // richiesto da YouTube per la pubblicazione programmata
            status["publishAt"] = ISO8601DateFormatter().string(from: publishAt)
        } else {
            status["privacyStatus"] = channel.privacy.rawValue
        }
        let meta: [String: Any] = [
            "snippet": [
                "title": project.youtubeTitle,
                "description": project.description,
                "tags": project.tags,
                "categoryId": "28",
                "defaultLanguage": String(channel.language.prefix(2)),
                "defaultAudioLanguage": String(channel.language.prefix(2)),
            ],
            "status": status,
        ]
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0
        var start = URLRequest(url: URL(string: "https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")!)
        start.httpMethod = "POST"
        start.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        start.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        start.setValue("video/mp4", forHTTPHeaderField: "X-Upload-Content-Type")
        start.setValue("\(size)", forHTTPHeaderField: "X-Upload-Content-Length")
        start.httpBody = try JSONSerialization.data(withJSONObject: meta)
        let (d0, r0) = try await URLSession.shared.data(for: start)
        try check(r0, d0)
        guard let location = (r0 as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"), let uploadURL = URL(string: location) else {
            throw APIError.http(0, "URL di caricamento mancante")
        }

        var put = URLRequest(url: uploadURL)
        put.httpMethod = "PUT"
        put.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        put.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
        let delegate = ProgressDelegate(progress)
        let (d1, r1) = try await URLSession.shared.upload(for: put, fromFile: file, delegate: delegate)
        try check(r1, d1)
        guard let id = (try JSONSerialization.jsonObject(with: d1) as? [String: Any])?["id"] as? String else {
            throw APIError.http(0, "ID video mancante")
        }
        return id
    }

    /// Imposta la miniatura (serve un canale verificato col telefono su youtube.com/verify).
    static func setThumbnail(videoId: String, file: URL, token: String) async throws {
        var req = URLRequest(url: URL(string: "https://www.googleapis.com/upload/youtube/v3/thumbnails/set?videoId=\(videoId)")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await URLSession.shared.upload(for: req, fromFile: file)
        try check(resp, data)
    }

    /// Visualizzazioni e like dei video (1 unita' di quota ogni 50 video).
    static func statistics(ids: [String], token: String) async throws -> [String: (views: Int, likes: Int)] {
        var out: [String: (views: Int, likes: Int)] = [:]
        for chunk in stride(from: 0, to: ids.count, by: 50).map({ Array(ids[$0..<min(ids.count, $0 + 50)]) }) {
            var req = URLRequest(url: URL(string: "https://www.googleapis.com/youtube/v3/videos?part=statistics&id=\(chunk.joined(separator: ","))")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, resp) = try await URLSession.shared.data(for: req)
            try check(resp, data)
            let items = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["items"] as? [[String: Any]] ?? []
            for it in items {
                guard let id = it["id"] as? String, let st = it["statistics"] as? [String: Any] else { continue }
                out[id] = (Int(st["viewCount"] as? String ?? "") ?? 0, Int(st["likeCount"] as? String ?? "") ?? 0)
            }
        }
        return out
    }

    private static func check(_ resp: URLResponse, _ data: Data) throws {
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw APIError.http(code, String(data: data, encoding: .utf8) ?? "") }
    }

    private final class ProgressDelegate: NSObject, URLSessionTaskDelegate {
        let cb: @Sendable (Double) -> Void
        init(_ cb: @escaping @Sendable (Double) -> Void) { self.cb = cb }
        func urlSession(_ s: URLSession, task: URLSessionTask, didSendBodyData _: Int64, totalBytesSent sent: Int64, totalBytesExpectedToSend total: Int64) {
            if total > 0 { cb(Double(sent) / Double(total)) }
        }
    }
}
