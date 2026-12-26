import Foundation
@testable import App

/// Fermare un caricamento vuol dire tenerlo qui; "adesso" vuol dire adesso; senza rete si dice dove ritrovarlo; il rendering non cancella le modifiche.
@MainActor func fermare() async {
    let chat = ChatStore.shared, g = Gestione.shared, L = LavoriStore.shared
    func nuovo(_ modo: ChiDecide?) async -> (AppStore, UUID) {
        let s = AppStore(); s.lento = 5; s.pilotaFinto = true
        g.domande = Domande(); g.modifiche = []; g.fermaOrdini(); L.lavori = []; chat.coda = []; chat.codaInPausa = false; chat.messages = []; chat.rifacendo = nil
        var a = Channel(title: "Animali"); a.niche = "animali"; a.youtubeChannelId = "UCmio"; a.privacy = .public; s.update(a); s.channels[0].decide = modo; s.channels[0].pilotaConcesso = true; s.channels[0].autopilot = false; a = s.channels[0]
        chat.collega(s); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(a.id)
        await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"ciao","action":null}"#)
        var p = VideoProject(channelId: a.id, topic: "I ricci"); p.youtubeTitle = "I ricci"; p.factsChecked = true
        p.shots = (1...4).map { Shot(narration: "I ricci cosa numero \($0) detta bene.") }; p = s.girato(p); s.update(p)
        return (s, p.id)
    }
    func ms(_ n: UInt64) async { try? await Task.sleep(nanoseconds: n * 1_000_000) }
    func calma(_ s: AppStore) async { for _ in 0..<600 where s.busy != nil || !chat.caricamenti.isEmpty || chat.corrente != nil || s.projects.contains(where: { $0.status == .uploading }) { await ms(5) }; await ms(30) }

    // fermato dalla persona: resta qui, e nessuna delle strade automatiche lo ricarica
    for modo in [ChiDecide.insieme, .lui, .io, nil] {
        for frase in ["ferma", "annulla", "ferma tutto", "ferma il video", "tasto Stop", "tasto della scheda"] {
            let (s, v) = await nuovo(modo); s.lentoCarico = 700; let nome = "\(modo?.rawValue ?? "nil"), \(frase)"
            chat.invia("pubblica", store: s); await ms(150)
            if modo == .insieme { chat.invia("sì", store: s); await ms(150) }
            prova("\(nome): sta caricando", s.projects[0].status == .uploading, s.projects[0].status)
            if frase == "tasto Stop" { chat.fermaRisposta(); if chat.corrente == nil { chat.invia("ferma", store: s) } }
            else if frase == "tasto della scheda" { ContestoChat.$conversazione.withValue(s.channels[0].id) { chat.fermaScheda(chat.apri(.caricamento, "Carico", canale: s.channels[0].id, progetto: v), store: s) } }
            else { chat.invia(frase, store: s) }
            await calma(s)
            prova("\(nome): dice che lo tiene", chat.messages.contains { !$0.fromUser && $0.text.contains("lo tengo qui") }, chat.messages.suffix(3).map(\.text))
            prova("\(nome): tenuto, senza l'ok di prima", s.projects[0].status == .rendered && s.projects[0].tenuto == true && s.projects[0].approvato == nil && !s.daRiprovare(s.projects[0]), s.projects[0].status)
            await s.riprovaApprovati(); await s.uploadPending(channel: s.channels[0]); await calma(s)
            prova("\(nome): non riparte da solo", s.caricati.isEmpty)
            s.lentoCarico = 10; _ = await scrivo("pubblica", s); if modo == .insieme { _ = await scrivo("sì", s) }; await calma(s)
            prova("\(nome): \"pubblica\" lo riprende", s.caricati == [v], chat.messages.suffix(2).map(\.text))
        }
    }
    // fermato mentre risponde alla domanda dalla coda
    do {
        let (s, _) = await nuovo(.insieme); s.lentoCarico = 700; _ = await scrivo("pubblica", s)
        chat.invia("adesso", store: s); for _ in 0..<100 where s.projects[0].status != .uploading { await ms(5) }
        prova("dalla coda: sta caricando", s.projects[0].status == .uploading && chat.corrente != nil)
        chat.fermaRisposta(); await calma(s); await s.riprovaApprovati()
        prova("dalla coda, Stop: resta qui", s.caricati.isEmpty && s.projects[0].tenuto == true && s.projects[0].approvato == nil && chat.messages.last { !$0.fromUser && $0.attivita == nil }?.text.contains("lo tengo qui") == true, chat.messages.suffix(2).map(\.text))
    }
    // "adesso" sotto l'anteprima: senza l'ora segnata. Un si' semplice la tiene
    let domani = Date().addingTimeInterval(30 * 3600)
    for (frase, adesso) in [("pubblica adesso", true), ("pubblicalo ora", true), ("pubblica subito", true), ("adesso", true), ("subito", true), ("sì", false), ("pubblica", false), ("sì, pubblicalo", false)] {
        let (s, v) = await nuovo(.insieme); s.modifica(v) { $0.publishAt = domani }; await s.consegna(v)
        prova("anteprima con l'ora", ultima().contains("Uscirebbe"), ultima())
        _ = await scrivo(frase, s); await calma(s)
        prova("\"\(frase)\": \(adesso ? "esce adesso" : "resta l'ora")", s.caricati == [v] && (s.projects[0].publishAt == nil) == adesso, (s.caricati.count, s.projects[0].publishAt as Any, ultima()))
    }
    for f in ["per ora no", "a quell'ora", "tra un'ora", "va bene l'ora"] { prova("\"\(f)\" non e' adesso", !SceltaUscita.subito(f)) }

    // senza rete: l'ok resta, e quello che si dice e' vero
    for modo in [ChiDecide.insieme, .lui, nil] {
        let (s, v) = await nuovo(modo), nome = modo?.rawValue ?? "nil"; s.senzaRete = true
        _ = await scrivo("pubblica", s); if modo == .insieme { _ = await scrivo("sì", s) }; await calma(s)
        prova("\(nome), senza rete: lo dice", ultima().contains("in Oggi, con il tasto Riprova"), ultima())
        prova("\(nome), senza rete: in Oggi c'e' davvero", s.aspettaTe().contains { $0.cosa == .riprova(v) }, s.aspettaTe())
        prova("\(nome): l'ok resta solo dove c'era", s.approvatoValido(s.projects[0]) == (modo == .insieme) && s.projects[0].tenuto != true)
        s.senzaRete = false; await ContestoChat.$conversazione.withValue(s.channels[0].id) { await chat.carica(s.projects[0], store: s) }
        prova("\(nome): Riprova lo carica", s.caricati == [v], ultima())
    }
    do {   // dove serve l'ok, un errore vecchio non apre una scorciatoia
        let (s, v) = await nuovo(.insieme); s.modifica(v) { $0.lastError = "rete" }
        prova("insieme senza ok: si guarda, non si riprova", s.aspettaTe().contains { $0.cosa == .video(v) } && !s.aspettaTe().contains { $0.cosa == .riprova(v) })
    }

    // fine del rendering: resta quello che e' cambiato intanto
    var inizio = VideoProject(channelId: UUID(), topic: "Gufi"); inizio.youtubeTitle = "Gufi"; inizio.status = .rendering; inizio.shots = [Shot(narration: "Uno."), Shot(style: .city, narration: "Due.")]
    var fatto = inizio; fatto.status = .rendered; fatto.videoFile = "g.mp4"; fatto.audioSignature = "f"; fatto.shots[0].duration = 7; fatto.shots[0].wordTimes = [0]
    var ora = inizio; ora.youtubeTitle = "Gufi di notte"; ora.description = "Nuova"; ora.tags = ["gufi"]; ora.publishAt = domani
    var x = ora; x.finito(fatto, da: inizio)
    prova("rendering: titolo, testo e data nuovi restano", x.youtubeTitle == "Gufi di notte" && x.description == "Nuova" && x.tags == ["gufi"] && x.publishAt == domani && x.status == .rendered && x.videoFile == "g.mp4" && x.shots[0].duration == 7 && x.lastError == nil)
    ora.shots[1].narration = "Due, corretta."; x = ora; x.finito(fatto, da: inizio)
    prova("rendering: scene cambiate, restano e il video e' da rifare", x.shots[1].narration == "Due, corretta." && x.status == .draft && x.lastError == VideoProject.copioneCambiato && x.videoFile == "g.mp4")
    fatto.status = .failed; fatto.lastError = "male"; x = ora; x.finito(fatto, da: inizio)
    prova("rendering non riuscito: tocca solo l'esito", x.status == .failed && x.lastError == "male" && x.videoFile == nil && x.shots == ora.shots)

    do {   // un canale collegato durante il giro ci entra, senza fermare quello in corso
        let (s, _) = await nuovo(.lui); s.projects = []; s.pilotaFinto = false; s.lento = 150; s.channels[0].autopilot = true; s.channels[0].videosPerDay = 1
        s.runAutopilot(); for _ in 0..<400 where s.creati.isEmpty { await ms(5) }
        var c2 = Channel(title: "Cucina"); c2.pilotaConcesso = true; c2.niche = "ricette"; c2.autopilot = true; c2.decide = .lui; c2.videosPerDay = 1; s.update(c2)
        for _ in 0..<2000 where s.autopilotRunning { await ms(5) }
        prova("canale nuovo a meta' giro: fatti tutti e due", Set(s.creati) == ["Animali", "Cucina"] && !s.projects.contains { $0.status == .draft }, (s.creati, s.projects.map(\.status)))
        s.stopAutopilot()
    }
}
