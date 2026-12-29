import Foundation
// Attorno alle funzioni vere (vedi estrai.py): YouTube, chat e copertine finte.
struct TempoInPiu { init(_ s: String) {}; func fine() {} }
enum PrimoPiano { nonisolated(unsafe) static var vivaDietro = false; static var davanti = true }
struct GoogleAuth { static let shared = GoogleAuth(); func accessToken(for c: Channel) async throws -> String { "t" } }
// sul filo principale: due caricamenti insieme scrivevano lo stesso elenco da due fili, e ogni tanto la prova cadeva
@MainActor enum YouTubeAPI {
    static var caricati: [String] = [], secondi = 0.3, rotto = false
    static func upload(file: URL, project: VideoProject, channel: Channel, token: String, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        try await Task.sleep(nanoseconds: UInt64(secondi * 1e9))
        if rotto { throw URLError(.timedOut) }
        caricati.append(project.youtubeTitle); return "yt\(caricati.count)"
    }
}
enum YouTubeExtra { static func daFare(_ p: VideoProject, _ c: Channel) -> [String] { [] } }
actor MLXEngine { static let shared = MLXEngine(); let turno = Turno(); func cediAl3D() async { await turno.entraSempre() }; func fine3D() { turno.esci() } }
enum Scheda { case caricamento }
@MainActor final class ChatStore { static let shared = ChatStore(); func apri(_ t: Scheda, _ s: String, canale: UUID, progetto: UUID) -> UUID { UUID() }; var aperte: Set<UUID> = []; func aspettaRisposta(_ v: UUID) -> Bool { aperte.contains(v) }; func chiudi(_ u: UUID, ok: Bool, nota: String?) {} }
@MainActor final class AppStore {
    static let templateMessage = "", hourFormatter = DateFormatter()
    var projects: [VideoProject] = [], channels: [Channel] = [], busy: String?, progress = 0.0, errorMessage: String?, quotaBlockedUntil: Date?, avvisati: Set<UUID> = [], inCaricamento: Set<UUID> = []
    let docs = FileManager.default.temporaryDirectory
    var copertineSec = 1.0, preparaSec = 0.0
    static func nextQuotaReset() -> Date { Date() }
    static func nomeCartella(_ p: VideoProject) -> String { "x" }
    nonisolated static func diary(_ s: String) {}
    func log(_ a: String, _ m: String) {}
    func save() {}
    func tieni(_ id: UUID) { modifica(id) { $0.tenuto = true; $0.approvato = nil } }
    var ferma = false      // l'esito di Regia, deciso dalla prova
    func fermaPubblicazione(_ p: VideoProject) -> Bool { ferma }
    func decisioneTua(_ p: VideoProject) -> Bool { true }
    func conOrarioBuono(_ p: VideoProject) -> VideoProject { guard let q = p.publishAt, q < Date() else { return p }; var p = p; p.publishAt = Date().addingTimeInterval(7200); return p }
    func cleanStorage() {}; @discardableResult func pulisciLavoro(_ id: UUID) -> String? { nil }
    func finisciPubblicazione(_ id: UUID) async {}
    func primaDiCaricare(_ p: inout VideoProject, channel: Channel, cartello: Cartello) async { cartello.scrivi("Traduco"); try? await Task.sleep(nanoseconds: UInt64(preparaSec * 1e9)) }
    func channel(_ id: UUID) -> Channel? { channels.first { $0.id == id } }
    func videoURL(_ p: VideoProject) -> URL? { p.videoFile.map { docs.appendingPathComponent($0) } }
    private func faiCopertine(_ p: inout VideoProject, _ c: Channel) async { try? await Task.sleep(nanoseconds: UInt64(copertineSec * 1e9)) }
    private func doppia(_ p: inout VideoProject, _ c: Channel, _ cartello: Cartello) async { cartello.scrivi("Audio in inglese") }
    func scriviLingue(_ p: VideoProject, _ c: Channel) {}
    var cancellati: Set<UUID> = []
    // QUI LE FUNZIONI VERE
}
