import Foundation

// "Fai un video con questo testo: ...": le parole sono tue e si leggono cosi' come sono (Agents/CopioneMio.swift). In chat si passa di qui prima di
// ogni altra lettura del messaggio: quello che c'e' scritto nel testo non diventa mai un comando. I no veri valgono anche qui.
extension ChatStore {
    private func attesaTesto(_ c: UUID) -> (testo: String?, comando: String, quando: Date)? { testoInAttesa[c].flatMap { Date().timeIntervalSince($0.quando) < 3600 ? $0 : nil } }

    /// Questo messaggio e' un testo tuo, o la risposta su che cosa farne: niente comandi veloci.
    func eTestoMio(_ t: String, in c: UUID) -> Bool {
        if domandaIstruzioni(c, t) { return false }
        if CopioneScene.somiglia(t) { return true }
        if let a = attesaTesto(c), a.testo == nil ? CopioneMio.sembraTesto(t) : CopioneMio.risposta(t) != nil { return true }
        return CopioneMio.leggi(t) != nil
    }

    /// Una delle otto domande del canale e' aperta: la risposta puo' essere una lista ("Voce: ... Immagini: ..."), e la prende chi l'ha fatta. Un prompt intero, con l'argomento o il protagonista, resta un prompt.
    private func domandaIstruzioni(_ c: UUID, _ t: String) -> Bool {
        guard attesaTesto(c) == nil, let x = negozio?.channel(c)?.istruzioni, x.numero != nil, x.messaggio != nil else { return false }
        if let s = CopioneScene.leggi(t) { return s.argomento.isEmpty && s.protagonista == nil && s.canale == nil }
        return CopioneScene.somiglia(t)
    }

    /// true = ci ho pensato io.
    func testoMio(_ t: String, store: AppStore) async -> Bool {
        let c = conversazioneOra
        if domandaIstruzioni(c, t) { return false }
        // voce e scene ci sono ma scritte in un modo che non leggo: si dice come, invece di inventare un altro video
        if CopioneScene.somiglia(t) { testoInAttesa[c] = nil; if !vietato(t) { post(CopioneScene.formato) }; return true }
        let a = attesaTesto(c), r = CopioneMio.leggi(t)
        testoInAttesa[c] = nil
        if r != nil, vietato(t) { return true }     // anche le parole del comando: "copia il copione di..."
        if let a {
            if let x = a.testo {
                switch CopioneMio.risposta(t) {
                case .leggi: await leggiTesto(x, a.comando, store: store); return true
                case .fonte: await videoDallaFonte(x, domanda: CopioneMio.titolo(x).titolo, detto: a.comando, store: store); return true
                case .no: post("Va bene, non ne faccio niente."); return true
                case .nonChiaro: chiediTesto(x, a.comando); return true
                case nil: break
                }
            } else if r == nil, CopioneMio.sembraTesto(t) { await leggiTesto(t, a.comando, store: store); return true }
        }
        switch r {
        case .leggi(let x, let q): await leggiTesto(x, q, store: store)
        case .ambiguo(let x, let q) where !q.isEmpty: chiediTesto(x, q)
        case .manca(let q):
            testoInAttesa[c] = (nil, q, Date())
            post("Va bene: incolla qui il testo e lo leggo parola per parola. Per uno Short servono dai 20 ai 100 secondi, circa 50-240 parole.")
        default: return false
        }
        return true
    }
    /// Un testo lungo incollato senza dire che cosa farne. Non se l'app ne aspettava uno per un'altra cosa.
    func testoNudo(_ t: String, store: AppStore) -> Bool {
        let c = conversazioneOra
        guard case .ambiguo(let x, "")? = CopioneMio.leggi(t), attesaFonte[c] == nil, LavoriStore.shared.inAttesa(c) == nil, domandaAperta == nil else { return false }
        chiediTesto(x, "")
        return true
    }
    /// L'elenco dei no e gli interruttori: valgono prima di tutto, sul testo e su come lo chiedi.
    private func vietato(_ x: String) -> Bool {
        let x = CopioneScene.perControllo(x) ?? x     // le chiavi del formato non sono richieste
        guard let no = NoVero.trova(x)?.risposta(x) ?? Permessi.ora.ferma(x).map(Permessi.spento) else { return false }
        post(no); return true
    }
    private func chiediTesto(_ x: String, _ comando: String) {
        if vietato(x) { return }
        testoInAttesa[conversazioneOra] = (x, comando, Date())
        post(CopioneMio.domanda, tasti: .init(.testo, [.init("Leggilo parola per parola", "1"), .init("Usalo come fonte", "2"), .init("Lascia stare", TastiChat.no)]))
    }

