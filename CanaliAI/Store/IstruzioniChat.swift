import Foundation

/// Istruire un canale dalla chat o dalla pagina "Istruzioni del canale": le due strade usano le stesse funzioni.
@MainActor
extension AppStore {
    func cambiaIstruzioni<T>(_ id: UUID, _ f: (inout Channel) -> T) -> T? {
        guard var c = channel(id) else { return nil }
        let r = f(&c)
        update(c); writeChannelFolder(c)
        return r
    }
    /// Legge i video gia' pubblicati (se il canale e' collegato) e fa la prima domanda non ancora risposta.
    func istruisci(_ id: UUID, daCapo: Bool = false) async {
        guard let c = channel(id) else { return }
        if c.isConnected { _ = try? await leggiProfilo(id) }
        cambiaIstruzioni(id) { c in
            if daCapo || c.istruzioni == nil || c.istruzioni?.passo == .fatte { IstruzioniCanale.ricomincia(&c) }
        }
        let n = Gestione.shared.profili[id]?.video.count ?? 0
        chiediIstruzioni(id, prima: c.istruzioni?.passo == .fatte || c.istruzioni == nil ? "**Istruiamo \(c.title)**\nOtto domande veloci: tocca una risposta pronta, scrivi la tua, oppure \"decidi tu\". Puoi fermarti con \"basta\" e riprendere quando vuoi." + (n > 0 ? " Ho letto i titoli di \(n) video che hai gia' pubblicato." : "") : "Riprendiamo da qui.")
    }
    /// Fa vedere la domanda di adesso nella conversazione del canale.
    func chiediIstruzioni(_ id: UUID, prima: String = "", video: UUID? = nil) {
        guard let c = channel(id), let x = c.istruzioni, x.passo != .fatte else { return }
        ContestoChat.$conversazione.withValue(id) {
            let chat = ChatStore.shared
            let pronte = x.numero == nil ? [] : IstruzioniCanale.pronte(x.passo, canale: c, letti: Gestione.shared.profili[id])
            let testo = [prima, (x.numero.map { "**\($0) di \(IstruzioniCanale.domande.count).** " } ?? "") + IstruzioniCanale.chiede(x.passo), pronte.enumerated().map { (x.passo == .ritmo ? "- " : "\($0.offset + 1). ") + $0.element }.joined(separator: "\n")]
            chat.post(testo.filter { !$0.isEmpty }.joined(separator: "\n\n"), projectId: video)
            let m = chat.ultimoDetto(id)
            cambiaIstruzioni(id) { $0.istruzioni?.messaggio = m }
            chat.tasti(.init(.istruzioni, IstruzioniCanale.pronte(x.passo, canale: c, letti: Gestione.shared.profili[id]).map { .init($0) }), su: m)
        }
    }
    /// Una risposta alla domanda di adesso (testo libero, numero o risposta pronta). Restituisce cosa dire.
    func rispondiIstruzioni(_ id: UUID, _ passo: IstruzioniCanale.Passo, _ detto: String) -> IstruzioniCanale.Esito {
        guard let c = channel(id) else { return .riprova("Il canale non c'e' piu'.") }
        let pronte = IstruzioniCanale.pronte(passo, canale: c, letti: Gestione.shared.profili[id])
        let t = ScriptParser.fold(detto).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        // "2" sceglie la seconda risposta; per "quanti video" un numero da solo e' il numero di video
        if passo != .ritmo, !pronte.isEmpty, let n = Int(t), !pronte.indices.contains(n - 1) { return .riprova("Scegli un numero da 1 a \(pronte.count), o scrivi la tua risposta.") }
        let scelta = Int(t.replacingOccurrences(of: "la ", with: "")).flatMap { passo != .ritmo && pronte.indices.contains($0 - 1) ? pronte[$0 - 1] : nil } ?? detto
        return cambiaIstruzioni(id) { IstruzioniCanale.applica(passo, scelta, a: &$0) } ?? .riprova("Il canale non c'e' piu'.")
    }

