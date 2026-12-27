import Foundation

/// Foto e video DELL'UTENTE dentro al video: prima la conferma scritta dei diritti, poi si montano nel prossimo video.
/// Quelle scelte nel browser arrivano da ImmagineBrowser.swift, gia' con la licenza controllata o dichiarate dall'utente.
@MainActor
final class MediaScena {
    static let shared = MediaScena()
    /// In attesa della conferma / confermati per il prossimo video.
    /// Ogni conversazione ha le sue: un "no" scritto altrove non c'entra, e le foto di un canale non finiscono in un altro.
    private(set) var attesa: [UUID: [ChatMedia]] = [:]
    private(set) var pronti: [UUID: [ChatMedia]] = [:]
    /// Da dove vengono, per quelle scelte nel browser.
    private var scelte: [UUID: [ImmagineScelta]] = [:]
    /// I file che servono ancora: la pulizia non li tocca, anche se la chat non li nomina piu'.
    var file: Set<String> { Set((Array(attesa.values.joined()) + Array(pronti.values.joined())).flatMap { [$0.anteprima] + $0.fotogrammi }) }
    var haPronti: Bool { !(pronti[qui] ?? []).isEmpty }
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

    func aggiungi(_ m: ChatMedia, _ s: ImmagineScelta) { pronti[qui, default: []].append(m); scelte[qui, default: []].append(s) }
    /// false = non c'e' piu' (gia' usata in un video).
    func togli(_ file: String) -> Bool {
        guard let i = pronti[qui]?.firstIndex(where: { $0.anteprima == file }) else { return false }
        pronti[qui]?.remove(at: i); scelte[qui]?.removeAll { $0.file == file }
        return true
    }

    func chiedi(_ m: [ChatMedia]) { attesa[qui] = m }
    /// nil = il messaggio non riguarda le immagini.
    func rispondi(_ testo: String) -> String? {
        guard let mie = attesa[qui], let r = Self.risposta(testo) else { return nil }
        attesa[qui] = nil
        guard r == .si else { return "Va bene, non li uso." }
        pronti[qui, default: []] += mie
        for m in mie where !m.video {      // confermate tue: entrano nella libreria dello Studio, senza copiarle
            var s = Studio.vivo
            s.registra(.init(tipo: .foto, nome: "Foto tua \(m.id.uuidString.prefix(6))", altrove: m.anteprima, origine: "utente", licenza: "tua", parole: ["foto", "tua"]))
        }
        AppStore.diary("Diritti confermati dall'utente per \(mie.count) allegati")
        return "Grazie, confermato. Li metto nel prossimo video che mi chiedi: dimmi cosa faccio."
    }

    /// "...e usa la foto gatto nero": una foto tua gia' nella libreria dello Studio, con i diritti confermati quando l'hai aggiunta.
    /// Torna la frase senza quel pezzo (se no "usa la foto" finirebbe nell'argomento) e cosa dire. nil = non parla delle foto dello Studio.
    func dalloStudio(_ testo: String) -> (testo: String, avviso: String?)? {
        guard let r = testo.range(of: #"(?:\s*[,;]?\s+e\s+|[,;]\s*|\s+|^)(?:us(?:a|ando|aci)|mett(?:i|ici|endo)|inserisci|monta|aggiungi|con)(?:\s+(?:anche|la|le|una|mia|mie|quella|l')){0,3}\s*(?:foto|immagin[ei])\b"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        var s = Studio.vivo
        let v = s.nominate(String(testo[r.upperBound...]), .foto).prefix(4)
        // il pezzo finisce con l'ultima parola del nome, o con "studio"
        let nomi = v.reduce(into: Studio.radici("studio")) { $0.formUnion(Studio.radici($1.nome)) }
        var fine = r.upperBound
for w in testo[r.upperBound...].split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            if !Studio.radici(String(w)).isDisjoint(with: nomi) { fine = w.endIndex } else if w.count > 2, fine > r.upperBound, !["dello", "della", "dal", "dallo"].contains(w.lowercased()) { break }
        }
        guard !v.isEmpty || testo[r.upperBound..<fine].lowercased().contains("studio") else { return nil }
        let resto = (testo[..<r.lowerBound] + " " + testo[fine...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else {
            let ci = s.voci.filter { $0.tipo == .foto && $0.origine == "utente" }.prefix(6).map(\.nome)
            return (resto, "Nello Studio non trovo quella foto: non la uso. " + (ci.isEmpty ? "Foto tue li' non ce ne sono ancora." : "Ci sono: \(ci.joined(separator: ", "))."))
        }
        pronti[qui] = v.map { v in let f = v.altrove ?? "Studio/Libreria/" + (v.file ?? ""); return ChatMedia(video: false, anteprima: f, fotogrammi: [f]) }
        for x in v { s.usata(x.id) }
        let quali = v.map(\.nome).joined(separator: ", ")
        return (resto, resto.isEmpty ? "Va bene: metto \(quali) nel prossimo video che mi chiedi." : "Metto nel video la tua foto dello Studio: \(quali).")
    }

    /// Li distribuisce nelle scene centrali (mai la prima e l'ultima). true = ha cambiato il progetto.
    func monta(_ p: inout VideoProject) -> Bool {
        guard let mie = pronti.removeValue(forKey: qui) else { return false }
        let da = scelte.removeValue(forKey: qui) ?? []
        guard Self.distribuisci(mie.map { $0.video ? $0.fotogrammi : [$0.anteprima] }, in: &p) else { return false }
        let usati = Set(p.shots.flatMap { $0.media ?? [] }), sue = da.filter { usati.contains($0.file) }
        if !sue.isEmpty { p.dalWeb = sue }      // il credito entra nella descrizione prima del rendering e di nuovo al caricamento (VideoProject.daCitare)
        return true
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
                guard f.hasPrefix("Esempi/") || f.hasPrefix("Studio/Libreria/foto/"), !f.contains(".."), let d = try? Data(contentsOf: MediaFiles.url(f)), d.count < 4_000_000 else { return nil }
                return "data:image/jpeg;base64," + d.base64EncodedString()
            }
            if !dati.isEmpty { spec.shots[i].media = dati }
        }
    }
}
