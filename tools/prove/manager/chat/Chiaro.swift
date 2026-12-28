import Foundation
@testable import App

/// Niente va online se la frase non e' un ordine chiaro, su un video chiaro, all'ora chiara. E le risposte brevi fanno quello che dicono.
@MainActor func chiaro() async {
    let chat = ChatStore.shared, g = Gestione.shared, L = LavoriStore.shared
    let zitto = #"{"reply":"ciao","action":null}"#
    func nuovo(_ modo: ChiDecide?, risposta: String = #"{"reply":"ciao","action":null}"#) async -> (AppStore, Channel) {
        let s = AppStore(); s.lento = 5; s.pilotaFinto = true
        g.domande = Domande(); g.modifiche = []; g.fermaOrdini(); L.lavori = []; chat.coda = []; chat.codaInPausa = false; chat.messages = []; chat.rifacendo = nil; chat.chiestoDiMigliorare = nil; ChatStore.regoleAperte = [:]
        var a = Channel(title: "Animali"); a.niche = "animali"; a.youtubeChannelId = "UCmio"; a.privacy = .public; a.videosPerDay = 3; s.update(a); s.channels[0].decide = modo; s.channels[0].pilotaConcesso = true; s.channels[0].autopilot = false; a = s.channels[0]
        chat.collega(s); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(a.id)
        await MLXEngine.shared.imposta(durata: 1, risposta: risposta)
        return (s, a)
    }
    @discardableResult func video(_ t: String, _ s: AppStore, _ c: Channel, gg: Double, girato: Bool = true, giro: Bool = false) -> VideoProject {
        var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.factsChecked = true; p.giro = giro ? true : nil; p.createdAt = Date().addingTimeInterval(-gg * 86_400)
        p.shots = (1...4).map { Shot(narration: "\(t) cosa numero \($0) detta bene.") }; if girato { p = s.girato(p) }; s.update(p); return p
    }
    func ms(_ n: UInt64) async { try? await Task.sleep(nanoseconds: n * 1_000_000) }
    func calma(_ s: AppStore) async { await ms(60); for _ in 0..<800 where s.busy != nil || !chat.caricamenti.isEmpty || chat.corrente != nil || !chat.coda.isEmpty { await ms(5) }; await ms(30) }
    func dico(_ t: String, _ s: AppStore) async -> String {      // anche quando l'app non risponde niente
        let n = chat.messages.count; chat.invia(t, store: s); await calma(s); return chat.messages.dropFirst(n).filter { !$0.fromUser && $0.attivita == nil }.map(\.text).joined(separator: "\n--\n")
    }
    func scheda(_ p: VideoProject, _ s: AppStore, _ c: Channel) async { await ContestoChat.$conversazione.withValue(c.id) { await s.presentaScheda(p, chat: chat) } }
    func ora(_ d: Date?) -> [Int] { d.map { let k = Calendar.current.dateComponents([.hour, .minute], from: $0); return [k.hour!, k.minute!] } ?? [] }
    let regole = { (c: Channel) in RulesStore.shared.libro.righe(c.id.uuidString).map(\.testo) + RulesStore.shared.libro.righe(nil).map(\.testo) }

    // 1. l'ora detta non si perde: ne' davanti all'anteprima, ne' mentre il video si fa, ne' da sola
    for (f, h) in [("pubblica alle 23", [23, 0]), ("ok pubblica alle 23:30", [23, 30]), ("pubblica verso le 23", [23, 0]), ("pubblica alle undici di sera", [23, 0]), ("pubblica alle 11 e mezza di sera", [23, 30])] {
        for modo in [ChiDecide.insieme, .lui] {
            let (s, c) = await nuovo(modo), p = video("I ricci", s, c, gg: 1), n = regole(c).count
            ContestoChat.$conversazione.withValue(c.id) { chat.chiediOk(p, store: s) }
            var t = await dico(f, s)
            prova("\(modo) sotto l'anteprima \"\(f)\": resta l'anteprima, con l'ora", s.caricati.isEmpty && ora(s.projects[0].publishAt) == h && t.contains("Uscirebbe") && !t.contains("solo per uno"), (t, ora(s.projects[0].publishAt)))
            t = await dico("si'", s); prova("\(modo) \"\(f)\", poi si': programmato", s.caricati.count == 1 && ora(s.projects[0].publishAt) == h && regole(c).count == n, (t, s.caricati.count))
        }
        let (s, c) = await nuovo(.lui); video("I ricci", s, c, gg: 1)
        let t = await dico(f, s); prova("\"\(f)\" da sola: anteprima con l'ora, non esce", s.caricati.isEmpty && ora(s.projects[0].publishAt) == h && t.contains("Uscirebbe"), (t, s.caricati.count))
    }
    for (f, modo) in [("pubblica alle 23", ChiDecide.insieme), ("pubblica alle 23", .lui), ("dai pubblica stasera alle 23:45", .insieme)] where Calendar.current.component(.hour, from: Date()) < 22 {
        let (s, c) = await nuovo(modo); video("I ricci", s, c, gg: 5); s.lento = 300
        chat.invia("fai uno short sui gufi", store: s); await ms(40); chat.invia(f, store: s); await ms(20)
        prova("mentre lavora \"\(f)\": niente domanda sulle regole", !chat.messages.contains { $0.text.contains("solo per uno") }, chat.messages.map(\.text))
        await calma(s); prova("mentre lavora \"\(f)\": non esce niente senza un si'", s.caricati.isEmpty, (s.titoliCaricati, chat.messages.map(\.text)))
        _ = await dico("si'", s); if s.caricati.isEmpty { _ = await dico("si'", s) }
        prova("mentre lavora \"\(f)\": mai fuori subito", s.caricati.isEmpty || s.projects.first { $0.id == s.caricati[0] }?.publishAt != nil, (s.titoliCaricati, chat.messages.suffix(4).map(\.text)))
    }
    for f in ["pubblica il video sui ricci alle undici di sera", "pubblica i ricci domani alle 8 di sera", "domani sera alle 8 pubblica il video sui ricci"] {
        let (s, c) = await nuovo(.lui); let id = video("I ricci", s, c, gg: 3).id; video("Le lontre", s, c, gg: 1)
        let t = await dico(f, s), q = s.projects.first { $0.id == id }?.publishAt
        prova("\"\(f)\": di sera, quel video", s.caricati.isEmpty && ora(q) == (f.contains("undici") ? [23, 0] : [20, 0]) && t.contains("I ricci"), (t, ora(q)))
    }
    for f in ["pubblicalo pure all'una", "pubblica il video a mezzanotte", "pubblica il video alle due", "pubblicalo questa sera", "pubblicalo pure nel pomeriggio"] {
        let (s, c) = await nuovo(.lui); video("I ricci", s, c, gg: 1); let t = await dico(f, s); prova("\"\(f)\": non esce adesso", s.caricati.isEmpty, t)
    }

    // 9. la scheda nuova davanti: "pubblica" non manda online il video vecchio
    for modo in [ChiDecide.lui, .insieme] {
        for f in ["pubblica", "pubblicalo", "ok, pubblicalo", "pubblica alle 23"] {
            for stato in [ProjectStatus.draft, .failed] {
                let (s, c) = await nuovo(modo); video("Il vecchio", s, c, gg: 1); var n = video("Il nuovo", s, c, gg: 0, girato: false); n.status = stato; s.update(n)
                await scheda(n, s, c); let t = await dico(f, s)
                prova("\(modo) \"\(f)\" davanti a una scheda \(stato): non esce il vecchio", s.caricati.isEmpty && t.contains("Il nuovo") && t.contains("non e' ancora girato") && !t.contains("Pronto da pubblicare") && s.projects.allSatisfy { $0.publishAt == nil }, (s.titoliCaricati, t))
            }
        }
        let (s, c) = await nuovo(modo); video("Il vecchio", s, c, gg: 1); await scheda(video("Il nuovo", s, c, gg: 0, girato: false), s, c)
        var t = await dico("pubblica l'ultimo", s); if modo == .insieme { t = await dico("si'", s) }; prova("\(modo) \"l'ultimo\": quello pronto", s.titoliCaricati == ["Il vecchio"], t)
        let (z, d) = await nuovo(modo); video("I ricci", z, d, gg: 1); await scheda(video("Il nuovo", z, d, gg: 0, girato: false), z, d)
        t = await dico("pubblica il video sui ricci", z); if modo == .insieme { t = await dico("si'", z) }; prova("\(modo) col titolo: proprio quello", z.titoliCaricati == ["I ricci"], t)
    }
    do {   // si parlava di un altro video pronto: si fa vedere quello
        let (s, c) = await nuovo(.lui); let v = video("I ricci", s, c, gg: 4); video("Le lontre", s, c, gg: 1)
        ContestoChat.$conversazione.withValue(c.id) { chat.post("Ho rimesso la figura di prima.", projectId: v.id) }
        var t = await dico("pubblicalo", s); prova("si parlava dell'altro: anteprima di quello, niente esce", s.caricati.isEmpty && t.contains("Titolo: I ricci"), (s.titoliCaricati, t))
        t = await dico("ok pubblica", s); prova("poi il si'", s.titoliCaricati == ["I ricci"], t)
    }

    do {   // dopo un elenco di video non si sa quale: si fa vedere, non si carica
        let (s, c) = await nuovo(.lui); video("I ricci", s, c, gg: 4); video("Le lontre", s, c, gg: 1)
        _ = await dico("mostrami gli ultimi video", s); let t = await dico("pubblica", s); prova("dopo l'elenco \"pubblica\": anteprima", s.caricati.isEmpty && t.contains("Titolo: Le lontre"), t)
    }

    // 3. un si' sotto la scheda la gira
    for f in ["ok", "vai", "fallo", "si'", "ok vai", "dai, fallo", "Procedi pure", "giralo!", "perfetto"] {
        let (s, c) = await nuovo(.insieme), p = video("I gufi", s, c, gg: 0, girato: false); await scheda(p, s, c)
        let t = await dico(f, s); prova("scheda, \"\(f)\": lo gira", s.projects[0].status == .rendered && s.caricati.isEmpty && s.creati.isEmpty, (s.projects[0].status, t))
    }
    for f in ["fallo domani", "ok ma cambia il titolo", "non farlo", "no", "vai su youtube", "bella la figura", "fallo vedere a Marco"] {
        let (s, c) = await nuovo(.insieme), p = video("I gufi", s, c, gg: 0, girato: false); await scheda(p, s, c)
        let t = await dico(f, s); prova("scheda, \"\(f)\": non parte", s.projects[0].status == .draft, (s.projects[0].status, t))
    }
    do {   // dopo la scheda l'app ha detto altro: il si' non e' per lei
        let (s, c) = await nuovo(.insieme), p = video("I gufi", s, c, gg: 0, girato: false); await scheda(p, s, c)
        ContestoChat.$conversazione.withValue(c.id) { chat.post("Vuoi sapere altro?") }; _ = await dico("si'", s); prova("altra domanda dopo la scheda: non parte", s.projects[0].status == .draft)
    }

    // 5. il si' detto con altre parole sotto l'anteprima; e i no
    for f in ["ok pubblica", "ok pubblicalo", "vai", "ok vai", "bello, pubblicalo", "Perfetto, vai pure!", "dai, pubblicalo subito"] {
        let (s, c) = await nuovo(.insieme), p = video("I ricci", s, c, gg: 1); ContestoChat.$conversazione.withValue(c.id) { chat.chiediOk(p, store: s) }
        let t = await dico(f, s); prova("anteprima, \"\(f)\": pubblica", s.caricati == [p.id], t)
    }
    for f in ["vai su youtube", "ok ma non pubblicarlo", "bello, pubblicalo domani", "se va bene pubblica", "pubblica quello di ieri", "pubblica l'altro", "pubblicalo su instagram", "vai a vedere i commenti", "fallo piu' corto", "ok pubblica?", "metti"] {
        let (s, c) = await nuovo(.insieme), p = video("I ricci", s, c, gg: 1); ContestoChat.$conversazione.withValue(c.id) { chat.chiediOk(p, store: s) }
        let t = await dico(f, s); prova("anteprima, \"\(f)\": non pubblica", s.caricati.isEmpty, t)
    }
    for f in ["vai", "ok vai", "dai vai"] {
        let (s, c) = await nuovo(.lui), p = video("I ricci", s, c, gg: 1); ContestoChat.$conversazione.withValue(c.id) { chat.chiediUscita(p, store: s, prima: "Pronto!") }
        let q = chat.messages.last?.uscita?.quando, t = await dico(f, s); prova("\"quando?\", \"\(f)\": all'ora consigliata", q != nil && s.caricati == [p.id] && s.projects[0].publishAt == q, t)
    }

    // 8. annulla sotto "Quando lo pubblico?"
    for f in ["annulla", "no, annulla", "annullalo", "basta", "ferma tutto", "lascia stare"] {
        let (s, c) = await nuovo(.lui), p = video("I ricci", s, c, gg: 1); ContestoChat.$conversazione.withValue(c.id) { chat.chiediUscita(p, store: s, prima: "Pronto!") }
        let t = await dico(f, s); prova("\"quando?\", \"\(f)\": lo tiene e chiude la domanda", s.caricati.isEmpty && s.projects[0].tenuto == true && t.contains("lo tengo") && !t.contains("Non sto facendo") && chat.uscitaAperta(c.id, store: s) == nil, t)
    }
    do { let (s, _) = await nuovo(.lui); let t = await dico("annulla", s); prova("annulla senza niente: come prima", t.contains("Non sto facendo niente"), t) }

    // 2. "Dimmi cosa cambiare": la frase dopo cambia quel video
    func rifiutato(_ giro: Bool = true) async -> (AppStore, VideoProject, String) {
        let (s, c) = await nuovo(.insieme), p = video("I ricci", s, c, gg: 1, giro: giro); ContestoChat.$conversazione.withValue(c.id) { chat.chiediOk(p, store: s) }
        return (s, p, await dico("no", s))
    }
    for f in ["cambia la figura della frase 2", "la voce e' troppo lenta", "piu corto", "cambia la prima frase", "il cuore si vede male"] {
        let (s, p, r) = await rifiutato(); let t = await dico(f, s)
        prova("dopo il no \"\(f)\": migliora quello", r.contains("Dimmi cosa cambiare") && s.migliorati.map(\.richiesta) == [f] && s.migliorati.first?.video == p.id && s.caricati.isEmpty, (s.migliorati, r, t))
    }
    for f in ["grazie", "perfetto grazie", "ciao", "domani", "domani alle 18", "piu' tardi", "fammi uno short sui gatti", "perche' non esce?", "stato"] {
        let (s, _, _) = await rifiutato(); let t = await dico(f, s); prova("dopo il no \"\(f)\": non rigira niente", s.migliorati.isEmpty && s.caricati.isEmpty, (s.migliorati, t))
    }
    do {
        let (s, _, r) = await rifiutato(false); _ = await dico("la voce e' troppo lenta", s)
        prova("scene di prima: non promette di cambiarlo a parole", r.contains("Resta pronto") && !r.contains("Dimmi cosa cambiare") && s.migliorati.isEmpty, r)
        let (z, _, _) = await rifiutato(); _ = await dico("ciao", z); _ = await dico("la voce e' troppo lenta", z); prova("una volta sola: dopo si parla d'altro", z.migliorati.isEmpty)
    }

    // 4. una parola in mezzo non fa partire niente
    for f in ["un mio collega dice che e' bello", "bella la copertina", "sei stato bravo", "e' stato bello", "collega e amico, ciao"] {
        let (s, _) = await nuovo(.insieme); let t = await dico(f, s); prova("\"\(f)\": solo parole", t == "ciao", t)
    }
    // 6. mentre lavora risponde subito
    for f in ["perche' ci metti tanto?", "ma quanto ci vuole ancora?", "ci sei?", "hai finito?", "dove sei arrivato?"] {
        let (s, _) = await nuovo(.insieme); s.lento = 400; await MLXEngine.shared.imposta(durata: 500, risposta: zitto)
        chat.invia("raccontami una cosa", store: s); await ms(60); let n = chat.messages.count; chat.invia(f, store: s); await ms(60)
        prova("mentre lavora \"\(f)\": risponde subito", chat.corrente != nil && chat.messages.dropFirst(n).contains { !$0.fromUser } && chat.coda.isEmpty, chat.messages.map(\.text)); await calma(s)
    }
}
