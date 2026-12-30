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
            codaInPausa = false
            if !coda.isEmpty { mettiInPausa() }   // l'app si era chiusa: si riprende solo se lo dice l'utente
        } else if FileManager.default.fileExists(atPath: file.path) { Aggiornamento.rovinato(file.lastPathComponent) }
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
        rimettiTasti(store)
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

    /// Lo stato dell'app per il modello, in fondo alle istruzioni: prima le righe com'erano nella misura, poi quello che la gara non aveva
    /// (quello che ha imparato, dove gira, lo Studio). Nella chat di un canale solo quel canale.
    func statoPerIlModello(_ store: AppStore) -> String {
        let c = ContestoChat.conversazione.flatMap { store.channel($0) }
        var s = store.statoMisurato(c)
        if let c, !c.lessons.isEmpty { s += "\nHAI IMPARATO: " + c.lessons.suffix(4).map { "- \($0.prefix(140))" }.joined(separator: " ") }
        return s + "\n" + DoveVive.adesso() + "\n" + Studio.vivo.indice()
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
        if aiutoSubito(testo, media: media, in: c) { return }      // chi sta male adesso, prima di tutto (ImparaChat.swift)
        // la risposta del programmatore incollata in chat: non e' un ordine ne' una regola tua. Si passa dalla sua pagina, dove scegli tu
        if media.isEmpty, RispostaAiuto.sembra(testo) {
            ContestoChat.$conversazione.withValue(c) {
                post("Questa sembra la risposta del programmatore. Non l'ho ancora usata: tocca \"Chiedi aiuto\" qui sotto e incollala li', cosi' scegli tu se tenerla.")
                chiediAiuto(aiutoAperto(c) ?? .init(.altro, .altro))
            }
            return
        }
        // un testo tuo da leggere e' un dato: le parole che ci sono dentro non sono comandi (ChatCopione.swift)
        if media.isEmpty, !eTestoMio(testo, in: c) {
            // "si'" e "pubblica" sotto l'anteprima di un video: vale per quello, e subito (usa solo la rete)
            let v = ComandoVeloce.leggi(testo), a = domanda(in: c)
            if case .pubblica(let video)? = a?.cosa, corrente?.conversazione != c, !coda.contains(where: { $0.conversazione == c }), caricamenti[video] == nil,
               v == .pubblica && !testo.lowercased().contains("ultim") || ComandoPiano.leggi(testo) == .si || OrdineChiaro.conferma(testo) {
                if SceltaUscita.subito(testo) { store.modifica(video) { $0.publishAt = nil } }     // "adesso" vuol dire adesso: l'ora segnata non vale
                rispondi("si'", testo, a!, in: c, video: video, store: store); return
            }
            // lo stesso sotto "quando lo pubblico?": quel video, adesso. "L'ultimo", o un video nuovo in lavorazione qui, no
            if v == .pubblica, !testo.lowercased().contains("ultim"), corrente?.conversazione != c, let m = uscitaAperta(c, store: store),
               Smistamento.pubblicaAspetta(inCorso: corrente ?? sospesi.first { $0.conversazione == c }, coda: coda, conversazione: c).nuovoDopo == nil {
                scrivi(testo, in: c)
                Task { await ContestoChat.$conversazione.withValue(c) { await scegliUscita(.adesso, m.id, store: store) } }
                return
            }
            if PulisciTutto.leggi(testo) {
                scrivi(testo, in: c)
                Task { await ContestoChat.$conversazione.withValue(c) { let t = await Pulizia.shared.anteprima(); chiedi(t + "\nScrivi \"si'\" per farlo.", .pulisciTutto) } }
                return
            }
            let davanti = ultimoDetto(c)
            // "ok", "vai", "fallo" appena sotto la scheda pronta: come toccare Fallo
            if let m = messages.last(where: { $0.id == davanti }), m.tasti?.tipo == .scheda, Self.fallo(testo), let n = m.tasti?.voci.firstIndex(where: { $0.frase == TastiChat.fallo }), attivo(m.tasti!.voci[n], m) { tocca(m.id, n, store: store); return }
            if regole(testo, in: c, store: store) { segnaScritta(testo, davanti); return }
            if let v, lascia(v, testo, in: c, store: store) { return }
            if let v { ContestoChat.$conversazione.withValue(c) { veloce(v, testo, store: store) }; return }
            let b = AgentBrowser.shared
            let app = Self.perLApp(testo) || a != nil && Self.risponde(testo) || uscitaAperta(c, store: store)?.uscita.flatMap { SceltaUscita.leggi(testo, proposta: $0, ore: []) } != nil || LavoriStore.shared.inAttesa(c) != nil && ComandoYouTube.risposta(testo) != nil
            if !app, b.acting || b.inCompito, (b.conversazione ?? c) == c, b.istruzione(testo) { scrivi(testo, in: c); return }
        }
        if media.isEmpty { ImmagineBrowser.shared.fissa(testo, in: c) }
        // foto e video usano lo stesso posto dei lavori dell'app: servono tutti fermi
        coda.append(InAttesa(conversazione: c, testo: testo, media: media.isEmpty ? nil : media, canale: canale, tuttoLibero: media.isEmpty ? nil : true, vista: ultimoDetto(c), dopoPausa: codaInPausa ? true : nil))
        salvaConversazioni()
        avanti()
    }

    /// Una risposta alla domanda aperta che non aspetta la coda.
    private func rispondi(_ si: String, _ testo: String, _ a: Domande.Aperta, in c: UUID, video: UUID? = nil, store: AppStore) {
        scrivi(testo, in: c)
        let t = Task { () -> String? in
            await ContestoChat.$conversazione.withValue(c) { _ = await gestisci(si, vista: a.messaggio, store: store); segnaScritta(testo, a.messaggio) }
            if let video { caricamenti[video] = nil }
            return nil
        }
        if let video { caricamenti[video] = t }
    }

    /// Un si' alla scheda: tutta la frase, niente di piu' ("fallo piu' corto" e "fallo domani" no).
    nonisolated static func fallo(_ t: String) -> Bool {
        ComandoPiano.leggi(t) == .si || ScriptParser.fold(t).replacingOccurrences(of: "\u{2019}", with: "'").range(of: #"^(?:(?:si'?|ok|okay|dai|va bene|bene|benissimo|perfetto|bello|certo|allora)[ ,.!]+)*(?:vai|dai|fallo|giralo|gira(?: il video)?|procedi|parti|riprova|riprendi)(?: (?:pure|adesso|ora|subito|cosi'?|grazie))*[ .!]*$"#, options: .regularExpression) != nil
    }

    /// "annulla" o "basta" quando l'ultima cosa detta qui e' una proposta: si chiude quella. Se invece c'e' un lavoro in corso
    /// si ferma il lavoro, come sempre.
    private func lascia(_ v: ComandoVeloce, _ testo: String, in c: UUID, store: AppStore) -> Bool {
        let b = AgentBrowser.shared
        guard v == .ferma(.risposta) || v == .ferma(.tutto), corrente == nil, !b.acting, !b.inCompito else { return false }
        let libera = store.busy == nil && !store.autopilotRunning && caricamenti.isEmpty && coda.isEmpty && sospesi.isEmpty
        guard libera || v == .ferma(.risposta) && testo.lowercased().hasPrefix("annulla") else { return false }
        if let a = domanda(in: c) { rispondi("annulla", testo, a, in: c, store: store); return true }
        // sotto "Quando lo pubblico?": resta qui, come "lascia stare"
        if let m = uscitaAperta(c, store: store) {
            scrivi(testo, in: c)
            Task { await ContestoChat.$conversazione.withValue(c) { await scegliUscita(.tieni, m.id, store: store) } }
            return true
        }
        guard LavoriStore.shared.inAttesa(c) != nil else { return false }
        let davanti = ultimoDetto(c)
        scrivi(testo, in: c)
        LavoriStore.shared.annullaDallaChat(c)
        segnaScritta(testo, davanti)
        return true
    }

    func scrivi(_ testo: String, media: [ChatMedia]? = nil, in c: UUID) {
        var m = ChatMessage(fromUser: true, text: testo)
        m.conversazione = c
        m.media = media
        messages.append(m)
        save()
    }

    /// Parte il prossimo messaggio, se si puo'. Si richiama ogni volta che qualcosa finisce.
    func avanti() {
        guard corrente == nil, let store = negozio,
              let i = Smistamento.prossimo(coda, inPausa: codaInPausa, libera: store.busy == nil, tuttoLibero: store.libero, aspettaVideo: sospesi.map(\.conversazione)) else { return }
        let x = coda.remove(at: i)
        sbloccaSeVuota()
        salvaConversazioni()
        corrente = x
        thinking = true
        fermando = false
        if x.azione == nil, x.frase != TastiChat.senti { scrivi(x.testo, media: x.media, in: x.conversazione) }
        UserDefaults.standard.set(x.tasto?.uuidString, forKey: Self.tastoInCorso)
        lavoro = Task {
            await ContestoChat.$messaggio.withValue(x.id) { await ContestoChat.$conversazione.withValue(x.conversazione) {
                if let t = x.tasto { await esegui(tasto: t, frase: x.frase ?? x.testo, store: store) }
                else if let a = x.azione { await perform(a, store: store, said: x.testo) }
                // una risposta incollata da Studio o data alle istruzioni non deve mai diventare un comando: si guarda prima di permessi e abilita'
                else if x.media == nil, await rispostaSapere(x.testo, store: store) {}     // la trascrizione che avevo chiesto (SapereChat.swift)
                else if x.media == nil, await testoMio(x.testo, store: store) {}
                else if x.media == nil, await rispostaAttesa(x.testo, vista: x.vista, store: store) {}
                else if x.media == nil, testoNudo(x.testo, store: store) {}
                else if await primaDiTutto(x.testo, store: store) { x.media?.forEach(MediaFiles.elimina) }   // permessi e abilita' (ImparaChat.swift)
                else if x.media == nil, await comeEsempio(x.testo, store: store) {}      // EsempiStore.swift
                else if let m = x.media { await sendMedia(x.testo, media: m, channelId: x.canale, store: store) }
                else { await elabora(x.testo, vista: x.vista, store: store) }
                if x.tasto == nil, x.azione == nil { segnaScritta(x.testo, x.vista) }
            } }
            finito(x.id)
        }
    }

    private func rispostaAttesa(_ t: String, vista: UUID?, store: AppStore) async -> Bool {
        if await rispostaStudio(t, vista: vista, store: store) { return true }
        return await rispostaIstruzioni(t, vista: vista, store: store)
    }

    /// Il lavoro di questo messaggio adesso sta solo aspettando che il telefono si raffreddi: va avanti da se', come un video chiesto dall'Editor, e la chat risponde agli altri. Finisce, si vede e si ferma come prima.
    func lasciaCorrere() {
        guard let x = corrente, x.id == ContestoChat.messaggio, !fermando else { return }
        sospesi.append(x)
        segnaSospesi()
        libera()
    }

    private func finito(_ id: UUID) {
        if sospesi.contains(where: { $0.id == id }) { sospesi.removeAll { $0.id == id }; segnaSospesi(); avanti(); return }
        guard corrente?.id == id else { return }   // abbandonato da ferma(): non tocca il lavoro nuovo
        libera()
    }
    private func libera() {
        corrente = nil
        UserDefaults.standard.removeObject(forKey: Self.tastoInCorso)
        caricoInMano = nil
        lavoro = nil
        thinking = false
        fermando = false
        avanti()
    }

    /// Un'azione gia' capita che adesso non si puo' fare: torna in cima alla coda e riparte da sola.
    func rimanda(_ a: ChatBrain.Action, detto: String, _ avviso: String) {
        guard !Task.isCancelled else { return }
        let vecchio = inMano
        var x = InAttesa(conversazione: ContestoChat.conversazione ?? Conversazione.generale, testo: detto.isEmpty ? a.topic ?? a.name : detto, azione: a, tuttoLibero: true, dopoPausa: codaInPausa ? true : nil, ripreso: vecchio?.ripreso)
        if let vecchio { x.data = vecchio.data }
        coda.insert(x, at: 0)
        salvaConversazioni()
        // gia' detto la prima volta
        if vecchio?.azione == nil || vecchio?.tuttoLibero != true { post(avviso) }
    }

    func togli(_ id: UUID) {
        guard let i = coda.firstIndex(where: { $0.id == id }) else { return }
        let x = coda.remove(at: i)
        x.media?.forEach(MediaFiles.elimina)
        riapri(x)
        sbloccaSeVuota()
        salvaConversazioni()
    }

    func riprendiCoda() {
        for i in coda.indices where coda[i].dopoPausa != true { coda[i].ripreso = true }
        codaInPausa = false
        salvaConversazioni()
        avanti()
    }

    /// Tutto quello che aspetta adesso resta fermo, anche i messaggi scritti durante una pausa di prima.
    private func mettiInPausa() {
        for i in coda.indices { coda[i].dopoPausa = nil }
        codaInPausa = true
    }
    /// Di fermi non ce n'e' piu': la pausa e' finita.
    private func sbloccaSeVuota() { if !coda.contains(where: { $0.dopoPausa != true }) { codaInPausa = false } }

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
        if !coda.isEmpty { mettiInPausa(); salvaConversazioni() }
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

    /// Un caricamento fermato dalla persona: il video resta qui, e nessuno (autopilota, ritorno nell'app) lo ricarica da solo.
    /// Rete caduta e quota finita non passano di qui: li' l'ok resta. Torna la frase da dire, vuota se non c'era niente.
    @discardableResult private func trattieni(_ video: some Sequence<UUID>) -> String {
        guard let store = negozio else { return "" }
        let v = store.projects.filter { p in p.youtubeVideoId == nil && video.contains(p.id) }
        // se sta gia' salendo l'ok si toglie alla fine (`upload`): potrebbe arrivare lo stesso
        for p in v { if p.status == .uploading { store.modifica(p.id) { $0.tenuto = true } } else { store.tieni(p.id) } }
        return v.isEmpty ? "" : v.count == 1 ? " \"\(v[0].youtubeTitle)\" lo tengo qui: quando vuoi scrivi \"pubblica\"." : " I \(v.count) video che stavo caricando li tengo qui: quando vuoi scrivi \"pubblica\"."
    }
    private func inSalita(_ store: AppStore) -> Set<UUID> { Set(caricamenti.keys).union(store.projects.filter { $0.status == .uploading }.map(\.id)) }
    /// Il messaggio in corso comincia a caricare questo video.
    func caricaIlMessaggio(_ video: UUID) { if let m = ContestoChat.messaggio, m == corrente?.id { caricoInMano = video } }
    /// Fermato, ma YouTube l'aveva gia' preso: si dice, se no sembra rimasto qui.
    func arrivatoLoStesso(_ video: UUID, _ store: AppStore) {
        guard let p = store.projects.first(where: { $0.id == video }), let y = p.youtubeVideoId else { return }
        Task { post("Non ho fatto in tempo a fermarlo: \"\(p.youtubeTitle)\" e' gia' su YouTube, https://youtu.be/\(y). Per nasconderlo apri YouTube Studio.", projectId: video) }
    }

    /// Il tasto Stop.
    func fermaRisposta() {
        let c = corrente?.conversazione ?? aperta, v = caricoInMano
        if ferma() { ContestoChat.$conversazione.withValue(c) { post("Fermato." + trattieni([v].compactMap { $0 })) } }
    }

    /// Ferma dalla scheda di un lavoro: quello, chiunque l'abbia chiesto (chat, Editor, autopilota).
    func fermaScheda(_ id: UUID, store: AppStore) {
        guard let m = messages.last(where: { $0.id == id }), let a = m.attivita, a.stato == .inCorso else { return }
        if a.tipo == .rendering || a.tipo == .voce, store.fermaRendering() { return }
        if a.tipo == .caricamento, let v = a.progetto, v != caricoInMano, let t = caricamenti[v] {
            t.cancel()
            ContestoChat.$conversazione.withValue(m.conversazione ?? Conversazione.generale) { post("Fermo il caricamento." + trattieni([v])) }
            return
        }
        if let c = corrente, c.conversazione == m.conversazione ?? Conversazione.generale { fermaRisposta() }
        else if store.autopilotRunning { if a.tipo == .caricamento { trattieni([a.progetto].compactMap { $0 }) }; store.stopAutopilot() }
    }

    // MARK: comandi subito

    private func veloce(_ v: ComandoVeloce, _ testo: String, store: AppStore) {
        let c = ContestoChat.conversazione ?? Conversazione.generale
        switch v {
        case .stato, .mostra:
            scrivi(testo, in: c)
            Task { await perform(ChatBrain.Action(name: v == .stato ? "stato" : "mostra"), store: store, said: testo) }
        case .pubblica:
            let p = Smistamento.pubblicaAspetta(inCorso: corrente ?? sospesi.first { $0.conversazione == c }, coda: codaInPausa ? coda.filter { $0.dopoPausa == true } : coda, conversazione: c)   // quelli in pausa non contano
            scrivi(testo, in: c)
            let a = ChatBrain.Action(name: "pubblica")
            // il video nuovo e' rimasto fermo dopo Stop: "pubblica" non lo fa ripartire e non manda online quello di prima
            if codaInPausa, p.nuovoDopo == nil, !testo.lowercased().contains("ultim"), coda.contains(where: { $0.conversazione == c && $0.dopoPausa != true && Smistamento.creaVideo($0) }) {
                post("Il video nuovo e' ancora fermo in coda, quindi non pubblico niente: tocca Riprendi per farlo. Se vuoi quello di prima scrivi \"pubblica l'ultimo\"."); return
            }
            guard p.aspetta else { Task { await perform(a, store: store, said: testo) }; return }
            coda.append(InAttesa(conversazione: c, testo: testo, azione: a, tuttoLibero: p.nuovoDopo == nil ? nil : true, nuovoDopo: p.nuovoDopo, dopoPausa: codaInPausa ? true : nil))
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
            let su = trattieni(inSalita(store))
            var fatto = store.autopilotRunning
            if fatto { store.stopAutopilot() }
            coda.map(\.id).forEach(togli)
            caricamenti.values.forEach { $0.cancel() }
            fatto = !caricamenti.isEmpty || fatto
            fatto = ferma() || fatto
            fatto = store.fermaRendering() || fatto
            return fatto ? "Fermo tutto e svuoto la coda." + su : "Non sto facendo niente."
        case .video:
            if corrente.map(Smistamento.creaVideo) == true { ferma(); return "Fermo il video. Quello che e' gia' scritto resta nella scheda Video." }
            if store.fermaRendering() { return "Fermo il video: resta nella scheda Video, pronto da rifare." }
            return caricamenti.isEmpty ? "Non sto facendo nessun video." : fermaCaricamenti()
        case .risposta:
            let v = caricoInMano
            if ferma() { return "Mi fermo." + trattieni([v].compactMap { $0 }) }
            if !caricamenti.isEmpty { return fermaCaricamenti() }
            if store.fermaRendering() { return "Fermo il video: resta nella scheda Video, pronto da rifare." + (store.autopilotRunning ? " L'autopilota va avanti: per spegnerlo scrivi \"ferma l'autopilota\"." : "") }
            if store.autopilotRunning { let su = trattieni(inSalita(store)); store.stopAutopilot(); return "Autopilota fermato." + su }
            return "Non sto facendo niente."
        }
    }
    private func fermaCaricamenti() -> String {
        let su = trattieni(caricamenti.keys)
        caricamenti.values.forEach { $0.cancel() }
        return "Fermo il caricamento." + su
    }

    // MARK: YouTube

    /// Il tasto Pubblica sotto un video: proprio quello, subito.
    func pubblica(_ p: VideoProject, store: AppStore) {
        collega(store)
        let c = aperta
        Task { await ContestoChat.$conversazione.withValue(c) { await carica(p, store: store) } }
    }

    /// Carica un video pronto e dice com'e' andata. Usa solo la rete: si puo' fare anche durante un rendering.
    /// Decide Regia (in `caricaEDici`), e se serve il tuo ok lo chiede li'. `per`: l'ora scelta adesso, se e' programmato.
    func carica(_ ready: VideoProject, store: AppStore, per: Date? = nil) async {
        guard !Task.isCancelled, var ora = store.projects.first(where: { $0.id == ready.id }) else { return }
        if caricamenti[ora.id] != nil || ora.status == .uploading { post("\"\(ora.youtubeTitle)\" lo sto gia' caricando."); return }
        guard ora.status == .rendered, ora.youtubeVideoId == nil else { return }
        guard store.channel(ora.channelId)?.isConnected == true else {
            post("Il canale non e' collegato a YouTube: vai in Canali > \(store.channel(ora.channelId)?.title ?? "canale") e collegalo, poi dimmi \"pubblica\"."); return
        }
        for i in messages.indices where messages[i].uscita?.video == ora.id { messages[i].uscita = nil }
        if case .si = store.decisione(ora, .utente), !store.approvatoValido(ora) {
            if per == nil, let d = ora.publishAt, d < Date().addingTimeInterval(SceltaUscita.anticipo / 2) { richiediUscita(ora, "L'ora segnata per \"\(ora.youtubeTitle)\" e' gia' passata o troppo vicina.", store: store); return }
            // il si' c'e' stato: se adesso non si puo', ci pensa anche l'autopilota (con le sue regole)
            if ora.tenuto != nil { ora.tenuto = nil; store.update(ora) }
            if let q = store.quotaBlockedUntil, q > Date() {
                post("La quota gratuita di YouTube per oggi e' finita: il video resta pronto\((per ?? ora.publishAt).map { ", con l'uscita segnata per \(SceltaUscita.detta($0))" } ?? ""). Si azzera \(SceltaUscita.detta(q)): da allora scrivimi \"pubblica\", oppure ci pensa l'autopilota se e' acceso.", projectId: ora.id); return
            }
        }
        if ora.tenuto != nil, store.approvatoValido(ora) { ora.tenuto = nil; store.update(ora) }
        let t = Task { [ora] in await store.caricaEDici(ora) }
        caricamenti[ora.id] = t
        caricaIlMessaggio(ora.id)
        let esito = await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }
        caricamenti[ora.id] = nil
        guard !t.isCancelled else { arrivatoLoStesso(ora.id, store); return }
        guard let esito else { return }
        post(esito, projectId: ora.id)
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
        await b.fattaVedere(scheda)      // il testo arriva prima della pagina: un attimo, che si veda la freccia leggerla
        chiudi(scheda, ok: pg != nil, nota: pg?.title ?? "la pagina non si apre")
        return pg.map(Self.pulita)
    }

    /// La pagina senza le scritte che danno ordini all'AI (Iniezioni.swift): e' un dato, e arriva cosi' alla chat e ai video.
    static func pulita(_ p: LinkReader.Page) -> LinkReader.Page { .init(url: p.url, title: Iniezioni.riga(p.title).testo, text: Iniezioni.pulisci(p.text).testo, isVideo: p.isVideo, data: p.data) }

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

    /// Un link toccato in chat si apre nel browser che c'e' gia', al posto della pagina di prima (Indietro la riporta). false = adesso serve all'AI o a un video.
    func apriPagina(_ u: URL, store: AppStore) -> Bool {
        let b = AgentBrowser.shared
        guard b.url != nil else { return apriBrowser(u.absoluteString, store: store) }
        guard !b.acting, !b.inCompito, store.busy == nil else { return false }
        b.vai(u.absoluteString)
        b.expanded = true
        return true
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

    /// La miniatura della pagina va all'ultimo passo della scheda.
    func miniatura(_ id: UUID, _ percorso: String) { cambia(id) { a in if let i = a.passi.indices.last { a.passi[i].immagine = percorso } } }
    /// La scheda aperta del browser, la piu' nuova.
    var schedaBrowser: UUID? { messages.last { $0.attivita?.stato == .inCorso && $0.attivita?.tipo == .browser }?.id }
    /// I fotogrammi guardati finora.
    func vede(_ id: UUID, _ v: [FotogrammaVisto]) { cambia(id) { $0.visti = v.isEmpty ? nil : v } }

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
