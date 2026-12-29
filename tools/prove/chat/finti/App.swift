#if canImport(FoundationNetworking)
@_exported import FoundationNetworking
#endif
import Foundation
import SwiftUI
// Finti con la stessa forma dei veri: l'app attorno alla chat.
struct ChatMedia: Codable, Hashable, Identifiable { var id = UUID(); var video = false; var anteprima = "Esempi/a.jpg"; var fotogrammi: [String] = []; var secondi: Double? = nil; var visione: Visione? = nil; var verticale: Bool? = nil; var descrizione: String { "una foto" } }
enum MediaFiles {
    nonisolated(unsafe) static var eliminati = 0
    struct Rotta: Error {}
    static func foto(_ d: Data) throws -> ChatMedia { guard d.starts(with: [0xFF, 0xD8]) else { throw Rotta() }; let i = UUID(); return ChatMedia(id: i, anteprima: "Esempi/\(i.uuidString).jpg") }
    static func elimina(_ m: ChatMedia) { eliminati += 1 }
    static func scelte(_ m: [ChatMedia]) -> [(media: ChatMedia, file: [String])] { m.map { ($0, []) } }
    nonisolated(unsafe) static var docs = URL(fileURLWithPath: NSTemporaryDirectory())
    static func url(_ s: String) -> URL { URL(fileURLWithPath: s) }
}
@MainActor final class USBLink { static let shared = USBLink(); func request(full: Bool) {} }
enum ChannelFolder {
    static let dateFormat: DateFormatter = { let f = DateFormatter(); f.dateFormat = "dd/MM HH:mm"; return f }()
    static func name(_ c: Channel) -> String { c.title }
    static func folder(_ c: Channel, docs: URL) -> URL { docs.appendingPathComponent(c.title) }
}
/// Il modello finto: usa la fila vera, risponde dopo `durata` e conta le chiamate.
actor MLXEngine: LLMEngine {
    static let shared = MLXEngine()
    nonisolated let name = "finto"
    nonisolated let turno = Turno()
    var chiamate: [String] = [], durata: UInt64 = 60, sordo = false
    var risposta = #"{"reply":"ok","action":null}"#
    /// Risposte diverse secondo la domanda (idee, commenti...): se da' nil vale `risposta`.
    var scelta: (@Sendable (String, String) -> String?)?
    func scegli(_ f: @escaping @Sendable (String, String) -> String?) { scelta = f }
    func cediAl3D() {}
    nonisolated func fine3D() {}
    func imposta(durata d: UInt64 = 60, sordo s: Bool = false, risposta r: String = #"{"reply":"ok","action":null}"#) { durata = d; sordo = s; risposta = r }
    func complete(system: String, prompt: String) async throws -> String {
        try await turno.entra(); defer { turno.esci() }
        chiamate.append(system + "\n§\n" + prompt)
        // sordo: non sente l'annullamento, come una libreria bloccata
        if sordo { let d = durata; await Task.detached { try? await Task.sleep(nanoseconds: d * 1_000_000) }.value } else { try await Task.sleep(nanoseconds: durata * 1_000_000) }
        if let r = scelta?(system, prompt) { return r }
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
    /// I passi che "vede" in un tutorial, uno per immagine. Vuoto = non si capisce.
    nonisolated(unsafe) static var passi: [String] = []
    func look(images: [URL], prompt: String) async throws -> String { if prompt.contains("PASSO:") { return "VEDO: una pagina\nPASSO: " + (Self.passi.isEmpty ? "non si capisce" : Self.passi.removeFirst()) }; try await complete(system: "foto", prompt: prompt); return "Un tramonto molto rosso sul mare.\nSTILE: rosso caldo, luce bassa, ritmo lento" }
    func unload() {}
}

/// I fotogrammi veri li prende AVFoundation (Store/FotogrammiTutorial.swift): qui niente rete e niente attese.
enum FotogrammiTutorial {
    static func respira(_ i: Int) async throws {}
    static func pagina(_ u: URL) async -> Data? { nil }
    static func scarica(_ u: URL) async throws -> ChatMedia { throw MediaFiles.Rotta() }
    static func togli(_ id: UUID) {}
}

@MainActor final class AgentBrowser {
    static let shared = AgentBrowser()
    var url: URL?, acting = false, expanded = false, fermate = 0, conversazione: UUID?, userControl = false, inCompito = false, haPagina = false, dette: [String] = [], mostrate: [URL] = []
    /// Come quello vero: durante un compito prende le istruzioni, ma i lavori dell'app tornano alla chat.
    func istruzione(_ t: String) -> Bool { guard acting, ChatBrain.quickIntent(t) == nil, Storie.azione(t, titolo: nil) == nil else { return false }; dette.append(t); return true }
    var immagine: ImmagineVista?
    func immagineVista() async -> ImmagineVista? { immagine }
    func leggiAperta() async -> LinkReader.Page? { nil }
    func show(_ u: URL) { url = u; mostrate.append(u) }
    func vai(_ t: String) { url = URL(string: t) }
    func fattaVedere(_ scheda: UUID?) async {}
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

@MainActor final class MacStudio { static let shared = MacStudio(); var coda = false; func raccogli(_ s: AppStore) async {}; func affida(_ p: VideoProject, altri: Int, store: AppStore) -> Bool { false } }
@MainActor final class VoiceModelStore { nonisolated(unsafe) static var isReady = true }
final class TempoInPiu { init(_ s: String) {}; func fine() {} }
enum FotoProfilo { static func fai(_ n: String, palette: Palette) -> Data? { Data("foto".utf8) } }
enum BannerMaker { static func make(title: String, tagline: String, palette: Palette) -> Data? { Data("banner".utf8) } }
enum YouTubeLinks { static func channel(_ c: String) -> URL { URL(string: "https://m.youtube.com/channel/\(c)")! } }
@MainActor final class Finestrella { static let shared = Finestrella(); var fermati = 0; func fermaAnticipo() { fermati += 1 } }
enum Sottofondo { static func autopilotaPartito(_ u: UUID?) {} }
final class GoogleAuth {
    struct Tokens: Codable { var accessToken = "t"; var permessi: String? = nil; func ha(_ p: String) -> Bool { permessi?.contains(p) == true } }
    enum AuthError: Error { case failed(String) }
    @MainActor static let shared = GoogleAuth()
    /// Quello che fa la persona mentre l'app aspetta la rete.
    @MainActor static var intanto: (() -> Void)?
    @MainActor func accessToken(for c: Channel) async throws -> String { Self.intanto?(); return "t" }
    func signIn(inPiu: [String]) async throws -> Tokens { Tokens(permessi: inPiu.joined(separator: " ")) }
    static func puoSottotitoli(_ c: Channel) -> Bool { Keychain.load(c.id)?.ha(YouTubeExtra.permessoSottotitoli) ?? false }
    static func facoltativi(_ c: [Channel]) -> [String] { [] }
}
enum Keychain {
    nonisolated(unsafe) static var t = GoogleAuth.Tokens(permessi: YouTubeExtra.permessoSottotitoli), tolti = 0
    static func load(_ id: UUID) -> GoogleAuth.Tokens? { t }
    static func save(_ x: GoogleAuth.Tokens, for: UUID) -> Bool { t = x; return true }
    static func delete(_ id: UUID) { tolti += 1 }
}

@MainActor final class Pulizia {
    static let shared = Pulizia()
    var partite = 0
    func anteprima() async -> String { "Tolgo 3 messaggi." }
    func pulisciTutto(_ s: AppStore) { partite += 1 }
}
@MainActor enum Aggiornamento {
    static var rovinati: [String] = []
    static func rovinato(_ n: String) { rovinati.append(n) }
}

@MainActor final class AppStore: ObservableObject {
    init() {}
    @Published var channels: [Channel] = []
    @Published var projects: [VideoProject] = []
    func togliGiro(_ id: UUID) {}
    var fattoAlVideo: [String] = []
    // "Rifallo meglio": il lavoro vero (Agents/Giro/Miglioria.swift) si prova in tools/prove/giro. Qui: che cosa e' stato chiesto, e di quale video
    var migliorati: [(video: UUID, richiesta: String)] = [], nienteDaMigliorare = false, conPrima: Set<UUID> = [], tornati: [UUID] = []
    func haPrima(_ id: UUID) -> Bool { conPrima.contains(id) }
    func tornaPrima(_ id: UUID) -> String { tornati.append(id); conPrima.remove(id); return "Fatto: e' tornata la versione di prima." }
    func migliora(_ id: UUID, richiesta: String = "") async -> EsitoMigliora {
        migliorati.append((id, richiesta))
        if nienteDaMigliorare, richiesta.isEmpty { return .init(video: id, testo: "Da solo non trovo niente. Che cosa non ti piace?", chiede: true) }
        guard var p = projects.first(where: { $0.id == id }) else { return .init(video: id, testo: "Non lo trovo.") }
        if p.youtubeVideoId != nil { p.id = UUID(); p.youtubeVideoId = nil; p.videoFile = nil; p.tenuto = true; p.createdAt = Date() } else { conPrima.insert(id) }
        p.status = .draft; update(p)
        return .init(video: p.id, testo: "Ho cambiato solo questo:\n• una frase.", cambiato: true)
    }
    @Published var busy: String? = nil { didSet { if oldValue == nil, busy != nil { progress = 0 } } }      // come l'app vera
    @Published var autopilotRunning = false
    @Published var autopilotRiposa = false
    var working: Bool { busy != nil || autopilotRunning }
    var libero: Bool { busy == nil && (!autopilotRunning || autopilotRiposa) }
    var progress = 0.0, createFailure = "", senzaFonti: String?, senzaMotivo: Set<String> = [], ultimePagine: [LinkReader.Page] = [], provaAltroArgomento = false, autoUpload = true, quotaBlockedUntil: Date?
    var fullAuto = true, continuous = false, everyHours = 6, runningTask: Task<Void, Never>?, giroAutopilota = UUID()
    /// L'avviso a tutto schermo: quante volte si e' aperto e quante si e' chiuso senza che nessuno lo toccasse.
    var errorMessage: String? { didSet { if errorMessage != nil { avvisi += 1 } else if oldValue != nil { spariti += 1 } } }
    var avvisi = 0, spariti = 0, erroreChat: String?
    func avvisa(_ t: String) { if ContestoChat.conversazione == nil { errorMessage = t } else { erroreChat = t } }
    // per le prove
    var sentite: [UUID] = []
    func senti(_ id: UUID) async { sentite.append(id) }
    func avvisoScheda(_ id: UUID) -> String? { nil }
    var rotto = false, rompi: Set<String> = [], fallisci: Set<String> = [], senzaConferma: Set<String> = [], creati: [String] = [], caricati: [UUID] = [], mandati: [String] = [], registro: [String] = []
    var senzaRete = false, lentoCarico: UInt64 = 50, renderingDi: UUID?, giroSolo: UUID?
    var trattieni = false          // il video resta in corso finche' la prova non ha guardato: con un tempo fisso, su un Mac lento finiva prima
    var lento: UInt64 = 400, pilotaFinto = false, pilotaDa: UUID?? = nil, ritocca: ((inout VideoProject) -> Void)?, guide: [String] = [], testi: [String] = [], scelto: (String, String)?
    var titoliCaricati: [String] { caricati.compactMap { i in projects.first { $0.id == i }?.youtubeTitle } }
    let docs = FileManager.default.temporaryDirectory
    var videosDir: URL { docs.appendingPathComponent("Videos") }
    func videoURL(_ p: VideoProject) -> URL? { p.videoFile.map { videosDir.appendingPathComponent($0) } }
    /// Un video col suo file, come dopo un rendering.
    func girato(_ p: VideoProject) -> VideoProject {
        var q = p; q.status = .rendered; q.videoFile = "\(p.id).mp4"
        try? FileManager.default.createDirectory(at: videosDir, withIntermediateDirectories: true); try? Data("x".utf8).write(to: videoURL(q)!)
        return q
    }
    var vera: ((VideoProject) -> (visibilita: String, esce: Date?)?)?, puliti: [UUID] = []
    func visibilitaVera(_ p: VideoProject) async -> (visibilita: String, esce: Date?)? { vera?(p) }
    @discardableResult func pulisciLavoro(_ id: UUID) -> String? { puliti.append(id); return nil }
    func riprendiPulizia() {}
    var engine: (any LLMEngine)? { MotoreLibero(base: MLXEngine.shared) }
    var team: AgentTeam { AgentTeam(engine: engine) { [weak self] a, m in await MainActor.run { self?.log(a, m) } } }
    func save() {}
    nonisolated static func diary(_ s: String) {}
    func log(_ a: String, _ m: String) { registro.append("\(a): \(m)"); ChatStore.shared.passo(agente: a, m) }
    func channel(_ id: UUID) -> Channel? { channels.first { $0.id == id } }
    func update(_ p: VideoProject) { if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p } else { projects.insert(p, at: 0) } }
    func update(_ c: Channel) { if let i = channels.firstIndex(where: { $0.id == c.id }) { var n = c; n.custodisciPilota(prima: channels[i]); channels[i] = n } else { var n = c; n.custodisciPilota(prima: nil); n.decide = n.decide ?? .insieme; channels.append(n) } }
    func createProject(channel c: Channel, topic: String?, slot: Int = 0, kind: VideoKind? = nil, extraResearch: String = "", pagine: [LinkReader.Page] = [], guida: String = "", indicazioni: Indicazioni? = nil) async -> VideoProject? {
        createFailure = ""; provaAltroArgomento = false; creati.append(c.title)
        let s = ChatStore.shared.apri(.copione, "Scrivo", canale: c.id), t = topic ?? "senza argomento"; busy = "Scrivo"
        defer { busy = nil }
        // come scriviGiro: la porta si ferma finche' la persona non sceglie "vai avanti lo stesso"
        if senzaConferma.contains(t), !PortaUtente.shared.consuma(t) { ChatStore.shared.chiudi(s, ok: false); createFailure = "non trovo conferma"; PortaUtente.shared.ferma(.init(canale: c.id, domanda: t, testo: "Nelle fonti non trovo conferma. La frase piu' vicina: \"I topi mangiano semi.\""), pilota: autopilotRunning); avvisa(createFailure); return nil }
        ultimePagine = pagine
        if senzaMotivo.contains(t), pagine.isEmpty { ChatStore.shared.chiudi(s, ok: false); createFailure = "Non trovo il motivo: incolla qui il link o il testo."; senzaFonti = t; return nil }
        if fallisci.contains(t) { ChatStore.shared.chiudi(s, ok: false); createFailure = "Non ho trovato fatti."; provaAltroArgomento = true; return nil }
        try? await Task.sleep(nanoseconds: 50_000_000)
        guard !Task.isCancelled else { ChatStore.shared.chiudi(s, ok: false); createFailure = "fermato"; return nil }
        log("Sceneggiatore", "copione pronto")
        let abilita = ImparaStore.shared.perVideo(t), guida = guida + AbilitaAlLavoro.guida(abilita)   // gli stessi agganci dell'app vera
        var p = VideoProject(channelId: c.id, topic: topic ?? "x"); p.youtubeTitle = t; p.kind = kind ?? .short
        p.description = "Tutto su \(t.lowercased())."; p.shots = (1...5).map { Shot(narration: "\(t): cosa vera numero \($0) raccontata bene.") }; p.factsChecked = true
        ritocca?(&p); guide.append(guida); testi.append(extraResearch)
        let r = richieste(indicazioni, canale: c.id, argomento: t); r?.applica(&p)
        if ritocca == nil { await rifinisci(&p, team: team, canale: c, richieste: r) }
        await ImparaStore.shared.applica(abilita, a: &p, engine: engine) { _ in true }
        update(p); ChatStore.shared.chiudi(s, ok: true, progetto: p.id)
        return p
    }
    // il testo scritto dalla persona: la misura vera sta in Agents/Giro/TestoTuo.swift (prove in tools/prove/giro)
    var dalTesto: [(titolo: String, testo: String)] = []
    func misuraTesto(_ t: String) -> CopioneMio.Misura {
        // il prompt completo: si dicono solo le voci, e non si divide
        if let c = CopioneScene.leggi(t) { let s = c.testo.split(whereSeparator: \.isWhitespace).count * 2 / 5; return .init(secondi: s, corto: s < 20, lungo: s > 100) }
        let w = t.split(whereSeparator: \.isWhitespace), s = w.count * 2 / 5
        return .init(secondi: s, corto: s < 20, lungo: s > 50, parti: s > 50 ? [w.prefix(w.count / 2).joined(separator: " "), w.dropFirst(w.count / 2).joined(separator: " ")] : [])
    }
    func creaDalTesto(channel c: Channel, testo: String, titolo: String? = nil, conFoto: Bool = false) async -> VideoProject? {
        var p = VideoProject(channelId: c.id, topic: titolo ?? "x"); p.youtubeTitle = titolo ?? "x"; p.giro = true; p.factsChecked = false
        p.shots = ScriptParser.splitSentences(CopioneScene.leggi(testo)?.testo ?? testo).map { Shot(narration: $0) }
        dalTesto.append((titolo ?? "", testo)); update(p); return p
    }
    var inRendering: Task<Void, Never>?
    func fermaRendering() -> Bool { guard let t = inRendering, !t.isCancelled else { return false }; t.cancel(); return true }
    func presentaScheda(_ p: VideoProject, chat: ChatStore) async { chat.post("La scheda e' pronta", tasti: .init(.scheda, [.init("Senti la voce", TastiChat.senti, resta: true), .init("Fallo", TastiChat.fallo), .init("Apri il video", TastiChat.apri, resta: true)]), projectId: p.id); chat.mostraComponenti(p.id, store: self) }
    func figuraDisegno(_ id: UUID, _ frase: String) -> String? { "Giri/\(id.uuidString)/\(frase).jpg" }
    func togliDisegno(_ id: UUID, _ frase: String) async -> Bool { fattoAlVideo.append("togli " + frase); return true }
    func fotoNellaFrase(_ id: UUID, _ frase: String, _ d: Data, nome: String, credito: CreditoImmagine?) async -> String? { fattoAlVideo.append("foto \(frase) \(nome) \(credito?.licenza.nome ?? "mia")"); return d.count < 5 ? "Non si vede bene." : nil }
    func render(_ p: VideoProject) async {
        let t = Task { await rendi(p) }; inRendering = t
        await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }; inRendering = nil
    }
    /// Il telefono e' caldo: prima di cominciare si aspetta (AppStore.primaDelVideo).
    var scotta = false
    func rendi(_ p: VideoProject) async {
        if scotta { ChatStore.shared.lasciaCorrere(); while scotta, !Task.isCancelled { try? await Task.sleep(nanoseconds: 5_000_000) }; if Task.isCancelled { return } }
        let s = ChatStore.shared.apri(.rendering, "Video", canale: p.channelId, progetto: p.id)
        busy = "Faccio il video: \(p.youtubeTitle)"; progress = 0.43; defer { busy = nil }
        await MLXEngine.shared.turno.entraSempre(); defer { MLXEngine.shared.turno.esci() }
        try? await Task.sleep(nanoseconds: lento * 1_000_000)
        while trattieni, !Task.isCancelled { try? await Task.sleep(nanoseconds: 5_000_000) }
        let male = rotto || rompi.contains(p.topic), ok = !Task.isCancelled && !male
        var q = projects.first(where: { $0.id == p.id }) ?? p; do { q.lastError = male ? "si e' fermato" : nil; if ok { q = girato(q) } else { q.status = male ? .failed : .draft }; update(q) }
        ChatStore.shared.chiudi(s, ok: ok)
    }
    // le stesse righe di guardia dell'app
    func upload(_ p: VideoProject) async {
        if fermaPubblicazione(p) { return }
        if let u = quotaBlockedUntil, u > Date() { return }
        let uscita = conOrarioBuono(p).publishAt
        modifica(p.id) { $0.status = .uploading; $0.publishAt = uscita }
        do { try await Task.sleep(nanoseconds: lentoCarico * 1_000_000); if senzaRete { throw URLError(.notConnectedToInternet) } } catch {
            modifica(p.id) { $0.status = .rendered; $0.lastError = "\(error.localizedDescription)" }
            if projects.first(where: { $0.id == p.id })?.tenuto == true { tieni(p.id) }
            return
        }
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i].status = .uploaded; projects[i].youtubeVideoId = "yt\(caricati.count)" }; caricati.append(p.id)
    }
    static let hourFormatter = DateFormatter()
    // caricaDaSolo, uploadPending, refreshStats, runAutopilotVero, stopAutopilot, modifica, finisciPubblicazione e tolta sono quelle vere (app.sh)
    func runAutopilot(only: UUID? = nil) {
        guard pilotaFinto else { runAutopilotVero(only: only); return }
        autopilotRunning = true; pilotaDa = .some(ContestoChat.conversazione)
    }
    func manda(_ cosa: String, _ p: VideoProject, _ c: Channel, video: String, token: String) async throws -> Bool { mandati.append(cosa); return true }
    func finisciTutte() async {}
    func trending(for: Channel, force: Bool = false) async -> [YouTubeAPI.TopVideo] { [.init(id: "1", title: "I delfini piu' veloci", channel: "x", views: 12_000)] }
    func refreshBranding(_ c: Channel) async -> String {
        guard let m = try? await preparaTesti(c, descrizione: "Curiosita' vere sugli animali, spiegate semplici, ogni settimana. Guadagni sicuri garantiti!", parole: ["polpo", "mare"]) else { return "" }
        Gestione.shared.metti(m); return "ok"
    }
    func applyBanner(_ c: Channel, tagline: String? = nil) async -> (URL?, String) { (nil, "niente disegno su Linux") }
    func makeCalendar(_ c: Channel, days: Int) async -> String { "calendario di \(c.title)" }
    func nextKind(for: Channel) -> VideoKind { .short }; func writeChannelFolder(_ c: Channel) {}
    func newChannel(title: String, brief: String) -> Channel { let c = Channel(title: title); update(c); return c }
    func connectChannel(into: UUID?, istruisci: Bool = true) async { if let s = scelto, let i = into, var c = channel(i) { c.youtubeChannelId = s.0; c.title = s.1; update(c) } }
    func exportTrainingData(quiet: Bool) throws -> URL { docs }
    func memory(for c: Channel, projects: [VideoProject]) -> AgentTeam.AgentMemory { AgentTeam.AgentMemory(lessons: []) }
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
actor PromptCollector { private var r: [String: PromptRecord] = [:]; func add(_ a: String, _ x: PromptRecord) { r[a] = x }; func all() -> [String: PromptRecord] { r } }

// il banco vero (Render/LaboratorioBanco.swift) e' una pagina WebKit: qui risponde sempre no
struct BancoFinto: BancoLab {
    func apri() async throws { throw BancoFermo(motivo: "qui non c'e' il laboratorio") }
    func prova(_ r: RichiestaBanco) async -> EsitoBanco { EsitoBanco(ok: false) }
    func chiudi() async {}
}
extension Laboratorio {
    @MainActor static func dellApp(_ m: any LLMEngine) -> Laboratorio { Laboratorio(scrivi: { s, p, _ in try await m.complete(system: s, prompt: p) }, banco: BancoFinto()) }
    @MainActor static func perLaScena(_ r: RisultatoLab, _ p: Programmino) throws -> [String] { [] }
}

@MainActor enum DoveVive { static func adesso() -> String { "Tu giri sul telefono dell'utente." } }

// "fanne uno come quello del finestrino": la lettura vera sta in Agents/Giro/RaccoltaEsempi.swift (prove in tools/prove/giro)
extension ChatStore { func comeEsempio(_ t: String, store: AppStore) async -> Bool { false } }
