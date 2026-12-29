import Foundation

// Il modello sceglie, il codice copia: voci e paragrafi scelti per numero da un modello finto, con una rete finta.
private actor Chieste { var p: [String] = []; var u: [String] = []; func prompt(_ s: String) { p.append(s) }; func url(_ s: String) { u.append(s) } }
private let portanza = """
La portanza è la componente della forza aerodinamica perpendicolare alla corrente d'aria. È studiata da molto tempo.
== Spiegazione ==
L'ala spinge verso il basso l'aria che le passa intorno. Per reazione l'aria spinge l'ala verso l'alto, e questa spinta si chiama portanza. Più l'aereo va veloce, più la spinta cresce.
La pressione sopra l'ala è minore di quella sotto. Questa differenza di 1,5 punti tiene su l'aereo.
== Storia ==
Nel 1738 un trattato descrisse il moto dei fluidi in un tubo stretto e in uno largo per la prima volta.
== Note ==
Questo capoverso sta nelle note e non deve arrivare mai a chi scrive il testo.
"""
/// `risposte`: che cosa dice il modello, in ordine. `inglese`: solo la pagina in inglese spiega.
private func giroFonti(_ risposte: [String], tuoi: [FontiScelte.Paragrafo] = [], muta: Bool = false) async -> (FontiScelte.Esito?, Chieste) {
    let c = Chieste(), dir = FileManager.default.temporaryDirectory.appendingPathComponent("scelte-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let rete = ReteFonti(cassetto: Cassetto(dir), scarica: { q in
        let u = q.url!.absoluteString.removingPercentEncoding ?? "", en = u.contains("//en.")
        await c.url(u)
        if muta { throw URLError(.notConnectedToInternet) }
        func pag(_ t: String, _ e: String, _ i: Int, _ p: [String: String] = [:]) -> [String: Any] { ["title": t, "ns": 0, "index": i, "extract": e, "pageprops": p, "fullurl": "https://\(en ? "en" : "it").wikipedia.org/wiki/\(t)"] }
        let pagine: [[String: Any]] = u.contains("exintro") ? (en ? [pag("Lift (force)", "Lift is the force that holds an aircraft in the air when it moves forward.", 1)]
            : [pag("Volo Malaysia Airlines 370", "Il volo Malaysia Airlines 370 era un volo di linea scomparso nel nulla.", 1), pag("Portanza", "La portanza è la componente della forza aerodinamica perpendicolare alla corrente.", 2), pag("Ala", "Ala può riferirsi a molte cose diverse fra loro.", 3, ["disambiguation": ""]), pag("Aereo", "Un aereo è un velivolo con ali fisse e motore.", 4)])
            : [pag(en ? "Lift (force)" : "Portanza", en ? "The wing pushes the air down as it moves forward through it. As a reaction, the air pushes the wing up with 1,500 newtons. This push is called lift and it does not need a special shape." : portanza, 1)]
        return (200, ["content-type": "application/json"], try JSONSerialization.data(withJSONObject: ["query": ["pages": pagine]]))
    })
    actor Coda { var r: [String]; init(_ r: [String]) { self.r = r }; func prossima() -> String { r.isEmpty ? "?" : r.removeFirst() } }
    let coda = Coda(risposte)
    let e = try? await FontiScelte.cerca("Come fanno gli aerei a volare?", tuoi: tuoi, rete: rete, chiedi: { _, _, p, _ in await c.prompt(p); return await coda.prossima() })
    return (e, c)
}
private let ricercaBuona = "VOCI: Portanza; Ala\nCERCA: portanza ala\nTITLES: Lift (force); Wing\nSEARCH: lift wing"

