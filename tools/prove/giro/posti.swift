import Foundation

// I posti dietro alle figure (Posto.swift, Fondali.swift): controlli, scelta dal testo del modello, disegno, giudizio, salvataggio. Modello, disegnatore, Vision, distanze e occhio sono finti: le immagini sono conti, non disegni dell'AI.

/// Un PNG o JPEG finto: solo le misure, che e' quello che i controlli leggono.
func pngFinto(_ w: Int, _ h: Int) -> Data { func b(_ n: Int) -> [UInt8] { [UInt8(n >> 24 & 255), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)] }; return Data([0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82] + b(w) + b(h) + [8, 0, 0, 0, 0, 0, 0, 0, 0]) }
func jpegFinto(_ w: Int, _ h: Int, _ segno: UInt8 = 0, peso: Int = 40) -> Data { Data([0xFF, 0xD8, 0xFF, 0xC0, 0, 17, 8, UInt8(h >> 8), UInt8(h & 255), UInt8(w >> 8), UInt8(w & 255), 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1, segno] + [UInt8](repeating: 7, count: peso)) }

/// Un fondale fatto coi conti: cielo sfumato, terreno con un po' di grana, orizzonte a `o`, luce a destra o a sinistra.
func paesaggio(o: Double = 0.45, destra: Bool = true, _ f: (Int, Int, [Double]) -> [Double] = { $2 }) -> [UInt8] {
    let W = Fondali.Visto.w, H = Fondali.Visto.h
    var out: [UInt8] = []
    for y in 0..<H { for x in 0..<W {
        let v = Double(y) / Double(H), u = Double(x) / Double(W), l = (destra ? u : 1 - u) * 30, g = Double((x * 7 + y * 13) % 11)
        let c: [Double] = v < o ? [60 + 140 * v / o + l, 120 + 90 * v / o + l, 215 + l / 2] : [205 - 70 * (v - o) + g, 160 - 60 * (v - o) + g, 90 - 40 * (v - o) + g]
        out += f(x, y, c).map { UInt8(max(0, min(255, $0))) }
    } }
    return out
}
/// Le distanze dello stesso paesaggio: vicino in basso, lontano dall'orizzonte in su.
func distanza(o: Double = 0.45, w: Int = 60, h: Int = 90) -> Fondali.Distanza {
    var g: [UInt8] = []
    for y in 0..<h { for _ in 0..<w { let v = Double(y) / Double(h); g.append(v < o ? 3 : UInt8(3 + 250 * (v - o) / (1 - o))) } }
    return .init(png: pngFinto(w, h), grigi: g, w: w, h: h)
}

