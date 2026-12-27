import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(Photos)
import Photos
#endif

/// Un tasto solo: cosa manca per pubblicare e "completa quello che manca". Non carica mai niente: quello resta a fermaPubblicazione e al tuo si'.
@MainActor
extension AppStore {
    func pronto(_ id: UUID) -> [ProntoPubblicare.Voce] {
        guard let p = projects.first(where: { $0.id == id }), let c = channel(p.channelId) else { return [] }
        func esiste(_ u: URL?) -> Bool { u.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
        return ProntoPubblicare.controlla(p, canale: c, .init(fileVideo: esiste(videoURL(p)), fileCopertina: esiste(p.thumbnailFile.map { videosDir.appendingPathComponent($0) }), hashtag: hashtagVoluti(c.id)))
    }

    /// Riempie solo le righe che mancano; titolo e testi a posto (anche scritti da te) non si toccano. `video`: false = non fa partire il video, che e' lungo.
    @discardableResult func completa(_ id: UUID, video: Bool = true) async -> String {
        guard let p = projects.first(where: { $0.id == id }), let c = channel(p.channelId) else { return "Non trovo piu' questo video." }
        guard p.youtubeVideoId == nil else { return "E' gia' su YouTube." }
        guard busy == nil else { return "Sto finendo un altro lavoro: riprova fra poco." }
        await completaTesti(p, c)
        var manca = Set(ProntoPubblicare.daFare(pronto(id)).map(\.cosa))
        if video, manca.contains(.video), let q = projects.first(where: { $0.id == id }) { await render(q) }
        manca = Set(ProntoPubblicare.daFare(pronto(id)).map(\.cosa))
        if manca.contains(.copertina) { await rifaiCopertine(id) }
        // con i tempi veri della voce si possono scrivere i capitoli
        if manca.contains(.descrizione), let q = projects.first(where: { $0.id == id }), q.isLong { modifica(id) { $0.description = RuleBook.withChapters(q) } }
        return ProntoPubblicare.riassunto(pronto(id))
    }
    private func completaTesti(_ p: VideoProject, _ c: Channel) async {
        let manca = Set(ProntoPubblicare.daFare(pronto(p.id)).map(\.cosa))
        guard !manca.isDisjoint(with: [.titolo, .descrizione, .hashtag, .orario]) else { return }
        let studio = c.isConnected ? await studiaTendenze(c) : nil
        guard let ora = projects.first(where: { $0.id == p.id }) else { return }
        var nuovo = ora
        _ = scriviTesti(&nuovo, canale: c, studio: studio)
        RegoleVive.di(c.id).segni(&nuovo)
        if !manca.contains(.descrizione), manca.contains(.hashtag) {       // il testo resta il tuo, cambia solo la riga degli hashtag
            var solo = ora
            HashtagMigliori.metti(&solo, canale: c, studio: studio, massimo: hashtagVoluti(c.id) ?? 0)
            RegoleVive.di(c.id).segni(&solo)
            nuovo.description = solo.description
        }
        let slot = ScheduleStudy.nextSlot(channel: c, long: ora.isLong, all: projects.filter { $0.id != p.id })
        modifica(p.id) {
            if manca.contains(.titolo) { $0.youtubeTitle = nuovo.youtubeTitle }
            if manca.contains(.descrizione) || manca.contains(.hashtag) { $0.description = nuovo.description }
            if manca.contains(.descrizione) { $0.tags = nuovo.tags }
            if manca.contains(.orario) { $0.publishAt = slot }
        }
    }

    // MARK: un suono di YouTube, messo a mano

    enum SuonoNo: LocalizedError {
        case file, permesso, occupata, voce(String)
        var errorDescription: String? {
            switch self {
            case .file: "Prima serve il video finito: tocca Fallo."
            case .permesso: "Non ho il permesso di salvare nel rullino: accendilo in Impostazioni > YT Manager AI > Foto."
            case .occupata: "Sto finendo un altro lavoro: riprova fra poco."
            case .voce(let s): "Non riesco a fare la versione con la sola voce: \(s)."
            }
        }
    }

    /// Salva il video nel rullino, copia titolo e descrizione e lo segna "lo tengo" (l'autopilota non lo carica una seconda volta).
    /// Restituisce i passi da mostrare; poi il tasto chiama `apriYouTube()`.
    func preparaPerSuono(_ id: UUID, soloVoce: Bool = false) async throws -> [String] {
        guard let p = projects.first(where: { $0.id == id }), let c = channel(p.channelId), let intero = videoURL(p), FileManager.default.fileExists(atPath: intero.path) else { throw SuonoNo.file }
        var u = intero, provvisorio: URL?
        defer { if let provvisorio { try? FileManager.default.removeItem(at: provvisorio) } }
        if soloVoce { u = try await versioneSoloVoce(p, c, intero); provvisorio = u }
        try await Self.nelRullino(u)
        #if canImport(UIKit)
        UIPasteboard.general.string = SuonoConsigliato.daIncollare(p, canale: c)
        #endif
        if p.youtubeVideoId == nil { tieni(id) }
        log("Editore", "\"\(p.youtubeTitle)\" salvato nel rullino\(soloVoce ? " con la sola voce" : ""): il suono lo scegli tu in YouTube")
        return SuonoConsigliato.passi(p, soloVoce: soloVoce)
    }

    /// Rifa' solo l'audio (voce sulle stesse scene, senza musica ed effetti) e lo mette sulle immagini gia' fatte: niente 3D.
    private func versioneSoloVoce(_ p: VideoProject, _ c: Channel, _ video: URL) async throws -> URL {
        #if os(iOS)
        guard busy == nil else { throw SuonoNo.occupata }
        let cartello = Cartello(self)
        cartello.scrivi("Preparo la versione con la sola voce")
        defer { cartello.togli() }
        await MLXEngine.shared.cediAl3D()
        defer { Task { await MLXEngine.shared.fine3D() } }
        var q = narrationRequest(p, channel: c)
        q.music = false
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("solo-voce-\(p.id.uuidString)")
        let m4a = base.appendingPathExtension("m4a"), voce = base.appendingPathExtension("voce.mp4"), out = base.appendingPathExtension("mp4")
        defer { for f in [m4a, voce] { try? FileManager.default.removeItem(at: f) } }
        do {
            try await Doppiaggio.fai(q, durate: p.shots.map(\.duration), firma: nil, to: m4a)
            try? FileManager.default.removeItem(at: voce)
            try FileManager.default.moveItem(at: m4a, to: voce)       // Muxer scrive il suo .m4a accanto: il nome non deve essere lo stesso
            try await Muxer.mux(video: video, narration: voce, to: out)
        } catch is CancellationError { throw CancellationError() } catch { throw SuonoNo.voce(error.localizedDescription) }
        return out
        #else
        throw SuonoNo.voce("si fa sul telefono")
        #endif
    }

    nonisolated private static func nelRullino(_ u: URL) async throws {
        #if canImport(Photos)
        let s = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard s == .authorized || s == .limited else { throw SuonoNo.permesso }
        try await PHPhotoLibrary.shared().performChanges { _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: u) }
        #endif
    }

    /// L'app di YouTube; se non c'e', il sito.
    func apriYouTube() {
        #if os(iOS)
        guard let app = URL(string: "youtube://"), let sito = URL(string: "https://www.youtube.com") else { return }
        UIApplication.shared.open(app, options: [:]) { ok in if !ok { UIApplication.shared.open(sito) } }
        #endif
    }
}
