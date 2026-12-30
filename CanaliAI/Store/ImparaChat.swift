import Foundation

// La chat con "Cosa puo' fare la tua AI" (Permessi.swift) e "Cosa ha imparato" (ImparaStore.swift). Due soli agganci:
// `primaDiTutto` in ChatCoda.avanti, prima di qualsiasi altra lettura del messaggio, e `ferma` in cima a ChatStore.perform.
extension ChatStore {
    /// Il primo passo di `invia`, prima di comandi, regole, coda e testi lunghi: chi ha bisogno adesso ha il numero subito, anche con un video in lavorazione
    /// o la coda in pausa. Quel messaggio non fa altro; la chat resta aperta. Di un testo da leggere in un video si guarda solo se e' un addio.
    func aiutoSubito(_ testo: String, media: [ChatMedia], in c: UUID) -> Bool {
        let a: String?
        if case .leggi(let t, _)? = CopioneMio.leggi(testo) { a = AiutoSubito.addio(CopioneScene.leggi(t)?.testo ?? t) } else { a = aiuto(testo, in: c) }
        guard let a else { return false }
        scrivi(testo, media: media.isEmpty ? nil : media, in: c)
        ContestoChat.$conversazione.withValue(c) { post(a) }
        return true
    }
    /// La risposta con il numero. Quella di Fiuto, che puo' sbagliare, non si ripete se il numero e' appena stato dato: "grazie, sto un po' meglio" merita una risposta vera.
    /// Allora parla il modello, ma da quel messaggio non parte lo stesso nessuna azione (ChatStore.answer).
    private func aiuto(_ testo: String, in c: UUID) -> String? {
        AiutoSubito.regola(testo) ?? (messages.filter { $0.conversazione == c }.suffix(10).contains { !$0.fromUser && AiutoSubito.eSua($0.text) } ? nil : AiutoSubito.forse(testo))
    }
    /// true = il messaggio e' gia' stato servito.
    func primaDiTutto(_ testo: String, store: AppStore) async -> Bool {
        if let a = aiuto(testo, in: ContestoChat.conversazione ?? aperta) { post(a); return true }
        // 1. l'elenco chiuso dei no: vale prima del modello e anche per una foto con la didascalia
        if let no = NoVero.trova(testo) { post(no.risposta(testo)); return true }
        // 2. gli interruttori, a voce
        if let c = Permessi.comando(testo) { imposta(c.voce, c.acceso, store: store); return true }
        // "accendi l'autopilota" con l'interruttore spento: si riaccende qui (poi l'ordine va avanti da solo), se no si girerebbe a vuoto
        if !Permessi.ora.autopilota, OrdineChiaro.autopilota(testo) == true { imposta(.autopilota, true, store: store) }
        if ChatBrain.quickIntent(testo)?.name.hasPrefix("crea_") == true, let v = Permessi.ora.ferma(testo) { post(Permessi.spento(v)); return true }
        if Self.isBrowserTask(testo), let v = Permessi.ora.ferma(azione: "naviga") { post(Permessi.spento(v)); return true }
        // 3. video da capire, strumenti gratis, GitHub, studio, domande di oggi (SapereChat.swift)
        if await sapere(testo, store: store) { return true }
        // 4. le abilita'
        if await comandoAbilita(testo, store: store) { return true }
        if RichiestaImpara.capitoli(testo) { capitoliAdesso(testo, store: store); return true }
        if let r = RichiestaImpara.leggi(testo) { await impara(r, store: store); return true }
        return false
    }
    func imposta(_ v: Permessi.Voce, _ acceso: Bool, store: AppStore) {
        var p = Permessi.ora; p[keyPath: v.tasto] = acceso; Permessi.ora = p
        if v == .autopilota, !acceso, store.autopilotRunning { store.stopAutopilot() }
        post("\(v.nome): \(acceso ? "acceso" : "spento"). \(v.spiega(acceso))")
    }