    /// Il video di prova: si scrive e si gira come gli altri, ma resta sul telefono finche' non lo pubblichi tu.
    func faiProvaCanale(_ id: UUID, argomento: String? = nil) async {
        guard let c = channel(id), c.istruzioni != nil else { return }
        await ContestoChat.$conversazione.withValue(id) {
            let chat = ChatStore.shared
            let vecchio = c.istruzioni?.prova.flatMap { v in projects.first { $0.id == v } }
            PortaUtente.shared.inChat = nil
            chat.post("Scrivo il video di prova di \(c.title). Tieni l'app aperta.")
            guard var p = await createProject(channel: c, topic: argomento ?? vecchio?.topic, kind: c.contentMix == .long ? .long : .short) else {
                if let q = PortaUtente.shared.prendi(id) {
                    chat.chiedi("Mi sono fermato. \(q.testo)\nVado avanti lo stesso?", .crea(.init(name: ChatStore.azioneProva, topic: q.domanda, field: PortaUtente.valore, value: id.uuidString), detto: "fai la prova"))
                    rimetti(id, .prova); return
                }
                chat.post("Il video di prova non e' riuscito. \(createFailure) Le risposte restano: scrivi \"fai la prova\" per riprovare, anche con un argomento tuo.", tasti: Self.rifaiProva)
                rimetti(id, .prova); return
            }
            p.tenuto = true; p.publishAt = nil         // mai online da solo, e non occupa un'uscita
            update(p)
            await render(p)
            let f = projects.first { $0.id == p.id } ?? p
            guard f.status == .rendered else {
                chat.post("Il video di prova si e' fermato: \(f.lastError ?? "non e' stato finito"). Scrivi \"fai la prova\" per riprovare.", tasti: Self.rifaiProva)
                rimetti(id, .prova); return
            }
            cambiaIstruzioni(id) { $0.istruzioni?.prova = f.id; $0.istruzioni?.passo = .giudizio }
            chiediIstruzioni(id, prima: "Ecco la prova: \"\(f.youtubeTitle)\".", video: f.id)
        }
    }
    private static var rifaiProva: TastiChat { .comando(.init("Fai la prova", "fai la prova")) }
    private func rimetti(_ id: UUID, _ p: IstruzioniCanale.Passo) {
        cambiaIstruzioni(id) { $0.istruzioni?.passo = p }
        let m = ChatStore.shared.ultimoDetto(id)
        cambiaIstruzioni(id) { $0.istruzioni?.messaggio = m }
    }
    /// nil = approvate. Il pilota resta spento: lo accende l'utente.
    func approvaIstruzioni(_ id: UUID) -> String? {
        let p = channel(id)?.istruzioni?.prova.flatMap { v in projects.first { $0.id == v } }
        return cambiaIstruzioni(id) { IstruzioniCanale.approva(&$0, prova: p) } ?? "Il canale non c'e' piu'."
    }
    /// Un canale appena collegato: invito nella sua conversazione, una volta sola.
    func invitaIstruzioni(_ id: UUID) async {
        guard let c = channel(id), c.istruzioni == nil, !c.autopilot, fullAuto else { return }
        if ContestoChat.conversazione != id, ContestoChat.conversazione != nil { ChatStore.shared.post("Le domande per istruire \(c.title) sono nella sua conversazione (menu in alto a sinistra).") }
        await istruisci(id)
    }
}

@MainActor
extension ChatStore {
    /// "istruisci Cucina Lampo", "rifai le istruzioni del canale"
    nonisolated static func vuoleIstruire(_ s: String) -> (si: Bool, daCapo: Bool) {
        let t = ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        func e(_ m: String) -> Bool { t.range(of: "^(?:\(m))", options: .regularExpression) != nil }
        if e(#"(?:rifai|rifacciamo|ricomincia|cambia|cambiamo) (?:le |con le )?istruzioni(?: d(?:el|i) .{2,60})?$"#) { return (true, true) }
        return (e(#"(?:istruisci|istruiamo|istruzioni (?:del canale|di|per)|continua(?:mo)? (?:con )?le istruzioni|riprendi(?:amo)? le istruzioni|(?:fai|facciamo) le istruzioni)(?: .{2,60})?$"#), false)
    }

    /// true = era per le istruzioni. Una frase qualsiasi e' una risposta solo se la domanda e' l'ultima cosa che hai letto.
    func rispostaIstruzioni(_ testo: String, vista: UUID?, store: AppStore) async -> Bool {
        let v = Self.vuoleIstruire(testo), mio = ContestoChat.conversazione.flatMap { store.channel($0) }
        if v.si {
            guard let c = Self.nominato(testo, store) ?? mio ?? (store.channels.count == 1 ? store.channels[0] : nil) else {
                post(store.channels.isEmpty ? "Prima serve un canale: collegalo in Canali, o dimmi \"apri un canale di...\"." : "Quale canale? Scrivi \"istruisci\" e il nome: " + store.channels.map(\.title).joined(separator: ", ") + "."); return true
            }
            if mio?.id != c.id { post("Ti faccio le domande nella conversazione di \(c.title) (menu in alto a sinistra).") }
            await store.istruisci(c.id, daCapo: v.daCapo)
            return true
        }
        guard let c = mio, let x = c.istruzioni else { return false }
        let t = ScriptParser.fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        func e(_ m: String) -> Bool { t.range(of: "^(?:\(m))$", options: .regularExpression) != nil }
        // la prova si puo' chiedere anche dopo aver parlato d'altro
        let pronto = x.passo.dopoLeDomande || IstruzioniCanale.domande.allSatisfy { x.risposte[$0.rawValue] != nil }
        if x.passo == .giudizio, x.messaggio == vista, e(#"rifall[oa]|rifai(?: tutto| il video)?|rigiral[oa]"#) {
            await perform(.init(name: Self.azioneProva, value: c.id.uuidString), store: store, said: testo); return true
        }
        if pronto, let r = t.range(of: #"^(?:fai|fammi|rifai|rifammi|rifacciamo|facciamo) (?:pure )?(?:la|il video di|un'altra|una) prova\b"#, options: .regularExpression) {
            let coda = ScriptParser.replace(#"^\s*(?:su|sul|sulla|sui|sulle|sugli|sullo|sull')\s*"#, in: String(t[r.upperBound...]), with: "")
            await perform(.init(name: Self.azioneProva, topic: coda.count >= 3 ? coda : nil, value: c.id.uuidString), store: store, said: testo)
            return true
        }
        guard x.passo != .fatte, x.messaggio != nil, x.messaggio == vista else { return false }
        if t.hasSuffix("?") || !LinkReader.links(in: testo).isEmpty && x.passo != .esempi { return false }
        if e(#"basta|ferma(?:ti)?|dopo|piu' tardi|annulla|esci|lascia stare"#) {
            store.cambiaIstruzioni(c.id) { $0.istruzioni?.messaggio = nil }
            post("Va bene, le risposte date restano. Per riprendere scrivi \"continua le istruzioni\".", tasti: .comando(.init("Continua le istruzioni", "continua le istruzioni"))); return true
        }
        if e(#"(?:torna )?indietro"#), x.numero != nil || x.passo == .prova {
            store.cambiaIstruzioni(c.id) { $0.istruzioni?.passo = IstruzioniCanale.prima(x.passo) }
            store.chiediIstruzioni(c.id); return true
        }
        if x.numero != nil {
            // un ordine chiaro per l'app in mezzo alle domande non e' una risposta: "fammi uno short sui gatti" non e' l'argomento del canale
            let scelta = IstruzioniCanale.pronte(x.passo, canale: c, letti: Gestione.shared.profili[c.id]).contains { ScriptParser.fold($0) == ScriptParser.fold(testo) }
            if !scelta, Self.ordinePerLApp(testo, x.passo) { return false }
            switch store.rispondiIstruzioni(c.id, x.passo, testo) {
            case .riprova(let s):
                post(s); let m = ultimoDetto(c.id); store.cambiaIstruzioni(c.id) { $0.istruzioni?.messaggio = m }
                tasti(.init(.istruzioni, IstruzioniCanale.pronte(x.passo, canale: c, letti: Gestione.shared.profili[c.id]).map { .init($0) }), su: m)
            case .bene(let s): store.chiediIstruzioni(c.id, prima: s)
            }
            return true
        }
        // davanti alla prova si puo' anche chiedere un altro video, o rimettere mano alle regole: non sono correzioni
        if x.passo == .giudizio, Self.altroVideo(testo) || Self.suLeRegole(testo) { return false }
        guard x.passo == .giudizio, !Self.ordinePerLApp(testo, x.passo), !e(#"(?:cosa|chi|perche'?|quale|quali|quanto|quanti|quante)\b.*"#) else { return false }
        if e(#"(?:mostra(?:mi)?|fammi (?:ri)?vedere|rivediamo|apri) (?:la prova|il video(?: di prova)?)"#) { store.chiediIstruzioni(c.id, prima: "Ecco la prova.", video: x.prova); return true }
        if e(#"(?:no[ ,]+)?(?:non (?:va|va bene|mi piace|mi convince)|brutt[oa]|male|no)(?: (?:cosi'?|per niente|molto|proprio|affatto|tanto))*"#) { store.chiediIstruzioni(c.id, prima: "Dimmi che cosa non va: le frasi, la voce, le immagini, il ritmo?"); return true }
        if e(#"(?:grazie|ok|okay|si'?|bene|bello|bella|bellissimo|bravo|brava|aspetta|un attimo|ciao|carino|niente male)(?:[ ,]+grazie)?"#) { store.chiediIstruzioni(c.id, prima: "Se il video e' a posto scrivi \"va bene cosi'\": non lo do per detto."); return true }
        if e(#"(?:(?:ok|okay|si'?|perfetto|ecco|bello|bellissimo|bene|adesso|ora)[ ,.!]+)*(?:va bene|va benissimo|mi piace|perfetto)(?: cosi'?)?(?:[ ,.!]+(?:grazie|perfetto|bello))*"#) {
            if let manca = store.approvaIstruzioni(c.id) { post(manca) }
            else { post("Istruzioni di \(c.title) finite. Adesso puoi accendere il **Pilota automatico**: e' spento, lo accendi tu qui scrivendo \"accendi il pilota automatico\" o in Canali > \(c.title). Il video di prova e' pronto: se vuoi pubblicarlo scrivi \"pubblica\".", tasti: .comando(.init("Accendi il pilota automatico", "accendi il pilota automatico")), projectId: x.prova) }
            return true
        }
        let detto = store.cambiaIstruzioni(c.id) { IstruzioniCanale.correggi(testo, a: &$0) } ?? ""
        store.chiediIstruzioni(c.id, prima: detto)
        return true
    }
    /// "fai uno Short su come si formano i fulmini": un video nuovo col suo argomento. "fai un video piu' corto" invece e' una correzione.
    nonisolated static func altroVideo(_ s: String) -> Bool {
        ScriptParser.fold(s).range(of: #"^\s*(?:(?:ok|okay|bene|perfetto|si|adesso|ora|poi|allora|dai)[ ,.!]+)*(?:fai|fammi|facciamo|crea|creami|genera|generami|prepara|preparami|gira|girami|scrivi|scrivimi|voglio|vorrei)(?: (?:adesso|ora|anche|pure))? (?:un|uno|un'altro|una) (?:(?:altro|nuovo|bel) )?(?:short|shorts|video|filmato|reel)(?: (?:nuovo|lungo|breve|corto|verticale))?\s*(?:su|sul|sullo|sulla|sulle|sui|sugli|sull'|che spieg\w+|dove spieg\w+|per spiegare|di come|:)"#, options: .regularExpression) != nil
    }
    /// "togli l'ultima regola", "che regole hai?": ci pensa RegoleChat. Le regole nuove no: qui sono correzioni alla prova.
    nonisolated static func suLeRegole(_ s: String) -> Bool {
        guard s.lowercased().contains("regol") else { return false }
        switch ComandoRegole.leggi(s) { case .elenca?, .togli?, .togliTutte?, .riaccendi?, .cambia?: return true; default: return false }
    }
    /// Un ordine chiaro per l'app, scritto mentre c'e' una domanda aperta.
    static func ordinePerLApp(_ s: String, _ p: IstruzioniCanale.Passo) -> Bool {
        if comandoEsatto(s) != nil || OrdineChiaro.autopilota(s) != nil || OrdineChiaro.pubblica(s) || OrdineChiaro.vuoleOnline(s) || Raffica.leggi(s) != nil { return true }
        if p == .ritmo || p == .decide { return false }           // "2 al giorno", "decido io": qui sono risposte
        return p == .giudizio ? perLApp(s) : !LavoriStore.eRisposta(s) && LinkReader.links(in: s).isEmpty
    }
    nonisolated static let azioneProva = "prova_canale", azioneRaffica = "raffica"
    /// "fai 10 video": se sto lavorando si mette in coda, se ci sono piu' canali si chiede quale. Mai un video solo al posto di dieci.
    func eseguiRaffica(_ a: ChatBrain.Action, store: AppStore, said: String) async {
        guard let r = Raffica.leggi(said) else { return }
        guard let c = canaleDellaChat(detto: said, store: store) ?? (store.channels.count == 1 ? store.channels[0] : nil) else {
            post(store.channels.isEmpty ? "Prima serve un canale: collegalo in Canali, o dimmi \"apri un canale di...\"." : "Per quale canale? Scrivilo nella sua conversazione (menu in alto a sinistra): " + store.channels.map(\.title).joined(separator: ", ") + "."); return
        }
        if !store.libero { rimanda(a, detto: said, "Sto lavorando (\(store.busy ?? "autopilota")): i \(r.quanti) video sono in coda, comincio appena finisco."); return }
        post("Scelgo \(r.quanti) argomenti diversi per \(c.title), poi li faccio uno dopo l'altro." + (said.lowercased().contains("domani") ? " Li preparo adesso, cosi' per domani li hai." : ""))
        post(await store.raffica(c.id, r.quanti, lunghi: r.lunghi))
    }
    func eseguiProva(_ a: ChatBrain.Action, store: AppStore, said: String) async {
        guard let id = a.value.flatMap({ UUID(uuidString: $0) }) else { return }
        if !store.libero { rimanda(a, detto: said, "Sto lavorando (\(store.busy ?? "autopilota")): il video di prova e' in coda, lo faccio appena finisco."); return }
        await store.faiProvaCanale(id, argomento: a.topic)
    }
}