func provaFontiScelte() async {
    let r = FontiScelte.ricerca("**VOCI:** portanza; Ala; Ala; Principio di Bernoulli.\nCERCA: perché un'ala sale\nTITLES: Lift (force)\nSEARCH: lift of a wing")
    ok("ricerca: titoli e parole", r.voci == ["Portanza", "Ala", "Principio di Bernoulli"] && r.titles == ["Lift (force)"] && r.search == "lift of a wing", "\(r)")
    ok("ricerca illeggibile: niente", FontiScelte.ricerca("Gli aerei volano grazie alla portanza.").vuota)
    ok("numeri: solo quelli dell'elenco, in ordine", FontiScelte.numeri("[3], 1, 9, 3", fra: 5, massimo: 3) == [3, 1] && FontiScelte.numeri("0", fra: 5, massimo: 3) == [] && FontiScelte.numeri("Nessuno.", fra: 5, massimo: 3) == [] && FontiScelte.numeri("la portanza", fra: 5, massimo: 3) == nil && FontiScelte.numeri("77", fra: 5, massimo: 3) == nil)
    for (t, i, via) in [("Volo Malaysia Airlines 370", "Il volo era un volo di linea.", true), ("Battaglia di Anghiari", "La battaglia fu combattuta fra due eserciti.", true), ("Aerei (film)", "Aerei è un film.", true), ("Daniel Bernoulli", "Daniel Bernoulli (Groninga, 8 febbraio 1700 – Basilea, 17 marzo 1782) è stato un matematico svizzero.", true),
                        ("Lista di uragani", "Questa è una lista.", true), ("Uragano Katrina", "L'uragano Katrina è stato uno dei più gravi.", true), ("Principio di Bernoulli", "In fluidodinamica il principio di Bernoulli descrive il fenomeno per cui la pressione cala.", false), ("Terremoto", "Un terremoto è una vibrazione del suolo.", false), ("Effetto Joule-Thomson", "L'effetto Joule-Thomson è un fenomeno.", false),
                        ("Eruzione vulcanica", "Un'eruzione è l'emissione di magma.", false), ("Goosebumps", "Goosebumps are the bumps on a person's skin.", false), ("Frozen", "Frozen is a 2013 American animated film.", true), ("Masha e Orso", "Masha e Orso è una serie animata russa.", true), ("Episodi di Masha e Orso", "Questa pagina contiene gli episodi.", true), ("Vanni (nome)", "Vanni è un nome proprio.", true), ("Orso bruno", "L'orso bruno è un mammifero.", false)] { ok("voce \(via ? "scartata" : "tenuta"): \(t)", FontiScelte.scarta(t, i) == via) }
    let p = FontiScelte.paragrafi(portanza, voce: "Portanza", url: "u", lingua: "it")
    ok("paragrafi interi, col capitolo e senza le note", p.count == 3 && p[1].capitolo == "Spiegazione" && p[1].frasi.count == 5 && !p.contains { $0.testo.contains("note e non deve") }, "\(p.map { ($0.capitolo, $0.frasi.count) })")
    let (a, c) = await giroFonti([ricercaBuona, "1", "2", "3"])
    guard case .trovate(let f)? = a else { return ok("sceglie e copia", false, "\(String(describing: a))") }
    let chieste = await c.p
    ok("arrivano paragrafi interi, in ordine, copiati dalla pagina", f.contains { $0.text == "Per reazione l'aria spinge l'ala verso l'alto, e questa spinta si chiama portanza." } && f.allSatisfy { portanza.contains($0.text) } && f.map(\.index) == Array(0..<f.count), "\(f.map(\.text))")
    ok("cinque chiamate corte", chieste.count == 5 && chieste.allSatisfy { $0.count < 6500 }, "\(chieste.map(\.count))")
    ok("al modello non arrivano incidenti e disambigue", !chieste[1].contains("Malaysia") && !chieste[1].contains("riferirsi") && chieste[1].contains("[1] Portanza"), chieste[1])
    ok("quello che scrive il modello non diventa mai una fonte", !f.contains { $0.text.contains("Bernoulli") })
    // in italiano nessuno risponde (nemmeno "Aereo", la pagina della cosa, letta dopo quella scelta): secondo tentativo, poi l'inglese
    let e = await giroFonti([ricercaBuona, "1", "0", "0", ricercaBuona, "1", "1"]).0
    if case .trovate(let g)? = e { ok("secondo tentativo in inglese", g.count == 3 && g.allSatisfy { $0.da?.lingua == "en" && $0.url.contains("en.wikipedia") }, "\(g)") } else { ok("secondo tentativo in inglese", false, "\(String(describing: e))") }
    // i paragrafi scelti non dicono il motivo: la conferma li rifiuta e si cerca altrove
    let (co, cc) = await giroFonti([ricercaBuona, "1", "2", "0", "0", ricercaBuona, "1", "1", "2"])
    let ncc = await cc.p.count
    if case .trovate(let g)? = co { ok("conferma: rifiuta e cerca altrove", ncc == 10 && g.allSatisfy { $0.da?.lingua == "en" }, "\(ncc) \(g)") } else { ok("conferma: rifiuta e cerca altrove", false, "\(ncc) \(String(describing: co))") }
    // la conferma trova un numero, ma la controprova dice che non basta: si cerca altrove
    let (bo, bb) = await giroFonti([ricercaBuona, "1", "2", "3", "NO", "0", ricercaBuona, "1", "1", "2", "SÌ"])
    let nbb = await bb.p.count
    if case .trovate(let g)? = bo { ok("controprova: non basta, cerca altrove", nbb == 11 && g.allSatisfy { $0.da?.lingua == "en" }, "\(nbb) \(g)") } else { ok("controprova: non basta, cerca altrove", false, "\(nbb) \(String(describing: bo))") }
    let (z, cz) = await giroFonti([ricercaBuona, "1", "0", "0", ricercaBuona, "1", "0"])
    if case .nessuna(let l)? = z { ok("nessun paragrafo: lo dice, e invita a mandare una pagina", l.contains("Portanza") && FontiScelte.avviso("x", lette: l).contains("incolla qui il link o il testo")) } else { ok("nessun paragrafo: lo dice", false, "\(String(describing: z))") }
    let nz = await cz.p.count; ok("tre giri e poi basta, sotto il tetto", nz >= 7 && nz <= FontiScelte.massimoChiamate, "\(nz)")
    // il secondo giro cerca il meccanismo, con parole diverse; il tetto delle chiamate vale sempre
    let meccanismo = await cz.p.filter { $0.contains("IPOTESI:") }
    ok("secondo giro: il meccanismo", meccanismo.count == 1 && meccanismo[0].contains("Portanza"), "\(meccanismo.count)")
    let rm = FontiScelte.ricerca("IPOTESI: serve a perdere calore dalla lingua\nVOCI: Termoregolazione; Evaporazione\nCERCA: cane calore lingua\nCERCA2: evaporazione raffreddamento\nTITLES: Thermoregulation\nSEARCH: dog panting heat")
    ok("l'ipotesi non si tiene, le ricerche si'", rm.voci == ["Termoregolazione", "Evaporazione"] && rm.cerca == "cane calore lingua" && rm.cerca2 == "evaporazione raffreddamento" && rm.search == "dog panting heat", "\(rm)")
    ok("ricerca a gruppi: vale il primo", FontiScelte.ricerca("VOCI: Deserto\nCERCA: deserto freddo notte; calore specifico; irradianza\nCERCA2: irradianza; notte serena").cerca == "deserto freddo notte" && FontiScelte.ricerca("CERCA2: irradianza; notte serena").cerca2 == "notte serena" && FontiScelte.ricerca("CERCA: gelo; aria").cerca == "gelo aria")
    let ct0 = await giroFonti(Array(repeating: [ricercaBuona, "1", "2", "0"], count: 12).flatMap { $0 }).1.p.count
    ok("mai oltre il tetto", ct0 <= FontiScelte.massimoChiamate, "\(ct0)")
    // ogni pagina sembra buona e poi non regge mai: a dodici domande ci si ferma e si dice di mandare una pagina
    let (fermo, cf) = await giroFonti(Array(repeating: [ricercaBuona, "1", "2", "0", "0"], count: 12).flatMap { $0 }), nf = await cf.p.count
    if case .nessuna(let l)? = fermo { ok("al massimo sedici domande, poi l'avviso di sempre", FontiScelte.massimoChiamate == 16 && nf <= 16 && FontiScelte.avviso("x", lette: l).contains("incolla qui il link o il testo"), "\(nf)") } else { ok("al massimo sedici domande, poi l'avviso di sempre", false, "\(nf) \(String(describing: fermo))") }
    await provaSguardi()
    if case .nonRiuscita? = await giroFonti([ricercaBuona, "boh", ricercaBuona, "boh", "boh"]).0 { ok("risposte illeggibili: regole di prima", true) } else { ok("risposte illeggibili: regole di prima", false) }
    if case .nonRiuscita? = await giroFonti([ricercaBuona, ricercaBuona], muta: true).0 { ok("senza rete: regole di prima", true) } else { ok("senza rete: regole di prima", false) }
    ok("la pagina parla di quello che si chiede", FontiScelte.parlaDi(["dita", "raggrinziscono", "acqua"], "Le dita immerse a lungo in acqua cambiano aspetto.") && !FontiScelte.parlaDi(["dita", "raggrinziscono", "acqua"], "L'osmosi è la diffusione dell'acqua attraverso una membrana."))
    // quello che mandi tu viene per primo e non chiama la rete
    let tuo = FontiScelte.tuoi(testo: "L'aria che incontra l'ala viene deviata verso il basso. Per reazione l'ala riceve una spinta verso l'alto. Se l'aereo rallenta troppo, la spinta non basta e l'aereo scende", titolo: "Testo incollato da te", url: FonteMandata.incollato)
    let (t, ct) = await giroFonti(["1"], tuoi: tuo)
    let reti = await ct.u.count
    if case .trovate(let g)? = t { ok("il testo incollato vale come fonte", g.count == 3 && reti == 0 && g[0].da?.tipo == .utente, "\(g.map(\.text))") } else { ok("il testo incollato vale come fonte", false, "\(tuo)") }
    ok("si riconosce la fonte mandata", FonteMandata.riconosci("https://it.wikipedia.org/wiki/Portanza", link: 1) && FonteMandata.riconosci("prendi questa https://a.it/b", link: 1) && !FonteMandata.riconosci("fai un video come questo ma molto piu' corto e in inglese https://a.it/b", link: 1) && !FonteMandata.riconosci("fammi uno short sui gatti", link: 0) && FonteMandata.riconosci(String(repeating: "L'ala devia l'aria verso il basso e sale. ", count: 9), link: 0))
    ok("solo le domande", FontiScelte.adatta("Come fanno gli aerei a volare?") && !FontiScelte.adatta("Il Colosseo"))

    // fonti in inglese: numeri, nomi, negazioni e ipotesi li guarda il codice; il senso il Controllore
    func s(_ t: String) -> [SchedaFatto] { [SchedaFatto(id: "S1", soggetto: "x", proprieta: "x", citazione: t, sito: "https://en.wikipedia.org/wiki/X", titolo: "X", lingua: "en")] }
    func no(_ f: String, _ t: String) -> Bool { Inglese.problema(f, s(t), domanda: "Come fanno gli aerei a volare?") != nil }
    ok("inglese: numeri all'italiana", Inglese.numeri("It weighs 1,500 kg and 3.5 percent of two million.") == "It weighs 1.500 kg and 3,5 % of due milioni.", Inglese.numeri("It weighs 1,500 kg and 3.5 percent of two million."))
    ok("inglese: frase giusta", !no("L'ala spinge l'aria in basso con 1.500 newton.", "The wing pushes the air down with 1,500 newtons."))
    ok("inglese: numero, nome, negazione, ipotesi, sempre", no("L'ala spinge con 1.800 newton.", "The wing pushes with 1,500 newtons.") && no("L'ha capito Galileo guardando le ali.", "Newton understood it.") && no("L'ala non spinge l'aria.", "The wing pushes the air down.") && no("L'ala spinge l'aria in basso.", "The wing does not push the air.") && no("La forma causa la spinta.", "The shape may cause the push.") && no("L'ala spinge sempre l'aria.", "The wing pushes the air."))
    ok("inglese: senza numero di frase resta segnalata", Inglese.problema("L'ala spinge l'aria.", [], domanda: "x") != nil)
    let g = Giro(catalogo: catalogo, controllo: controllo, chiedi: { _, _, _, _ in "" })
    var l = Giro.Lavoro(id: "x", seme: 1, domanda: "Come fanno gli aerei a volare?", fonti: []); l.schede = s("The wing pushes the air down.")
    ok("inglese: parole lontane non bocciano, il numero si'", g.prova("L'ala manda l'aria verso il basso.", ["S1"], l).problema == nil && g.prova("L'ala manda 40 chili d'aria verso il basso.", ["S1"], l).problema != nil && g.prova("L'ala manda l'aria verso il basso.", [], l).problema != nil)
    // il Controllore le vede una alla volta, e se dice no la frase non passa
    let viste = Chieste()
    let h = Giro(catalogo: catalogo, controllo: controllo, chiedi: { a, _, p, _ in if a == "Controllore" { await viste.prompt(p); return p.contains("motore") ? "NO | la fonte non parla del motore" : "SI" }; return "" })
    l.frasi = ["Come fanno gli aerei a volare?", "L'ala manda verso il basso tutta quella aria che incontra mentre avanza.", "Il motore scalda l'aria sotto l'ala e la rende molto leggera.", "L'aria reagisce e manda l'ala verso l'alto con la stessa forza.", "Questa spinta regge il peso della macchina per tutto il viaggio nel cielo.", "Gli aerei volano perché l'aria spinta in basso regge le ali."].enumerated().map { .init(testo: $1, citate: $0 == 0 ? [] : ["S1"]) }
    l.schede = s("The wing pushes all the air it meets down, and the air pushes it up."); l.spiegazione = .init(risposta: "L'aria spinta in basso regge le ali.", mostra: [], anelli: [])
    try? await h.controllore(&l)
    let q = await viste.p
    ok("inglese: una frase alla volta al Controllore", q.count >= 4 && q.allSatisfy { $0.components(separatedBy: "Fonte:").count == 2 && $0.components(separatedBy: "Frase:").count == 2 }, "\(q.count)")
    ok("inglese: quella non confermata e' tolta o segnalata", !(l.frasi ?? []).contains { $0.testo.contains("motore") && $0.dubbio == nil }, "\(l.frasi ?? [])")
}

