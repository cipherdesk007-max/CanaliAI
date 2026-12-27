import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// I componenti che l'AI si fa per i video, senza modello: accorgersi del buco, limiti, riuso, "mi serve".
func componentiFinti(_ banco: Banco) async {
    func G(_ s: String) -> GenereComponente? { Componenti.manca(s)?.genere }
    for (s, g) in [("Circa il 60% del corpo umano è fatto di acqua.", GenereComponente.percento), ("Il ghepardo corre a 110 km/h, l'uomo a 37.", .grafico), ("La temperatura dell'acqua passa da 20 a 100 gradi.", .crescita),
                   ("Prima il chicco si scalda, poi si gonfia, infine scoppia.", .sequenza), ("Il fulmine cade verso la casa.", .effetto), ("La luna gira intorno alla Terra.", .animazione), ("L'elefante pesa 6000 chili e il leone 190 chili.", .grafico)] { check(G(s) == g, "genere di \"\(s)\": \(String(describing: G(s)))") }
    for s in ["Perché il cielo è blu?", "La Rivoluzione comincia nel 1789.", "È una cosa importante.", "La pianta non cresce al buio.", "Nel 1912 affonda e nel 1985 la ritrovano."] { check(G(s) == nil || G(s) == .animazione && s.contains("affonda"), "niente per \"\(s)\": \(String(describing: G(s)))") }
    let b = Componenti.manca("Il ghepardo corre a 110 km/h, l'uomo a 37.", frase: "F2")!
    check(b.dati.json == #"{"nomi":["Ghepardo","Uomo"],"titolo":"Velocità","unita":"km/h","valori":[110,37]}"#, "dati \(b.dati.json)")
    check(Componenti.manca("Circa il 60 per cento del corpo umano è acqua.")?.titolo == "Corpo umano", "titolo del percento")
    check(Componenti.buchi([("F1", "La luna gira intorno alla Terra."), ("F2", "Il ghepardo corre a 110 km/h, l'uomo a 37."), ("F3", "Il 20% dell'aria è ossigeno.")]).map(\.frase) == ["F3", "F2"], "prima i numeri, al massimo due")
    check(Componenti.sistema.count < 2900, "istruzioni corte \(Componenti.sistema.count)")

    let buono = "// Grafico a barre.\nfunction disegna(p, t, d) { p.scritta(d.titolo, 540, 110, 84); const m = massimo(d.valori), l = 840 / d.valori.length; d.valori.forEach((v, i) => { const h = 700 * v / m * sali(t, 0, 0.9), x = 120 + i * l; p.rettangolo(x + 20, 1000 - h, l - 40, h, v === m ? '#ff5a1f' : '#9aa0a8', 20); p.scritta(d.nomi[i], x + l / 2, 1070, 52); p.scritta(formatta(v, 0) + ' ' + d.unita, x + l / 2, 940 - h, 52); }); }"
    let sordo = buono.replacingOccurrences(of: "d.valori", with: "[110, 37]").replacingOccurrences(of: "d.nomi", with: "['Ghepardo', 'Uomo']").replacingOccurrences(of: "d.titolo", with: "'Velocità'").replacingOccurrences(of: "d.unita", with: "'km/h'")
    let fondo = "// Sfondo.\nfunction disegna(p, t, d) { p.rettangolo(0, 0, 1080, 1200, '#222222'); p.scritta(d.titolo, 540, 110, 84); d.nomi.forEach((n, i) => p.scritta(n, 540, 500 + i * 10, 90)); p.cerchio(540, 200 + 500 * t, 200); }"
    func lab(_ c: [String]) -> (Laboratorio, Attore) { let m = Attore(c, banco); return (Laboratorio(scrivi: { _, p, _ in await m.rispondi(p) }, banco: banco), m) }
    let fra = Date().addingTimeInterval(900)
    let (L, m) = lab([js(fondo), js(buono)]), e = await Componenti.fai(b, lab: L, tenuti: [], entro: fra)
    guard case .fatto(let f) = e else { check(false, "grafico fatto: \(e)"); return }
    let chieste = await m.chieste
    check(chieste.count == 2 && chieste[1].contains("sopra l'altra") && chieste[1].contains("bordi del foglio"), "difetti detti al modello: \(chieste.last?.suffix(500) ?? "")")
    check(f.riusabile && f.nuovo && f.fotogrammi.count == Componenti.fotogrammi && f.programma.genere == "grafico", "fotogrammi \(f.fotogrammi.count), pesano \(f.fotogrammi.reduce(0) { $0 + $1.count })")
    if let d = ProcessInfo.processInfo.environment["FOTOGRAMMI"] { try? JSONEncoder().encode(f.fotogrammi).write(to: URL(fileURLWithPath: d)) }
    // tenuto: la volta dopo nessuna AI, dati nuovi
    let b2 = Componenti.manca("Il lupo pesa 40 chili, la volpe 6 chili e il gatto 4 chili.")!, (L2, m2) = lab(["niente"])
    if case .fatto(let g) = await Componenti.fai(b2, lab: L2, tenuti: [f.programma], entro: fra) { check(!g.nuovo && g.fotogrammi != f.fotogrammi, "riuso con dati nuovi") } else { check(false, "riuso") }
    var v = await m2.chieste.count; check(v == 0, "il riuso non accende l'AI")
    if case .fatto(let g) = await Componenti.fai(b, lab: lab([js(sordo)]).0, tenuti: [], entro: fra) { check(!g.riusabile, "numeri scritti nel codice: non si tiene") } else { check(false, "sordo") }
    // limiti: tre prove, il tempo, chi guarda dice no due volte
    let (L3, m3) = lab([js(fondo)])
    if case .no(_, let p) = await Componenti.fai(b, lab: L3, tenuti: [], entro: fra, diSerie: false) { v = await m3.chieste.count; check(v == Componenti.prove + 1 && p.count == 1, "si ferma dopo \(v) prove") } else { check(false, "non doveva riuscire") }
    let (L4, m4) = lab([js(buono)])
    if case .no = await Componenti.fai(b, lab: L4, tenuti: [], entro: Date().addingTimeInterval(-1), diSerie: false) { v = await m4.chieste.count; check(v == 0, "tempo finito: non comincia") } else { check(false, "tempo") }
    let (L5, m5) = lab([js(buono)])
    if case .no(_, let p) = await Componenti.fai(b, lab: L5, tenuti: [], entro: fra, diSerie: false, guarda: { _, _ in "2. pezzi storti" }) { v = await m5.chieste.count; check(v == 2 && p.count == 2, "chi guarda dice no due volte: \(p)") } else { check(false, "guarda") }
    if case .fatto = await Componenti.fai(b, lab: lab([js(buono)]).0, tenuti: [], entro: fra, guarda: { _, _ in throw URLError(.unknown) }) {} else { check(false, "se chi guarda non risponde vale lo stesso") }
    if case .no = await Componenti.fai(b, lab: lab([js(buono)]).0, tenuti: [], entro: fra, soloTenuti: true) {} else { check(false, "da solo non ne scrive") }

    // i quattro di serie: se il modello non ci riesce il disegno coi dati c'e' lo stesso, e passa gli stessi controlli
    for (i, t) in ["Il ghepardo corre a 110 km/h, il cavallo a 70 e l'uomo a 37.", "Nel forno la temperatura passa da 20 a 180 gradi.", "La batteria scende da 12,5 a 3 volt.", "Circa il 60 per cento del corpo umano è acqua.", "Prima il chicco si scalda, poi l'acqua diventa vapore, infine la buccia scoppia.", "L'elefante pesa 6000 chili e il leone 190 chili."].enumerated() {
        guard let x = Componenti.manca(t) else { check(false, "nessun buco: \(t)"); continue }
        guard case .fatto(let g) = await Componenti.fai(x, lab: lab(["non lo so fare"]).0, tenuti: [], entro: fra) else { check(false, "di serie: \(x.genere)"); continue }
        check(g.nuovo && g.riusabile && g.fotogrammi.count == Componenti.fotogrammi, "di serie \(x.genere)")
        if let d = ProcessInfo.processInfo.environment["FOTOGRAMMI"] { try? JSONEncoder().encode(g.fotogrammi).write(to: URL(fileURLWithPath: d + ".\(i).json")) }
        if let y = x.altri { if case .success = await lab(["no"]).0.usa(g.programma, dati: y) {} else { check(false, "di serie \(x.genere) con altri dati") } }
    }

    let s = Componenti.miServe(b, provato: ["un grafico"])
    check(s.hasPrefix("**Mi serve") && s.contains("Perche'") && s.contains("Ho gia' provato") && s.contains("fai senza"), "messaggio mi serve")
    for (t, r) in [("fai senza", Componenti.Risposta.senza), ("No", .senza), ("ti mando una foto", .foto), ("https://it.wikipedia.org/wiki/Leone.", .link(URL(string: "https://it.wikipedia.org/wiki/Leone")!))] { check(Componenti.leggi(t) == r, "risposta \(t)") }
    for t in ["fai uno short sui gatti", "http://a.it/x.jpg", "senza musica"] { check(Componenti.leggi(t) == nil, "non e' una risposta: \(t)") }
}

/// Dieci buchi veri col modello vero. Si salva tutto in `fuori` per guardarlo.
func componentiVeri(_ server: String, _ banco: Banco, _ fuori: String) async {
    @Sendable func ai(_ s: String?, _ p: Any, _ tetto: Int, _ caldo: Double) async throws -> String {
        struct R: Decodable { struct S: Decodable { struct M: Decodable { var content: String }; var message: M }; var choices: [S] }
        let corpo: [String: Any] = ["messages": (s.map { [["role": "system", "content": $0]] as [[String: Any]] } ?? []) + [["role": "user", "content": p]], "max_tokens": tetto, "temperature": caldo, "seed": 1, "cache_prompt": true, "chat_template_kwargs": ["enable_thinking": false]]
        return try JSONDecoder().decode(R.self, from: await manda(server + "/v1/chat/completions", JSONSerialization.data(withJSONObject: corpo), 3600)).choices[0].message.content
    }
    let frasi = ["Circa il 60 per cento del corpo umano è acqua.", "Il ghepardo corre a 110 km/h, il cavallo a 70 e l'uomo a 37.", "Nel forno la temperatura passa da 20 a 180 gradi.", "Prima il chicco si scalda, poi l'acqua diventa vapore, infine la buccia scoppia.",
                 "Le corde vocali vibrano centinaia di volte al secondo.", "Il fulmine cade verso il punto più alto.", "La luna gira intorno alla Terra in 27 giorni.", "L'acqua evapora dal mare e forma le nuvole.", "La calamita attira il ferro con il suo campo magnetico.", "Le radici assorbono l'acqua dal terreno e la foglia cresce."]
    let quali = ProcessInfo.processInfo.environment["QUALI"].map { $0.split(separator: ",").compactMap { Int($0) } } ?? Array(frasi.indices)
    var buoni = 0
    for i in quali {
        guard let b = Componenti.manca(frasi[i], frase: "F\(i)") else { print("\(i) NESSUN BUCO: \(frasi[i])"); continue }
        let da = Date(), L = Laboratorio(scrivi: { s, p, t in let x = try await ai(s, p, t, 0.3); try? x.write(toFile: "\(fuori)/\(i)-\(Int(Date().timeIntervalSince(da))).txt", atomically: true, encoding: .utf8); return x }, banco: banco)
        let e = await Componenti.fai(b, lab: L, tenuti: [], entro: da.addingTimeInterval(5400), guarda: { d, q in
            let r = try await ai(nil, [["type": "text", "text": q], ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + d.base64EncodedString()]]], 60, 0)
            try? d.write(to: URL(fileURLWithPath: "\(fuori)/\(i)-visto-\(Int(Date().timeIntervalSince(da))).jpg")); print("   \(i) guarda: \(r.replacingOccurrences(of: "\n", with: " "))"); return r
        }, passo: { print("   \(i) \($0)") })
        switch e {
        case .fatto(let f): buoni += 1; print("\(i) OK \(b.genere) \(b.titolo) correzioni \(f.programma.correzioni) riusabile \(f.riusabile) peso \(f.fotogrammi.reduce(0) { $0 + $1.count }) \(Int(Date().timeIntervalSince(da))) s")
            for k in [8, 18, 31] { try? Data(base64Encoded: String(f.fotogrammi[k].dropFirst(22)))?.write(to: URL(fileURLWithPath: "\(fuori)/\(i)-f\(k).png")) }
            try? f.programma.codice.write(toFile: "\(fuori)/\(i).js", atomically: true, encoding: .utf8); try? JSONEncoder().encode(f.fotogrammi).write(to: URL(fileURLWithPath: "\(fuori)/\(i).json"))
        case .no(_, let p): print("\(i) NO \(b.genere) \(p.joined(separator: "; ")) \(Int(Date().timeIntervalSince(da))) s")
        }
        fflush(stdout)
    }
    print("COMPONENTI VERI: \(buoni) su \(quali.count)")
}
