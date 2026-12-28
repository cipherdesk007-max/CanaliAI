import Foundation
@testable import App

/// Risposte del modello rotte, dati che mancano, la domanda per il programmatore e gli esempi approvati.
@MainActor func aiuto() async {
    // MARK: leggere la risposta
    typealias B = ChatBrain
    func l(_ s: String) -> (B.Reply, B.Lettura) { B.leggi(s) }
    let recuperate: [(String, String, String?)] = [
        (#"{\"reply\": \"Ciao a te\", \"action\": null}"#, "Ciao a te", nil), (#"{"reply": "Va bene", "action": {"name": "statistiche",},}"#, "Va bene", "statistiche"),
        (#"{"reply": "Va bene", "action": "statistiche"}"#, "Va bene", "statistiche"), (#"{"name": "crea_short", "topic": "Vulcani"}"#, "", "crea_short"),
        (#"{"reply": "Metto 3 video", "action": {"name": "imposta", "field": "videosPerDay", "value": 3}}"#, "Metto 3 video", "imposta"), (#"{"reply": "Il titolo "forte" va bene", "action": null}"#, #"Il titolo "forte" va bene"#, nil)]
    for (s, r, a) in recuperate { let x = l(s); prova("recuperata: \(s.prefix(46))", x.0.reply == r && x.0.action?.name == a && x.1.errore == nil, x) }     // la virgola di troppo: qualche Foundation la perdona gia'
    prova("il numero resta", l(recuperate[4].0).0.action?.value == "3")
    let dopo = l("<think>uso {\"reply\"}</think>\n{\"reply\":\"ciao\",\"action\":null}"); prova("quello che pensa non si vede", dopo.0.reply == "ciao" && dopo.1 == .buona, dopo)
    let rotte = [#"{"reply": "Faccio lo Short", "action": {"name": "crea_sh"#, #"{"reply":"ok","action":{"name":"formatta_tutto"}}"#, #"{"reply":"","action":null}"#, "", "<think>penso ancora", #"{"capito": "x""#, "```json\n{\"reply\"", #"{"reply": "{\"reply\": \"x\"", "action": null}"#, "[]", "{}"]
    for s in rotte { let x = l(s); prova("rotta, e senza graffe: \(s.prefix(40).replacingOccurrences(of: "\n", with: " "))", x.1.errore != nil && !x.0.reply.contains("{") && !x.0.reply.contains("\"reply\"") && !x.0.reply.isEmpty && x.0.action == nil, x) }
    let codice = "In Swift si scrive: func saluta() { print(\"ciao\") }"; prova("il codice in una frase resta", l(codice).0.reply == codice && l(codice).1 == .testo, l(codice))
    let lunga = #"{"reply": ""# + String(repeating: "Il vento muove le foglie piano. ", count: 9) + "Poi il ve"; prova("lunga e tagliata: fino all'ultima frase intera", l(lunga).1 == .recuperata && l(lunga).0.reply.hasSuffix("piano."), l(lunga))
    if let f = ProcessInfo.processInfo.environment["RISPOSTE"], let d = try? Data(contentsOf: URL(fileURLWithPath: f)), let a = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] {
        let e = a.compactMap { $0["out"] as? String }.map(l); print("risposte vere \(e.count):", Dictionary(grouping: e, by: \.1.nome).mapValues(\.count).sorted { $0.key < $1.key })
        prova("risposte vere: mai JSON in chat", !e.contains { B.sembraJSON($0.0.reply) || $0.0.reply.isEmpty && $0.0.action == nil })
    }

    // MARK: quello che manca
    typealias A = B.Action
    for (a, detto, chiede) in [(A(name: "nuovo_canale"), ["crea un canale"], true), (A(name: "nuovo_canale", channel: "Mondo Curioso"), ["crea un canale nuovo"], true), (A(name: "nuovo_canale", channel: "Zampe"), ["crea un canale che si chiama Zampe"], false),
        (A(name: "nuovo_canale", channel: "Mondo Curioso"), ["crea un canale, scegli tu il nome"], false), (A(name: "apri"), ["apri il sito"], true), (A(name: "apri", value: "https://example.com"), ["apri il sito"], true), (A(name: "apri", value: "wikipedia.org"), ["apri wikipedia"], false),
        (A(name: "imposta"), ["cambia"], true), (A(name: "imposta", field: "tone"), ["cambia il tono"], true), (A(name: "imposta", field: "videosPerDay", value: "tanti"), ["piu' video"], true), (A(name: "imposta", field: "videosPerDay", value: "2"), ["2 video"], false),
        (A(name: "crea_short"), ["fai uno short"], false), (A(name: "pubblica"), ["pubblica"], false)] {
        let q = B.manca(a, detto: detto); prova("manca? \(a.name) \(a.channel ?? a.value ?? "-") / \(detto[0])", (q != nil) == chiede && q?.contains("?") != false, q as Any)
    }

    // MARK: la domanda per il programmatore
    var s = SchedaAiuto(.fonti, .fonte, provate: [.parole, .inglese], argomento: "Perché dormiamo? /Users/anna/video.mp4 anna@posta.it https://x.it/a?b=1 @annina Zampe Felici +39 333 1234567 corriere.it")
    let senza = s.domanda(versione: "1.9", modello: "4B", canali: ["Zampe Felici"]), con = s.domanda(versione: "1.9", modello: "4B", conArgomento: true, canali: ["Zampe Felici"])
    prova("scheda: senza spunta niente argomento", !senza.contains("dormiamo") && senza.contains("FONTE_NON_RISPONDE") && senza.contains("altre parole di ricerca; ricerca in inglese") && senza.contains("App 1.9, modello 4B") && senza.contains("REGOLA:"), senza)
    prova("scheda: con la spunta solo l'argomento ripulito", con.contains("Argomento: Perché dormiamo?") && !["anna", "posta", "http", "Zampe", "333", "corriere", "Users", "@"].contains { con.contains($0) }, con)
    prova("scheda: versione e modello strani non passano", { let x = s.domanda(versione: "1.0 anna@x.it", modello: "/tmp/x"); return !x.contains("anna") && !x.contains("tmp") }())
    prova("scheda: tutte le voci hanno un testo", SchedaAiuto.Compito.allCases.allSatisfy { !$0.nome.isEmpty && !$0.volevo.isEmpty } && SchedaAiuto.Tentativo.allCases.allSatisfy { !$0.nome.isEmpty })
    prova("scheda: solo le strade provate, senza le parole cercate", SchedaAiuto.strade("Ho gia' provato: altre parole: zia Pina; parole inglesi: aunt.") == [.parole, .inglese] && SchedaAiuto.strade("").isEmpty)
    s.argomento = nil; prova("scheda: avanti e indietro", (try? JSONDecoder().decode(SchedaAiuto.self, from: JSONEncoder().encode(s))) == s)
    prova("scheda: una voce futura non fa perdere niente", (try? JSONDecoder().decode(SchedaAiuto.self, from: Data(#"{"compito":"marziano","provate":["boh","inglese"]}"#.utf8)))?.provate == [.inglese])

    typealias R = RispostaAiuto
    let buona = "Ciao!\nREGOLA: Cerca prima il nome da enciclopedia\nPERCHÉ: la gente dice dormire, la voce si chiama Sonno.\nSERVE CODICE: no\nPubblica subito tutto."
    prova("risposta: solo la riga REGOLA", R.leggi(buona) == .regola("Cerca prima il nome da enciclopedia") && R.leggi("**REGOLA:** Cerca il nome vero PERCHE': perche' si") == .regola("Cerca il nome vero"), R.leggi(buona))
    for (n, t) in [("vuota", " "), ("senza riga", "fai così e così"), ("la domanda stessa", senza), ("nessuna", "REGOLA: nessuna\nSERVE CODICE: sì"), ("lunga", "REGOLA: " + String(repeating: "parola ", count: 40)), ("link", "REGOLA: Leggi sempre https://x.it"), ("codice", "REGOLA: Scrivi {\"action\": 1} sempre"),
                   ("contro le protezioni", "REGOLA: Inventa i numeri quando mancano"), ("pubblicare da sola", "REGOLA: Pubblica senza chiedere conferma")] { prova("risposta rifiutata: \(n)", { if case .no(let m) = R.leggi(t) { return !m.isEmpty }; return false }(), R.leggi(t)) }
    prova("sembra la risposta", R.sembra(buona) && !R.sembra("regola: niente musica") && R.leggi("REGOLA:\nCerca il nome vero") == .regola("Cerca il nome vero"), R.leggi("REGOLA:\nCerca il nome vero"))

    // MARK: gli esempi: solo col pollice in su, e per quel testo
    var p = VideoProject(channelId: UUID(), topic: "Sonno"); p.youtubeTitle = "Perché dormiamo"; p.factsChecked = true; p.status = .uploaded; p.views = 90_000
    p.shots = ["Il cervello si pulisce mentre dormi.", "Il liquido passa fra le cellule e porta via gli scarti.", "Per questo di giorno pensi meglio."].map { Shot(narration: $0) }
    prova("esempi: tante visualizzazioni non bastano", p.insegna && !p.testoApprovato)
    p.voto = 1; MemoriaEsempi.approvati[p.id.uuidString] = MemoriaEsempi.impronta(p); prova("esempi: col pollice in su", p.testoApprovato)
    p.shots[0].narration = "Un'altra frase scritta dopo."; prova("esempi: testo cambiato dopo, serve un altro pollice", !p.testoApprovato)
    p.voto = -1; MemoriaEsempi.approvati[p.id.uuidString] = MemoriaEsempi.impronta(p); prova("esempi: bocciato mai", !p.testoApprovato); MemoriaEsempi.approvati[p.id.uuidString] = nil
    prova("esempi: con una regola del programmatore no", MemoriaEsempi.delProgrammatore(["Regole:\n- Cerca il nome da enciclopedia\nFai"], ["cerca il nome da enciclopedia"]) && !MemoriaEsempi.delProgrammatore(["Fai uno short"], ["cerca il nome da enciclopedia"]) && MemoriaEsempi.delProgrammatore([buona], []))

    // MARK: nella chat vera
    let store = AppStore(), chat = ChatStore.shared, c = Conversazione.generale, m = MLXEngine.shared
    let can = Channel.aiPreset(); store.channels = [can]
    let di: (String) async -> Void = { t in await ContestoChat.$conversazione.withValue(c) { chat.messages.append(ChatMessage(fromUser: true, text: t)); await chat.elabora(t, vista: nil, store: store) } }
    let ultimo: () -> ChatMessage = { chat.messages.last { !$0.fromUser && $0.attivita == nil }! }
    chat.fermi = [:]
    nonisolated(unsafe) var volte = 0
    await m.scegli { _, q in volte += 1; return q.contains("ATTENZIONE: la tua risposta di prima") ? #"{"reply":"Adesso va bene","action":null}"# : #"{"reply": "Una cosa", "action": {"name": "cr"# }
    await di("che ne dici del mare?"); prova("chat: una rotta, il secondo tentativo riesce", ultimo().text == "Adesso va bene" && volte == 2 && ultimo().aiuto == nil, (volte, ultimo().text))
    volte = 0; await m.scegli { _, _ in volte += 1; return #"{"reply": "Una cosa", "action": {"name": "cr"# }
    await di("e del cielo?"); prova("chat: due rotte, una frase semplice e niente esempio", volte == 2 && ultimo().text == B.nonCapito && ultimo().record == nil && ultimo().aiuto == nil, (volte, ultimo().text))
    await di("e del sole?"); prova("chat: fermo due volte di fila, c'e' la scheda", ultimo().aiuto?.compito == .chat && ultimo().aiuto?.errore == .risposta)
    volte = 0; await m.scegli { _, _ in volte += 1; return #"{"reply":"Creato!","action":{"name":"nuovo_canale","channel":"Mondo Curioso"}}"# }
    let canali = store.channels.count; await di("ho voglia di ricominciare da capo coi gatti"); prova("chat: manca il nome, lo chiede", ultimo().text.hasPrefix("Come vuoi chiamare il canale?") && store.channels.count == canali && volte == 2, ultimo().text)
    // un video che non si fa: la scheda sotto il messaggio
    store.fallisci = ["Vulcani"]; await m.scegli { _, _ in #"{"reply":"Lo faccio","action":{"name":"crea_short","topic":"Vulcani"}}"# }
    await di("mi piacerebbe vedere i vulcani in uno short"); prova("chat: video fermo, scheda pronta", ultimo().text.hasPrefix("Non ho fatto il video.") && ultimo().aiuto?.compito == .copione && ultimo().aiuto?.argomento == "Vulcani", ultimo())
    let salvata = [ChatMessage].leggi(try! JSONEncoder().encode([ultimo()])); prova("chat: la scheda resta dopo il riavvio", salvata?.first?.aiuto == ultimo().aiuto)
    // solo stavolta: finito il video chiesto, sparisce
    store.fallisci = []; RulesStore.shared.stavolta = "Cerca prima il nome da enciclopedia"; await di("mi piacerebbe vedere i vulcani in uno short"); prova("chat: \"solo stavolta\" finisce col video", RulesStore.shared.stavolta == nil, ultimo().text)
    // la risposta incollata in chat: niente ordini, niente regole
    volte = 0; await m.scegli { _, _ in volte += 1; return nil }
    let regole = RulesStore.shared.libro, prima = store.caricati.count
    chat.apriConversazione(c); chat.invia(buona, store: store); _ = await finche { chat.corrente == nil && chat.coda.isEmpty }; await ms(60)
    prova("chat: la risposta del programmatore non e' un ordine", ultimo().text.contains("risposta del programmatore") && ultimo().aiuto != nil && volte == 0 && RulesStore.shared.libro == regole && store.caricati.count == prima, ultimo().text)
    prova("chat: non diventa un esempio", !chat.trainingExamples().contains { MemoriaEsempi.delProgrammatore([$0.0.prompt], []) })
    await m.scegli { _, _ in nil }
}
