import Foundation

// Il regista: quello che si vede deve essere quello che la voce dice. Prima i controlli senza AI (daMontatore), poi quello che l'AI vede senza sapere la frase.
private let pixel = Data(base64Encoded: "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABsSFBcUERsXFhceHBsgKEIrKCUlKFE6PTBCYFVlZF9VXVtqeJmBanGQc1tdhbWGkJ6jq62rZ4C8ybqmx5moq6T/wAALCAAQABABAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/AK9FFFFf/9k=")!
/// Le scene vere dei casi registrati (tools/prove/intero/registrate), come le ha lasciate il giro il 28 dicembre: frase | parte evento piano parola | ... Le cifre sono in lettere, cosi' non servono le schede.
private let vere: [(caso: String, figure: [(String, [String])], frasi: String)] = [
    ("ape", [("ape", ["ali", "zampe", "torace"]), ("fiori", []), ("muscoli", [])], """
        Come fa un'ape a volare?|ape.insieme avvicina medio ape
        Le ali dell'ape battono circa duecentotrenta volte al secondo.|ape.ali accende medio ali
        A ogni colpo le ali si girano e spingono l'aria verso il basso.|ape.ali scorre medio spingono
        Così l'ape sale, anche se le ali sono piccole.|ape.insieme solleva intero sale
        Dentro il torace i muscoli tirano e lasciano andare, e muovono le ali.|muscoli.insieme avvicina intero muscoli
        Mentre vola sui fiori, il polline si attacca ai peli del corpo.|fiori.insieme avvicina intero fiori
        Poi l'ape porta il polline sulle zampe di dietro fino all'alveare.|ape.zampe accende medio zampe
        """),
    ("frigo", [("cibi", []), ("compressore", ["motore"]), ("frigorifero", ["griglia", "tubo"]), ("frigorifero dentro", [])], """
        Come fa un frigorifero a raffreddare?|frigorifero.insieme avvicina medio frigorifero
        Un gas gira in un tubo chiuso fra l'interno e il retro del frigorifero.|frigorifero.tubo avvicina medio tubo|frigorifero_dentro.insieme sorvola medio frigorifero
        In basso il compressore schiaccia il gas, che si scalda.|compressore.insieme scalda intero compressore
        Nella griglia sul retro il gas cede il calore all'aria della cucina.|frigorifero.insieme avvicina medio griglia
        Poi il gas si allarga e diventa freddissimo.|frigorifero.insieme sorvola macro gas
        Così assorbe il calore dei cibi dentro il frigorifero.|cibi.insieme propaga intero cibi
        Se la porta resta aperta entra aria calda, e il compressore lavora di più.|compressore.insieme avvicina intero compressore
        Il frigorifero porta fuori il calore dei cibi con un gas che gira in un tubo.|frigorifero.insieme avvicina intero frigorifero|cibi.insieme avvicina intero cibi
        """),
    ("fulmine", [], """
        Come nasce un fulmine?|nuvola.fulmine scocca medio fulmine
        Dentro la nuvola il vento spinge in alto i cristalli di ghiaccio, e la grandine cade.|nuvola.insieme avvicina medio nuvola|nuvola.gocce unisce medio grandine
        Il ghiaccio e la grandine si scontrano, e si caricano di elettricità.|nuvola.nube avvicina medio ghiaccio|nuvola.cariche riempie medio caricano
        La parte bassa della nuvola si riempie di carica negativa.|nuvola.cariche avvicina medio carica
        Quando la carica è troppa, una scarica scende dalla nuvola verso il suolo.|nuvola.cariche riempie intero carica|nuvola.fulmine scocca intero scarica
        Il fulmine scalda l'aria fino a circa trentamila gradi.|nuvola.fulmine avvicina medio fulmine
        L'aria caldissima si allarga di colpo, e si sente il tuono.|nuvola.tuono avvicina medio tuono
        Il fulmine nasce quando nella nuvola si accumula troppa carica elettrica.|nuvola.nube avvicina intero fulmine|nuvola.cariche riempie macro accumula
        """),
    ("piramide", [("barche", []), ("piramide", ["punta", "base", "corridoio"]), ("rampe", []), ("scalpelli", []), ("slitte", [])], """
        Come è stata costruita la piramide di Cheope?|piramide.insieme avvicina medio piramide
        La piramide di Cheope è fatta di circa due milioni di blocchi di pietra.|piramide.insieme sorvola macro piramide
        Ogni blocco pesa in media due tonnellate, più di un'automobile.|piramide.insieme avvicina medio automobile
        Prima gli operai spianano la roccia del terreno, e la base diventa piatta.|piramide.insieme sorvola macro operai|piramide.base accende medio base
        Poi tagliano la pietra nella cava con scalpelli di rame e martelli.|scalpelli.insieme avvicina intero scalpelli
        Il granito delle stanze interne arriva da lontano, con le barche lungo il Nilo.|barche.insieme avvicina intero barche
        Gli operai caricano i blocchi su slitte di legno e li trascinano sulla sabbia.|slitte.insieme avvicina intero slitte
        La sabbia viene bagnata, perché così diventa più dura e la slitta scivola meglio.|slitte.insieme sorvola macro slitta
        Per salire si usano delle rampe di terra e mattoni.|rampe.insieme avvicina intero rampe
        Quando la piramide cresce, le rampe diventano più lunghe e più alte.|piramide.insieme forma intero cresce|piramide.insieme sorvola intero lunghe
        Alla fine i gradoni vengono coperti con lastre di calcare bianco e liscio.|piramide.insieme ricopre medio coperti
        Le rampe vengono tolte e la piramide brilla al sole.|rampe.insieme avvicina intero rampe
        Ci lavorano circa ventimila operai per circa venti anni.|piramide.insieme allontana intero lavorano
        Così, blocco dopo blocco, le slitte e le rampe hanno alzato la piramide di Cheope.|slitte.insieme avvicina intero slitte|piramide.insieme avvicina macro piramide
        """),
    ("sottomarino", [("alto", ["torretta", "scafo"]), ("bombola", ["valvola", "serbatoio"]), ("sfoghi", ["torretta", "scafo"]), ("sottomarino", ["torretta", "scafo", "casse_zavorra"])], """
        Come fa un sottomarino a scendere e a risalire?|sottomarino.insieme avvicina medio sottomarino
        Attorno allo scafo ci sono le casse di zavorra, grandi serbatoi da riempire d'acqua o d'aria.|sottomarino.casse_zavorra avvicina medio casse|sottomarino.insieme allontana intero riempire
        In superficie le casse sono piene d'aria, e il sottomarino galleggia.|sottomarino.casse_zavorra avvicina medio casse|sottomarino.insieme galleggia intero galleggia
        Galleggia perché pesa meno dell'acqua che sposta con il suo scafo.|sottomarino.insieme galleggia medio Galleggia
        Per immergersi si aprono gli sfoghi in alto, e l'aria esce dalle casse.|sfoghi.insieme libera intero sfoghi
        Intanto l'acqua di mare entra dal basso e riempie le casse di zavorra.|sottomarino.insieme sorvola medio acqua|sottomarino.casse_zavorra riempie medio riempie
        Così il sottomarino diventa più pesante dell'acqua che sposta, e comincia a scendere.|sottomarino.insieme allontana medio sottomarino|sottomarino.insieme cade medio scendere
        Quando il peso è uguale alla spinta dell'acqua, il sottomarino resta fermo alla stessa profondità.|sottomarino.insieme allontana medio sottomarino
        Piccole casse di assetto spostano l'acqua verso prua o verso poppa e tengono lo scafo orizzontale.|sottomarino.insieme allinea intero assetto|sottomarino.scafo accende medio scafo
        A trecento metri di profondità l'acqua preme con circa trenta chilogrammi su ogni centimetro quadrato.|sottomarino.insieme spinge intero preme|sottomarino.insieme sorvola intero centimetro
        Ma la forma rotonda distribuisce la pressione, e lo scafo d'acciaio non si schiaccia.|sottomarino.insieme spinge intero pressione|sottomarino.insieme avvicina intero schiaccia
        L'elica a poppa spinge l'acqua indietro, e così il sottomarino avanza.|sottomarino.insieme sorvola macro sottomarino
        Mentre avanza, i timoni orizzontali lo guidano verso l'alto o verso il basso.|alto.insieme avvicina intero alto
        Per riemergere, l'aria compressa delle bombole spinge fuori l'acqua dalle casse di zavorra.|bombola.insieme avvicina intero bombole
        Il sottomarino torna leggero e sale: scende con l'acqua nelle casse e risale con l'aria.|sottomarino.insieme solleva intero sale|sottomarino.casse_zavorra avvicina medio casse
        """),
    ("wifi", [("metallo", []), ("muri", []), ("router", ["antenne"]), ("telefono", [])], """
        Perché il wi-fi passa attraverso i muri?|muri.insieme propaga intero muri
        Il router manda onde radio in tutte le direzioni.|router.insieme propaga intero router
        Il telefono riceve quelle onde, senza nessun filo.|telefono.insieme propaga intero telefono
        Le onde radio sono molto più lunghe della luce, e attraversano il legno e il mattone.|telefono.insieme propaga medio lunghe
        A ogni muro una parte dell'onda viene assorbita, e il segnale diventa più debole.|muri.insieme propaga intero muro
        Il metallo riflette le onde radio.|metallo.insieme propaga intero metallo
        """),
]

