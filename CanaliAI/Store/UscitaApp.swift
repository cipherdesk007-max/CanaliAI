import AVFoundation
import Foundation

/// La parte dell'app vera dietro a UscitaChat e PuliziaVideo: file, YouTube, lavori aperti.
extension AppStore {
    /// Cartella di lavoro di un video: quello che si scarica per farlo va qui (UNIONE con v3-qualita: CassettoImmagini(cartella: puliziaVideo.cartella(id)) al posto di .standard, se no qui non c'e' niente da togliere).
    var puliziaVideo: PuliziaVideo {
        PuliziaVideo(videos: videosDir, lavoro: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("LavoroVideo", isDirectory: true))
    }
    private static let daPulire = "lavoroDaPulire"
    private var inSospeso: [String] {
        get { UserDefaults.standard.stringArray(forKey: Self.daPulire) ?? [] }
        set { UserDefaults.standard.set(newValue.isEmpty ? nil : Array(newValue.suffix(200)), forKey: Self.daPulire) }
    }

    /// I file nominati dalle scene (foto e filmati scelti per il video): finche' il video non e' su YouTube si puo' ancora correggere e rigirare.
    static func usati(_ p: VideoProject, in cartella: [String]) -> Set<String> {
        guard p.status != .uploaded, let d = try? JSONEncoder().encode(p.shots) else { return [] }
        let s = String(decoding: d, as: UTF8.self)
        return Set(cartella.filter { s.contains("\"\($0)\"") })
    }

    /// Toglie i file di lavoro di un video finito. nil = niente da dire; se adesso non si puo', ci riprova dopo.
    @discardableResult func pulisciLavoro(_ id: UUID) -> String? {
        guard let p = projects.first(where: { $0.id == id }) else { return nil }
        var s = PuliziaVideo.Stato()
        s.finito = [.rendered, .uploaded].contains(p.status)
        s.file = videoURL(p)
        // `isPlayable` legge solo l'inizio del file: basta a dire che il video si apre
        s.leggibile = s.file.map { FileManager.default.fileExists(atPath: $0.path) && AVURLAsset(url: $0).isPlayable } ?? false
        s.inCaricamento = p.status == .uploading || ChatStore.shared.caricamenti[id] != nil
        s.alMac = (UserDefaults.standard.dictionary(forKey: "macStudio.aperti") ?? [:])[id.uuidString] != nil
        s.inCorrezione = busy != nil && ChatStore.shared.messages.suffix(80).contains { $0.attivita?.stato == .inCorso && $0.attivita?.progetto == id }
        let x = puliziaVideo, e = x.pulisci(id, s, tieni: Self.usati(p, in: x.nomi(id)))
        if e.perche != nil || e.rimasti > 0 { inSospeso = inSospeso.filter { $0 != id.uuidString } + [id.uuidString] } else { inSospeso.removeAll { $0 == id.uuidString } }
        if e.byte > 0 { log("Spazio", "video finito: tolti \(e.file) file di lavoro (\(PuliziaVideo.leggibile(e.byte)))") }
        return PuliziaVideo.dillo(e)
    }
    /// All'avvio e dopo ogni caricamento: quello che era rimasto a meta' o che allora non si poteva togliere.
    func riprendiPulizia() {
        guard busy == nil else { return }
        // l'elenco dei video si crede solo se non e' vuoto: se il file non si e' letto non si cancella niente
        _ = puliziaVideo.finisci(video: Set(projects.map(\.id)), elencoLetto: !projects.isEmpty)
        inSospeso.compactMap { UUID(uuidString: $0) }.forEach { pulisciLavoro($0) }
    }

    /// Com'e' davvero il video su YouTube: visibilita' e data di uscita (videos.list, 1 unita'). nil = non si e' potuto leggere.
    func visibilitaVera(_ p: VideoProject) async -> (visibilita: String, esce: Date?)? {
        guard let id = p.youtubeVideoId, let c = channel(p.channelId), let t = try? await GoogleAuth.shared.accessToken(for: c) else { return nil }
        return try? await YouTubeExtra.visibilita(id, token: t)
    }
}

extension AgentBrowser {
    /// Guarda l'esempio e, se c'e', fa dire al modello con vista che tipo di immagini sono. Restituisce solo misure e note: le immagini finiscono qui.
    func guardaPerRifare(_ id: String, titolo: String, short: Bool, store: AppStore) async -> (Visione, String?) {
        let g = await guardaVideo(id, titolo: titolo, short: short, store: store)
        if !Task.isCancelled, !g.immagini.isEmpty, !g.occhi.tuttoNero {
            notice = "Ho finito di guardarlo, adesso ci penso un attimo."
            if let r = try? await MLXEngine.shared.look(immagini: g.immagini.map(\.img), prompt: Occhiata.domanda(g.immagini.count)) {
                for (i, n) in Occhiata.note(r, quante: g.immagini.count) { g.occhi.nota(n, t: g.immagini[i].t) }
            }
            notice = nil
        }
        g.immagini = []
        return (g.visione, g.problema)
    }
}
