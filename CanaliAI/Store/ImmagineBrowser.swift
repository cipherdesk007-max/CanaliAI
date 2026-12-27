import Foundation

/// Dal browser al video: l'immagine che si ha davanti, controllata (Agents/ImmagineDalWeb.swift), entra fra quelle pronte per il prossimo video (MediaScena).
@MainActor
final class ImmagineBrowser {
    static let shared = ImmagineBrowser()
    /// L'ultima risposta di ogni conversazione: serve a "e' mia" e a "toglila".
    struct Aperta { var vista: ImmagineVista?; var messa: String?; var messaggio: UUID?; var quando = Date() }
    var aperte: [UUID: Aperta] = [:]
    var rete = ReteImmagini()
    /// Letta nel momento in cui la chiedi: se il messaggio aspetta in coda, la pagina intanto puo' cambiare o chiudersi.
    private var fissate: [UUID: [(testo: String, vista: Task<ImmagineVista?, Never>)]] = [:]

    func fissa(_ testo: String, in c: UUID) {
        let b = AgentBrowser.shared
        guard ImmagineDalWeb.ordine(testo).si, b.haPagina, (b.conversazione ?? c) == c else { return }
        fissate[c, default: []].append((testo, Task { await b.immagineVista() }))
    }
    func presa(_ testo: String, in c: UUID) -> Task<ImmagineVista?, Never>? {
        guard let i = fissate[c]?.firstIndex(where: { $0.testo == testo }) else { return nil }
        return fissate[c]?.remove(at: i).vista
    }
}

