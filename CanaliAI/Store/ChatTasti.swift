import Foundation

/// I tasti nei messaggi (Agents/Tasti.swift): quando valgono, che cosa succede al tocco, come si spengono.
extension ChatStore {
    private var g: Gestione { .shared }

    // MARK: metterli

    /// Mette i tasti sotto un messaggio. La stessa domanda fatta prima si chiude: se ne risponde una sola.
    func tasti(_ t: TastiChat, su id: UUID?) {
        guard let id, let i = messages.firstIndex(where: { $0.id == id }), !t.voci.isEmpty else { return }
        let c = messages[i].conversazione
        for k in messages.indices where k != i && messages[k].conversazione == c {
            guard let v = messages[k].tasti, v.scelta == nil, v.tipo == t.tipo else { continue }
            switch t.tipo {
            case .domanda: guard v.cosa == t.cosa else { continue }
            case .comando: guard v.voci == t.voci else { continue }
            case .lavoro: guard !vale(messages[k]) else { continue }      // di un altro lavoro, ancora aperta
            case .scheda: guard messages[k].projectId == messages[i].projectId else { continue }
            default: break
            }
            messages[k].tasti?.scelta = ""
        }
        messages[i].tasti = t
        save()
    }
    func post(_ text: String, tasti t: TastiChat, projectId: UUID? = nil, image: String? = nil) {
        guard !Task.isCancelled else { return }
        post(text, projectId: projectId, image: image)
        tasti(t, su: messages.last?.id)
    }

    // MARK: valgono ancora?

    /// La domanda ha ancora senso adesso. Chi ha gia' risposto si vede da `scelta`.
    func vale(_ m: ChatMessage) -> Bool {
        guard let t = m.tasti, let store = negozio else { return false }
        let c = m.conversazione ?? Conversazione.generale
        guard conversazione(c)?.archiviata == nil else { return false }
        switch t.tipo {
        case .domanda:
            return t.cosa.map { Self.vale($0, video: store.projects, canali: store.channels, ok: g.domande.video, modifiche: Set(g.modifiche.map(\.id))) } ?? false
        case .istruzioni: return store.channel(c)?.istruzioni.map { $0.messaggio == m.id && $0.passo != .fatte } ?? false
        case .lavoro: return LavoriStore.shared.lavori.contains { $0.aperto && $0.messaggio == m.id }
        case .regole: return Self.regoleAperte[c]?.messaggio == m.id
        case .studio: return StudioAperto.regola[c]?.messaggio == m.id
        case .media: return MediaScena.shared.attesa[c] != nil
        case .testo: return testoInAttesa[c].map { $0.testo != nil && Date().timeIntervalSince($0.quando) < 3600 } ?? false
        case .impara: return ImparaStore.shared.abilita.contains { $0.stato == .daProvare && $0.problema == Self.inProva }
        case .immagine: return ImmagineBrowser.shared.aperte[c].map { $0.messaggio == m.id && Date().timeIntervalSince($0.quando) < 3600 } ?? false
        case .pagina: return t.rif != nil && paginaLetta(c) == t.rif
        case .scheda: return store.projects.contains { $0.id == m.projectId }
        case .comando: return true
        case .uscita: return false
        }
    }
    nonisolated private static func vale(_ d: Domande.Aperta.Cosa, video: [VideoProject], canali: [Channel], ok: [UUID], modifiche: Set<UUID>) -> Bool {
        func canale(_ id: UUID) -> Channel? { canali.first { $0.id == id } }
        switch d {
        // un ok si da' al video che hai visto: rifatto, tenuto o gia' online non vale piu'
        case .pubblica(let v): return ok.contains(v) && video.contains { $0.id == v && $0.status == .rendered && $0.youtubeVideoId == nil }
        case .modifica(let id): return modifiche.contains(id)
        case .proposte(let id): return canale(id).map { !Piano.proposte($0).isEmpty } ?? false
        case .idea(let id, let i): return canale(id)?.piano?.contains { $0.id == i && $0.stato == .proposta } ?? false
        case .tuttoLui(let id), .dettato(let id, _): return canale(id) != nil
        case .componente(let id, _), .serve(let id, _): return video.contains { $0.id == id }
        case .qualeCanale, .crea, .pulisciTutto: return true
        }
    }
    func attivo(_ v: TastiChat.Voce, _ m: ChatMessage) -> Bool {
        guard let t = m.tasti, vale(m) else { return false }
        if v.resta == true { return v.frase == TastiChat.apri || !inCoda(v, m) }
        guard t.scelta == nil else { return false }
        if t.tipo == .scheda, let p = negozio?.projects.first(where: { $0.id == m.projectId }) { return p.status == .draft || p.status == .failed }
        return true
    }
    func inCoda(_ v: TastiChat.Voce, _ m: ChatMessage) -> Bool { coda.contains { $0.tasto == m.id && $0.frase == v.frase } }

