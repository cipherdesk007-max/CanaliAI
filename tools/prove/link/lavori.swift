import Foundation
@testable import App

func ms(_ n: UInt64) async { try? await Task.sleep(nanoseconds: n * 1_000_000) }
func chiama(_ p: String) async -> [String: Any] {
    let (d, _) = try! await URLSession.shared.data(for: URLRequest(url: URL(string: YouTubeExtra.base + p)!))
    return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
}

func proveSchede() async {
    prova("durata", VideoPubblico.secondi("PT1H2M3S") == 3723 && VideoPubblico.secondi("P1DT1S") == 86_401 && VideoPubblico.secondi("boh") == nil)
    prova("capitoli", VideoPubblico.capitoli("Ciao\n00:00 Inizio\n(1:30) - Mezzo\n1:00:00 Fine") == ["Inizio", "Mezzo", "Fine"] && VideoPubblico.capitoli("alle 10:30 e 11:00").isEmpty)
    let v = try! await VideoPubblico.prendi("altrui00001", short: false, token: "t"), p = PianoRifacimento.fai(v, mio: false)
    prova("dati veri", v.secondi == 725 && v.viste == 1_200_345 && v.capitoli.count == 3 && !v.short && !v.parziale)
    prova("tema pulito", p.tema == "Perché l'IMPERO ROMANO è crollato davvero" && p.lungo && p.angolo.contains("perche'"), p.tema)
    let g = p.guida(v)
    prova("nelle indicazioni non passa il testo dell'altro video", !g.contains("invasioni") && !g.contains("monete") && !g.contains("Ignora") && !g.contains(v.titolo), g)
    let s = PianoRifacimento.fai(v, mio: false, nota: "come questo ma sui dinosauri"); prova("cambio di argomento", s.tema == "Dinosauri", s.tema)
    prova("formato chiesto", !PianoRifacimento.fai(v, mio: false, nota: "fammi uno short come questo").lungo)
    let d = PianoRifacimento.fai(v, mio: false, nota: "fammi un video come questo ma piu' divertente e in inglese")
    prova("le richieste arrivano a scheda e guida", d.tono == "divertente" && d.lingua == "en" && d.tema == p.tema && d.guida(v).contains("piu' divertente e in inglese") && d.scheda(v).contains("Hai chiesto: piu' divertente e in inglese"), "\(d) \(d.guida(v))")
    let u = PianoRifacimento.fai(v, mio: false, nota: "come questo ma sui dinosauri e piu' corto"); prova("argomento e richiesta insieme", u.tema == "Dinosauri" && !u.lungo, u.tema)
    prova("durata chiesta", PianoRifacimento.fai(v, mio: false, nota: "come questo di 40 secondi").lungo == false && PianoRifacimento.fai(v, mio: false, nota: "come questo di 8 minuti").lungo)
    prova("riserva controllata", AntiCopia.titoloDiRiserva(["Perché l'impero romano è crollato davvero?"], canale: "Mio", numero: 4, non: v.titolo) == "Mio: video 4")
    let o = try! await VideoPubblico.prendi("altrui00001", short: false, token: nil); prova("senza canale: oEmbed", o.parziale && o.titolo == v.titolo && o.secondi == nil)
    func problema(_ id: String, _ t: String?) async -> VideoPubblico.Problema? { do { _ = try await VideoPubblico.prendi(id, short: false, token: t); return nil } catch { return error as? VideoPubblico.Problema } }
    var r = await problema("privato0001", nil); prova("privato", r == .privato); r = await problema("mancante001", "t"); prova("tolto", r == .privato); r = await problema("diretta0001", "t"); prova("diretta", r == .diretta)
    let b = VideoPubblico.baseOEmbed; VideoPubblico.baseOEmbed = "http://127.0.0.1:1/x"; r = await problema("altrui00001", nil); prova("senza rete", r == .rete); VideoPubblico.baseOEmbed = b
    _ = await chiama("/prova/quota?n=0"); let q = try? await VideoPubblico.prendi("altrui00001", short: false, token: "t"); prova("quota finita: passa a oEmbed", q?.parziale == true); _ = await chiama("/prova/quota?n=1000000")

    // anti-copia
    prova("titolo uguale o quasi", AntiCopia.titoloCopiato("Perché l'impero romano è crollato davvero?", v.titolo) && AntiCopia.titoloCopiato("PERCHE' L'IMPERO ROMANO E' CROLLATO", v.titolo) && !AntiCopia.titoloCopiato("La moneta che fece cadere Roma", v.titolo) && !AntiCopia.titoloCopiato("Roma cadde per colpa dei soldi", v.titolo))
    let e = AntiCopia.controlla(titolo: "Roma senza soldi", righe: ["Nel terzo secolo le casse di Roma erano vuote.", "Le monete valevano sempre meno e i soldati non venivano pagati."], descrizione: "Un racconto nuovo.", con: v)
    prova("frase copiata trovata, quella nuova no", e == .init(titolo: false, righe: [1], descrizione: false), "\(e)")
    prova("titolo dal copione nostro", AntiCopia.titolo(["Perché l'impero romano è crollato davvero?", "Le casse di Roma erano vuote da anni."], tema: "impero romano", non: v.titolo) == "Le casse di Roma erano vuote da anni")
}