/// Guardare tante immagini aprendo il modello una volta sola: qui il giro delle domande, col modello finto.
private func provaSguardi() async {
    struct Rotta: Error {}
    let sette = (1...7).map { Sguardo(immagini: [URL(fileURLWithPath: "/I\($0).jpg")], domanda: "d\($0)", tetto: 90) }
    var viste: [String] = [], esiti: [String] = []
    let g = SguardoDiGruppo(sette)
    var r = try? await g.fai(ferma: { nil }, guarda: { viste.append($0.domanda); return "r" + $0.domanda }, ogni: { n, altra, t in esiti.append("\(n)\(altra)\(t)"); return nil })
    ok("sguardi: tutte, in ordine, una volta", r == nil && g.finito && viste == sette.map(\.domanda) && esiti.first == "0falserd1" && esiti.count == 7, "\(viste) \(esiti)")
    // iOS toglie la scheda grafica alla quarta: si riprende da quella, non dalla prima
    viste = []; let h = SguardoDiGruppo(sette); var rompi = true
    do { _ = try await h.fai(ferma: { nil }, guarda: { if $0.domanda == "d4", rompi { rompi = false; throw Rotta() }; viste.append($0.domanda); return "" }, ogni: { _, _, _ in nil }); ok("sguardi: l'errore esce", false) } catch { ok("sguardi: l'errore esce", error is Rotta && !h.finito) }
    r = try? await h.fai(ferma: { nil }, guarda: { viste.append($0.domanda); return "" }, ogni: { _, _, _ in nil })
    ok("sguardi: riprende da dove era", viste == sette.map(\.domanda), "\(viste)")
    // una seconda domanda sulla stessa immagine, e mai una terza
    viste = []; let k = SguardoDiGruppo(Array(sette.prefix(2)))
    _ = try? await k.fai(ferma: { nil }, guarda: { viste.append($0.domanda); return "" }, ogni: { n, _, _ in Sguardo(immagini: [], domanda: "ancora\(n)") })
    ok("sguardi: una seconda domanda sola", viste == ["d1", "ancora0", "d2", "ancora1"], "\(viste)")
    viste = []; let c = SguardoDiGruppo(sette)
    let p = try? await c.fai(ferma: { viste.count == 3 ? "il telefono e' caldo" : nil }, guarda: { viste.append($0.domanda); return "" }, ogni: { _, _, _ in nil })
    ok("sguardi: caldo o memoria, si ferma e dice perche'", p == .some("il telefono e' caldo") && viste.count == 3 && !c.finito, "\(viste)")
    let t = try? await SguardoDiGruppo(sette).fai(entro: -1, ferma: { nil }, guarda: { _ in "" }, ogni: { _, _, _ in nil })
    ok("sguardi: non tiene il turno per sempre", t?.isEmpty == false)
    let a = Task { () -> Int in
        var n = 0
        do { _ = try await SguardoDiGruppo(sette).fai(ferma: { nil }, guarda: { _ in n += 1; if n == 2 { withUnsafeCurrentTask { $0?.cancel() } }; return "" }, ogni: { _, _, _ in nil }) } catch { return error is CancellationError ? n : -1 }
        return -2
    }
    let n = await a.value; ok("sguardi: Annulla vale subito", n == 2, "\(n)")
    let u = URL(fileURLWithPath: "/m"), G = Occhio(nome: "4B", cartella: u, serve: 100, grande: true), P = Occhio(nome: "2B", cartella: u, serve: 50)
    ok("occhio: il grande solo se c'entra", Occhio.quale(grande: G, piccolo: P, liberi: 100) == G && Occhio.quale(grande: G, piccolo: P, liberi: 99) == P && Occhio.quale(grande: G, piccolo: P, liberi: 0) == P)
    ok("occhio: quello che c'e'", Occhio.quale(grande: G, piccolo: nil, liberi: 10) == G && Occhio.quale(grande: nil, piccolo: P, liberi: 10) == P && Occhio.quale(grande: nil, piccolo: nil, liberi: 1000) == nil)
}
