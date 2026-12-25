import Foundation

func provaUscita() {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Rome")!
    func d(_ a: Int, _ m: Int, _ g: Int, _ h: Int, _ mi: Int = 0, _ c: Calendar? = nil) -> Date { (c ?? cal).date(from: DateComponents(year: a, month: m, day: g, hour: h, minute: mi))! }
    let ora = d(2026, 12, 25, 15)   // venerdi'
    let canale = Channel(title: "Prova")
    var p = VideoProject(channelId: canale.id, topic: "x"); p.kind = .short; p.status = .rendered
    let x = SceltaUscita.proponi(p, canale: canale, tutti: [p], adesso: ora, calendario: cal)
    prova(x.quando > ora && x.perche.contains("orario di partenza"), "senza dati lo dice: \(x.perche)")
    // con i dati del canale il perche' cita numeri veri
    var altri: [VideoProject] = []
    for i in 0..<12 { var y = VideoProject(channelId: canale.id, topic: "y\(i)"); y.kind = .short; y.status = .uploaded; y.views = i % 2 == 0 ? 9000 : 100; y.publishAt = d(2026, 11, 1 + i, i % 2 == 0 ? 17 : 12); altri.append(y) }
    let z = SceltaUscita.proponi(p, canale: canale, tutti: altri + [p], adesso: ora, calendario: cal)
    prova(cal.component(.hour, from: z.quando) == 17 && z.perche.contains("9000") && z.perche.contains("6 video"), "perche' dai dati: \(z.perche)")
    // altri canali alla stessa ora: 40 minuti di distanza (la regola di ScheduleStudy)
    var o = VideoProject(channelId: UUID(), topic: "o"); o.status = .uploaded; o.publishAt = z.quando
    prova(abs(SceltaUscita.proponi(p, canale: canale, tutti: altri + [p, o], adesso: ora, calendario: cal).quando.timeIntervalSince(z.quando)) >= 2400, "ora gia' occupata")

    let ore = [19, 12, 20, 18]
    func l(_ s: String, _ adesso: Date? = nil, _ c: Calendar? = nil) -> SceltaUscita.Risposta? { SceltaUscita.leggi(s, proposta: x, ore: ore, adesso: adesso ?? ora, calendario: c ?? cal) }
    func quando(_ s: String, _ adesso: Date? = nil, _ c: Calendar? = nil) -> Date? { if case .programma(let q, _)? = l(s, adesso, c) { return q }; return nil }
    let frasi: [(String, Date)] = [
        ("domani alle 18", d(2026, 12, 26, 18)), ("Domani alle 18:30!", d(2026, 12, 26, 18, 30)), ("venerdì sera", d(2027, 1, 1, 19)), ("venerdi' sera", d(2027, 1, 1, 19)), ("lunedì mattina alle 9", d(2026, 12, 28, 9)),
        ("stasera", d(2026, 12, 25, 19)), ("oggi alle 21", d(2026, 12, 25, 21)), ("dopodomani", d(2026, 12, 27, 19)), ("il 3 gennaio alle 18", d(2027, 1, 3, 18)), ("3/1 alle 20", d(2027, 1, 3, 20)), ("alle 18 e 30", d(2026, 12, 25, 18, 30)),
        ("alle 8 di sera", d(2026, 12, 25, 20)), ("domani alle 6", d(2026, 12, 26, 18)), ("domattina alle 7", d(2026, 12, 26, 7)), ("domani mattina", d(2026, 12, 26, 9)), ("tra 2 ore", d(2026, 12, 25, 17)), ("fra tre giorni alle 12", d(2026, 12, 28, 12)), ("tra una settimana", d(2027, 1, 1, 19)),
        ("no meglio domani alle 13", d(2026, 12, 26, 13)), ("programmalo per sabato alle 11:15", d(2026, 12, 26, 11, 15)), ("domenica a pranzo", d(2026, 12, 27, 12)), ("alle 14", d(2026, 12, 26, 14)), ("domani a mezzogiorno", d(2026, 12, 26, 12)), ("il 31 dicembre 2026 alle 17", d(2026, 12, 31, 17)), ("domani alle 19 e mezza", d(2026, 12, 26, 19, 30)),
    ]
    for (s, v) in frasi { prova(quando(s) == v, "\"\(s)\": \(String(describing: l(s)))") }
    for s in ["adesso", "subito", "pubblicalo", "ok pubblicalo ora", "Pubblica adesso", "carica"] { prova(l(s) == .adesso, "\(s): \(String(describing: l(s)))") }
    for s in ["si", "ok va bene", "programmalo", "quando dici tu", "va bene cosi'"] { prova(l(s) == .consigliato, "\(s): \(String(describing: l(s)))") }
    for s in ["lo tengo", "no", "non pubblicarlo", "tienilo li", "non ora", "ci penso", "non lo pubblicare domani"] { prova(l(s) == .tieni, "\(s): \(String(describing: l(s)))") }
    prova(l("altro orario") == .altro && l("un altro giorno") == .altro, "altro orario")
    for s in ["domani fai un video sui gatti", "fammi uno short sulla luna", "che ore sono", "cambia il titolo", "bello", "il 3 gennaio e' il mio compleanno", "perche' alle 18", "aggiungi una scena alle 18", "https://youtu.be/b4WIIO9cBXI domani", "la musica ora e' troppo alta", "metti la copertina all'ultimo video"] { prova(l(s) == nil, "non e' una risposta: \(s) -> \(String(describing: l(s)))") }
    // un no non diventa mai un si'
    for s in ["domani no", "oggi no", "no domani no", "stasera no grazie", "sabato no", "domani alle 18 no", "no, sabato no", "non domani", "domani mattina no", "domani no, sabato", "alle 18 no grazie"] { prova(l(s) == .altro, "un no: \(s): \(String(describing: l(s)))") }
    for s in ["adesso no", "ora no", "no ora no", "subito no", "per ora no", "ok no"] { prova(l(s) == .tieni, "un no: \(s): \(String(describing: l(s)))") }
    prova(quando("no, domani alle 13") == d(2026, 12, 26, 13) && quando("no sabato sera") == d(2026, 12, 26, 19), "no davanti a una data nuova")
    // notte: dopo il giorno detto, e lo dice
    let notte: [(String, Date)] = [("sabato a mezzanotte", d(2026, 12, 27, 0)), ("domani a mezzanotte", d(2026, 12, 27, 0)), ("stasera a mezzanotte", d(2026, 12, 26, 0)), ("a mezzanotte e mezza", d(2026, 12, 26, 0, 30)), ("stanotte alle 2", d(2026, 12, 26, 2)), ("domani sera alle 12", d(2026, 12, 27, 0)), ("domani notte alle 1", d(2026, 12, 27, 1)), ("domani sera alle 1", d(2026, 12, 27, 1)), ("il 31 dicembre a mezzanotte", d(2027, 1, 1, 0)), ("stanotte alle 11", d(2026, 12, 25, 23))]
    for (s, v) in notte { prova(quando(s) == v, "\(s): \(String(describing: l(s)))") }
    if case .programma(_, let n)? = l("sabato a mezzanotte") { prova(n == "intendo la notte fra sabato e domenica 27 dicembre", n ?? "") }
    prova(quando("stanotte alle 3", d(2026, 12, 26, 1)) == d(2026, 12, 26, 3), "gia' di notte")
    if case .no(let t)? = l("a mezzanotte", d(2026, 12, 25, 23, 50)) { prova(t.contains("troppo vicino"), t) } else { prova(false, "mezzanotte fra 10 minuti") }
    let parole: [(String, Date)] = [("domani alle 18,30", d(2026, 12, 26, 18, 30)), ("tra un'ora", d(2026, 12, 25, 16)), ("fra un\u{2019}ora", d(2026, 12, 25, 16)), ("tra un'ora e mezza", d(2026, 12, 25, 16, 30)), ("tra 2 ore e mezza", d(2026, 12, 25, 17, 30)), ("tra 1 ora e 20 minuti", d(2026, 12, 25, 16, 20)), ("tra trenta minuti", d(2026, 12, 25, 15, 30)), ("tra mezz'ora", d(2026, 12, 25, 15, 30)), ("tra dieci giorni alle otto", d(2027, 1, 4, 8)),
        ("domani alle sei", d(2026, 12, 26, 18)), ("venerdi alle otto", d(2027, 1, 1, 8)), ("domani alle venti e trenta", d(2026, 12, 26, 20, 30)), ("domani alle otto e tre quarti", d(2026, 12, 26, 8, 45)), ("domani alle ventitre", d(2026, 12, 26, 23)), ("domani mezzogiorno e mezza", d(2026, 12, 26, 12, 30))]
    for (s, v) in parole { prova(quando(s) == v, "\(s): \(String(describing: l(s)))") }
    for s in ["oggi alle 14", "tra 5 minuti", "il 31 febbraio", "il 45 gennaio alle 3"] { if case .no? = l(s) {} else { prova(false, "\(s): \(String(describing: l(s)))") } ; controlli += 1 }
    prova({ if case .programma(_, let n)? = l("domani alle 6") { return n?.contains("18") == true }; return false }(), "l'ora ambigua si dice")

    // ora legale: la notte del 28 marzo 2027 in Italia le 2:30 non ci sono; e le 18 restano le 18
    let marzo = d(2027, 3, 27, 15)
    if case .programma(let q, let n)? = l("domani alle 2:30", marzo) { prova(cal.component(.day, from: q) == 28 && cal.component(.hour, from: q) == 3 && n?.contains("cambia l'ora") == true, "ora che non c'e': \(q) \(n ?? "")") } else { prova(false, "ora legale") }
    prova(quando("domani alle 18", marzo) == d(2027, 3, 28, 18) && d(2027, 3, 28, 18).timeIntervalSince(d(2027, 3, 27, 18)) == 23 * 3600, "le 18 dopo il cambio")
    // fusi: la stessa frase, in ogni posto, vuol dire l'ora di li'; a YouTube va in UTC
    for (z, utc) in [("Europe/Rome", "2026-12-26T17:00:00Z"), ("America/New_York", "2026-12-26T23:00:00Z"), ("Asia/Tokyo", "2026-12-26T09:00:00Z"), ("Asia/Kolkata", "2026-12-26T12:30:00Z")] {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: z)!
        prova(quando("domani alle 18", d(2026, 12, 25, 10, 0, c), c).map { ISO8601DateFormatter().string(from: $0) } == utc, "fuso \(z)")
    }
    prova(SceltaUscita.detta(d(2026, 12, 26, 18, 10), adesso: ora, calendario: cal) == "domani alle 18:10" && SceltaUscita.detta(d(2027, 1, 1, 9), adesso: ora, calendario: cal) == "venerdi' 1 gennaio 2027 alle 09:00", SceltaUscita.detta(d(2027, 1, 1, 9), adesso: ora, calendario: cal))
    // cosa ha fatto davvero YouTube
    func e(_ v: String?, _ esce: Date?, _ ch: Date?) -> String { SceltaUscita.esito(link: "L", visibilita: v, esce: esce, chiesto: ch, adesso: ora, calendario: cal) }
    prova(e("public", nil, nil).hasPrefix("Pubblicato") && e("private", nil, nil).contains("PRIVATO") && e(nil, nil, nil).contains("Non sono riuscita") && e("private", d(2026, 12, 26, 18), d(2026, 12, 26, 18)).contains("domani alle 18:00") && e("private", nil, ora).contains("non ha tenuto la data"), "esito vero")
}

