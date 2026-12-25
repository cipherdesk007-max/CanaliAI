import Foundation
import SwiftUI
// Finti con la stessa forma dei veri: tutto quello che sta attorno a ChatStore, ChatGestione e Gestione.
struct ChatMedia: Codable, Hashable {}
@MainActor final class USBLink { static let shared = USBLink(); func request(full: Bool) {} }
@MainActor final class MacStudio { static let shared = MacStudio(); func raccogli(_ s: AppStore) async {}; func affida(_ p: VideoProject, altri: Int, store: AppStore) -> Bool { false } }
@MainActor final class AgentBrowser { static let shared = AgentBrowser(); func show(_ u: URL) {} }
enum ChannelFolder { static let dateFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "dd/MM HH:mm"; return f }(); static func name(_ c: Channel) -> String { c.title } }
enum WebFinder { struct R { let title: String; let url: URL; let snippet: String }; static func search(_ q: String) async -> [R] { [] }; static func block(_ r: [R], pages: [LinkReader.Page]) -> String { "" } }
enum LinkReader {
    struct Page { var title = "", text = "" }
    static func links(in s: String) -> [URL] { [] }
    static func read(_ u: URL) async -> Page? { nil }
    static func block(_ p: [Page]) -> String { "" }
}
enum VoiceDisclosure { static func description(_ d: String, language: String) -> String { d + "\n\nVoce sintetica." } }
enum YouTubeAPI {
    enum APIError: Error { case http(Int, String) }
    struct TopVideo { let id, title, channel: String; let views: Int }
    struct Mio { let id: String }
    static func myChannel(token: String) async throws -> Mio { Mio(id: "UCmio") }
    static func uploadBanner(file: URL, token: String) async throws -> String { "" }
    /// Quello che fa la persona mentre l'app aspetta la rete.
    nonisolated(unsafe) static var intanto: (@MainActor () -> Void)?
    static func statistics(ids: [String], token: String) async throws -> [String: (views: Int, likes: Int)] {
        await intanto?()
        return Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, (views: 1000 / ($0 + 1), likes: 1)) })
    }
    static func keywordString(_ k: [String]) -> String { k.joined(separator: " ") }
}
final class GoogleAuth {
    struct Tokens { var accessToken = "t", permessi: String? = nil; func ha(_ p: String) -> Bool { permessi?.contains(p) == true } }
    static func facoltativi(_ c: [Channel]) -> [String] { [] }
    enum AuthError: Error { case failed(String) }
    nonisolated(unsafe) static let shared = GoogleAuth()
    func accessToken(for c: Channel) async throws -> String { "t" }
    func signIn(inPiu: [String]) async throws -> Tokens { Tokens(permessi: inPiu.joined(separator: " ")) }
}
enum Keychain { nonisolated(unsafe) static var t = GoogleAuth.Tokens(permessi: YouTubeGestione.permessoCommenti); static func load(_ id: UUID) -> GoogleAuth.Tokens? { t }; static func save(_ x: GoogleAuth.Tokens, for: UUID) -> Bool { t = x; return true } }
extension ChatStore {
    static func isBrowserTask(_ t: String) -> Bool { false }
    func browse(_ task: String, said: String? = nil, hint: String? = nil, store: AppStore) async -> [LinkReader.Page] { [] }
}
/// Il modello finto: propone sempre idee nuove e in chat risponde quello che gli si dice.
actor MLXEngine: LLMEngine {
    static let shared = MLXEngine()
    nonisolated let name = "finto"
    var chat = #"{"reply":"ciao","action":null}"#, n = 0, chiamate = 0
    func rispondi(_ s: String) { chat = s }
    let idee = ["Come dormono i delfini", "La memoria degli elefanti", "Il polpo e i suoi tre cuori", "Le api e la danza del miele", "Come vedono i gufi di notte", "Il viaggio delle balene", "Le formiche e i loro ponti", "Il veleno delle vipere", "Come cacciano i ragni", "Il letargo degli orsi", "Il canto dei grilli", "La tela dei bachi da seta", "Le orme dei lupi", "Il becco dei tucani", "Come nuotano i pinguini", "La corazza delle tartarughe"]
    func complete(system: String, prompt: String) async throws -> String {
        chiamate += 1
        if system.contains("risposta breve a un commento") { return "Grazie Ada! Il polpo ha davvero tre cuori." }
        if system.contains("assistente dell'app") { return chat }
        n += 4
        return "{\"topics\":[" + (0..<4).map { "\"\(idee[(n + $0) % idee.count])\"" }.joined(separator: ",") + "]}"
    }
    func unload() {}
}

