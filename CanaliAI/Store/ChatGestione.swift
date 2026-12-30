import Foundation

/// La parte della chat che gestisce i canali: chi decide, piano, profilo, commenti. I comandi semplici si capiscono senza modello
/// (ComandoPiano); quelli del modello (`idea`, `proponi`, ...) finiscono nella stessa `esegui`.
@MainActor
extension ChatStore {
    private var g: Gestione { .shared }

    /// La conversazione in cui si lavora: quella del canale, o Generale.
    var conversazioneOra: UUID { ContestoChat.conversazione ?? Conversazione.generale }
    /// L'ultima cosa detta dall'app qui (le schede dei lavori non contano): un "si'" risponde solo a quella.
    /// Durante un tocco vale la domanda toccata, finche' non dico altro.
    func ultimoDetto(_ c: UUID) -> UUID? {
        let u = messages.di(c).last { !$0.fromUser && $0.attivita == nil }?.id
        if let t = ContestoChat.tasto, t.conversazione == c, t.ultimo == u { return t.messaggio }
        return u
    }
    /// La domanda a cui risponde un "si'" scritto adesso: solo se e' l'ultima cosa che ho detto in questa conversazione.
    var domandaAperta: Domande.Aperta? { domanda(in: conversazioneOra) }
    func domanda(in c: UUID) -> Domande.Aperta? { g.domande.aperta(in: c, ultimo: ultimoDetto(c)) }

    /// Primo passo di `elabora`: la frase risponde alla domanda aperta qui? Se l'ultima cosa detta e' un lavoro di LavoriStore non c'entra.
    func rispostaAperta(_ testo: String, vista: UUID?, store: AppStore) async -> Bool {
        guard let a = domandaAperta else { return false }
        if case .qualeCanale = a.cosa { return Self.nominato(testo, store) == nil ? false : await gestisci(testo, vista: vista, store: store) }
        return Self.risponde(testo) ? await gestisci(testo, vista: vista, store: store) : false
    }
    static func risponde(_ testo: String) -> Bool {
        switch ComandoPiano.leggi(testo) { case .si?, .no?, .questa?, .scegli?, .nonChiaro?: true; default: false }
    }
    /// Detto mentre l'AI naviga: riguarda l'app, non la pagina aperta.
    static func perLApp(_ testo: String) -> Bool {
        if ComandoYouTube.leggi(testo) != nil || OrdineChiaro.rifai(testo) || OrdineMigliora.leggi(testo) != nil || ImmagineDalWeb.ordine(testo).si { return true }
        switch ComandoPiano.leggi(testo) { case .proponi?, .mostra?, .oggi?, .decide?, .detta?, .fissa?, .sposta?, .serie?, .rubrica?, .quota?: return true; default: return false }
    }
    /// Un canale nominato davvero nella frase, diverso da quello della conversazione.
    private func nominatoQui(_ testo: String, _ store: AppStore) -> Channel? {
        guard let mio = ContestoChat.conversazione, store.channel(mio) != nil else { return Self.nominato(testo, store) }
        return canaleDellaChat(detto: testo, store: store).flatMap { $0.id == mio ? nil : $0 }
    }

    /// true = ci ho pensato io, il modello non serve. `vista`: la domanda che c'era quando hai mandato il messaggio.
    func gestisci(_ testo: String, vista: UUID?, store: AppStore) async -> Bool {
        store.allineaPiani()
        let conv = conversazioneOra, aperta = domandaAperta
        if case .qualeCanale(let prima)? = aperta?.cosa {
            g.domande.chiudi(in: conv)
            guard let c = Self.nominato(testo, store) else { return false }
            if let k = ComandoCanale.leggi(prima) { cambia(k, c, detto: prima, store: store); return true }
            guard let k = ComandoPiano.leggi(prima) else { return false }
            await esegui(k, canale: c, frase: prima, store: store)
            return true
        }
        let mio = ContestoChat.conversazione.flatMap { store.channel($0) }, nome = nominatoQui(testo, store)
        guard let k = ComandoPiano.leggi(Self.senzaCanale(testo, nome ?? mio)) else { return false }
        // si' / no / questa: rispondono alla domanda aperta, altrimenti sono chiacchiere
        var si: Bool?
        switch k { case .si: si = true; case .no: si = false; case .questa(let x): si = x; default: break }
        if let si {
            if let aperta, aperta.messaggio == vista {
                // "annulla", "lascia stare", "no grazie" sotto le idee: si chiude la domanda e non si scarta niente
                if case .no = k, case .proposte = aperta.cosa, ScriptParser.words(testo) != ["no"] {
                    g.domande.chiudi(in: conv)
                    segna(aperta.cosa, false)
                    post("Va bene, restano nel piano: quando vuoi scrivi \"il piano\".", tasti: .comando(.init("Il piano", "il piano")))
                    prossimaDomanda(store)
                    return true
                }
                return await rispondi(aperta.cosa, si, store: store)
            }
            // la domanda e' cambiata, o l'app ci ha scritto sotto: non si indovina, si rifa' vedere
            guard let u = aperta ?? g.domande.ultima(in: conv), let i = messages.di(conv).firstIndex(where: { $0.id == u.messaggio }),
                  messages.di(conv)[(i + 1)...].filter(\.fromUser).count <= 1 else { return false }
            return ripeti(u.cosa, "Per non sbagliare te lo richiedo.\n", store)
        }
        var scelta = false
        switch k { case .scegli, .nonChiaro: scelta = true; default: break }
        if scelta {
            var c = nome, delleIdee = false
            if aperta?.messaggio == vista { switch aperta?.cosa { case .proposte(let id)?, .idea(let id, _)?: c = c ?? store.channel(id); delleIdee = true; default: break } }
            // un numero da solo risponde solo alla domanda sulle idee: "2" puo' essere la risposta a tutt'altro
            guard delleIdee || ComandoPiano.sceltaEsplicita(testo) else { return false }
            c = c ?? mio ?? { let x = store.channels.filter { !Piano.proposte($0).isEmpty }; return x.count == 1 ? x[0] : nil }()
            guard let c else { return false }
            if case .scegli(let a, let b, _) = k { guard !Piano.proposte(c).isEmpty || (a + b).contains(where: { Piano.idea(c, $0) != nil }) else { return false } }
            else if Piano.proposte(c).isEmpty { return false }
            await esegui(k, canale: c, frase: testo, store: store)
            return true
        }
        if case .oggi = k { post(testoOggi(store)); return true }
        if case .quota = k { post(Quota.spiega); return true }
        if case .quanti(let n, let t) = k { post("Per \(n) video su \"\(t)\" mi servono \(n) argomenti diversi. Dimmeli uno per uno, per esempio \"domani fai uno short su… e uno su…\", oppure scrivi \"fai una serie di \(n) puntate su \(t.prefix(1).lowercased() + t.dropFirst())\" e te li propongo io."); return true }
        if store.channels.isEmpty { post("Prima crea un canale: dimmi \"apri un canale di…\" e di cosa parla."); return true }
        var c = nome
        if case .proposte(let id)? = aperta?.cosa { c = c ?? store.channel(id) }
        c = c ?? mio ?? (store.channels.count == 1 ? store.channels[0] : nil)
        guard let c else {
            chiedi("Su quale canale? " + store.channels.map(\.title).joined(separator: ", "), .qualeCanale(testo))
            return true
        }
        await esegui(k, canale: c, frase: testo, store: store)
        return true
    }