func provaPulizia() {
    let fm = FileManager.default, base = fm.temporaryDirectory.appendingPathComponent("pulizia-\(UUID().uuidString)"), videos = base.appendingPathComponent("Documents/Videos"), lavoro = base.appendingPathComponent("Caches/LavoroVideo")
    defer { try? fm.removeItem(at: base) }
    try! fm.createDirectory(at: videos, withIntermediateDirectories: true)
    let a = UUID(), b = UUID(), x = PuliziaVideo(videos: videos, lavoro: lavoro)
    let jpg = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 7, count: 5000), mp4 = Data([0, 0, 0, 24]) + Data("ftypisom".utf8) + Data(repeating: 1, count: 20_000)
    func scrivi(_ u: URL, _ d: Data = Data(repeating: 1, count: 1000)) { try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! d.write(to: u) }
    func ce(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }
    // cosa si puo' mettere
    prova(x.metti(jpg, nome: "luna.jpg", licenza: "CC BY 4.0", video: a) == nil && x.metti(mp4, nome: "onde.mp4", licenza: "CC0", video: a) == nil, "file buoni")
    prova(x.metti(jpg, nome: "luna.jpg", licenza: nil, video: a) != nil && x.metti(jpg, nome: "luna.jpg", licenza: " ", video: a) != nil, "senza licenza")
    prova(x.metti(Data("<html>".utf8), nome: "luna.jpg", licenza: "CC0", video: a) != nil && x.metti(jpg, nome: "luna.exe", licenza: "CC0", video: a) != nil && x.metti(jpg, nome: "../../luna.jpg", licenza: "CC0", video: a) != nil && x.metti(jpg, nome: "luna.mp4", licenza: "CC0", video: a) != nil, "tipo o percorso sbagliato")
    prova(x.metti(jpg + Data(count: Int(PuliziaVideo.tettoFile)), nome: "grande.jpg", licenza: "CC0", video: a) == "troppo pesante", "tetto di peso")
    prova(x.metti(jpg, nome: "altro.jpg", licenza: "CC0", video: b) == nil, "altro video")
    let film = videos.appendingPathComponent("\(a).mp4"), cop = videos.appendingPathComponent("\(a).jpg")
    scrivi(film, mp4); scrivi(cop, jpg)
    for f in ["\(a).caf", "\(a).m4a", "\(a).video.mp4", "\(b).caf", "\(b).mp4"] { scrivi(videos.appendingPathComponent(f)) }
    let doc = base.appendingPathComponent("Documents/copione.txt"), foto = base.appendingPathComponent("Caches/ImmaginiVere/uno.jpg"), usata = base.appendingPathComponent("Caches/ImmaginiVere/due.jpg")
    scrivi(doc); scrivi(foto); scrivi(usata)
    let buono = PuliziaVideo.Stato(finito: true, file: film, leggibile: true)
    // quando NON si pulisce
    func no(_ f: (inout PuliziaVideo.Stato) -> Void) -> Bool { var s = buono; f(&s); let e = x.pulisci(a, s, altri: [foto]); return e.perche != nil && e.byte == 0 && ce(x.cartella(a).appendingPathComponent("luna.jpg")) && ce(videos.appendingPathComponent("\(a).caf")) && ce(foto) }
    prova(no { $0.finito = false } && no { $0.leggibile = false } && no { $0.file = nil } && no { $0.inCorrezione = true } && no { $0.inCaricamento = true } && no { $0.alMac = true }, "pulisce quando non deve")
    // pulizia vera: solo i suoi, mai il video, mai fuori da Caches, mai la foto che serve ancora
    let e = x.pulisci(a, buono, tieni: ["due.jpg"], altri: [foto, usata, doc, base.appendingPathComponent("Caches/../Documents/copione.txt")])
    prova(e.perche == nil && e.file == 6 && e.byte == Int64(jpg.count + mp4.count + 4000) && e.rimasti == 0, "conto: \(e)")
    prova(!ce(x.cartella(a)) && !ce(videos.appendingPathComponent("\(a).caf")) && !ce(foto), "resta roba di lavoro")
    prova(ce(film) && ce(cop) && ce(doc) && ce(usata) && ce(videos.appendingPathComponent("\(b).caf")) && ce(x.cartella(b).appendingPathComponent("altro.jpg")), "tolto qualcosa che serviva")
    prova(x.pulisci(a, buono) == .init(), "seconda volta: niente")
    prova(PuliziaVideo.dillo(e)?.contains("KB") == true && PuliziaVideo.dillo(.init()) == nil, "messaggio")
    // si toglie lo scarto ma non quello che le scene usano: il video si puo' ancora correggere e rigirare
    let k = UUID(); scrivi(videos.appendingPathComponent("\(k).mp4"), mp4)
    prova(x.metti(jpg, nome: "usata.jpg", licenza: "CC0", video: k) == nil && x.metti(jpg, nome: "scarto.jpg", licenza: "CC0", video: k) == nil, "due foto")
    let sk = PuliziaVideo.Stato(finito: true, file: videos.appendingPathComponent("\(k).mp4"), leggibile: true)
    prova(x.pulisci(k, sk, tieni: ["usata.jpg"]).file == 1 && x.nomi(k) == ["usata.jpg"], "tiene quella usata: \(x.nomi(k))")
    prova(x.metti(jpg, nome: "nuova.jpg", licenza: "CC0", video: k) == nil && x.pulisci(k, sk, tieni: ["usata.jpg", "nuova.jpg"]).file == 0 && x.nomi(k).count == 2, "corretto e rigirato: ci sono tutte e due")
    prova(x.pulisci(k, sk).file == 2 && !ce(x.cartella(k)), "su YouTube: via tutto")
    // interrotta a meta': un cestino pieno resta sul disco, al prossimo avvio si finisce e si conta
    scrivi(lavoro.appendingPathComponent("\(a).via/0-luna.jpg"), jpg)
    scrivi(x.cartella(a).appendingPathComponent("nuova.jpg"), jpg)   // e intanto una correzione ha riscaricato
    let r = x.finisci(video: [a, b], elencoLetto: true)
    prova(r.byte == Int64(jpg.count) && !ce(lavoro.appendingPathComponent("\(a).via")) && ce(x.cartella(a).appendingPathComponent("nuova.jpg")), "ripresa: \(r)")
    // video cancellati: la cartella se ne va solo se l'elenco dei video si e' letto davvero
    prova(x.finisci(video: [], elencoLetto: false).byte == 0 && ce(x.cartella(b)), "elenco non letto: non si tocca")
    prova(x.finisci(video: [a], elencoLetto: true).file == 1 && !ce(x.cartella(b)) && ce(x.cartella(a)), "video che non c'e' piu'")
    scrivi(lavoro.appendingPathComponent("appunti.txt")); _ = x.finisci(video: [], elencoLetto: true)
    prova(ce(lavoro.appendingPathComponent("appunti.txt")), "file sconosciuto")
    // interruzioni in ogni punto: si uccide un processo vero mentre pulisce (vedi prova.sh)
}

