import Foundation
@testable import App

/// "Rifallo meglio" dalla chat: quale video, che cosa hai chiesto, e quando invece si rigira uguale.
@MainActor func migliorie() async {
    let chat = ChatStore.shared, g = Gestione.shared, L = LavoriStore.shared
    func nuovo(_ giro: Bool = true) async -> (AppStore, Channel) {
        let s = AppStore(); s.lento = 5; s.pilotaFinto = true
        g.domande = Domande(); g.modifiche = []; g.fermaOrdini(); L.lavori = []; chat.coda = []; chat.codaInPausa = false; chat.messages = []; chat.rifacendo = nil; chat.chiestoDiMigliorare = nil
        var a = Channel(title: "Animali"); a.niche = "animali"; a.youtubeChannelId = "UCmio"; s.update(a); s.channels[0].decide = .insieme; s.channels[0].autopilot = false; a = s.channels[0]
        chat.collega(s); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(a.id)
        await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"ciao","action":null}"#)
        pronto("I ricci", s, a, gg: 1, giro: giro); pronto("Le lontre", s, a, gg: 5, giro: giro)
        return (s, a)
    }
    @discardableResult func pronto(_ t: String, _ s: AppStore, _ c: Channel, gg: Double, giro: Bool) -> UUID {
        var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.factsChecked = true; p.createdAt = Date().addingTimeInterval(-gg * 86_400); p.giro = giro ? true : nil
        p.shots = (1...4).map { Shot(narration: "\(t) cosa numero \($0) detta bene.") }; p = s.girato(p); s.update(p); return p.id
    }
    func calma(_ s: AppStore) async { try? await Task.sleep(nanoseconds: 60_000_000); for _ in 0..<600 where s.busy != nil || chat.corrente != nil { try? await Task.sleep(nanoseconds: 5_000_000) }; try? await Task.sleep(nanoseconds: 20_000_000) }
    func titolo(_ s: AppStore) -> [String] { s.migliorati.map { m in s.projects.first { $0.id == m.video }?.youtubeTitle ?? "?" } }

    // capire la frase
    for (f, r) in [("rifallo", ""), ("Rifallo meglio", ""), ("rifallo meglio!", ""), ("non mi piace, miglioralo", ""), ("No, non mi piace. Rifallo", ""), ("rifallo ma più veloce", "più veloce"), ("rifallo con la parte del cuore più chiara", "con la parte del cuore più chiara"), ("ok, miglioralo, per favore", ""),
                   ("rifallo meglio, la frase 3 non si capisce", "la frase 3 non si capisce"), ("rendilo più veloce", "più veloce"), ("rifallo più bello", ""), ("miglioralo un po'", ""), ("non mi convince, rifallo senza il pezzo sul sangue", "senza il pezzo sul sangue")] {
        let o = OrdineMigliora.leggi(f); prova("capito \"\(f)\"", o != nil && o?.richiesta == r && o?.quale == "" && o?.uguale == false, o as Any)
    }
    for (f, q, r) in [("rifai l'ultimo video", "l'ultimo video", ""), ("migliora il video sui ricci", "il video sui ricci", ""), ("rifai il video sui ricci ma piu' lento", "il video sui ricci", "piu' lento"), ("rifai meglio l'ultimo short: non si vede il cuore", "l'ultimo short", "non si vede il cuore")] {
        let o = OrdineMigliora.leggi(f); prova("capito \"\(f)\"", o?.quale == q && o?.richiesta == r && o?.uguale == false, o as Any)
    }
    for f in ["rifallo uguale", "rifai l'ultimo video uguale", "rifallo identico", "rifai il video sui ricci tale e quale", "rifallo cosi' com'era"] { prova("uguale: \(f)", OrdineMigliora.leggi(f)?.uguale == true && OrdineMigliora.leggi(f)?.richiesta == "", OrdineMigliora.leggi(f) as Any) }
    for f in ["puoi rifarlo?", "rifallo quando hai finito", "non rifarlo", "non rifallo", "fai un video sui ricci", "migliora il titolo dell'ultimo video", "migliora il canale", "rifallo domani", "hai rifatto il video?", "non mi piace", "rifai la copertina", "rifallo come questo", "sistema la descrizione"] { prova("non e' \"rifallo meglio\": \(f)", OrdineMigliora.leggi(f) == nil, OrdineMigliora.leggi(f) as Any) }
    for f in ["torna a quella di prima", "ok, torna alla versione precedente", "era meglio prima", "rimetti quello di prima"] { prova("torna: \(f)", OrdineMigliora.torna(f)) }
    for f in ["come prima", "torna indietro", "prima era meglio?"] { prova("non e' torna: \(f)", !OrdineMigliora.torna(f)) }

    // nella chat vera
    for (f, t, r) in [("rifallo meglio", "I ricci", ""), ("non mi piace, miglioralo", "I ricci", ""), ("rifallo ma più veloce", "I ricci", "più veloce"), ("rifai l'ultimo video", "I ricci", ""), ("migliora il video sulle lontre", "Le lontre", ""), ("rifai il video sulle lontre con la parte della coda più chiara", "Le lontre", "con la parte della coda più chiara")] {
        let (s, _) = await nuovo(); let n = s.projects.count, x = await scrivo(f, s); await calma(s)
        prova("\"\(f)\": migliora quello, e lo rigira", titolo(s) == [t] && s.migliorati.first?.richiesta == r && s.creati.isEmpty && s.projects.count == n && s.projects.first { $0.youtubeTitle == t }?.status == .rendered && chat.messages.contains { $0.text.contains("Ho cambiato solo questo") } && s.caricati.isEmpty, (titolo(s), s.migliorati, x))
    }
    do {   // l'ultimo di cui si e' parlato, anche se non e' il piu' nuovo; e sotto l'anteprima
        let (s, _) = await nuovo(); chat.messages.append(ChatMessage(fromUser: false, text: "Pronto: Le lontre", projectId: s.projects.first { $0.youtubeTitle == "Le lontre" }!.id)); chat.messages[chat.messages.count - 1].conversazione = chat.aperta
        _ = await scrivo("rifallo", s); await calma(s); prova("\"rifallo\": quello di cui si parlava", titolo(s) == ["Le lontre"], titolo(s))
        let (z, _) = await nuovo(); chat.chiediOk(z.projects.first { $0.youtubeTitle == "Le lontre" }!, store: z)
        _ = await scrivo("non mi piace, rifallo", z); await calma(z); prova("sotto l'anteprima: quello, e non si pubblica", titolo(z) == ["Le lontre"] && z.caricati.isEmpty, (titolo(z), z.titoliCaricati))
    }
    for f in ["rifallo uguale", "rifai l'ultimo video uguale"] { let (s, _) = await nuovo(); let t = await scrivo(f, s); await calma(s); prova("\"\(f)\": stesso copione", s.migliorati.isEmpty && t.contains("stesso copione") && s.creati.isEmpty, t) }
    do {   // file rovinato: si rigira e basta, salvo che tu chieda di migliorarlo
        let (s, _) = await nuovo(); let i = s.projects.firstIndex { $0.youtubeTitle == "I ricci" }!; try? FileManager.default.removeItem(at: s.videoURL(s.projects[i])!)
        var t = await scrivo("rifai l'ultimo video", s); await calma(s); prova("file rovinato: rigirato uguale", s.migliorati.isEmpty && t.contains("stesso copione"), t)
        s.projects[s.projects.firstIndex { $0.youtubeTitle == "I ricci" }!].status = .failed
        t = await scrivo("rifallo meglio", s); await calma(s); prova("rovinato, ma \"meglio\": migliorato", titolo(s) == ["I ricci"], t)
    }
    do {   // niente da migliorare: chiede, e la risposta e' la richiesta
        let (s, _) = await nuovo(); s.nienteDaMigliorare = true
        var t = await scrivo("rifallo meglio", s); await calma(s); prova("niente da migliorare: chiede e non rigira", t.contains("Che cosa non ti piace") && s.projects.allSatisfy { $0.status == .rendered } && s.busy == nil && chat.rifacendo == nil, t)
        t = await scrivo("il cuore si vede male", s); await calma(s); prova("la risposta diventa la richiesta", s.migliorati.map(\.richiesta) == ["", "il cuore si vede male"], s.migliorati)
        _ = await scrivo("rifallo meglio", s); await calma(s); t = await scrivo("niente, va bene cosi'", s); prova("\"niente\": resta com'e'", t.contains("resta com'e'") && s.migliorati.count == 3, t)
        _ = await scrivo("rifallo meglio", s); await calma(s); t = await scrivo("fai uno short sui gufi", s); await calma(s); prova("un comando resta un comando", s.migliorati.count == 4 && s.creati.count == 1, (s.migliorati, s.creati, t))
    }
    do {   // gia' online: una copia, l'originale non si tocca
        let (s, _) = await nuovo(); let i = s.projects.firstIndex { $0.youtubeTitle == "I ricci" }!, id = s.projects[i].id; s.projects[i].status = .uploaded; s.projects[i].youtubeVideoId = "x"
        _ = await scrivo("rifallo meglio", s); await calma(s)
        prova("gia' online: ne nasce una copia", s.projects.count == 3 && s.projects.first { $0.id == id }?.status == .uploaded && s.projects.contains { $0.id != id && $0.youtubeTitle == "I ricci" && $0.status == .rendered && $0.youtubeVideoId == nil } && s.caricati.isEmpty, s.projects.map(\.status))
    }
    do {   // torna a quella di prima
        let (s, _) = await nuovo(); _ = await scrivo("rifallo meglio", s); await calma(s); let t = await scrivo("torna a quella di prima", s)
        prova("torna a quella di prima", s.tornati.count == 1 && t.contains("tornata"), t)
    }
    do {   // le scene di prima: niente promesse
        let (s, _) = await nuovo(false); var t = await scrivo("rifallo ma piu' veloce", s); await calma(s); prova("non e' uno Short spiegato: lo dice", s.migliorati.isEmpty && t.contains("scene di prima") && s.busy == nil, t)
        t = await scrivo("rifai l'ultimo video", s); await calma(s); prova("e \"rifai\" lo rigira", s.migliorati.isEmpty && chat.messages.contains { $0.text.contains("stesso copione") }, t)
    }
    do {   // un link mandato dopo il video: "rifallo" parla del link
        let (s, _) = await nuovo(); chat.messages.append(ChatMessage(fromUser: true, text: "https://youtu.be/altrui00001")); chat.messages[chat.messages.count - 1].conversazione = chat.aperta
        _ = await scrivo("rifallo", s); await calma(s); prova("dopo un link: non tocca i tuoi video", s.migliorati.isEmpty, s.migliorati)
    }
}
