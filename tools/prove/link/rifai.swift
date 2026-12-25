import Foundation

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
    var c = Channel(title: "Mio"); c.youtubeChannelId = "UCmio"; c.privacy = .public; store.update(c)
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

    // un duello: guardato, scaletta detta prima con i limiti, poi rifatto con campioni nostri
    b.vista = (filmato(10, 2.5), nil); b.guardati = []
    await di("guarda questo https://youtu.be/duello00001 e fanne uno cosi'")
    prova("si guarda subito", b.guardati == ["duello00001"] && l.visione?.utile == true && l.stato == .proposto && ultimo.text.hasPrefix("Guardato."), "\(b.guardati) \(ultimo.text)")
    let r = l.righeScaletta.joined(separator: "\n")
    prova("la scheda dice scene, visto, non visto e limiti", r.contains("duello") && r.contains("Ho visto") && r.contains("voce, musica") && r.contains("Non so fare") && r.contains("campioni originali"), r)
    prova("prima della conferma non si fa niente", store.projects.isEmpty)
    await di("si"); let duello = store.projects.first { $0.id == l.progetto }
    prova("duello con campioni nostri", l.stato == .fatto && duello?.shots.allSatisfy { $0.duel != nil } == true && AppStore.storie.count == 1 && AppStore.storie[0].a == nil, "\(l.stato) \(AppStore.storie) \(ultimo.text)")
    let tutto = ScriptParser.fold((duello.map { $0.youtubeTitle + $0.topic + $0.description + $0.shots.map(\.narration).joined() } ?? "") + AppStore.storie.map(\.argomento).joined())
    prova("nessun nome del video di partenza", !tutto.contains("naruto") && !tutto.contains("boruto"), tutto)
    prova("confronto finale e domanda sola", ultimo.text.contains("Confrontato con l'esempio") && ultimo.uscita?.video == duello?.id && ultimo.text.contains("Quando lo pubblico?") && store.puliti.last == duello?.id, ultimo.text)

    // la risposta: data vera mandata a YouTube, esito letto da YouTube
    store.vera = { p in ("private", p.publishAt) }
    await di("domani alle 18")
    let su = store.projects.first { $0.id == duello?.id }
    prova("programmato domani alle 18", su?.status == .uploaded && Calendar.current.component(.hour, from: su?.publishAt ?? Date()) == 18 && ultimo.text.hasPrefix("Programmato: esce domani alle 18:00"), "\(String(describing: su?.publishAt)) \(ultimo.text)")
    prova("i tasti spariscono dopo la scelta", !chat.messages.contains { $0.uscita?.video == duello?.id })
    let prima = store.caricati.count; await di("domani alle 19"); prova("la stessa frase dopo non pubblica niente", store.caricati.count == prima)

    // senza guardare: da titolo e durata, e lo dice; una persona vera che parla si dice prima
    b.vista = (Occhiata().esito(durata: nil), "Il proprietario non lo fa vedere fuori da YouTube.")
    await di("fai un video cosi' ma su Marte https://youtu.be/vlog0000001")
    prova("proposta con Guardalo con me", l.daGuardare && l.piano?.tema == "Marte" && l.righeScaletta.contains { $0.contains("Guardalo con me") } && l.righeScaletta.contains { $0.contains("persona vera") && $0.contains("tasto +") }, "\(l.piano?.tema ?? "") \(l.righeScaletta)")
    await di("guardalo con me"); prova("non riuscito: lo dice, non inventa", l.visione?.utile == false && ultimo.text.contains("Non sono riuscita a guardarlo: Il proprietario") && l.righeScaletta.contains { $0.contains("Non ho visto") }, "\(ultimo.text) \(l.righeScaletta)")
    b.vista = (filmato(6, 2, nero: true), nil); await di("guardalo con me")
    prova("riquadro nero riconosciuto", l.visione?.esito == .nero && ultimo.text.contains("riquadro nero") && ultimo.text.contains("dal rullino"), ultimo.text)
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

    // piu' link, tipo sconosciuto chiesto al modello
    await MLXEngine.shared.imposta(risposta: #"{"forma": "racconto", "nome": "mini documentario"}"#)
    await di("fai un video come questi https://youtu.be/altrui00001 https://youtu.be/short000001")
    prova("piu' link: il primo da' la sequenza, l'altro si dice", l.video?.id == "altrui00001" && l.altri?.count == 1 && l.righe.contains { $0.contains("sequenza del primo") }, "\(l.righe)"); await di("no")
    // dopo 30 giorni quello che viene da YouTube si butta, misure comprese
    var vecchio = l; vecchio.creato = Date().addingTimeInterval(-30 * 86_400); vecchio.visione = filmato(4, 2); vecchio.rifaiScaletta()
    let p = LavoriYouTube.pulisci([vecchio]).first; prova("30 giorni: via dati, misure e scaletta", p?.video == nil && p?.visione == nil && p?.scaletta == nil && p?.altri == nil)
    store.ritocca = nil
}
