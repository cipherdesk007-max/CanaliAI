import Combine
import Foundation

/// La regia della chat: conversazioni, coda dei messaggi, Stop e schede dei lavori.
/// Un messaggio alla volta (`corrente`); gli altri aspettano in `coda`, si vedono e si possono togliere. I comandi semplici
/// (stato, ferma, pubblica...) rispondono subito, senza il modello, anche durante un rendering.
extension ChatStore {
    private var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-conversazioni.json") }

    // MARK: conversazioni

    func leggiConversazioni() {
        if let d = try? Data(contentsOf: file), let a = try? JSONDecoder().decode(ArchivioConversazioni.self, from: d) {
            conversazioni = a.conversazioni
            coda = a.coda ?? []
            codaInPausa = !coda.isEmpty   // l'app si era chiusa: si riprende solo se lo dice l'utente
        }
        if !conversazioni.contains(where: \.eGenerale) { conversazioni.insert(Conversazione(id: Conversazione.generale, titolo: "Generale", letta: Date()), at: 0) }
        if !conversazioni.contains(where: { $0.id == aperta }) { aperta = Conversazione.generale }
    }

    func salvaConversazioni() {
        if let d = try? JSONEncoder().encode(ArchivioConversazioni(conversazioni: conversazioni, coda: coda)) { try? d.write(to: file, options: .atomic) }
    }

    /// Una volta: da qui la chat segue canali e lavori dell'app.
    func collega(_ store: AppStore) {
        guard negozio !== store else { return }
        negozio = store
        allinea(store.channels)
        LavoriStore.shared.collega(self, store)
        store.riprendiPulizia()
        ascolti = [
            store.$channels.sink { [weak self] c in Task { @MainActor in self?.allinea(c) } },
            // @Published avvisa prima di cambiare: si guarda un attimo dopo
            store.$busy.sink { [weak self] _ in Task { @MainActor in self?.avanti() } },
            store.$autopilotRunning.sink { [weak self] _ in Task { @MainActor in self?.avanti() } },
            store.$autopilotRiposa.sink { [weak self] _ in Task { @MainActor in self?.avanti() } },
        ]
    }

    private func allinea(_ canali: [Channel]) {
        let nuove = conversazioni.allineate(canali: canali.map { ($0.id, $0.title) })
        guard nuove != conversazioni else { return }
        conversazioni = nuove
        // canale eliminato: quello che aspettava per lui non si fa piu'
        let morte = Set(nuove.filter { $0.archiviata != nil }.map(\.id))
        coda.removeAll { morte.contains($0.conversazione) }
        salvaConversazioni()
    }

    func conversazione(_ id: UUID) -> Conversazione? { conversazioni.first { $0.id == id } }

    func apriConversazione(_ id: UUID) {
        segnaLetta(aperta)
        aperta = id
        segnaLetta(id)
        UserDefaults.standard.set(id.uuidString, forKey: "chatAperta")
        salvaConversazioni()
    }

    private func segnaLetta(_ id: UUID) {
        if let i = conversazioni.firstIndex(where: { $0.id == id }) { conversazioni[i].letta = Date() }
    }

    func nonLetti(_ c: Conversazione) -> Int {
        guard c.id != aperta, let letta = c.letta else { return 0 }
        return messages.di(c.id).filter { !$0.fromUser && $0.date > letta }.count
    }

    /// Il canale della conversazione in cui si lavora (o quello che l'utente ha nominato). nil nella generale.
    func canaleDellaChat(detto: String, store: AppStore) -> Channel? {
        Smistamento.canale(ContestoChat.conversazione, detto: detto, canali: store.channels.map { ($0.id, $0.title) }).flatMap { store.channel($0) }
    }

    /// Lo stato dell'app per il modello: nella chat di un canale solo quel canale, con quello che ha gia' imparato.
    func statoPerIlModello(_ store: AppStore) -> String {
        guard let c = ContestoChat.conversazione.flatMap({ store.channel($0) }) else { return store.chatState() }
        var s = store.chatState(solo: c.id)
        s += "\nQuesta e' la conversazione del canale \"\(c.title)\": quello che chiede l'utente vale per questo canale. Parla di: \(c.niche.prefix(160)). Tono: \(c.tone.prefix(80))."
        if !c.lessons.isEmpty { s += "\nHai imparato: " + c.lessons.suffix(4).map { "- \($0.prefix(140))" }.joined(separator: " ") }
        return s
    }

