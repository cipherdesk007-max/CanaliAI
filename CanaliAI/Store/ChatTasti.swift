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
            switch t.cosa {
            // un ok si da' al video che hai visto: rifatto, tenuto o gia' online non vale piu'
            case .pubblica(let v)?: return g.domande.video.contains(v) && store.projects.contains { $0.id == v && $0.status == .rendered && $0.youtubeVideoId == nil }
            case .modifica(let id)?: return g.modifiche.contains { $0.id == id }
            case .proposte(let id)?: return store.channel(id).map { !Piano.proposte($0).isEmpty } ?? false
            case .idea(let id, let i)?: return store.channel(id)?.piano?.contains { $0.id == i && $0.stato == .proposta } ?? false
            case .tuttoLui(let id)?, .dettato(let id, _)?: return store.channel(id) != nil
            case .qualeCanale?, .crea?: return true
            case nil: return false
            }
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
    func attivo(_ v: TastiChat.Voce, _ m: ChatMessage) -> Bool {
        guard let t = m.tasti, vale(m) else { return false }
        if v.resta == true { return v.frase == TastiChat.apri || !inCoda(v, m) }
        guard t.scelta == nil else { return false }
        if t.tipo == .scheda, let p = negozio?.projects.first(where: { $0.id == m.projectId }) { return p.status == .draft || p.status == .failed }
        return true
    }
    func inCoda(_ v: TastiChat.Voce, _ m: ChatMessage) -> Bool { coda.contains { $0.tasto == m.id && $0.frase == v.frase } }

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
        if q.status == .rendered { chiediUscita(q, store: store, prima: "Pronto!"); return }
        post("Il rendering non e' riuscito: \(q.lastError ?? "errore sconosciuto").", tasti: .init(.scheda, [.init("Riprova", TastiChat.fallo), .init("Apri il video", TastiChat.apri, resta: true)]), projectId: p.id)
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
