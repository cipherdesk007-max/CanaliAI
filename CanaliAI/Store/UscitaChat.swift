import Foundation

/// A video pronto: il video, il confronto con l'esempio, e una domanda sola su quando pubblicarlo.
/// UNIONE con v3-manager: `scegliUscita` diventa la risposta a Domande.pubblica. `adesso` -> Regia (pubblicaApprovato), una data ->
/// publishAt e poi la stessa strada; qui non c'e' nessuna regola su cosa si puo' pubblicare, i controlli restano quelli di `carica` e `upload`.
extension ChatStore {
    /// `prima`: quello che c'e' da dire sul video (com'e' venuto, avvisi).
    func chiediUscita(_ p: VideoProject, store: AppStore, prima: String) {
        guard !Task.isCancelled else { return }
        // finche' non rispondi l'autopilota non lo tocca, e l'ora automatica non vale: la scegli tu
        var p = store.projects.first { $0.id == p.id } ?? p
        if p.status == .rendered { p.tenuto = true; p.publishAt = nil; store.update(p) }
        var testo = prima
        if let t = store.pulisciLavoro(p.id) { testo += " " + t }
        guard let c = store.channel(p.channelId) else { post(testo, projectId: p.id); return }
        guard c.isConnected else {
            post(testo + "\nLo tengo qui: \(c.title) non e' ancora collegato a YouTube. Collegalo in Canali e scrivimi \"pubblica\".", projectId: p.id); return
        }
        let x = proposta(p, c, store)
        var nota = c.privacy == .public ? nil : "Il canale nell'app e' impostato su \(c.privacy == .private ? "Privato" : "Non in elenco"): \"Pubblico adesso\" lo carica cosi'. Se lo programmi, YouTube lo rende pubblico a quell'ora."
        if let q = store.quotaBlockedUntil, q > Date() { nota = [nota, "La quota di YouTube per oggi e' finita: posso caricarlo \(SceltaUscita.detta(q))."].compactMap { $0 }.joined(separator: "\n") }
        var m = ChatMessage(fromUser: false, text: testo + "\n" + SceltaUscita.messaggio(x, privato: nota), projectId: p.id)
        m.uscita = x
        messages.append(m)
        save()
    }

    /// L'ora consigliata: dopo che la quota si azzera, e lontana da quelle proposte per altri video che aspettano risposta.
    private func proposta(_ p: VideoProject, _ c: Channel, _ store: AppStore) -> SceltaUscita.Proposta {
        let aperte = Dictionary(messages.compactMap { m in m.uscita.map { ($0.video, $0.quando) } }) { $1 }
        let tutti = store.projects.map { y in var y = y; if y.publishAt == nil, y.status == .rendered { y.publishAt = aperte[y.id] }; return y }
        return SceltaUscita.proponi(p, canale: c, tutti: tutti, adesso: max(Date(), store.quotaBlockedUntil ?? .distantPast))
    }
    /// L'ora che c'era non va piu' bene: si richiede, non si manda a YouTube una data passata.
    func richiediUscita(_ p: VideoProject, _ perche: String, store: AppStore) {
        guard let c = store.channel(p.channelId) else { return }
        var p = p
        p.publishAt = nil; p.tenuto = true
        store.update(p)
        for i in messages.indices where messages[i].uscita?.video == p.id { messages[i].uscita = nil }
        let y = proposta(p, c, store)
        var m = ChatMessage(fromUser: false, text: perche + " Ti consiglio \(SceltaUscita.detta(y.quando)): va bene? Oppure dimmi un altro momento.", projectId: p.id)
        m.uscita = y
        messages.append(m)
        save()
    }
    /// C'e' una domanda senza risposta su questo video: nessuno lo carica da solo.
    func aspettaRisposta(_ video: UUID) -> Bool { messages.contains { $0.uscita?.video == video } }