    /// La risposta a "stato", senza modello.
    func statoBreve(_ store: AppStore) -> String {
        var s = store.chatState(solo: ContestoChat.conversazione.flatMap { store.channel($0)?.id })
        if store.busy != nil, store.progress > 0 { s = s.replacingOccurrences(of: "\n", with: " (\(Int(store.progress * 100))%)\n", range: s.range(of: "\n")) }
        if !coda.isEmpty { s += "\nIn attesa: " + coda.prefix(5).map { "\"\($0.testo.prefix(60))\"" }.joined(separator: ", ") + (codaInPausa ? " (coda in pausa)" : "") }
        return s
    }

    // MARK: coda

    /// Il messaggio a cui si sta rispondendo in questa conversazione.
    var inMano: InAttesa? { corrente.flatMap { $0.conversazione == (ContestoChat.conversazione ?? Conversazione.generale) ? $0 : nil } }

    func send(_ raw: String, store: AppStore) async { invia(raw, store: store) }

    /// Tutto quello che scrive l'utente passa da qui. Si puo' sempre: se l'app lavora, il messaggio aspetta in coda.
    func invia(_ raw: String, media: [ChatMedia] = [], canale: UUID? = nil, in conv: UUID? = nil, store: AppStore) {
        let testo = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !testo.isEmpty || !media.isEmpty else { return }
        collega(store)
        let c = conv ?? ContestoChat.conversazione ?? aperta
        guard conversazione(c)?.archiviata == nil else { return }
        if media.isEmpty {
            // "pubblica" con la domanda aperta risponde a quella: quel video, adesso. "L'ultimo", o un video nuovo in lavorazione qui, no
            if ComandoVeloce.leggi(testo) == .pubblica, !testo.lowercased().contains("ultimo"), let m = uscitaAperta(c, store: store),
               Smistamento.pubblicaAspetta(inCorso: corrente, coda: coda, conversazione: c).nuovoDopo == nil {
                scrivi(testo, in: c)
                Task { await ContestoChat.$conversazione.withValue(c) { await scegliUscita(.adesso, m.id, store: store) } }
                return
            }
            if let v = ComandoVeloce.leggi(testo), lascia(v, testo, in: c, store: store) { return }
            if let v = ComandoVeloce.leggi(testo) { ContestoChat.$conversazione.withValue(c) { veloce(v, testo, store: store) }; return }
            let b = AgentBrowser.shared
            if b.acting || b.inCompito, (b.conversazione ?? c) == c, b.istruzione(testo) { scrivi(testo, in: c); return }
        }
        // foto e video usano lo stesso posto dei lavori dell'app: servono tutti fermi
        coda.append(InAttesa(conversazione: c, testo: testo, media: media.isEmpty ? nil : media, canale: canale, tuttoLibero: media.isEmpty ? nil : true))
        codaInPausa = false
        salvaConversazioni()
        avanti()
    }

    /// "annulla" o "basta" quando l'ultima cosa detta qui e' una proposta su YouTube: si chiude quella. Se invece c'e' un lavoro in corso
    /// si ferma il lavoro, come sempre.
    private func lascia(_ v: ComandoVeloce, _ testo: String, in c: UUID, store: AppStore) -> Bool {
        let b = AgentBrowser.shared
        guard v == .ferma(.risposta) || v == .ferma(.tutto), corrente == nil, !b.acting, !b.inCompito else { return false }
        let libera = store.busy == nil && !store.autopilotRunning && caricamenti.isEmpty && coda.isEmpty
        guard libera || v == .ferma(.risposta) && testo.lowercased().hasPrefix("annulla"), LavoriStore.shared.inAttesa(c) != nil else { return false }
        scrivi(testo, in: c)
        LavoriStore.shared.annullaDallaChat(c)
        return true
    }

    private func scrivi(_ testo: String, media: [ChatMedia]? = nil, in c: UUID) {
        var m = ChatMessage(fromUser: true, text: testo)
        m.conversazione = c
        m.media = media
        messages.append(m)
        save()
    }

    /// Parte il prossimo messaggio, se si puo'. Si richiama ogni volta che qualcosa finisce.
    func avanti() {
        guard corrente == nil, let store = negozio,
              let i = Smistamento.prossimo(coda, inPausa: codaInPausa, libera: store.busy == nil, tuttoLibero: store.libero) else { return }
        let x = coda.remove(at: i)
        salvaConversazioni()
        corrente = x
        thinking = true
        fermando = false
        if x.azione == nil { scrivi(x.testo, media: x.media, in: x.conversazione) }
        lavoro = Task {
            await ContestoChat.$conversazione.withValue(x.conversazione) {
                if let a = x.azione { await perform(a, store: store, said: x.testo) }
                else if let m = x.media { await sendMedia(x.testo, media: m, channelId: x.canale, store: store) }
                else { await elabora(x.testo, store: store) }
            }
            finito(x.id)
        }
    }