func provaPosti() async {
    typealias F = Fondali
    let buono = F.Visto(jpeg: jpegFinto(448, 672), rgb: paesaggio())
    let vecchia = try! JSONDecoder().decode(Scena.self, from: file("esempio-finestrino.scena.json")), nomi = vecchia.atti.map(\.id)

    // le tabelle: ogni combinazione e' valida e passa lo schema della pagina
    let cartone = "Modern 3D animated movie look, real structure with gently rounded edges, smooth painted materials, bright cheerful colors"
    var guaste: [String] = []
    for t in Posto.Tipo.allCases { for o in Posto.Ora.allCases { for m in Posto.Materia.allCases {
        let p = Posto(t, o, m); if !p.guasti.isEmpty { guaste.append("\(t) \(o) \(m): \(p.guasti)") }
        var s = vecchia; s.posti = ["P1": p]; for a in s.atti.indices { s.atti[a].posto = "P1" }
        if let e = controllo.forma(s) { guaste.append("\(t) \(o) \(m): \(e.messaggio)") }
        let x = F.testo(p)
        if !x.contains(cartone) { guaste.append("stile: " + x) }
        if FiguraGenerata.vietata(x) || x.range(of: #"\b(?:no|without|text|letters?|people)\b"#, options: .regularExpression) != nil || x.count > 700 { guaste.append(x) }
    } } }
    ok("stile: il cartone leggero e' solo dei posti, le figure restano come prima", FiguraGenerata.stile.hasPrefix("Polished 3D render, smooth detailed materials, rich natural colors, plain blank"))
    ok("posti: tutti quelli della tabella sono validi, per noi, per lo schema e per chi disegna", guaste.isEmpty, "\(guaste.prefix(3))")

    // dati storti
    let pieno = F.con(Posto(.terra, .tramonto, .sabbia, dice: "il deserto", inglese: "desert quarry"), buono, distanza(), orizzonte: 0.45)
    ok("fondale: immagine, distanze, provenienza e orizzonte insieme", pieno.guasti.isEmpty && pieno.generata == true && pieno.immagine != nil && pieno.profondita != nil && pieno.orizzonte == 0.45, "\(pieno.guasti)")
    ok("fondale: i colori vengono dall'immagine", pieno.colori != Posto(.terra, .tramonto, .sabbia).colori && pieno.colori.alto.hasSuffix("e0") == false && pieno.colori.terra > "#a00000", "\(pieno.colori)")
    ok("fondale: la luce viene dalla parte piu' chiara", pieno.luce.az > 0 && F.con(Posto(.terra), F.Visto(jpeg: jpegFinto(448, 672), rgb: paesaggio(destra: false)), nil, orizzonte: 0.45).luce.az < 0)
    func rotto(_ f: (inout Posto) -> Void) -> Posto { var p = pieno; f(&p); return p }
    let rotti: [(String, Posto)] = [("PNG al posto del JPEG", rotto { $0.immagine = "data:image/png;base64," + pngFinto(448, 672).base64EncodedString() }), ("quadrata", rotto { $0.immagine = "data:image/jpeg;base64," + jpegFinto(512, 512).base64EncodedString() }),
        ("troppo pesante", rotto { $0.immagine = "data:image/jpeg;base64," + jpegFinto(448, 672, peso: 310_000).base64EncodedString() }), ("non si legge", rotto { $0.immagine = "data:image/jpeg;base64,AAAA" }), ("indirizzo", rotto { $0.immagine = "https://esempio.it/a.jpg" }),
        ("senza provenienza", rotto { $0.generata = nil }), ("senza inglese", rotto { $0.inglese = nil }), ("orizzonte fuori", rotto { $0.orizzonte = 0.9 })]
    for (n, p) in rotti { ok("fondale \(n): si toglie l'immagine, il posto resta", !p.guasti.isEmpty && p.sano.map { $0.immagine == nil && $0.profondita == nil && $0.generata == nil && $0.guasti.isEmpty && $0.dice == "il deserto" } == true, "\(p.guasti)") }
    ok("distanze di un'altra misura: si tolgono solo loro", rotto { $0.profondita = "data:image/png;base64," + pngFinto(90, 90).base64EncodedString() }.sano.map { $0.immagine != nil && $0.profondita == nil } == true)
    ok("colore o luce storti: il posto non si salva", rotto { $0.colori.alto = "rosso" }.sano == nil && rotto { $0.luce.forza = 9 }.sano == nil && rotto { $0.luce.az = .nan }.sano == nil)

    // la scena coi posti
    let P = PostiVideo(voci: ["P1": pieno, "P2": Posto(.acqua), "P3": Posto(.stanza)], atti: [nomi[0]: "P1", nomi[1]: "P2"]), s = vecchia.con(P)
    ok("scena: ogni atto ha un posto, chi manca prende quello prima, i posti non usati non viaggiano", s.atti.allSatisfy { $0.posto != nil } && s.atti.last?.posto == "P2" && Set(s.posti!.keys) == ["P1", "P2"] && s.guastiPosti.isEmpty, "\(s.atti.map(\.posto))")
    ok("scena: rimessi due volte e' uguale, tolti torna quella di prima", s.con(P) == s && s.senzaPosti == vecchia)
    ok("scena: coi posti passa controllo e schema", controllo.controlla(s).filter(\.blocca).isEmpty && controllo.forma(s) == nil, "\(controllo.controlla(s).filter(\.blocca).prefix(2)) \(controllo.forma(s) as Any)")
    if let j = try? SchemaJSON.leggi(s.json()), let k = controllo.schemaScena { let e = SchemaJSON.errori(j, k); ok("scena: anche con le immagini dentro passa lo schema della pagina", e.isEmpty, "\(e.prefix(2))") }
    func codici(_ f: (inout Scena) -> Void) -> Set<String> { var x = s; f(&x); return Set(controllo.controlla(x).filter(\.blocca).map(\.codice)) }
    ok("scena: posto che non c'e', mai usato, nome storto o senza elenco: posto_non_valido", [codici { $0.atti[0].posto = "P3" }, codici { $0.posti!["P3"] = Posto(.stanza) }, codici { $0.posti!["casa"] = Posto(.stanza); $0.atti[0].posto = "casa" }, codici { $0.posti = nil }, codici { $0.posti!["P1"] = rotti[0].1 }].allSatisfy { $0 == ["posto_non_valido"] })
    ok("scena vecchia: senza posti resta senza, e non cambia di un byte", vecchia.con(nil) == vecchia && vecchia.guastiPosti.isEmpty && String(decoding: try! vecchia.json(), as: UTF8.self).contains("post") == String(decoding: file("esempio-finestrino.scena.json"), as: UTF8.self).contains("post"))
    ok("posti tutti rotti: la scena resta senza", vecchia.con(.init(voci: ["P1": rotto { $0.colori.alto = "x" }], atti: [nomi[0]: "P1"])) == vecchia && vecchia.con(.init(voci: [:], atti: [:])) == vecchia)

    // salvataggio: una volta sola nel lavoro, intera nella scena; chi la riscrive non la perde
    do {
        let dir = try CartellaGiro(FileManager.default.temporaryDirectory.appendingPathComponent("posti-\(UUID().uuidString)")); defer { try? FileManager.default.removeItem(at: dir.url) }
        var l = Giro.Lavoro(id: "x", seme: 1, domanda: "Perche'?", fonti: []); l.scena = vecchia
        try dir.salva(l); let prima = try Data(contentsOf: dir.file("lavoro.json"))
        ok("lavoro vecchio: si apre e si riscrive uguale", dir.lavoro?.posti == nil && dir.lavoro?.scena == vecchia && !String(decoding: prima, as: UTF8.self).contains("\"posti\""))
        l.posti = P; try dir.salva(l)
        let testo = String(decoding: try Data(contentsOf: dir.file("lavoro.json")), as: UTF8.self), suo = dir.leggi(Scena.self, "scena.json")
        ok("salvato: la scena scritta ha i posti anche se chi l'ha rifatta li aveva persi", suo == s && dir.lavoro?.scena == s && dir.lavoro?.posti == P)
        ok("salvato: nel lavoro l'immagine sta una volta sola", testo.components(separatedBy: pieno.immagine!).count == 2)
        // un campo di un'altra versione, un posto illeggibile: il resto del video non si perde
        var J = try JSONSerialization.jsonObject(with: Data(testo.utf8)) as! [String: Any], q = J["posti"] as! [String: Any], voci = q["voci"] as! [String: Any]
        voci["P2"] = ["tipo": "vulcano"]; q["voci"] = voci; J["posti"] = q; try dir.scrivi(JSONSerialization.data(withJSONObject: J), "lavoro.json")
        ok("un posto illeggibile: si perde solo lui", dir.lavoro.map { $0.posti?.voci["P2"] == nil && $0.posti?.voci["P1"] != nil && $0.scena?.atti.allSatisfy { $0.posto == "P1" } == true } == true)
        J["posti"] = "boh"; try dir.scrivi(JSONSerialization.data(withJSONObject: J), "lavoro.json")
        ok("i posti rovinati del tutto: il lavoro si apre lo stesso", dir.lavoro?.scena == vecchia, "\(dir.lavoro?.scena?.atti.map(\.posto) as Any)")
    } catch { ok("salvataggio dei posti", false, "\(error)") }

    // la risposta del modello
    var quattro = vecchia; quattro.atti = (1...4).map { .init(id: "A\($0)", causa: "", continua: false, frasi: [.init(id: "F\($0)", testo: ["Le onde del mare e una nave", "Una cosa", "Il nettare dei fiori", "La fine"][$0 - 1], detto: "")]) }
    func leggi(_ r: String, _ cose: [String] = []) -> (posti: PostiVideo, cosa: [String], scritti: Int) { Giro.leggiPosti(r, quattro, domanda: "Come nasce?", cose: cose) }
    let bene = leggi("**A1** | terra | tramonto | sabbia | Desert Pyramid Construction Site | il deserto con la cava\nA2 | terra | tramonto | sabbia | desert construction site | il deserto\n- A3 | acqua | giorno | acqua | wide river | il fiume.\nA4 | terra | giorno | sabbia | desert | il deserto\nCOSA: Great Pyramid")
    ok("modello: letto, la cosa spiegata esce dal nome, i vicini uguali stanno insieme, si finisce dove si comincia", bene.scritti == 4 && bene.posti.atti == ["A1": "P1", "A2": "P1", "A3": "P2", "A4": "P1"] && bene.posti.voci["P1"]?.inglese == "desert construction site" && bene.posti.voci["P1"]?.dice == "il deserto con la cava" && bene.cosa == ["great pyramid"], "\(bene)")
    let mossi = leggi("A1 | giorno | nessuna | cielo | bright sky with clouds | cielo\nA2 | cosmo | notte | nessuna | deep space with stars\nA3 | stanza | giorno | legno | una stanza di legno\nA4 | stanza | giorno | legno | wooden attic with round windows | una soffitta di legno")
    ok("modello: campi scambiati, uno mancante, l'esempio ricopiato", mossi.scritti == 3 && mossi.posti.voci["P1"]?.tipo == .cielo && mossi.posti.voci["P1"]?.inglese == "bright sky with clouds" && mossi.posti.voci["P2"]?.tipo == .spazio && mossi.posti.voci["P3"]?.inglese == Posto.nomeInglese(.stanza, .legno) && mossi.posti.voci["P3"]?.dice == "una stanza di legno", "\(mossi)")
    ok("modello: l'esempio ricopiato dappertutto non e' una scelta", leggi((1...4).map { "A\($0) | stanza | giorno | legno | wooden attic with round windows | una soffitta di legno" }.joined(separator: "\n") + "\nCOSA: treno a vapore = steam train").posti == leggi("").posti)
    let storto = leggi("A1 | stanza | giorno | metallo | wooden kitchen with fridge | una cucina con frigorifero\nA2 | stanza | giorno | legno | una stanza con muri di legno | una stanza con muri di legno\nA3 | stanza | giorno | legno | wooden kitchen | cucina\nA4 | stanza | giorno | legno | wooden kitchen | cucina\nCOSA: come funziona un frigorifero")
    ok("modello: la cosa dopo il with, l'inglese in italiano, il suolo inventato, la domanda al posto del nome", storto.posti.voci["P1"]?.inglese == "wooden kitchen" && storto.posti.voci["P1"]?.dice == "una cucina" && storto.cosa.isEmpty && !storto.posti.voci.values.contains { $0.inglese?.contains("una") == true }, "\(storto)")
    let casa = Giro.raccogli([.terra, .terra, .acqua, .acqua, .acqua, .acqua].map { Posto($0) }, (1...6).map { "A\($0)" })
    let copiato = leggi("A1 | stanza | giorno | legno | wooden attic with round windows | una soffitta di legno\nA2 | dentro | giorno | nessuna | living tissue with vessels | dentro il corpo\nA3 | dentro | giorno | nessuna | living tissue with vessels | dentro il corpo")
    ok("modello: la riga ricopiata prende il posto del vicino", copiato.posti.voci.count == 1 && copiato.posti.voci["P1"]?.tipo == .dentro, "\(copiato.posti.atti)")
    ok("si comincia dove la cosa sta di piu'", casa.voci.count == 1 && casa.voci["P1"]?.tipo == .acqua, "\(casa.atti)")
    ok("modello: un nome inglese che somiglia all'italiano passa", leggi((1...4).map { "A\($0) | acqua | giorno | nessuna | calm ocean surface with gentle waves | il mare calmo" }.joined(separator: "\n")).posti.voci["P1"]?.inglese == "calm ocean surface with gentle waves")
    ok("nome dopo l'uguale", leggi("COSA: sottomarino = submarine").cosa == ["submarine"])
    let vuoto = leggi("")
    ok("modello muto: decidono le frasi, chi non dice abbastanza sta nel posto del video", vuoto.scritti == 0 && vuoto.posti.voci["P1"]?.tipo == .acqua && vuoto.posti.atti["A2"] == "P1" && vuoto.posti.atti["A3"] == "P2" && vuoto.posti.voci["P2"]?.materia == .erba && vuoto.posti.atti["A4"] == "P1", "\(vuoto.posti)")
    ok("modello fuori strada: scuse, elenchi e tabelle storte non rompono niente", ["Mi dispiace, non posso.", "A1 A2 A3", "A9 | terra | giorno | erba | x | y", "| | | | |\n|||", "A1 | vulcano | mezzanotte | lava | ??? | ???", String(repeating: "A1 | terra |", count: 400)].allSatisfy { r in let x = leggi(r).posti; return Set(x.atti.keys) == ["A1", "A2", "A3", "A4"] && (1...3).contains(x.voci.count) && x.voci.values.allSatisfy { $0.guasti.isEmpty } && x.atti.values.allSatisfy { x.voci[$0] != nil } })
    // il posto non contraddice il racconto, e il nome non contraddice il tipo
    func acqua(_ testi: [String], _ t: [String]) -> [String] { var s = quattro; for i in 0..<4 { s.atti[i].frasi[0].testo = testi[i] }; let r = Giro.leggiPosti(t.enumerated().map { "A\($0 + 1) | \($1) | giorno | nessuna | \($1 == "acqua" ? "open blue sea" : "deep blue seabed") | il mare" }.joined(separator: "\n"), s, domanda: "Come?", cose: []).posti; return (1...4).map { r.voci[r.atti["A\($0)"]!]!.tipo.rawValue } }
    let giu = ["In superficie galleggia.", "Scende a 300 metri di profondità.", "L'elica spinge l'acqua indietro sotto la superficie.", "Poi riemerge."], tt = ["acqua", "sottacqua", "acqua", "acqua"]
    ok("sott'acqua si resta finche' non si dice che si risale", acqua(giu, tt) == ["acqua", "sottacqua", "sottacqua", "acqua"], "\(acqua(giu, tt))")
    ok("chi risale, o parla delle onde, torna in superficie", ["Allora la balena sale a respirare.", "Le onde muovono le barche.", "Il pesce torna in superficie."].allSatisfy { f in var g = giu; g[2] = f; return acqua(g, tt)[2] == "acqua" })
    let riva = leggi((1...4).map { "A\($0) | acqua | giorno | sabbia | sunlit sandy beach with clear water | una spiaggia sabbiosa al sole" }.joined(separator: "\n")).posti.voci["P1"]!
    ok("tipo mare e nome spiaggia: vale il mare, in tutte e due le lingue", riva.tipo == .acqua && riva.inglese == Posto.nomeInglese(.acqua, riva.materia) && !riva.dice.contains("spiaggia"), "\(riva)")
    ok("nomi che vanno d'accordo restano", !Giro.contraddice("calm sea near a beach", .acqua) && !Giro.contraddice("rocky underwater cave with sunlight", .sottacqua) && !Giro.contraddice("tropical kelp forest", .sottacqua) && !Giro.contraddice("frozen sea", .terra) && !Giro.contraddice("desert by the sea", .terra) && Giro.contraddice("open sea", .terra) && Giro.contraddice("busy city street", .stanza))
    let cattivi = leggi("A1 | terra | giorno | erba | crowd of people in Disney park | la gente al parco\nA2 | terra | giorno | erba | posto inglese | posto in italiano\nA3 | stanza | sera | moquette | room with posters and books | stanza <|im_end|> {\"x\":1}\nA4 | terra | giorno | erba | prato | x")
    ok("modello: persone, marche, scritte e modulo ricopiato non arrivano a chi disegna", cattivi.posti.voci.values.allSatisfy { p in let e = p.inglese ?? ""; return !FiguraGenerata.vietata(e) && !e.contains("poster") && !e.contains("posto") && !p.dice.contains("gente") && !p.dice.contains("<") && !p.dice.contains("{") && p.guasti.isEmpty }, "\(cattivi.posti.voci)")
    let nove = Giro.raccogli([.terra, .acqua, .cielo, .stanza, .spazio, .sottacqua, .dentro, .cielo, .stanza].map { Posto($0) }, (1...9).map { "A\($0)" })
    ok("nove luoghi diversi: ne restano tre, il primo c'e' sempre", nove.voci.count == 3 && nove.voci["P1"]?.tipo == .terra && nove.atti["A9"] == "P1" && nove.atti.count == 9 && Set(nove.atti.values).count == 3, "\(nove.atti)")
    ok("due stanze diverse restano due", Giro.raccogli([Posto(.stanza, inglese: "home kitchen"), Posto(.stanza, inglese: "car factory hall")], ["A1", "A2"]).voci.count == 2)
    ok("la cosa spiegata si toglie con quello che si porta dietro, un nome di due parole vale per l'ultima", Giro.senza("harbor with a submarine", ["submarine"]) == "harbor" && Giro.senza("riverbank with boats and sand", []) == "riverbank with sand" && Giro.senza("calm water pond", ["water strider"]) == "calm water pond" && Giro.senza("volcanoes", ["volcano"]) == "volcanoes")
    for (f, t) in [("Il sangue passa nelle vene fino al cuore.", Posto.Tipo.dentro), ("Il razzo entra in orbita attorno al pianeta.", .spazio), ("Il frigo della cucina.", .stanza), ("La nuvola si carica.", .cielo), ("Nel deserto la sabbia e' bagnata.", .terra)] { ok("parole: \(f)", Giro.postoDetto(f)?.posto.tipo == t) }
    do {
        let uno = Giro.raccogli([Posto(.cielo, inglese: "clear blue sky")], ["A1"])
        let t = Giro.accorda(uno, detto: "Come nasce un fulmine?", catalogo: ["una nuvola sopra il mare"]).voci["P1"]!
        ok("temporale: chi sta sopra il mare ha il mare, mosso", t.tipo == .acqua && t.inglese == "stormy open sea")
        ok("senza temporale e senza catalogo il cielo resta com'era", Giro.accorda(uno, detto: "Come vola un aereo?", catalogo: []) == uno)
        let casa = Giro.raccogli([Posto(.stanza, inglese: "home kitchen")], ["A1"])
        ok("una stanza non prende il temporale", Giro.accorda(casa, detto: "Il tuono si sente in casa.", catalogo: ["una nuvola sopra il mare"]) == casa)
    }
    ok("parole: se le frasi non dicono dove, non si inventa", Giro.postoDetto("I prezzi salgono quando ci sono troppi soldi.") == nil)

    // il giudizio
    let terra = Posto(.terra)
    func g(_ rgb: [UInt8], _ p: Posto = Posto(.terra), cosa: [String] = [], _ f: (inout F.Visto) -> Void = { _ in }) -> F.Difetto? { var v = F.Visto(jpeg: jpegFinto(448, 672), rgb: rgb); f(&v); return F.difetto(v, p, cosa: cosa) }
    ok("giudizio: un paesaggio va bene", g(paesaggio()) == nil && g(paesaggio(o: 0.3), Posto(.acqua)) == nil, "\(g(paesaggio()) as Any)")
    var caso = CasoFinto(7)
    ok("giudizio: vuoto, bianco, rumore", g(paesaggio { _, _, _ in [90, 140, 200] }) == .piatto && g(paesaggio { x, y, c in hypot(Double(x - 48), Double(y - 72)) < 30 ? c : [252, 252, 252] }) == .bianco && g(paesaggio { _, _, _ in (0..<3).map { _ in caso.numero() } }) == .pasticcio && g([]) == .illeggibile, "\([g(paesaggio { _, _, _ in [90, 140, 200] }), g(paesaggio { _, _, _ in (0..<3).map { _ in caso.numero() } })])")
    ok("giudizio: la neve chiara non e' il fondo bianco", g(paesaggio { x, y, c in y > 70 ? [236 + Double(x % 9), 240, 248] : c }, Posto(.terra, .giorno, .neve)) == nil)
    ok("giudizio: persone, volti, scritte", g(paesaggio()) { $0.persone = 1 } == .gente && g(paesaggio()) { $0.volti = 1 } == .gente && g(paesaggio()) { $0.testo = 0.05 } == .scritte && g(paesaggio()) { $0.testo = 0.01 } == nil)
    ok("giudizio: la cosa spiegata due volte no, una nuvola in cielo si'", g(paesaggio(), cosa: ["great pyramid"]) { $0.etichette = ["pyramid": 0.7] } == .protagonista("great pyramid") && g(paesaggio(), cosa: ["great pyramid"]) { $0.etichette = ["pyramid": 0.2] } == nil && g(paesaggio(), cosa: ["storm cloud"]) { $0.etichette = ["cloud": 0.9] } == nil)
    ok("occhio: no, il paesaggio e i discorsi non bocciano; un'auto e la cosa si'", ["NO", "No.", "", "None", "a mountain", "Yes, a large tree", "There is a wide empty desert with golden light and hills"].allSatisfy { F.davanti($0, cosa: ["submarine"]) == nil } && F.davanti("A red car.", cosa: []) == .davanti("red car") && F.davanti("Yes, a submarine", cosa: ["submarine"]) == .protagonista("submarine"))
    for d in [F.Difetto.gente, .scritte, .piatto, .bianco, .pasticcio, .orizzonte, .protagonista("x"), .davanti("x"), .illeggibile] { let p = Posto(.terra, .giorno, .sabbia, inglese: "old market square"), a = F.testo(p), b = F.testo(p, corregge: d); ok("correzione: \(d.dice), la descrizione cambia e resta in positivo", a != b && b.range(of: #"\b(?:no|without|people|person|text|blur\w*)\b"#, options: .regularExpression) == nil, b) }

    // l'orizzonte
    for o in [0.2, 0.42, 0.7] { ok("orizzonte a \(o): trovato dalle distanze", F.orizzonte(terra, buono, distanza(o: o)).riga.map { abs($0 - o) < 0.06 } == true, "\(F.orizzonte(terra, buono, distanza(o: o)))") }
    ok("orizzonte troppo in basso: non va", F.orizzonte(terra, buono, distanza(o: 0.85)) == .no)
    ok("orizzonte senza distanze: dal salto di colore", F.orizzonte(terra, buono, nil).riga.map { abs($0 - 0.45) < 0.03 } == true, "\(F.orizzonte(terra, buono, nil))")
    ok("orizzonte: se non si capisce, quello solito", F.orizzonte(terra, .init(jpeg: Data(), rgb: paesaggio { _, y, _ in [Double(y), Double(y), Double(y)] }), nil) == .si(0.42) && F.orizzonte(Posto(.cielo), buono, distanza(o: 0.85)) == .si(0.42) && F.riga([UInt8](repeating: 80, count: 5400), 60, 90) == nil)
    let uguali = [Float](repeating: 1, count: 100), scala = (0..<100).map { Float($0) }
    let niente = MappaProfondita.intera(uguali, 10, 10) == nil && MappaProfondita.intera([Float.nan] + uguali.dropFirst(), 10, 10) == nil
    let mappa = MappaProfondita.intera(scala, 10, 10) ?? []
    ok("distanze: numeri storti o tutto piatto, niente mappa", niente && mappa.count == 100 && mappa[0] < mappa[99] && mappa[99] == 255)

    // il giro intero, con pezzi finti
    final class Banco: @unchecked Sendable { var testi: [[String]] = [], semi: [UInt64] = [], note: [String] = [], occhiate = 0, salvati: [Giro.Lavoro] = [], domande = 0 }
    let B = Banco()
    struct Rotto: LocalizedError { var errorDescription: String? { "manca memoria" } }
    /// `esito`: per ogni giro e posto, che cosa esce.
    func banco(quanti: Int = 3, _ esito: @escaping @Sendable (_ giro: Int, _ i: Int) -> F.Visto?, occhio: @escaping @Sendable (Int) -> String? = { _ in "NO" }) -> F {
        B.testi = []; B.semi = []; B.note = []; B.occhiate = 0
        return F(disegna: { t, s in B.testi.append(t); B.semi.append(s); return t.indices.map { Data([UInt8(B.testi.count - 1), UInt8($0)]) } }, guarda: { d in esito(Int(d[0]), Int(d[1])) },
                 distanze: { $0.map { $0.isEmpty ? nil : distanza() } }, occhio: { j, _ in B.occhiate += 1; return j.indices.map { _ in occhio(B.occhiate - 1) } }, quanti: { quanti }, log: { B.note.append($0) })
    }
    let tre = PostiVideo(voci: ["P1": Posto(.terra), "P2": Posto(.acqua), "P3": Posto(.stanza)], atti: ["A1": "P1", "A2": "P2", "A3": "P2", "A4": "P3", "A5": "P1", "A6": "P1"])
    func quante(_ p: PostiVideo) -> [String] { p.voci.filter { $0.value.immagine != nil }.keys.sorted() }
    do {
        let bg = F.Visto(jpeg: jpegFinto(448, 672), rgb: paesaggio()), brutto = { var v = bg; v.persone = 1; return v }()
        var r = try await banco { _, _ in bg }.riempi(tre, cosa: [], seme: 5)
        ok("disegno: tre posti in un giro solo del Pittore, un'occhiata per tutti", quante(r) == ["P1", "P2", "P3"] && B.testi.count == 1 && B.testi[0].count == 3 && B.occhiate == 1 && r.disegnati == true && r.voci.values.allSatisfy { $0.guasti.isEmpty })
        r = try await banco { _, _ in bg }.riempi(r, cosa: [], seme: 5); ok("disegno: gia' fatto, non si rifa'", B.testi.isEmpty)
        r = try await banco(quanti: 2) { _, _ in bg }.riempi(tre, cosa: [], seme: 5); ok("due soli: i piu' usati", quante(r) == ["P1", "P2"] && r.disegnati == nil, "\(quante(r))")
        do {   // ancora caldo dopo una lunga attesa: il piu' usato, gli altri si dicono, e "Rifallo" fa solo quelli
            var h = banco { _, _ in bg }; h.quanti = { F.quanti(ancoraCaldo: true) }; h.saltato = { d, p in B.note.append("SALTATO \(d) \(p.rawValue)") }
            r = try await h.riempi(tre, cosa: [], seme: 5)
            ok("ancora caldo: solo il posto piu' usato, gli altri saltati col motivo", quante(r) == ["P1"] && r.disegnati == nil && B.note.filter { $0.hasPrefix("SALTATO") && $0.hasSuffix("caldo") }.count == 2, "\(quante(r)) \(B.note)")
            r = try await banco { _, _ in bg }.riempi(r, cosa: [], seme: 5)
            ok("rifatto a telefono fresco: si disegnano solo quelli che mancavano", quante(r).count == 3 && B.testi.map(\.count) == [2] && r.disegnati == true, "\(B.testi.map(\.count))")
            // si scalda mentre disegna: il Pittore ne torna di meno
            final class Fuoco: @unchecked Sendable { var caldo = false }; let C = Fuoco()
            h = banco { _, _ in bg }; h.quanti = { F.quanti(ancoraCaldo: C.caldo) }; h.disegna = { t, _ in C.caldo = true; B.testi.append(t); return [Data([0, 0])] }; h.saltato = { d, p in B.note.append("SALTATO \(d) \(p.rawValue)") }
            r = try await h.riempi(tre, cosa: [], seme: 5)
            ok("caldo a meta': quello fatto resta, gli altri non si ridisegnano", quante(r) == ["P1"] && B.testi.count == 1 && r.disegnati == nil && B.note.filter { $0.hasPrefix("SALTATO") }.count == 2, "\(quante(r)) \(B.testi.count) \(B.note)")
        }
        r = try await banco(quanti: 0) { _, _ in bg }.riempi(tre, cosa: [], seme: 5); ok("caldo: nessuno, i posti restano", quante(r).isEmpty && B.testi.isEmpty && r.voci.count == 3 && r.disegnati == nil)
        let freddo = F.quanti(ancoraCaldo: false), caldo = F.quanti(ancoraCaldo: true)
        ok("calore: tutti, mai nessuno", freddo == Posto.massimo && caldo == 1, "\(freddo) \(caldo)")
        do {   // si scalda mentre disegna: non si rifa' niente, quello venuto male lo fa il motore
            final class Fuoco: @unchecked Sendable { var caldo = false }; let C = Fuoco()
            var h = banco { _, i in C.caldo = true; return i == 1 ? brutto : bg }; h.quanti = { F.quanti(ancoraCaldo: C.caldo) }
            r = try await h.riempi(tre, cosa: [], seme: 5); ok("si scalda a meta': un giro solo, i buoni restano, gli altri al motore", B.testi.count == 1 && quante(r) == ["P1", "P3"] && r.voci.count == 3, "\(B.testi.count) \(quante(r))")
        }
        r = try await banco { k, i in k == 0 && i == 1 ? brutto : bg }.riempi(tre, cosa: [], seme: 5); ok("uno brutto: si rifa' solo lui, con un altro testo e un altro seme", quante(r).count == 3 && B.testi.count == 2 && B.testi[1].count == 1 && B.testi[1][0] != B.testi[0][1] && B.semi[0] != B.semi[1])
        r = try await banco { k, i in k == 1 || i == 1 ? brutto : bg }.riempi(tre, cosa: [], seme: 5); ok("brutto due volte: quello lo fa il motore, gli altri restano, e non si prova ancora", B.testi.count == 2 && quante(r) == ["P1", "P3"] && r.disegnati == true, "\(quante(r)) \(B.testi.map(\.count))")
        r = try await banco { _, _ in brutto }.riempi(tre, cosa: [], seme: 5); ok("tutti brutti: due giri e basta, nessuna immagine", B.testi.count == 2 && quante(r).isEmpty && r.voci.count == 3 && B.occhiate == 0)
        r = try await banco({ _, _ in bg }, occhio: { _ in "a red car" }).riempi(tre, cosa: [], seme: 5); ok("un'auto davanti: si rifa', la seconda volta si tiene", B.testi.count == 2 && quante(r).count == 3)
        r = try await banco({ _, _ in bg }, occhio: { _ in "a pyramid" }).riempi(tre, cosa: ["pyramid"], seme: 5); ok("la cosa spiegata nel fondale: mai", B.testi.count == 2 && quante(r).isEmpty)
        r = try await banco({ _, _ in bg }, occhio: { _ in nil }).riempi(tre, cosa: [], seme: 5); ok("l'occhio non risponde: valgono gli altri controlli", quante(r).count == 3 && B.testi.count == 1)
        r = try await banco { _, _ in nil }.riempi(tre, cosa: [], seme: 5); ok("disegni che non si leggono: lo fa il motore", quante(r).isEmpty && r.disegnati == true)
        var f = banco { _, _ in bg }; f.disegna = { _, _ in throw Rotto() }
        r = try await f.riempi(tre, cosa: [], seme: 5); ok("il disegnatore si rompe: i posti restano e lo si dice", quante(r).isEmpty && r.voci.count == 3 && B.note.contains { $0.contains("manca memoria") })
        f.disegna = { _, _ in [] }; r = try await f.riempi(tre, cosa: [], seme: 5); ok("il disegnatore ne da' di meno: nessun danno", quante(r).isEmpty)
        f.disegna = nil; r = try await f.riempi(tre, cosa: [], seme: 5); ok("senza disegnatore: i posti sono quelli scelti", r == tre)
        f.disegna = { _, _ in throw CancellationError() }
        do { _ = try await f.riempi(tre, cosa: [], seme: 5); ok("fermato: si ferma", false) } catch { ok("fermato: si ferma", error is CancellationError) }

        // il passo del giro: una domanda sola, salvato due volte, e ripreso non ricomincia
        var l = Giro.Lavoro(id: "x", seme: 3, domanda: "Perché il finestrino dell'aereo ha un buco?", fonti: []); l.scena = vecchia
        func giro(_ r: @escaping @Sendable () throws -> String) -> Giro { Giro(catalogo: catalogo, controllo: controllo, chiedi: { a, s, p, k in B.domande += 1; guard a == "Scenografo", k.temperatura == 0 else { throw Rotto() }; return try r() }) }
        B.domande = 0; B.salvati = []
        let risposta = vecchia.atti.map { "\($0.id) | cielo | giorno | nessuna | bright sky above clouds | sopra le nuvole" }.joined(separator: "\n") + "\nCOSA: airplane window"
        let x = try await giro { risposta }.conPosti(l, banco { _, _ in bg }) { B.salvati.append($0) }
        ok("giro: una domanda, i posti nella scena e nel lavoro, salvati prima e dopo il disegno", B.domande == 1 && B.salvati.count == 2 && B.salvati[0].posti?.voci["P1"]?.immagine == nil && x.scena?.posti?["P1"]?.immagine != nil && x.scena?.atti.allSatisfy { $0.posto == "P1" } == true && x.scena?.senzaPosti == vecchia && controllo.controlla(x.scena!).filter(\.blocca).isEmpty)
        let y = try await giro { risposta }.conPosti(B.salvati[0], banco { _, _ in bg }); ok("chiusa l'app a meta': si riprende dal disegno, senza richiedere", B.domande == 1 && y.scena == x.scena)
        let z = try await giro { throw Rotto() }.conPosti(l, banco { _, _ in bg }); ok("il modello si rompe: li sceglie il codice", z.posti?.voci.isEmpty == false && z.scena?.guastiPosti.isEmpty == true)
        do { _ = try await giro { throw CancellationError() }.conPosti(l, banco { _, _ in bg }); ok("giro fermato", false) } catch { ok("giro fermato", error is CancellationError) }
        // cambiare una figura dalla scheda non fa perdere i posti
        if case .success(let v) = Compilatore(catalogo, controllo: controllo).verificata(x.scena!) { ok("verificata: i posti restano", v.posti == x.scena?.posti && v.atti.map(\.posto) == x.scena?.atti.map(\.posto)) } else { ok("verificata coi posti", false) }
    } catch { ok("posti: il giro", false, "\(error)") }
}
/// Numeri a caso, sempre gli stessi.
struct CasoFinto { var s: UInt64; init(_ x: UInt64) { s = x }; mutating func numero() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 40 & 255) } }