    // MARK: la pulizia e la riapertura non perdono una domanda

    /// Della chat che se ne va restano le domande che aspettano una risposta e le schede dei lavori non finiti. Si guardano solo i file: l'app non li ha ancora letti.
    nonisolated static func ancoraAperte(_ chat: Data, documenti: URL) -> [ChatMessage] {
        func leggi<T>(_ n: String, _ f: (Data) -> T) -> T? { (try? Data(contentsOf: documenti.appendingPathComponent(n))).map(f) }
        let db = leggi(Migrazione.database) { Archivio.leggi($0).dati }, video = db?.projects ?? [], canali = db?.channels ?? []
        let (dom, modifiche) = leggi(Migrazione.gestione, Gestione.aperte) ?? (Domande(), [])
        let lavori = (leggi(Migrazione.lavori, ArchivioLavori.leggi) ?? []).filter(\.aperto)
        // un tocco rimasto in coda non e' stato eseguito: la domanda torna aperta
        let coda = Set((leggi(Migrazione.conversazioni) { try? JSONDecoder().decode(ArchivioConversazioni.self, from: $0) } ?? nil)?.coda?.compactMap(\.tasto) ?? [])
        func vale(_ d: Domande.Aperta.Cosa) -> Bool { d != .pulisciTutto && Self.vale(d, video: video, canali: canali, ok: dom.video, modifiche: modifiche) }
        let domande = Set(dom.aperte.filter { vale($0.cosa) }.map(\.messaggio) + canali.compactMap { c in c.istruzioni.flatMap { $0.passo == .fatte ? nil : $0.messaggio } }
                          + lavori.filter { $0.stato == .proposto || $0.stato == .aspettaTe }.compactMap(\.messaggio))
        return ([ChatMessage].leggi(chat) ?? []).compactMap { m in
            guard !m.fromUser, m.attivita == nil, m.conversazione.map({ c in c == Conversazione.generale || canali.contains { $0.id == c } }) != false else { return nil }
            var m = m
            if coda.contains(m.id), m.tasti?.tipo != .comando { m.tasti?.scelta = nil }
            let uscita = m.uscita.map { x in video.contains { $0.id == x.video && $0.status == .rendered && $0.youtubeVideoId == nil } } ?? false
            let tasti = m.tasti.map { $0.tipo == .domanda && $0.scelta == nil && $0.cosa.map(vale) == true } ?? false
            guard domande.contains(m.id) || uscita || tasti || m.lavoro.map({ l in lavori.contains { $0.id == l } }) == true else { return nil }
            m.record = nil; m.answer = nil
            return m
        }
    }
    /// Una domanda che vive solo finche' l'app e' aperta.
    func inMemoria(_ m: ChatMessage) -> Bool {
        guard let t = m.tasti, t.scelta == nil, [.testo, .media, .immagine, .pagina, .studio, .regole, .impara].contains(t.tipo), t.voci.count > 1 else { return false }
        return vale(m)
    }
    /// Quante aspettano una risposta adesso.
    var domandeInAttesa: Int {
        messages.filter { m in m.uscita != nil || m.tasti.map { $0.scelta == nil && ![.scheda, .comando, .uscita].contains($0.tipo) && $0.voci.contains { attivo($0, m) } } == true }.count
    }
    nonisolated static let tastoInCorso = "tastoInCorso"
    /// I tasti dei lavori che aspettano che il telefono si raffreddi: la chat intanto fa altro, e `tastoInCorso` e' di quello che fa adesso.
    nonisolated static let tastiSospesi = "tastiSospesi"
    func segnaSospesi() { UserDefaults.standard.set(sospesi.compactMap { $0.tasto?.uuidString }, forKey: Self.tastiSospesi) }
    /// All'apertura e dopo la pulizia: ogni domanda aperta ha i suoi tasti (quelle delle versioni di prima non li avevano), e quella che ha
    /// perso il suo messaggio si rifa'.
    func rimettiTasti(_ store: AppStore) {
        // toccato, e l'app si e' chiusa prima di finire: se la domanda vale ancora si puo' toccare di nuovo
        let u = UserDefaults.standard
        if corrente == nil, let id = u.string(forKey: Self.tastoInCorso).flatMap(UUID.init) {
            u.removeObject(forKey: Self.tastoInCorso)
            if let i = messages.firstIndex(where: { $0.id == id }), vale(messages[i]) { messages[i].tasti?.scelta = nil; save() }
        }
        let vivi = Set(sospesi.compactMap { $0.tasto?.uuidString }), persi = Set(u.stringArray(forKey: Self.tastiSospesi) ?? []).subtracting(vivi)
        if !persi.isEmpty {
            segnaSospesi()
            for i in messages.indices where persi.contains(messages[i].id.uuidString) && vale(messages[i]) { messages[i].tasti?.scelta = nil }
            save()
        }
        func senza(_ id: UUID) -> Bool { messages.contains { $0.id == id && $0.tasti == nil && $0.lavoro == nil } }
        g.domande.solo(Set(messages.map(\.id)))
        for a in g.domande.aperte where senza(a.messaggio) { tasti(per(a.cosa), su: a.messaggio) }
        for c in store.channels {
            guard let x = c.istruzioni, x.passo != .fatte, let m = x.messaggio else { continue }
            if !messages.contains(where: { $0.id == m }) { store.chiediIstruzioni(c.id, prima: "Riprendiamo da qui.") }
            else if senza(m) { tasti(.init(.istruzioni, IstruzioniCanale.pronte(x.passo, canale: c, letti: g.profili[c.id]).map { .init($0) }), su: m) }
        }
        LavoriStore.shared.rimettiTasti()
        if g.domande.aperte.isEmpty { prossimaDomanda(store) }      // un ok rimasto in fila
    }
    func per(_ cosa: Domande.Aperta.Cosa) -> TastiChat {
        var numeri: [Int] = []
        if case .proposte(let c) = cosa, let x = negozio?.channel(c) { numeri = Piano.proposte(x).compactMap(\.numero) }
        return .per(cosa, canali: negozio?.channels.map(\.title) ?? [], numeri: numeri)
    }