/// Una scena da poche righe. Le figure sono finte ma con nomi e parti veri; un evento che questa versione non ha diventa uno che c'e'.
func scenaRegista(_ caso: String, _ figure: [(String, [String])], _ righe: [String]) -> (g: Giro, l: Giro.Lavoro)? {
    let sg = Scontorno(immagine: pixel, maschera: pixel, area: 0.3, bordi: 0, unico: 1, lato: 900)
    var creati: [String: SoggettoCreato] = [:]
    for (n, p) in figure.prefix(SoggettoCreato.maxCreati) { let c = FotoCreata.soggetto(n, sg, parti: p.enumerated().map { ($1.replacingOccurrences(of: "_", with: " di "), [0.1, 0.1 * Double($0), 0.9, 0.5 + 0.1 * Double($0)]) }, credito: nil, altre: []); creati[c.chiave] = c }
    let C = vero.con(creati), g = Giro(catalogo: C, controllo: ControlloScena(catalogo: C), chiedi: { _, _, _, _ in "1" })
    var sog: [String: Scena.Soggetto] = [:], frasi: [Scena.Frase] = []
    for (i, r) in righe.enumerated() {
        let x = r.trimmingCharacters(in: .whitespaces).components(separatedBy: "|")
        var f = Scena.Frase(id: "F\(i + 1)", testo: x[0], detto: x[0])
        for (k, m) in x.dropFirst().enumerated() {
            let q = m.split(separator: " ").map(String.init), d = q[0].split(separator: ".").map(String.init)
            let nome = creati["creato_" + d[0]] != nil ? "creato_" + d[0] : vero.costruttori[d[0]] != nil ? d[0] : creati.keys.sorted { a, _ in a.contains("piramide") || a.contains("sottomarino") }.first!
            let s = Scena.Soggetto(costruttore: nome, parametri: [:]), parti = C.parti(s), parte = parti.contains(d[1]) ? d[1] : parti.first { $0.hasPrefix(d[1].prefix(5)) } ?? "insieme", sa = C.parte(s, parte)?.eventi ?? [:]
            sog[nome] = s
            f.immagini.append(.init(id: "I\(k)", parola: q[3], parte: nome + "." + parte, evento: sa[q[1]] != nil ? q[1] : sa["propaga"] != nil ? "propaga" : "accende", prima: "prima", dopo: "dopo", taglio: "frase", vista: .init(piano: q[2], ambiente: "vuoto", lato: "tre_quarti", mossa: "entra")))
        }
        frasi.append(f)
    }
    var s = Scena(id: "regista", catalogo: C.impronta, seme: 3, domanda: frasi[0].testo, risposta: "La risposta breve.", struttura: "catena", aspetto: .init(tinta: vero.tinte.keys.sorted()[0], luce: "studio_nero", ritmo: "calmo"), fatti: [], soggetti: sog, atti: [])
    var k = 0
    for (a, n) in Giro.atti(frasi.map { _ in true }).enumerated() { s.atti.append(.init(id: "A\(a + 1)", causa: "perche' succede", continua: false, frasi: Array(frasi[k..<(k + n)]))); k += n }
    s.creati = C.creati(usati: sog); s.rinumera()
    guard case .success(let z) = Compilatore(C, controllo: g.controllo).verificata(s) else { ok("regista: la scena di partenza (\(caso))", false, "\(g.controllo.controlla(s).filter(\.blocca).prefix(3))"); return nil }
    var l = Giro.Lavoro(id: "regista", seme: 3, domanda: frasi[0].testo, fonti: []); l.scena = z; l.creati = creati
    return (g, l)
}