@MainActor final class AppStore: ObservableObject {
    @Published var channels: [Channel] = []
    @Published var projects: [VideoProject] = []
    var busy: String?, errorMessage: String?, autopilotRunning = false, autopilotRiposa = false, progress = 0.0, createFailure = "", provaAltroArgomento = false, autoUpload = true
    var working: Bool { busy != nil || autopilotRunning }
    var libero: Bool { busy == nil && (!autopilotRunning || autopilotRiposa) }
    var continuous = false, everyHours = 6, runningTask: Task<Void, Never>?, giroAutopilota = UUID(), rompi: Set<String> = []
    var quotaBlockedUntil: Date?, caricati: [String] = [], creati = 0, fallisci: Set<String> = []
    static func nextQuotaReset() -> Date { Date().addingTimeInterval(3600) }
    let docs = FileManager.default.temporaryDirectory
    var videosDir: URL { docs }
    var engine: (any LLMEngine)? { MLXEngine.shared }
    var team: AgentTeam { AgentTeam(engine: engine, log: { _, _ in }) }
    var registro: [String] = []
    func log(_ a: String, _ m: String) { registro.append("\(a): \(m)") }
    func save() {}
    func channel(_ id: UUID) -> Channel? { channels.first { $0.id == id } }
    func videoURL(_ p: VideoProject) -> URL? { p.videoFile.map { docs.appendingPathComponent($0) } }
    func update(_ p: VideoProject) { if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p } else { projects.insert(p, at: 0) } }
    func update(_ c: Channel) { if let i = channels.firstIndex(where: { $0.id == c.id }) { channels[i] = c } else { var n = c; n.decide = n.decide ?? .insieme; channels.append(n) } }
    func memory(for c: Channel, projects: [VideoProject]) -> AgentTeam.AgentMemory { AgentTeam.AgentMemory(lessons: []) }
    func createProject(channel c: Channel, topic: String?, kind: VideoKind? = nil, slot: Int = 0, extraResearch: String = "", indicazioni: Indicazioni? = nil) async -> VideoProject? {
        creati += 1
        let t = topic ?? "senza argomento"
        if fallisci.contains(t) { createFailure = "Non ho trovato fatti."; provaAltroArgomento = true; return nil }
        try? await Task.sleep(nanoseconds: 20_000_000)
        var p = VideoProject(channelId: c.id, topic: t); p.kind = kind ?? .short; p.youtubeTitle = t
        p.description = "Tutto su \(t.lowercased())."; p.shots = (1...5).map { Shot(narration: "\(t): cosa vera numero \($0) raccontata bene.") }
        let r = richieste(indicazioni, canale: c.id, argomento: t)
        r?.applica(&p); p.factsChecked = true
        await rifinisci(&p, team: team, canale: c, richieste: r)
        update(p); return p
    }
    func render(_ p: VideoProject) async {
        var q = projects.first { $0.id == p.id } ?? p; q.lastError = nil
        if rompi.contains(p.topic) { q.status = .failed; q.lastError = "si e' fermato"; update(q); return }
        q.status = .rendered; q.videoFile = "\(p.id).mp4"; try? Data("x".utf8).write(to: docs.appendingPathComponent(q.videoFile!)); update(q) }
    // le stesse righe di guardia dell'app
    func upload(_ p: VideoProject) async { if fermaPubblicazione(p) { return }; if let u = quotaBlockedUntil, u > Date() { return }; var q = p; q.status = .uploaded; q.youtubeVideoId = "yt\(caricati.count)"; caricati.append(p.youtubeTitle); update(q) }
    // refreshStats, uploadPending, caricaDaSolo, runAutopilot e stopAutopilot sono quelli veri: chat.sh li prende da AppStore.swift
    func trending(for: Channel, force: Bool = false) async -> [YouTubeAPI.TopVideo] { [.init(id: "1", title: "I delfini piu' veloci", channel: "x", views: 12_000)] }
    func refreshBranding(_ c: Channel) async -> String {
        guard let m = try? await preparaTesti(c, descrizione: "Curiosita' vere sugli animali, spiegate semplici, ogni settimana. Guadagni sicuri garantiti!", parole: ["polpo", "mare"]) else { return "" }
        Gestione.shared.metti(m); return "ok"
    }
    func applyBanner(_ c: Channel, tagline: String? = nil) async -> (URL?, String) { (nil, "niente disegno su Linux") }
    func makeCalendar(_ c: Channel, days: Int) async -> String { "" }
    func nextKind(for: Channel) -> VideoKind { .short }
    func writeChannelFolder(_ c: Channel) {}
    func newChannel(title: String, brief: String) -> Channel { let c = Channel(title: title); update(c); return c }
    func connectChannel(into: UUID?) async {}
    func exportTrainingData(quiet: Bool) throws -> URL { docs }
}