    // MARK: il tocco

    /// Si sceglie una volta sola: la scelta si segna qui, prima di ogni attesa. Se l'app lavora il tocco va in coda e si vede.
    func tocca(_ id: UUID, _ n: Int, store: AppStore) {
        collega(store)
        guard let i = messages.firstIndex(where: { $0.id == id }), let t = messages[i].tasti, t.voci.indices.contains(n) else { return }
        let m = messages[i], v = t.voci[n], c = m.conversazione ?? Conversazione.generale
        guard attivo(v, m), v.frase != TastiChat.apri else { return }      // "Apri il video" lo fa la vista
        if v.resta != true { messages[i].tasti?.scelta = v.testo; save() }
        // le regole si cambiano subito, come quando le scrivi
        if t.tipo == .regole {
            _ = ContestoChat.$tasto.withValue(Tocco(messaggio: id, conversazione: c, ultimo: ultimoDetto(c))) { regole(v.frase, in: c, store: store) }
            return
        }
        // l'ok a un video usa solo la rete: non aspetta un rendering chiesto altrove
        if case .pubblica(let video)? = t.cosa, corrente?.conversazione != c, !coda.contains(where: { $0.conversazione == c }), caricamenti[video] == nil {
            scrivi(v.testo, in: c)
            let l = Task { () -> String? in
                await ContestoChat.$conversazione.withValue(c) { await esegui(tasto: id, frase: v.frase, store: store) }
                if v.frase == TastiChat.si { caricamenti[video] = nil }
                return nil
            }
            if v.frase == TastiChat.si { caricamenti[video] = l }
            return
        }
        var x = InAttesa(conversazione: c, testo: v.testo, dopoPausa: codaInPausa ? true : nil)
        x.tasto = id; x.frase = v.frase
        if t.tipo == .scheda && v.frase == TastiChat.fallo || t.tipo == .pagina { x.tuttoLibero = true; x.creaVideo = true }
        if case .crea(let a, _)? = t.cosa, a.name.hasPrefix("crea_"), v.frase == TastiChat.si { x.creaVideo = true }
        coda.append(x)
        salvaConversazioni()
        avanti()
    }
    /// Tolto dalla coda prima che partisse: la domanda torna aperta.
    func riapri(_ x: InAttesa) {
        guard let id = x.tasto, let i = messages.firstIndex(where: { $0.id == id }), messages[i].tasti?.scelta == x.testo else { return }
        messages[i].tasti?.scelta = nil
        save()
    }