func provaRegista() async {
    func parti(_ l: Giro.Lavoro?) -> [String] { l?.scena?.immagini.map { $0.parte.replacingOccurrences(of: "creato_", with: "") } ?? [] }
    func sana(_ g: Giro, _ l: Giro.Lavoro?, come prima: Giro.Lavoro) -> Bool { l?.scena.map { s in g.controllo.controlla(s).filter(\.blocca).isEmpty && s.frasi.map(\.testo) == prima.scena!.frasi.map(\.testo) && s.immagini.count == prima.scena!.immagini.count && s.frasi.allSatisfy { !$0.immagini.isEmpty } } ?? false }

    // 1. l'aereo mentre la voce parla dell'ape
    let volo = ["Come fa un'ape a volare?|ape.insieme avvicina medio ape", "Le ali dell'ape battono molto in fretta.|aereo.insieme avvicina medio ali", "L'aria viene spinta verso il basso.|ape.insieme sorvola medio aria", "Così sale, senza motore.|ape.insieme avvicina macro sale", "Un aereo invece ha bisogno di velocità.|aereo.insieme avvicina intero aereo"]
    if let (g, l) = scenaRegista("ape e aereo", [("ape", ["ali"]), ("aereo", ["ali", "motore"])], volo) {
        let r = g.daMontatore(l)
        ok("regista: la voce dice ape, si vede l'ape", parti(r?.lavoro) == ["ape.insieme", "ape.insieme", "ape.insieme", "ape.insieme", "aereo.insieme"] && r?.perche.map(\.frase) == ["F2"] && sana(g, r?.lavoro, come: l), "\(parti(r?.lavoro)) \(r?.perche ?? [])")
        ok("regista: agganciata alla parola che la nomina", r?.lavoro.scena?.frasi[1].immagini[0].parola == "ape")
        ok("regista: rimessa a posto, non c'e' altro", r.map { g.daMontatore($0.lavoro) == nil } == true)
        ok("regista: una frase gia' guardata la decide la persona", g.daMontatore(l, gia: [l.scena!.frasi[1].testo]) == nil)
        var mia = l; mia.mie = ["F2"]
        ok("regista: una frase riscritta dalla persona non si tocca", g.daMontatore(mia) == nil)
    }
    // 2. la piramide sempre uguale mentre si nomina la slitta che c'e' gia'
    let cava = ["Come è stata costruita la piramide?|piramide.insieme avvicina medio piramide", "Gli operai tagliano la pietra nella cava.|piramide.insieme avvicina medio pietra", "Poi caricano i blocchi sulle slitte.|piramide.insieme avvicina medio blocchi", "Li tirano sulla sabbia bagnata.|piramide.insieme avvicina medio sabbia", "La piramide sale un gradino alla volta.|piramide.insieme avvicina medio gradino", "Alla fine brilla al sole.|piramide.insieme avvicina medio sole"]
    if let (g, l) = scenaRegista("piramide ripetuta", [("piramide", ["base"]), ("slitte", [])], cava) {
        let r = g.daMontatore(l)
        let v: [String] = (r?.lavoro.scena?.immagini ?? []).map { m -> String in "\(m.parte)\(m.vista.piano)\(m.evento)" }
        let treUguali: Bool = v.count > 2 && (2..<v.count).contains { (i: Int) -> Bool in v[i] == v[i - 1] && v[i] == v[i - 2] }
        ok("regista: la slitta nominata si vede, anche se non era in scena", parti(r?.lavoro).firstIndex(of: "slitte.insieme") == 2 && parti(r?.lavoro).filter { $0 == "slitte.insieme" }.count == 1 && r?.lavoro.scena?.creati?["creato_slitte"] != nil, "\(parti(r?.lavoro))")
        ok("regista: mai tre volte di fila la stessa inquadratura", v.count == 6 && !treUguali && sana(g, r?.lavoro, come: l), "\(v)")
        var alterna: [String] = cava
        for i in stride(from: 2, to: cava.count, by: 3) { alterna[i] = cava[i].replacingOccurrences(of: "medio", with: "macro") }
        ok("regista: due di fila non sono ancora un difetto", scenaRegista("due", [("piramide", ["base"])], alterna).map { $0.g.daMontatore($0.l) == nil } == true)
        // un cartello che non si muove, unica immagine della frase: resta la cosa che la sua parola dice, solo se e' gia' nel video
        for (n, attesa) in [(0, "piramide.insieme"), (5, nil)] as [(Int, String?)] {
            guard var s = l.scena, s.immagini.count == 6 else { ok("regista: cartello fermo", false); continue }
            let id: String = s.immagini[n].id
            for a in s.atti.indices { for f in s.atti[a].frasi.indices { for i in s.atti[a].frasi[f].immagini.indices where s.atti[a].frasi[f].immagini[i].id == id { s.atti[a].frasi[f].immagini[i].parte = "schema.p1"; s.atti[a].frasi[f].immagini[i].evento = "propaga" } } }
            let x: Scena? = Giro.semplice(s, id, Compilatore(g.catalogo, controllo: g.controllo), giro: 0), m = x?.immagini.first { $0.id == id }
            ok("regista: un cartello fermo diventa la cosa detta, mai una a caso", m?.parte == attesa.map { "creato_" + $0 }, "\(n) \(m?.parte ?? "niente")")
        }
    }
    // 3. nominare non vuol dire mostrare
    for (che, frase) in [("un paragone", "Pesa più di una slitta piena."), ("un altro paragone", "È lunga come una slitta."), ("una cosa che non c'e'", "La costruirono senza slitte."), ("il materiale", "È fatta di slitte vecchie."), ("nominate tutte e due", "La piramide cresce grazie alle slitte.")] {
        let lunga: Substring = frase.split(separator: " ").first { $0.count > 4 }!
        let r: [String] = [cava[0], "\(frase)|piramide.insieme sorvola macro \(lunga)", cava[1], cava[5].replacingOccurrences(of: "medio", with: "intero")]
        ok("regista: \(che) non cambia la figura", scenaRegista(che, [("piramide", ["base"]), ("slitte", [])], r).map { $0.g.daMontatore($0.l) == nil } == true)
    }
    // 3b. che cosa ha visto l'AI: parole vere del 4B davanti a queste figure (28 dicembre)
    let rampe = Giro.Attesa(nome: "rampa", parole: ["rampa"], scelte: ["barche", "piramide", "rampa"], giusta: 3), ape = Giro.Attesa(nome: "ape", parole: ["ape", "ali"], scelte: ["ape", "muscoli"], giusta: 1), schema = Giro.Attesa(nome: "schema", parole: ["magma", "sale"], scelte: [], giusta: 0)
    ok("regista: riconosciuta, per nome o per un suo pezzo", Giro.primoSguardo("VEDO: rampa\nQUANTI: 1", rampe) == .bene && Giro.primoSguardo("VEDO: ali\nQUANTI: 2", ape) == .bene)
    ok("regista: un altro nome e' un dubbio, non un difetto", Giro.primoSguardo("VEDO: un'astronave\nQUANTI: 1", ape) == .dubbio && Giro.primoSguardo("VEDO: nessun oggetto\nQUANTI: 0", ape) == .dubbio)
    ok("regista: una forma senza nome non boccia (rampa e slitta vere)", Giro.primoSguardo("VEDO: un triangolo\nQUANTI: 1", rampe) == .bene && Giro.primoSguardo("VEDO: striscia\nQUANTI: 1", rampe) == .bene)
    ok("regista: decide la seconda domanda", Giro.secondoSguardo("1", ape) == nil && Giro.secondoSguardo("3", ape) != nil && Giro.secondoSguardo("2", ape)?.contains("muscoli") == true)
    ok("regista: una risposta che non si capisce non boccia", Giro.primoSguardo("boh", ape) == .bene && Giro.secondoSguardo("non saprei", ape) == nil && Giro.secondoSguardo("9", ape) == nil)
    ok("regista: la figura doppia", { if case .male = Giro.primoSguardo("VEDO: rampe\nQUANTI: 2", rampe) { true } else { false } }())
    ok("regista: i cubetti al posto del magma si', i blocchi di cui parla la frase no", { if case .male = Giro.primoSguardo("VEDO: cubi arancioni\nQUANTI: 8", schema) { true } else { false } }() && Giro.primoSguardo("VEDO: blocchi\nQUANTI: 8", .init(nome: "schema", parole: ["blocchi"], scelte: [], giusta: 0)) == .bene)
    ok("regista: niente frase nelle domande", !Giro.registaPrompt().contains("frase") && Giro.sceltaPrompt(["ape", "muscoli"]).contains("3 = nessuna"))

    // 3c. "muscoli" disegnato come un'astronave: allontanarsi non serve, la frase nomina anche il torace dell'ape
    if let (g, l) = scenaRegista("muscoli", [("ape", ["ali", "torace"]), ("muscoli", [])], ["Come fa un'ape a volare?|ape.insieme avvicina medio ape", "Le ali battono in fretta.|ape.ali accende medio ali", "Dentro il torace i muscoli tirano e lasciano andare.|muscoli.insieme avvicina intero muscoli", "L'aria va verso il basso.|ape.insieme sorvola macro aria"]) {
        let m = g.altraFigura(l, "I3", giro: 0)?.scena?.immagini[2]
        ok("regista: una figura che non si riconosce lascia il posto a un'altra che la frase nomina", m?.parte.hasPrefix("creato_ape.") == true && m?.parola == "torace", "\(m?.parte ?? "-") \(m?.parola ?? "-")")
        ok("regista: l'attesa ha le figure del video e quella giusta", g.attesa(l, "I3").map { $0.scelte == ["ape", "muscoli"] && $0.giusta == 2 } == true)
    }

    // 4. i falsi allarmi sulle scene vere: ogni cambio qui sotto e' stato guardato a mano, uno in piu' e' un falso allarme
    let giusti = ["piramide F10 rampe.insieme"]
    var viste = 0, cambi: [String] = []
    for (caso, figure, righe) in vere {
        let F = SoggettoCreato.maxCreati < 5 ? figure.sorted { a, b in ["piramide", "slitte", "rampe", "sottomarino", "bombola", "frigorifero"].contains(a.0) && !["piramide", "slitte", "rampe", "sottomarino", "bombola", "frigorifero"].contains(b.0) } : figure
        guard let (g, l) = scenaRegista(caso, F, righe.split(separator: "\n").map(String.init)) else { continue }
        viste += l.scena!.immagini.count
        guard let r = g.daMontatore(l) else { continue }
        for (a, b) in zip(l.scena!.immagini, r.lavoro.scena!.immagini) where a != b { cambi.append("\(caso) \(l.scena!.frasi.first { $0.immagini.contains { $0.id == a.id } }!.id) \(b.parte.replacingOccurrences(of: "creato_", with: ""))") }
    }
    ok("regista: le scene vere giuste non si toccano", viste == 75 && Set(cambi).isSubset(of: giusti), "\(viste) immagini, \(cambi)")
    await provaCiclo()
}