    private func leggiTesto(_ x: String, _ comando: String, store: AppStore) async {
        if vietato(x) { return }
        let m = store.misuraTesto(x), scene = CopioneScene.leggi(x), suo = scene.flatMap { s in s.canale.flatMap { Self.canaleScritto($0, store.channels) } ?? Self.canaleDetto(s.richiesta, store.channels) }
        let a = ChatBrain.Action(name: CopioneMio.azione, channel: suo?.title, topic: CopioneMio.titolo(x).titolo, value: x)
        guard let no = CopioneMio.avviso(m) else {
            if let s = scene {
                post("Ho letto il tuo prompt: \(s.frasi.count) frasi con le loro scene." + (CopioneScene.dice(s.manca).map { " Che cosa manca:\n\($0)" } ?? ""))
                if let n = s.canale, suo == nil { post("Non hai un canale che si chiama \"\(n)\": lo faccio per \(canaleDellaChat(detto: "", store: store)?.title ?? store.channels.first { $0.contentMix != .shorts }?.title ?? store.channels.first?.title ?? "un canale nuovo").") }
            }
            await perform(a, store: store, said: suo.map { "per il canale \"\($0.title)\"" } ?? (scene == nil ? comando : "")); return
        }
        guard m.parti.count > 1 else { post(no); return }
        var b = a; b.field = Self.confermata
        chiedi(no + "\nLi faccio, uno dopo l'altro? Scrivi \"si'\".", .crea(b, detto: comando))
    }

    /// "... per il canale Aperto a Meta'": quello nominato dopo la parola canale. Vince il nome piu' lungo.
    static func canaleDetto(_ s: String, _ C: [Channel]) -> Channel? {
        let t = " " + ScriptParser.words(s).joined(separator: " ") + " "
        return C.filter { c in let n = ScriptParser.words(c.title).joined(separator: " "); return !n.isEmpty && t.contains(" canale \(n) ") }.max { $0.title.count < $1.title.count }
    }
    /// "Aperto a Metà", "aperto a meta'": lo stesso canale.
    static func canaleScritto(_ n: String, _ C: [Channel]) -> Channel? {
        func p(_ s: String) -> String { ScriptParser.words(ScriptParser.fold(s.replacingOccurrences(of: "\u{2019}", with: "'"))).joined(separator: " ") }
        let k = p(n)
        return k.isEmpty ? nil : C.first { p($0.title) == k } ?? C.first { !p($0.title).isEmpty && (" " + k + " ").contains(" " + p($0.title) + " ") }
    }

    /// `value` e' il testo. Se e' troppo lungo hai gia' detto si' a dividerlo.
    func creaCopione(_ a: ChatBrain.Action, canale: Channel?, detto: String, store: AppStore) async {
        guard let testo = a.value, !testo.isEmpty else { return }
        corrente?.azione = a
        if !store.libero { rimanda(a, detto: detto, "Sto lavorando (\(store.busy ?? "autopilota")): il video col tuo testo e' in coda, lo faccio appena finisco."); return }
        var c = canale
        if c == nil { let ai = Channel.aiPreset(); store.update(ai); c = ai; post("Non avevi canali: ho creato \"AI Spiegata\".") }
        guard let c, store.puoProdurre(c, .utente) else { return }
        let m = store.misuraTesto(testo), (titolo, corpo) = CopioneMio.titolo(testo), parti = m.parti.count > 1 ? m.parti : [corpo]
        for (i, x) in parti.enumerated() {
            let foto = MediaScena.shared.haPronti
            guard !Task.isCancelled else { return }
            guard var p = await store.creaDalTesto(channel: c, testo: x, titolo: parti.count > 1 ? "\(titolo) (parte \(i + 1))" : titolo, conFoto: foto) else {
                post("Non ho fatto il video. \(store.createFailure)"); return
            }
            if p.giro == true { await store.presentaScheda(p, chat: self); continue }
            if foto, MediaScena.shared.monta(&p) { store.update(p) }
            post((p.fuoriCatalogo.map { $0 + " " } ?? "") + "Lo faccio con le scene di prima, con le tue parole. I fatti non li ho controllati: guardalo prima di pubblicarlo.", projectId: p.id)
            await store.render(p)
            guard let q = store.projects.first(where: { $0.id == p.id }) else { return }
            if q.status == .rendered { chiediUscita(q, store: store, prima: "Pronto!") } else { post(Self.nonPronto(q), projectId: q.id) }
        }
    }
}
