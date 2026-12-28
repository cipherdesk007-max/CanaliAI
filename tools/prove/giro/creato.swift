import Foundation

// Soggetti creati apposta: famiglia, righe del modello, riparazioni, bocciature, foto, catena, libreria, conti con la pagina.
func provaCreato() async {
    let vero = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
    let insetto = Scultura.famiglie.first { $0.nome == "insetto" }!, apparecchio = Scultura.famiglie.first { $0.nome == "apparecchio su un sostegno" }!, corde = Scultura.famiglie.first { $0.nome == "strumento a corde" }!
    ok("famiglia: basta il numero", Scultura.leggiFamiglia("1")?.nome == "insetto" && Scultura.leggiFamiglia("99") == nil && Scultura.leggiFamiglia("boh") == nil)
    ok("famiglia: l'ultima voce e' \"nessuna\", e una tromba non diventa un insetto", Scultura.leggiFamiglia("\(Scultura.famiglie.count + 1). nessuna di queste") == nil && Scultura.famigliaPrompt("tromba").hasSuffix("forma tutta sua)"))
    // risposta vera del 4B per l'ape (crea-prova, 26 dicembre 2026), errori compresi
    let ape = "torace | uovo | 28x18x20 | base | 1 | marrone pelle\naddome | uovo | 32x18x25 | sotto torace | 1 | nero pelle\ntesta | uovo | 18x14x12 | davanti torace | 1 | nero pelle\nocchi | uovo | 8x6x8 | lati davanti testa | 2 | rosso vetro\nantenne | filo | 6x15x10 | sopra davanti testa | 2 | nero pelo\nzampe | zampa | 22x22x4 | lati sotto torace | 6 | nero pelle\nali | ala | 40x2x18 | sopra torace | 2 | trasparente vetro\nali | ala | 40x2x18 | sopra torace | 2 | trasparente vetro\npunte zampe | punta | 2x2x2 | estremità zampe | 12 | nero metallo"
    var note: [String] = []
    let r = Scultura.ripara(Scultura.leggi(ape, note: &note), insetto, note: &note)
    ok("ape: sette parti con nome", r.count == 7 && Set(r.map(\.nome)).isSuperset(of: ["torace", "addome", "testa", "ali", "zampe"]), "\(r.map(\.nome))")
    ok("ape: la doppia e la forma che non esiste si tolgono, e si dice", note.contains { $0.contains("doppione") } && note.contains { $0.contains("forma sconosciuta") }, "\(note)")
    ok("ape: l'anatomia viene dallo schema (l'addome sta dietro, non sotto)", r.first { $0.nome == "addome" }?.dove == "dietro", "\(r)")
    ok("ape: la prima riga regge le altre", r[0].dove == "base" && r.dropFirst().allSatisfy { x in x.su.map { s in r.contains { $0.id == s } } == true })
    ok("ape: non si boccia", Scultura.boccia(r, insetto) == nil)
    let s = SoggettoCreato.scultura("ape", righe: r, famiglia: insetto)
    ok("scheda: le ali battono, il corpo morbido non si smonta", s.eventi("ali").contains("batte") && !s.eventi("insieme").contains("separa"), "\(s.eventi("ali")) \(s.eventi("insieme"))")
    ok("dati buoni", SoggettoCreato.guasti([s.chiave: s]).isEmpty && s.chiave == "creato_ape" && s.dice == "un'ape", "\(SoggettoCreato.guasti([s.chiave: s])) \(s.dice)")
    // misure fuori scala
    var n2: [String] = []
    let enorme = Scultura.ripara(Scultura.leggi("torace | uovo | 10x10x10 | base | 1 | giallo pelo\nantenne | filo | 100x100x100 | sopra torace | 2 | nero pelo", note: &n2), insetto, note: &n2)
    ok("misure: un'antenna non diventa piu' grande del corpo", (enorme.first { $0.nome == "antenne" }?.m.max() ?? 99) < 40, "\(enorme.map { ($0.nome, $0.m) })")
    ok("misure: le parti dimenticate le mette lo schema", enorme.contains { $0.id == "zampe" } && enorme.contains { $0.id == "testa" })
    var n3: [String] = []
    let ch = Scultura.ripara(Scultura.leggi("cassa | sagoma | 45x50x12 | base | 1 | rosso legno\nmanico | cilindro | 5x48x3 | sopra cassa | 1 | nero metallo\ncorde | corde | 2x10x90 | davanti cassa | 6 | argento metallo", note: &n3), corde, note: &n3)
    var nulla: [String] = []
    ok("corde: le misure giuste sono quelle dello schema", ch.first { $0.forma == "corde" }?.m == Scultura.leggi(corde.pulite, note: &nulla).first { $0.forma == "corde" }?.m)
    ok("tetti: mai piu' di \(Scultura.maxRighe) righe e \(Scultura.maxCopie) copie", { var n: [String] = []; let x = Scultura.leggi((1...40).map { "raggio \($0)a | tubo | 5x5x20 | sopra corpo | 900 | nero metallo" }.joined(separator: "\n"), note: &n); return x.count <= Scultura.maxRighe && x.allSatisfy { $0.quante <= Scultura.maxCopie } }())
    var n4: [String] = []
    let caso = Scultura.ripara(Scultura.leggi("cuffia | cono | 45x45x12 | base | 1 | nero pelle\nvetri | anello | 36x36x1 | davanti cuffia | 2 | trasparente vetro\nbracciale | molla | 20x10x15 | dentro cuffia | 1 | grigio metallo", note: &n4), apparecchio, note: &n4)
    ok("boccia: dello schema non resta niente, sta tirando a indovinare", Scultura.boccia(caso, apparecchio)?.contains("indovinare") == true, "\(Scultura.boccia(caso, apparecchio) ?? "passa")")
    var n5: [String] = []     // righe vere del 4B per "mulino a vento"
    let mul = Scultura.leggi("base | scatola | 60x38x44 | 1 | beige pietra\ntetto | cono | 66x20x50 | sopra base | 1 | rosso scuro legno\nalabiste | tubo | 12x40x12 | sopra base | 2 | grigio metallo", note: &n5)
    ok("lettura: una parte che si chiama \"base\" regge le altre", mul.count == 3 && mul[1].su == "base" && mul[2].su == "base" && mul[1].dove == "sopra", "\(mul.map { $0.su ?? "-" })")
    ok("boccia: due palline non sono una cosa", Scultura.boccia(Array(r.prefix(2))) != nil)
    ok("boccia: parti senza un nome vero", Scultura.boccia([1, 2, 3].map { var x = r[$0]; x.nome = "parte \($0)"; return x }) != nil)
    for f in Scultura.famiglie { var n: [String] = []; let x = Scultura.ripara(Scultura.leggi(f.pulite, note: &n), f, note: &n), c = SoggettoCreato.scultura(f.nome, righe: x, famiglia: f); ok("schema \(f.nome): si legge tutto e passa", n.isEmpty && Scultura.boccia(x, f) == nil && SoggettoCreato.guasti([c.chiave: c]).isEmpty, "\(n) \(Scultura.boccia(x, f) ?? "")") }

    // foto
    let g = [Double](repeating: 1, count: 576), j = "```json\n[{\"bbox_2d\": [0, 412, 538, 767], \"label\": \"ruota davanti\"}, {\"bbox_2d\": [488, 412, 998, 767], \"label\": \"ruota davanti\"}, {\"bbox_2d\": [208, 175, 398, 335], \"label\": \"sella\"}, {\"bbox_2d\": [208, 175, 398, 335], \"label\": \"manubrio\"}, {\"bbox_2d\": [0, 0, 1000, 1000], \"label\": \"telaio\"}, {\"bbox_2d\": [10, 10, 12, 500], \"label\": \"filo\"}]"
    let p = FotoCreata.leggiParti(j, cosa: "bicicletta", griglia: g)
    ok("parti nella foto: niente doppioni, stesso riquadro con due nomi, tutto o niente", p.map(\.nome) == ["ruota davanti", "sella"], "\(p)")
    ok("parti nella foto: un riquadro minuscolo non vale (vero: gli occhi del ragno messi sull'addome)", FotoCreata.leggiParti("[{\"bbox_2d\": [288, 24, 720, 474], \"label\": \"addome\"}, {\"bbox_2d\": [418, 224, 484, 264], \"label\": \"occhi\"}]", cosa: "ragno", griglia: g).map(\.nome) == ["addome"])
    ok("parti nella foto: fuori dalla sagoma non valgono", FotoCreata.leggiParti(j, cosa: "bicicletta", griglia: g.map { _ in 0 }).isEmpty)
    ok("foto: un pezzo della cosa non e' la cosa", FotoCreata.pezzo("fiore di cactus", di: ["cactus"]) && FotoCreata.pezzo("Coda di balena", di: ["balena"]) && !FotoCreata.pezzo("pianta di cactus", di: ["cactus"]) && !FotoCreata.pezzo("balena", di: ["balena"]) && !FotoCreata.pezzo("fiore di loto", di: ["fiore di loto"]) && !FotoCreata.pezzo("gatto delle nevi", di: ["gatto"]))
    func chi(_ r: String) -> (ok: Bool, nome: String, forte: Bool) { FotoCreata.risposta(r, cosa: "ape", altri: []) }     // le prime tre sono risposte vere del 4B
    ok("chi guarda: servono due SI, e la cosa da sola vale di piu'", chi("Ape  \nSI  \nSI").ok && chi("Ape  \nSI  \nSI").forte && chi("1. Ape e fiore  \n2. SI  \n3. SI").ok && !chi("1. Ape e fiore  \n2. SI  \n3. SI").forte && !chi("Girasole  \nNO  \nSI").ok && !chi("").ok && !chi("SI").ok)
    ok("chi guarda: con una persona nella foto no (risposta vera del 4B)", !chi("1. Ape  \n2. SI  \n3. SI  \n4. SI").ok && chi("1. Ape  \n2. SI  \n3. SI  \n4. NO").ok && !chi("1. Ape  \n2. NO  \n3. SI  \n4. SI").ok)
    // figure vere della prova, risposte vere del 4B
    let viste: [(String, String, Bool)] = [("ape", "Pipistrello", false), ("lampadina a incandescenza", "Ciambella", false), ("balena", "Balena", true), ("fungo", "Funghi", true), ("scarpa", "Scarpe", true), ("giraffa", "Cane", false), ("motore a scoppio", "Motore VW", true), ("telescopio", "Telescopio.", true), ("polmoni", "Cervello", false), ("mulino a vento", "Casa", false)]
    for (cosa, r, atteso) in viste { let q = SoggettoCreato(nome: cosa, dice: cosa, parole: SoggettoCreato.parole(cosa), via: .foto, parti: []); ok("figura finita: \(cosa) -> \(r)", FotoCreata.riconosciuto(r, q).ok == atteso, "\(q.parole)") }
    for (r, n, b) in [("flamingo", "Flamingo", true), ("Bumblebee", "Bee", true), ("Mushrooms", "Mushroom", true), ("Plate", "Light bulb", false), ("horn", "Trumpet", false), ("Steam locomotive", "Steam locomotive", true), ("Light", "Light bulb", false), ("Lightbulb", "Light bulb", true), ("", "Bee", false), ("Beer", "Bee", false), ("glasses", "Glass", false)] { ok("alla cieca in inglese: \(r) \(b ? "e'" : "non e'") \(n)", FotoCreata.inglese(r, n) == b) }
    ok("pezzi riguardati: restano solo quelli confermati", FotoCreata.leggiPezzi("1. SI\n2. NO\n3. SI", 3) == [0, 2] && FotoCreata.leggiPezzi("SI\nNO", 2) == [0] && FotoCreata.leggiPezzi("", 2).isEmpty && FotoCreata.leggiPezzi("1 SI\n1 NO", 1).isEmpty)
    ok("scelta fra le foto: prima quella indicata, e una risposta storta non cambia niente", FotoCreata.leggiScelta("2", 3) == [1, 0, 2] && FotoCreata.leggiScelta("La foto 3.", 3) == [2, 0, 1] && FotoCreata.leggiScelta("0", 3) == [0, 1, 2] && FotoCreata.leggiScelta("nessuna", 2) == [0, 1])
    do {
        // tre foto buone: il modello indica la seconda, ma guardandola da sola non e' una chitarra: si passa alla prossima
        final class Viste: @unchecked Sendable { var v: [Data] = [], n: [Int] = [] }
        let V = Viste(), foto = (0..<3).map { i in Candidata(credito: CreditoImmagine(id: "c\(i)", titolo: "Foto \(i)", autore: "A\(i)", licenza: .cc0, archivio: "Prova", pagina: "https://esempio.it/\(i)"), file: URL(string: "https://esempio.it/\(i).jpg")!, larga: 2000, alta: 2000, parole: "", ordine: i) }
        let F = FotoCreata(cerca: { _ in (Soggetto(nome: "Chitarra", inglese: "Guitar", elemento: "", descrizione: "strumento"), foto) }, scarica: { c in Data([UInt8(c.ordine)]) },
                           scontorna: { d in Scontorno(immagine: d, maschera: d, area: 0.3, bordi: 0, unico: 1, lato: 1200, griglia: [Double](repeating: 1, count: 576)) },
                           guarda: { im, dom, _ in V.v += im; V.n.append(im.count); if dom.hasPrefix("Sono 3 foto") { return "2" }; if [FotoCreata.domandaCieca, FotoCreata.domandaCiecaInglese].contains(dom) { return im[0] == Data([1]) ? "Violino" : "Chitarra" }; if dom == FotoCreata.domandaMarchio { return "NO" }; if dom.hasPrefix("Scrivi quattro righe") { return "Chitarra\nSI\nSI" }; return "[]" })
        let c = await F.crea("chitarra", parti: [])
        ok("foto: la scelta si riguarda da sola, e se non e' lei si prova la prossima", c?.foto?.credito?.autore == "A0" && c?.foto?.marchio == nil && V.n == [3, 1, 1, 1, 1, 1] && V.v[3] == Data([1]), "\(c?.foto?.credito?.autore ?? "niente") \(V.n)")
        var G = F; G.guarda = { im, dom, _ in if dom.hasPrefix("Sono 3 foto") { return "1" }; if [FotoCreata.domandaCieca, FotoCreata.domandaCiecaInglese].contains(dom) { return "Chitarra" }; if dom == FotoCreata.domandaMarchio { return im[0] == Data([2]) ? "NO" : "SI, c'e' scritto VW" }; if dom.hasPrefix("Scrivi quattro righe") { return "Chitarra\nSI\nSI\nNO" }; return "[]" }
        let g = await G.crea("chitarra", parti: []); ok("foto: con un marchio si cerca quella senza", g?.foto?.credito?.autore == "A2" && g?.foto?.marchio == nil, g?.foto?.credito?.autore ?? "niente")
        let vecchia = G.guarda; G.guarda = { im, dom, t in dom == FotoCreata.domandaMarchio ? "SI: Fender" : try await vecchia(im, dom, t) }
        let h = await G.crea("chitarra", parti: []); ok("foto: se ce l'hanno tutte la scheda lo dice", h?.foto?.marchio == true)
        G.guarda = { im, dom, t in [FotoCreata.domandaCieca, FotoCreata.domandaCiecaInglese].contains(dom) ? "Ciambella" : try await vecchia(im, dom, t) }
        let k = await G.crea("chitarra", parti: []); ok("foto: se alla cieca non si riconosce nessuna, non si usa", k == nil)
        G = F; G.scarica = { _ in nil }; let z = await G.crea("chitarra", parti: []); ok("foto: senza rete niente, e non si inventa", z == nil)
        G = F; G.cerca = { _ in nil }; let w = await G.crea("chitarra", parti: []); ok("foto: nessuna con licenza buona, niente", w == nil)
        G = F; G.scontorna = { _ in nil }; let y = await G.crea("chitarra", parti: []); ok("foto: file rotti, niente", y == nil)
    }
    var sg = Scontorno(immagine: Data([1]), maschera: Data([2]), area: 0.3, bordi: 0, unico: 0.98, lato: 1200)
    let buona = FotoCreata.voto(sg) ?? 0
    ok("sagoma: intera va bene", buona > 3); sg.bordi = 1; ok("sagoma: tagliata vale meno", (FotoCreata.voto(sg) ?? 9) < buona); sg.bordi = 2; ok("sagoma: tagliata da due lati no", FotoCreata.voto(sg) == nil)
    sg.bordi = 0; sg.volti = 1; ok("mai il viso di una persona, nemmeno nella tua foto", FotoCreata.voto(sg) == nil && FotoCreata.voto(sg, propria: true) == nil)
    var m = [Bool](repeating: false, count: 100); for i in [22, 23, 32, 33, 77] { m[i] = true }
    let mi = Scontorno.misura(m, 10, 10); ok("sagoma: area, pezzi e riquadro", abs(mi.area - 0.05) < 1e-9 && abs(mi.unico - 0.8) < 1e-9 && mi.bordi == 0 && mi.box == [0.2, 0.2, 0.8, 0.8], "\(mi)")
    ok("un organo e un marchio non si cercano in foto, una bici si'", !FotoCreata.fotografabile(.init(nome: "Polmone", inglese: "Lung", elemento: "", descrizione: "organo essenziale per la respirazione")) && !FotoCreata.fotografabile(.init(nome: "X", inglese: "X", elemento: "", descrizione: "casa automobilistica")) && FotoCreata.fotografabile(.init(nome: "Bicicletta", inglese: "Bicycle", elemento: "", descrizione: "veicolo a propulsione muscolare")))
    let cred = CreditoImmagine(id: "commons:1", titolo: "Una foto", autore: "Chi l'ha fatta", licenza: .ccBy("4.0"), archivio: "Wikimedia Commons", pagina: "https://commons.wikimedia.org/?curid=1")
    let bianca = Data(base64Encoded: "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABsSFBcUERsXFhceHBsgKEIrKCUlKFE6PTBCYFVlZF9VXVtqeJmBanGQc1tdhbWGkJ6jq62rZ4C8ybqmx5moq6T/wAALCAAQABABAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/AOmooor/2Q==")!     // JPEG vera, 16x16: la pagina legge i lati
    let fo = FotoCreata.soggetto("chitarra", Scontorno(immagine: bianca, maschera: bianca, area: 0.3, bordi: 0, unico: 1, lato: 900), parti: [("paletta", [0.1, 0.1, 0.4, 0.3])], credito: cred, altre: ["Chitarra"])
    ok("foto: dati buoni; senza provenienza no", SoggettoCreato.guasti([fo.chiave: fo]).isEmpty && { var x = fo; x.foto?.credito = nil; return !SoggettoCreato.guasti([x.chiave: x]).isEmpty }())
    ok("foto: un indirizzo al posto dell'immagine no", { var x = fo; x.foto?.immagine = "https://esempio.it/a.jpg"; return !SoggettoCreato.guasti([x.chiave: x]).isEmpty }())

    // catalogo di un video: entra come gli altri, si cita, e senza i dati la scena non passa
    let cat = vero.con([s.chiave: s, fo.chiave: fo])
    ok("catalogo: trovato per nome e col plurale", cat.adatti("Come fa l'ape a volare?") .first == "creato_ape" && cat.adatti("Quante corde hanno le chitarre?").first == "creato_chitarra", "\(cat.adatti("Come fa l'ape a volare?"))")
    ok("catalogo: quello di tutti non cambia", vero.creati == nil && vero.adatti("Come fa l'ape a volare?").isEmpty && cat.impronta == vero.impronta)
    func monta(_ x: SoggettoCreato, _ parte: String, _ evento: String) -> Scena? {
        let atto = RigaCopione.Atto(causa: "perche' succede", soggetti: [(nome: x.chiave, costruttore: x.chiave, parametri: [:])], daCapo: false)
        var righe: [RigaCopione] = [.init(testo: "A", tipo: .atto(atto))]
        for (i, n) in ["uno", "due", "tre", "quattro", "cinque", "sei"].enumerated() {
            let pari = i % 2 == 0, frase = "Guarda questa parte da vicino mentre succede qualcosa di vero, numero " + n + "."
            let im = RigaCopione.Immagine(parola: "parte", parte: x.chiave + "." + (pari ? parte : "insieme"), evento: pari ? evento : "sorvola", argomenti: [:], prima: "prima", dopo: "dopo il gesto " + n, vista: [])
            righe.append(.init(testo: "F", tipo: .frase(testo: frase, fatti: [])))
            righe.append(.init(testo: "I", tipo: .immagine(im)))
        }
        let e = Compilatore(cat).compila(righe, soggetti: [:], .init(id: "prova-creato", seme: 3, domanda: "Che cos'e'?", risposta: "E' lei"), schede: [])
        if e.scena == nil { print("   ", e.bloccanti.prefix(3)) }
        return e.scena
    }
    if let sc = monta(fo, "paletta", "accende") {
        ok("scena: porta con se' solo il soggetto usato", sc.creati?.keys.sorted() == ["creato_chitarra"])
        ok("scena: l'autore della foto finisce nei crediti", cat.crediti(sc).contains { $0.autore == "Chi l'ha fatta" && $0.pagina.contains("curid=1") } || cat.crediti(sc).count == 1, "\(cat.crediti(sc))")
        let c = ControlloScena(catalogo: vero)
        ok("controllo: con i dati dentro passa anche col catalogo di tutti", !c.controlla(sc).contains { $0.blocca && $0.codice == "costruttore_ignoto" }, "\(c.controlla(sc).filter(\.blocca).prefix(2))")
        var senza = sc; senza.creati = nil; ok("controllo: senza i dati no", c.controlla(senza).contains { $0.blocca })
        ok("scena: andata e ritorno", (try? sc.json()).flatMap { try? JSONDecoder().decode(Scena.self, from: $0) }?.creati == sc.creati)
    } else { ok("scena col soggetto creato", false) }

    // copione vero del 4B sul fenicottero: le frasi che non lo nominano non lasciano lo schermo fermo, il pigmento lo ricopre e il colore e' quello detto
    do {
        let fen = FotoCreata.soggetto("fenicottero", Scontorno(immagine: bianca, maschera: bianca, area: 0.3, bordi: 0, unico: 1, lato: 900), parti: [("testa", [0.6, 0.6, 0.9, 0.9])], credito: cred, altre: ["Phoenicopteridae"]), K = vero.con([fen.chiave: fen])
        var l = Giro.Lavoro(id: "fen", seme: 8, domanda: "Perche' i fenicotteri sono rosa?", fonti: [])
        l.frasi = ["Perché i fenicotteri rosa hanno quel colore unico?", "Mangiano gamberi, alghe e altri cibi ricchi di betacarotene.", "Il betacarotene è un pigmento di colore rosso-arancione.", "Questo pigmento si deposita sulle penne mentre queste stanno crescendo.", "Le penne ricoperte dal pigmento rosso appaiono rosa agli occhi.", "I fenicotteri sono rosa perché il pigmento si deposita sulle loro penne."].map { FraseDetta(testo: $0, citate: []) }
        let G = Giro(catalogo: K, controllo: ControlloScena(catalogo: K), chiedi: { _, _, _, _ in "" })
        try await G.immagini(&l)
        ok("fenicottero: il pigmento che si deposita lo ricopre", l.scena?.frasi[3].immagini.contains { $0.evento == "ricopre" } == true, "\(l.scena?.immagini.map(\.evento) ?? [])")
        ok("fenicottero: rosso, non verde", l.scena?.aspetto.tinta == "rosso", l.scena?.aspetto.tinta ?? "-")
        ok("fenicottero: \"mangiano gamberi\" non fa mangiare niente al soggetto", l.scena?.frasi[1].immagini.allSatisfy { ["avvicina", "allontana", "sorvola"].contains($0.evento) } == true)
    } catch { ok("fenicottero", false, "\(error)") }

    // la catena, con un modello finto
    final class Dette: @unchecked Sendable { var v: [String] = [] }
    let D = Dette()
    let finto: Giro.Chiedi = { a, s, p, c in D.v.append(a); if s == Creatore.soggettoSystem { return "Ape, foglia" }; if s == Creatore.genereSystem || s == Scultura.famigliaSystem { return "1" }; return ape }
    let lib = LibreriaCreati(cartella: FileManager.default.temporaryDirectory.appendingPathComponent("lib-\(UUID().uuidString)"))
    var C = Creatore(catalogo: vero, chiedi: finto, libreria: lib)
    do {
        let s0 = try await C.crea("Perche' l'ape va sulla foglia?", fonti: [])
        ok("catena: la scultura e' spenta, senza foto non si crea niente", s0.creati.isEmpty && s0.falliti == ["ape"] && s0.perche == nil && Creatore.daSole == [.foto], "\(s0)")
        C.foto = { cosa, _ in cosa == "ape" ? FotoCreata.soggetto(cosa, Scontorno(immagine: Data([1]), maschera: Data([1]), area: 0.3, bordi: 0, unico: 1, lato: 900), parti: [], credito: cred, altre: []) : nil }
        let f = try await C.crea("Perche' l'ape va sulla foglia?", fonti: []); ok("catena: crea solo quello che manca, da una foto; il pezzo pronto resta pronto", f.creati.keys.sorted() == ["creato_ape"] && f.creati["creato_ape"]?.via == .foto, "\(f.creati.keys)")
        let z = try await C.crea("", cose: ["ape"], fonti: [], solo: .scultura); ok("rifallo: la strada la sceglie la persona", z.creati["creato_ape"]?.via == .scultura)
        try lib.salva(z.creati["creato_ape"]!)
        D.v = []; let q = try await C.crea("Perche' le api ballano?", fonti: []); ok("libreria: approvato una volta, la volta dopo e' pronto", q.creati["creato_ape"]?.via == .scultura && D.v.count == 1, "\(D.v)")
        ok("libreria: nominato nella domanda, non serve il modello", lib.nominati("Quanto vive un'ape?").keys.sorted() == ["creato_ape"] && lib.nominati("Quanto pesa la Luna?").isEmpty)
        C.foto = { _, _ in nil }; var B = Creatore(catalogo: vero, chiedi: { _, s, _, _ in s == Creatore.genereSystem ? "1" : s == Scultura.famigliaSystem ? "boh" : "x" }); B.foto = C.foto
        let v = try await B.crea("", cose: ["entropia"], fonti: []); ok("se falliscono tutte e due non si finge", v.creati.isEmpty && v.falliti == ["entropia"] && Creatore.nonRiuscito("Non so mostrare X.").contains("foto tua"))
    } catch { ok("catena", false, "\(error)") }
    // persone, marchi, personaggi e idee: risposte vere del 4B, e la foto non si cerca nemmeno
    for (cosa, n, parola) in [("lionel messi", "2", "persona vera"), ("coca-cola", "3", "marca"), ("pikachu", "4", "personaggio"), ("inflazione", "5", "si puo' vedere")] {
        let P = Dette()
        var V = Creatore(catalogo: vero, chiedi: { _, s, _, _ in s == Creatore.soggettoSystem ? cosa : s == Creatore.genereSystem ? n : "1" })
        V.foto = { _, _ in P.v.append("cercata"); return nil }
        let x = try? await V.crea("Perche'?", fonti: [])
        ok("vietato: \(cosa) non si crea, e si dice perche'", x?.creati.isEmpty == true && P.v.isEmpty && x?.perche?.contains(parola) == true && Creatore.nonRiuscito("No.", perche: x?.perche).contains(parola), x?.perche ?? "-")
    }
    let descritti: [(String, Bool)] = [("calciatore argentino", false), ("fisico tedesco (1879-1955)", false), ("casa automobilistica italiana", false), ("linea di smartphone di apple", false), ("specie di pokémon", false), ("personaggio immaginario dei fumetti", false), ("aumento generalizzato dei prezzi", false), ("concetto filosofico", false), ("sentimento di affetto", false), ("cantautrice statunitense", false),
        ("famiglia di uccelli", true), ("strumento musicale", true), ("aeromobile ad ala rotante", true), ("bevanda prodotta dalla fermentazione del malto", true), ("sostanza prodotta dalle api", true), ("strumento di misura del tempo", true), ("strumento medico", true), ("sistema di illuminazione", true), ("", true)]
    for (d, b) in descritti { ok("si puo' cercare in foto: \(d.isEmpty ? "(senza descrizione)" : d) \(b ? "si'" : "no")", FotoCreata.fotografabile(.init(nome: "Cosa", inglese: "Thing", elemento: "", descrizione: d)) == b) }
    ok("si puo' cercare in foto: nome e cognome senza descrizione no", !FotoCreata.fotografabile(.init(nome: "Mario Bianchi", inglese: "Mario Bianchi", elemento: "", descrizione: "")))
    // attacchi: righe storte, enormi, cattive
    for (n, t) in [("vuote", ""), ("solo stanghette", String(repeating: "|", count: 9000)), ("mai finite", String(repeating: "zampa | zampa | 9x9x9 | sopra corpo | 1 | nero\n", count: 60_000)), ("una riga lunga un milione", "corpo | uovo | " + String(repeating: "9", count: 1_000_000) + " | base | 1 | nero"),
                   ("numeri impossibili", "corpo | uovo | \(String(repeating: "9", count: 250))x-5xNaN | base | \(String(repeating: "9", count: 40)) | nero"), ("codice", "<script>alert(1)</script> | uovo | 9x9x9 | base | 1 | nero\n__proto__ | constructor | 9x9x9 | sopra | 1 | nero\n${process.exit()} | uovo | 9x9x9 | sopra | 1 | toString"),
                   ("chi si attacca a se stesso", "a | uovo | 9x9x9 | sopra a | 1 | nero\nb | palla | 9x9x9 | sopra c | 1 | nero\nc | cono | 9x9x9 | sopra b | 1 | nero")] {
        let t0 = Date(); var nn: [String] = []
        for f in [insetto, apparecchio] {
            let r = Scultura.ripara(Scultura.leggi(t, note: &nn), f, note: &nn), c = SoggettoCreato.scultura("prova", righe: r, famiglia: f)
            ok("attacco, righe \(n) (\(f.nome)): bocciate o ripulite, e in fretta", (Scultura.boccia(r, f) != nil || SoggettoCreato.guasti([c.chiave: c]).isEmpty) && r.allSatisfy(Scultura.inElenco) && Date().timeIntervalSince(t0) < 3, "\(SoggettoCreato.guasti([c.chiave: c]).prefix(2)) \(r.count) \(Date().timeIntervalSince(t0))")
        }
    }
    func storto(_ n: String, _ cambia: (inout SoggettoCreato) -> Void, _ x: SoggettoCreato) { var y = x; cambia(&y); ok("attacco, dati: \(n)", !SoggettoCreato.guasti(["creato_x": y]).isEmpty) }
    storto("forma fuori elenco", { $0.righe![1].forma = "constructor" }, s); storto("materiale fuori elenco", { $0.righe![1].mat = "toString" }, s); storto("copie a milioni", { $0.righe![1].quante = 1_000_000 }, s); storto("misura infinita", { $0.righe![1].m = [.infinity, 1, 1] }, s); storto("misura che non e' un numero", { $0.righe![1].m = [.nan, 1, 1] }, s)
    storto("nome lunghissimo", { $0.nome = String(repeating: "a", count: 5000) }, s); storto("parte con un nome cattivo", { $0.parti[0].id = "__proto__" }, s); storto("maschera che e' un disegno SVG", { $0.foto!.maschera = "data:image/svg+xml;base64,AAAA" }, fo); storto("maschera enorme", { $0.foto!.maschera += String(repeating: "A", count: 900_000) }, fo); storto("zona fuori dalla foto", { $0.foto!.zone = ["paletta": [0, 0, 2, 1]] }, fo)
    ok("attacco: quattro soggetti creati in un video no", !SoggettoCreato.guasti(Dictionary(uniqueKeysWithValues: (0..<4).map { ("creato_a\($0)", s) })).isEmpty)
    ok("soggetti: una risposta interminabile non diventa un nome", Creatore.leggiSoggetti(String(repeating: "a", count: 9000), domanda: "").isEmpty)
    ok("piu' cose in una domanda", Creatore.piuCose("Che differenza c'e' fra un'ape e una vespa?") && Creatore.piuCose("Pesa di piu' la balena o il camion?") && !Creatore.piuCose("Perche' le foglie cambiano colore?"))
    ok("la cosa nominata nella domanda", Creatore.nominata("Perché gli orsi vanno in letargo?") == "orsi" && Creatore.nominata("Come fa l'ape a volare?") == "ape" && Creatore.nominata("Perché sogniamo?") == nil && Creatore.nominata("Perché le squadre di calcio sono di undici?") == "squadre")
    do {
        final class Fatte: @unchecked Sendable { var v: [String] = [] }
        let F = Fatte(); var O = Creatore(catalogo: vero, chiedi: { _, s, p, _ in s == Scultura.famigliaSystem ? "boh" : p.hasPrefix("Scrivi al singolare") ? "orso" : "Orologio" }); O.foto = { c, _ in F.v.append(c); return nil }
        _ = try await O.crea("Perché gli orsi vanno in letargo?", fonti: []); ok("vale la cosa della domanda, non quella inventata", F.v == ["orso"], "\(F.v)")
        F.v = []; O = Creatore(catalogo: vero, chiedi: { _, s, p, _ in s == Scultura.famigliaSystem ? "boh" : p.hasPrefix("Scrivi al singolare") ? "cammello" : "Gobba" }); O.foto = { c, _ in F.v.append(c); return nil }
        _ = try await O.crea("Perché i cammelli hanno le gobbe?", fonti: []); ok("prima il soggetto, poi quella del modello", F.v == ["cammello", "gobba"], "\(F.v)")
    } catch { ok("cosa nominata", false, "\(error)") }
    ok("soggetti: una parola vuota non vale", Creatore.leggiSoggetti("motivo, un'ape", domanda: "") == ["ape"], "\(Creatore.leggiSoggetti("motivo, un'ape", domanda: ""))")
    // mai pubblicato da solo finche' nessuno l'ha guardato
    var l = Giro.Lavoro(id: "x", seme: 1, domanda: "d", fonti: []); l.creati = [s.chiave: s, fo.chiave: fo]; l.scena = monta(s, "ali", "accende")
    ok("lavoro: si dice quale soggetto creato si vede", l.creatiUsati.map(\.nome) == ["ape"], "\(l.creatiUsati.map(\.nome))")
    ok("lavoro: la figura da far guardare e' quella intera", l.figura(di: s.chiave).flatMap { f in l.scena?.immagini.first { $0.id == f } }?.parte == "creato_ape.insieme" && l.figura(di: "creato_altro") == nil)
    // conti con la pagina: gli stessi eventi, parte per parte (la prova della pagina rilegge questo file)
    var tutti: [[String: Any]] = []
    let sch = SoggettoCreato.schema(["Ogni pacchetto parte dal telefono e arriva al router.", "I prezzi salgono e il valore dei soldi scende.", "Se sono diversi, il sito blocca l'accesso."].enumerated().map { var q = LettoreSchema($1).proposte()[0].passo; q.id = "p\($0 + 1)"; return q })
    // un oggetto 3D piccolo, coi riquadri di una parte: la pagina ne legge la stessa scheda
    var statua = fo; statua.nome = "statua"; statua.dice = "una statua"; statua.parole = ["statua"]; statua.foto?.credito = nil; statua.foto?.propria = nil; statua.foto?.generata = true
    let tonda = SoggettoCreato.tondo(statua, .init(splat: pallaMacchie(), camera: [0.5, 0.25]))
    ok("un oggetto 3D per la pagina", tonda != nil)
    for x in [s, fo, sch, DisegnoFinto.soggetto] + (tonda.map { [$0] } ?? []) + Scultura.famiglie.map({ f in var n: [String] = []; return SoggettoCreato.scultura(f.nome, righe: Scultura.ripara(Scultura.leggi(f.pulite, note: &n), f, note: &n), famiglia: f) }) {
        let c = x.costruttore
        tutti.append(["creato": try! JSONSerialization.jsonObject(with: Scena.scrittore.encode(x)), "parti": c.parti.mapValues { $0.eventi.keys.sorted() }, "piani": c.piani.sorted(), "ancore": c.ancore.sorted()])
    }
    let dati = try! JSONSerialization.data(withJSONObject: tutti, options: [.sortedKeys]), atteso = K.appendingPathComponent("creati.esempio.json")
    if ProcessInfo.processInfo.environment["RISCRIVI"] != nil { try! dati.write(to: atteso) }
    // Mac e Linux non arrotondano uguale l'ultima cifra: i numeri valgono se sono vicini, il resto deve essere uguale
    func diverso(_ a: Any?, _ b: Any?, _ dove: String = "") -> String? {
        if let x = a as? [String: Any], let y = b as? [String: Any] {
            if Set(x.keys) != Set(y.keys) { return "\(dove): nomi diversi" }
            return x.keys.sorted().lazy.compactMap { diverso(x[$0], y[$0], "\(dove).\($0)") }.first
        }
        if let x = a as? [Any], let y = b as? [Any] { return x.count != y.count ? "\(dove): \(x.count) e \(y.count)" : zip(x, y).enumerated().lazy.compactMap { diverso($1.0, $1.1, "\(dove)[\($0)]") }.first }
        if let x = a as? String, let y = b as? String { return x == y ? nil : "\(dove): \(x.prefix(40)) e \(y.prefix(40))" }
        if let x = a as? NSNumber, let y = b as? NSNumber { return abs(x.doubleValue - y.doubleValue) <= 1e-6 * max(1, abs(x.doubleValue)) ? nil : "\(dove): \(x) e \(y)" }
        return a is NSNull && b is NSNull ? nil : "\(dove): tipi diversi"
    }
    let scarto = diverso(try? JSONSerialization.jsonObject(with: Data(contentsOf: atteso)), try? JSONSerialization.jsonObject(with: dati))
    ok("la pagina prova gli stessi dati (altrimenti RISCRIVI=1)", scarto == nil, scarto ?? "")
}
