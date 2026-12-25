import Foundation
var male = 0, fatte = 0
func prova(_ n: String, _ ok: Bool, _ extra: @autoclosure () -> String = "") { fatte += 1; if !ok { male += 1; print("NO  ", n, extra()) } }
let V = "https://youtu.be/dQw4w9WgXcQ"
enum K: String { case rifai, canale, copertine, lingue, audio, no }
func tipo(_ x: ComandoYouTube?) -> K { switch x { case .rifai?: .rifai; case .canaleNuovo?: .canale; case .copertine?: .copertine; case .lingue?: .lingue; case .audio?: .audio; case nil: .no } }

func proveFrasi() {
    let frasi: [(K, [String])] = [
        (.rifai, ["fammi un video come questo \(V)", "rifai questo video \(V)", "ricrea \(V)", "Ricreami questo video qui \(V) ma piu' corto", "voglio un video simile a questo \(V)", "fanne uno cosi \(V)", "\(V)",
                  "copia questo video \(V)", "fai un video uguale a questo \(V)", "prendi spunto da questo https://www.youtube.com/shorts/abcdefghijk e fai uno short", "me lo rifai? \(V)", "fai uno short su questo \(V)",
                  "fammi un video tipo quello", "rifallo", "ricrealo", "ricrea il video che ti ho mandato", "fammi un video come questo", "mi rifai questo video per favore \(V)", "fami un vido come questo \(V)",
                  "ispirandoti a questo \(V) facciamo un video", "puoi farmi un video come questo https://www.tiktok.com/@a/video/123", "fammi una versione nostra di questo \(V)"]),
        (.canale, ["creiamo un canale nuovo su la storia di roma", "voglio aprire un canale di cucina", "apriamo un nuovo canale sui misteri", "crea un canale", "fammi un canale nuovo", "vorrei creare un altro canale che parla di calcio",
                   "voglio fare un secondo canale su youtube", "creiamo un canle nuovo sui gatti", "facciamo un nuovo canale youtube sulla finanza", "apri un canale di ricette veloci, si chiama Cucina Lampo, solo short simpatici", "mi serve un canale nuovo per i bambini",
                   "ok allora creiamo un canale nuovo", "dai apriamo un altro canale", "voglio un canale nuovo sugli animali"]),
        (.copertine, ["carica le copertine", "carica le copertine a tutti", "metti le copertine agli ultimi 3", "metti la copertina all'ultimo video", "carica le miniature su tutti i video", "aggiorna le copertine degli ultimi tre video",
                      "carica le copertne", "metimi le copertine", "cambia la miniatura del video sui gatti", "mettimi le copertine su youtube", "carica le thumbnail agli ultimi cinque", "caricami la copertina sull ultimo", "metti la copertina a questo \(V)", "sistema le copertine a tutti i video del canale"]),
        (.lingue, ["metti le altre lingue", "aggiungi le lingue a tutti", "carica i sottotitoli", "metti i sottotitoli in inglese agli ultimi 3", "traduci i titoli in inglese e spagnolo", "traduci tutti i video in francese", "metti le traduzioni",
                   "aggiungi i sotottitoli all'ultimo video", "metti titolo e descrizione in tedesco", "carica le lingue agli ultimi due", "traduci l'ultimo video in inglese", "mettici le altre lingue a tutti i video", "traduci le descrizioni"]),
        (.audio, ["carica gli audio", "carica gli audio delle altre lingue", "metti l'audio in inglese all'ultimo video", "carica le tracce audio a tutti", "doppia l'ultimo video in spagnolo", "metti il doppiaggio agli ultimi 3", "prepara gli audio in altre lingue",
                  "carica gli audio di altre lingue", "aggiungi audio inglese e francese a tutti", "carica i doppiaggi"]),
        (.no, ["fai un video su come caricare le copertine", "come si caricano le copertine?", "non caricare le copertine", "fai uno short su questo argomento: le lingue morte", "crea la copertina del canale", "cambia la copertina del canale",
               "fai un video sulle coperte", "traduci questa frase in inglese", "come si apre un canale youtube?", "fai un video su come aprire un canale youtube", "crea il canale AI", "ho creato un canale nuovo", "alza l'audio del video", "metti l'audio piu' alto",
               "metti la musica", "carica il video", "pubblica l'ultimo", "di cosa parla questo video? \(V)", "riassumi \(V)", "fai un video su https://www.ansa.it/articolo", "guarda i sottotitoli", "le lingue piu' difficili del mondo", "fai un video sulla lingua inglese",
               "non rifare questo video \(V)", "quante copertine hai fatto?", "hai caricato gli audio?", "collega il canale", "apri il canale", "fai il calendario del canale", "metti un video sui canali di Venezia", "i titoli sono troppo lunghi", "stato", "ciao come va",
               "che lingue parla la gente in svizzera", "fammi un video sul canale di Suez", "vorrei un video per il canale nuovo", "crea un canale telegram", "fai un video sul doppiaggio dei film", "perche' i sottotitoli non si vedono?", "carica un vocale", "voglio imparare le lingue",
               "fammi un video come si deve sui delfini", "fai una storia su un canale segreto", "non mettere i sottotitoli"]),
    ]
    for (k, l) in frasi { for f in l { let r = ComandoYouTube.leggi(f); prova("[\(k)] \(f)", tipo(r) == k, "-> \(String(describing: r))") } }
    print("frasi provate: \(frasi.map(\.1.count).reduce(0, +)) (\(frasi.last!.1.count) da non scambiare)")

    func q(_ s: String) -> Quali? { switch ComandoYouTube.leggi(s) { case .copertine(let x)?: x; case .lingue(let x, _, _)?: x; case .audio(let x, _)?: x; default: nil } }
    for (s, v) in [("carica le copertine a tutti", Quali.tutti), ("metti le copertine agli ultimi 3", .ultimi(3)), ("aggiorna le copertine degli ultimi tre video", .ultimi(3)), ("metti la copertina all'ultimo video", .ultimi(1)), ("carica le copertine", .daFare),
                   ("metti la copertina al video \"I gatti di Roma\"", .titolo("I gatti di Roma")), ("cambia la miniatura del video sui gatti", .titolo("gatti")), ("metti la copertina a questo \(V)", .id("dQw4w9WgXcQ")), ("carica gli audio ai 5 ultimi video", .ultimi(5))] {
        prova("quali: \(s)", q(s) == v, "\(String(describing: q(s)))")
    }
    prova("lingue e cosa", ComandoYouTube.leggi("traduci i titoli in inglese e spagnolo") == .lingue(.daFare, [.testi], lingue: ["en", "es"]) && ComandoYouTube.leggi("metti i sottotitoli in inglese agli ultimi 3") == .lingue(.ultimi(3), [.sottotitoli], lingue: ["en"])
        && ComandoYouTube.leggi("metti le altre lingue") == .lingue(.daFare, [.testi, .sottotitoli], lingue: []))
    for (s, tema, nome) in [("creiamo un canale nuovo su la storia di roma", "la storia di roma", nil), ("apri un canale di ricette veloci, si chiama Cucina Lampo, solo short", "ricette veloci", "Cucina Lampo"), ("vorrei creare un altro canale che parla di calcio", "calcio", nil), ("crea un canale", nil, nil), ("creiamo un canale nuovo sui dinosauri", "dinosauri", nil), ("fammi un canale dinosauri", nil, nil),
                            ("apriamo un nuovo canale sull'astronomia", "astronomia", nil)] as [(String, String?, String?)] {
        prova("tema: \(s)", ComandoYouTube.leggi(s) == .canaleNuovo(tema: tema, nome: nome), "\(String(describing: ComandoYouTube.leggi(s)))")
    }
    for (s, r) in [("si", ComandoYouTube.Risposta.si), ("Sì!", .si), ("ok va bene", .si), ("si procedi", .si), ("vai", .si), ("no", .no), ("no grazie", .no), ("annulla", .no), ("fatto", .fatto), ("ho fatto", .fatto), ("li ho caricati", .fatto), ("ok fatto", .fatto), ("riprendi il canale", .riprendi)] {
        prova("risposta: \(s)", ComandoYouTube.risposta(s) == r)
    }
    for s in ["si ma cambia il titolo", "hai fatto il video?", "fai un video", "no, fai quello sui gatti", "ho fatto tardi", "vai su wikipedia"] { prova("non e' una risposta: \(s)", ComandoYouTube.risposta(s) == nil) }

    for (s, v) in [("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123", LinkVideo.video("dQw4w9WgXcQ", short: false)), ("https://youtu.be/dQw4w9WgXcQ?si=abc", .video("dQw4w9WgXcQ", short: false)), ("https://m.youtube.com/shorts/dQw4w9WgXcQ", .video("dQw4w9WgXcQ", short: true)),
                   ("https://www.youtube.com/live/dQw4w9WgXcQ", .video("dQw4w9WgXcQ", short: false)), ("https://www.youtube.com/playlist?list=PLx", .playlist), ("https://www.youtube.com/@veritasium", .canale), ("https://www.youtube.com/", .altroYouTube), ("https://youtu.be/corto", .altroYouTube),
                   ("https://vm.tiktok.com/x", .social("TikTok")), ("https://www.ansa.it/x", .sito), ("https://youtube.com.truffa.it/watch?v=dQw4w9WgXcQ", .sito), ("https://finto-youtube.com/watch?v=dQw4w9WgXcQ", .sito)] {
        prova("link: \(s)", LinkVideo.leggi(URL(string: s)!) == v)
    }
}
