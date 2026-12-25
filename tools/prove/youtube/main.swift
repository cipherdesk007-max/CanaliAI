// Le chiamate vere di YouTube/YouTubeExtra.swift contro un YouTube finto (server.py). ./run.sh
import Foundation
enum AppStore { static func diary(_ s: String) {} }
var errori = 0, prove = 0
func check(_ ok: Bool, _ che: String, riga: Int = #line) { prove += 1; if !ok { errori += 1; print("KO riga \(riga): \(che)") } }
func leggi(_ id: String) async throws -> [String: Any] {
    let (d, _) = try await URLSession.shared.data(for: URLRequest(url: URL(string: YouTubeExtra.base + "/youtube/v3/videos?part=snippet,localizations&id=\(id)")!))
    return ((try JSONSerialization.jsonObject(with: d) as! [String: Any])["items"] as! [[String: Any]])[0]
}
func esito(_ f: () async throws -> Void) async -> YouTubeExtra.Esito? { do { try await f(); return nil } catch { return YouTubeExtra.esito(error) } }
YouTubeExtra.base = "http://127.0.0.1:" + CommandLine.arguments[1]
let en = ["en": (titolo: "The \"octopus\"", descrizione: "Hello\nè")]
for id in ["completo", "vecchio"] {
    try await YouTubeExtra.lingue(id, en, lingua: "it", token: "x")
    let v = try await leggi(id), s = v["snippet"] as! [String: Any], l = v["localizations"] as! [String: [String: String]]
    check(l["en"]?["title"] == "The \"octopus\"" && l["en"]?["description"] == "Hello\nè", "\(id): inglese")
    check(s["description"] as? String == "D" && (s["tags"] as? [String]) == ["a"] && s["defaultLanguage"] as? String == "it", "\(id): snippet rovinato \(s)")
    if id == "completo" { check(l["ja"]?["title"] == "a mano", "traduzione fatta a mano persa") }
}
let r0 = await esito { try await YouTubeExtra.lingue("mancante", en, lingua: "it", token: "x") }; if case .rifiutato = r0 { check(true, "") } else { check(false, "video cancellato: \(String(describing: r0))") }
let a = try await YouTubeExtra.elaborazione("completo", token: "x"), b = try await YouTubeExtra.elaborazione("completo", token: "x"); check(a == "processing" && b == "succeeded", "\(a) \(b)")
let srt = "1\n00:00:00,000 --> 00:00:01,000\nCiao è 日本\n"
func sub(_ t: String) async -> YouTubeExtra.Esito? { await esito { try await YouTubeExtra.sottotitoli("completo", srt: srt, lingua: "en", nome: "English", token: t) } }
var e = await sub("x"); check(e == nil, "\(String(describing: e))"); e = await sub("x"); check(e == .fatto, "c'e' gia': \(String(describing: e))")
e = await sub("senza"); check(e == .permesso, "\(String(describing: e))"); e = await sub("finita"); check(e == .quota, "\(String(describing: e))")
YouTubeExtra.base = "http://127.0.0.1:1"; e = await sub("x"); check(e == .riprova, "rete assente: \(String(describing: e))")
check(YouTubeExtra.esito(YouTubeAPI.APIError.http(503, "")) == .riprova && YouTubeExtra.esito(YouTubeAPI.APIError.http(429, "uploadRateLimitExceeded")) == .riprova, "riprova")

// cosa resta da fare dopo il caricamento
var c = Channel(title: "x"); c.lingueExtra = ["en", "es"]; var p = VideoProject(channelId: c.id, topic: "x"); p.shots = [Shot()]
check(YouTubeExtra.daFare(p, c).isEmpty, "niente"); p.thumbnailFile = "a.jpg"; c.sottotitoliSuYouTube = true
p.traduzioni = [Traduzione(lingua: "en", righe: ["a"], impronta: Traduttore.impronta(p)), Traduzione(lingua: "es", righe: ["a"], impronta: Traduttore.impronta(p), problemi: ["no"])]
check(YouTubeExtra.daFare(p, c) == ["lingue", "sottotitoli:it", "sottotitoli:en", "copertina"], "\(YouTubeExtra.daFare(p, c))")
print("youtube: \(prove) prove, errori: \(errori)"); exit(errori == 0 ? 0 : 1)