    /// La risposta di un tasto, data a chi aveva fatto la domanda. Non arriva mai al modello come frase sciolta.
    func esegui(tasto id: UUID, frase: String, store: AppStore) async {
        guard let m = messages.first(where: { $0.id == id }), let t = m.tasti else { return }
        let c = conversazioneOra
        func scaduta() {
            if let i = messages.firstIndex(where: { $0.id == id }) { messages[i].tasti?.scelta = "" }
            post("Questa domanda non vale piu': intanto e' cambiato qualcosa. Non ho fatto niente.")
        }
        guard vale(m) else { scaduta(); return }
        // era aperta anche la domanda del canale nuovo: dopo si torna li'
        let guida = LavoriStore.shared.guidaAperta(c)
        defer { if let guida { LavoriStore.shared.riproponi(guida, in: c) } }
        let fatto = await ContestoChat.$tasto.withValue(Tocco(messaggio: id, conversazione: c, ultimo: ultimoDetto(c))) { () -> Bool in
            switch t.tipo {
            case .domanda:
                guard let cosa = t.cosa else { return false }
                let altra = g.domande.ultima(in: c)
                g.domande.apri(cosa, messaggio: id, in: c)
                let ok = await gestisci(frase, vista: id, store: store)
                // quella che c'era resta aperta (un ok a un video e' gia' tornato in fila da solo)
                if let altra, altra.messaggio != id, altra.cosa != cosa, g.domande.ultima(in: c) == nil {
                    if case .pubblica = altra.cosa {} else { g.domande.apri(altra.cosa, messaggio: altra.messaggio, in: c) }
                }
                return ok
            case .istruzioni: return await rispostaIstruzioni(frase, vista: id, store: store)
            case .lavoro: return await LavoriStore.shared.prendi(frase, vista: id, store: store)
            case .studio: return await rispostaStudio(frase, vista: id, store: store)
            case .testo: return await testoMio(frase, store: store)
            case .immagine: return await immagineDalBrowser(frase, store: store)
            case .media: guard let r = MediaScena.shared.rispondi(frase) else { return false }; post(r); return true
            case .regole: return regole(frase, in: c, store: store)
            case .pagina: await perform(.init(name: frase, topic: t.rif), store: store); return true
            case .scheda: await dallaScheda(m, frase, store: store); return true
            case .impara, .comando:
                if await !primaDiTutto(frase, store: store) { await elabora(frase, vista: id, store: store) }
                return true
            case .uscita: return false
            }
        }
        if !fatto { scaduta() }
    }