    /// La domanda ancora aperta: solo se e' l'ultima cosa detta dall'app in questa conversazione e il video aspetta davvero.
    func uscitaAperta(_ c: UUID, store: AppStore) -> ChatMessage? {
        guard let m = messages.di(c).last(where: { !$0.fromUser && $0.attivita == nil }), let x = m.uscita,
              caricamenti[x.video] == nil, store.projects.first(where: { $0.id == x.video })?.status == .rendered else { return nil }
        return m
    }
    /// true = la frase era la risposta e ci pensa lei.
    func rispostaUscita(_ testo: String, store: AppStore) async -> Bool {
        guard let m = uscitaAperta(ContestoChat.conversazione ?? Conversazione.generale, store: store), let x = m.uscita else { return false }
        let p = store.projects.first { $0.id == x.video }, c = p.flatMap { store.channel($0.channelId) }
        let ore = c.map { c in ScheduleStudy.ranking(store.projects.filter { $0.channelId == c.id }, long: p?.isLong ?? false).map(\.hour) } ?? []
        guard let r = SceltaUscita.leggi(testo, proposta: x, ore: ore) else { return false }
        await scegliUscita(r, m.id, store: store)
        return true
    }
    /// Dai tasti sotto al video.
    func tastoUscita(_ r: SceltaUscita.Risposta, _ messaggio: UUID, store: AppStore) {
        collega(store)
        let c = messages.first { $0.id == messaggio }?.conversazione ?? aperta
        Task { await ContestoChat.$conversazione.withValue(c) { await scegliUscita(r, messaggio, store: store) } }
    }

    func scegliUscita(_ r: SceltaUscita.Risposta, _ messaggio: UUID, store: AppStore) async {
        guard let i = messages.firstIndex(where: { $0.id == messaggio }), let x = messages[i].uscita,
              var p = store.projects.first(where: { $0.id == x.video }), p.status == .rendered, caricamenti[p.id] == nil else { return }
        func ancora(_ t: String, _ nuova: SceltaUscita.Proposta? = nil) {   // la domanda resta aperta, sul messaggio nuovo
            messages[i].uscita = nil
            var m = ChatMessage(fromUser: false, text: t)
            m.uscita = nuova ?? x
            messages.append(m)
            save()
        }
        func programma(_ d: Date, _ nota: String?) async {
            // con la quota finita si carica solo dopo: un'ora che viene prima non si puo' rispettare
            let q = store.quotaBlockedUntil.flatMap { $0 > Date() ? $0 : nil }
            if let q, d < q.addingTimeInterval(SceltaUscita.anticipo) {
                richiediUscita(p, "\(SceltaUscita.detta(d).prefix(1).uppercased() + SceltaUscita.detta(d).dropFirst()) non si puo': la quota di YouTube e' finita e si azzera \(SceltaUscita.detta(q)), prima non lo posso caricare.", store: store); return
            }
            messages[i].uscita = nil
            p.publishAt = d
            store.update(p)
            if q == nil || nota != nil { post((q == nil ? "Va bene: lo carico adesso e YouTube lo pubblica \(SceltaUscita.detta(d))." : "Va bene, \(SceltaUscita.detta(d)).") + (nota.map { " (\($0.prefix(1).uppercased() + $0.dropFirst()).)" } ?? "")) }
            await carica(p, store: store, per: d)
        }
        switch r {
        case .adesso:
            messages[i].uscita = nil
            p.publishAt = nil
            store.update(p)
            await carica(p, store: store)
        case .consigliato:
            if x.quando < Date().addingTimeInterval(SceltaUscita.anticipo), let c = store.channel(p.channelId) {
                let y = proposta(p, c, store)
                ancora("Quell'ora e' passata o troppo vicina. Adesso ti consiglio \(SceltaUscita.detta(y.quando)): va bene?", y)
            } else { await programma(x.quando, nil) }
        case .programma(let d, let nota): await programma(d, nota)
        case .altro: ancora("Dimmi quando, per esempio \"domani alle 18\", \"venerdi' sera\" o \"il 3 gennaio alle 12:30\".")
        case .no(let t): ancora(t)
        case .tieni:
            messages[i].uscita = nil
            p.tenuto = true
            p.publishAt = nil
            store.update(p)
            post("Va bene, lo tengo pronto nell'app e non lo pubblico. Quando vuoi scrivimi \"pubblica\".")
        }
    }
}

extension VideoProject {
    /// I fatti vengono da un sito solo, ed e' Wikipedia: si dice.
    var soloWikipedia: Bool { fonti.map { !$0.isEmpty && $0.allSatisfy { Fiducia.gruppo(URL(string: $0.url)?.host ?? $0.sito) == "wikipedia.org" } } ?? false }
}