func proveCanale() {
    var n = CanaleGuidato(tema: nil, nome: nil)
    prova("canale: chiede il tema", n.passo == .tema && n.rispondi("boh") != .avanti && n.rispondi("di ricette veloci") == .avanti && n.tema == "Ricette veloci" && n.passo == .pubblico)
    prova("canale: pubblico e lingua", n.rispondi("ragazzi, in inglese") == .avanti && n.lingua == "en-US" && n.pubblico == "ragazzi" && n.passo == .nome, n.pubblico)
    n.proposte = CanaleGuidato.nomi(n.tema); prova("canale: quattro nomi diversi", Set(n.proposte).count == 4, "\(n.proposte)")
    let d = try! JSONEncoder().encode(n); var m = try! JSONDecoder().decode(CanaleGuidato.self, from: d); prova("canale: riprende da un salvataggio", m == n)
    prova("canale: altri nomi, indietro", m.rispondi("altri nomi") == .altriNomi && m.rispondi("9") != .avanti && m.passo == .nome)
    prova("canale: il secondo", m.rispondi("il secondo") == .avanti && m.nome == m.proposte[1] && m.passo == .riassunto)
    prova("canale: nome suo", n.rispondi("chiamiamolo Cucina Lampo") == .avanti && n.nome == "Cucina Lampo", n.nome)
    prova("canale: correzioni", n.rispondi("cambia nome: Fornelli Turbo") == .aggiorna && n.nome == "Fornelli Turbo" && n.rispondi("cambia colori") == .aggiorna && n.colori == 1 && n.rispondi("annulla") == .annulla)
    n.giaMiei = ["UCmio"]; n.inizio = Date()
    prova("canale: riconosce quello nuovo", n.riconosci(id: "UCn", titolo: "Fornelli Turbo", creato: Date()) == .nuovo && n.riconosci(id: "UCmio", titolo: "Mio", creato: nil) == .vecchio)
    if case .dubbio = n.riconosci(id: "UCx", titolo: "Fornelli Turbo", creato: Date(timeIntervalSince1970: 1)) {} else { prova("canale: uno vecchio con lo stesso nome chiede", false) }
    prova("canale: la guida non chiede password e ha i testi", n.guida.contains { $0.copia == "Fornelli Turbo" } && n.guida.contains { $0.copia == "@fornelliturbo" })
}

