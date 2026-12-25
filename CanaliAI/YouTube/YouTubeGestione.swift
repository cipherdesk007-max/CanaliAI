import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Le chiamate per gestire il profilo: solo API ufficiale di YouTube, e ogni risposta segnata nella quota.
/// Permessi (documento "youtube v3" rev. 20261204): canale, video e playlist con "youtube", che l'app ha gia';
/// i commenti solo con "youtube.force-ssl", lo stesso dei sottotitoli, che si chiede a parte. Foto profilo e nome: nessun comando, si fa da YouTube Studio.
enum YouTubeGestione {
    static let permessoCommenti = YouTubeExtra.permessoSottotitoli

    struct Cambiato: LocalizedError { var errorDescription: String? { "Nel frattempo e' cambiato su YouTube: rileggo e ti rifaccio vedere l'anteprima." } }

    static func json(_ metodo: String, _ percorso: String, _ q: [String: String], token: String, corpo: [String: Any]? = nil) async throws -> [String: Any] {
        var c = URLComponents(string: YouTubeExtra.base + "/youtube/v3/" + percorso)!
        c.queryItems = q.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: c.url!, timeoutInterval: 60)
        r.httpMethod = metodo
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let corpo { r.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: corpo, options: [.sortedKeys]) }
        let (d, resp) = try await URLSession.shared.data(for: r)
        Quota.segna(resp)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw YouTubeAPI.APIError.http(code, String(data: d, encoding: .utf8) ?? "") }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    }
    private static func primo(_ j: [String: Any], _ cosa: String) throws -> [String: Any] {
        guard let x = (j["items"] as? [[String: Any]])?.first else { throw YouTubeAPI.APIError.http(404, "\(cosa) non trovato su YouTube") }
        return x
    }

    /// Tutto quello che serve al controllo: 4 letture, 4 unita'.
    static func leggi(canale: String, token: String) async throws -> DatiCanale {
        let c = try primo(await json("GET", "channels", ["part": "snippet,brandingSettings,contentDetails", "id": canale], token: token), "canale")
        var d = Profilo.canale(c)
        d.liste = (try await json("GET", "playlists", ["part": "snippet,contentDetails,status", "mine": "true", "maxResults": "50"], token: token)["items"] as? [[String: Any]] ?? []).compactMap { x in
            guard let id = x["id"] as? String, let s = x["snippet"] as? [String: Any] else { return nil }
            return DatiCanale.Lista(id: id, titolo: s["title"] as? String ?? "", descrizione: s["description"] as? String ?? "",
                                    quanti: (x["contentDetails"] as? [String: Any])?["itemCount"] as? Int ?? 0, pubblica: (x["status"] as? [String: Any])?["privacyStatus"] as? String == "public")
        }
        guard let su = ((c["contentDetails"] as? [String: Any])?["relatedPlaylists"] as? [String: Any])?["uploads"] as? String else { return d }
        // canale senza video: la playlist dei caricamenti puo' non esistere
        let ids = try await inPlaylist(su, token: token, vuotaSeManca: true)
        if !ids.isEmpty {
            d.video = (try await json("GET", "videos", ["part": "snippet,status,localizations", "id": ids.joined(separator: ","), "maxResults": "50"], token: token)["items"] as? [[String: Any]] ?? []).compactMap(Profilo.video)
        }
        return d
    }
    static func inPlaylist(_ id: String, token: String, vuotaSeManca: Bool = false) async throws -> [String] {
        do {
            return (try await json("GET", "playlistItems", ["part": "contentDetails", "playlistId": id, "maxResults": "50"], token: token)["items"] as? [[String: Any]] ?? [])
                .compactMap { ($0["contentDetails"] as? [String: Any])?["videoId"] as? String }
        } catch YouTubeAPI.APIError.http(404, _) where vuotaSeManca { return [] }
    }
    static func video(_ id: String, token: String) async throws -> DatiCanale.Video {
        guard let v = Profilo.video(try primo(await json("GET", "videos", ["part": "snippet,status,localizations", "id": id], token: token), "video")) else { throw YouTubeAPI.APIError.http(404, "video non trovato") }
        return v
    }

    /// Rilegge, controlla che non sia cambiato rispetto all'anteprima, riscrive tutto lo snippet.
    static func cambiaVideo(_ id: String, prima: TestiVideo, nuovi: TestiVideo, lingua: String, token: String) async throws {
        let v = try primo(await json("GET", "videos", ["part": "snippet", "id": id], token: token), "video")
        guard let ora = Profilo.video(v)?.testi, ora == prima else { throw Cambiato() }
        _ = try await json("PUT", "videos", ["part": "snippet"], token: token, corpo: Profilo.corpoVideo(v, id: id, nuovi: nuovi, lingua: lingua))
    }
    /// Senza `descrizioneVista` e `paroleViste` non c'e' un "prima": solo per un canale nuovo.
    static func cambiaCanale(_ id: String, descrizioneVista: String?, paroleViste: String?, descrizione: String, parole: String, lingua: String, token: String) async throws {
        let c = try primo(await json("GET", "channels", ["part": "snippet,brandingSettings", "id": id], token: token), "canale")
        let ora = Profilo.canale(c)
        guard descrizioneVista == nil || ora.descrizione == descrizioneVista, paroleViste == nil || ora.parole == paroleViste else { throw Cambiato() }
        _ = try await json("PUT", "channels", ["part": "brandingSettings"], token: token, corpo: Profilo.corpoCanale(c, id: id, descrizione: descrizione, parole: parole, lingua: lingua))
    }
    static func nuovaPlaylist(_ titolo: String, descrizione: String, lingua: String, token: String) async throws -> String {
        let s: [String: Any] = ["title": String(titolo.prefix(150)), "description": descrizione, "defaultLanguage": lingua]
        let j = try await json("POST", "playlists", ["part": "snippet,status"], token: token, corpo: ["snippet": s, "status": ["privacyStatus": "public"]])
        guard let id = j["id"] as? String else { throw YouTubeAPI.APIError.http(500, "YouTube non ha restituito la playlist") }
        return id
    }
    static func aggiungi(_ video: String, a lista: String, token: String) async throws {
        _ = try await json("POST", "playlistItems", ["part": "snippet"], token: token, corpo: ["snippet": ["playlistId": lista, "resourceId": ["kind": "youtube#video", "videoId": video]]])
    }
    static func commenti(canale: String, token: String) async throws -> [Commento] {
        Commenti.leggi(try await json("GET", "commentThreads", ["part": "snippet,replies", "allThreadsRelatedToChannelId": canale, "order": "time", "maxResults": "50", "textFormat": "plainText"], token: token), canale: canale)
    }
    static func rispondi(_ commento: String, _ testo: String, token: String) async throws {
        _ = try await json("POST", "comments", ["part": "snippet"], token: token, corpo: ["snippet": ["parentId": commento, "textOriginal": testo]])
    }
    static func senzaPermesso(_ e: Error) -> Bool {
        guard case YouTubeAPI.APIError.http(let c, let b) = e else { return false }
        return c == 403 && ["insufficientPermissions", "SCOPE_INSUFFICIENT", "ACCESS_TOKEN_SCOPE"].contains { b.contains($0) }
    }
}