    private func finito(_ id: UUID) {
        guard corrente?.id == id else { return }   // abbandonato da ferma(): non tocca il lavoro nuovo
        corrente = nil
        lavoro = nil
        thinking = false
        fermando = false
        avanti()
    }

    /// Un'azione gia' capita che adesso non si puo' fare: torna in cima alla coda e riparte da sola.
    func rimanda(_ a: ChatBrain.Action, detto: String, _ avviso: String) {
        guard !Task.isCancelled else { return }
        let vecchio = inMano
        var x = InAttesa(conversazione: ContestoChat.conversazione ?? Conversazione.generale, testo: detto.isEmpty ? a.topic ?? a.name : detto, azione: a, tuttoLibero: true)
        if let vecchio { x.data = vecchio.data }
        coda.insert(x, at: 0)
        salvaConversazioni()
        // gia' detto la prima volta
        if vecchio?.azione == nil || vecchio?.tuttoLibero != true { post(avviso) }
    }

    func togli(_ id: UUID) {
        guard let i = coda.firstIndex(where: { $0.id == id }) else { return }
        coda.remove(at: i).media?.forEach(MediaFiles.elimina)
        if coda.isEmpty { codaInPausa = false }
        salvaConversazioni()
    }

    func riprendiCoda() { codaInPausa = false; avanti() }

    // MARK: Stop

    /// Ferma la risposta in corso (e il lavoro che stava facendo). I messaggi in attesa restano, in pausa.
    /// Chi non si ferma entro qualche secondo viene lasciato andare: la chat non resta mai bloccata.
    @discardableResult
    func ferma() -> Bool {
        let b = AgentBrowser.shared
        let navigava = b.acting || b.inCompito
        if navigava { b.stop() }
        guard let x = corrente, !fermando else { return navigava }
        fermando = true
        if !coda.isEmpty { codaInPausa = true }
        lavoro?.cancel()
        Task {
            try? await Task.sleep(nanoseconds: Self.attesaStop)
            guard corrente?.id == x.id, fermando else { return }
            AppStore.diary("Chat: il lavoro non si e' fermato in tempo, lo lascio andare")
            finito(x.id)
        }
        return true
    }
    static var attesaStop: UInt64 = 12_000_000_000

    /// Il tasto Stop.
    func fermaRisposta() {
        let c = corrente?.conversazione ?? aperta
        if ferma() { ContestoChat.$conversazione.withValue(c) { post("Fermato.") } }
    }

    /// Ferma dalla scheda di un lavoro: quello, chiunque l'abbia chiesto (chat, Editor, autopilota).
    func fermaScheda(_ id: UUID, store: AppStore) {
        guard let m = messages.last(where: { $0.id == id }), let a = m.attivita, a.stato == .inCorso else { return }
        if a.tipo == .rendering || a.tipo == .voce, store.fermaRendering() { return }
        if let c = corrente, c.conversazione == m.conversazione ?? Conversazione.generale { fermaRisposta() }
        else if store.autopilotRunning { store.stopAutopilot() }
    }

    // MARK: comandi subito

    private func veloce(_ v: ComandoVeloce, _ testo: String, store: AppStore) {
        let c = ContestoChat.conversazione ?? Conversazione.generale
        switch v {
        case .stato, .mostra:
            scrivi(testo, in: c)
            Task { await perform(ChatBrain.Action(name: v == .stato ? "stato" : "mostra"), store: store, said: testo) }
        case .pubblica:
            let p = Smistamento.pubblicaAspetta(inCorso: corrente, coda: coda, conversazione: c)
            scrivi(testo, in: c)
            let a = ChatBrain.Action(name: "pubblica")
            guard p.aspetta else { Task { await perform(a, store: store, said: testo) }; return }
            coda.append(InAttesa(conversazione: c, testo: testo, azione: a, tuttoLibero: p.nuovoDopo == nil ? nil : true, nuovoDopo: p.nuovoDopo))
            salvaConversazioni()
            post(p.nuovoDopo == nil ? "Lo pubblico appena finisco quello che sto facendo qui." : "Lo pubblico appena il video nuovo e' pronto.")
            avanti()
        case .svuotaCoda:
            scrivi(testo, in: c)
            let n = coda.count
            coda.map(\.id).forEach(togli)
            post(n == 0 ? "Non c'era niente in attesa." : "Tolti \(n) messaggi in attesa.")
        case .ferma(let cosa):
            scrivi(testo, in: c)
            post(ferma(cosa, store: store))
        }
    }

