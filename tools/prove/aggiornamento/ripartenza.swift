// La ripartenza da zero (Store/Ripartenza.swift): una volta sola, chiusa in ogni punto, e senza toccare quello che resta.
import Foundation

private let RIP = S + "ripartenza.json", MOB = S + "ModelloBase/"
private let carica = UUID(uuidString: "AAAAAAAA-0000-4000-8000-000000000001")!, finisce = UUID(uuidString: "AAAAAAAA-0000-4000-8000-000000000002")!

/// Le preferenze finte: un file accanto alla casa, col segno di riserva.
private func segno(_ c: URL) -> URL { c.deletingLastPathComponent().appendingPathComponent(c.lastPathComponent + ".segno") }
private func ripartenza(_ casa: URL, _ versione: String = VERSIONE, passi: Passi? = nil, segno conta: Bool = true) -> Ripartenza {
    var s = StatoPulizia(); s.basePronto = true
    let p = StorageCleaner(documenti: casa.appendingPathComponent("Documents"), supporto: casa.appendingPathComponent(String(S.dropLast())), cache: casa.appendingPathComponent("Library/Caches"), stato: s)
    var r = Ripartenza(cartelle: p, migrazione: migrazione(casa, versione))
    r.inSalita = { $0 == carica }
    r.modelli = ["Qwen3.5-2B-4bit": ["model.safetensors": 6000, "config.json": 2], "Qwen3.5-4B-MLX-4bit": ["model.safetensors": 9000], "Ternary-Bonsai-2-9B-mlx-2bit": ["model.safetensors": 1, "config.json": 2]]
    r.adattatori = ["canaliai-20261220-101010"]
    r.segnata = { conta && fm.fileExists(atPath: segno(casa).path) }
    r.segna = { if conta { _ = fm.createFile(atPath: segno(casa).path, contents: Data("1".utf8)) } }
    r.chat = { id, t in try? JSONEncoder().encode([ChatMessage(id: id, fromUser: false, text: t, conversazione: nil)]) }
    if let passi { r.passo = { passi.passo($0) } }
    return r
}
func figlioRipartenza() -> Never {
    let p = Passi(); p.chiudi = Int(args[3])!
    if args.count > 4, args[4] == "pieno" { signal(SIGXFSZ, SIG_IGN); limita() }
    if case .ferma(let d) = ripartenza(URL(fileURLWithPath: args[2]), passi: p).esegui() { print(d.perche ?? "") }
    exit(0)
}
private func chiusa(_ casa: URL, _ passo: Int, _ modo: String = "") -> (Int32, String) {
    let p = Process(), o = Pipe()
    p.executableURL = URL(fileURLWithPath: args[0]); p.arguments = ["riparti", casa.path, "\(passo)", modo]; p.standardOutput = o
    try! p.run()
    let t = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    p.waitUntilExit()
    return (p.terminationStatus, t.trimmingCharacters(in: .whitespacesAndNewlines))
}
private func metti(_ c: URL, _ p: String, _ d: Data = Data("roba".utf8)) {
    let u = c.appendingPathComponent(p)
    try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! d.write(to: u)
}
private func db(_ c: URL) -> (canali: [Channel], video: [VideoProject]) { leggiDB(try! Data(contentsOf: c.appendingPathComponent("Documents/canaliai.json")))! }
private func cambiaDB(_ c: URL, _ f: (inout Archivio) -> Void) {
    var a = Archivio.leggi(try! Data(contentsOf: c.appendingPathComponent("Documents/canaliai.json"))).dati
    f(&a); try! JSONEncoder().encode(a).write(to: c.appendingPathComponent("Documents/canaliai.json"))
}
private let domani = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 3 * 86_400).rounded())