    /// Il video non c'e': fermato, o in attesa del Mac, non vuol dire che non e' riuscito.
    static func nonPronto(_ p: VideoProject) -> String {
        guard var t = p.lastError?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return p.status == .failed ? "Il video non e' riuscito e non so dirti perche'." : "Il video non e' finito: tocca Fallo per riprendere." }
        if !t.hasSuffix(".") { t += "." }
        return p.status == .failed ? "Il video non e' riuscito: " + t : "Il video non e' ancora pronto. " + t.prefix(1).uppercased() + t.dropFirst()
    }
    /// "Senti la voce" e "Fallo" sotto la scheda appena pronta.
    private func dallaScheda(_ m: ChatMessage, _ frase: String, store: AppStore) async {
        guard let p = store.projects.first(where: { $0.id == m.projectId }) else { return }
        if frase == TastiChat.senti {
            await store.senti(p.id)
            if let a = store.avvisoScheda(p.id) { post(a) }
            return
        }
        await store.render(p)
        guard !Task.isCancelled, let q = store.projects.first(where: { $0.id == p.id }) else { return }
        if q.status == .rendered { fermi["video \(p.id)"] = nil; chiediUscita(q, store: store, prima: "Pronto!"); return }
        post(Self.nonPronto(q), tasti: .init(.scheda, [.init(q.status == .failed ? "Riprova" : "Riprendi", TastiChat.fallo), .init("Apri il video", TastiChat.apri, resta: true)]), projectId: p.id)
        if fermo("video \(p.id)") > 1 { chiediAiuto(.init(.video, .video, provate: [.ripetuto], argomento: p.topic)) }
    }

    // MARK: risposte scritte a mano

    /// La stessa domanda decisa scrivendo: i tasti si spengono e resta la scelta, su tutte le volte che l'avevo fatta.
    func segna(_ cosa: Domande.Aperta.Cosa, _ si: Bool) {
        var cambiato = false
        for i in messages.indices {
            guard let t = messages[i].tasti, t.cosa == cosa, (t.scelta ?? "").isEmpty else { continue }
            messages[i].tasti?.scelta = t.voci.first { $0.frase == (si ? TastiChat.si : TastiChat.no) }?.testo ?? ""
            cambiato = true
        }
        if cambiato { save() }
    }
    /// Hai scritto invece di toccare: se la domanda che avevi davanti adesso e' chiusa, si vede anche nei suoi tasti.
    func segnaScritta(_ testo: String, _ vista: UUID?) {
        guard let i = messages.firstIndex(where: { $0.id == vista }), let t = messages[i].tasti, (t.scelta ?? "").isEmpty, t.tipo != .scheda, !vale(messages[i]) else { return }
        func piega(_ s: String) -> String { ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .,!'\"")) }
        let r = ComandoPiano.leggi(testo), n = Int(piega(testo))
        messages[i].tasti?.scelta = (t.voci.first { piega($0.frase) == piega(testo) || piega($0.testo) == piega(testo) }
            ?? t.voci.first { $0.frase == TastiChat.si && r == .si || $0.frase == TastiChat.no && r == .no }
            ?? n.flatMap { t.tipo == .istruzioni && t.voci.indices.contains($0 - 1) ? t.voci[$0 - 1] : nil })?.testo ?? ""
        save()
    }
}
