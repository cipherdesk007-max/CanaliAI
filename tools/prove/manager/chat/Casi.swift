import Foundation
@testable import App

/// I casi trovati rileggendo tutto: ognuno parte da un'app vuota.
@MainActor func casi() async {
    let chat = ChatStore.shared, g = Gestione.shared
    var store = AppStore()
    func dico(_ s: String) async -> String { await scrivo(s, store) }
    func lavora() async { while (store.autopilotRunning && !store.autopilotRiposa) || store.busy != nil || !g.inCoda.isEmpty || !g.sveglia.isEmpty { try? await Task.sleep(nanoseconds: 5_000_000) } }
    func nuova(_ decide: ChiDecide = .insieme, autopilota: Bool = true) async -> UUID {
        store.stopAutopilot(); chat.coda.map(\.id).forEach(chat.togli); store = AppStore(); store.lento = 5
        g.domande = Domande(); g.modifiche = []; g.profili = [:]; g.inCoda = []; g.sveglia = []; g.adesso = []; g.avvisati = []
        chat.messages = []
        await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"ciao","action":null}"#)
        var c = Channel(title: "Animali"); c.pilotaConcesso = true; c.niche = "curiosita' sugli animali"; c.youtubeChannelId = "UCmio"; c.privacy = .public; c.mix = .shorts; c.autopilot = autopilota; c.decide = decide; c.videosPerDay = 2
        store.update(c); chat.collega(store); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(c.id); return c.id
    }
    func pronto(_ id: UUID, _ t: String) async -> VideoProject {
        var p = VideoProject(channelId: id, topic: t); p.youtubeTitle = t; p.description = "Tutto su \(t)."; p.factsChecked = true
        p.shots = (1...5).map { Shot(narration: "\(t) \($0) \(t) vere \(t).") }
        await store.render(p); return store.projects.first { $0.id == p.id }!
    }
    func piano(_ id: UUID) -> [IdeaPiano] { store.channel(id)?.piano ?? [] }

    // statistiche lente: quello che si approva intanto non si perde
    var id = await nuova()
    for k in 1...3 { var p = await pronto(id, "Video \(k)"); p.status = .uploaded; p.youtubeVideoId = "s\(k)"; p.createdAt = Date().addingTimeInterval(-10 * 86400); store.update(p) }
    GoogleAuth.intanto = { store.modificaPiano(id) { Piano.salva(&$0, [IdeaPiano(testo: "I lupi", stato: .approvata)]) }; store.scegliChiDecide(id, .io) }
    await store.refreshStats(); GoogleAuth.intanto = nil
    prova("statistiche: arrivate", store.projects.contains { $0.views != nil })
    prova("statistiche: il piano e chi decide restano quelli nuovi", piano(id).map(\.testo) == ["I lupi"] && store.channel(id)?.decide == .io, piano(id))

    // testi cambiati a mano dopo l'anteprima, poi l'app rilegge il canale
    id = await nuova(); let c = store.channel(id)!
    if let m = try? await store.preparaTesti(c, descrizione: "Curiosita' vere sugli animali, spiegate semplici, una nuova ogni settimana.", parole: ["polpo", "mare"]) {
        g.metti(m)
        try? await YouTubeGestione.cambiaCanale("UCmio", descrizioneVista: m.primaCanale!.descrizione, paroleViste: m.primaCanale!.parole, descrizione: "Scritta a mano", parole: "mano", lingua: "it", token: "t")
        let r = await store.applica(m); var d = try? await YouTubeGestione.leggi(canale: "UCmio", token: "t")
        prova("testi cambiati a mano: non li copre", d?.descrizione == "Scritta a mano", r)
        g.modifiche = []; g.metti(m); _ = try? await store.leggiProfilo(id, forza: true)
        prova("riletto il canale: la modifica vecchia sparisce", g.modifiche.isEmpty)
        g.metti(m); _ = await store.applica(m); d = try? await YouTubeGestione.leggi(canale: "UCmio", token: "t")
        prova("anche dopo aver riletto non li copre", d?.descrizione == "Scritta a mano")
    } else { prova("testi preparati", false) }

    // Oggi: pronti anche senza "carica da solo"; approvati e non caricati
    id = await nuova(); store.autoUpload = false
    let p1 = await pronto(id, "I lupi")
    prova("Oggi mostra il video pronto anche con il caricamento automatico spento", store.aspettaTe().contains { $0.titolo == "Da pubblicare: I lupi" }, store.aspettaTe().map(\.titolo))
    store.quotaBlockedUntil = Date().addingTimeInterval(3600)
    var r = await store.pubblicaApprovato(p1.id)
    prova("quota finita: lo dice", store.caricati.isEmpty && r.contains("quota") && !r.contains("Fatto"), r)
    prova("Oggi: approvato, da caricare", store.aspettaTe().contains { $0.titolo == "Approvato, da caricare: I lupi" }, store.aspettaTe().map(\.titolo))
    store.quotaBlockedUntil = nil; await store.riprovaApprovati()
    prova("alla riapertura riparte da solo, l'ok c'era gia'", store.titoliCaricati == ["I lupi"], store.caricati)

    // il rendering si rompe
    id = await nuova(); store.rompi = ["Lupi"]
    r = await dico("domani fai uno short sui lupi"); await lavora()
    prova("rendering rotto: idea ferma, non fatta", piano(id).first?.stato == .ferma && piano(id).first?.video != nil, piano(id))
    prova("e lo dice", chat.messages.contains { $0.text.contains("non e' riuscito") })
    prova("Oggi: video da rifare", store.aspettaTe().contains { $0.titolo.hasPrefix("Video da rifare") }, store.aspettaTe().map(\.titolo))
    store.rompi = []; let scritti = store.creati.count
    _ = store.rifaiVideo(store.projects[0].id); await lavora()
    prova("rifatto dal copione che c'era", store.creati.count == scritti && store.projects.count == 1 && store.projects[0].status == .rendered && piano(id).first?.stato == .fatta, (store.creati, piano(id)))

    // modalita' continua: dorme, si sveglia, resta accesa
    id = await nuova(); store.continuous = true; store.everyHours = 6; store.runAutopilot(); await lavora()
    prova("continua: fra un giro e l'altro riposa ed e' libera", store.autopilotRunning && store.autopilotRiposa && store.libero)
    r = await dico("domani fai uno short sui lupi"); prova("comincia subito, non fra 6 ore", r.contains("Comincio subito"), r)
    for _ in 0..<600 where store.projects.first?.status != .rendered { try? await Task.sleep(nanoseconds: 10_000_000) }
    await lavora()
    prova("fatto, e la modalita' continua e' ancora accesa", store.projects.map(\.topic) == ["Lupi"] && store.autopilotRunning, store.projects.map(\.topic))
    store.stopAutopilot(); try? await Task.sleep(nanoseconds: 50_000_000); prova("spenta", !store.autopilotRunning && !store.autopilotRiposa)

    id = await nuova(autopilota: false); store.busy = "altro"; r = await dico("domani fai uno short sui lupi")
    prova("app occupata: l'ordine aspetta nella coda della chat", chat.coda.count == 1 && store.creati.isEmpty, (r, chat.coda))
    chat.invia("ferma tutto", store: store); store.busy = nil; try? await Task.sleep(nanoseconds: 200_000_000)
    prova("ferma tutto svuota la coda", chat.coda.isEmpty && store.creati.isEmpty && piano(id).isEmpty)
    store.busy = "altro"; await ContestoChat.$conversazione.withValue(id) { _ = await chat.gestisci("domani fai uno short sui lupi", vista: nil, store: store) }
    store.stopAutopilot(); store.busy = nil; try? await Task.sleep(nanoseconds: 2_300_000_000); await lavora()
    prova("Ferma toglie anche quello in coda", store.creati.count == 0 && piano(id).first?.stato == .approvata, store.creati)

    // parole che non sono ordini, e numeri da soli
    id = await nuova()
    for s in ["oggi fai meno video", "domani fai una pausa", "oggi fai il video che ti ho detto ieri", "voglio cambiare la copertina per domani", "domani non fare un video sui gatti", "voglio 3 video", "oggi vorrei sapere come va il canale", "domani voglio riposare"] {
        _ = await dico(s); await lavora(); prova("nessun video da \"\(s)\"", store.creati.count == 0 && store.projects.isEmpty && piano(id).allSatisfy { $0.stato != .approvata }, store.projects.map(\.topic))
    }
    prova("cosa non fare e' un argomento", !ChatStore.vietaVideo("fai uno short su cosa non fare al mare") && !ChatStore.vietaVideo("uno short sui gatti che non fanno le fusa") && ChatStore.vietaVideo("per oggi non voglio video"))
    r = await dico("dammi 3 idee"); let idee = piano(id).map(\.testo)
    ContestoChat.nelCanale(id) { chat.post("Quanti minuti lo vuoi?") }
    r = await dico("2"); await lavora(); prova("un numero da solo dopo un'altra domanda non approva", store.creati.count == 0 && piano(id).allSatisfy { $0.stato == .proposta }, r)
    r = await dico("la 1 no, la 2"); prova("scelta non chiara: chiede, non tocca niente", r.contains("Non ho capito bene") && piano(id).allSatisfy { $0.stato == .proposta }, r)
    r = await dico("domani fai la 2"); await lavora()
    prova("\"domani fai la 2\" = quella, domani", store.projects.map(\.topic) == [idee[1]] && piano(id).first { $0.testo == idee[1] }?.quando.map { Calendar.current.isDateInTomorrow($0) } == true, (store.projects.map(\.topic), r))
    r = await dico("fai uno short sui gatti, metti la musica allegra"); await lavora()
    let quanti = store.creati.count
    if r.contains("non l'ho capito") { r = await dico("sì"); await lavora(); prova("richiesta non capita: lo dice, e col si' lo fa", store.creati.count == quanti + 1, r) } else { prova("richiesta non capita: lo dice", false, r) }

    // il modello propone un'idea: si chiede
    id = await nuova()
    await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"Bella idea!","action":{"name":"idea","channel":"Animali","topic":"I pinguini","value":"un altro giorno"}}"#)
    r = await dico("mi piacciono i pinguini"); await lavora()
    prova("idea dedotta dal modello: chiede, non parte", store.creati.count == 0 && piano(id).first { $0.testo == "I pinguini" }?.stato == .proposta && r.contains("Faccio un video"), r)
    r = await dico("no"); prova("no: scartata", piano(id).first { $0.testo == "I pinguini" }?.stato == .scartata, piano(id))

    // autopilota spento: resta spento
    id = await nuova(autopilota: false)
    r = await dico("aggiungi al piano uno short sulle volpi"); await lavora()
    prova("aggiungi al piano: segna e basta", store.creati.count == 0 && piano(id).first?.stato == .approvata && store.channel(id)?.autopilot == false, r)
    r = await dico("domani fai uno short sui lupi"); await lavora()
    prova("ordine con autopilota spento: solo quello, e resta spento", store.projects.map(\.topic) == ["Lupi"] && store.channel(id)?.autopilot == false && Piano.proposte(store.channel(id)!).isEmpty, (store.projects.map(\.topic), r))

    // fa tutto lui: prima quello che hai dettato, con le sue richieste
    id = await nuova(.lui)
    store.modificaPiano(id) { var i = IdeaPiano(testo: "Volpi", lungo: true, stato: .approvata); i.tua = true; i.indicazioni = Indicazioni(frasi: ["Furba davvero"]); Piano.salva(&$0, [i]) }
    store.runAutopilot(); await lavora()
    let volpi = store.projects.last
    prova("fa tutto lui: comincia dal piano, tipo e richieste giuste", volpi?.topic == "Volpi" && volpi?.kind == .long && volpi?.shots.contains { $0.narration == "Furba davvero" } == true, store.projects.map(\.topic))
    // una copia non esce da sola
    id = await nuova(.lui); var gia = await pronto(id, "I gufi"); gia.status = .uploaded; gia.youtubeVideoId = "g"; store.update(gia)
    var copia = await pronto(id, "I gufi"); copia.youtubeTitle = "Gufi ancora"; store.update(copia); _ = await pronto(id, "Le lepri")
    await store.uploadPending(channel: store.channel(id)!)
    prova("copia: non esce da sola; l'originale si'", store.titoliCaricati == ["Le lepri"], store.caricati)

    // due canali, stessa sera
    id = await nuova(.io, autopilota: false); var c2 = Channel(title: "Cucina"); c2.youtubeChannelId = "UC2"; c2.mix = .shorts; c2.decide = .io; store.update(c2); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(Conversazione.generale)
    _ = await dico("aggiungi al piano di Animali uno short sulle volpi per domani"); _ = await dico("aggiungi al piano di Cucina uno short sulla pizza per domani")
    let ore = store.channels.flatMap { $0.piano ?? [] }.compactMap(\.quando)
    prova("due canali: ore diverse", ore.count == 2 && abs(ore[0].timeIntervalSince(ore[1])) >= 3600, (ore, store.channels.map { $0.piano?.map(\.testo) as Any }))

    // il si' vale per la domanda che c'era quando l'hai scritto
    id = await nuova(); let a = await pronto(id, "Gli orsi"), b = await pronto(id, "Le foche")
    chat.chiediOk(a, store: store); let vista = chat.domanda(in: id)?.messaggio
    chat.chiediOk(b, store: store); await ContestoChat.$conversazione.withValue(id) { _ = await chat.gestisci("sì", vista: vista, store: store) }
    prova("domanda cambiata mentre scrivevi: richiede", store.caricati.isEmpty && ultima().contains("Le foche"), store.caricati)
    await ContestoChat.$conversazione.withValue(id) { _ = await chat.gestisci("sì", vista: chat.domandaAperta?.messaggio, store: store) }; prova("poi vale", store.titoliCaricati == ["Le foche"], store.caricati)
    prova("e l'altro non si e' perso", ultima().contains("Titolo: Gli orsi"), ultima())
    // l'Editor salva solo quello che si e' cambiato li'
    let base = a; var mio = a, ora = a; mio.topic = "Orsi bruni"; ora.youtubeTitle = "Titolo corretto nell'anteprima"; ora.videoFile = "nuovo.mp4"
    ora.unisci(mio, base: base); prova("Editor: tiene il titolo corretto altrove", ora.topic == "Orsi bruni" && ora.youtubeTitle == "Titolo corretto nell'anteprima" && ora.videoFile == "nuovo.mp4")
    // l'ok copre anche i testi tradotti
    prova("testi tradotti cambiati dopo l'ok: l'ok non vale piu'", Regia.impronta(a, copertina: "x", altri: ["Bears"]) != Regia.impronta(a, copertina: "x", altri: ["Bears!"]))
    store.stopAutopilot()
}
