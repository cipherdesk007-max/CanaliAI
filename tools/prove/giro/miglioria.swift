import Foundation

/// "Rifallo meglio": riparte dal lavoro salvato, cambia solo i punti deboli, e tiene una modifica solo se passa gli stessi controlli.
func provaMiglioria() async {
    guard var l = try? await prova(["Autore": [frasiBuone]]).0.get(), let s0 = l.scena else { ok("migliora: lavoro di partenza", false); return }
    func fai(_ c: [String: [String]], _ l: Giro.Lavoro, _ chiesto: String = "", _ difetti: [ErroreScena] = []) async -> (Miglioria?, Finto) {
        let f = Finto(c); return (try? await giro(f).migliora(l, chiesto: chiesto, difetti: difetti), f)
    }
    func frase(_ s: Scena?, _ i: String) -> Scena.Frase? { s?.frasi.first { $0.id == i } }
    let g0 = giro(Finto([:])), comp = Compilatore(catalogo, controllo: controllo)
    func uguali(_ a: Scena?, _ b: Scena, tranne: Set<String>) -> Bool { a.map { zip($0.frasi, b.frasi).allSatisfy { $0 == $1 || tranne.contains($0.id) } && $0.frasi.count == b.frasi.count } ?? false }

    // 1. la richiesta della persona: velocita', posto, testo o figura
    let R = { (t: String) in RichiestaMeglio.leggi(t, s0, catalogo) }
    ok("richiesta: piu' veloce", R("piu' veloce")?.passo == 1.1 && R("è troppo lento")?.passo == 1.1 && R("meno veloce")?.passo == 0.92 && R("più veloce")?.nonCapita == false && R("")  == nil, "\(R("piu' veloce") as Any)")
    ok("richiesta: una parte", R("con la parte dell'umidità piu' chiara")?.frasi == ["F6"] && R("la frase 3 non si capisce")?.frasi == ["F3"] && R("la frase 3 non si capisce")?.suFigura == false && R("la prima figura e' brutta")?.frasi == ["F1"] && R("fai vedere meglio il finale")?.frasi == ["F7"] && R("fai vedere meglio il finale")?.suTesto == false, "\(R("con la parte dell'umidità piu' chiara") as Any) \(R("la frase 3 non si capisce") as Any)")
    ok("richiesta: quello che non c'e' si dice", R("metti un elefante rosa")?.nonCapita == true && R("figure sempre uguali")?.viste == true)

    // 2. niente da migliorare: non si cambia niente, e il modello non si sveglia per frasi che vanno bene
    let deboli = g0.punti(l, chiesto: nil, difetti: [])
    ok("i punti buoni non sono in lista", deboli.count <= Miglioria.massimo && deboli.allSatisfy { p in p.immagine != nil && s0.immagini.contains { $0.id == p.immagine && !catalogo.spiega(evento: $0.evento) } }, "\(deboli)")
    let (n0, _) = await fai(["Riparatore": ["boh", "boh"]], l)
    ok("niente di meglio: resta tutto uguale", n0?.dopo.scena == s0 && n0?.cambi.isEmpty == true && n0?.daRigirare == false, "\(n0?.cambi as Any)")

    // 3. frase con un dubbio: riscritta dalla sua fonte, ricontrollata; il resto non si muove
    var d = l; d.dubbi = ["F6": "non dice che esce sempre"]
    let buona = "F6) Dal buco esce l'umidità, così il vetro si appanna meno."
    let (a, fa) = await fai(["Riparatore": [buona, "boh", "boh"]], d), ch = await fa.chieste.contains { $0.0 == "Controllore" && $0.1.contains("Frase: Dal buco esce l'umidità, così il vetro si appanna meno.\n") }
    ok("dubbio: frase riscritta e confermata", frase(a?.dopo.scena, "F6")?.testo == "Dal buco esce l'umidità, così il vetro si appanna meno." && a?.dopo.dubbi?.isEmpty == true && a?.dopo.frasi?[5].testo.hasPrefix("Dal buco esce l'umidità") == true && a?.dopo.tutteProvate == true && ch, "\(a?.no as Any) \(a?.cambi as Any)")
    ok("dubbio: cambia solo quella", uguali(a?.dopo.scena, s0, tranne: ["F6"]) && a?.cambi.count == 1 && a?.daRigirare == true && a?.dopo.scena.map { !controllo.controlla($0).contains(where: \.blocca) } == true)
    let (b, _) = await fai(["Riparatore": [buona, "boh", "boh"], "Controllore": ["NO | la fonte non lo dice"]], d)
    ok("riscritta ma non confermata: resta quella di prima", b?.dopo.scena == s0 && b?.dopo.dubbi == d.dubbi && b?.cambi.isEmpty == true && b?.no.contains { $0.contains("frase 6") } == true, "\(b?.no as Any)")
    for (che, r) in [("un'altra cosa", "F6) Il primo volo di linea partì nel lontano 1914 da Tampa."), ("una ripetizione", "F6) Tutta la spinta dell'aria arriva sulla lastra esterna."), ("lunghissima", "F6) Dal buco esce anche l'umidità " + String(repeating: "che appanna il vetro ", count: 6) + "sempre.")] {
        let (x, _) = await fai(["Riparatore": [r, "boh", "boh"]], d); ok("frase nuova con \(che): non entra", x?.dopo.scena == s0 && x?.dopo.dubbi == d.dubbi, "\(x?.cambi as Any)")
    }
    d.dubbi = ["F6": Giro.muta]
    let (m, fMute) = await fai(["Riparatore": ["boh", "boh"]], d), qm = await fMute.chieste.filter { $0.0 == "Riparatore" && $0.1.contains("F6)") }.count
    ok("solo da ricontrollare: si ricontrolla e non si riscrive", m?.dopo.scena == s0 && m?.dopo.dubbi?.isEmpty == true && m?.daRigirare == false && m?.cambi.count == 1 && qm == 0, "\(m?.cambi as Any)")

    // 4. le parole della persona non si toccano, comunque siano segnate
    for (che, x) in [("testo tutto suo", { var x = l; x.tuo = true; x.dubbi = ["F6": "x"]; return x }()), ("frase riscritta sulla scheda", { var x = l; x.dubbi = ["F6": "l'hai scritta tu: controlla che sia vera"]; return x }()), ("frase sua gia' confermata", { var x = l; x.mie = ["F6"]; x.dubbi = ["F6": "x"]; return x }())] {
        let (y, fy) = await fai(["Riparatore": [buona, buona, buona]], x, "la frase 6 non si capisce"), q = await fy.chieste.filter { $0.0 == "Riparatore" && $0.1.contains("F6)") }.count
        ok("\(che): non si riscrive", y?.dopo.scena?.frasi.map(\.testo) == s0.frasi.map(\.testo) && q == 0 && y?.no.contains { $0.contains("sono tue") } == true, "\(y?.no as Any)")
    }

    // 5. quello che chiede la persona viene per primo: figura della frase giusta, e basta quella
    let i6 = frase(s0, "F6")!.immagini[0]
    let (c, fc) = await fai(["Riparatore": ["F6) boh", "\(i6.id)) \(i6.parola) | lastre.lastra.mezzo | accende | prima: grigia | dopo: accesa | macro"]], l, "la parte dell'umidità piu' chiara"), pc = await fc.chieste.filter { $0.0 == "Riparatore" }
    ok("figura chiesta: cambiata", frase(c?.dopo.scena, "F6")?.immagini.first?.evento == "accende" && pc.last?.1.contains("umidità piu' chiara") == true && c?.cambi.contains { $0.frase == "F6" && $0.dice.contains("come hai chiesto") } == true, "\(c?.no as Any) \(c?.cambi as Any)")
    ok("figura chiesta: le altre frasi restano", uguali(c?.dopo.scena, s0, tranne: ["F6", "F1"]))

    // 6. voce: piu' svelta, coi limiti
    let (v, _) = await fai(["Riparatore": ["boh", "boh"]], l, "piu' veloce")
    ok("piu' veloce: solo la voce", v?.dopo.passo == 1.1 && v?.dopo.scena == s0 && v?.daRigirare == true && v?.cambi.first?.dice.contains("svelta") == true, "\(v?.no as Any)")
    var gia = l; gia.passo = 1.15
    let (v2, _) = await fai(["Riparatore": ["boh", "boh"]], gia, "piu' veloce"); ok("gia' al massimo: lo dice", v2?.dopo.passo == 1.15 && v2?.cambi.isEmpty == true && v2?.no.first?.contains("gia' svelta") == true)

    // 7. due figure di fila uguali: basta il codice
    var doppia = s0
    let tutte = s0.immagini, k = tutte.indices.dropFirst().first { i in tutte[i].taglio != "no" && catalogo.parte(s0.soggetti["lastre"]!, String(tutte[i - 1].parte.dropFirst(7)))?.eventi[tutte[i - 1].evento] != nil }!
    for a in doppia.atti.indices { for f in doppia.atti[a].frasi.indices { for i in doppia.atti[a].frasi[f].immagini.indices where doppia.atti[a].frasi[f].immagini[i].id == tutte[k].id {
        var n = tutte[k - 1]; n.id = tutte[k].id; n.parola = tutte[k].parola; n.volta = tutte[k].volta; n.etichette = []; doppia.atti[a].frasi[f].immagini[i] = n } } }
    if case .success(let z) = comp.verificata(doppia) {
        var w = l; w.scena = z; w.immaginiSemplici = nil
        ok("figure uguali: viste", Giro.uguali(z).contains(tutte[k].id), "\(Giro.uguali(z))")
        let (u, _) = await fai(["Riparatore": ["boh", "boh"]], w)
        ok("figure uguali: la seconda si guarda in un altro modo", u?.dopo.scena.map { !Giro.uguali($0).contains(tutte[k].id) } == true && u?.cambi.contains { $0.dice.contains("uguale a quella prima") } == true && u?.dopo.scena?.immagini[k].evento == z.immagini[k].evento, "\(u?.no as Any) \(u?.cambi as Any)")
    } else { ok("figure uguali: scena di prova", false) }

    // 8. immagine semplice: la figura nuova resta solo se fa succedere qualcosa che c'entra
    let sempl = s0.frasi.first { f in !f.testo.hasSuffix("?") && f.immagini.contains { $0.parte.hasPrefix("lastre.") } }!, im = sempl.immagini[0]
    var ferma = s0
    if case .success(let z) = comp.cambia(s0, im.id, { $0.evento = "avvicina"; $0.argomenti = [:]; $0.insieme = []; $0.misura = nil; $0.etichette = []; $0.parte = "lastre.insieme"; $0.vista.piano = "medio" }) { ferma = z } else if case .success(let z) = comp.cambia(s0, im.id, { $0.evento = "avvicina"; $0.argomenti = [:]; $0.insieme = []; $0.misura = nil; $0.etichette = [] }) { ferma = z }
    var y = l; y.scena = ferma; y.immaginiSemplici = [sempl.id: "si muove solo la camera"]
    if let sc = comp.scelte(ferma, im.id).first(where: { x in catalogo.spiega(evento: x.evento) && x.evento != "trasforma" && (try? comp.cambia(ferma, im.id, scelta: x).get()) != nil && !catalogo.detto(x.evento, in: sempl.testo, di: catalogo.parte(ferma.soggetti["lastre"]!, String(x.parte.dropFirst(7)))) }), let nuova = try? comp.cambia(ferma, im.id, scelta: sc).get().immagini.first(where: { $0.id == im.id }) {
        let riga = "\(im.id)) " + Giro.riga(nuova)
        let (p1, f1) = await fai(["Riparatore": [riga, "boh"], "Controllore": ["1", "2"]], y)
        ok("immagine semplice: ora succede qualcosa", frase(p1?.dopo.scena, sempl.id)?.immagini[0].evento == sc.evento && p1?.cambi.contains { $0.frase == sempl.id } == true, "\(p1?.no as Any) \(riga)")
        let visto = await f1.chieste.first { $0.0 == "Controllore" }?.1 ?? ""; ok("e il controllo ha visto frase e figura", visto.contains(sempl.testo) && visto.contains("1 = ") && visto.contains("2 = "))
        for risposta in ["2", "", "1"] {
            let (p2, _) = await fai(["Riparatore": [riga, "boh"], "Controllore": [risposta]], y)
            ok("figura che non c'entra (\"\(risposta)\"): resta quella di prima", frase(p2?.dopo.scena, sempl.id) == frase(ferma, sempl.id) && p2?.no.isEmpty == false)
        }
        let (p3, _) = await fai(["Riparatore": ["boh", "boh"], "Controllore": ["1", "2"]], y), q3 = frase(p3?.dopo.scena, sempl.id)?.immagini[0]
        ok("il modello non trova niente: si propone un evento vero del soggetto", q3.map { catalogo.spiega(evento: $0.evento) } == true && p3?.dopo.scena.map { !controllo.controlla($0).contains(where: \.blocca) } == true, "\(p3?.no as Any)")
        // 9. i conti della pagina: quello che peggiora si annulla da solo, il resto resta
        if let p1 {
            let dir = try! CartellaGiro(FileManager.default.temporaryDirectory.appendingPathComponent("meglio-\(UUID().uuidString)")), off = Officina(cartella: dir, giro: giro(Finto([:])))
            let sana = PaginaFinta(), q1 = try? await off.paragona(p1, { sana })
            ok("conti uguali: la modifica resta", q1?.dopo.scena == p1.dopo.scena && q1?.cambi == p1.cambi); ok("pagina chiusa", await sana.liberata == 1)
            let peggio = PaginaCheGuarda { s in s.immagini.first { $0.id == im.id }?.evento == sc.evento ? im.id : nil }, q2 = try? await off.paragona(p1, { peggio })
            ok("un difetto che prima non c'era: quella figura torna com'era", frase(q2?.dopo.scena, sempl.id) == frase(ferma, sempl.id) && q2?.cambi.contains { $0.frase == sempl.id } == false && q2?.no.contains { $0.contains("non c'era") } == true, "\(q2?.no as Any)")
            let altrove = PaginaCheGuarda { s in s.immagini.first { $0.id == im.id }?.evento == sc.evento ? "I99" : nil }, q3 = try? await off.paragona(p1, { altrove })
            ok("un difetto altrove: torna tutto com'era", q3?.dopo.scena == ferma && q3?.daRigirare == false, "\(q3?.cambi as Any)")
            var malata = p1; malata.daGuarire = [sempl.id]
            let sempre = PaginaCheGuarda { _ in im.id }, q4 = try? await off.paragona(malata, { sempre })
            ok("doveva guarire e non guarisce: non si tiene", frase(q4?.dopo.scena, sempl.id) == frase(ferma, sempl.id), "\(q4?.no as Any)")
        }
    } else { ok("immagine semplice: scena di prova", false) }
    // figura che non si vedeva nei conti: entra in lista col suo motivo
    ok("difetto dei conti in lista", g0.punti(l, chiesto: nil, difetti: [ErroreScena("evento_non_avvenuto", "I3", "l'evento non si vede succedere"), ErroreScena("x", "I4", "avviso", avvisa: true)]).contains { $0.che == .nonSiVede && $0.immagine == "I3" })

    // 10. la versione di prima
    let dir = try! CartellaGiro(FileManager.default.temporaryDirectory.appendingPathComponent("prima-\(UUID().uuidString)")), fm = FileManager.default
    try! dir.salva(l); try! dir.scrivi(Data([1]), "I1.jpg"); try! dir.scrivi(Data([2]), "I2.jpg")
    let mp4 = dir.url.deletingLastPathComponent().appendingPathComponent("v-\(UUID().uuidString).mp4"); try! Data("vecchio".utf8).write(to: mp4)
    ok("all'inizio non c'e'", !dir.haPrima)
    try! dir.conserva(progetto: Data("{}".utf8), altri: ["video.mp4": mp4])
    ok("messa da parte, il video senza occupare altro spazio", dir.haPrima && ((try? fm.attributesOfItem(atPath: mp4.path))?[.referenceCount] as? NSNumber)?.intValue == 2)
    try! fm.removeItem(at: mp4); try! Data("nuovo".utf8).write(to: mp4)
    l.domanda = "cambiata"; try! dir.salva(l); try! dir.scrivi(Data([9]), "I1.jpg"); try! dir.scrivi(Data([9]), "I3.jpg")
    let era = try? dir.riprendi()
    ok("tornata: lavoro, figure e video di prima", era == Data("{}".utf8) && dir.lavoro?.domanda == D && dir.lavoro?.scena == s0 && (try? Data(contentsOf: dir.file("I1.jpg"))) == Data([1]) && !dir.c_e("I3.jpg") && dir.diPrima("video.mp4").flatMap { try? String(contentsOf: $0, encoding: .utf8) } == "vecchio")
    try! dir.conserva(progetto: Data("{}".utf8)); ok("se ne tiene una sola", dir.haPrima && dir.diPrima("video.mp4") == nil && !fm.fileExists(atPath: dir.file("prima.nuova").path))
    try! Data("rotto".utf8).write(to: dir.prima.appendingPathComponent("lavoro.json")); let ora = dir.lavoro
    ok("rovinata: resta quella di adesso", (try? dir.riprendi()) == nil && dir.lavoro?.scena == ora?.scena && dir.c_e("I1.jpg"))
    dir.scordaPrima(); ok("dimenticata", !dir.haPrima)
}

/// Una pagina che trova un difetto dove dice la prova.
actor PaginaCheGuarda: PaginaScena {
    let dove: @Sendable (Scena) -> String?, dentro = PaginaFinta()
    init(_ d: @escaping @Sendable (Scena) -> String?) { dove = d }
    func esito() async -> EsitoPagina { await dentro.esito() }
    func carica(_ s: Data, _ t: Data) async -> EsitoPagina { await dentro.carica(s, t) }
    func linea() async -> LineaScena { await dentro.linea() }
    func conti(_ ids: [String]?) async -> ContiScena {
        var c = await dentro.conti(ids)
        if let x = await dentro.scena, let i = dove(x) { if let k = c.immagini.firstIndex(where: { $0.id == i }) { c.immagini[k].ok = false; c.immagini[k].eventoOk = false } else { c.immagini.append(ContiScena.Conto(id: i, copertura: 0.5, minimo: 0.25, coperturaOk: true, eventoOk: false, nera: false, righello: nil, ok: false)) } }
        return c
    }
    func ferma(_ id: String, lato: Int) async -> FermaScena { await dentro.ferma(id, lato: lato) }
    func libera() async { await dentro.libera() }
}
