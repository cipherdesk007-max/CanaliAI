import Foundation
@testable import App

/// Frasi che piu' riconoscitori potrebbero prendersi: chi risponde dev'essere uno solo, quello dell'ultima cosa detta dall'app in QUELLA conversazione.
@MainActor func incroci() async {
    prova("la chat si riconosce: le regole della chat valgono", ChatBrain.system(state: "").contains(MotoreLibero.segno))
    let chat = ChatStore.shared, g = Gestione.shared, L = LavoriStore.shared, B = AgentBrowser.shared
    let store = AppStore(); store.lento = 5
    func dico(_ s: String) async -> String { await scrivo(s, store) }
    func calma() async { for _ in 0..<1000 where store.autopilotRunning || store.busy != nil || !g.inCoda.isEmpty || chat.corrente != nil || !chat.coda.isEmpty { try? await Task.sleep(nanoseconds: 5_000_000) } }
    g.domande = Domande(); g.modifiche = []; g.profili = [:]; g.fermaOrdini(); L.lavori = []; chat.messages = []
    await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"ciao","action":null}"#)
    var a = Channel(title: "Animali"); a.niche = "animali"; a.youtubeChannelId = "UCmio"; a.privacy = .public; a.mix = .shorts; a.decide = .insieme; a.videosPerDay = 2
    var b = Channel(title: "Cucina"); b.niche = "ricette"; b.youtubeChannelId = "UC2"; b.decide = .insieme; store.update(a); store.update(b)
    chat.collega(store); try? await Task.sleep(nanoseconds: 40_000_000); chat.apriConversazione(a.id)
    for (i, v) in ["v1", "v2"].enumerated() { var p = VideoProject(channelId: a.id, topic: "Il polpo"); p.youtubeTitle = "Il polpo \(i + 1)"; p.youtubeVideoId = v; p.status = .uploaded; p.shots = [Shot(narration: "Il polpo ha tre cuori.")]; p.createdAt = Date().addingTimeInterval(-Double(i + 1) * 86_400); store.update(p) }
    func idee(_ s: StatoIdea = .proposta) -> Int { store.channel(a.id)?.piano?.filter { $0.stato == s }.count ?? 0 }
    func lavoro() -> LavoroYT? { L.lavori.last }
    func pronto(_ t: String, _ c: Channel) -> VideoProject { var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.description = "Tutto su \(t)."; p.factsChecked = true; p.shots = (1...4).map { Shot(narration: "\(t): cosa numero \($0) su \(t).") }; p = store.girato(p); store.update(p); return p }

    // idee aperte, poi una proposta su YouTube: "si'" e "no" valgono per l'ultima
    var r = await dico("dammi 3 idee"); prova("incroci: tre idee", idee() == 3, r)
    r = await dico("cambia il titolo dell'ultimo video in \"Il polpo ha tre cuori\""); prova("titolo: proposta del manager, niente online", r.contains("dopo: Il polpo ha tre cuori") && lavoro() == nil, r)
    r = await dico("sì"); let on = try? await YouTubeGestione.video("v1", token: "t"); prova("titolo: col si' cambia", on?.titolo == "Il polpo ha tre cuori", (r, on as Any))
    r = await dico("mostrami il piano")
    r = await dico("metti le copertine a tutti i video"); prova("copertine: le prende LavoriStore, le idee restano", lavoro()?.tipo == .copertine && lavoro()?.stato == .proposto && idee() == 3, (r, L.lavori.map(\.titolo)))
    r = await dico("no"); prova("\"no\": chiude le copertine, non scarta le idee", lavoro()?.stato == .annullato && idee() == 3, r)
    r = await dico("metti le copertine a tutti i video"); r = await dico("annulla"); prova("\"annulla\": idem", lavoro()?.stato == .annullato && idee() == 3, r)
    r = await dico("metti le copertine a tutti i video"); let primo = lavoro()!.id
    r = await dico("ok la 1"); await calma()
    prova("\"ok la 1\" e' per le idee, le copertine aspettano ancora", idee(.fatta) == 1 && L.lavori.first { $0.id == primo }?.stato == .proposto, (r, idee(.fatta)))
    r = await dico("no"); prova("adesso il no e' per l'anteprima del video", L.lavori.first { $0.id == primo }?.stato == .proposto && r.contains("Resta pronto") && store.caricati.isEmpty, r)

    // l'anteprima di un video, poi copertine: "si'" fa le copertine e non pubblica
    let x = pronto("I ricci", a); ContestoChat.nelCanale(a.id) { chat.chiediOk(x, store: store) }
    r = await dico("metti le copertine a tutti i video"); let sua = lavoro()!.id
    r = await dico("si'"); await calma()
    prova("\"si'\" dopo le copertine: non pubblica il video", store.caricati.isEmpty && L.lavori.first { $0.id == sua }?.stato != .proposto, (r, store.caricati))
    ContestoChat.nelCanale(a.id) { chat.chiediOk(x, store: store) }
    r = await dico("basta"); prova("\"basta\" sotto l'anteprima: non pubblica", store.caricati.isEmpty && r.contains("Resta pronto"), r)
    ContestoChat.nelCanale(a.id) { chat.chiediOk(x, store: store) }
    r = await dico("pubblica"); prova("\"pubblica\" sotto l'anteprima: quel video", store.caricati == [x.id], r)

    // un si' scritto prima che arrivasse la domanda nuova
    let y = pronto("Le lontre", a); r = await dico("metti le copertine a tutti i video"); let terzo = lavoro()!.id, vista = chat.ultimoDetto(a.id)
    ContestoChat.nelCanale(a.id) { chat.chiediOk(y, store: store) }
    await ContestoChat.$conversazione.withValue(a.id) { await chat.elabora("si'", vista: vista, store: store) }
    prova("si' in ritardo: ne' copertine ne' caricamento, richiede", store.caricati == [x.id] && L.lavori.first { $0.id == terzo }?.stato == .proposto && ultima().contains("Le lontre"), ultima())
    // e al contrario: l'ultima cosa e' il lavoro, il si' era per l'anteprima
    let v2 = chat.ultimoDetto(a.id); r = await dico("metti le copertine a tutti i video"); let quarto = lavoro()!.id
    await ContestoChat.$conversazione.withValue(a.id) { await chat.elabora("si'", vista: v2, store: store) }
    prova("si' in ritardo prima delle copertine: richiede", store.caricati == [x.id] && L.lavori.first { $0.id == quarto }?.stato == .proposto && ultima().contains("richiedo"), ultima())

    // ogni conversazione ha le sue domande
    ContestoChat.nelCanale(a.id) { chat.chiediOk(y, store: store) }
    chat.apriConversazione(b.id); r = await dico("sì"); prova("un si' nella chat di un altro canale non pubblica", store.caricati == [x.id], r)
    chat.apriConversazione(Conversazione.generale); r = await dico("sì"); prova("nemmeno in Generale", store.caricati == [x.id], r)
    r = await dico("dammi 2 idee per Cucina"); prova("in Generale il canale nominato", Piano.proposte(store.channel(b.id)!).count == 2 && idee() == 2, r)
    chat.apriConversazione(a.id); r = await dico("sì"); prova("nella sua conversazione il si' vale ancora", store.caricati == [x.id, y.id], r)

    // stesse parole, comandi diversi
    let quanti = store.projects.count
    r = await dico("fammi un video come questo https://youtu.be/altrui00001"); prova("link: lo prende LavoriStore, non il piano", (lavoro()?.tipo == .rifai || r.contains("video") || r.contains("link")) && store.projects.count == quanti && idee(.approvata) == 0, r)
    r = await dico("annulla")
    r = await dico("domani fai uno short sulle volpi"); await calma(); prova("ordine con un giorno: piano", store.channel(a.id)?.piano?.contains { $0.testo == "Volpi" } == true, r)

    // il browser lavora: le sue istruzioni a lui, il resto all'app
    UserDefaults.standard.set(true, forKey: "webResearch")   // con Internet spento non si naviga (Permessi.swift)
    chat.invia("naviga su esempio.it", store: store); for _ in 0..<400 where !B.acting { try? await Task.sleep(nanoseconds: 5_000_000) }
    UserDefaults.standard.set(false, forKey: "webResearch")
    B.dette = []
    chat.invia("apri il secondo risultato", store: store); chat.invia("mostrami il piano", store: store); chat.invia("fai tutto tu", store: store); chat.invia("metti le copertine a tutti i video", store: store)
    prova("browser: solo le sue istruzioni", B.dette == ["apri il secondo risultato"] && chat.coda.count == 3, (B.dette, chat.coda.map(\.testo)))
    B.acting = false; await calma()
    chat.coda.map(\.id).forEach(chat.togli)
    ComandoPianoCheck()
}

/// Senza app: quale riconoscitore prende la frase. Al massimo uno fra i comandi che cambiano qualcosa.
@MainActor func ComandoPianoCheck() {
    for (s, chi) in [("cambia nome: Dino Facile", "nessuno"), ("metti le copertine a tutti", "lavori"), ("dammi 3 idee", "piano"), ("domani fai la 2", "piano"), ("traduci i titoli in inglese", "lavori"),
                     ("cambia il titolo dell'ultimo video in \"Il mare\"", "piano"), ("mostrami il piano", "piano"), ("apri un canale di cucina", "lavori"), ("come stai?", "nessuno"), ("vai su wikipedia.org", "nessuno")] {
        let p = ComandoPiano.leggi(s) != nil, l = ComandoYouTube.leggi(s) != nil
        prova("di chi e' \"\(s)\"", (p ? "piano" : l ? "lavori" : "nessuno") == chi && !(p && l), (p, l))
    }
}