    /// "domani non fare un video sui gatti": il "non" sta prima dell'ordine. "Fai uno short su cosa non fare al mare" invece e' un ordine.
    nonisolated static func vietaVideo(_ testo: String) -> Bool {
        ScriptParser.fold(testo).range(of: #"^(?:(?!\b(?:fai|fammi|facciamo|crea|prepara|voglio|vorrei|video|shorts?|su|sul|sui|sulla)\b)[^.;:])*\bnon (?:mi |ne |ci )?(?:fa|fai|fare|farmi|farne|facciamo|crea|creare|prepara|preparare|voglio|vorrei|devi)\b"#, options: .regularExpression) != nil
    }
    /// I comandi veloci di ChatBrain sono larghi ("fai" + "video"): un ordine senza argomento detto con un giorno, un "meno", un "non" o un "che" non fa partire un video a caso.
    nonisolated static func comandoSicuro(_ testo: String) -> ChatBrain.Action? {
        if vietaVideo(testo), ChatBrain.quickIntent(testo)?.name.hasPrefix("crea_") == true { return nil }
        guard let a = ChatBrain.quickIntent(testo), a.name.hasPrefix("crea_"), a.topic == nil else { return ChatBrain.quickIntent(testo) }
        let t = ScriptParser.fold(testo)
        // l'argomento lo sceglie lo Stratega: serve un ordine vero, "fai uno short", "crea un altro video lungo"
        let ordine = OrdineChiaro.comincia(testo, #"(?:(?:fai|fammi|facciamo|crea|creami|creiamo|prepara|preparami|prepariamo|genera|generami|realizza|voglio|vorrei|dammi)(?: (?:pure|subito|adesso|ancora))? )?(?:un|uno|una|n'|un')? ?(?:(?:altr[oa]|nuov[oa]|bel) )*(?:video|shorts?|corto|breve|puntata)\b"#)
        return !ordine || t.contains("?") || Quando.leggi(testo) != nil || t.range(of: #"\b(?:meno|non|che|basta|smetti|come|ieri|ultim[oa]|quell[oa])\b"#, options: .regularExpression) != nil ? nil : a
    }

    // MARK: ordini su un video che c'e' gia'

    /// Il canale di cui parla la frase (quello della chat o quello nominato) e la frase senza il suo nome.
    func canaleEFrase(_ detto: String, _ store: AppStore) -> (Channel?, String) {
        if let c = canaleDellaChat(detto: detto, store: store) { return (c, Self.senzaCanale(detto, c)) }
        guard let c = Self.nominato(detto, store), case let s = Self.senzaCanale(detto, c), s != detto else { return (nil, detto) }
        return (c, s)
    }
    /// Il giorno detto -> data vera. Restituisce anche l'errore da dire.
    func dataDetta(_ q: Quando, canale c: Channel, lungo: Bool, tranne: UUID? = nil, store: AppStore) -> (Date?, String?) {
        guard let g = q.data() else { return (nil, "Quel giorno non esiste.") }
        if let o = q.ora {
            let d = Calendar.current.date(bySettingHour: o, minute: q.minuto, second: 0, of: g)
            return d.map { $0 > Date() } == true ? (d, nil) : (nil, "Quell'ora e' gia' passata.")
        }
        guard let d = Piano.ora(giorno: g, canale: c, lungo: lungo, tutti: store.projects, occupate: Piano.occupate(store.channels, tranne: tranne)) else { return (nil, "Per quel giorno non c'e' piu' un'ora buona: dimmi un altro giorno, o un'ora precisa.") }
        return (d, nil)
    }
    func chiediAutopilota(_ acceso: Bool) {
        chiedi(acceso ? "Vuoi che accenda l'autopilota? Prepara i video da solo e, dove fa tutto lui, li pubblica. Scrivi \"si'\" per accenderlo." : "Vuoi che spenga l'autopilota? Scrivi \"si'\" per spegnerlo.",
               .crea(.init(name: "autopilota", value: acceso ? "on" : "off"), detto: acceso ? "accendi l'autopilota" : "spegni l'autopilota"))
    }
    /// "rifai l'ultimo video", "rifai quello di ieri", "rifai il video sui ricci": quello, dal copione che c'e'. Mai un video nuovo a caso.
    func rifai(_ testo: String, store: AppStore) {
        let (c, detto) = canaleEFrase(testo, store), parole = OrdineChiaro.quale(detto)
        var v = store.projects.filter { (c == nil || $0.channelId == c!.id) && !$0.shots.isEmpty }.sorted { $0.createdAt > $1.createdAt }
        guard !v.isEmpty else { post("Qui non c'e' ancora un video da rifare. Dimmi su cosa farne uno, per esempio \"fai uno Short sui ricci\"."); return }
        let tutti = v
        if OrdineChiaro.diIeri(detto) { v = v.filter { Calendar.current.isDateInYesterday($0.createdAt) } }
        v = OrdineChiaro.trova(parole, in: v)
        if OrdineChiaro.ultimo(detto) { v = Array(v.prefix(1)) }
        else if parole.isEmpty, case .pubblica(let x)? = domandaAperta?.cosa, let y = v.first(where: { $0.id == x }) { v = [y] }     // quello dell'anteprima
        guard v.count == 1, let p = v.first else {
            post((v.isEmpty ? "Non ho capito quale video rifare" : "Ce n'e' piu' di uno") + ". Scrivi \"rifai il video su …\" con le parole del titolo; per cambiarne il testo aprilo nella scheda Video.\n" + (v.isEmpty ? tutti : v).prefix(4).map { "• \($0.youtubeTitle)" }.joined(separator: "\n"))
            return
        }
        rigira(p, store)
    }
    /// Lo stesso copione, girato di nuovo.
    func rigira(_ p: VideoProject, _ store: AppStore) {
        guard p.youtubeVideoId == nil else { post("\"\(p.youtubeTitle)\" e' gia' su YouTube, e li' un video non si puo' sostituire. Se ne vuoi uno nuovo sullo stesso tema scrivi \"fai un video su \(p.topic)\".", projectId: p.id); return }
        guard p.status != .rendering, p.status != .uploading else { post("Ci sto gia' lavorando: \"\(p.youtubeTitle)\".", projectId: p.id); return }
        g.domande.togli(video: p.id)
        rifacendo = p.id
        post("\"\(p.youtubeTitle)\", con lo stesso copione (per cambiarlo aprilo nella scheda Video). " + store.rifaiVideo(p.id), projectId: p.id)
    }

    /// Un comando detto e basta, con tutta la frase riconosciuta: si esegue senza chiedere al modello. Una parola in piu' e decide il modello.
    nonisolated static func comandoEsatto(_ testo: String) -> ChatBrain.Action? {
        let t = ScriptParser.fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n"))
        func e(_ r: String) -> Bool { t.range(of: "^(?:\(r))$", options: .regularExpression) != nil }
        if e(#"stato|lo stato|a che punto (?:sei|siamo|e' il video)|(?:che )?cosa stai facendo"#) { return .init(name: "stato") }
        if e(#"(?:mostrami le |le )?statistiche|come vanno i (?:miei )?video|quante visualizzazioni (?:ho|abbiamo)(?: fatto)?"#) { return .init(name: "statistiche") }
        if e(#"(?:mostra|mostrami|fammi vedere) (?:i|gli ultimi) video|ultimi video"#) { return .init(name: "mostra") }
        if e(#"(?:le )?tendenze|cosa va forte"#) { return .init(name: "tendenze") }
        // "fammi uno short sui vulcani": tipo e argomento sono gia' tutti qui. Giorni, richieste, canali o altre frasi: decide il modello
        guard e(#"(?:fai|fammi|crea|creami|prepara|preparami) (?:uno short|un video breve|un video lungo|un video) (?:su|sui|sugli|sul|sullo|sulla|sulle|sull'|su come|su perche') ?[a-z0-9' ]{4,50}"#),
              !e(#".*\b(?:canale|oggi|domani|dopo|poi|alle|ore|minuti|secondi|con|senza|ma|non|quest[oaie]?|quell[oaie]|link|pagina|stile|come (?:il|quello|l'ultimo)|due|tre|storia)\b.*"#),
              let a = comandoSicuro(testo), a.name.hasPrefix("crea_"), a.topic != nil else { return nil }
        return a
    }

    static func nominato(_ s: String, _ store: AppStore) -> Channel? {
        ComandoCanale.nominato(s, store.channels.map(\.title)).flatMap { n in store.channels.first { $0.title == n } }
    }

    // MARK: tono, argomento e visibilita'

    /// Il canale di cui parla "il tono fallo serio": quello nominato, quello della chat, o l'unico che c'e'. nil = non si sa.
    private func bersaglio(_ k: ComandoCanale.Letto, _ conv: UUID?, _ store: AppStore) -> Channel? {
        k.canale.flatMap { n in store.channels.first { $0.title == n } } ?? conv.flatMap { store.channel($0) } ?? (store.channels.count == 1 ? store.channels[0] : nil)
    }
    /// Vince sulle regole dette in chat ("da adesso un tono serio") quando si sa di quale canale si parla.
    func eDelCanale(_ testo: String, in conv: UUID, store: AppStore) -> Bool {
        ComandoCanale.leggi(testo, titoli: store.channels.map(\.title)).map { $0.nominaCanale || bersaglio($0, conv, store) != nil } ?? false
    }
    /// true = era per le impostazioni di un canale e ho gia' risposto.
    func cambiaCanale(_ testo: String, store: AppStore) -> Bool {
        guard !store.channels.isEmpty, let k = ComandoCanale.leggi(testo, titoli: store.channels.map(\.title)) else { return false }
        if let c = bersaglio(k, ContestoChat.conversazione, store) { cambia(k, c, detto: testo, store: store) }
        else { chiedi("Su quale canale? " + store.channels.map(\.title).joined(separator: ", "), .qualeCanale(testo)) }
        return true
    }
    private func cambia(_ k: ComandoCanale.Letto, _ c: Channel, detto: String, store: AppStore) {
        if let q = ChatBrain.manca(k.azione, detto: [detto]) { post(q) } else if let v = k.valore { imposta(c, k.campo, v, aggiunge: k.aggiunge, said: detto, store: store) }
    }
    /// Cambia un'impostazione del canale: la chiamano la chat senza modello e l'azione "imposta" del modello.
    func imposta(_ canale: Channel, _ campo: String, _ v: String, aggiunge: Bool, said: String, store: AppStore) {
        var c = canale, detto: String
        switch campo.lowercased() {
        case "niche", "nicchia", "argomento":
            c.niche = aggiunge ? ComandoCanale.unisci(c.niche, v) : v; detto = "ora parla di: \(c.niche)"
        case "tone", "tono": c.tone = v; detto = "tono: \(v)"
        case "mix", "tipo":
            guard let m = ComandoCanale.tipo(v) else { post("Vuoi Shorts, video lunghi o tutti e due?"); return }
            c.mix = m; detto = m.label
        case "videosperday", "video", "video_al_giorno":
            guard let n = Int(v.filter(\.isNumber)) else { post("Quanti video al giorno vuoi? Scrivimi un numero."); return }
            c.videosPerDay = max(1, min(QuantiVideo.massimo, n)); detto = "video al giorno: \(c.videosPerDay)"
            if let a = QuantiVideo.avviso(c.videosPerDay) { post(a) }
        case "autopilot", "autopilota":
            let on = ["on", "si", "sì", "true", "attivo"].contains(v.lowercased())
            if on, OrdineChiaro.autopilota(said) != true { chiediAutopilota(true); return }
            if on, !c.autopilot, !c.pilotaPermesso { post(Channel.mancaPilota(c)); return }
            c.autopilot = on; detto = "autopilota \(on ? "acceso" : "spento")"
        case "brief", "obiettivo", "descrizione": c.brief = v; detto = "obiettivo: \(v)"
        case "privacy", "visibilita":
            guard let p = ComandoCanale.visibilita(v) else { post("Chi deve vedere i video? Tutti, solo chi ha il link, o solo tu?"); return }
            c.privacy = p; detto = "i prossimi video si caricano cosi': \(p.label.lowercased()) (\(p == .public ? "li vedono tutti" : p == .unlisted ? "li vede chi ha il link" : "li vedi solo tu")). Quelli gia' online restano com'erano"
        default: post("Questo non lo so cambiare da qui: guarda in Canali > \(c.title)."); return
        }
        store.update(c)
        post("Fatto. \(c.title), \(detto).")
    }

    /// "domani fai un video sui gatti su Cucina Lampo" -> senza "su Cucina Lampo": non e' l'argomento.
    static func senzaCanale(_ s: String, _ c: Channel?) -> String {
        guard let c else { return s }
        // "Aperto a Metà" scritto "aperto a meta'" e' lo stesso nome
        let n = c.title.map { x -> String in
            let v = NSRegularExpression.escapedPattern(for: String(x)), f = ScriptParser.fold(String(x))
            return f == String(x).lowercased() ? v : "(?:\(v)|\(f)['\u{2019}]?)"
        }.joined()
        let t = ScriptParser.replace("(?i)[ ,]*\\b(?:su|per|di|nel|sul|del)(?: (?:il |mio |tuo )*canale)? [\"\u{201C}«]?\(n)[\"\u{201D}»]?(?=$|[ ,.:!?])[,:]?", in: s, with: "")
        return ScriptParser.replace("(?i)^[\"\u{201C}«]?\(n)[\"\u{201D}»]?\\s*[,:]\\s*", in: t, with: "").trimmingCharacters(in: .whitespaces)
    }

    func chiedi(_ testo: String, _ cosa: Domande.Aperta.Cosa, projectId: UUID? = nil, image: String? = nil) {
        guard !Task.isCancelled else { return }
        post(testo, projectId: projectId, image: image)
        guard let id = messages.last?.id else { return }
        g.domande.apri(cosa, messaggio: id, in: conversazioneOra)
        tasti(per(cosa), su: id)
    }
    /// `daSola`: non l'hai chiesta tu adesso. Se c'e' gia' una domanda che aspetta un si', non la copre.
    func mostraProposte(_ testo: String, canale: UUID, daSola: Bool = false) {
        ContestoChat.nelCanale(canale) {
        if daSola, let a = domandaAperta, Domande.delicata(a.cosa) { return }           // restano nel piano e in Oggi
        chiedi(testo, .proposte(canale))
        }
    }
    /// Il video e' pronto e si decide insieme: titolo, testo e copertina da guardare. Uno alla volta: gli altri aspettano in fila.
    /// `prima`: com'e' venuto il video, detto sopra l'anteprima.
    func chiediOk(_ p: VideoProject, store: AppStore, daSola: Bool = false, prima: String? = nil) {
        guard ContestoChat.conversazione != nil else { ContestoChat.nelCanale(p.channelId) { chiediOk(p, store: store, daSola: daSola, prima: prima) }; return }
        if daSola, let a = domandaAperta, Domande.delicata(a.cosa), a.cosa != .pubblica(p.id) { g.domande.inFila(p.id); return }
        let solito = store.channel(p.channelId)?.privacy ?? .private
        let esce = p.publishAt.map { "\nUscirebbe \(ChannelFolder.dateFormat.string(from: $0))." + (solito == .public ? "" : " A quell'ora diventa pubblico, anche se di solito il canale carica come \"\(solito.label.lowercased())\".") } ?? "\nVisibilita': \(store.channel(p.channelId)?.privacy.label ?? "")."
        let dubbi = store.dubbi(p), altri = store.altriTesti(p)
        var t = (prima.map { $0 + "\n\n" } ?? "") + "**Pronto da pubblicare**\nTitolo: \(p.youtubeTitle)\nTesto: \(p.descriptionWithoutChapters)\nTag: \(p.tags.joined(separator: ", "))"
        if !altri.isEmpty { t += "\nNelle altre lingue:\n" + altri.joined(separator: "\n") }
        t += esce
        if !dubbi.isEmpty { t += "\nDa guardare: " + dubbi.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }.joined(separator: "; ") + "." }
        chiedi(t + "\nVa bene cosi'? Scrivi \"si'\", dimmi quando (\"domani alle 18\"), oppure aprilo nella scheda Video per cambiarlo.", .pubblica(p.id), projectId: p.id,
               image: p.thumbnailFile.map { "\(store.videosDir.lastPathComponent)/\($0)" })
    }
    /// Il prossimo video in fila che aspetta l'ok.
    func prossimaDomanda(_ store: AppStore) {
        guard domandaAperta == nil else { return }
        while let v = g.domande.fila.first {
            if let p = store.projects.first(where: { $0.id == v }), p.status == .rendered, p.youtubeVideoId == nil, !store.daRiprovare(p) { chiediOk(p, store: store); return }
            g.domande.togli(video: v)
        }
    }
    /// Rifa' vedere una domanda, se ha ancora senso.
    private func ripeti(_ d: Domande.Aperta.Cosa, _ prima: String, _ store: AppStore) -> Bool {
        switch d {
        case .pubblica(let v): guard let p = store.projects.first(where: { $0.id == v }), p.status == .rendered, p.youtubeVideoId == nil else { return false }; chiediOk(p, store: store)
        case .modifica(let id): guard let m = g.modifiche.first(where: { $0.id == id }) else { return false }; chiedi(prima + m.testo + "\n" + Gestione.domanda, d)
        case .pulisciTutto: chiedi(prima + "Pulisco tutto e tengo solo Google e canali? Scrivi \"si'\" per farlo.", d)
        case .proposte(let c): guard let x = store.channel(c), !Piano.proposte(x).isEmpty else { return false }; mostraProposte(prima + store.testoProposte(c), canale: c)
        case .idea(let c, let i): guard let x = store.channel(c)?.piano?.first(where: { $0.id == i && $0.stato == .proposta }) else { return false }; chiedi(prima + "Faccio il video \"\(x.testo)\"?", d)
        case .tuttoLui(let c): guard let x = store.channel(c) else { return false }; chiedi(prima + "Fa tutto lui su \(x.title)? \(ChiDecide.lui.spiega)", d)
        case .dettato(_, let l): chiedi(prima + "Vuoi un video su \(l.map { "\"\($0.testo)\"" }.joined(separator: " e "))?", d)
        case .crea(let a, _) where a.name == "autopilota": chiediAutopilota(a.value != "off")
        case .crea(let a, _) where a.value == PortaUtente.valore || a.field == PortaUtente.valore: chiedi(prima + "Nelle fonti non ho trovato conferma di \"\(Indicazioni.senzaOrdini(a.topic ?? ""))\". Faccio il video lo stesso?", d)
        case .crea(let a, _): chiedi(prima + "Faccio il video\(a.topic.map { " \"\($0)\"" } ?? "")?", d)
        case .componente(let v, _): return mostraComponenti(v, store: store)
        case .serve(let v, _): mostraComponenti(v, store: store); post("Non mi serve piu' niente per quel video: si fa con le figure che ho.", projectId: v)
        case .qualeCanale: return false
        }
        return true
    }
    /// La prima modifica pronta di un canale, con prima e dopo. Una alla volta.
    @discardableResult func chiediModifica(_ canale: UUID, immagine: String? = nil) -> Bool {
        guard ContestoChat.conversazione != nil else { return ContestoChat.nelCanale(canale) { chiediModifica(canale, immagine: immagine) } }
        guard let m = g.modifiche.first(where: { $0.canale == canale }) else { return false }
        var img = immagine
        if case .copertina(let f) = m.cosa { img = f }
        chiedi(m.testo + "\nCosta \(m.costo) punti dei \(Quota.massimo) al giorno che YouTube concede.\n" + Gestione.domanda, .modifica(m.id), image: img)
        return true
    }

    func rispondi(_ d: Domande.Aperta.Cosa, _ si: Bool, store: AppStore) async -> Bool {
        if case .proposte = d {} else { g.domande.chiudi(in: conversazioneOra); segna(d, si) }
        defer { prossimaDomanda(store) }
        switch d {
        case .pulisciTutto:
            if si { post("Va bene, comincio appena sono libera."); Pulizia.shared.pulisciTutto(store) } else { post("Va bene, non tolgo niente.") }
        case .proposte(let id):
            guard let c = store.channel(id) else { return false }
            let p = Piano.proposte(c)
            guard !p.isEmpty else { return false }
            if p.count == 1, let n = p[0].numero { await esegui(.scegli(si: si ? [n] : [], no: si ? [] : [n], altre: nil), canale: c, frase: "", store: store) }
            else { chiedi(si ? "Quali? Scrivi i numeri, per esempio \"ok la 1 e la 3\", oppure \"tutte\"." : "Quale no? Scrivi il numero, \"nessuna\" per scartarle tutte, oppure \"annulla\" per lasciarle nel piano.", .proposte(id)) }
        case .modifica(let id):
            guard let m = g.modifiche.first(where: { $0.id == id }) else { post("Quella modifica non vale piu': su YouTube i testi sono cambiati dopo che te l'avevo mostrata. Non ho toccato niente: chiedimela di nuovo e ti faccio vedere il prima e dopo giusto."); return true }
            if si { post(await store.applica(m)) } else { g.togli(id); post("Va bene, non cambio niente.") }
            // la prossima si mostra solo se questa e' andata: niente giri a vuoto
            if !g.modifiche.contains(where: { $0.id == id }) { chiediModifica(m.canale) }
        case .pubblica(let id):
            g.domande.togli(video: id)
            if si, inMano?.ripreso == true, let p = store.projects.first(where: { $0.id == id }), p.status == .rendered { chiediOk(p, store: store) }      // un "si'" rimasto fermo in coda: si richiede
            else if si {
                caricaIlMessaggio(id)
                let t = await store.pubblicaApprovato(id)
                if Task.isCancelled { arrivatoLoStesso(id, store); return true }
                // il giro non ha proposto altro per non coprire questa domanda
                let c = store.projects.first { $0.id == id }.flatMap { store.channel($0.channelId) }
                let vuoto = g.domande.video.isEmpty && c.map { $0.decide == .insieme && Piano.proposte($0).isEmpty && Piano.prossima($0) == nil } ?? false
                post(t + (vuoto ? "\nQuando vuoi altre idee scrivi \"dammi 3 idee\"." : ""), projectId: id)
                if vuoto { tasti(.comando(.init("Dammi 3 idee", "dammi 3 idee")), su: messages.last?.id) }
            } else {
                store.tieni(id)
                // solo gli Short spiegati si cambiano a parole: li' la prossima frase e' la correzione (ChatMigliora.swift)
                let giro = store.projects.first { $0.id == id }?.giro == true
                post(giro ? "Resta pronto, non lo pubblico. Dimmi cosa cambiare, oppure aprilo nella scheda Video." : "Resta pronto, non lo pubblico. Per cambiarlo aprilo nella scheda Video.", projectId: giro ? id : nil)
                if giro, let m = ultimoDetto(conversazioneOra) { chiestoDiMigliorare = (id, m) }
            }
        case .tuttoLui(let id):
            guard let c = store.channel(id) else { return false }
            if si { store.scegliChiDecide(id, .lui); post("Da ora su \(c.title) faccio tutto io, con tutti i controlli. Quando vuoi dimmi \"decidiamo insieme\".") } else { post("Va bene, resta com'era.") }
        case .idea(let id, let i):
            guard let c = store.channel(id), let x = c.piano?.first(where: { $0.id == i }), x.stato == .proposta, let n = x.numero else { return false }
            await esegui(.scegli(si: si ? [n] : [], no: si ? [] : [n], altre: nil), canale: c, frase: "", store: store)
        case .dettato(let id, let l):
            guard let c = store.channel(id) else { return false }
            if si { await esegui(.detta(l), canale: c, frase: "", store: store) } else { post("Va bene, niente video.") }
        case .crea(let a, let detto):
            if si, a.value == PortaUtente.valore || a.field == PortaUtente.valore, let q = a.topic { PortaUtente.shared.vaiAvanti(q) }
            if !si { Self.senzaModelli = nil }
            if si { await perform(a, store: store, said: detto) } else if a.name == "autopilota" { post("Va bene, resta com'e'.") } else if a.value == PortaUtente.valore || a.field == PortaUtente.valore { post("Va bene, niente video su questo.") } else { post("Va bene. Riscrivimi la richiesta con altre parole.") }
        case .componente(let v, let f): await rispondiComponente(v, f, si, store: store)
        case .serve(let v, let f): if si { chiediFoto(v, f, store: store) } else { await rispondiServe(v, f, store: store) }
        case .qualeCanale: return false
        }
        return true
    }

    func esegui(_ k: ComandoPiano, canale c0: Channel, frase: String, store: AppStore) async {
        let id = c0.id
        store.modificaPiano(id) { Piano.numera(&$0) }
        guard let c = store.channel(id) else { return }
        func quando(_ i: UUID) -> String { store.channel(id).flatMap { Piano.date($0, tutti: store.projects)[i] }.map { ChannelFolder.dateFormat.string(from: $0) } ?? "" }
        func data(_ q: Quando, lungo: Bool, tranne: UUID? = nil) -> (Date?, String?) { dataDetta(q, canale: c, lungo: lungo, tranne: tranne, store: store) }
        func idea(_ n: Int) -> IdeaPiano? {
            if let i = Piano.idea(c, n) { return i }
            post("Non c'e' un'idea \(n == -1 ? "da spostare" : "numero \(n)"). Scrivi \"il piano\" per vederle."); return nil
        }
        switch k {
        case .scegli(let si, let no, let altre):
            var a = si, b = no
            if let altre { let resto = Piano.proposte(c).compactMap(\.numero).filter { !si.contains($0) && !no.contains($0) }; if altre { a += resto } else { b += resto } }
            var r: (approvate: [IdeaPiano], scartate: [IdeaPiano], ignoti: [Int]) = ([], [], [])
            store.modificaPiano(id) { r = Piano.scegli(&$0, si: a, no: b) }
            var t = r.approvate.map { "Approvata: \($0.testo), \(quando($0.id))" } + r.scartate.map { "Scartata: \($0.testo)" }
            if !r.ignoti.isEmpty { t.append("Non trovo: \(r.ignoti.map { $0 == -1 ? "l'ultima" : "la \($0)" }.joined(separator: ", ")).") }
            if !r.approvate.isEmpty { t.append(store.avviaApprovate(id, r.approvate.map(\.id))) }
            let resto = store.channel(id).map(Piano.proposte) ?? []
            if resto.isEmpty { g.domande.chiudi(in: conversazioneOra); post(t.joined(separator: "\n")) }
            else { mostraProposte(t.joined(separator: "\n") + "\n\nRestano: " + resto.map { "\($0.numero ?? 0). \($0.testo)" }.joined(separator: " · "), canale: id) }
        case .nonChiaro:
            mostraProposte("Non ho capito bene quali si' e quali no, quindi non ho toccato niente. Scrivi per esempio \"ok la 1, scarta la 2\" oppure \"tutte no\".\n" + store.testoProposte(id), canale: id)
        case .fissa(let numeri, let q):
            var t: [String] = [], ok: [Int] = []
            for n in numeri {
                guard let i = store.channel(id).flatMap({ Piano.idea($0, n) }) else { t.append("Non c'e' un'idea \(n == -1 ? "" : "numero \(n)"). Scrivi \"il piano\" per vederle."); continue }
                let (d, no) = data(q, lungo: i.lungo, tranne: i.id)
                guard let d else { t.append("\"\(i.testo)\": \(no ?? "non riesco a leggere la data.")"); continue }
                store.modificaPiano(id) { Piano.cambia(&$0, i.id) { $0.quando = d } }
                if let k = i.numero { ok.append(k) }
            }
            if !t.isEmpty { post(t.joined(separator: "\n")) }
            if !ok.isEmpty, let c = store.channel(id) { await esegui(.scegli(si: ok, no: [], altre: nil), canale: c, frase: "", store: store) }
        case .sposta(let n, let q):
            guard let i = idea(n) else { return }
            let (d, no) = data(q, lungo: i.lungo, tranne: i.id)
            guard let d else { post(no ?? "Non riesco a leggere la data."); return }
            store.modificaPiano(id) { Piano.cambia(&$0, i.id) { $0.quando = d } }
            post("Spostata: \"\(i.testo)\", \(quando(i.id))." + (i.stato == .approvata ? "" : " Resta da approvare: \"ok la \(i.numero ?? n)\"."))
        case .prima(let n, let m):
            guard let i = idea(n) else { return }
            if let m, idea(m) == nil { return }
            store.modificaPiano(id) { Piano.prima(&$0, i.id, di: m.flatMap { Piano.idea(c, $0)?.id }) }
            post("Fatto.\n" + store.testoPiano(id))
        case .cambia(let n, let testo):
            guard let i = idea(n) else { return }
            // riscritta da te: e' approvata, e i motivi di prima non valgono piu'
            store.modificaPiano(id) { Piano.cambia(&$0, i.id) { $0.testo = testo; $0.tua = true; $0.perche = nil; $0.nota = nil; $0.video = nil; $0.stato = .approvata } }
            post("Cambiata e approvata: \"\(testo)\", \(quando(i.id)). \(store.avviaApprovate(id, [i.id]))")
        case .forse(let lista):
            chiedi("Vuoi un video su \(lista.map { "\"\($0.testo)\"" }.joined(separator: " e "))? Scrivi \"si'\" e lo metto nel piano.", .dettato(canale: id, lista))
        case .detta(var lista):
            let ignote = lista.flatMap { $0.indicazioni.nonCapite ?? [] }
            if !ignote.isEmpty {
                for i in lista.indices { lista[i].indicazioni.nonCapite = nil }
                chiedi("Questo non so farlo o non l'ho capito: \(ignote.map { "\"\($0)\"" }.joined(separator: ", ")).\(Self.doveVoce(ignote)) Faccio lo stesso \(lista.map { "\"\($0.testo)\"" }.joined(separator: " e ")) senza?", .dettato(canale: id, lista))
                return
            }
            var t: [String] = [], nuove: [UUID] = []
            for d in lista {
                var i = IdeaPiano(testo: d.testo, lungo: d.lungo ?? (c.contentMix == .long), stato: .approvata)
                i.tua = true
                i.indicazioni = d.indicazioni.vuote ? nil : d.indicazioni
                if let q = d.quando {
                    let (x, no) = data(q, lungo: i.lungo)
                    if let no { t.append("\"\(d.testo)\": \(no)"); continue }
                    i.quando = x
                }
                store.modificaPiano(id) { Piano.salva(&$0, ($0.piano ?? []) + [i]) }
                if d.soloPiano != true { nuove.append(i.id) }
                t.append("Nel piano: \"\(i.testo)\" (\(i.lungo ? "video lungo" : "Short")), \(quando(i.id))." + (i.indicazioni.map { " Come chiesto: \($0.aParole)." } ?? "") + (d.quando == nil && d.indicazioni.uscita?.isEmpty == false ? " Quando pubblicarlo te lo chiedo appena e' pronto." : ""))
            }
            if !nuove.isEmpty { t.append(store.avviaApprovate(id, nuove)) }
            else if lista.contains(where: { $0.soloPiano == true }) { t.append("Segnato e basta" + (c.autopilot ? ": lo fa il prossimo giro dell'autopilota." : ". Per farlo adesso: Canali > \(c.title) > Piano > \"Fai il prossimo adesso\".")) }
            if c.privacy != .public { t.append("Il canale carica come \"\(c.privacy.label.lowercased())\": per farlo uscire da solo a quell'ora metti la visibilita' su pubblico nelle impostazioni del canale.") }
            post(t.joined(separator: "\n"))
        case .serie(let nome, let n, let lungo):
            store.modificaPiano(id) { x in x.rubriche = (x.rubriche ?? []).filter { !ScriptParser.similar($0.nome, nome) } + [Rubrica(nome: nome, puntate: n, lungo: lungo)] }
            post("Preparo le puntate di \"\(nome)\" e controllo che ci siano fonti…")
            mostraProposte(await store.proponi(id, quante: min(n ?? 3, 6), serie: (nome, lungo)), canale: id)
        case .rubrica(let nome, let giorno, let lungo):
            store.modificaPiano(id) { x in x.rubriche = (x.rubriche ?? []).filter { !ScriptParser.similar($0.nome, nome) } + [Rubrica(nome: nome, giorno: giorno, lungo: lungo)] }
            post("Segnato: ogni \(Quando.settimana[giorno - 1]) \"\(nome)\" su \(c.title). Quando prepari le idee ne trovi una per quel giorno. Vuoi vederla adesso? Scrivi \"dammi un'idea\" o \"dammi 3 idee\".", tasti: .comando(.init("Dammi un'idea", "dammi un'idea"), .init("Dammi 3 idee", "dammi 3 idee")))
        case .proponi(let n):
            post("Cerco idee per \(c.title): guardo statistiche, tendenze e fonti…")
            mostraProposte(await store.proponi(id, quante: max(1, min(n ?? 3, 6))), canale: id)
        case .mostra: post(store.testoPiano(id))
        case .oggi: post(testoOggi(store))
        case .quota: post(Quota.spiega)
        case .decide(.lui):
            chiedi("**Fa tutto lui su \(c.title)**\n\(ChiDecide.lui.spiega)\nConfermi?", .tuttoLui(id))
        case .decide(let d):
            store.scegliChiDecide(id, d)
            post("Fatto, su \(c.title): \(d.label.lowercased()). \(d.spiega)")
        case .controlla:
            guard c.isConnected else { post("Collega prima \(c.title) a YouTube: dimmi \"collega \(c.title)\"."); return }
            do {
                let v = Profilo.controlla(try await store.leggiProfilo(id, forza: true), copioni: store.copioni(id))
                post("**Controllo di \(c.title)**\n" + v.map { "\($0.ok ? "ok" : "da fare") · \($0.nome): \($0.dice)" }.joined(separator: "\n") + (v.allSatisfy(\.ok) ? "\nE' tutto a posto." : "\nPreparo le proposte…"))
                let problemi = await store.preparaRimedi(id, v)
                if !problemi.isEmpty { post(problemi) }
                chiediModifica(id)
            } catch { post("Non riesco a leggere il canale: \(error.localizedDescription)") }
        case .playlist:
            do {
                let p = try await store.preparaPlaylist(id)
                if p.isEmpty { post("Per ora non serve: ci vogliono almeno 3 video pubblici sullo stesso tema che non stiano gia' in una playlist con quel nome.") } else { p.forEach(g.metti); chiediModifica(id) }
            } catch { post("Non riesco a leggere il canale: \(error.localizedDescription)") }
        case .commenti:
            if let no = await store.leggiCommenti(id) { post(no); return }
            let com = g.commenti[id] ?? []
            post(Commenti.riassunto(com) + "\nLe risposte le vedi e le approvi una per una in Canali > \(c.title) > Commenti.")
        case .titolo(let t):
            guard let p = store.projects.filter({ $0.channelId == id && $0.youtubeVideoId != nil }).max(by: { $0.createdAt < $1.createdAt }), let y = p.youtubeVideoId else { post("Su \(c.title) non c'e' ancora un video pubblicato dall'app."); return }
            let guai = TestiYouTube.problemi(titolo: t, descrizione: "", tag: [], copione: ([p.topic] + p.shots.map(\.narration)).joined(separator: " "))
            guard guai.isEmpty else { post("Questo titolo non va: \(guai.joined(separator: "; ")). Dimmene un altro."); return }
            do {
                let d = try await store.leggiProfilo(id, forza: true)
                guard let v = d.video.first(where: { $0.id == y }) else { post("Quel video non e' fra gli ultimi 50 del canale: cambialo da YouTube Studio."); return }
                var n = v.testi; n.titolo = t
                guard let m = store.preparaVideo(c, v, n) else { post("Il titolo e' gia' questo."); return }
                g.metti(m)
                chiedi(m.testo + "\nCosta \(m.costo) punti dei \(Quota.massimo) al giorno che YouTube concede.\n" + Gestione.domanda, .modifica(m.id))
            } catch { post("Non riesco a leggere il video: \(error.localizedDescription)") }
        case .si, .no, .questa, .quanti: break
        }
    }

    func testoOggi(_ store: AppStore) -> String {
        let a = store.aspettaTe(), u = store.uscite(giorni: 3)
        var t = ["**Oggi**", "Sto facendo: \(store.busy ?? (store.autopilotRiposa ? "niente, il prossimo giro dell'autopilota parte da solo" : store.autopilotRunning ? "autopilota in corso" : "niente"))."]
        t.append(a.isEmpty ? "Non aspetto niente da te." : "Aspettano te:")
        for v in a.prefix(6) { t.append("• \(v.titolo): \(v.dice)") }
        t.append(u.isEmpty ? "Nei prossimi 3 giorni non esce niente." : "In uscita:")
        for x in u.prefix(6) { t.append("• \(ChannelFolder.dateFormat.string(from: x.quando)) \(x.titolo)\(x.certa ? "" : " (previsto)")") }
        return t.joined(separator: "\n")
    }

    /// Le azioni nuove scelte dal modello: passano dagli stessi comandi, quindi dalle stesse conferme.
    func azioneGestione(_ a: ChatBrain.Action, canale: Channel?, said: String, store: AppStore) async {
        guard let c = canale else { post("Prima crea un canale."); return }
        switch a.name {
        case "idea":
            guard let t = a.topic.map({ Indicazioni.senzaOrdini($0) }), !ScriptParser.content(t).isEmpty else { post("Su che argomento?"); return }
            let (ind, _) = Indicazioni.leggi(said), q = Quando.leggi(said) ?? Quando.leggi(a.value ?? "")
            if ComandoPiano.ordina(said, t) {
                let piano = said.lowercased().contains("al piano") || said.lowercased().contains("nel piano")
                await esegui(.detta([.init(testo: t, quando: q, lungo: nil, indicazioni: ind, soloPiano: piano ? true : nil)]), canale: c, frase: said, store: store)
                return
            }
            // l'ha dedotta il modello, non l'hai ordinata: e' una proposta, e si chiede
            var i = IdeaPiano(testo: t, lungo: c.contentMix == .long, perche: ["l'ho capito da quello che hai scritto"])
            i.indicazioni = ind.vuote ? nil : ind
            if let g = q?.data() { i.quando = Piano.ora(giorno: g, canale: c, lungo: i.lungo, tutti: store.projects, occupate: Piano.occupate(store.channels)) }
            store.modificaPiano(c.id) { Piano.salva(&$0, ($0.piano ?? []) + [i]); Piano.numera(&$0) }
            chiedi("Faccio un video su \"\(t)\"? L'ho messo fra le idee: scrivi \"si'\" per farlo, \"no\" per scartarlo.", .idea(canale: c.id, idea: i.id))
        case "proponi": await esegui(.proponi(Int(a.value ?? "")), canale: c, frase: said, store: store)
        case "controlla_canale": await esegui(.controlla, canale: c, frase: said, store: store)
        case "commenti": await esegui(.commenti, canale: c, frase: said, store: store)
        case "chi_decide":
            guard let d = ChiDecide(rawValue: (a.value ?? "").lowercased()) else { post("Come vuoi fare? \"decido io\", \"decidiamo insieme\" o \"fai tutto tu\"."); return }
            await esegui(.decide(d), canale: c, frase: said, store: store)
        default: break
        }
    }
}

@MainActor
extension AppStore {
    /// Mette al lavoro le idee approvate e dice con parole vere quando partono. Non cambia mai l'interruttore dell'autopilota del canale.
    func avviaApprovate(_ id: UUID, _ idee: [UUID]) -> String {
        guard let c = channel(id) else { return "" }
        // ordinato in Generale: quando e' pronto scrive nella conversazione del canale
        let dove = ChatStore.shared.conversazioneOra == Conversazione.generale && ChatStore.shared.conversazione(id) != nil ? " Ti rispondo nella conversazione di \(c.title) (menu in alto a sinistra)." : ""
        if !c.autopilot { return faiAdesso(id, idee) + " L'autopilota di questo canale resta spento." + dove }
        // l'autopilota e' spento in "Cosa puo' fare la tua AI": non si promette un giro che non partira'
        guard Permessi.ora.autopilota else { return faiAdesso(id, idee) + " " + Permessi.spento(.autopilota) + dove }
        guard c.guidato else { return autopilotRunning ? "L'autopilota le fa per prime, in quest'ordine." : "Le fa per prime l'autopilota: per cominciare adesso scrivi \"avvia l'autopilota\"." }
        let subito = libero
        parti(id)
        return (subito ? "Comincio subito (\(c.videosPerDay) per giro)." : "Comincio appena finisco il lavoro di adesso.") + " Tieni l'app aperta: quando e' pronto ti faccio vedere titolo, copertina e testo prima di pubblicare." + dove
    }
    /// L'hai ordinato tu: solo queste, adesso.
    func faiAdesso(_ id: UUID, _ idee: [UUID]) -> String {
        Gestione.shared.adesso.formUnion(idee)
        let subito = libero
        parti(id)
        return (subito ? "Comincio subito" : "Comincio appena finisco il lavoro di adesso") + (idee.count == 1 ? ", solo questo video." : ", solo questi \(idee.count) video.") + " Tieni l'app aperta."
    }
    private func parti(_ id: UUID) {
        let g = Gestione.shared
        if libero {
            if autopilotRunning { g.sveglia.insert(id) } else { runAutopilot(only: id) }     // in riposo: si sveglia, la modalita' continua resta accesa
            return
        }
        guard g.inCoda.insert(id).inserted else { return }
        Task {
            while !libero { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            guard g.inCoda.remove(id) != nil else { return }        // intanto hai premuto Ferma
            if haOrdini(id) || channel(id).map({ $0.guidato && $0.autopilot && Piano.prossima($0) != nil }) ?? false { parti(id) }
        }
    }

    /// Per ogni cosa che manca, la proposta pronta. Non tocca YouTube. Restituisce quello che non e' riuscito.
    func preparaRimedi(_ id: UUID, _ voci: [Profilo.Voce]) async -> String {
        guard let c = channel(id) else { return "" }
        var no: [String] = []
        let r = voci.filter { !$0.ok }.compactMap(\.rimedio)
        if r.contains(.testi) { let t = await refreshBranding(c); if !Gestione.shared.modifiche.contains(where: { $0.canale == id && $0.titolo.hasPrefix("Testi") }) { no.append(t) } }
        if r.contains(.copertina) { let (f, t) = await applyBanner(c); if f == nil { no.append(t) } }
        if r.contains(.playlist) { do { try await preparaPlaylist(id).forEach(Gestione.shared.metti) } catch { no.append(error.localizedDescription) } }
        // i testi dei video uno alla volta, al massimo tre: ognuno va guardato
        for v in (Gestione.shared.profili[id]?.video ?? []).filter({ !Profilo.testi($0, copione: copioni(id)[$0.id]).isEmpty }).prefix(3) {
            if let n = testiMigliori(v, c), let m = preparaVideo(c, v, n) { Gestione.shared.metti(m) } else { no.append("\"\(v.titolo)\": va sistemato a mano, non ho il copione o non ho testi sicuri da proporre.") }
        }
        await MLXEngine.shared.unload()
        return no.joined(separator: "\n")
    }
}