    /// In cima a `perform`: anche un'azione decisa dal modello, o confermata col si', passa dalle scelte dell'utente.
    func ferma(_ a: ChatBrain.Action, detto: String) -> Bool {
        let p = Permessi.ora, crea = a.name.hasPrefix("crea_") && a.name != "crea_canale", cosa = [detto, a.topic ?? ""].joined(separator: "\n")
        if let v = p.ferma(azione: a.name) ?? (crea ? p.ferma(cosa) : nil) { post(Permessi.spento(v)); return true }
        if a.name == "autopilota", !p.autopilota, a.value?.lowercased() != "off", OrdineChiaro.autopilota(detto) != false { post(Permessi.spento(.autopilota)); return true }
        // l'argomento puo' averlo scritto il modello: anche lui passa dall'elenco
        if crea, let no = NoVero.trova(a.topic ?? "") { post(no.risposta(cosa)); return true }
        if crea, p.chiede == .sempre, a.field != Self.confermata, a.field != Self.senzaNonCapite {
            var b = a; b.field = Self.confermata
            chiedi("Faccio \(a.name == "crea_lungo" ? "il video lungo" : a.name == "crea_storia" ? "la storia" : "lo Short")\(a.topic.map { ": \"\($0)\"" } ?? "")? Scrivi \"si'\" per farlo.", .crea(b, detto: detto))
            return true
        }
        return false
    }
    static let confermata = "ok"
    /// Hai gia' risposto "si', fallo lo stesso" su quello che non so fare: vale anche come conferma.
    static let senzaNonCapite = "senzaNonCapite"

    /// I modelli non ci sono ancora tutti: si dice prima di cominciare, non dopo dieci minuti. Lo mette ScaricoTutto. nil = c'e' tutto.
    static var modelliMancanti: (@MainActor () -> (testo: String, siPuo: Bool)?)?
    /// Si stanno scaricando in questo momento (non in pausa, non fermi per la rete).
    static var modelliInArrivo: (@MainActor () -> Bool)?
    /// La richiesta a cui l'abbiamo gia' detto: se dice di si', o la rifa' uguale, si fa coi modelli che ci sono, e per un'ora non lo si richiede.
    static var senzaModelli: String?
    static var senzaModelliFino = Date.distantPast
    func mancaAI(_ a: ChatBrain.Action, detto: String) -> Bool {
        guard let m = Self.modelliMancanti?() else { Self.senzaModelli = nil; return false }
        guard m.siPuo else { post(m.testo); return true }
        let questa = [detto, a.topic ?? ""].joined(separator: "\n")
        if Self.senzaModelli == questa { Self.senzaModelli = nil; Self.senzaModelliFino = Date().addingTimeInterval(3600) }
        if Date() < Self.senzaModelliFino { return false }
        Self.senzaModelli = questa
        chiedi(m.testo, .crea(a, detto: detto))
        return true
    }

    // MARK: imparare

    func impara(_ r: RichiestaImpara, store: AppStore) async {
        let archivio = ImparaStore.shared
        if let a = archivio.gia(r) { post("Questo lo so gia' fare: **\(a.nome)**.\n\(Self.cosaFa(a))\nPer rifarlo da capo scrivi \"dimentica \(a.nome)\" e poi richiedimelo."); proponi(r, a); return }
        if !Permessi.ora.internet { post(Permessi.spento(.internet)); return }
        let scheda = apri(.ricerca, "Imparo: \(r.cosa)")
        let video = store.projects.filter { !$0.shots.isEmpty && ($0.channelId == canaleDellaChat(detto: r.testo, store: store)?.id || canaleDellaChat(detto: r.testo, store: store) == nil) }.max { $0.createdAt < $1.createdAt }
        let chi = Imparatore(ImparaStore.strumenti(store.engine)) { [weak self] t in await self?.passo(scheda, t) }
        let e = await chi.impara(r, conosciute: archivio.abilita, su: video)
        guard !Task.isCancelled else { chiudi(scheda, ok: false); return }
        switch e {
        case .imparata(let a):
            archivio.metti(a)
            chiudi(scheda, ok: true, nota: a.stato == .daProvare ? "passi scritti, da provare" : "imparata e provata")
            let siti = Array(Set(a.fonti.map(\.sito))).sorted().joined(separator: ", ")
            if a.stato == .daProvare {
                post("Ho scritto i passi, ma non li ho ancora provati: **\(a.nome)**.\n\(Self.cosaFa(a))\nLetto su: \(siti).\nScrivi \"prova \(a.nome)\" e li faccio nel browser davanti a te. Poi dimmi \"ha funzionato\" o \"non ha funzionato\".", tasti: .comando(.init("Prova", "prova \(a.nome)")))
            } else {
                post("Imparato: **\(a.nome)**.\n\(Self.cosaFa(a))" + (a.prova.isEmpty ? "" : "\nLa prova:\n\(a.prova)") + (siti.isEmpty ? "" : "\nLetto su: \(siti).") + "\nLo uso \(a.campo == .strumento ? "" : "da sola ")\(a.quandoDetto). Lo trovi in Impostazioni > Cosa ha imparato.")
                proponi(r, a)
            }
        case .manca(let m):
            archivio.manca(m)
            chiudi(scheda, ok: false, nota: "non ci riesco")
            post("Non ci riesco (non e' vietato). Mi manca \(m.manca).\nLa cosa piu' vicina che posso fare: \(m.vicino).\nL'ho segnato in Impostazioni > Cosa ha imparato.")
        case .no(let n): chiudi(scheda, ok: false); post(n.risposta(r.testo))
        case .caldo: chiudi(scheda, ok: false, nota: "telefono troppo caldo"); post("Il telefono e' troppo caldo adesso: lascialo raffreddare e richiedimelo.")
        case .fermata: chiudi(scheda, ok: false)
        }
    }
    /// "…e usalo", con un argomento preciso: si chiede, non si parte.
    private func proponi(_ r: RichiestaImpara, _ a: Abilita) {
        guard r.usaSubito, a.stato == .attiva, !r.tema.isEmpty else { return }
        let tema = r.tema.joined(separator: " ")
        chiedi("Ne faccio subito uno Short su \(tema), usando questo? Scrivi \"si'\".", .crea(.init(name: "crea_short", topic: tema, field: Self.confermata), detto: "fai uno short su \(tema)"))
    }
    static func cosaFa(_ a: Abilita) -> String { (a.leve.map(\.testo) + a.consigli).map { "- \($0)" }.joined(separator: "\n") }

    // MARK: comandi

    private func comandoAbilita(_ testo: String, store: AppStore) async -> Bool {
        let t = ScriptParser.fold(testo).replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!?")), archivio = ImparaStore.shared
        func c(_ p: String) -> Range<String.Index>? { t.range(of: p, options: .regularExpression) }
        if c(#"^(?:che )?cos(?:a|')(?: tu)? ?(?:hai|ha) imparato(?: a fare)?$|^(?:mostra(?:mi)? |elenca )?(?:le )?(?:tue )?abilita'?$|^cosa sai fare di nuovo$"#) != nil {
            if archivio.abilita.isEmpty { post("Ancora niente. Prova con \"impara a fare le miniature con meno testo\".") } else {
                post("Ho imparato:\n" + archivio.abilita.map { "- **\($0.nome)** (\($0.campo.nome.lowercased())): \($0.stato == .spenta ? "spenta" : $0.stato == .daProvare ? "da provare" : "la uso \($0.quandoDetto)")" }.joined(separator: "\n"))
            }
            return true
        }
        if let r = c(#"^(?:dimentica|cancella|togli) (?:l'abilita'? |quello che hai imparato su |come si |di aver imparato )"#) ?? (archivio.abilita.contains { t.hasPrefix("dimentica ") && ScriptParser.fold($0.nome) == String(t.dropFirst(10)) } ? c("^dimentica ") : nil) {
            guard let a = archivio.cerca(String(t[r.upperBound...])) else { post("Non ho imparato niente con questo nome. Scrivi \"cosa hai imparato\" per l'elenco."); return true }
            archivio.cancella(a.id, engine: store.engine); post("Dimenticato: \(a.nome)."); return true
        }
        if let r = c(#"^(?:prova|riprova|usa) (?:l'abilita'? )?"#), let a = archivio.abilita.first(where: { ScriptParser.fold($0.nome) == String(t[r.upperBound...]) }) ?? (t.contains("abilita") ? archivio.cerca(String(t[r.upperBound...])) : nil) {
            await prova(a, store: store); return true
        }
        // "usa Grafico delle visite con 3, 5, 8": lo strumento del laboratorio coi tuoi dati, senza AI
        if let a = archivio.abilita.first(where: { $0.campo == .strumento && t.hasPrefix("usa " + ScriptParser.fold($0.nome) + " con ") }), let id = a.programma {
            guard a.stato != .spenta else { post("\(a.nome) e' spenta: la riaccendi in Impostazioni > Cosa ha imparato."); return true }
            let dati = testo.range(of: " con ", options: .caseInsensitive, range: (testo.index(testo.startIndex, offsetBy: min(testo.count, 4 + a.nome.count), limitedBy: testo.endIndex) ?? testo.startIndex)..<testo.endIndex).map { String(testo[$0.upperBound...]) } ?? ""
            let r = await ImparaStore.strumenti(store.engine).laboratorio?.usa(id, dati) ?? .init(ok: false, testo: "il laboratorio non c'e' su questo telefono", suaColpa: false)
            if r.ok || r.suaColpa { archivio.cambia(a.id) { $0.esito(r.ok, r.ok ? nil : r.testo) } }
            post(r.ok ? r.testo : "Non riuscita: \(r.testo)")
            // i disegni si vedono qui, e restano finche' c'e' il messaggio
            if !r.immagini.isEmpty, let i = messages.lastIndex(where: { !$0.fromUser }) { messages[i].media = r.immagini.map { ChatMedia(video: false, anteprima: $0, fotogrammi: [$0]) }; save() }
            return true
        }
        if let r = c(#"^(?:si'?,? |no,? )?(non )?ha funzionato$|^(?:no,? )?(?:non funziona|non va)$"#), let a = archivio.abilita.first(where: { $0.stato == .daProvare && $0.problema == Self.inProva }) {
            let ok = !t[r].contains("non ")
            archivio.cambia(a.id) { $0.esito(ok, "l'hai provata e non ha funzionato"); if ok { $0.stato = .attiva } }
            post(ok ? "Bene: \(a.nome) e' imparata." : archivio.abilita.first { $0.id == a.id }?.stato == .spenta ? "Due volte non ha funzionato: \(a.nome) l'ho spenta. Scrivi di nuovo \"impara a …\" e cerco altri passi." : "Segnato. Se vuoi riprovare scrivi \"prova \(a.nome)\"; se fallisce ancora la spengo.")
            return true
        }
        return false
    }
    static let inProva = "aspetto che tu mi dica se ha funzionato"

    /// Anche dal tasto "Prova" della pagina.
    func prova(_ a: Abilita, store: AppStore) async {
        if a.campo == .sito, a.nome.hasPrefix("Tutorial: ") {      // passi visti in un video: li fai tu, il browser non c'entra
            ImparaStore.shared.cambia(a.id) { $0.stato = .daProvare; $0.problema = Self.inProva }
            post("Provali tu, uno alla volta:\n" + a.consigli.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") + "\nHa funzionato? Scrivi \"ha funzionato\" o \"non ha funzionato\"."); return
        }
        if a.campo == .sito {
            if let v = Permessi.ora.ferma(azione: "naviga") { post(Permessi.spento(v)); return }
            ImparaStore.shared.cambia(a.id) { $0.stato = .daProvare; $0.problema = Self.inProva }
            // il browser chiede da solo la conferma per pagare, cancellare e pubblicare
            _ = await naviga(a.richiesta, hint: a.consigli.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: " "), store: store)
            post("Ha funzionato? Scrivi \"ha funzionato\" o \"non ha funzionato\".", tasti: .init(.impara, [.init("Ha funzionato", "ha funzionato"), .init("Non ha funzionato", "non ha funzionato")])); return
        }
        let scheda = apri(.altro, "Provo: \(a.nome)"), video = store.projects.filter { !$0.shots.isEmpty }.max { $0.createdAt < $1.createdAt }
        do {
            let e = try await Imparatore(ImparaStore.strumenti(store.engine)) { [weak self] t in await self?.passo(scheda, t) }.prova(a, su: video ?? Imparatore.esempio)
            chiudi(scheda, ok: e.ok, nota: e.problema)
            ImparaStore.shared.cambia(a.id) { if e.ok { $0.prova = e.testo }; $0.esito(e.ok, e.problema) }
            let spenta = ImparaStore.shared.abilita.first { $0.id == a.id }?.stato == .spenta
            post(e.ok ? "Riuscita: \(a.nome).\n\(e.testo)" : "Non riuscita: \(e.problema ?? "").\(spenta && a.stato != .spenta ? " E' la seconda di fila: l'ho spenta." : "")")
        } catch { chiudi(scheda, ok: false, nota: Task.isCancelled ? nil : error.localizedDescription) }
    }

    /// "Fai i capitoli nella descrizione": non c'e' niente da cercare, lo fa il codice coi tempi veri della voce.
    private func capitoliAdesso(_ testo: String, store: AppStore) {
        let archivio = ImparaStore.shared
        let nuova = !archivio.abilita.contains { $0.stato == .attiva && $0.quando.isEmpty && $0.leve.contains { $0.tipo == .capitoli } }
        if nuova { archivio.metti(Imparatore.abilitaCapitoli(.init(testo: testo, cosa: "capitoli nella descrizione"))) }
        let canale = canaleDellaChat(detto: testo, store: store)?.id
        let dopo = "Da adesso li metto da sola in tutti i video orizzontali e lunghi."
        guard var p = store.projects.filter({ (canale == nil || $0.channelId == canale) && !$0.shots.isEmpty && ($0.isLong || $0.format == .horizontal) }).max(by: { $0.createdAt < $1.createdAt }) else {
            post("Fatto. \(dopo) Negli Short no: YouTube li' non li mostra. Adesso non hai un video orizzontale a cui aggiungerli."); return
        }
        guard p.youtubeVideoId == nil else { post("\(dopo) \"\(p.youtubeTitle)\" e' gia' su YouTube e non lo tocco da sola."); return }
        switch Capitoli.metti(&p) {
        case .no(let perche): post("\(dopo) In \"\(p.youtubeTitle)\" non ancora: \(perche).")
        case .fatti(let righe):
            guard Capitoli.problema(p.description, durata: p.totalDuration) == nil else { post("\(dopo) In \"\(p.youtubeTitle)\" non vengono giusti, quindi non li ho messi."); return }
            store.update(p)
            if let a = archivio.abilita.first(where: { $0.leve.contains { $0.tipo == .capitoli } }) { archivio.cambia(a.id) { $0.esito(true); $0.prova = righe } }
            post("Capitoli messi in \"\(p.youtubeTitle)\":\n\(righe)\n\(dopo)", projectId: p.id)
        }
    }
}