    private func ferma(_ cosa: ComandoVeloce.Cosa, store: AppStore) -> String {
        switch cosa {
        case .autopilota:
            guard store.autopilotRunning else { return "L'autopilota non e' acceso." }
            store.stopAutopilot()
            return "Autopilota fermato."
        case .tutto:
            var fatto = store.autopilotRunning
            if fatto { store.stopAutopilot() }
            coda.map(\.id).forEach(togli)
            caricamenti.values.forEach { $0.cancel() }
            fatto = !caricamenti.isEmpty || fatto
            fatto = ferma() || fatto
            fatto = store.fermaRendering() || fatto
            return fatto ? "Fermo tutto e svuoto la coda." : "Non sto facendo niente."
        case .video:
            if corrente.map(Smistamento.creaVideo) == true { ferma(); return "Fermo il video. Quello che e' gia' scritto resta nell'Editor." }
            return store.fermaRendering() ? "Fermo il video: resta nell'Editor, pronto da rifare." : "Non sto facendo nessun video."
        case .risposta:
            if ferma() { return "Mi fermo." }
            if !caricamenti.isEmpty { caricamenti.values.forEach { $0.cancel() }; return "Fermo il caricamento." }
            if store.fermaRendering() { return "Fermo il video: resta nell'Editor, pronto da rifare." + (store.autopilotRunning ? " L'autopilota va avanti: per spegnerlo scrivi \"ferma l'autopilota\"." : "") }
            if store.autopilotRunning { store.stopAutopilot(); return "Autopilota fermato." }
            return "Non sto facendo niente."
        }
    }

    // MARK: YouTube

    /// Il tasto Pubblica sotto un video: proprio quello, subito.
    func pubblica(_ p: VideoProject, store: AppStore) {
        collega(store)
        let c = aperta
        Task { await ContestoChat.$conversazione.withValue(c) { await carica(p, store: store) } }
    }

