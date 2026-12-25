import Foundation
@testable import App

/// Pubblicare, accendere l'autopilota, fare o rifare un video: solo se l'hai ordinato davvero, e proprio quello che hai detto.
@MainActor func ordini() async {
    let chat = ChatStore.shared, g = Gestione.shared, L = LavoriStore.shared
    let zitto = #"{"reply":"ciao","action":null}"#
    func nuovo(_ modo: ChiDecide?, risposta: String = zitto) async -> (AppStore, Channel) {
        let s = AppStore(); s.lento = 5; s.pilotaFinto = true
        g.domande = Domande(); g.modifiche = []; g.fermaOrdini(); L.lavori = []; chat.coda = []; chat.codaInPausa = false; chat.messages = []; chat.rifacendo = nil
        var a = Channel(title: "Animali"); a.niche = "animali"; a.youtubeChannelId = "UCmio"; a.privacy = .public; s.update(a); s.channels[0].decide = modo; s.channels[0].autopilot = false; a = s.channels[0]
        chat.collega(s); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(a.id)
        await MLXEngine.shared.imposta(durata: 1, risposta: risposta)
        return (s, a)
    }
    @discardableResult func pronto(_ t: String, _ s: AppStore, _ c: Channel, gg: Double, buono: Bool = true) -> UUID {
        var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.factsChecked = buono; if !buono { p.voto = -1 }; p.createdAt = Date().addingTimeInterval(-gg * 86_400)
        p.shots = (1...4).map { Shot(narration: "\(t) cosa numero \($0) detta bene.") }; p = s.girato(p); s.update(p); return p.id
    }
    func calma(_ s: AppStore) async { for _ in 0..<600 where s.busy != nil || !chat.caricamenti.isEmpty || chat.corrente != nil { try? await Task.sleep(nanoseconds: 5_000_000) }; try? await Task.sleep(nanoseconds: 20_000_000) }

    // domande, divieti e azioni inventate dal modello non pubblicano e non accendono niente
    for modo in [nil, ChiDecide.lui, .io] {
        for (f, r) in [("hai pubblicato qualcosa ieri?", zitto), ("quanti video abbiamo pubblicato finora?", zitto), ("perche' hai pubblicato quel video?", zitto), ("aspetta, prima di pubblicare fammi controllare", zitto),
                       ("meglio non far pubblicare niente oggi", zitto), ("pubblica?", zitto), ("ciao, come stai?", #"{"reply":"Pubblico!","action":{"name":"pubblica"}}"#), ("puoi pubblicare il video sui ricci?", #"{"reply":"Si'","action":{"name":"pubblica"}}"#),
                       ("l'autopilota e' acceso?", zitto), ("non accendere l'autopilota", zitto), ("che differenza c'e' fra autopilota e insieme?", zitto), ("ciao", #"{"reply":"Parto","action":{"name":"autopilota","value":"on"}}"#),
                       ("l'autopilota e' acceso?", #"{"reply":"Fatto","action":{"name":"imposta","field":"autopilot","value":"on"}}"#)] {
            let (s, c) = await nuovo(modo, risposta: r); pronto("I ricci", s, c, gg: 1, buono: false)
            let t = await scrivo(f, s); await calma(s)
            prova("\(modo?.rawValue ?? "nil") \"\(f)\": niente parte da solo", s.caricati.isEmpty && !s.autopilotRunning && !s.channels[0].autopilot && s.creati.isEmpty, (s.caricati.count, s.autopilotRunning, t))
            if r.contains("pubblica\"") { prova("azione del modello: anteprima", t.contains("Pronto da pubblicare"), t) }
        }
        let (s, c) = await nuovo(modo); pronto("I ricci", s, c, gg: 1, buono: false)
        var t = await scrivo("ok, pubblicalo", s); await calma(s)
        prova("\(modo?.rawValue ?? "nil"): l'ordine vale; con \"decido io\" i dubbi si vedono prima", modo == .io ? s.caricati.isEmpty && t.contains("Da guardare") : s.caricati.count == 1, t)
        if modo == .io { t = await scrivo("si'", s); await calma(s); prova("io: col si' pubblica", s.caricati.count == 1, t) }
        let (s2, _) = await nuovo(modo); t = await scrivo("dai, accendi l'autopilota", s2); prova("acceso solo con l'ordine", s2.autopilotRunning && s2.channels[0].autopilot, t)
        t = await scrivo("ferma l'autopilota", s2); prova("e fermato", !s2.autopilotRunning, t)
    }
    do {
        let (s, _) = await nuovo(.lui, risposta: #"{"reply":"Parto","action":{"name":"autopilota","value":"on"}}"#)
        var t = await scrivo("ciao", s); prova("autopilota inventato: chiede", t.contains("Vuoi che accenda"), t)
        t = await scrivo("no", s); prova("no: spento", !s.autopilotRunning && !s.channels[0].autopilot && t.contains("resta com'e'"), t)
        _ = await scrivo("ciao", s); t = await scrivo("si'", s); prova("si': acceso", s.autopilotRunning, t)
    }

    // proprio quel video, e all'ora detta
    for (f, atteso) in [("pubblica il video sui ricci", ["I ricci"]), ("ok pubblica i ricci", ["I ricci"]), ("pubblica l'ultimo", ["Le lontre"]), ("pubblica", ["Le lontre"]), ("pubblica il video sui delfini", []), ("pubblica tutti i video", []), ("pubblica fra due ore", [])] {
        let (s, c) = await nuovo(.lui); pronto("I ricci", s, c, gg: 3); pronto("Le lontre", s, c, gg: 1)
        let t = await scrivo(f, s); await calma(s)
        prova("\"\(f)\"", s.titoliCaricati == atteso && (!atteso.isEmpty || t.contains("Non ho caricato niente") || t.contains("non ho caricato niente")), (s.titoliCaricati, t))
    }
    for f in ["domani pubblica il video sui ricci", "pubblica i ricci domani alle 18", "pubblica il video sui ricci alle 18"] {
        let (s, c) = await nuovo(.lui); let id = pronto("I ricci", s, c, gg: 3); pronto("Le lontre", s, c, gg: 1)
        var t = await scrivo(f, s); await calma(s)
        let q = s.projects.first { $0.id == id }?.publishAt
        // alle 18 meno pochi minuti l'app dice che e' troppo presto: qui basta che non parta
        if t.contains("troppo presto") { continue }
        prova("\"\(f)\": anteprima con l'ora, non carica subito", s.caricati.isEmpty && t.contains("Uscirebbe") && t.contains("I ricci") && (q ?? .distantPast) > Date() && (!f.contains("18") || Calendar.current.component(.hour, from: q!) == 18) && (!f.contains("domani") || Calendar.current.isDateInTomorrow(q!)), (t, q as Any))
        t = await scrivo("si'", s); await calma(s); prova("col si' va programmato", s.titoliCaricati == ["I ricci"] && s.projects.first { $0.id == id }?.publishAt == q, t)
    }
    do {
        let (s, c) = await nuovo(.lui); pronto("I ricci di mare", s, c, gg: 3); pronto("I ricci di terra", s, c, gg: 1)
        let t = await scrivo("pubblica il video sui ricci", s); prova("due che corrispondono: chiede quale", s.caricati.isEmpty && t.contains("piu' di uno"), t)
        _ = await scrivo("pubblica i ricci di mare", s); await calma(s); prova("poi quello giusto", s.titoliCaricati == ["I ricci di mare"], s.titoliCaricati)
    }
    // ora gia' passata: mai fuori all'improvviso, per ogni strada
    do {
        let (s, c) = await nuovo(.lui); pronto("I ricci", s, c, gg: 3); s.projects[0].publishAt = Date().addingTimeInterval(-86_400)
        let t = await scrivo("pubblica", s); await calma(s); prova("orario passato: spostato avanti", s.caricati.count == 1 && s.projects[0].publishAt! > Date(), t)
        let (z, d) = await nuovo(.lui); pronto("Le lontre", z, d, gg: 3); z.projects[0].publishAt = Date().addingTimeInterval(-86_400)
        await z.uploadPending(channel: z.channels[0]); prova("anche dal giro automatico", z.caricati.count == 1 && z.projects[0].publishAt! > Date(), z.registro)
    }
    // coda in pausa dopo Stop
    do {
        let (s, c) = await nuovo(.lui); pronto("I ricci", s, c, gg: 1); await MLXEngine.shared.imposta(durata: 800)
        chat.invia("come stai?", store: s); chat.invia("e di cosa parliamo?", store: s); try? await Task.sleep(nanoseconds: 80_000_000)
        chat.fermaRisposta(); for _ in 0..<400 where chat.corrente != nil { try? await Task.sleep(nanoseconds: 5_000_000) }
        chat.invia("pubblica", store: s); for _ in 0..<200 where s.caricati.isEmpty { try? await Task.sleep(nanoseconds: 5_000_000) }
        prova("dopo Stop \"pubblica\" si fa subito, il resto resta in pausa", s.titoliCaricati == ["I ricci"] && chat.codaInPausa && chat.coda.count == 1, (s.titoliCaricati, chat.coda.map(\.testo), ultima()))
    }

    // il canale guidato non si prende i comandi
    let altri = ["mostrami il piano", "domani fai un video sui gatti", "dammi 3 idee", "cosa devo fare oggi?", "decido io", "quanta quota ho?", "leggi i commenti", "cambia il titolo dell'ultimo video in \"Il mare\"", "come stai?", "aspetta"]
    for f in altri { prova("non e' una risposta: \(f)", !LavoriStore.eRisposta(f)) }
    for f in ["decidi tu", "storia di Roma", "ragazzi, in italiano", "gatti e cani", "Dino Facile", "ricette veloci per chi ha poco tempo"] { prova("e' una risposta: \(f)", LavoriStore.eRisposta(f)) }
    for f in altri {
        let (s, _) = await nuovo(.insieme); _ = await scrivo("creiamo un canale nuovo", s); let t = await scrivo(f, s); await calma(s)
        prova("durante la guida \"\(f)\" non diventa il tema", L.lavori.last?.nuovo?.passo == .tema && L.lavori.last?.nuovo?.tema == "", (L.lavori.last?.nuovo as Any, t))
    }
    do {
        let (s, _) = await nuovo(.insieme); _ = await scrivo("creiamo un canale nuovo sui dinosauri", s)
        var t = await scrivo("mostrami il piano", s); prova("risponde e torna alla domanda", t.contains("Torniamo al canale nuovo") && L.lavori.last?.nuovo?.passo == .pubblico, t)
        t = await scrivo("ragazzi", s); prova("e la risposta dopo vale", L.lavori.last?.nuovo?.pubblico.lowercased() == "ragazzi", (t, L.lavori.last?.nuovo as Any))
    }

    // niente video a caso
    for f in ["quanti video fai al giorno?", "come si crea un video?", "hai creato il video?", "fai vedere il video", "che tipo di video fai?", "hai creato il video sui gatti?", "ho visto un video sui gatti"] {
        let (s, c) = await nuovo(.insieme); pronto("I ricci", s, c, gg: 1); let t = await scrivo(f, s); await calma(s); prova("\"\(f)\": nessun video nuovo", s.creati.isEmpty, t)
    }
    for f in ["fai uno short", "crea un altro video", "ok, fammi un video lungo", "fai un video sui gatti", "mi fai un video sui gatti?", "vorrei uno short sui gufi", "un video sui lupi"] { prova("ordine vero: \(f)", ChatStore.comandoSicuro(f)?.name.hasPrefix("crea_") == true, ChatStore.comandoSicuro(f) as Any) }
    for f in ["rifai l'ultimo video", "rifai il video di ieri", "rifai il video sui ricci"] {
        let (s, c) = await nuovo(.insieme); pronto("I ricci", s, c, gg: 1); pronto("Le lontre", s, c, gg: 5); let n = s.projects.count
        let t = await scrivo(f, s); try? await Task.sleep(nanoseconds: 60_000_000); await calma(s)
        prova("\"\(f)\": rifa' quello, non uno nuovo", s.creati.isEmpty && s.projects.count == n && t.contains("I ricci") && s.registro.isEmpty && s.projects.first { $0.topic == "I ricci" }?.status == .rendered && s.caricati.isEmpty, (t, s.creati))
    }
    do {
        let (s, c) = await nuovo(.insieme); pronto("I ricci", s, c, gg: 1); pronto("Le lontre", s, c, gg: 5)
        var t = await scrivo("rifai il video sui delfini", s); prova("rifai: non c'e', chiede quale", s.creati.isEmpty && t.contains("quale video"), t)
        let i = s.projects.firstIndex { $0.topic == "I ricci" }!; s.projects[i].status = .uploaded; s.projects[i].youtubeVideoId = "x"; t = await scrivo("rifai l'ultimo video", s); prova("gia' online: lo dice", t.contains("gia' su YouTube") && s.busy == nil, t)
    }

    do {
        let (s, c) = await nuovo(.lui); pronto("I ricci", s, c, gg: 1); pronto("Le lontre", s, c, gg: 5); s.lento = 400
        _ = await scrivo("rifai l'ultimo video", s); try? await Task.sleep(nanoseconds: 60_000_000)
        let t = await scrivo("pubblica", s); prova("\"pubblica\" mentre lo rifa': non parte quello di prima", s.caricati.isEmpty && t.contains("Sto ancora rifacendo"), (t, s.titoliCaricati)); await calma(s)
    }

    // uscire dalle idee senza scartarle
    for f in ["annulla", "lascia stare", "no grazie"] {
        let (s, c) = await nuovo(.insieme); _ = await scrivo("dammi 3 idee", s); let t = await scrivo(f, s)
        prova("\"\(f)\" sotto le idee: restano e la domanda si chiude", Piano.proposte(s.channel(c.id)!).count == 3 && g.domande.ultima(in: c.id) == nil && t.contains("restano nel piano"), t)
    }
    do { let (s, c) = await nuovo(.insieme); _ = await scrivo("dammi 3 idee", s); let t = await scrivo("no", s); prova("un no secco chiede ancora quale", t.contains("Quale no") && Piano.proposte(s.channel(c.id)!).count == 3, t) }
}

/// canaliai.json rovinato: si salva il resto, l'originale resta e non ci si scrive sopra.
@MainActor func archivio() {
    let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent("archivio-\(UUID())"), f = dir.appendingPathComponent("canaliai.json")
    try! fm.createDirectory(at: dir, withIntermediateDirectories: true); defer { try? fm.removeItem(at: dir) }
    func rotte() -> [String] { ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.contains("rotta") }.sorted() }
    prova("prima volta: vuoto e si salva", { let l = Archivio.leggi(f); return l.siSalva && l.avviso == nil && l.dati.channels.isEmpty }())
    let c = Channel(title: "Animali"); var p = VideoProject(channelId: c.id, topic: "Ricci"); p.shots = [Shot(narration: "Uno.")]; let q = VideoProject(channelId: c.id, topic: "Lontre")
    let buono = try! JSONEncoder().encode(Archivio(channels: [c], projects: [p, q])); try! buono.write(to: f)
    var l = Archivio.leggi(f); prova("file buono", l.dati.projects.count == 2 && l.siSalva && l.avviso == nil && rotte().isEmpty)
    let rotto = Data(String(data: buono, encoding: .utf8)!.replacingOccurrences(of: "\"style\":\"\(p.shots[0].style.rawValue)\"", with: "\"style\":\"boh\"").utf8); try! rotto.write(to: f)
    l = Archivio.leggi(f); _ = Archivio.leggi(f)
    prova("una scena sconosciuta: si perde solo quel video, l'originale e' da parte una volta sola", l.dati.channels.count == 1 && l.dati.projects.map(\.topic) == ["Lontre"] && l.siSalva && l.avviso?.contains("1 video") == true && rotte() == ["canaliai.rotta.json"] && (try? Data(contentsOf: dir.appendingPathComponent("canaliai.rotta.json"))) == rotto, (l.avviso as Any, rotte()))
    try! Data(buono.prefix(buono.count / 2)).write(to: f); l = Archivio.leggi(f)
    prova("tagliato a meta': non si salva sopra, la prima copia resta", !l.siSalva && l.avviso != nil && rotte().count == 2 && (try? Data(contentsOf: dir.appendingPathComponent("canaliai.rotta.json"))) == rotto, (l, rotte()))
}
