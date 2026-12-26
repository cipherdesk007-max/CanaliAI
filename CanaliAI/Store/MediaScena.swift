import Foundation

/// Foto e video DELL'UTENTE dentro al video: prima la conferma scritta dei diritti, poi si montano nel prossimo video.
/// L'app non cerca e non scarica mai immagini di altri.
@MainActor
final class MediaScena {
    static let shared = MediaScena()
    /// In attesa della conferma / confermati per il prossimo video.
    /// Ogni conversazione ha le sue: un "no" scritto altrove non c'entra, e le foto di un canale non finiscono in un altro.
    private(set) var attesa: [UUID: [ChatMedia]] = [:]
    private(set) var pronti: [UUID: [ChatMedia]] = [:]
    private var qui: UUID { ContestoChat.conversazione ?? Conversazione.generale }

    static let domanda = "Per metterli nel video devo sapere una cosa: li hai fatti tu, oppure hai il permesso di chi li ha fatti (e di chi si vede)? Rispondi \"ho i diritti\" per confermare, oppure \"no\" e non li uso. Immagini prese da internet, film o video di altri non vanno bene: possono portare reclami."

    /// "usale nel video", "mettilo nella scena"
    nonisolated static func vuole(_ testo: String) -> Bool {
        ScriptParser.find(#"\b(?:usa(?:l[aeio]|re)?|mett\w*|inseri\w*|monta\w*|aggiung\w*)\b.*\b(?:video|short|scen[ae]|storia|duello)\b"#, in: ScriptParser.fold(testo)) != nil
    }
    enum Risposta { case si, no }
    /// La conferma deve essere esplicita: un "ok" non basta.
    nonisolated static func risposta(_ testo: String) -> Risposta? {
        let f = ScriptParser.fold(testo)
        if ScriptParser.find(#"^\s*no\b|\bnon (?:ho|li|le|sono|usar\w*)\b|\bpres[ei] da\b|\bscaricat\w*\b"#, in: f) != nil { return .no }
        return ScriptParser.find(#"\b(?:ho|abbiamo|confermo) (?:i|tutti i) diritti\b|\bho (?:il|avuto il) permesso\b|\bl[ei] ho fatt[ei] io\b"#, in: f) != nil ? .si : nil
    }

    func chiedi(_ m: [ChatMedia]) { attesa[qui] = m }
    /// nil = il messaggio non riguarda le immagini.
    func rispondi(_ testo: String) -> String? {
        guard let mie = attesa[qui], let r = Self.risposta(testo) else { return nil }
        attesa[qui] = nil
        guard r == .si else { return "Va bene, non li uso." }
        pronti[qui] = mie
        for m in mie where !m.video {      // confermate tue: entrano nella libreria dello Studio, senza copiarle
            var s = Studio.vivo
            s.registra(.init(tipo: .foto, nome: "Foto tua \(m.id.uuidString.prefix(6))", altrove: m.anteprima, origine: "utente", licenza: "tua", parole: ["foto", "tua"]))
        }
        AppStore.diary("Diritti confermati dall'utente per \(mie.count) allegati")
        return "Grazie, confermato. Li metto nel prossimo video che mi chiedi: dimmi cosa faccio."
    }

    /// Li distribuisce nelle scene centrali (mai la prima e l'ultima). true = ha cambiato il progetto.
    func monta(_ p: inout VideoProject) -> Bool {
        guard let mie = pronti.removeValue(forKey: qui) else { return false }
        return Self.distribuisci(mie.map { $0.video ? $0.fotogrammi : [$0.anteprima] }, in: &p)
    }
    nonisolated static func distribuisci(_ media: [[String]], in p: inout VideoProject) -> Bool {
        let posti = Array(p.shots.indices.dropFirst().dropLast())
        guard !posti.isEmpty, !media.isEmpty else { return false }
        let m = Array(media.prefix(max(1, (posti.count + 1) / 2)))
        for (i, file) in m.enumerated() {
            let k = posti[i * posti.count / m.count]
            p.shots[k].media = file
            p.shots[k].duel = nil   // niente suoni di colpi sotto una foto
        }
        return true
    }

    /// Legge i file e li mette nello spec come data URL: la pagina 3D non apre mai indirizzi esterni.
    nonisolated static func riempi(_ spec: inout SceneSpec, _ p: VideoProject) {
        for (i, s) in p.shots.enumerated() where i < spec.shots.count {
            guard let m = s.media else { continue }
            let dati = m.prefix(6).compactMap { f -> String? in
                guard f.hasPrefix("Esempi/"), !f.contains(".."), let d = try? Data(contentsOf: MediaFiles.url(f)), d.count < 4_000_000 else { return nil }
                return "data:image/jpeg;base64," + d.base64EncodedString()
            }
            if !dati.isEmpty { spec.shots[i].media = dati }
        }
    }
}