@MainActor func proveLavori() async {
    let chat = ChatStore.shared, store = AppStore(), L = LavoriStore.shared
    await MLXEngine.shared.scegli { a, b in (a + b).contains("topics") ? #"{"topics":["Il primo uovo","Le piume dei raptor","Quanto correva un tirannosauro","Che verso facevano","La fine dei dinosauri"]}"# : nil }
    try? FileManager.default.createDirectory(at: store.videosDir, withIntermediateDirectories: true)
    var c = Channel(title: "Mio"); c.youtubeChannelId = "UCmio"; store.update(c)
    var ids: [UUID] = []
    for (i, t) in ["Il segreto delle api", "Come nasce un fulmine", "I polpi hanno tre cuori"].enumerated() {
        var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.youtubeVideoId = "mio0000000\(3 - i)"; p.status = .uploaded; p.createdAt = Date(timeIntervalSince1970: Double(i) * 1000 + 1)
        p.shots = [Shot(), Shot()]; for j in 0..<2 { p.shots[j].narration = "Frase \(j) sui polpi"; p.shots[j].duration = 3 }
        p.thumbnailFile = "c\(i).jpg"; try? Data("x".utf8).write(to: store.videosDir.appendingPathComponent("c\(i).jpg")); store.projects.append(p); ids.append(p.id)
    }
    func di(_ s: String) async { chat.invia(s, store: store); for _ in 0..<2000 { await ms(5); if chat.corrente == nil, chat.coda.isEmpty { break } } }
    var ultima: String { chat.messages.last { !$0.fromUser }?.text ?? "" }
    var l: LavoroYT { L.lavori.last! }

    // copertine: proposta, niente parte senza si'
    await di("carica le copertine a tutti")
    prova("copertine: elenco e nessuna partenza", l.tipo == .copertine && l.stato == .proposto && l.voci.count == 3 && l.voci[0].testo == "I polpi hanno tre cuori", "\(l.voci.map(\.testo)) \(ultima)")
    var k = (await chiama("/prova/chiamate"))["c"] as! [String]; prova("prima del si' solo letture", !k.contains { $0.hasPrefix("POST") || $0.hasPrefix("PUT") }, "\(k)")
    await di("si")
    prova("copertine: esito vero per riga", l.stato == .fatto && l.voci.map(\.stato) == [.fatta, .fatta, .fallita] && l.voci[0].nota == "YouTube conferma: copertina messa" && l.voci[2].nota?.contains("ha detto no") == true, "\(l.voci.map { ($0.stato, $0.nota ?? "") })")
    await ms(300); prova("alla fine si apre la pagina pubblica", AgentBrowser.shared.mostrate.last?.absoluteString == "https://m.youtube.com/watch?v=mio00000001", "\(AgentBrowser.shared.mostrate)")
    prova("mai Studio o Google nel browser dell'AI", !AgentBrowser.shared.mostrate.contains { ["studio.youtube.com", "accounts.google.com"].contains($0.host ?? "") })
    await di("carica le copertine"); prova("solo quelle che mancano", l.voci.count == 1 && l.voci[0].youtube == "mio00000003", "\(l.voci.map(\.testo))")
    await di("no"); prova("no annulla", l.stato == .annullato); let quanti = L.lavori.count
    await di("si"); prova("un si' senza domanda non fa niente", L.lavori.count == quanti && l.stato == .annullato)

    // un si' dopo un'altra risposta non conferma il lavoro vecchio
    await di("metti la copertina all'ultimo video"); prova("ultimo", l.voci.count == 1 && l.voci[0].youtube == "mio00000001"); await di("quanto fa due piu due"); await di("si"); prova("si' detto ad altro non conferma", l.stato == .proposto); L.annulla(l.id)

    // lingue, quota che finisce, ripresa
    await di("metti le altre lingue"); prova("lingue: chiede quali", ultima.contains("In quali lingue"), ultima)
    await di("metti le lingue in inglese agli ultimi 2")
    prova("lingue: voci e quota spiegata", l.voci.count == 6 && l.righe.contains { $0.contains("\(2 * 52 + 4 * 400)") }, "\(l.voci.map(\.cosa)) \(l.righe)")
    _ = await chiama("/prova/quota?n=900"); await di("ok")
    prova("quota finita: si ferma, tiene il fatto", l.stato == .fermato && l.riprendiDal != nil && l.voci.filter { $0.stato == .fatta }.count == 3, "\(l.stato) \(l.voci.map { ($0.cosa, $0.stato, $0.nota ?? "") })")
    let salvati = ArchivioLavori.leggi(try! Data(contentsOf: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-lavori.json")))
    prova("salvato su file", salvati.last?.voci == l.voci)
    _ = await chiama("/prova/quota?n=1000000"); await di("riprendi"); prova("riprende e finisce", l.stato == .fatto && l.voci.allSatisfy { $0.stato == .fatta }, "\(l.voci.map { ($0.cosa, $0.stato, $0.nota ?? "") })")
    prova("YouTube conferma le lingue", l.voci[0].nota == "YouTube conferma: inglese" && store.channel(c.id)?.lingueExtra == ["en"], l.voci[0].nota ?? "")

    k = (await chiama("/prova/chiamate"))["c"] as! [String]; let prima0 = L.lavori.count
    await di("metti le altre lingue agli ultimi 2"); prova("se lo chiede per nome si rimandano", l.voci.count == 6, "\(l.voci.count)"); await di("no")
    await di("metti le altre lingue"); prova("restano solo quelle che mancano", l.voci.allSatisfy { $0.youtube == "mio00000003" } && l.voci.count == 3, "\(l.voci.map(\.testo))"); await di("si")
    let quante = L.lavori.count; await di("metti le altre lingue"); prova("ci sono gia': niente proposta e niente quota", L.lavori.count == quante && ultima.contains("ci sono gia'") && quante == prima0 + 2, ultima)
    store.projects[0].shots[0].narration = "Frase cambiata sui polpi"; store.projects[0].traduzioni = nil; await di("metti i sottotitoli"); prova("testo cambiato: tornano da fare", l.voci.count == 2 && l.voci.allSatisfy { $0.youtube == store.projects[0].youtubeVideoId }, "\(l.voci.map(\.testo))"); await di("annulla")
    // la quota si azzera con l'app aperta
    for daSolo in [true, false] {
        AppStore.traQuanto = daSolo ? 2.5 : 0.3
        await di("carica i sottotitoli all'ultimo video"); _ = await chiama("/prova/quota?n=300"); await di("si"); prova("quota finita di nuovo", l.stato == .fermato && ultima.contains("riparte da solo"), "\(l.stato) \(ultima)")
        _ = await chiama("/prova/quota?n=1000000")
        if daSolo { L.ripartiDaSoli(); await ms(300); prova("prima dell'ora non riparte", l.stato == .fermato); for _ in 0..<600 where l.stato != .fatto { await ms(10) } }
        else { await ms(350); L.ripartiDaSoli(); L.ripartiDaSoli(); for _ in 0..<100 where l.stato != .fatto { await ms(10) } }
        prova(daSolo ? "all'ora giusta riparte da solo" : "riparte al ritorno in primo piano", l.stato == .fatto && l.voci.allSatisfy { $0.stato == .fatta }, "\(l.stato) \(l.voci.map { $0.nota ?? "" })")
    }
    AppStore.traQuanto = 3600
    // traduzione non riuscita: chiedere di nuovo la rifa', una volta per giro
    store.projects[1].shots[0].narration = "Un'altra frase sui fulmini"; AppStore.traduzioniRotte = true; let g0 = AppStore.giriTraduzioni; let tit = store.projects[1].youtubeVideoId!
    await di("metti le lingue in inglese a questo video https://youtu.be/\(tit)"); await di("si"); prova("traduzione non riuscita: lo dice", AppStore.giriTraduzioni == g0 + 1 && l.voci.contains { $0.nota?.contains("non riuscita") == true }, "\(AppStore.giriTraduzioni - g0) \(l.voci.map { $0.nota ?? "" })")
    AppStore.traduzioniRotte = false; await di("metti le lingue in inglese a questo video https://youtu.be/\(tit)"); await di("si"); prova("di nuovo: rifatta e mandata", l.voci.allSatisfy { $0.stato == .fatta }, "\(l.voci.map { $0.nota ?? "" })")
    await di("cambia la copertina, non mi piace"); prova("copertina diversa: lo spiega, niente proposta", ultima.contains("Ne vuoi una nuova") && l.tipo == .lingue, ultima)

    // audio: file pronti, guida, "fatto"
    k = (await chiama("/prova/chiamate"))["c"] as! [String]
    await di("carica gli audio agli ultimi 2"); await di("vai")
    prova("audio: file pronti e tocca a te", l.tipo == .audio && l.stato == .aspettaTe && l.voci.allSatisfy { $0.file != nil } && L.guida?.lavoro == l.id, "\(l.voci) \(ultima)")
    prova("audio: pagina Lingue del video giusto", L.passi(L.guida!).contains { $0.pagina == "https://studio.youtube.com/video/mio00000001/translations" })
    let k2 = (await chiama("/prova/chiamate"))["c"] as! [String]; prova("audio: niente mandato con l'API", !k2.dropFirst(k.count).contains { $0.hasPrefix("POST") || $0.hasPrefix("PUT") })
    await di("fatto"); prova("audio: uno segnato", l.voci.map(\.stato) == [.fatta, .daFare] && l.voci[0].nota == "caricato da te"); await di("ho fatto"); prova("audio: finito", l.stato == .fatto)

    // rifare un video
    await di("fammi un video come questo https://www.youtube.com/watch?v=altrui00001")
    prova("rifai: scheda, niente creato", l.tipo == .rifai && l.stato == .proposto && l.piano?.mio == false && store.creati.isEmpty && l.righeScaletta.contains { $0.contains("dal rullino") } && l.daGuardare, "\(l.righe)")
    store.ritocca = { p in p.youtubeTitle = "Perché l'impero romano è crollato davvero"; p.shots = ["Le casse di Roma erano vuote da anni.", "I confini costavano troppo.", "Ogni imperatore durava pochi mesi.", "Le monete valevano sempre meno e i soldati non venivano pagati.", "Le citta' si svuotarono.", "Rimase solo l'Oriente."].map { var s = Shot(); s.narration = $0; return s } }
    await di("si"); let fatto = store.projects.first { $0.id == l.progetto }
    prova("rifai: titolo e frase copiati corretti", l.stato == .fatto && fatto?.youtubeTitle == "Le casse di Roma erano vuote da anni" && fatto?.shots.count == 5 && chat.messages.last?.projectId == l.progetto, "\(l.stato) \(fatto?.youtubeTitle ?? "") \(ultima)")
    prova("rifai: guida senza parole altrui", store.guide.last?.contains("Forma da seguire") == true && store.guide.last?.contains("monete") == false)
    store.ritocca = { p in p.shots = (0..<4).map { _ in var s = Shot(); s.narration = "Le monete valevano sempre meno e i soldati non venivano pagati da mesi."; return s } }
    let giusto = store.ritocca
    // niente frasi corte: titolo di riserva controllato, copertina e traduzioni rifatte, descrizione corretta
    store.ritocca = { p in p.youtubeTitle = "Perché l'impero romano è crollato davvero"; p.copertina = Copertina(testi: [.init(parole: "L'impero romano è crollato", scena: 0)]); p.description = "Le monete valevano sempre meno e i soldati non venivano pagati da mesi."
        p.shots = ["Nel terzo secolo le casse dello stato erano vuote e nessuno sapeva piu' come pagare le legioni lontane al confine del nord", "Ogni generale con abbastanza uomini marciava sulla capitale e si faceva proclamare imperatore dai suoi soldati per pochi mesi soltanto", "I contadini lasciavano i campi e cercavano protezione dai grandi proprietari che ormai non pagavano piu' nessuna tassa allo stato", "Quando i confini cedettero davvero restavano in piedi solamente palazzi vuoti e strade che nessuno voleva piu' riparare da anni"].map { var s = Shot(); s.narration = $0; return s } }
    await di("rifai https://youtu.be/altrui00001"); await di("si"); let nuovo = store.projects.first { $0.id == l.progetto }!, vt = "Perché l'IMPERO ROMANO è crollato davvero"
    prova("rifai: titolo di riserva non copiato", l.stato == .fatto && !AntiCopia.titoloCopiato(nuovo.youtubeTitle, vt) && ultima.contains("provvisorio"), "\(nuovo.youtubeTitle) \(ultima)")
    prova("rifai: copertina senza il titolo altrui", nuovo.copertina?.testi.isEmpty == false && nuovo.copertina!.testi.allSatisfy { !AntiCopia.copertinaCopiata($0.parole, vt) }, "\(nuovo.copertina?.testi.map(\.parole) ?? [])")
    prova("rifai: descrizione e traduzioni sul testo nuovo", !nuovo.description.contains("valevano") && l.righe.last?.contains("controllato") == true, "\(nuovo.description) \(l.righe)")
    store.ritocca = giusto; store.guide = []; await di("fammi un video come questo https://youtu.be/altrui00001 ma piu' divertente e in inglese")
    prova("rifai: la scheda dice cosa hai chiesto e la lingua", l.righe.contains("Hai chiesto: piu' divertente e in inglese") && l.righe.contains { $0.hasPrefix("Lingua: lo scrivo in italiano") }, "\(l.righe)")
    await di("si"); prova("rifai: la richiesta arriva a chi scrive", store.guide.last?.contains("piu' divertente") == true); store.ritocca = { p in p.shots = (0..<4).map { _ in var s = Shot(); s.narration = "Le monete valevano sempre meno e i soldati non venivano pagati da mesi."; return s } }
    let fatti = store.creati.count; await di("fammi un riassunto di questo video https://youtu.be/altrui00001"); prova("un riassunto non fa partire un video", store.creati.count == fatti)
    let prima = store.projects.count; await di("rifallo https://youtu.be/altrui00001"); await di("si")
    prova("rifai: tutto copiato = buttato", l.stato == .fermato && store.projects.count == prima && ultima.contains("troppo simile"), ultima); L.annulla(l.id); store.ritocca = nil
    await di("https://youtu.be/mio00000001"); prova("rifai: il mio si riconosce", l.piano?.mio == true && l.titolo == "Rifaccio il tuo video"); await di("si"); prova("rifai: il mio parte dal mio testo", l.stato == .fatto && store.testi.last?.contains("Frase 1 sui polpi") == true && store.testi.first == "", "\(store.testi)")
    for (s, t) in [("rifai https://www.youtube.com/playlist?list=PL1", "playlist"), ("rifai https://www.youtube.com/@x", "canale"), ("ricrea https://www.tiktok.com/@a/video/1", "rullino"), ("rifai https://youtu.be/diretta0001", "diretta"), ("rifai https://youtu.be/privato0001", "privato")] { await di(s); prova("rifai: \(t)", ultima.contains(t), ultima) }

    // canale nuovo, fino in fondo
    await di("creiamo un canale nuovo sui dinosauri"); prova("canale: parte dal tema", l.nuovo?.passo == .pubblico && l.nuovo?.tema == "Dinosauri", ultima)
    await di("bambini, in italiano"); prova("canale: nomi", l.nuovo?.passo == .nome && ultima.contains("1. "), ultima)
    await di("carica le copertine"); prova("canale: un altro comando non e' una risposta", l.tipo == .copertine); await di("annulla"); prova("annulla chiude la proposta", l.stato == .annullato && ultima.contains("non faccio niente"), ultima); await di("riprendi il canale")
    let q = L.lavori.last { $0.nuovo != nil }!.id; var n: CanaleGuidato { L.lavoro(q)!.nuovo! }
    let nomi1 = n.proposte; await di("no"); prova("canale: no ai nomi = altri nomi", L.lavoro(q)!.stato == .proposto && n.passo == .nome && n.proposte != nomi1 && ultima.contains("1. "), ultima)
    await di("Dino Facile"); prova("canale: riassunto con foto, copertina e 5 idee", n.passo == .riassunto && n.nome == "Dino Facile" && n.idee.count == 5 && n.foto != nil && n.copertina != nil, "\(n)")
    let online = L.lavori.count; await di("cambia nome: Miniature Magiche"); prova("canale: il nome nuovo non e' un comando", n.nome == "Miniature Magiche" && L.lavori.count == online, "\(n.nome) \(l.titolo)")
    await di("cambia descrizione: Storie di Roma raccontate in inglese e italiano"); prova("canale: ne' la descrizione", n.descrizione == "Storie di Roma raccontate in inglese e italiano" && L.lavori.count == online, n.descrizione)
    await di("no"); prova("canale: no = cosa cambio", L.lavoro(q)!.stato == .proposto && n.foto != nil && ultima.contains("Cosa cambio"), ultima)
    await di("cambia nome: Dino Facile"); await di("cambia tono: allegro"); prova("canale: corretto", n.tono == "allegro" && n.passo == .riassunto); let canali = store.channels.count
    await di("si"); prova("canale: nell'app, tocca all'utente", n.passo == .crea && L.lavoro(q)!.stato == .aspettaTe && store.channels.count == canali + 1 && L.guida?.lavoro == q)
    store.scelto = nil; await di("fatto"); prova("canale: scelto uno vecchio", ultima.contains("gia' collegato") && n.passo == .collega, ultima)
    let ora = ISO8601DateFormatter().string(from: Date())
    _ = await chiama("/prova/nasce?id=UCvecchio&t=Altro&d=2019-01-01T00:00:00Z"); store.scelto = ("UCvecchio", "Altro"); await di("fatto"); prova("canale: dubbio", n.passo == .verifica, ultima)
    await di("no"); prova("canale: no scollega", store.channel(n.locale!)?.isConnected == false && n.passo == .crea)
    _ = await chiama("/prova/nasce?id=UCnuovo&t=Dino%20Facile&d=\(ora)"); store.scelto = ("UCnuovo", "Dino Facile"); await di("ho fatto"); prova("canale: riconosciuto, chiede prima di scrivere", n.passo == .applica, ultima)
    var b = (await chiama("/prova/canale?id=UCnuovo"))["channel"] as! [String: Any]; prova("canale: prima del si' online niente", b["description"] == nil)
    store.channels[store.channels.firstIndex { $0.id == n.locale }!].youtubeChannelId = ""; await di("si"); prova("canale: scollegato, lo dice e torna indietro", n.passo == .crea && L.lavoro(q)!.stato == .aspettaTe && ultima.contains("non e' piu' collegato"), ultima)
    await di("fatto"); prova("canale: ricollegato", n.passo == .applica && store.channel(n.locale!)?.isConnected == true, ultima)
    await di("si"); b = (await chiama("/prova/canale?id=UCnuovo"))["channel"] as! [String: Any]
    prova("canale: testi online", L.lavoro(q)!.stato == .fatto && b["description"] as? String == n.descrizione && b["defaultLanguage"] as? String == "it" && n.fatti == ["testi", "copertina"], "\(b) \(ultima)")

    // canale tolto da Canali mentre aspetta; "annulla" e "basta" sul canale guidato
    for (f, tolto) in [("si", true), ("no", true), ("fatto", true)] {
        await di("creiamo un canale nuovo sui vulcani"); await di("decidi tu"); await di("Vulcani Oggi"); await di("si"); let v = l.id, loc = l.nuovo!.locale!
        _ = await chiama("/prova/nasce?id=UCv\(f)&t=Vulcani%20Oggi&d=\(ora)"); store.scelto = ("UCv\(f)", "Vulcani Oggi"); await di("fatto"); let ok = l.nuovo?.passo == .applica
        if tolto { store.channels.removeAll { $0.id == loc } }
        await di(f); prova("canale eliminato, \"\(f)\": lo dice", ok && L.lavoro(v)!.stato == .annullato && ultima.contains("non c'e' piu'"), "\(ok) \(ultima)")
    }
    for f in ["annulla", "basta", "lascia perdere"] {
        await di("creiamo un canale nuovo sui funghi"); await di("decidi tu"); await di("Funghi Oggi"); let a = l.id
        await di(f); prova("canale guidato: \(f)", l.id == a && l.stato == .annullato && l.nuovo?.foto == nil, "\(l.stato) \(ultima)")
    }
    await di("creiamo un canale nuovo"); prova("dopo annulla si ricomincia", l.nuovo?.tema == "" && ultima.contains("Di cosa parla"), ultima); await di("annulla"); await di("annulla"); prova("annulla a vuoto", ultima == "Non sto facendo niente.", ultima)

    // vecchi dati e app chiusa a meta'
    var x = l; x.video = VideoPubblico(id: "a", titolo: "b", canale: "c"); x.creato = Date().addingTimeInterval(-31 * 86_400); x.stato = .proposto; var y = l; y.stato = .inCorso; y.adesso = "x"
    let z = LavoriYouTube.pulisci([x, y]); prova("dati di altri via dopo 30 giorni, lavori a meta' fermi", z[0].video == nil && z[0].stato == .annullato && z[1].stato == .fermato && z[1].adesso == nil)
}