/// Un processo vero che pulisce e viene ucciso (prova.sh): "pulisci" lavora, "riprendi" fa quello che fa l'app riaperta e controlla.
func interruzione(_ cosa: String, _ base: URL) -> Never {
    let fm = FileManager.default, id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    let x = PuliziaVideo(videos: base.appendingPathComponent("Videos"), lavoro: base.appendingPathComponent("Caches/LavoroVideo")), film = x.videos.appendingPathComponent("\(id).mp4")
    if cosa == "pulisci" {
        try! fm.createDirectory(at: x.videos, withIntermediateDirectories: true); try! fm.createDirectory(at: x.cartella(id), withIntermediateDirectories: true)
        try! Data("video".utf8).write(to: film)
        for i in 0..<3000 { try! Data(count: 100).write(to: x.cartella(id).appendingPathComponent("f\(i)")) }
        FileHandle.standardOutput.write(Data("pronto\n".utf8))
        _ = x.pulisci(id, .init(finito: true, file: film, leggibile: true))
        exit(0)
    }
    let prima = ((try? fm.subpathsOfDirectory(atPath: x.lavoro.path)) ?? []).count
    _ = x.finisci(video: [id], elencoLetto: true)
    _ = x.pulisci(id, .init(finito: true, file: film, leggibile: true))
    let resta = ((try? fm.contentsOfDirectory(atPath: x.lavoro.path)) ?? []).count
    print("interrotta con \(prima) file rimasti; dopo la ripresa \(resta)")
    exit(resta == 0 && fm.fileExists(atPath: film.path) ? 0 : 1)
}

/// Per lettore.js: la nostra pagina, e le misure delle immagini prese nel browser (8 byte di tempo + 160x90 rgb, una dietro l'altra).
func perIlBrowser() -> Never {
    let a = CommandLine.arguments
    if a[1] == "lettore" { print(LettoreYouTube.pagina("b4WIIO9cBXI", origine: a[3], api: a[2])!); exit(0) }
    let d = try! Data(contentsOf: URL(fileURLWithPath: a[2])), uno = 8 + 160 * 90 * 3
    var o = Occhiata()
    for i in 0..<(d.count / uno) {
        let p = [UInt8](d[(i * uno)..<((i + 1) * uno)]), t = p.withUnsafeBytes { $0.loadUnaligned(as: Double.self) }
        o.guarda(Quadro(w: 160, h: 90, rgb: Array(p[8...]), t: t)!)
    }
    print(String(decoding: try! JSONEncoder().encode(o.esito(durata: Double(a[3]))), as: UTF8.self)); exit(0)
}
