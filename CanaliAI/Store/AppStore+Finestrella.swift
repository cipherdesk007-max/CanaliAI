import Foundation

/// Con la finestrella aperta e la scheda grafica negata: quali lavori pronti si possono fare intanto.
/// Solo caricamenti che l'autopilota farebbe comunque, uguali, piu' tardi: di un ALTRO canale (in quello al lavoro cambierebbero ordine e orari di uscita),
/// con copertina e lingue gia' fatte (se no partirebbero senza).
extension AppStore {
    func daAnticipare() -> (id: UUID, frase: String)? {
        guard autopilotRunning, autoUpload, quotaBlockedUntil.map({ $0 < Date() }) ?? true, let mio = canaleAlLavoro else { return nil }
        let passi = [OrdineFurbo.Passo(id: "adesso", usaGPU: true)] + projects.filter { $0.status == .rendered && $0.youtubeVideoId == nil && $0.videoFile != nil }.reversed().map { p in
            let c = channel(p.channelId), entra = c.map { $0.isConnected && $0.autopilot && (giroSolo == nil || giroSolo == $0.id) } ?? false
            return OrdineFurbo.Passo(id: p.id.uuidString, usaGPU: false, pronto: entra && !inCaricamento.contains(p.id) && !Finestrella.provati.contains(p.id),
                                     indipendente: p.channelId != mio && p.copertina?.proposte.isEmpty == false && c.map { Traduttore.mancanti(p, $0).isEmpty } ?? false)
        }
        guard let s = OrdineFurbo.prossimo(passi, gpu: PrimoPiano.puo(.modello) || PrimoPiano.puo(.pagina)), let id = UUID(uuidString: s.id), let p = projects.first(where: { $0.id == id }) else { return nil }
        Finestrella.provati.insert(id)       // una volta sola per apertura dell'app: se non va, ci pensa il giro normale
        return caricaDaSolo(p) ? (id, "Carico un video gia' pronto") : nil
    }
    func anticipa(_ id: UUID) async {
        guard let p = projects.first(where: { $0.id == id }), p.status == .rendered, p.youtubeVideoId == nil else { return }
        log("Autopilota", "la scheda grafica e' ferma: intanto carico \"\(p.youtubeTitle)\"")
        await upload(p)
    }
    /// Il canale del lavoro in corso; nil = non si sa, e allora non si anticipa niente.
    private var canaleAlLavoro: UUID? {
        if let p = projects.first(where: { $0.status == .rendering }) { return p.channelId }
        let id = ChatStore.shared.messages.last { $0.attivita?.stato == .inCorso && $0.attivita?.progetto != nil }?.attivita?.progetto
        return id.flatMap { x in projects.first { $0.id == x } }?.channelId
    }
}
extension Finestrella { static var provati: Set<UUID> = [] }
