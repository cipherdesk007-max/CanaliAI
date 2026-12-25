import Foundation
// Quello che LavoriStore usa in piu' della chat: finto, con la stessa forma.
enum GoogleAuth {
    struct Tokens: Codable { var accessToken = "t"; var permessi: String? = nil }
    @MainActor final class A { func accessToken(for c: Channel) async throws -> String { "t" } }
    @MainActor static let shared = A()
    nonisolated(unsafe) static var sottotitoli = true
    static func puoSottotitoli(_ c: Channel) -> Bool { sottotitoli }
}
enum Keychain { nonisolated(unsafe) static var tolti = 0; static func delete(_ id: UUID) { tolti += 1 } }
@MainActor final class VoiceModelStore { nonisolated(unsafe) static var isReady = true }
final class TempoInPiu { init(_ s: String) {}; func fine() {} }
enum FotoProfilo { static func fai(_ n: String, palette: Palette) -> Data? { Data("foto".utf8) } }
enum BannerMaker { static func make(title: String, tagline: String, palette: Palette) -> Data? { Data("banner".utf8) } }
enum YouTubeLinks { static func channel(_ c: String) -> URL { URL(string: "https://m.youtube.com/channel/\(c)")! } }
extension MLXEngine { func cediAl3D() async {}; func fine3D() {} }
@MainActor struct Squadra {
    func brand(channel: Channel, bestTitles: [String], trending: [String]) async -> AgentTeam.Brand? { nil }
    func strategist(channel: Channel, history: [String], count: Int) async -> [String] { (1...count).map { "Idea \($0) su \(channel.niche)" } }
    nonisolated(unsafe) static var copertine: [String] = [], tradotti: [String] = []
    func copertinista(_ p: inout VideoProject, channel: Channel) async { Self.copertine.append(p.youtubeTitle); p.copertina = Copertina(testi: TestoCopertina.riserva(righe: p.shots.map(\.narration), titolo: p.youtubeTitle, argomento: p.topic)) }
    func traduttore(_ p: inout VideoProject, channel: Channel) async { Self.tradotti.append(p.youtubeTitle) }
}
extension ChatStore { func creaStoria(_ t: String, titolo: String?, channel: Channel, store: AppStore) async {} }
extension AppStore {
    var videosDir: URL { docs.appendingPathComponent("Videos") }
    var team: Squadra { Squadra() }
    static func agentDescription(_ p: VideoProject) -> String { p.description }
    static func nomeCartella(_ p: VideoProject) -> String { "2026-12-25 \(p.youtubeTitle)" }
    static func nextQuotaReset() -> Date { Date().addingTimeInterval(traQuanto) }
    nonisolated(unsafe) static var traQuanto = 3600.0, traduzioniRotte = false, giriTraduzioni = 0
    func copertineSeMancano(_ id: UUID) async {}
    func rifaiTraduzioni(_ id: UUID) async {
        guard let i = projects.firstIndex(where: { $0.id == id }), let c = channel(projects[i].channelId) else { return }
        Self.giriTraduzioni += 1
        projects[i].traduzioni = Traduttore.richieste(c).map { Traduzione(lingua: $0.id, titolo: "T \($0.id)", descrizione: "D", righe: projects[i].shots.map { _ in "x" }, impronta: Traduttore.impronta(projects[i]), problemi: Self.traduzioniRotte ? ["frase 1: riga vuota"] : []) }
    }
    func preparaAudio(_ id: UUID) async {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        for j in (projects[i].traduzioni ?? []).indices { let f = "a-\(id)-\(j).m4a"; try? Data("a".utf8).write(to: docs.appendingPathComponent(f)); projects[i].traduzioni?[j].audio = f }
    }
    func accendiSottotitoli(_ id: UUID) async { if var c = channel(id) { c.sottotitoliSuYouTube = true; update(c) } }
}
/// L'autore finto dei duelli: coreografia vera (Storie.regia), frasi fisse.
extension AppStore {
    enum EsitoStoria { case fatto(VideoProject, String), soloFatti(String, String), no(String) }
    nonisolated(unsafe) static var storie: [Storie.Richiesta] = []
    func createStory(_ q: Storie.Richiesta, channel: Channel, long: Bool = false) async -> EsitoStoria {
        Self.storie.append(q)
        let (a, b) = Storie.scegli(q, seme: 7)
        let frasi = ["Chi restera' in piedi stanotte?", "\(a.nome) arriva correndo fra gli alberi.", "\(b.nome) blocca il passaggio con uno sguardo gelido.", "\(a.nome) attacca, ma il colpo viene parato.", "\(b.nome) risponde con una raffica veloce.", "Un ultimo sguardo prima del colpo finale.", "\(a.nome) lancia tutta la sua energia.", "Il silenzio torna nel bosco."]
        let r = zip(frasi, ["vs", "corsa", "dialogo", "azione", "azione", "dialogo", "azione", "vittoria"]).map { Storie.Riga(testo: $0, modo: $1) }
        var p = VideoProject(channelId: channel.id, topic: q.argomento)
        p.youtubeTitle = "La sfida nel bosco"; p.fiction = true; p.format = long ? .horizontal : .vertical
        p.shots = zip(r, Storie.regia(r, a: a, b: b, genere: .duello, vince: "a", seme: 7)).map { x, d in var s = Shot(); s.narration = x.testo; s.duel = d; return s }
        projects.insert(p, at: 0)
        return .fatto(p, "In scena: \(a.nome) e \(b.nome).")
    }
}
