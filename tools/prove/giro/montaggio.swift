import Foundation

// I difetti visti nel video della piramide, come regole che valgono per tutti: attrezzi, secondo fatto, inquadrature, materiale (CoseInsieme, Montaggio, Materie, FiguraGenerata). La piramide e' solo un caso fra gli altri.
func provaMontaggio() async {
    // 1. gli attrezzi
    let ferri: [(String, [String])] = [
        ("Poi tagliano la pietra nella cava con scalpelli di rame e martelli.", ["scalpelli", "martelli"]), ("Il falegname taglia il legno con una sega.", ["sega"]), ("Gli astronomi osservano la Luna con un telescopio.", ["telescopio"]),
        ("Usano martelli e chiodi per montare il tetto.", ["martelli", "chiodi"]), ("Il cuoco taglia il pane con un coltello, un tagliere e un guanto.", ["coltello"]),
        ("Gli operai scavano la terra con le pale e i bambini guardano.", ["pale"]), ("Lavorano la pasta con le mani.", []), ("Tagliano la pietra con precisione.", []), ("Non tagliano la pietra con la sega.", []), ("Il granito arriva da lontano, con le barche lungo il Nilo.", []),
        ("Alla fine i gradoni vengono coperti con lastre di calcare bianco e liscio.", []), ("La casa con il tetto rosso è vecchia.", []), ("Per salire si usano delle rampe di terra e mattoni.", []), ("Con che cosa tagliano la pietra?", []),
    ]
    for (f, g) in ferri { let r = Giro.attrezzi(f).map { ScriptParser.fold($0.testa) }; ok("attrezzi: \(f)", r == g, "\(r)") }
    func insieme(_ f: String, _ cose: [String]) -> String { Giro.insieme(f) { n, _ in cose.first { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(n.testa)) } }.map { "\($0.passo.esito?.rawValue ?? "-") \($0.passo.a ?? "-") \(($0.passo.voci ?? []).joined(separator: "+"))" } ?? "niente" }
    ok("attrezzi: si vedono con quello che si lavora", insieme(ferri[0].0, ["pietra", "scalpelli", "martelli"]) == "attrezzi pietra scalpelli di rame+martelli", insieme(ferri[0].0, ["pietra", "scalpelli", "martelli"]))
    ok("attrezzi: se un disegno non viene restano gli altri", insieme(ferri[0].0, ["pietra", "martelli"]) == "attrezzi pietra martelli" && insieme(ferri[0].0, ["scalpelli", "martelli"]) == "attrezzi - scalpelli di rame+martelli" && insieme(ferri[0].0, ["martelli"]) == "niente", insieme(ferri[0].0, ["pietra", "martelli"]))

    // un attrezzo e' un attrezzo: parti del corpo, emozioni, luoghi, mezzi e ingredienti di un altro fatto no
    for f in ["Il castoro taglia gli alberi con i denti.", "Le formiche tagliano le foglie con le mandibole.", "Il ragno monta la tela con otto zampe.", "Il picchio batte il tronco con il becco.", "Lo squalo strappa la carne con i denti.", "Gli astronauti osservano la Terra con stupore.", "Il leone guarda la preda con fame.", "Il cervello usa il sonno per pulire i ricordi.", "I pescatori raccolgono le ostriche con la barca.", "Il robot misura il terreno con le ruote e i sensori.", "La fabbrica monta le auto con i robot."] { let r = Giro.attrezzi(f).map(\.testo); ok("attrezzi, nessuno: \(f)", r.isEmpty, "\(r)") }
    // sotto sta quello che si lavora, mai chi lavora
    let sotto: [(String, [String], String)] = [
        ("Il cuoco batte le uova con la frusta, poi aggiunge lo zucchero e la farina.", ["cuoco", "uova", "frusta", "zucchero", "farina"], "attrezzi uova frusta"), ("Il fabbro batte con il martello il ferro.", ["fabbro", "ferro", "martello"], "attrezzi ferro martello"),
        ("Le assi vengono tagliate con la sega.", ["assi", "sega"], "attrezzi assi sega"), ("Il legno si taglia con la sega.", ["legno", "sega"], "attrezzi legno sega"), ("Il falegname usa una lima per lisciare il legno.", ["falegname", "legno", "lima"], "attrezzi legno lima"),
        ("Il falegname usa la pialla per levigare il tavolo.", ["falegname", "tavolo", "pialla"], "attrezzi tavolo pialla"), ("Il geologo spacca il sasso con il martello.", ["geologo", "martello"], "niente"), ("In fabbrica gli operai tagliano dei tubi con il seghetto.", ["fabbrica", "operai", "tubi", "seghetto"], "attrezzi tubi seghetto"),
        ("Gli astronomi osservano la Luna con un telescopio.", ["luna", "telescopio"], "- - Luna+telescopio"), ("Il castoro taglia gli alberi con i denti.", ["castoro", "alberi", "denti"], "- - castoro+alberi+denti"),
    ]
    for (f, c, g) in sotto { let r = insieme(f, c); ok("attrezzi, sopra che cosa: \(f)", r == g, r) }

    if let (g, l) = scenaRegista("attrezzi", [("blocchi di pietra", []), ("martelli", [])], ["Come si taglia la pietra?|blocchi_di_pietra.insieme avvicina medio pietra", "Poi tagliano la pietra nella cava con scalpelli di rame e martelli.|blocchi_di_pietra.insieme sorvola medio pietra", "Alla fine il blocco è pronto.|blocchi_di_pietra.insieme avvicina intero blocco"]) {
        let x = await g.insiemi(l, []), v = x.creati?[SoggettoCreato.chiaveSchema]?.schema, p = v?.passi.first, corpi = Set((v?.oggetti ?? []).filter { $0.foto != nil }.map(\.nome))
        ok("attrezzi: nella scena vera hanno tutti il loro disegno, nessuno resta una scritta", p?.esito == .attrezzi && p?.nomi.count == 2 && p?.nomi.allSatisfy(corpi.contains) == true, "\(p as Any) \(corpi)")
    }

    // 5. il materiale
    let cava = ["La piramide è fatta di circa 2,3 milioni di blocchi di pietra.", "Poi tagliano la pietra nella cava con scalpelli di rame e martelli.", "Gli operai caricano i blocchi su slitte di legno.", "Per salire si usano delle rampe di terra e mattoni."], fonti = ["Gli operai tagliavano la pietra calcarea con scalpelli di rame e martelli di pietra.", "La camera del re è fatta di blocchi di granito."]
    for (c, m) in [("blocchi", "natural limestone"), ("slitte", "wood"), ("scalpelli", "copper"), ("martelli", "natural stone"), ("rampe", "packed earth and brick"), ("barche", "-")] { let r = Materie.trova(c, frasi: cava, fonti: fonti) ?? "-"; ok("materiale: \(c)", r == m, r) }
    let altri: [(String, String, String?)] = [("aereo", "L'aereo è fatto di alluminio.", "aluminium"), ("tubo", "Il gas gira in un tubo di rame.", "copper"), ("statua", "Una statua di marmo pesa molto.", "polished marble"), ("blocchi", "I blocchi di pietra sono pesanti.", "natural stone"), ("ape", "L'ape vola sul fiore.", nil), ("telefono", "Il telefono di Marco suona.", nil)]
    for (c, f, m) in altri { let r = Materie.trova(c, frasi: [f]); ok("materiale: \(f)", r == m, r ?? "-") }
    // "di" non vuol sempre dire "fatto di": chi lo produce, chi lo contiene, chi e' di quel tipo
    let didentro: [(String, String, String?)] = [
        ("atomo", "L'atomo di ferro ha 26 protoni.", nil), ("fabbrica", "La fabbrica di carta usa molta acqua.", nil), ("miniera", "In questa miniera d'oro lavorano in cento.", nil), ("campo", "Il campo di cotone è bianco.", nil), ("albero", "L'albero di gomma produce il lattice.", nil),
        ("sacco", "Un sacco di cemento pesa 25 chili.", nil), ("cotonificio", "Il cotonificio di cotone egiziano è chiuso.", nil), ("fabbrica", "La fabbrica è fatta di mattoni.", "brick"), ("sacco", "Il sacco di carta si rompe.", "paper"), ("tazza", "Una tazza di ceramica resta calda.", "ceramic"), ("cucchiaio", "Un cucchiaio di legno non graffia.", "wood"), ("ponte", "Il ponte d'acciaio si allunga.", "steel"), ("sedia", "La sedia non è di legno.", nil),
    ]
    for (c, f, m) in didentro { let r = Materie.trova(c, frasi: [f]); ok("materiale, che cosa vuol dire di: \(f)", r == m, r ?? "-") }
    ok("materiale: il nome della cosa segue la stessa regola", Materie.trova("fabbrica di carta", frasi: []) == nil && Materie.trova("aereo di carta", frasi: []) == "paper")
    let navi = ["Come galleggia una nave?", "La nave sposta molta acqua."]
    for (che, F) in [("alcune", ["Le prime navi di legno erano piccole. Le navi di oggi sono di acciaio."]), ("altri tempi", ["Le navi di legno solcavano gli oceani."]), ("non d'accordo", ["Le navi di legno costano poco.", "Le navi di acciaio pesano molto."])] { let r = Materie.trova("nave", frasi: navi, fonti: F); ok("materiale: le fonti parlano di \(che), non si decide", r == nil, r ?? "-") }
    ok("materiale: una fonte che parla della cosa e basta vale", Materie.trova("nave", frasi: navi, fonti: ["Le navi di acciaio pesano molto."]) == "steel" && Materie.trova("nave", frasi: ["Le prime navi di legno erano piccole."]) == "wood")
    typealias F = FiguraGenerata
    let b = F.Descrizione(cosa: "blocchi", inglese: "stone block", materia: "natural limestone"), t = F.testo(b)
    ok("materiale: arriva a chi disegna, una volta sola, e resta quando si rifa'", t.contains("Made of natural limestone.") && t.components(separatedBy: "limestone").count == 2 && F.corretta(b, .altro("cement")).contains("limestone") && !F.testo(.init(cosa: "x", inglese: "x thing")).contains("Made of"), t)
    ok("materiale: di uno spaccato no; una cosa chiara va sul grigio", !F.testo(.init(cosa: "x", inglese: "volcano", dentro: true, materia: "natural stone")).contains("Made of") && F.testo(.init(cosa: "x", inglese: "vase", materia: "porcelain")).contains("medium gray"))
    do {
        let f = F(chiedi: { _, s, _, _ in s == F.systemInglese ? "NAME: sled\nCOLOUR: brown" : "" }, disegna: { _, _ in [] }, foto: FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { _ in nil }, guarda: { _, _, _ in "" }))
        let d = try await f.descrivi(.init(cosa: "slitte", materia: "wood"), domanda: ""), g = try await f.descrivi(.init(cosa: "slitte", materia: "sled wood"), domanda: "")
        ok("materiale: dalla richiesta alla descrizione, non due volte se il nome lo dice", d?.materia == "wood" && g?.materia == "", "\(d as Any)")
    } catch { ok("materiale: descrizione", false, "\(error)") }

    let singolari = [("hammers", "hammer"), ("stone blocks", "stone block"), ("knives", "knife"), ("leaves", "leaf"), ("batteries", "battery"), ("brushes", "brush"), ("scissors", "scissors"), ("glass", "glass"), ("compass", "compass"), ("bus", "bus"), ("sled", "sled"), ("eyes", "eye"), ("shoes", "shoe")]
    ok("una cosa sola: chi disegna legge il singolare", singolari.allSatisfy { F.una($0.0) == $0.1 }, "\(singolari.map { F.una($0.0) })")

    let restano = ["mars", "venus", "canvas", "sunglasses", "lens", "gas", "atlas", "iris", "headphones", "stairs", "cactus"]
    ok("una cosa sola: chi finisce in s ed e' gia' una resta", restano.allSatisfy { F.una($0) == $0 }, "\(restano.map { F.una($0) })")
    let strani = [("hives", "hive"), ("beehives", "beehive"), ("olives", "olive"), ("gloves", "glove"), ("valves", "valve"), ("caves", "cave"), ("wolves", "wolf"), ("shelves", "shelf"), ("bookshelves", "bookshelf"), ("loaves", "loaf"), ("penknives", "penknife"), ("tomatoes", "tomato"), ("potatoes", "potato"), ("volcanoes", "volcano"), ("horseshoes", "horseshoe"), ("canoes", "canoe"), ("movies", "movie"), ("cookies", "cookie"), ("butterflies", "butterfly"), ("berries", "berry"), ("pies", "pie"), ("buses", "bus"), ("lenses", "lens"), ("viruses", "virus"), ("houses", "house"), ("horses", "horse"), ("boxes", "box"), ("axes", "axe"), ("beaches", "beach"), ("teeth", "tooth"), ("mice", "mouse"), ("red blood cells", "red blood cell"), ("pine trees", "pine tree"), ("bees", "bee"), ("bananas", "banana"), ("waves", "wave"), ("leaves", "leaf")]
    ok("una cosa sola: nessuna parola storpiata", strani.allSatisfy { F.una($0.0) == $0.1 }, "\(strani.filter { F.una($0.0) != $0.1 }.map { "\($0.0) -> \(F.una($0.0))" })")
    ok("una cosa sola: se in italiano e' una, l'inglese non si tocca", F.una("xylos cars", cosa: "la tela") == "xylos cars" && F.una("eggs", cosa: "uova") == "egg" && F.una("hammers", cosa: "martelli") == "hammer" && F.una("cars", cosa: "auto") == "car")

    let suoli: [(String, Posto.Materia?)] = [("frozen lake surface at sunrise", .neve), ("limestone quarry with large blocks", .roccia), ("sandy riverbank", .sabbia), ("busy city street", .asfalto), ("wide green meadow", .erba), ("open place", nil)]
    ok("posti: il suolo lo dice il nome, un lago ghiacciato non diventa un prato", suoli.allSatisfy { Giro.suolo($0.0) == $0.1 }, "\(suoli.map { Giro.suolo($0.0)?.rawValue ?? "-" })")

    // 2. il secondo fatto
    let fatti: [(String, String?)] = [
        ("Le rampe vengono tolte e la piramide brilla al sole.", "piramide"), ("Quando la piramide cresce, le rampe diventano più lunghe.", "rampe"), ("Il sole scalda il mare, e la nuvola sale.", "nuvola"), ("La valvola si apre, ma il pistone resta fermo.", "pistone"),
        ("Così, blocco dopo blocco, le slitte e le rampe hanno alzato la piramide.", nil), ("La piramide brilla al sole.", nil), ("Tagliano la pietra con scalpelli e martelli.", nil), ("Le api raccolgono il nettare e il polline dei fiori.", nil), ("Perché le rampe vengono tolte e la piramide brilla?", nil),
    ]
    for (f, g) in fatti { let r = Giro.secondoFatto(f).map { ScriptParser.fold($0.chi.testa) }; ok("due fatti: \(f)", r == g, r ?? "-") }
    func viste(_ l: Giro.Lavoro?) -> [String] { (l?.scena?.immagini ?? []).map { m in "\(m.parte) \(m.vista.piano) \(m.vista.lato ?? "-") \(m.evento)" } }
    func sana(_ g: Giro, _ l: Giro.Lavoro?) -> Bool { l?.scena.map { g.controllo.controlla($0).filter(\.blocca).isEmpty } == true }
    let righe = ["Come è stata costruita la piramide?|piramide.insieme avvicina medio piramide", "Gli operai usano le rampe per salire.|rampe.insieme avvicina medio rampe", "Alla fine le rampe vengono tolte e la grande piramide brilla al sole.|rampe.insieme scorre intero rampe", "La piramide è ancora in piedi.|piramide.insieme sorvola macro piramide", "Ogni anno la visitano milioni di persone.|piramide.insieme avvicina intero visitano"]
    if let (g, l) = scenaRegista("due fatti", [("piramide", []), ("rampe", [])], righe) {
        let r = g.secondiFatti(l), M = r?.lavoro.scena?.frasi[2].immagini ?? []
        ok("due fatti: si vedono tutti e due, il secondo sulla sua parola", M.map(\.parte) == ["creato_rampe.insieme", "creato_piramide.insieme"] && M.last?.parola == "piramide" && M.last?.vista.piano == "intero" && r?.frasi == ["F3"] && sana(g, r?.lavoro), "\(viste(r?.lavoro))")
        ok("due fatti: una volta sola, e una frase della persona non si tocca", r.map { g.secondiFatti($0.lavoro) == nil } == true && { var m = l; m.mie = ["F3"]; return g.secondiFatti(m) == nil }())
        var x = l; await g.ultimaMano(&x); ok("due fatti: l'ultima mano lo fa da sola", x.scena?.frasi[2].immagini.count == 2 && sana(g, x), "\(viste(x))")
    }

    // 3. la stessa figura per tante frasi
    let ferme = ["Quanto pesa un blocco?|blocco.insieme avvicina medio blocco", "Ogni blocco pesa due tonnellate.|blocco.insieme sorvola macro blocco", "Gli operai spianano bene la roccia.|blocco.insieme avvicina intero roccia", "Poi tagliano la pietra nella cava.|blocco.insieme sorvola macro pietra", "La pietra viene lisciata a mano.|blocco.insieme sorvola macro pietra", "Alla fine il blocco è pronto.|blocco.insieme avvicina macro blocco"]
    if let (g, l) = scenaRegista("blocco fermo", [("blocco", [])], ferme) {
        let r = g.inquadrature(l), M = r?.lavoro.scena?.immagini ?? [], v = M.map { $0.vista.piano + "|" + ($0.vista.lato ?? "") }
        let diverse = v.count == 6 && (1..<6).allSatisfy { i in !v[max(0, i - 2)..<i].contains(v[i]) && M[i].vista.piano != M[i - 1].vista.piano }
        ok("inquadrature: mai uguale a una delle due prima, e la distanza cambia sempre", diverse && sana(g, r?.lavoro), "\(v)")
        ok("inquadrature: quello che succede non cambia", M.map(\.evento) == l.scena!.immagini.map(\.evento) && M.map(\.parte) == l.scena!.immagini.map(\.parte) && M.first == l.scena!.immagini.first)
        ok("inquadrature: gia' diverse, non si tocca niente", r.map { g.inquadrature($0.lavoro) == nil } == true)
        let pezzi = ["Come è fatta l'acqua?|molecole.insieme avvicina medio acqua", "Le molecole si legano fra loro.|molecole.insieme avvicina medio molecole", "Poi la griglia si allarga.|molecole.reticolo gonfia medio griglia", "Così le molecole occupano più spazio.|molecole.insieme avvicina medio molecole"]
        if let (h, m) = scenaRegista("parti della stessa figura", [("blocco", [])], pezzi) {
            let W = (h.inquadrature(m)?.lavoro ?? m).scena!.immagini, viste = W.map { "\($0.parte)|\($0.vista.piano)|\($0.vista.lato ?? "")" }
            ok("inquadrature: una parte in mezzo non fa ripetere la stessa vista", m.scena!.immagini.contains { $0.parte == "molecole.reticolo" } && Set(viste).count == 4, "\(viste)")
        }
        let miste: [String] = ferme.enumerated().map { k, r in k % 3 == 2 ? "Poi arriva la slitta piena.|slitta.insieme avvicina intero slitta" : r }
        if let (h, m) = scenaRegista("due", [("blocco", []), ("slitta", [])], miste) { ok("inquadrature: due di fila non bastano", h.inquadrature(m) == nil) }
    }
}