    /// Carica un video pronto e dice com'e' andata. Usa solo la rete: si puo' fare anche durante un rendering.
    /// `per`: l'ora scelta, se e' programmato.
    func carica(_ ready: VideoProject, store: AppStore, per: Date? = nil) async {
        guard !Task.isCancelled, caricamenti[ready.id] == nil, store.projects.first(where: { $0.id == ready.id })?.status == .rendered else { return }
        guard store.channel(ready.channelId)?.isConnected == true else {
            post("Il canale non e' collegato a YouTube: vai in Canali > \(store.channel(ready.channelId)?.title ?? "canale") e collegalo, poi dimmi \"pubblica\"."); return
        }
        // il si' c'e' stato: da qui in poi, se adesso non si puo', ci pensa anche l'autopilota
        var ready = store.projects.first { $0.id == ready.id } ?? ready
        if per == nil, let d = ready.publishAt, d < Date().addingTimeInterval(SceltaUscita.anticipo / 2) { richiediUscita(ready, "L'ora segnata per \"\(ready.youtubeTitle)\" e' gia' passata o troppo vicina.", store: store); return }
        if ready.tenuto != nil { ready.tenuto = nil; store.update(ready) }
        for i in messages.indices where messages[i].uscita?.video == ready.id { messages[i].uscita = nil }
        // la quota finita prima fermava il caricamento in silenzio
        if let q = store.quotaBlockedUntil, q > Date() {
            post("La quota gratuita di YouTube per oggi e' finita: il video resta pronto\((per ?? ready.publishAt).map { ", con l'uscita segnata per \(SceltaUscita.detta($0))" } ?? ""). Si azzera \(SceltaUscita.detta(q)): da allora scrivimi \"pubblica\", oppure ci pensa l'autopilota se e' acceso.", projectId: ready.id); return
        }
        let t = Task { [ready] in await store.upload(ready) }
        caricamenti[ready.id] = t
        await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }
        caricamenti[ready.id] = nil
        guard !t.isCancelled else { return }
        let p = store.projects.first { $0.id == ready.id } ?? ready
        guard p.status == .uploaded else {
            post("Non sono riuscita a caricarlo: \(p.lastError ?? "riprovo piu' tardi")." + (store.quotaBlockedUntil.map { $0 > Date() ? " La quota si azzera \(SceltaUscita.detta($0)); il video resta pronto." : "" } ?? ""), projectId: p.id); return
        }
        // si dice quello che risponde YouTube, non quello che si e' chiesto
        let vero = await store.visibilitaVera(p), programmato = per ?? p.publishAt.flatMap { $0 > Date() ? $0 : nil }
        post(SceltaUscita.esito(link: "https://youtu.be/\(p.youtubeVideoId ?? "")", visibilita: vero?.visibilita, esce: vero?.esce, chiesto: programmato), projectId: p.id)
        store.riprendiPulizia()
    }

    // MARK: browser

    /// Mostra una pagina nel pannello (con la freccia) e intanto ne legge il testo.
    func guarda(_ u: URL) async -> LinkReader.Page? {
        let b = AgentBrowser.shared
        let scheda = apri(.browser, "Leggo \(u.host ?? "la pagina")", link: u.absoluteString)
        b.conversazione = ContestoChat.conversazione ?? Conversazione.generale
        b.show(u)
        let pg = await LinkReader.read(u)
        chiudi(scheda, ok: pg != nil, nota: pg?.title ?? "la pagina non si apre")
        return pg
    }

    /// Un compito per il browser, con la sua scheda.
    func naviga(_ task: String, said: String? = nil, hint: String? = nil, store: AppStore) async -> [LinkReader.Page] {
        let b = AgentBrowser.shared
        let scheda = apri(.browser, task)
        b.conversazione = ContestoChat.conversazione ?? Conversazione.generale
        let letto = await browse(task, said: said, hint: hint, store: store)
        chiudi(scheda, ok: !Task.isCancelled, link: b.url?.absoluteString)
        return letto
    }

    /// Tocco su una scheda del browser: il pannello si apre sulla pagina. false = non si puo' adesso.
    func apriBrowser(_ link: String?, store: AppStore) -> Bool {
        let b = AgentBrowser.shared
        if b.url == nil {
            guard store.busy == nil, let u = link.flatMap({ URL(string: $0) }) else { return false }   // durante un video serve tutta la memoria
            b.conversazione = aperta
            b.show(u)
        }
        b.expanded = true
        return b.url != nil
    }

    // MARK: schede dei lavori

    /// Una scheda nuova: nella conversazione che ha chiesto il lavoro, altrimenti in quella del canale (autopilota, Editor).
    func apri(_ tipo: Attivita.Tipo, _ titolo: String, canale: UUID? = nil, progetto: UUID? = nil, link: String? = nil) -> UUID {
        var m = ChatMessage(fromUser: false, text: "")
        m.conversazione = ContestoChat.conversazione ?? canale
        m.attivita = Attivita(tipo: tipo, titolo: String(titolo.prefix(140)), progetto: progetto, link: link)
        messages.append(m)
        salvaPresto()
        return m.id
    }

    func passo(_ id: UUID, _ testo: String) { cambia(id) { $0.passo(testo) } }

    /// Una riga del registro: va alla scheda aperta di quel tipo.
    func passo(agente: String, _ testo: String) {
        for t in Attivita.tipi(agente: agente) {
            if let m = messages.last(where: { $0.attivita?.stato == .inCorso && $0.attivita?.tipo == t }) { passo(m.id, testo); return }
        }
    }

    /// Chiude la scheda (una volta sola). Un lavoro non riuscito perche' fermato risulta "fermato", non "errore".
    func chiudi(_ id: UUID, ok: Bool, nota: String? = nil, progetto: UUID? = nil, immagine: String? = nil, link: String? = nil) {
        let s: Attivita.Stato = ok ? .fatta : (Task.isCancelled ? .fermata : .fallita)
        cambia(id) { a in
            guard a.stato == .inCorso else { return }
            a.chiudi(s, nota: nota)
            if let progetto { a.progetto = progetto }
            if let immagine { a.immagine = immagine }
            if let link { a.link = link }
        }
    }

    private func cambia(_ id: UUID, _ f: (inout Attivita) -> Void) {
        guard let i = messages.lastIndex(where: { $0.id == id }), var a = messages[i].attivita else { return }
        f(&a)
        guard a != messages[i].attivita else { return }
        messages[i].attivita = a
        salvaPresto()
    }

    /// I passi arrivano spesso: il file si scrive al massimo una volta al secondo.
    private func salvaPresto() {
        guard salvataggio == nil else { return }
        salvataggio = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled { save() }
        }
    }
}