extension ChatStore {
    /// true = il messaggio riguardava l'immagine del browser. Senza una pagina aperta "usala nel video" resta quello di prima.
    func immagineDalBrowser(_ testo: String, store: AppStore) async -> Bool {
        let b = ImmagineBrowser.shared, c = ContestoChat.conversazione ?? Conversazione.generale
        if let a = b.aperte[c], Date().timeIntervalSince(a.quando) < 3600 {
            if let v = a.vista, let detto = ImmagineDalWeb.dichiarata(testo), !ImmagineDalWeb.ordine(testo).si {
                b.aperte[c] = nil
                await usaDichiarata(v, detto, alPostoDi: a.messa, store: store)
                return true
            }
            let no = testo.range(of: #"^\s*no(?: grazie)?[ .!]*$"#, options: [.regularExpression, .caseInsensitive]) != nil && ultimoDetto(c) == a.messaggio
            if no || ImmagineDalWeb.toglila(testo) {
                b.aperte[c] = nil
                if let f = a.messa { post(MediaScena.shared.togli(f) ? "Va bene, non la uso." : "Quella foto e' gia' in un video: per toglierla fammi rifare il video."); return true }
                if no { post("Va bene, non la uso."); return true }
            }
        }
        let o = ImmagineDalWeb.ordine(testo)
        guard o.si, let presa = b.presa(testo, in: c) else { return false }
        b.aperte[c] = nil
        guard let v = await presa.value, !v.src.isEmpty else { post("In questa pagina non vedo un'immagine abbastanza grande. Aprila o scorri finche' si vede bene, poi richiedimelo."); return true }
        if let detto = o.dichiarato { await usaDichiarata(v, detto, alPostoDi: nil, store: store); return true }

        let scheda = apri(.browser, "Controllo la licenza dell'immagine", link: v.pagina)
        let esito = await ImmagineDalWeb.esamina(v, rete: b.rete)
        guard !Task.isCancelled else { chiudi(scheda, ok: false); return true }
        var motivo = ImmagineDalWeb.Motivo.irraggiungibile
        switch esito {
        case .libera(let x):
            if let m = await scarica(x.file) {
                chiudi(scheda, ok: true, nota: x.credito.licenza.nome)
                metti(m, .init(file: m.anteprima, pagina: v.pagina, credito: x.credito), "La metto nel prossimo video che mi chiedi: \(ImmagineDalWeb.descrivi(x.credito)). Il credito lo scrivo io nella descrizione.", vista: nil, in: c)
                return true
            }
        case .no(let m): motivo = m
        }
        // licenza vietata o ignota: lo si dice, e se ne cerca una simile che si puo' usare
        var testo = ImmagineDalWeb.frase(motivo), messa: (ChatMedia, CreditoImmagine)?
        if Permessi.ora.internet {
            passo(scheda, "cerco un'immagine simile con licenza libera")
            if let x = await ImmagineDalWeb.simile(v, rete: b.rete), let m = await scarica(x.file) { messa = (m, x.credito) }
        }
        guard !Task.isCancelled else { chiudi(scheda, ok: false); return true }
        chiudi(scheda, ok: messa != nil, nota: messa == nil ? "licenza non adatta" : "trovata una simile libera")
        testo += messa.map { "\nAl suo posto metto nel prossimo video questa, che e' libera: \(ImmagineDalWeb.descrivi($0.1)). Se non ti piace scrivi \"toglila\"." } ?? " Una simile e libera non l'ho trovata."
        if motivo == .youtube { testo += "\nSe e' una foto tua mandamela dalla galleria." }
        else { testo += "\nSe e' tua scrivi \"e' mia\"; se chi l'ha fatta te lo ha permesso scrivi \"ho il permesso\"." }
        let vista = motivo == .youtube ? nil : v
        if let (m, k) = messa { metti(m, .init(file: m.anteprima, pagina: k.pagina, credito: k), testo, vista: vista, in: c) }
        else { post(testo); b.aperte[c] = .init(vista: vista, messaggio: messages.di(c).last { !$0.fromUser }?.id) }
        let scelte = (vista == nil ? [] : [TastiChat.Voce("E' mia", "e' mia"), .init("Ho il permesso", "ho il permesso")]) + (messa == nil ? [] : [.init("Toglila", "toglila")])
        tasti(.init(.immagine, scelte), su: b.aperte[c]?.messaggio)
        return true
    }

    /// L'ha detto l'utente, non la pagina: si usa quel file, e le sue parole restano scritte nel video e nel diario.
    private func usaDichiarata(_ v: ImmagineVista, _ detto: String, alPostoDi f: String?, store: AppStore) async {
        guard !ImmagineDalWeb.diYouTube(v) else { post(ImmagineDalWeb.frase(.youtube) + "\nSe e' una foto tua mandamela dalla galleria."); return }
        guard let u = ImmagineDalWeb.scaricabile(ImmagineDalWeb.vera(v.src)), let m = await scarica(u) else { post("Non riesco a scaricare quella foto da qui: mandamela dalla galleria."); return }
        if let f { _ = MediaScena.shared.togli(f) }
        AppStore.diary("Immagine dal browser: diritti dichiarati dall'utente (\"\(detto)\") per \(u.host ?? "")\(u.path)")
        metti(m, .init(file: m.anteprima, pagina: v.pagina, dichiarato: detto), "Va bene, la metto nel prossimo video che mi chiedi. La licenza non l'ho trovata io: resta scritto che me l'hai detto tu (\"\(detto)\").", vista: nil, in: ContestoChat.conversazione ?? Conversazione.generale)
    }

    private func scarica(_ u: URL) async -> ChatMedia? {
        guard let d = await ImmagineBrowser.shared.rete.prendi(u), !Task.isCancelled else { return nil }
        return await Task.detached(priority: .userInitiated) { try? MediaFiles.foto(d) }.value      // riscritta in JPEG: del file del sito restano solo i pixel
    }

    private func metti(_ m: ChatMedia, _ s: ImmagineScelta, _ testo: String, vista: ImmagineVista?, in c: UUID) {
        MediaScena.shared.aggiungi(m, s)
        post(testo)
        let i = messages.lastIndex { !$0.fromUser && $0.text == testo }
        if let i { messages[i].media = [m]; save() }        // si vede in chat, e la pulizia non la butta
        ImmagineBrowser.shared.aperte[c] = .init(vista: vista, messa: m.anteprima, messaggio: i.map { messages[$0].id })
    }
}
