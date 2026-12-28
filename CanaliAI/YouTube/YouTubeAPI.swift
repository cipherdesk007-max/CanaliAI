import Foundation

/// YouTube Data API v3: info del canale e caricamento "resumable".
/// Quota: i caricamenti hanno un conteggio a parte (di serie 100 al giorno); il resto usa 10.000 unita' al giorno per progetto.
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
                if b.contains("quotaExceeded") { return "Quota di YouTube finita per oggi: riprova domani." }
                if b.contains("uploadLimitExceeded") { return "Limite di caricamenti del canale raggiunto." }
                if b.contains("insufficientPermissions") || b.contains("SCOPE_INSUFFICIENT") {
                    return "Serve il permesso di gestire il canale: in Canali tocca l'account e ricollegalo (Google chiedera' il nuovo permesso)."
                }
                // quello che risponde Google e' in inglese e in codice: si tiene solo il motivo, per cercarlo
                guard b.contains("{") || b.contains("<") else { return b.isEmpty ? "YouTube non risponde come dovrebbe (codice \(c)). Riprova tra poco." : b }
                let motivo = b.range(of: #""reason"\s*:\s*"[A-Za-z]+"#, options: .regularExpression).map { b[$0].split(separator: "\"").last.map(String.init) ?? "" }
                return "YouTube non ha accettato la richiesta (codice \(c)\(motivo.map { ", " + $0 } ?? "")). Riprova tra poco; se succede ancora, ricollega il canale in Canali."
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
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else { return [] }
        Quota.segna(resp)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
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
                "description": hashtagInFondo(VoiceDisclosure.description(Attribuzioni.unisci(project.description, project.daCitare), language: channel.language)),
                "tags": project.tags,
                "categoryId": Famiglia.categoria(project, channel),
                "defaultLanguage": String(channel.language.prefix(2)),
                "defaultAudioLanguage": String(channel.language.prefix(2)),
            ],
            "status": status,
        ]
        let size = (try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.intValue ?? 0
        let corpo = try JSONSerialization.data(withJSONObject: meta, options: [.sortedKeys])
        let testi = String(corpo.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) })
        var uploadURL: URL, daChiedere = false
        if let s = RipresaCaricamento.trova(project.id, file: file) {   // rimasto a meta' (app chiusa): si riparte da li'
            uploadURL = s.url
            daChiedere = true
            switch try await Self.dove(s.url, size: size, token: token) {
            case .fatto(let id): progress(1); return id
            case .da where s.testi == testi: AppStore.diary("Caricamento: riprendo quello lasciato a meta'")
            case .riprova: throw URLError(.networkConnectionLost)       // non si sa se era finito: niente doppioni, si riprova dopo
            default: uploadURL = try await Self.apri(corpo, size: size, token: token); daChiedere = false
            }
        } else { uploadURL = try await Self.apri(corpo, size: size, token: token) }
        if !daChiedere { RipresaCaricamento.segna(project.id, url: uploadURL, file: file, testi: testi) }

        // Caricamento a pezzi da 8 MB (multipli di 256 KB, come chiede Google): se la rete cade
        // (dati mobili, galleria) si chiede a YouTube dove era arrivato e si riparte da li', fino a 8 tentativi.
        let chunk = 8 * 1024 * 1024
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var offset = 0
        var failures = 0
        while true {
            do {
                if daChiedere {
                    switch try await Self.dove(uploadURL, size: size, token: token) {
                    case .fatto(let id): progress(1); return id
                    case .da(let n): offset = n; daChiedere = false
                    case .riprova: throw URLError(.networkConnectionLost)
                    case .scaduta:
                        RipresaCaricamento.dimentica(project.id)
                        throw APIError.http(410, "il caricamento e' scaduto: riprova, riparte da capo")
                    }
                }
                let end = min(size, offset + chunk)
                try handle.seek(toOffset: UInt64(offset))
                let body = try handle.read(upToCount: end - offset) ?? Data()
                var put = URLRequest(url: uploadURL, timeoutInterval: 120)
                put.httpMethod = "PUT"
                put.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                put.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
                // tutto gia' mandato ma senza risposta finale: si chiede, non si manda un pezzo vuoto
                put.setValue(end == offset ? "bytes */\(size)" : "bytes \(offset)-\(end - 1)/\(size)", forHTTPHeaderField: "Content-Range")
                let (d, r) = try await URLSession.shared.upload(for: put, from: body)
                let code = (r as? HTTPURLResponse)?.statusCode ?? 0
                if code == 308 {  // pezzo ricevuto: YouTube dice fin dove ha i dati (senza Range non ha ancora niente)
                    guard case .da(let n) = RipresaCaricamento.punto(code, range: (r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Range"), corpo: d) else { throw URLError(.networkConnectionLost) }
                    if n <= offset { throw URLError(.networkConnectionLost) }     // non avanza: conta come un tentativo
                    offset = n
                    failures = 0
                    progress(Double(offset) / Double(max(1, size)))
                    continue
                }
                if (200..<300).contains(code) {
                    progress(1)
                    guard let id = (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["id"] as? String else {
                        throw APIError.http(0, "ID video mancante")
                    }
                    return id
                }
                if code >= 500 || code == 0 { throw URLError(.networkConnectionLost) }
                if code == 404 || code == 410 { RipresaCaricamento.dimentica(project.id) }
                try check(r, d)  // 4xx: errore vero (quota, permessi): niente nuovi tentativi
                throw APIError.http(code, "")
            } catch let e as APIError {
                throw e
            } catch {
                if Task.isCancelled { throw CancellationError() }
                failures += 1
                if failures > 8 { throw error }
                AppStore.diary("Caricamento: rete interrotta (\(error.localizedDescription)), riprovo \(failures)/8")
                try await Task.sleep(nanoseconds: UInt64(min(60, 1 << failures)) * 1_000_000_000)
                daChiedere = true
            }
        }
    }

    /// Apre un caricamento nuovo e restituisce il suo indirizzo.
    private static func apri(_ corpo: Data, size: Int, token: String) async throws -> URL {
        var start = URLRequest(url: URL(string: "https://www.googleapis.com/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")!)
        start.httpMethod = "POST"
        start.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        start.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        start.setValue("video/mp4", forHTTPHeaderField: "X-Upload-Content-Type")
        start.setValue("\(size)", forHTTPHeaderField: "X-Upload-Content-Length")
        start.httpBody = corpo
        let (d, r) = try await URLSession.shared.data(for: start)
        try check(r, d)
        guard let l = (r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"), let u = URL(string: l) else { throw APIError.http(0, "URL di caricamento mancante") }
        return u
    }

    /// Chiede a YouTube quanti byte ha gia' ricevuto (per riprendere dopo un'interruzione).
    private static func dove(_ url: URL, size: Int, token: String) async throws -> RipresaCaricamento.Punto {
        var q = URLRequest(url: url, timeoutInterval: 30)
        q.httpMethod = "PUT"
        q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        q.setValue("bytes */\(size)", forHTTPHeaderField: "Content-Range")
        let (d, r) = try await URLSession.shared.upload(for: q, from: Data())
        let code = (r as? HTTPURLResponse)?.statusCode ?? 0
        if (400..<500).contains(code), code != 404, code != 410, code != 408, code != 429 { try check(r, d) }
        return RipresaCaricamento.punto(code, range: (r as? HTTPURLResponse)?.value(forHTTPHeaderField: "Range"), corpo: d)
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

    struct TopVideo: Codable, Hashable { let id: String; let title: String; let channel: String; let views: Int }

    /// Un video fra i piu' visti, solo per fare i conti (Agents/Tendenze.swift): non si salva, si tiene solo il riassunto.
    struct VideoVisto: Hashable {
        var id: String, titolo: String, canale: String, tag: [String] = [], descrizione = "", viste = 0, secondi: Int? = nil, uscito: Date, lingua: String? = nil
        func alGiorno(_ adesso: Date = Date()) -> Double { Double(viste) / max(1, adesso.timeIntervalSince(uscito) / 86_400) }
    }

    /// I piu' visti degli ultimi 30 giorni su un argomento, nella lingua e nel paese del canale.
    /// Costo: 1 ricerca (conto a parte, vedi Quota) + 1 unita'. `durata`: "short" sotto i 4 minuti, "medium" da 4 a 20, nil tutti.
    static func piuVisti(_ query: String, lingua: String, durata: String? = nil, token: String, adesso: Date = Date()) async throws -> [VideoVisto] {
        let corta = String(lingua.prefix(2)).lowercased()
        let deiPaesi: [String: String] = ["it": "IT", "en": "US", "es": "ES", "fr": "FR", "de": "DE", "pt": "BR"]
        let paese: String = lingua.count >= 5 ? String(lingua.suffix(2)).uppercased() : deiPaesi[corta] ?? "IT"
        let dopo = ISO8601DateFormatter().string(from: adesso.addingTimeInterval(-30 * 86_400))
        var c = URLComponents(string: "https://www.googleapis.com/youtube/v3/search")!
        var q: [URLQueryItem] = [.init(name: "part", value: "id"), .init(name: "type", value: "video"), .init(name: "order", value: "viewCount"), .init(name: "q", value: String(query.prefix(100)))]
        q += [.init(name: "maxResults", value: "50"), .init(name: "relevanceLanguage", value: corta), .init(name: "regionCode", value: paese), .init(name: "publishedAfter", value: dopo)]
        if let durata { q.append(.init(name: "videoDuration", value: durata)) }
        c.queryItems = q
        let trovati = try await elementi(c.url!, token).compactMap { ($0["id"] as? [String: Any])?["videoId"] as? String }
        guard !trovati.isEmpty else { return [] }
        return try await elementi(URL(string: "https://www.googleapis.com/youtube/v3/videos?part=snippet,contentDetails,statistics&id=\(trovati.prefix(50).joined(separator: ","))")!, token).compactMap(visto)
    }
    private static func elementi(_ u: URL, _ token: String) async throws -> [[String: Any]] {
        var r = URLRequest(url: u, timeoutInterval: 20)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (d, resp) = try await URLSession.shared.data(for: r)
        try check(resp, d)
        return (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["items"] as? [[String: Any]] ?? []
    }
    static func visto(_ v: [String: Any]) -> VideoVisto? {
        guard let id = v["id"] as? String, let s = v["snippet"] as? [String: Any], let t = s["title"] as? String,
              let q = (s["publishedAt"] as? String).flatMap({ ISO8601DateFormatter().date(from: $0) }), (s["liveBroadcastContent"] as? String ?? "none") == "none" else { return nil }
        func pulito(_ x: String) -> String { [("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")].reduce(x) { $0.replacingOccurrences(of: $1.0, with: $1.1) } }
        // "PT1M5S"
        var secondi: Int?
        if let d = (v["contentDetails"] as? [String: Any])?["duration"] as? String, d.hasPrefix("P") {
            var n = 0, tot = 0
            for c in d { if let k = c.wholeNumberValue { n = n * 10 + k } else { tot += n * (["D": 86_400, "H": 3_600, "M": 60, "S": 1][String(c)] ?? 0); n = 0 } }
            secondi = tot > 0 ? tot : nil
        }
        return VideoVisto(id: id, titolo: pulito(t), canale: pulito(s["channelTitle"] as? String ?? ""), tag: Array((s["tags"] as? [String] ?? []).prefix(40)),
                          descrizione: String((s["description"] as? String ?? "").prefix(3_000)), viste: Int((v["statistics"] as? [String: Any])?["viewCount"] as? String ?? "") ?? 0,
                          secondi: secondi, uscito: q, lingua: (s["defaultAudioLanguage"] as? String).map { String($0.prefix(2)).lowercased() })
    }

    /// La descrizione come parte: la riga degli hashtag va in fondo a tutto (dopo capitoli, fonti e crediti). Stesse parole, stessa lunghezza.
    static func hashtagInFondo(_ d: String) -> String {
        var r = d.components(separatedBy: "\n")
        guard let i = r.lastIndex(where: { x in let w = x.split(separator: " "); return !w.isEmpty && w.allSatisfy { $0.hasPrefix("#") && $0.count > 1 } }), i != r.count - 1 else { return d }
        let h = r.remove(at: i)
        if i > 0, i < r.count, r[i - 1].isEmpty, r[i].isEmpty { r.remove(at: i) }
        while r.last?.isEmpty == true { r.removeLast() }
        while r.first?.isEmpty == true { r.removeFirst() }
        return r.joined(separator: "\n") + "\n\n" + h
    }

    // MARK: - Gestione del canale (descrizione, parole chiave, copertina)
    // Il NOME del canale non si puo' cambiare con l'API YouTube: si cambia da YouTube Studio (Personalizzazione).

    /// Parole chiave nel formato di YouTube: separate da spazi, quelle con piu' parole tra virgolette.
    static func keywordString(_ keywords: [String]) -> String {
        var out: [String] = []
        for k in keywords {
            let w = k.replacingOccurrences(of: "\"", with: "").trimmingCharacters(in: .whitespaces)
            guard !w.isEmpty else { continue }
            out.append(w.contains(" ") ? "\"\(w)\"" : w)
            if out.joined(separator: " ").count > 480 { out.removeLast(); break }   // YouTube: max 500 caratteri
        }
        return out.joined(separator: " ")
    }

    /// Carica l'immagine della copertina (16:9, almeno 2048x1152, max 6 MB) e restituisce l'URL da mettere nel canale.
    static func uploadBanner(file: URL, token: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://www.googleapis.com/upload/youtube/v3/channelBanners/insert")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(file.pathExtension.lowercased() == "png" ? "image/png" : "image/jpeg", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await URLSession.shared.upload(for: req, fromFile: file)
        try check(resp, data)
        guard let url = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["url"] as? String else {
            throw APIError.http(500, "YouTube non ha restituito l'indirizzo della copertina")
        }
        return url
    }

    private static func check(_ resp: URLResponse, _ data: Data) throws {
        Quota.segna(resp)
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
