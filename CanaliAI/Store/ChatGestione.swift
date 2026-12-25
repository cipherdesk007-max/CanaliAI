import Foundation

/// La parte della chat che gestisce i canali: chi decide, piano, profilo, commenti. I comandi semplici si capiscono senza modello
/// (ComandoPiano); quelli del modello (`idea`, `proponi`, ...) finiscono nella stessa `esegui`.
@MainActor
extension ChatStore {
    private var g: Gestione { .shared }

    /// true = ci ho pensato io, il modello non serve.
    func gestisci(_ testo: String, store: AppStore) async -> Bool {
        store.allineaPiani()
        // la domanda in sospeso vale solo se e' l'ultima cosa che ho detto
        let aperta = g.sospeso.flatMap { s in messages.last { !$0.fromUser }?.id == s.messaggio ? s.cosa : nil }
        if case .qualeCanale(let prima)? = aperta {
            guard let c = Self.nominato(testo, store) else { g.sospeso = nil; return false }
            g.sospeso = nil
            guard let k = ComandoPiano.leggi(prima) else { return false }
            await esegui(k, canale: c, frase: prima, store: store)
            return true
        }
        let nome = Self.nominato(testo, store)
        guard let k = ComandoPiano.leggi(Self.senzaCanale(testo, nome)) else { return false }
        // si' / no / questa: rispondono alla domanda aperta, altrimenti sono chiacchiere
        var si: Bool?
        switch k { case .si: si = true; case .no: si = false; case .questa(let x): si = x; default: break }
        if let si {
            guard let aperta else { return false }
            return await rispondi(aperta, si, store: store)
        }
        if case .scegli(let a, let b, _) = k {
            var c = nome
            if case .proposte(let id)? = aperta { c = c ?? store.channel(id) }
            c = c ?? { let x = store.channels.filter { !Piano.proposte($0).isEmpty }; return x.count == 1 ? x[0] : nil }()
            guard let c, !Piano.proposte(c).isEmpty || (a + b).contains(where: { Piano.idea(c, $0) != nil }) else { return false }
            await esegui(k, canale: c, frase: testo, store: store)
            return true
        }
        if case .oggi = k { post(testoOggi(store)); return true }
        if case .quota = k { post(Quota.spiega); return true }
        if store.channels.isEmpty { post("Prima crea un canale: dimmi \"apri un canale di…\" e di cosa parla."); return true }
        var c = nome ?? (store.channels.count == 1 ? store.channels[0] : nil)
        if case .proposte(let id)? = aperta { c = c ?? store.channel(id) }
        guard let c else {
            chiedi("Su quale canale? " + store.channels.map(\.title).joined(separator: ", "), .qualeCanale(testo))
            return true
        }
        await esegui(k, canale: c, frase: testo, store: store)
        return true
    }

    static func nominato(_ s: String, _ store: AppStore) -> Channel? {
        let t = " " + ScriptParser.words(s).joined(separator: " ") + " "
        return store.channels.filter { let n = ScriptParser.words($0.title).joined(separator: " "); return !n.isEmpty && t.contains(" \(n) ") }.max { $0.title.count < $1.title.count }
    }
    /// "domani fai un video sui gatti su Cucina Lampo" -> senza "su Cucina Lampo": non e' l'argomento.
    static func senzaCanale(_ s: String, _ c: Channel?) -> String {
        guard let c else { return s }
        let n = NSRegularExpression.escapedPattern(for: c.title)
        let t = ScriptParser.replace("(?i)[ ,]*\\b(?:su|per|di|nel|sul|del)(?: canale)? [\"\u{201C}«]?\(n)[\"\u{201D}»]?(?=$|[ ,.:!?])[,:]?", in: s, with: "")
        return ScriptParser.replace("(?i)^[\"\u{201C}«]?\(n)[\"\u{201D}»]?\\s*[,:]\\s*", in: t, with: "").trimmingCharacters(in: .whitespaces)
    }