/// Un telefono usato davvero: tutto quello che l'app sa scrivere, piu' un video che si sta caricando e uno programmato.
private func piena() -> URL {
    let c = copiaDi(versioni.last { seme[$0]!.versione == "346d629" }!), D = "Documents/"
    for n in ["canaliai-conversazioni.json", "canaliai-gestione.json", "canaliai-lavori.json", "canaliai-abilita.json", "canaliai-sapere.json", "canaliai-esempi.json", "canaliai-esempi-tolti.json",
              "canaliai-programmino-\(UUID().uuidString).json", "canaliai-richiesta.json", "canaliai-rotto.json", "canaliai-chat.rotta.json", "battito.txt", "Studio/Libreria/libreria.json", "Studio/Video/x abcdef12/fotogrammi/1.jpg",
              "Soggetti creati/gatto.json", "Oggetti creati/tazza/foto.jpg", "Canali nuovi/a/foto.jpg", "Inbox/arrivato.txt", "pezzo.CANALIAI", "Giri/\(UUID().uuidString)/scena.json", "Videos/vecchio-video.mp4",
              "lavori-mac/atti/compiti.json", "lavori-mac/atti/\(UUID().uuidString)/lavoro.json", "Canali/Mare Prova/copertine/2026 un altro/a.jpg", "Canali/Mare Prova/audio da caricare/01 x.m4a", "canaliai-setup.applied.json", "canaliai-log.txt", "Canali/Spazio Prova/memoria.md"] { metti(c, D + n, Data("{}".utf8)) }
    for n in [S + "fatti.json", S + "insieme/x/lavoro.json", S + "Voce/voce-vecchia/a.onnx", MOB + "modello-che-non-si-usa/model.safetensors", "Library/Caches/fonti/a.html", "Library/Caches/ImmaginiVere/b.jpg",
              "Library/Caches/LavoroVideo/\(UUID().uuidString)/c.png", S + "Riserva/20260101-000000-000/canaliai.json"] { metti(c, n) }
    // questi restano
    metti(c, D + "canaliai-regole-mie.json", Data(#"{"voci":[],"passi":[],"dalMac":[]}"#.utf8)); metti(c, D + "canaliai-permessi.json", Data("{}".utf8))
    metti(c, D + "lavori-mac/scena/imp/index.html"); metti(c, D + "lavori-mac/atti/scena/imp/index.html"); metti(c, D + "appunti miei.txt"); metti(c, S + "com.apple.cose/x")
    metti(c, "Library/Caches/WebKit/accesso"); metti(c, "Library/Caches/com.apple.x/y"); metti(c, "Library/WebKit/WebsiteData/biscotti"); metti(c, S + "Voce/supertonic-3/onnx/vocoder.onnx")
    for id in [carica, finisce] {
        for n in ["Videos/\(id).mp4", "Videos/\(id).jpg", "Giri/\(id)/scena.json", "Canali/Mare Prova/copertine/2026 video \(id)/a.jpg", "Canali/Mare Prova/lingue/2026 video \(id)/audio-en.m4a"] { metti(c, D + n) }
        metti(c, "Library/Caches/LavoroVideo/\(id)/x.png")
    }
    metti(c, D + "Esempi/usata.jpg")
    cambiaDB(c) { a in
        a.channels[0].plan = ["domani"]; a.channels[0].orariUscita = [420]; a.channels[0].brief = "parla piano"; a.channels[0].piano = []
        var x = IstruzioniCanale(); x.passo = .giudizio; x.risposte = ["tema": "mare"]; x.prova = a.projects[0].id; x.correzioni = ["niente urla"]; a.channels[0].istruzioni = x
        var u = VideoProject(id: carica, channelId: a.channels[0].id, topic: "u"); u.status = .uploading; u.videoFile = "\(carica).mp4"; u.thumbnailFile = "\(carica).jpg"; u.cartella = "2026 video \(carica)"
        u.dalWeb = nil; u.lastError = "Esempi/usata.jpg"
        var f = VideoProject(id: finisce, channelId: a.channels[0].id, topic: "f"); f.status = .uploaded; f.youtubeVideoId = "yt-f"; f.daFinire = ["copertina"]; f.videoFile = "\(finisce).mp4"; f.cartella = "2026 video \(finisce)"; f.publishAt = domani
        var g = VideoProject(channelId: a.channels[0].id, topic: "programmato"); g.status = .uploaded; g.youtubeVideoId = "yt-g"; g.publishAt = domani; g.youtubeTitle = "Perche' il mare e' salato #shorts"
        var fermato = VideoProject(channelId: a.channels[0].id, topic: "fermato da te"); fermato.status = .uploading; fermato.tenuto = true; fermato.videoFile = "vecchio-video.mp4"
        a.projects += [u, f, g, fermato]
    }
    return c
}
/// Quello che ci dev'essere alla fine, e basta.
private func attesi() -> Set<String> {
    let D = "Documents/"
    var r: Set<String> = [D + "canaliai.json", D + "canaliai-chat.json", D + "canaliai-regole-mie.json", D + "canaliai-regole.json", D + "canaliai-permessi.json", D + "canaliai-pc-stato.json", D + "canaliai-app-stato.json", D + "canaliai-app-vita.json",
                          D + "lavori-mac/mac.json", D + "lavori-mac/scena/imp/index.html", D + "lavori-mac/atti/scena/imp/index.html", D + "appunti miei.txt", D + "Esempi/usata.jpg",
                          D + "Adattatori/canaliai-20261220-101010/adapters.safetensors", D + "Adattatori/canaliai-20261220-101010/adapter_config.json",
                          S + "com.apple.cose/x", S + "ai-al-lavoro.json", S + "ripartenza.json", "Library/Caches/WebKit/accesso", "Library/Caches/com.apple.x/y", "Library/WebKit/WebsiteData/biscotti", "Library/Preferences/com.canaliai.app.ci.plist",
                          S + "Voce/supertonic-3/onnx/vocoder.onnx", S + "Voce/supertonic-3/onnx/text_encoder.onnx", S + "Voce/supertonic-3/voice_styles/F1.json", S + "Voce/supertonic-3/onnx/vocoder.onnx.parte",
                          MOB + "Qwen3.5-2B-4bit/model.safetensors", MOB + "Qwen3.5-2B-4bit/config.json", MOB + "Qwen3.5-2B-4bit/.model.safetensors.parte", MOB + "Qwen3.5-4B-MLX-4bit/.model.safetensors.parte", MOB + "Ternary-Bonsai-2-9B-mlx-2bit/config.json"]
    for c in ["11111111-1111-4111-8111-111111111110", "11111111-1111-4111-8111-111111111111"] { r.insert(S + "tokens/\(c).json") }
    for id in [carica, finisce] { r.formUnion(["Videos/\(id).mp4", "Videos/\(id).jpg", "Giri/\(id)/scena.json", "Canali/Mare Prova/copertine/2026 video \(id)/a.jpg", "Canali/Mare Prova/lingue/2026 video \(id)/audio-en.m4a"].map { D + $0 } + ["Library/Caches/LavoroVideo/\(id)/x.png"]) }
    return r
}
private func controlla(_ c: URL, _ prima: [String: String], _ dove: String) {
    let dopo = foto(c, tutto: true), voluti = attesi(), accessi = prima.keys.filter { $0.hasPrefix(S + "tokens/") }
    let restano = voluti.filter { !$0.hasPrefix(S + "tokens/") }.union(accessi)
    ok(Set(dopo.keys) == restano, "\(dove): di troppo \(Set(dopo.keys).subtracting(restano).sorted()), mancano \(restano.subtracting(dopo.keys).sorted())")
    let scritti: Set<String> = ["Documents/canaliai.json", "Documents/canaliai-chat.json", RIP]
    ok(dopo.allSatisfy { scritti.contains($0.key) || prima[$0.key] == $0.value }, "\(dove): cambiati \(dopo.filter { !scritti.contains($0.key) && prima[$0.key] != $0.value }.keys.sorted())")
    let x = db(c), a = x.canali[0]
    ok(x.canali.map(\.title) == ["Mare Prova", "Spazio Prova", "Bozza Prova"] && a.youtubeChannelId == "UCfinto0", "\(dove): canali")
    ok(a.orariUscita == [420] && a.brief == "parla piano" && a.istruzioni?.risposte == ["tema": "mare"] && a.istruzioni?.correzioni == ["niente urla"] && a.istruzioni?.passo == .prova && a.istruzioni?.prova == nil, "\(dove): istruzioni e orari")
    ok(x.canali.allSatisfy { $0.lessons.isEmpty && $0.quaderno == nil && $0.plan == nil && $0.piano == nil }, "\(dove): cose imparate rimaste")
    ok(a.usciteFissate == [domani], "\(dove): il giorno gia' programmato su YouTube \(String(describing: a.usciteFissate))")
    ok(a.titoliUsciti?.last == "Perche' il mare e' salato" && Set(a.titoliUsciti!).count == a.titoliUsciti!.count && !a.titoliUsciti!.contains { ["u", "f", "fermato da te"].contains($0) }, "\(dove): titoli dei video usciti \(a.titoliUsciti ?? [])")
    ok(Set(x.video.map(\.id)) == [carica, finisce] && x.video.first { $0.id == carica }?.status == .uploading, "\(dove): video \(x.video.map(\.topic))")
    let m = messaggiVeri(c)
    ok(m.count == 1 && m[0].text.hasPrefix("App aggiornata e ripartita da zero. Ho tolto 4 messaggi, 6 video e 6 cose imparate, piu' code") && m[0].text.contains("3 canali con le loro istruzioni") && m[0].text.contains("2 video si stavano caricando")
        && m[0].text.contains("1 file che non ho scritto io"), "\(dove): messaggio \(m.map(\.text))")
    let d = ripartenza(c).diario
    ok(d?.fase == .fatta && d?.detto == true && d?.rimaste == 0 && d?.salvi.count == 2 && d!.byte > 20_000, "\(dove): diario \(String(describing: d))")
}

func provaRipartenza() {
    var byte: Int64 = 0
    do {
        let c = piena(), prima = foto(c, tutto: true), r = ripartenza(c)
        guard case .fatta(let d) = r.esegui() else { ok(false, "ripartenza: non fatta"); return }
        byte = d.byte
        controlla(c, prima, "ripartenza"); print(r.messaggio(d))
        // l'aggiornamento di dopo non la rifa', non aggiunge messaggi e fa una copia di riserva pulita
        var m = migrazione(c); m.senzaGrande = true
        let x = m.prepara(preferenze: nil)
        ok(x.fase == .pulizia && x.grande == .fatta && x.persi == nil && messaggiVeri(c).map(\.id) == [d.messaggio] && riserve(c).count == 1, "ripartenza: poi l'aggiornamento \(x)")
        ok(m.pulisci(pulitore(c, doppioni: []))?.problema == nil && messaggiVeri(c).count == 1 && db(c).video.count == 2, "ripartenza: poi la pulizia")

        // MAI due volte: ne' con un'altra versione, ne' se si perde uno dei due segni, ne' col diario rovinato
        let D = "Documents/"
        metti(c, D + "canaliai-abilita.json"); metti(c, D + "Videos/nuovo.mp4"); metti(c, D + "Studio/x.txt"); cambiaDB(c) { $0.channels[0].lessons = ["nuova"]; $0.projects.append(VideoProject(channelId: $0.channels[0].id, topic: "nuovo")) }
        let lavoro = foto(c, tutto: true)
        ok(r.esegui() == .niente && ripartenza(c, "9.9 (1)").esegui() == .niente && foto(c, tutto: true) == lavoro, "seconda apertura: tocca il lavoro nuovo")
        try! fm.removeItem(at: segno(c)); ok(ripartenza(c, "9.9 (1)").esegui() == .niente && foto(c, tutto: true) == lavoro, "senza il segno di riserva")
        _ = fm.createFile(atPath: segno(c).path, contents: nil); try! fm.removeItem(at: c.appendingPathComponent(RIP))
        ok(ripartenza(c, "9.9 (1)").esegui() == .niente && foto(c, tutto: true).count == lavoro.count - 1, "senza il diario")
        try! fm.removeItem(at: segno(c)); metti(c, RIP, Data("{".utf8))
        ok(ripartenza(c, "9.9 (1)").esegui() == .niente && db(c).video.count == 3, "diario rovinato: nel dubbio non cancella")
    }
    do {   // chiusa in ogni punto, due volte, e poi finita
        var n = 1
        while true {
            let c = piena(), prima = foto(c, tutto: true)
            let (s, _) = chiusa(c, n)
            if s == 0 { ok(n > 60, "ripartenza: pochi punti (\(n))"); break }
            ok(s == 9, "ripartenza: figlio finito con \(s)")
            ok(leggiDB(try! Data(contentsOf: c.appendingPathComponent("Documents/canaliai.json")))?.canali.count == 3, "chiusa al passo \(n): i canali ci sono sempre")
            _ = chiusa(c, max(1, n / 2))
            let (f, t) = chiusa(c, 0)
            ok(f == 0 && t.isEmpty, "chiusa al passo \(n): \(t)")
            controlla(c, prima, "chiusa al passo \(n)")
            ok(ripartenza(c).diario?.byte == byte, "chiusa al passo \(n): liberati \(ripartenza(c).diario?.byte ?? -1) invece di \(byte)")
            let fine = foto(c, tutto: true); _ = chiusa(c, 0); ok(foto(c, tutto: true) == fine, "chiusa al passo \(n): rifatta")
            try? fm.removeItem(at: c); n += 1
        }
        print("ripartenza: chiusa in \(n - 1) punti diversi")
    }
    // non si legge: non si cancella niente, si dice, e quando torna a posto si fa
    let buono = piena(), DB = "Documents/canaliai.json"
    func ferma(_ cosa: String, _ parola: String, _ rovina: (URL) -> Void) {
        let c = piena(); rovina(c)
        let prima = foto(c, tutto: true)
        guard case .ferma(let d) = ripartenza(c).esegui() else { ok(false, "\(cosa): non si e' fermata"); return }
        ok(d.perche?.contains(parola) == true && !d.detto && ripartenza(c).messaggio(d).hasPrefix("Non ho cancellato niente: "), "\(cosa): \(d.perche ?? "")")
        ok(foto(c, tutto: true).filter { $0.key != RIP } == prima, "\(cosa): ha toccato qualcosa")
        var m = migrazione(c); m.senzaGrande = true; m.prepara(preferenze: nil)
        ok(messaggiVeri(c).count == 4 || prima["Documents/canaliai-chat.json"] == nil, "\(cosa): nemmeno le chat")
    }
    ferma("elenco rovinato", "rovinato") { metti($0, DB, Data("{\"channels\":[{".utf8)) }
    ferma("un canale illeggibile", "rovinato") { metti($0, DB, Data(#"{"channels":[{"title":3}],"projects":[]}"#.utf8)) }
    ferma("elenco sparito", "manca") { try! fm.removeItem(at: $0.appendingPathComponent(DB)) }
    ferma("l'elenco e' un collegamento", "collegamento") { c in
        let vero = c.deletingLastPathComponent().appendingPathComponent("tuo-\(UUID().uuidString).json"), u = c.appendingPathComponent(DB)
        try! fm.moveItem(at: u, to: vero); try! fm.createSymbolicLink(at: u, withDestinationURL: vero)
    }
    ferma("regole che non sono regole", "regole") { metti($0, "Documents/canaliai-regole-mie.json", Data("[]".utf8)) }
    ferma("regole rovinate", "regole") { metti($0, "Documents/canaliai-regole-mie.json", Data("{".utf8)) }
    do {
        let c = piena(), buona = try! Data(contentsOf: buono.appendingPathComponent(DB)); metti(c, DB, Data("{".utf8))
        let prima = foto(c, tutto: true); _ = ripartenza(c).esegui(); metti(c, DB, buona)
        guard case .fatta = ripartenza(c).esegui() else { ok(false, "tornati i canali: non fatta"); return }
        controlla(c, prima, "tornati i canali")
    }
    do {   // elenco vuoto con una copia buona: dati persi, non un telefono vuoto
        let c = piena(); migrazione(c, "2.0").prepara(preferenze: nil); metti(c, DB, Data(#"{"channels":[],"projects":[]}"#.utf8))
        if case .ferma(let d) = ripartenza(c).esegui() { ok(d.perche?.contains("vuoto") == true, "elenco vuoto: \(d.perche ?? "")") } else { ok(false, "elenco vuoto: non si e' fermata") }
    }
    do {   // disco pieno: niente a meta'
        let c = piena(), prima = foto(c, tutto: true), (s, t) = chiusa(c, 0, "pieno")
        ok(s == 0 && t.contains("posto") && foto(c, tutto: true).filter { !$0.key.hasPrefix("Library/Caches") } == prima.filter { !$0.key.hasPrefix("Library/Caches") }, "disco pieno: \(s) \(t)")
        ok(chiusa(c, 0) == (0, "") && ripartenza(c).diario?.fase == .fatta && db(c).canali.count == 3, "liberato il disco: finisce")
    }
    do {   // collegamenti: ne' seguiti ne' toccati, nemmeno quando la cartella intera e' un collegamento
        let c = piena(), fuori = lavoro.appendingPathComponent("fuori"); try! fm.createDirectory(at: fuori, withIntermediateDirectories: true); try! Data("tuo".utf8).write(to: fuori.appendingPathComponent("mio.mp4"))
        for n in ["Documents/Studio/altrove", "Documents/Videos/altrove", "Library/Caches/altrove"] { try! fm.createSymbolicLink(at: c.appendingPathComponent(n), withDestinationURL: fuori) }
        try! fm.removeItem(at: c.appendingPathComponent("Documents/Models")); try! fm.createSymbolicLink(at: c.appendingPathComponent("Documents/Models"), withDestinationURL: fuori)
        guard case .fatta = ripartenza(c).esegui() else { ok(false, "collegamenti: non fatta"); return }
        ok((try? Data(contentsOf: fuori.appendingPathComponent("mio.mp4"))) == Data("tuo".utf8), "collegamenti: seguiti")
        ok((try? fm.destinationOfSymbolicLink(atPath: c.appendingPathComponent("Documents/Models").path)) != nil, "collegamenti: cartella sostituita")
        let d = piena(); try! fm.moveItem(at: d.appendingPathComponent("Documents"), to: fuori.appendingPathComponent("Doc")); try! fm.createSymbolicLink(at: d.appendingPathComponent("Documents"), withDestinationURL: fuori.appendingPathComponent("Doc"))
        let prima = foto(fuori, tutto: true); if case .ferma = ripartenza(d).esegui() {} else { ok(false, "Documents e' un collegamento: non si ferma") }
        ok(foto(fuori, tutto: true) == prima, "Documents e' un collegamento: toccato")
    }
    do {   // app nuova: niente da fare e niente da dire, e il lavoro di dopo resta
        numero += 1
        let c = lavoro.appendingPathComponent("casa\(numero)")
        for n in ["Documents", String(S.dropLast()), "Library/Caches"] { try! fm.createDirectory(at: c.appendingPathComponent(n), withIntermediateDirectories: true) }
        ok(ripartenza(c).esegui() == .nuova && ripartenza(c).diario?.detto == true, "app nuova")
        metti(c, "Documents/canaliai-chat.json", Data("[]".utf8)); ok(ripartenza(c).esegui() == .niente && leggi(c, "Documents/canaliai-chat.json") != nil, "app nuova: seconda apertura")
    }
    do {   // il modello giusto c'e' gia': nessun file cambia e niente si riscarica; quello di un'altra misura va via, la copia a meta' si riprende
        let c = piena(), M = MOB + "Qwen3.5-2B-4bit/", prima = foto(c, tutto: true)
        guard case .fatta = ripartenza(c).esegui() else { ok(false, "modello: non fatta"); return }
        ok([M + "model.safetensors", M + "config.json"].allSatisfy { prima[$0] != nil && foto(c, tutto: true)[$0] == prima[$0] }, "modello giusto: cambiato")
        let d = piena(); metti(d, M + "model.safetensors", Data(repeating: 1, count: 5999))
        guard case .fatta = ripartenza(d).esegui() else { ok(false, "modello di un'altra misura: non fatta"); return }
        let dopo = foto(d, tutto: true); ok(dopo[M + "model.safetensors"] == nil && dopo[M + "config.json"] != nil && dopo[M + ".model.safetensors.parte"] != nil, "modello di un'altra misura")
    }
    do {   // ogni file che l'app conosce per nome (StorageCleaner.protetti) o si toglie o si tiene, e quali si tengono e' scritto qui
        let c = piena(), tieni: Set<String> = ["canaliai.json", "canaliai-chat.json", "canaliai-regole.json", "canaliai-regole-mie.json", "canaliai-permessi.json", "canaliai-setup.json", "canaliai-app-stato.json", "canaliai-app-vita.json", "canaliai-pc-stato.json",
                                               "diario-calore.json", "tokens", "ai-al-lavoro.json", "ripartenza.json"]
        for x in StorageCleaner.protetti where x.nome != "ripartenza.json" { let u = x.dove + "/" + x.nome; if !fm.fileExists(atPath: c.appendingPathComponent(u).path) { x.nome.contains(".") ? metti(c, u, Data("{}".utf8)) : metti(c, u + "/x") } }
        guard case .fatta = ripartenza(c).esegui() else { ok(false, "tutti i file: non fatta"); return }
        // di alcune cartelle resta il guscio vuoto
        for x in StorageCleaner.protetti { let u = x.dove + "/" + x.nome; ok(foto(c, tutto: true).keys.contains { $0 == u || $0.hasPrefix(u + "/") } == tieni.contains(x.nome), "\(x.nome): \(tieni.contains(x.nome) ? "tolto" : "rimasto")") }
    }
    do {   // orologio spostato: il segno non guarda l'ora
        let c = piena(); guard case .fatta(var d) = ripartenza(c).esegui() else { ok(false, "orologio: non fatta"); return }
        metti(c, "Documents/canaliai-abilita.json")
        for q in [Date(timeIntervalSince1970: 0), Date().addingTimeInterval(20 * 365 * 86_400)] {
            d.quando = q; ripartenza(c).scrivi(d); try? fm.removeItem(at: segno(c))
            let f = foto(c, tutto: true); ok(ripartenza(c, "9.9 (1)").esegui() == .niente && foto(c, tutto: true) == f, "orologio: rifatta")
        }
    }
    do {   // caricamento rimasto aperto su una bozza ripresa in mano: non e' piu' in salita; su uno pronto si'
        for (stato, quanti) in [(ProjectStatus.draft, 1), (.rendered, 2)] {
            let c = piena(); cambiaDB(c) { a in for i in a.projects.indices where a.projects[i].id == carica { a.projects[i].status = stato } }
            guard case .fatta(let d) = ripartenza(c).esegui() else { ok(false, "sessione aperta: non fatta"); return }
            ok(d.salvi.count == quanti, "sessione aperta, video \(stato): \(d.salvi.count)")
        }
    }
    do {   // tutto quello di un video finito, dove l'app lo scrive davvero
        let c = piena(), v = db(c).video.first { $0.id == finisce }!, D = "Documents/Canali/Mare Prova/"
        ok(Set(ripartenza(c).neiCanali(v)) == [D + "copertine/2026 video \(finisce)", D + "lingue/2026 video \(finisce)"], "file nelle cartelle dei canali: \(ripartenza(c).neiCanali(v))")
    }
    do {   // dei video tolti resta solo il titolo, e solo di quelli su YouTube
        var c = Channel(title: "x"), v = VideoProject(channelId: c.id, topic: "bozza"); Ripartenza.ricorda(v, in: &c); ok(c.titoliUsciti == nil, "titoli: una bozza non conta")
        v.youtubeVideoId = "y"; Ripartenza.ricorda(v, in: &c); v.youtubeTitle = "Un  titolo\n#Shorts #mare"; Ripartenza.ricorda(v, in: &c); v.youtubeTitle = "un titolo"; Ripartenza.ricorda(v, in: &c)
        ok(c.titoliUsciti == ["bozza", "Un titolo"], "titoli: \(c.titoliUsciti ?? [])")
        for i in 0..<600 { v.youtubeTitle = "t\(i)"; Ripartenza.ricorda(v, in: &c) }; ok(c.titoliUsciti?.count == 500 && c.titoliUsciti?.last == "t599", "titoli: l'elenco resta corto")
    }
    // i video che si stavano caricando
    var p = VideoProject(channelId: UUID(), topic: "x"); p.status = .rendered; p.videoFile = "x.mp4"
    let ora = Date(); func dopo(_ f: (inout VideoProject) -> Void) -> Ripartenza.Destino { var q = p; f(&q); return Ripartenza.destino(q, da: ora) }
    ok(dopo { _ in } == .carica && dopo { $0.status = .uploading } == .aspetta && dopo { $0.status = .uploaded; $0.youtubeVideoId = "y" } == .togli && dopo { $0.status = .uploaded; $0.youtubeVideoId = "y"; $0.daFinire = ["copertina"] } == .completa, "destino: caricamento")
    ok(dopo { $0.tenuto = true } == .scorda && dopo { $0.status = .draft } == .scorda && Ripartenza.destino(nil, da: ora) == .scorda && Ripartenza.destino(p, da: ora.addingTimeInterval(-7 * 86_400)) == .scorda, "destino: preso in mano da te")
    var online = p; online.status = .uploaded; online.youtubeVideoId = "y"; online.daFinire = ["copertina"]
    ok(Ripartenza.destino(online, da: ora.addingTimeInterval(-7 * 86_400)) == .togli && Ripartenza.destino(online, da: ora.addingTimeInterval(86_400)) == .completa, "destino: gia' online, col canale scollegato")
    ok(Ripartenza.chiaviVecchie(["googleClientId", "trending-A", "macStudio.aperti", "macStudio.modo", "autoUpload", "chatAperta", "quotaYouTube", "testiApprovati", "adattatoriEsclusi", "modelloBaseVoluto", "caricamenti.aperti", "browserRicordaAccessi"]) == ["chatAperta", "macStudio.aperti", "modelloBaseVoluto", "testiApprovati", "trending-A"], "preferenze: solo code e cose imparate")
}
