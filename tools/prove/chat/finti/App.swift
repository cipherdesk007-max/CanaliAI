#if canImport(FoundationNetworking)
@_exported import FoundationNetworking
#endif
import Foundation
import SwiftUI
// Finti con la stessa forma dei veri: l'app attorno alla chat.
struct ChatMedia: Codable, Hashable, Identifiable { var id = UUID(); var video = false; var anteprima = "Esempi/a.jpg"; var fotogrammi: [String] = []; var secondi: Double? = nil; var visione: Visione? = nil; var verticale: Bool? = nil; var descrizione: String { "una foto" } }
enum MediaFiles {
    nonisolated(unsafe) static var eliminati = 0
    static func elimina(_ m: ChatMedia) { eliminati += 1 }
    static func scelte(_ m: [ChatMedia]) -> [(media: ChatMedia, file: [String])] { m.map { ($0, []) } }
    static func url(_ s: String) -> URL { URL(fileURLWithPath: s) }
}
@MainActor final class USBLink { static let shared = USBLink(); func request(full: Bool) {} }
enum ChannelFolder {
    static let dateFormat = DateFormatter()
    static func name(_ c: Channel) -> String { c.title }
    static func folder(_ c: Channel, docs: URL) -> URL { docs.appendingPathComponent(c.title) }
}
/// Il modello finto: usa la fila vera, risponde dopo `durata` e conta le chiamate.
actor MLXEngine: LLMEngine {
    static let shared = MLXEngine()
    nonisolated let name = "finto"
    let turno = Turno()
    var chiamate: [String] = [], durata: UInt64 = 60, sordo = false
    var risposta = #"{"reply":"ok","action":null}"#
    func imposta(durata d: UInt64 = 60, sordo s: Bool = false, risposta r: String = #"{"reply":"ok","action":null}"#) { durata = d; sordo = s; risposta = r }
    func complete(system: String, prompt: String) async throws -> String {
        try await turno.entra(); defer { turno.esci() }
        chiamate.append(system + "\n§\n" + prompt)
        // sordo: non sente l'annullamento, come una libreria bloccata
        if sordo { let d = durata; await Task.detached { try? await Task.sleep(nanoseconds: d * 1_000_000) }.value } else { try await Task.sleep(nanoseconds: durata * 1_000_000) }
        if system.contains("cortometraggi") { return Self.storia(prompt) }
        return risposta
    }
    /// Un copione di duello coi nomi che l'app ha scelto.
    static func storia(_ p: String) -> String {
        func nome(_ k: String) -> String { p.components(separatedBy: "\(k) = ").dropFirst().first?.components(separatedBy: " (").first ?? "?" }
        let a = nome("a"), b = nome("b")
        let r = ["Chi salvera' il ponte sospeso nella tempesta?", "\(a) arriva correndo tra i fulmini.", "\(b) blocca il passaggio con uno sguardo gelido.", "\(a) attacca, ma il colpo viene parato.", "\(b) risponde con una luce accecante.", "Un ultimo salto e \(a) vince la sfida.", "Segui il canale per il prossimo duello!"]
        let s = r.enumerated().map { i, x in "{\"testo\":\"\(x)\",\"tipo\":\"\(["vs", "corsa", "dialogo", "azione", "azione", "azione", "vittoria"][i])\"}" }.joined(separator: ",")
        return "{\"titolo\":\"La sfida del ponte\",\"descrizione\":\"Due campioni sul ponte.\",\"scene\":[\(s)],\"vince\":\"a\"}"
    }
    func look(images: [URL], prompt: String) async throws -> String { try await complete(system: "foto", prompt: prompt); return "Un tramonto molto rosso sul mare.\nSTILE: rosso caldo, luce bassa, ritmo lento" }
    func unload() {}
}

@MainActor final class AgentBrowser {
    static let shared = AgentBrowser()
    var url: URL?, acting = false, expanded = false, fermate = 0, conversazione: UUID?, inCompito = false, haPagina = false, dette: [String] = [], mostrate: [URL] = []
    /// Come quello vero: durante un compito prende le istruzioni, ma i lavori dell'app tornano alla chat.
    func istruzione(_ t: String) -> Bool { guard acting, ChatBrain.quickIntent(t) == nil, Storie.azione(t, titolo: nil) == nil else { return false }; dette.append(t); return true }
    func leggiAperta() async -> LinkReader.Page? { nil }
    func show(_ u: URL) { url = u; mostrate.append(u) }
    /// Cosa "vede" il browser finto: lo decide la prova.
    var vista: (Visione, String?) = (Occhiata().esito(durata: nil), "nelle prove non c'e' un video"), guardati: [String] = []
    func guardaPerRifare(_ id: String, titolo: String, short: Bool, store: AppStore) async -> (Visione, String?) { guardati.append(id); return vista }
    func stop() { acting = false; fermate += 1 }
}
extension ChatStore {
    static var paginaMia: Bool { AgentBrowser.shared.conversazione.map { $0 == (ContestoChat.conversazione ?? Conversazione.generale) } ?? true }
    static func isBrowserTask(_ t: String) -> Bool { t.hasPrefix("naviga") }
    func browse(_ task: String, said: String? = nil, hint: String? = nil, store: AppStore) async -> [LinkReader.Page] {
        AgentBrowser.shared.url = URL(string: "https://esempio.it"); AgentBrowser.shared.acting = true
        while AgentBrowser.shared.acting { try? await Task.sleep(nanoseconds: 10_000_000); if Task.isCancelled { break } }
        messages.append(ChatMessage(fromUser: false, text: "navigato")); return []
    }
}

@MainActor final class AppStore: ObservableObject {
    @Published var channels: [Channel] = []
    @Published var projects: [VideoProject] = []
    @Published var busy: String? = nil
    @Published var autopilotRunning = false
    @Published var autopilotRiposa = false
    var libero: Bool { busy == nil && (!autopilotRunning || autopilotRiposa) }
    var progress = 0.0, errorMessage: String?, createFailure = "", rotto = false, creati: [String] = [], caricati: [UUID] = [], pilotaDa: UUID?? = nil
    let docs = FileManager.default.temporaryDirectory
    func save() {}
    var quotaBlockedUntil: Date?, vera: ((VideoProject) -> (visibilita: String, esce: Date?)?)?, puliti: [UUID] = []
    func visibilitaVera(_ p: VideoProject) async -> (visibilita: String, esce: Date?)? { vera?(p) }
    @discardableResult func pulisciLavoro(_ id: UUID) -> String? { puliti.append(id); return nil }
    func riprendiPulizia() {}
    func update(_ p: VideoProject) { if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p } else { projects.insert(p, at: 0) } }
    var engine: (any LLMEngine)? { MLXEngine.shared }
    nonisolated static func diary(_ s: String) {}
    func log(_ a: String, _ m: String) { ChatStore.shared.passo(agente: a, m) }
    func channel(_ id: UUID) -> Channel? { channels.first { $0.id == id } }
    func update(_ c: Channel) { if let i = channels.firstIndex(where: { $0.id == c.id }) { channels[i] = c } else { channels.append(c) } }
    func createProject(channel c: Channel, topic: String?, kind: VideoKind?, extraResearch: String = "", pagine: [LinkReader.Page] = [], guida: String = "") async -> VideoProject? {
        let s = ChatStore.shared.apri(.copione, "Scrivo", canale: c.id); busy = "Scrivo"
        defer { busy = nil }
        try? await Task.sleep(nanoseconds: 50_000_000)
        guard !Task.isCancelled else { ChatStore.shared.chiudi(s, ok: false); createFailure = "fermato"; return nil }
        log("Sceneggiatore", "copione pronto")
        var p = VideoProject(channelId: c.id, topic: topic ?? "x"); p.youtubeTitle = topic ?? "senza argomento"
        ritocca?(&p); guide.append(guida); testi.append(extraResearch)
        projects.insert(p, at: 0); creati.append(c.title); ChatStore.shared.chiudi(s, ok: true, progetto: p.id)
        return p
    }
    var inRendering: Task<Void, Never>?
    func fermaRendering() -> Bool { guard let t = inRendering, !t.isCancelled else { return false }; t.cancel(); return true }
    func render(_ p: VideoProject) async {
        let t = Task { await rendi(p) }; inRendering = t
        await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }; inRendering = nil
    }
    func rendi(_ p: VideoProject) async {
        let s = ChatStore.shared.apri(.rendering, "Video", canale: p.channelId, progetto: p.id)
        busy = "Rendering \(p.youtubeTitle)"; progress = 0.43; defer { busy = nil }
        await MLXEngine.shared.turno.entraSempre(); defer { MLXEngine.shared.turno.esci() }
        try? await Task.sleep(nanoseconds: 400_000_000)
        let ok = !Task.isCancelled && !rotto
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i].status = ok ? .rendered : (rotto ? .failed : .draft) }
        ChatStore.shared.chiudi(s, ok: ok)
    }
    func upload(_ p: VideoProject) async {
        try? await Task.sleep(nanoseconds: 50_000_000)
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i].status = .uploaded; projects[i].youtubeVideoId = "abc" }; caricati.append(p.id)
    }
    func runAutopilot() { autopilotRunning = true; pilotaDa = .some(ContestoChat.conversazione) }
    func stopAutopilot() { autopilotRunning = false }
    func trending(for: Channel, force: Bool) async -> [YouTubeAPI.TopVideo] { [] }
    func refreshStats() async {}; func refreshBranding(_ c: Channel) async -> String { "" }
    func applyBanner(_ c: Channel, tagline: String?) async -> (URL?, String) { (nil, "") }
    func makeCalendar(_ c: Channel, days: Int) async -> String { "calendario di \(c.title)" }
    func nextKind(for: Channel) -> VideoKind { .short }; func writeChannelFolder(_ c: Channel) {}
    func newChannel(title: String, brief: String) -> Channel { let c = Channel(title: title); update(c); return c }
    var ritocca: ((inout VideoProject) -> Void)?, guide: [String] = [], testi: [String] = [], scelto: (String, String)?   // per tools/prove/link
    func connectChannel(into: UUID?) async { if let s = scelto, let i = into, var c = channel(i) { c.youtubeChannelId = s.0; c.title = s.1; update(c) } }
    func exportTrainingData(quiet: Bool) throws -> URL { docs }
}
actor PromptCollector { private var r: [String: PromptRecord] = [:]; func add(_ a: String, _ x: PromptRecord) { r[a] = x }; func all() -> [String: PromptRecord] { r } }