    func chiedi(_ testo: String, _ cosa: Gestione.Sospeso.Cosa, projectId: UUID? = nil, image: String? = nil) {
        post(testo, projectId: projectId, image: image)
        if let id = messages.last?.id { g.sospeso = .init(cosa: cosa, messaggio: id) }
    }
    func mostraProposte(_ testo: String, canale: UUID) { chiedi(testo, .proposte(canale)) }
    /// Il video e' pronto e si decide insieme: titolo, testo e copertina da guardare.
    func chiediOk(_ p: VideoProject, store: AppStore) {
        let esce = p.publishAt.map { "\nUscirebbe \(ChannelFolder.dateFormat.string(from: $0))." } ?? "\nVisibilita': \(store.channel(p.channelId)?.privacy.label ?? "")."
        let dubbi = [p.factsChecked == true ? nil : "i fatti non sono tutti ritrovati nelle fonti: leggilo bene"].compactMap { $0 } + (p.indicazioni?.problemi(p) ?? [])
        chiedi("**Pronto da pubblicare**\nTitolo: \(p.youtubeTitle)\nTesto: \(p.descriptionWithoutChapters)\nTag: \(p.tags.joined(separator: ", "))\(esce)"
               + (dubbi.isEmpty ? "" : "\nDa guardare: " + dubbi.joined(separator: "; ") + ".") + "\nVa bene cosi'? Scrivi \"si'\", oppure aprilo in Editor per cambiarlo.", .pubblica(p.id), projectId: p.id,
               image: p.thumbnailFile.map { "\(store.videosDir.lastPathComponent)/\($0)" })
    }
    /// La prima modifica pronta di un canale, con prima e dopo. Una alla volta.
    @discardableResult func chiediModifica(_ canale: UUID, immagine: String? = nil) -> Bool {
        guard let m = g.modifiche.first(where: { $0.canale == canale }) else { return false }
        var img = immagine
        if case .copertina(let f) = m.cosa { img = f }
        chiedi(m.testo + "\nCosta \(m.costo) unita' di quota.\n" + Gestione.domanda, .modifica(m.id), image: img)
        return true
    }

    private func rispondi(_ d: Gestione.Sospeso.Cosa, _ si: Bool, store: AppStore) async -> Bool {
        switch d {
        case .proposte(let id):
            guard let c = store.channel(id) else { return false }
            let p = Piano.proposte(c)
            guard !p.isEmpty else { return false }
            if p.count == 1, let n = p[0].numero { await esegui(.scegli(si: si ? [n] : [], no: si ? [] : [n], altre: nil), canale: c, frase: "", store: store) }
            else { chiedi(si ? "Quali? Scrivi i numeri, per esempio \"ok la 1 e la 3\", oppure \"tutte\"." : "Quale no? Scrivi il numero, oppure \"nessuna\" per scartarle tutte.", .proposte(id)) }
        case .modifica(let id):
            g.sospeso = nil
            guard let m = g.modifiche.first(where: { $0.id == id }) else { return false }
            if si { post(await store.applica(m)) } else { g.togli(id); post("Va bene, non cambio niente.") }
            // la prossima si mostra solo se questa e' andata: niente giri a vuoto
            if !g.modifiche.contains(where: { $0.id == id }) { chiediModifica(m.canale) }
        case .pubblica(let id):
            g.sospeso = nil
            if si { post(await store.pubblicaApprovato(id), projectId: id) } else { post("Resta pronto, non lo pubblico. Dimmi cosa cambiare, oppure aprilo in Editor.") }
        case .tuttoLui(let id):
            g.sospeso = nil
            guard let c = store.channel(id) else { return false }
            if si { store.scegliChiDecide(id, .lui); post("Da ora su \(c.title) faccio tutto io, con tutti i controlli. Quando vuoi dimmi \"decidiamo insieme\".") } else { post("Va bene, resta com'era.") }
        case .qualeCanale: return false
        }
        return true
    }

