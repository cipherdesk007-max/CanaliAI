import Foundation
@testable import App

/// Un filmato finto: `n` scene di colore diverso lunghe `s` secondi, con qualcosa che si muove.
func filmato(_ n: Int, _ s: Double, nero: Bool = false) -> Visione {
    var o = Occhiata()
    for k in 0..<Int(Double(n) * s * 4) {
        let t = Double(k) / 4, z = Int(t / s), x = Int(t * 40) % 140
        var b = [UInt8](repeating: 0, count: 160 * 90 * 3)
        if !nero { for r in 0..<90 { for c in 0..<160 { let i = (r * 160 + c) * 3, m = c >= x && c < x + 20; b[i] = m ? 250 : UInt8(30 + z * 37 % 150); b[i + 1] = m ? 240 : UInt8(90 + z * 61 % 140); b[i + 2] = UInt8(z * 83 % 120) } } }
        o.guarda(Quadro(w: 160, h: 90, rgb: b, t: t)!)
    }
    return o.esito(durata: Double(n) * s)
}

@MainActor func proveRifai() async {
    let chat = ChatStore.shared, store = AppStore(), L = LavoriStore.shared, b = AgentBrowser.shared
    try? FileManager.default.createDirectory(at: store.videosDir, withIntermediateDirectories: true)
    var c = Channel(title: "Mio"); c.youtubeChannelId = "UCmio"; c.privacy = .public; c.decide = .lui; store.update(c)
    chat.negozio = nil; chat.collega(store)
    func di(_ s: String, _ m: [ChatMedia] = []) async { chat.invia(s, media: m, store: store); for _ in 0..<2000 { await ms(5); if chat.corrente == nil, chat.coda.isEmpty { break } } }
    var ultimo: ChatMessage { chat.messages.last { !$0.fromUser && $0.attivita == nil }! }
    var l: LavoroYT { L.lavori.last { $0.tipo == .rifai }! }
    let V = "https://youtu.be/b4WIIO9cBXI?is=4n3SWXly", righe = ["Nel buio qualcosa si muove piano.", "La luce cambia e la forma diventa chiara.", "Poi il ritmo accelera senza avviso.", "Ogni passo porta piu' vicino alla meta.", "Un dettaglio piccolo cambia tutto.", "Alla fine resta una domanda sola."]
    store.ritocca = { p in p.youtubeTitle = "Quello che nessuno guarda"; p.shots = righe.map { var s = Shot(); s.narration = $0; return s } }

    // frasi
    for s in ["guarda questo \(V)", "Guardalo con me \(V)", "guardiamolo insieme \(V)", "guarda questo video \(V) e fanne uno uguale", "fai un video cosi' \(V)", "fai un video così \(V)", "fammene uno cosi' ma sui vulcani \(V)", "fai uno così ma su Marte \(V)", "uno cosi' \(V)", "voglio un video cosi \(V)"] {
        if case .rifai? = ComandoYouTube.leggi(s) { prova("capito: \(s)", true) } else { prova("capito: \(s)", false, "\(String(describing: ComandoYouTube.leggi(s)))") }
    }
    for s in ["guarda i sottotitoli di questo \(V)", "cosa ne pensi di questo \(V)", "guarda se piove", "fai un video cosi' poi ti dico", "guarda che bello"] { if case .rifai? = ComandoYouTube.leggi(s) { prova("non c'entra: \(s)", false) } else { prova("non c'entra: \(s)", true) } }
    for (s, v) in [("uno cosi' ma sui vulcani", "Vulcani"), ("fai uno così ma su Marte", "Marte"), ("fanne uno cosi' sulle api", "Api"), ("come questo", nil)] as [(String, String?)] { prova("argomento: \(s)", PianoRifacimento.temaDetto(s) == v, "\(PianoRifacimento.temaDetto(s) ?? "nil")") }
    for (s, v) in [("fanne uno cosi'", true), ("fai un video come questo ma sui gatti", true), ("rifallo", true), ("che bello", false), ("mettilo nel video", false), ("fammi uno short cosi'", true), ("non rifarlo", false), ("cosa vedi?", false)] { prova("file: \(s)", ComandoYouTube.rifaFile(s) == v) }

    // dove metterlo e come farlo non sono argomenti
    for (s, v) in [("fai un video cosi' su questo canale", nil), ("uno cosi' su YouTube per il mio canale", nil), ("ma su un tono serio", nil), ("fallo uguale su TikTok", nil), ("uno cosi' su Cucina Lampo", nil), ("uno cosi' su questo canale ma sui vulcani", "Vulcani"), ("uno cosi' su Marte per il mio canale", "Marte"), ("uno cosi' sul canale di Suez", "Canale di Suez")] as [(String, String?)] { let t = PianoRifacimento.temaDetto(s, canali: ["Cucina Lampo"]); prova("argomento o no: \(s)", t == v, t ?? "nil") }
    for (s, v) in [("fai un video con questa foto come copertina", false), ("fammi un video come al solito con queste foto", false), ("fai un video sul mare, tipo documentario", false), ("fai un video con questa foto come sfondo", false), ("fai un video come questa foto", true), ("fammi un video uguale", true), ("crea uno short simile a questo", true), ("fai uno short tipo questo", true), ("fai un video come nel video", true)] { prova("file: \(s)", ComandoYouTube.rifaFile(s) == v) }
    // un discorso con le sue parti resta un video normale; le scene da vedere no
    for (s, v) in [("Fammi un video sul Vesuvio in cui parli dell'eruzione, poi di Pompei, infine del rischio di oggi", "Vesuvio"), ("fai uno short sui gatti in cui dici cosa mangiano, poi quanto dormono e infine perche' fanno le fusa", "Gatti"), ("fammi un video dove spieghi la storia di Roma, poi Cesare e infine la caduta dell'impero", "La storia di Roma")] {
        prova("discorso: \(s)", ComandoYouTube.leggi(s) == nil && ComandoYouTube.discorso(s)?.tema == v && ComandoYouTube.discorso(s)?.guida.contains("3. ") == true, "\(String(describing: ComandoYouTube.leggi(s))) \(String(describing: ComandoYouTube.discorso(s)))")
    }
    for s in ["fammi un video dove si vede un bosco, poi un lupo che corre, infine il tramonto", "fai un video cosi': una duna, poi un robot, infine la luna", "fammi un video sul mare dove si vede un porto, poi una rete, infine la sera"] { if case .descritto(let p)? = ComandoYouTube.leggi(s) { prova("scene: \(s)", p.count == 3 && ComandoYouTube.discorso(s) == nil) } else { prova("scene: \(s)", false, "\(String(describing: ComandoYouTube.leggi(s)))") } }
    store.guide = []; await di("Fammi un video sul Vesuvio in cui parli dell'eruzione, poi di Pompei, infine del rischio di oggi")
    prova("Vesuvio: parte subito, con l'ordine chiesto", store.projects.first?.topic == "Vesuvio" && store.guide.last?.contains("2. di Pompei") == true && ultimo.uscita != nil, "\(store.projects.map(\.topic)) guida \(store.guide.last ?? "nil") pagine \(chat.pages.map(\.title)) \(ultimo.text)")
    await di("lo tengo"); await di("fammi un video sul mare dove si vede un porto, poi una rete, infine la sera")
    prova("scene con l'argomento gia' detto: non lo richiede", l.piano?.tema == "Mare" && ultimo.text.contains("Lo faccio?"), "\(l.piano?.tema ?? "") \(ultimo.text)"); await di("no")
    await di("fai un video con questa foto come copertina", [ChatMedia()]); prova("foto come copertina: non e' un esempio", !(l.stato == .proposto), ultimo.text)
    // confronto fra telefoni con "duello" nella descrizione: resta sull'argomento
    do {
        var w = LavoroYT(tipo: .rifai, titolo: "x", conversazione: Conversazione.generale), v = VideoPubblico(id: "tel00000001", titolo: "iPhone 17 vs Galaxy S26: quale comprare?", canale: "Tech")
        v.descrizione = "Il duello dell'anno fra smartphone, prezzi e fotocamere."; v.secondi = 45; v.short = true
        w.video = v; w.piano = .fai(v, mio: false, nota: ""); w.rifaiScaletta(); w.canaleId = c.id; w.adesso = "Lo guardo nel browser qui sopra"
        prova("riaperta l'app la scheda ha di nuovo i tasti", LavoriYouTube.pulisci([w]).first?.adesso == nil && LavoriYouTube.pulisci([w]).first?.daGuardare == true); w.adesso = nil
        let id = L.apri(w); await L.esegui(id, store: store)
        prova("telefoni: un confronto, non un duello", L.lavoro(id)?.scaletta?.ossatura == .confronto && store.projects.first?.shots.contains { $0.duel != nil } == false && store.projects.first?.topic.contains("iPhone") == true, "\(L.lavoro(id)?.scaletta?.tipo ?? "") \(store.projects.first?.topic ?? "")")
    }
    store.update(c); store.projects = []; store.caricati = []; chat.messages.removeAll();

    // un duello da un link: si apre per l'utente, l'app dice che non ha visto le scene; poi si rifa' con campioni nostri
    b.mostrate = []
    await di("guarda questo https://youtu.be/duello00001 e fanne uno cosi'")
    prova("si apre e basta: non finge di averlo guardato", b.mostrate.count == 1 && l.visione == nil && l.daGuardare && l.stato == .proposto && ultimo.text.contains("Io non ho visto le scene") && ultimo.text.contains("dal rullino"), "\(b.mostrate) \(ultimo.text)")
    let r = l.righeScaletta.joined(separator: "\n")
    prova("la scheda dice cosa non ha visto e i limiti", r.contains("duello") && r.contains("Non ho visto le scene") && !r.contains("Ho visto") && r.contains("Non so fare") && r.contains("campioni originali"), r)
    prova("prima della conferma non si fa niente", store.projects.isEmpty)
    await di("si"); let duello = store.projects.first { $0.id == l.progetto }
    prova("duello con campioni nostri", l.stato == .fatto && duello?.fiction == true && duello?.shots.allSatisfy { $0.duel != nil } == true, "\(l.stato) \(ultimo.text)")
    let tutto = ScriptParser.fold(duello.map { $0.youtubeTitle + $0.topic + $0.description + $0.shots.map(\.narration).joined() } ?? "")
    prova("nessun nome del video di partenza", !tutto.contains("naruto") && !tutto.contains("boruto"), tutto)
    // e' finzione: Regia vuole l'anteprima e il tuo ok; la data si segna, ma l'ok resta un "si'" a parte
    prova("confronto finale, anteprima e una domanda sola", ultimo.text.contains("Confrontato con l'esempio") && ultimo.text.contains("Pronto da pubblicare") && ultimo.uscita == nil && Gestione.shared.domande.ultima(in: ultimo.conversazione ?? Conversazione.generale)?.cosa == .pubblica(duello!.id) && store.puliti.last == duello?.id, ultimo.text)
    prova("aspetta la risposta: nessuno lo carica da solo", chat.aspettaRisposta(duello!.id) && !store.caricaDaSolo(duello!))
    store.vera = { p in ("private", p.publishAt) }
    let n0 = store.caricati.count; await di("domani alle 18")
    prova("la data sotto l'anteprima si segna e si richiede l'ok", store.caricati.count == n0 && ultimo.text.contains("Uscirebbe") && store.projects.first { $0.id == duello?.id }?.publishAt.map { Calendar.current.component(.hour, from: $0) } == 18, ultimo.text)
    await di("si'"); for _ in 0..<400 where !ultimo.text.contains("youtu.be") { await ms(5) }
    let su = store.projects.first { $0.id == duello?.id }
    prova("programmato domani alle 18", su?.status == .uploaded && Calendar.current.component(.hour, from: su?.publishAt ?? Date()) == 18 && ultimo.text.hasPrefix("Programmato: esce domani alle 18:00"), "\(String(describing: su?.publishAt)) \(ultimo.text)")
    let prima = store.caricati.count; await di("domani alle 19"); prova("la stessa frase dopo non pubblica niente", store.caricati.count == prima)

    // da titolo e durata, e lo dice; una persona vera che parla si dice prima
    await di("fai un video cosi' ma su Marte https://youtu.be/vlog0000001")
    prova("proposta con Guardalo con me", l.daGuardare && l.piano?.tema == "Marte" && l.righeScaletta.contains { $0.contains("Guardalo con me") } && l.righeScaletta.contains { $0.contains("persona vera") && $0.contains("tasto +") }, "\(l.piano?.tema ?? "") \(l.righeScaletta)")
    b.mostrate = []; await di("guardalo con me"); prova("guardalo con me: apre la pagina e chiede file o racconto", b.mostrate.count == 1 && l.visione == nil && l.daGuardare && ultimo.text.contains("raccontamele"), ultimo.text)
    b.mostrate = []; L.tastoGuarda(l.id, store: store); prova("il tasto fa lo stesso", b.mostrate.count == 1 && l.stato == .proposto)
    store.busy = "Rendering"; b.mostrate = []; L.tastoGuarda(l.id, store: store); prova("durante un lavoro il browser resta chiuso, e lo dice", b.mostrate.isEmpty && ultimo.text.contains("Adesso sto lavorando")); store.busy = nil
    await di("prima si vede una duna rossa, poi un robot che scava, poi una tempesta di sabbia, infine il tramonto")
    prova("scene raccontate a parole", l.scaletta?.scene.first?.cosa == "si vede una duna rossa" && l.scaletta?.scene.last?.cosa == "il tramonto" && ultimo.text.contains("Lo faccio?"), "\(l.scaletta?.scene.map(\.cosa) ?? []) \(ultimo.text)")
    store.guide = []; await di("si")
    prova("la scaletta arriva a chi scrive", store.guide.last?.contains("SCALETTA DA SEGUIRE") == true && store.guide.last?.contains("tempesta di sabbia") == true && l.stato == .fatto, "\(store.guide.last ?? "") \(l.stato) \(ultimo.text)")
    let mio = store.projects.first { $0.id == l.progetto }!
    prova("ritmo e forma messi sul video", mio.shots.count >= 4 && ultimo.text.contains("Confrontato"), "\(mio.shots.count)")

    // le altre risposte
    await di("altro orario"); prova("altro orario: chiede", ultimo.uscita != nil && ultimo.text.hasPrefix("Dimmi quando"), ultimo.text)
    await di("oggi alle 0:01"); prova("ora passata: lo dice e richiede", ultimo.uscita != nil && ultimo.text.contains("passata"), ultimo.text)
    await di("lo tengo"); prova("lo tengo: niente caricato e l'autopilota non lo tocca", store.projects.first { $0.id == mio.id }?.status == .rendered && store.projects.first { $0.id == mio.id }?.tenuto == true && ultimo.text.contains("lo tengo"), ultimo.text)
    store.vera = { _ in ("private", nil) }; await di("pubblica"); for _ in 0..<400 where !ultimo.text.contains("youtu.be") { await ms(5) }   // comando veloce: risponde fuori dalla fila
    prova("YouTube lo tiene privato: lo dice", store.projects.first { $0.id == mio.id }?.status == .uploaded && store.projects.first { $0.id == mio.id }?.tenuto == nil && ultimo.text.contains("PRIVATO"), ultimo.text)

    // dal rullino, tipo mai visto, senza argomento: lo chiede
    let f = ChatMedia(video: true, secondi: 24, visione: filmato(8, 3), verticale: true)
    await di("fanne uno cosi'", [f])
    prova("file: scaletta dalle sue scene e domanda sull'argomento", l.visione?.utile == true && l.scaletta?.scene.count == 8 && L.temaManca(l.id) && ultimo.text.contains("Di cosa deve parlare"), "\(l.scaletta?.scene.count ?? 0) \(ultimo.text)")
    prova("nessuno stile imparato di nascosto", !store.channels.contains { $0.lessons.contains { $0.contains("Stile da imitare") } })
    await di("dei fari abbandonati"); prova("argomento preso", l.piano?.tema.lowercased() == "fari abbandonati" && ultimo.text.contains("Comincio?"), "\(l.piano?.tema ?? "")")
    store.quotaBlockedUntil = Date().addingTimeInterval(5 * 3600)
    await di("si"); prova("file: rifatto", l.stato == .fatto && ultimo.uscita != nil && ultimo.text.contains("quota"), "\(l.stato) \(ultimo.text)")
    let n = store.caricati.count; await di("pubblicalo adesso"); prova("quota finita: lo dice e fino a quando", store.caricati.count == n && ultimo.text.contains("quota gratuita") && ultimo.text.contains("Si azzera"), ultimo.text)
    store.quotaBlockedUntil = nil

    // quando: il video della domanda, l'ora detta dall'utente, mai un no preso per un si'
    func pronto(_ t: String, _ quando: Date?) -> VideoProject { var p = store.girato(VideoProject(channelId: c.id, topic: t)); p.youtubeTitle = t; p.factsChecked = true; p.kind = .short; p.publishAt = quando; store.update(p); return p }
    func aspetta(_ f: () -> Bool) async { for _ in 0..<400 where !f() { await ms(5) } }
    func ora(_ id: UUID) -> VideoProject { store.projects.first { $0.id == id }! }
    let auto = Date().addingTimeInterval(90_000); store.vera = { p in (p.publishAt == nil ? "public" : "private", p.publishAt) }
    var a = pronto("Domanda su questo", auto); chat.chiediUscita(a, store: store, prima: "Pronto.")
    prova("a domanda aperta nessuno lo carica da solo e l'ora automatica non vale", ora(a.id).tenuto == true && ora(a.id).publishAt == nil && chat.aspettaRisposta(a.id))
    var nuovo = pronto("Un altro piu' nuovo", nil); nuovo.createdAt = Date().addingTimeInterval(60); store.update(nuovo)
    var k = store.caricati.count
    for s in ["domani no", "stasera no grazie", "sabato no"] { await di(s); prova("\(s): niente caricato, richiede", store.caricati.count == k && ultimo.uscita?.video == a.id && ultimo.text.hasPrefix("Dimmi quando"), ultimo.text) }
    await di("pubblicalo"); await aspetta { ora(a.id).status == .uploaded && ultimo.text.contains("youtu.be") }
    prova("pubblicalo: proprio quello della domanda, adesso", store.caricati.last == a.id && store.caricati.count == k + 1 && ora(nuovo.id).status == .rendered && ultimo.text.hasPrefix("Pubblicato"), ultimo.text)
    prova("dopo non aspetta piu'", !chat.aspettaRisposta(a.id) && ora(a.id).tenuto == nil)
    store.projects.removeAll { $0.id == nuovo.id }
    for s in ["pubblica adesso", "pubblica"] {
        a = pronto("Ora \(s)", auto); chat.chiediUscita(a, store: store, prima: "Pronto."); if s == "pubblica" { await di("lo tengo") }
        await di(s); await aspetta { ultimo.text.contains("youtu.be") && ora(a.id).status == .uploaded }
        prova("\(s): esce adesso, non domani", ora(a.id).publishAt == nil && ultimo.text.hasPrefix("Pubblicato"), ultimo.text)
    }
    // la domanda e' arrivata dopo la frase: non era per lei. Un ordine rimasto fermo in coda si richiede
    a = pronto("Scritta prima", nil); chat.chiediUscita(a, store: store, prima: "Pronto."); k = store.caricati.count
    await ContestoChat.$conversazione.withValue(Conversazione.generale) { _ = await chat.rispostaUscita("si", vista: UUID(), store: store) }
    prova("un si' scritto prima della domanda non pubblica", store.caricati.count == k && ultimo.uscita?.video == a.id && ultimo.text.hasPrefix("Per non sbagliare"), ultimo.text)
    // Regia cambia idea fra la domanda e la risposta: niente scorciatoie
    var guidato = store.channel(c.id)!; guidato.decide = .insieme; store.update(guidato)
    chat.tastoUscita(.adesso, ultimo.id, store: store); await aspetta { ultimo.text.contains("Pronto da pubblicare") }
    prova("il tasto non scavalca \"decidiamo insieme\"", store.caricati.count == k && ora(a.id).status == .rendered && ultimo.text.contains("Pronto da pubblicare"), ultimo.text)
    await di("no"); guidato.decide = .lui; store.update(guidato)
    prova("un no resta un no anche per l'autopilota", ora(a.id).tenuto == true && ora(a.id).approvato == nil && !store.caricaDaSolo(ora(a.id)), ultimo.text)
    store.projects.removeAll { $0.id == a.id }
    // quota finita
    store.quotaBlockedUntil = Date().addingTimeInterval(20 * 3600); k = store.caricati.count
    a = pronto("Con la quota", nil); chat.chiediUscita(a, store: store, prima: "Pronto.")
    prova("con la quota finita consiglia dopo l'azzeramento", (ultimo.uscita?.quando ?? Date()) > store.quotaBlockedUntil!, ultimo.text)
    await di("tra 2 ore"); prova("prima dell'azzeramento non si puo': lo dice e richiede", ora(a.id).publishAt == nil && ultimo.uscita?.video == a.id && (ultimo.uscita?.quando ?? Date()) > store.quotaBlockedUntil! && ultimo.text.contains("non si puo'"), ultimo.text)
    await di("tra 3 giorni alle 18"); prova("dopo l'azzeramento: segnata, senza dire che carica adesso", ora(a.id).publishAt != nil && ora(a.id).tenuto == nil && store.caricati.count == k && ultimo.text.contains("uscita segnata") && !chat.messages.suffix(2).contains { $0.text.contains("lo carico adesso") }, ultimo.text)
    a = pronto("Tenuto", nil); chat.chiediUscita(a, store: store, prima: "Pronto."); await di("lo tengo"); await di("pubblica"); await aspetta { ultimo.text.contains("quota gratuita") }
    prova("tenuto, poi pubblica con la quota finita: l'autopilota adesso puo'", ora(a.id).tenuto == nil && ultimo.text.contains("autopilota"), ultimo.text)
    store.quotaBlockedUntil = nil; store.projects.removeAll { $0.status == .rendered }
    a = pronto("Data vecchia", Date().addingTimeInterval(-3600)); k = store.caricati.count; await di("pubblica"); await aspetta { ultimo.uscita?.video == a.id }
    prova("una data passata non si manda: richiede", store.caricati.count == k && ora(a.id).publishAt == nil && ultimo.uscita?.video == a.id && ultimo.text.contains("passata"), ultimo.text)
    await di("lo tengo")
    a.fonti = [.init(titolo: "x", sito: "Wikipedia", url: "https://it.wikipedia.org/wiki/X"), .init(titolo: "x", sito: "Wikidata", url: "https://www.wikidata.org/wiki/Q1")]; let soloWiki = a.soloWikipedia
    a.fonti?.append(.init(titolo: "x", sito: "nasa.gov", url: "https://www.nasa.gov/x")); prova("solo Wikipedia anche con Wikidata", soloWiki && !a.soloWikipedia)
    store.projects.removeAll { $0.status == .rendered }

    // piu' link, tipo sconosciuto chiesto al modello
    await MLXEngine.shared.imposta(risposta: #"{"forma": "racconto", "nome": "mini documentario"}"#)
    await di("fai un video come questi https://youtu.be/altrui00001 https://youtu.be/short000001")
    prova("piu' link: il primo da' la sequenza, l'altro si dice", l.video?.id == "altrui00001" && l.altri?.count == 1 && l.righe.contains { $0.contains("sequenza del primo") }, "\(l.righe)"); await di("no")
    // dopo 30 giorni quello che viene da YouTube si butta, misure comprese
    var vecchio = l; vecchio.creato = Date().addingTimeInterval(-30 * 86_400); vecchio.visione = filmato(4, 2); vecchio.rifaiScaletta()
    let p = LavoriYouTube.pulisci([vecchio]).first; prova("30 giorni: via dati, misure e scaletta", p?.video == nil && p?.visione == nil && p?.scaletta == nil && p?.altri == nil)
    store.ritocca = nil
}
