import Foundation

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

    // audio: file pronti, guida, "fatto"
    k = (await chiama("/prova/chiamate"))["c"] as! [String]
    await di("carica gli audio agli ultimi 2"); await di("vai")
    prova("audio: file pronti e tocca a te", l.tipo == .audio && l.stato == .aspettaTe && l.voci.allSatisfy { $0.file != nil } && L.guida?.lavoro == l.id, "\(l.voci) \(ultima)")
    prova("audio: pagina Lingue del video giusto", L.passi(L.guida!).contains { $0.pagina == "https://studio.youtube.com/video/mio00000001/translations" })
    let k2 = (await chiama("/prova/chiamate"))["c"] as! [String]; prova("audio: niente mandato con l'API", !k2.dropFirst(k.count).contains { $0.hasPrefix("POST") || $0.hasPrefix("PUT") })
    await di("fatto"); prova("audio: uno segnato", l.voci.map(\.stato) == [.fatta, .daFare] && l.voci[0].nota == "caricato da te"); await di("ho fatto"); prova("audio: finito", l.stato == .fatto)

    // rifare un video
    await di("fammi un video come questo https://www.youtube.com/watch?v=altrui00001")
    prova("rifai: scheda, niente creato", l.tipo == .rifai && l.stato == .proposto && l.piano?.mio == false && store.creati.isEmpty && l.righe.contains { $0.contains("dal rullino") }, "\(l.righe)")
    store.ritocca = { p in p.youtubeTitle = "Perché l'impero romano è crollato davvero"; p.shots = ["Le casse di Roma erano vuote da anni.", "I confini costavano troppo.", "Ogni imperatore durava pochi mesi.", "Le monete valevano sempre meno e i soldati non venivano pagati.", "Le citta' si svuotarono.", "Rimase solo l'Oriente."].map { var s = Shot(); s.narration = $0; return s } }
    await di("si"); let fatto = store.projects.first { $0.id == l.progetto }
    prova("rifai: titolo e frase copiati corretti", l.stato == .fatto && fatto?.youtubeTitle == "Le casse di Roma erano vuote da anni" && fatto?.shots.count == 5 && chat.messages.last?.projectId == l.progetto, "\(l.stato) \(fatto?.youtubeTitle ?? "") \(ultima)")
    prova("rifai: guida senza parole altrui", store.guide.last?.contains("Forma da seguire") == true && store.guide.last?.contains("monete") == false)
    store.ritocca = { p in p.shots = (0..<4).map { _ in var s = Shot(); s.narration = "Le monete valevano sempre meno e i soldati non venivano pagati da mesi."; return s } }
    let prima = store.projects.count; await di("rifallo https://youtu.be/altrui00001"); await di("si")
    prova("rifai: tutto copiato = buttato", l.stato == .fermato && store.projects.count == prima && ultima.contains("troppo simile"), ultima); L.annulla(l.id); store.ritocca = nil
    await di("https://youtu.be/mio00000001"); prova("rifai: il mio si riconosce", l.piano?.mio == true && l.titolo == "Rifaccio il tuo video"); await di("si"); prova("rifai: il mio parte dal mio testo", l.stato == .fatto && store.testi.last?.contains("Frase 1 sui polpi") == true && store.testi.first == "", "\(store.testi)")
    for (s, t) in [("rifai https://www.youtube.com/playlist?list=PL1", "playlist"), ("rifai https://www.youtube.com/@x", "canale"), ("ricrea https://www.tiktok.com/@a/video/1", "rullino"), ("rifai https://youtu.be/diretta0001", "diretta"), ("rifai https://youtu.be/privato0001", "privato")] { await di(s); prova("rifai: \(t)", ultima.contains(t), ultima) }

    // canale nuovo, fino in fondo
    await di("creiamo un canale nuovo sui dinosauri"); prova("canale: parte dal tema", l.nuovo?.passo == .pubblico && l.nuovo?.tema == "Dinosauri", ultima)
    await di("bambini, in italiano"); prova("canale: nomi", l.nuovo?.passo == .nome && ultima.contains("1. "), ultima)
    await di("carica le copertine"); prova("canale: un altro comando non e' una risposta", l.tipo == .copertine); await di("annulla"); await di("riprendi il canale")
    let q = L.lavori.last { $0.nuovo != nil }!.id; var n: CanaleGuidato { L.lavoro(q)!.nuovo! }
    await di("Dino Facile"); prova("canale: riassunto con foto, copertina e 5 idee", n.passo == .riassunto && n.nome == "Dino Facile" && n.idee.count == 5 && n.foto != nil && n.copertina != nil, "\(n)")
    await di("cambia tono: allegro"); prova("canale: corretto", n.tono == "allegro" && n.passo == .riassunto); let canali = store.channels.count
    await di("si"); prova("canale: nell'app, tocca all'utente", n.passo == .crea && L.lavoro(q)!.stato == .aspettaTe && store.channels.count == canali + 1 && L.guida?.lavoro == q)
    store.scelto = nil; await di("fatto"); prova("canale: scelto uno vecchio", ultima.contains("gia' collegato") && n.passo == .collega, ultima)
    let ora = ISO8601DateFormatter().string(from: Date())
    _ = await chiama("/prova/nasce?id=UCvecchio&t=Altro&d=2019-01-01T00:00:00Z"); store.scelto = ("UCvecchio", "Altro"); await di("fatto"); prova("canale: dubbio", n.passo == .verifica, ultima)
    await di("no"); prova("canale: no scollega", store.channel(n.locale!)?.isConnected == false && n.passo == .crea)
    _ = await chiama("/prova/nasce?id=UCnuovo&t=Dino%20Facile&d=\(ora)"); store.scelto = ("UCnuovo", "Dino Facile"); await di("ho fatto"); prova("canale: riconosciuto, chiede prima di scrivere", n.passo == .applica, ultima)
    var b = (await chiama("/prova/canale?id=UCnuovo"))["channel"] as! [String: Any]; prova("canale: prima del si' online niente", b["description"] == nil)
    await di("si"); b = (await chiama("/prova/canale?id=UCnuovo"))["channel"] as! [String: Any]
    prova("canale: testi online", L.lavoro(q)!.stato == .fatto && b["description"] as? String == n.descrizione && b["defaultLanguage"] as? String == "it" && n.fatti == ["testi", "copertina"], "\(b) \(ultima)")

    // vecchi dati e app chiusa a meta'
    var x = l; x.video = VideoPubblico(id: "a", titolo: "b", canale: "c"); x.creato = Date().addingTimeInterval(-31 * 86_400); x.stato = .proposto; var y = l; y.stato = .inCorso; y.adesso = "x"
    let z = LavoriYouTube.pulisci([x, y]); prova("dati di altri via dopo 30 giorni, lavori a meta' fermi", z[0].video == nil && z[0].stato == .annullato && z[1].stato == .fermato && z[1].adesso == nil)
}