    func esegui(_ k: ComandoPiano, canale c0: Channel, frase: String, store: AppStore) async {
        let id = c0.id
        store.modificaPiano(id) { Piano.numera(&$0) }
        guard let c = store.channel(id) else { return }
        func quando(_ i: UUID) -> String { store.channel(id).flatMap { Piano.date($0, tutti: store.projects)[i] }.map { ChannelFolder.dateFormat.string(from: $0) } ?? "" }
        /// Il giorno detto -> data vera. Restituisce anche l'errore da dire.
        func data(_ q: Quando, lungo: Bool) -> (Date?, String?) {
            guard let g = q.data() else { return (nil, "Quel giorno non esiste.") }
            if let o = q.ora {
                let d = Calendar.current.date(bySettingHour: o, minute: q.minuto, second: 0, of: g)
                return d.map { $0 > Date() } == true ? (d, nil) : (nil, "Quell'ora e' gia' passata.")
            }
            guard let d = Piano.ora(giorno: g, canale: c, lungo: lungo, tutti: store.projects) else { return (nil, "Per quel giorno non c'e' piu' un'ora buona: dimmi un altro giorno, o un'ora precisa.") }
            return (d, nil)
        }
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
            if !r.approvate.isEmpty { t.append(store.avviaApprovate(id)) }
            let resto = store.channel(id).map(Piano.proposte) ?? []
            if resto.isEmpty { g.sospeso = nil; post(t.joined(separator: "\n")) }
            else { mostraProposte(t.joined(separator: "\n") + "\n\nRestano: " + resto.map { "\($0.numero ?? 0). \($0.testo)" }.joined(separator: " · "), canale: id) }
        case .sposta(let n, let q):
            guard let i = idea(n) else { return }
            let (d, no) = data(q, lungo: i.lungo)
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
            store.modificaPiano(id) { Piano.cambia(&$0, i.id) { $0.testo = testo; $0.tua = true; $0.perche = nil; $0.nota = nil; $0.stato = .approvata } }
            post("Cambiata e approvata: \"\(testo)\", \(quando(i.id)). \(store.avviaApprovate(id))")
        case .detta(let lista):
            var t: [String] = []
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
                t.append("Nel piano: \"\(i.testo)\" (\(i.lungo ? "video lungo" : "Short")), \(quando(i.id))." + (i.indicazioni.map { " Come chiesto: \($0.aParole)." } ?? ""))
            }
            if store.channel(id)?.piano?.contains(where: { $0.tua && $0.stato == .approvata }) == true { t.append(store.avviaApprovate(id)) }
            if c.privacy != .public { t.append("Il canale carica come \"\(c.privacy.label.lowercased())\": per farlo uscire da solo a quell'ora metti la visibilita' su pubblico nelle impostazioni del canale.") }
            post(t.joined(separator: "\n"))
        case .serie(let nome, let n, let lungo):
            store.modificaPiano(id) { x in x.rubriche = (x.rubriche ?? []).filter { !ScriptParser.similar($0.nome, nome) } + [Rubrica(nome: nome, puntate: n, lungo: lungo)] }
            post("Preparo le puntate di \"\(nome)\" e controllo che ci siano fonti…")
            mostraProposte(await store.proponi(id, quante: min(n ?? 3, 6), serie: (nome, lungo)), canale: id)
        case .rubrica(let nome, let giorno, let lungo):
            store.modificaPiano(id) { x in x.rubriche = (x.rubriche ?? []).filter { !ScriptParser.similar($0.nome, nome) } + [Rubrica(nome: nome, giorno: giorno, lungo: lungo)] }
            post("Segnato: ogni \(Quando.settimana[giorno - 1]) \"\(nome)\" su \(c.title). Quando prepari le idee ne trovi una per quel giorno. Vuoi vederla adesso? Scrivi \"dammi un'idea\" o \"dammi 3 idee\".")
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
                chiedi(m.testo + "\nCosta \(m.costo) unita' di quota.\n" + Gestione.domanda, .modifica(m.id))
            } catch { post("Non riesco a leggere il video: \(error.localizedDescription)") }
        case .si, .no, .questa: break
        }
    }

    func testoOggi(_ store: AppStore) -> String {
        let a = store.aspettaTe(), u = store.uscite(giorni: 3)
        var t = ["**Oggi**", "Sto facendo: \(store.busy ?? (store.autopilotRunning ? "autopilota in corso" : "niente"))."]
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
            guard let t = a.topic, !ScriptParser.content(t).isEmpty else { post("Su che argomento?"); return }
            let (ind, _) = Indicazioni.leggi(said)
            await esegui(.detta([.init(testo: t, quando: Quando.leggi(a.value ?? "") ?? Quando.leggi(said), lungo: nil, indicazioni: ind)]), canale: c, frase: said, store: store)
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
    /// Mette al lavoro le idee approvate e dice con parole vere quando partono.
    func avviaApprovate(_ id: UUID) -> String {
        guard var c = channel(id) else { return "" }
        guard c.guidato else { return c.autopilot ? "L'autopilota le fa in quest'ordine." : "Per farle partire accendi l'autopilota del canale, o dimmi \"fai uno short su…\"." }
        if !c.autopilot { c.autopilot = true; update(c) }
        if working {
            guard Gestione.shared.inCoda.insert(id).inserted else { return "Le faccio appena finisco il lavoro di adesso." }
            Task {
                while working { try? await Task.sleep(nanoseconds: 5_000_000_000) }
                Gestione.shared.inCoda.remove(id)
                if channel(id).flatMap(Piano.prossima) != nil { runAutopilot(only: id) }
            }
            return "Comincio appena finisco il lavoro di adesso. Tieni l'app aperta."
        }
        runAutopilot(only: id)
        return "Comincio subito (\(c.videosPerDay) per giro). Tieni l'app aperta: quando e' pronto ti faccio vedere titolo, copertina e testo prima di pubblicare."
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
