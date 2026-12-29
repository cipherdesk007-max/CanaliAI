import Foundation

/// Una JPEG bianca di 16x16.
let bianca16 = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABsSFBcUERsXFhceHBsgKEIrKCUlKFE6PTBCYFVlZF9VXVtqeJmBanGQc1tdhbWGkJ6jq62rZ4C8ybqmx5moq6T/wAALCAAQABABAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/AOmooor/2Q=="

/// Il modello di testo finto per le domande corte di FiguraGenerata: un vulcano da tagliare e una conchiglia da guardare da fuori. nil = la domanda e' di un altro.
func pennaFigure(_ s: String, _ p: String, tagliato: Bool = true) -> String? {
    typealias F = FiguraGenerata
    let v = p.contains("vulcano") || p.contains("volcano"), c = p.contains("conchiglia") || p.contains("seashell")
    if s == F.system { return v ? "CAPIRE: il magma sale\nPARTI: cratere, camino\nPARTI IN INGLESE: crater, vent" : c ? "CAPIRE: cresce\nPARTI: spirale\nPARTI IN INGLESE: spiral" : "boh" }
    if s == F.systemInglese {
        if p.contains("NAME:") { return v ? "NAME: volcano\nCOLOUR: gray rock" : c ? "NAME: seashell\nCOLOUR: cream shell" : "boh" }
        return v ? "1. crater | dark rock | at the top\n2. vent | gray rock | on the axis" : "1. spiral | cream shell | on the outer face"
    }
    return s == F.systemParola ? (tagliato && v ? "INSIDE" : "OUTSIDE") : nil
}

// Le figure disegnate dall'AI: descrizione, giudizio, secondo tentativo, ritorno alla foto, posto nella scena. Modello, pittore, Vision e occhio sono finti.
func provaGenerata() async {
    typealias F = FiguraGenerata
    let vero = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
    let bianca = Data(base64Encoded: bianca16)!
    /// Un PNG finto: solo le misure, che e' quello che il controllo legge.
    @Sendable func png(_ w: Int, _ h: Int) -> Data { func b(_ n: Int) -> [UInt8] { [UInt8(n >> 24 & 255), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)] }; return Data([0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82] + b(w) + b(h) + [8, 0, 0, 0, 0, 0, 0, 0, 0]) }
    let buona = Scontorno(immagine: bianca, maschera: bianca, area: 0.4, bordi: 0, unico: 1, lato: 400, griglia: [Double](repeating: 1, count: 576))

    // descrizione
    let raw = "NOME: Water Strider\nVISTA: FUORI\nASPETTO: slim brown insect with six long thin legs, a woman holding it, two short antennae, NASA emblem, small labels with text. Glossy oval body\nPARTI: zampe, corpo, antenne, gerride"
    let d = F.leggi(raw, cosa: "gerride")
    ok("descrizione: nome inglese, parti italiane", d?.inglese == "water strider" && d?.parti == ["zampe", "corpo", "antenne"] && d?.dentro == false, "\(d as Any)")
    ok("descrizione: persone, nomi propri e scritte si tolgono, il resto vale", d?.aspetto == "slim brown insect with six long thin legs, two short antennae. Glossy oval body", d?.aspetto ?? "-")
    ok("descrizione: numeri e asterischi davanti non contano", F.leggi("1. **NOME**: the Heart (organ)\n2. **VISTA**: DENTRO\n3. ASPETTO: red muscle\n4. PARTI: valvole", cosa: "cuore").map { $0.inglese == "heart" && $0.dentro && $0.parti == ["valvole"] } == true, "\(F.leggi("1. **NOME**: the Heart (organ)\n2. **VISTA**: DENTRO\n3. ASPETTO: red muscle\n4. PARTI: valvole", cosa: "cuore") as Any)")
    ok("descrizione: la frase dice \"all'interno\", si vede tagliato", F.leggi("NOME: volcano\nVISTA: FUORI", cosa: "vulcano", frasi: ["All'interno del vulcano il magma sale."])?.dentro == true)
    for (n, c) in [("Mickey Mouse", "topo"), ("iPhone", "telefono"), ("a young woman", "nuotatrice"), ("Ferrari sports car", "auto"), ("shoe", "scarpa Nike"), ("", "x"), ("你好", "x"), ("very long name with five words", "x")] { ok("descrizione: \"\(n)\" no", F.leggi("NOME: \(n)\nASPETTO: red", cosa: c) == nil) }
    ok("descrizione: il cuore umano si', non e' una persona", F.leggi("NOME: human heart\nASPETTO: red", cosa: "cuore") != nil)
    if let d {
        let t = F.testo(d), v = F.testo(.init(cosa: "vulcano", inglese: "volcano", dentro: true))
        ok("disegno: una cosa sola, intera, su bianco puro, stesso stile per tutte", t.hasPrefix("A single water strider") && t.contains("fully visible") && t.contains("pure white") && t.hasSuffix(F.stile + ".") && v.hasSuffix(F.stile + ".") && v.contains("cutaway") && !t.contains("cutaway"), t)
        ok("disegno: non si nominano scritte, neanche per dire no", ![t, v, F.corretta(d, .scritte), F.corretta(d, .persona)].contains { $0.range(of: #"\b(?:text|letters?|labels?|logo|no|without|person|people)\b"#, options: [.regularExpression, .caseInsensitive]) != nil })
        ok("correzione: ogni difetto cambia la descrizione", Set([F.Difetto.sagoma, .bucata, .attorno("acqua"), .tagliata, .piccola, .aPezzi, .persona, .scritte, .altro("ragno")].map { F.corretta(d, $0) } + [t]).count == 10)
        ok("correzione: se non si riconosce resta solo il nome", !F.corretta(d, .altro("ragno")).contains("antennae") && F.corretta(d, .altro("ragno")).contains("typical water strider"))
    }

    // le domande corte: la vista viene dai pezzi
    do {
        func pz(_ n: String, _ i: String, _ dentro: Bool) -> F.Pezzo { .init(inglese: n, italiano: i, nascosto: dentro) }
        func fatta(_ nome: String, _ P: [F.Pezzo], _ frasi: [String] = []) -> F.Descrizione? { F.leggi(F.descritta(nome, P, frasi: frasi), cosa: "x", frasi: frasi) }
        let dente = fatta("tooth", [pz("enamel", "smalto", false), pz("dentin", "dentina", true), pz("nerve", "nervo", true)])
        ok("vista: due pezzi nascosti, si taglia e si nominano tutti", dente?.dentro == true && dente?.aspetto == "Inside: enamel, dentin, nerve" && dente?.parti == ["smalto", "dentina", "nervo"], "\(dente as Any)")
        let ape = fatta("honey bee", [pz("proboscis", "proboscide", false), pz("stomach", "stomaco", true)])
        ok("vista: un pezzo nascosto solo non fa tagliare un'ape, e non si nomina", ape?.dentro == false && ape?.aspetto == "Clearly visible: proboscis" && ape?.parti == ["proboscide"], "\(ape as Any)")
        ok("vista: \"all'interno\" taglia, e il pezzo si dice dentro", fatta("pyramid", [pz("chamber", "camera", false)], ["All'interno c'e' una camera."]).map { $0.dentro && $0.aspetto == "Inside: chamber" } == true)
        ok("vista: senza pezzi resta il nome", fatta("bread", []).map { !$0.dentro && $0.aspetto.isEmpty && F.testo($0).hasPrefix("A single bread") } == true)
        let P = F.pezzi(["parti": "pistone, scintilla, carica", "parti in inglese": "Piston (steel), spark, charge, engine"], nome: "engine")
        ok("pezzi: i due elenchi restano appaiati, al massimo tre", P.map(\.inglese) == ["piston", "spark", "charge"] && P.map(\.italiano) == ["pistone", "scintilla", "carica"], "\(P)")
        let Q = F.colPosto(P, "1. **piston** | silver steel | inside the cylinder\n2. spark\n3. charge | TINY | everywhere")
        ok("pezzi: chi non si vede a occhio nudo o non ha la sua riga si toglie", Q.map(\.inglese) == ["piston"] && Q.first?.posto == "inside the cylinder", "\(Q)")
        ok("pezzi: un elenco sotto la chiave vale come le virgole", F.righe("CAPIRE: x\nPARTI IN INGLESE:\n- crater\n- vent")["parti in inglese"] == "crater, vent")
        ok("una cosa bianca si disegna sul grigio, e il colore non si dice", F.testo(.init(cosa: "x", inglese: "refrigerator", colore: "white metal")).contains("medium gray") && !F.testo(.init(cosa: "x", inglese: "refrigerator", colore: "white metal")).contains("white"))
        final class Dette: @unchecked Sendable { var p: [String] = [] }; let D = Dette()
        var a = F(chiedi: { _, s, p, _ in D.p.append(p); return pennaFigure(s, p) ?? "" }, disegna: { _, _ in [] }, foto: FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { _ in nil }, guarda: { _, _, _ in "" }))
        a.inglese = { _ in "Volcano" }
        let x = try await a.descrivi(.init(cosa: "vulcano", frasi: ["Il magma sale."]), domanda: "Cosa c'e' in un vulcano?")
        ok("domande corte: dalla cosa alla descrizione", x?.inglese == "volcano" && x?.dentro == true && x?.parti == ["cratere", "camino"] && x?.colore == "gray rock" && D.p.count == 5 && D.p[1].contains("encyclopedia page: Volcano") && D.p[1].contains("Il magma sale."), "\(x as Any) \(D.p.count)")
        D.p = []; let no = try await a.descrivi(.init(cosa: "scarpa Nike"), domanda: ""); ok("una marca si ferma prima di chiedere", no == nil && D.p.isEmpty)
    } catch { ok("domande corte", false, "\(error)") }

    // Vision
    func v(_ f: (inout Scontorno) -> Void) -> F.Difetto? { var s = buona; f(&s); return F.difetto(s) }
    ok("sagoma: intera si', tagliata, minuscola, a pezzi, piena, con un volto o una scritta no", v { _ in } == nil && v { $0.bordi = 1 } == .tagliata && v { $0.area = 0.02 } == .piccola && v { $0.unico = 0.5 } == .aPezzi && v { $0.area = 0.97; $0.bordi = 4 } == .sagoma && v { $0.volti = 1 } == .persona && v { $0.testo = 0.1 } == .scritte)

    // la catena: il pittore scrive nel "disegno" la descrizione, Vision la porta avanti, l'occhio risponde guardando quella
    final class Diario: @unchecked Sendable { var testi: [[String]] = [], semi: [UInt64] = [], note: [String] = [], domande: [String] = [], cercate: [String] = [] }
    let D = Diario()
    let penna: Giro.Chiedi = { _, s, p, _ in
        if let r = pennaFigure(s, p) { return r }
        return s == Creatore.genereSystem || s == Scultura.famigliaSystem ? "1" : ""
    }
    func occhio(_ r: @escaping @Sendable (_ disegno: String, _ domanda: String) throws -> String) -> FotoCreata {
        FotoCreata(cerca: { c in D.cercate.append(c); return nil }, scarica: { _ in nil }, scontorna: { x in var s = buona; s.ritaglio = x; if String(decoding: x, as: UTF8.self).contains("TAGLIATA") { s.bordi = 2 }; return s },
                   guarda: { im, q, _ in D.domande.append(q); return try r(String(decoding: im[0], as: UTF8.self), q) })
    }
    @Sendable func vede(_ t: String, _ q: String) -> String {
        let it = t.contains("volcano") ? "Vulcano" : "Conchiglia", en = t.contains("volcano") ? "Volcano" : "Shell"
        return q == FotoCreata.domandaCiecaInglese ? en : q == FotoCreata.domandaCieca ? it : q == FotoCreata.domandaMarchio ? "NO" : q.hasPrefix("Scrivi quattro righe") ? "\(it)\nSI\nSI\nNO" : "[]"
    }
    let pittore: @Sendable ([String], UInt64) async throws -> [Data] = { t, s in D.testi.append(t); D.semi.append(s); return t.map { Data($0.utf8) } }
    var f = F(chiedi: penna, disegna: pittore, foto: occhio(vede), log: { D.note.append($0) })
    let due: [F.Richiesta] = [.init(cosa: "vulcano"), .init(cosa: "conchiglia")]
    do {
        let x = try await f.crea(due, domanda: "Perché?", seme: 5)
        ok("catena: tutte insieme, una volta sola", D.testi.count == 1 && D.testi[0].count == 2 && D.testi[0][0].contains("volcano") && D.testi[0][1].contains("seashell") && D.semi == [5] && x.count == 2, "\(D.testi) \(x.keys)")
        let s = x["vulcano"]
        ok("catena: non e' una foto e non ha un autore", s?.foto?.generata == true && s?.foto?.credito == nil && s?.foto?.propria == nil && s?.foto?.profondita == nil && s?.foto?.inglese == "volcano" && s?.via == .foto && s?.comeFatto == "con una figura disegnata dall'AI")
        ok("scheda: dice che l'ha disegnata l'AI, e in descrizione non c'e' nessun credito", s?.costruttore.schedaVisiva?.semplificato?.first?.contains("disegnata dall'AI") == true && s?.costruttore.crediti == nil, "\(s?.costruttore.schedaVisiva?.semplificato ?? [])")
        ok("dati: passano il controllo, e il JSON porta i due campi", s.map { SoggettoCreato.guasti([$0.chiave: $0]).isEmpty } == true && s.flatMap { try? String(decoding: Scena.scrittore.encode($0), as: UTF8.self) }?.contains("\"generata\"") == true)
        if let s {
            func no(_ g: (inout SoggettoCreato) -> Void) -> Bool { var y = s; g(&y); return !SoggettoCreato.guasti([y.chiave: y]).isEmpty }
            ok("dati: un autore finto, \"foto tua\", o niente provenienza no", no { $0.foto?.credito = .init(id: "x", titolo: "t", autore: "a", licenza: "CC0", archivio: "x", pagina: "https://esempio.it") } && no { $0.foto?.propria = true } && no { $0.foto?.generata = nil })
            ok("dati: la profondita' e' una PNG dentro la scena, mai un indirizzo", no { $0.foto?.profondita = "https://esempio.it/p.png" } && no { $0.foto?.profondita = "data:image/png;base64," + String(repeating: "A", count: 1_700_000) } && no { $0.foto?.profondita = "data:image/png;base64,iVBORw0KGgo=" })
            func mappa(_ w: Int, _ h: Int) -> String { "data:image/png;base64," + png(w, h).base64EncodedString() }
            ok("dati: la mappa ha la stessa cornice della figura (scarto 4%), se no si scarta qui e non ferma la pagina", !no { $0.foto?.profondita = mappa(392, 392) } && !no { $0.foto?.profondita = mappa(404, 392) } && no { $0.foto?.profondita = mappa(412, 392) } && no { $0.foto?.profondita = mappa(200, 392) } && no { $0.foto?.profondita = mappa(12, 12) } && no { $0.foto?.profondita = mappa(3000, 3000) } && no { $0.foto?.profondita = mappa(0, 0) })
        }
        final class Conti: @unchecked Sendable { var mappe: [Int] = [], aperture = 0, domande: [String] = [] }
        let K = Conti()
        var p = f; p.profondita = { K.mappe.append($0.count); return [png(64, 64)] + $0.dropFirst().map { _ in png(200, 64) } }
        let pr = try await p.crea(due, domanda: "", seme: 1)
        ok("profondita': una apertura per tutte, viaggia nella scena; quella di un altro formato si perde e la figura resta", K.mappe == [2] && pr["vulcano"]?.foto?.profondita == "data:image/png;base64," + png(64, 64).base64EncodedString() && pr["conchiglia"] != nil && pr["conchiglia"]?.foto?.profondita == nil, "\(K.mappe) \(pr.keys)")
        p.profondita = { _ in [] }; ok("profondita': se non risponde, la figura c'e' lo stesso", try await p.crea(due, domanda: "", seme: 1).count == 2)
        // l'occhio si apre una volta per tutte le domande di tutte le figure, e chi e' gia' scartato non si guarda piu'
        func insieme(caldo: Int? = nil, _ r: @escaping @Sendable (String, String) -> String) -> FotoCreata {
            var o = occhio { t, q in r(t, q) }
            o.ritaglia = { d, _ in d }
            o.guardaTutte = { viste, serve, ogni in
                K.aperture += 1; var n = 0
                for (i, v) in viste.enumerated() where serve(i) {
                    if let c = caldo, n >= c { return "il telefono e' caldo" }
                    n += 1; K.domande.append(v.domanda)
                    if let w = ogni(i, false, r(String(decoding: v.jpeg[0], as: UTF8.self), v.domanda)) { K.domande.append(w.domanda); _ = ogni(i, true, r(String(decoding: w.jpeg[0], as: UTF8.self), w.domanda)) }
                }
                return nil
            }
            return o
        }
        let parti: @Sendable (String, String) -> String = { t, q in q.hasPrefix("Questa foto mostra") ? "[{\"bbox_2d\": [100, 100, 600, 500], \"label\": \"cratere\"}, {\"bbox_2d\": [300, 500, 800, 900], \"label\": \"camino\"}]" : q.hasPrefix("Sono 2 ritagli") ? "1. SI\n2. NO" : vede(t, q) }
        p.foto = insieme(parti)
        let una = try await p.crea(due, domanda: "", seme: 5)
        ok("occhio: una apertura sola per due figure, parti comprese", K.aperture == 1 && una.count == 2 && una["vulcano"]?.parti.map(\.id) == ["cratere"] && K.domande.count == 13, "\(K.aperture) \(K.domande.count) \(una["vulcano"]?.parti.map(\.id) ?? [])")
        K.aperture = 0; K.domande = []; D.testi = []; p.foto = insieme { t, q in t.contains("visible: spiral") && [FotoCreata.domandaCieca, FotoCreata.domandaCiecaInglese].contains(q) ? "Snail" : parti(t, q) }
        let rif = try await p.crea(due, domanda: "", seme: 5)
        ok("occhio: chi e' gia' scartato non si guarda piu'; un'apertura per tentativo", K.aperture == 2 && D.testi.map(\.count) == [2, 1] && rif.count == 2 && K.domande.count == 15, "\(K.aperture) \(K.domande.count) \(D.testi.map(\.count))")
        D.testi = []; D.note = []; p.foto = insieme(caldo: 4, parti)
        let tiepido = try await p.crea(due, domanda: "", seme: 5)
        ok("occhio fermato a meta': vale chi e' stato guardato tutto, e non si ridisegna", tiepido.keys.sorted() == ["vulcano"] && D.testi.count == 1 && D.note.contains { $0.contains("caldo") }, "\(tiepido.keys) \(D.testi.count) \(D.note)")
        D.testi = []; D.semi = []
        ok("occhio: di uno spaccato non si chiede se e' intero, delle altre si'", D.domande.contains(FotoCreata.domanda("conchiglia")) && !D.domande.contains(FotoCreata.domanda("vulcano")))

        // ancora caldo dopo una lunga attesa: il Pittore ne torna di meno, dalle prime
        final class Esiti: @unchecked Sendable { var e: [String] = [] }; let E = Esiti()
        var fc = f; fc.foto = occhio(vede); fc.caldo = { true }; fc.disegna = { t, _ in D.testi.append(t); throw FermatoDalCaldo(foto: [Data(t[0].utf8)]) }; fc.esito = { c, g, m in E.e.append("\(c) \(g.rawValue) \(m?.rawValue ?? "fatto")") }
        let poche = try await fc.crea(due, domanda: "", seme: 5)
        ok("ancora caldo: la prima si tiene, l'altra e' saltata col motivo e non si ridisegna", poche.count == 1 && D.testi.count == 1 && Set(E.e) == [poche.keys.first! + " figura fatto", due.map(\.cosa).first { poche[$0] == nil }! + " figura caldo"], "\(E.e) \(poche.keys) \(D.testi.count)")
        // intanto il telefono si e' raffreddato (o e' salito a critico, o la persona ha detto di andare avanti): i disegni fatti restano, e il motivo e' quello vero
        E.e = []; D.testi = []; fc.caldo = { false }; let tiepide = try await fc.crea(due, domanda: "", seme: 5)
        ok("fermato dal caldo e intanto raffreddato: il disegno fatto non si butta", tiepide.count == 1 && D.testi.count == 1 && E.e.filter { $0.hasSuffix("figura fatto") }.count == 1 && E.e.filter { $0.hasSuffix("figura caldo") }.count == 1, "\(E.e) \(tiepide.keys)")
        E.e = []; D.testi = []; fc.disegna = { _, _ in throw ErroreGiro.nonRiuscito("La memoria libera non basta") }
        ok("memoria poca: si dice quel motivo", try await fc.crea(due, domanda: "", seme: 5).isEmpty && E.e.count == 2 && E.e.allSatisfy { $0.hasSuffix("figura memoria") }, "\(E.e)")
        let tutti = [DisegnoSaltato(cosa: "vulcano", genere: .figura, perche: .riuscita), .init(cosa: "vulcano", genere: .figura, perche: .caldo), .init(cosa: "conchiglia", genere: .tondo, perche: .memoria), .init(cosa: "un prato", genere: .posto, perche: .caldo)]
        let restano = DisegnoSaltato.restano(tutti, disegnate: ["conchiglia"], tonde: [], posti: [])
        ok("saltati: uno solo per disegno, vale l'ultimo motivo", restano?.count == 3 && restano?.first { $0.cosa == "vulcano" }?.perche == .caldo, "\(restano ?? [])")
        ok("saltati: chi intanto c'e' si toglie, tutti fatti = niente avviso", DisegnoSaltato.restano(tutti, disegnate: ["vulcano", "conchiglia"], tonde: ["conchiglia"], posti: ["un prato"]) == nil && DisegnoSaltato.frase(nil) == nil && DisegnoSaltato.frase([]) == nil)
        let detta = DisegnoSaltato.frase(restano) ?? ""
        ok("saltati: la scheda dice quali e perche'", ["vulcano", "conchiglia in 3D", "un prato (sfondo)", "ancora caldo", "memoria"].allSatisfy(detta.contains), detta)
        var lav = Giro.Lavoro(id: "x", seme: 1, domanda: "d", fonti: []); lav.creati = poche; lav.segnaSaltati([.init(cosa: poche.values.first!.nome, genere: .figura, perche: .caldo), .init(cosa: "altro", genere: .figura, perche: .caldo)])
        ok("saltati: nel file del video, e si rileggono", lav.saltati?.map(\.cosa) == ["altro"] && (try? JSONDecoder().decode(Giro.Lavoro.self, from: JSONEncoder().encode(lav)))?.saltati == lav.saltati, "\(lav.saltati ?? [])")
        D.testi = []; D.semi = []; D.domande = []

        // la prima non si riconosce: si rifa' solo lei, con un altro seme e un'altra descrizione
        D.testi = []; D.semi = []; D.domande = []
        f.foto = occhio { t, q in t.contains("visible: spiral") && [FotoCreata.domandaCieca, FotoCreata.domandaCiecaInglese].contains(q) ? "Snail" : vede(t, q) }
        let y = try await f.crea(due, domanda: "Perché?", seme: 5)
        ok("non si riconosce: si rifa' una volta, solo quella, con seme e descrizione diversi", D.testi.map(\.count) == [2, 1] && D.testi[1][0].contains("typical seashell") && D.semi.count == 2 && D.semi[0] != D.semi[1] && y.count == 2, "\(D.testi.map(\.count)) \(D.semi) \(y.keys)")
        D.testi = []; f.foto = occhio { t, q in [FotoCreata.domandaCieca, FotoCreata.domandaCiecaInglese].contains(q) ? "Ciambella" : vede(t, q) }
        let z = try await f.crea(due, domanda: "", seme: 5)
        ok("due volte male: niente figura, e mai un terzo tentativo", z.isEmpty && D.testi.map(\.count) == [2, 2])
        D.testi = []; f.foto = occhio(vede); f.disegna = { t, _ in D.testi.append(t); return t.map { Data(($0 + ($0.contains("further away") ? "" : " TAGLIATA")).utf8) } }; D.domande = []
        let w = try await f.crea([due[1]], domanda: "", seme: 5)
        ok("tagliata dal bordo: lo vede Vision, si rifa' piu' da lontano", w.count == 1 && D.testi.count == 2 && D.testi[1][0].contains("further away"))
        f.disegna = pittore; f.foto = occhio { t, q in q == FotoCreata.domandaMarchio ? "SI: ACME" : vede(t, q) }
        ok("un marchio che resta: non si usa", try await f.crea([due[1]], domanda: "", seme: 5).isEmpty)
        f.foto = occhio { _, _ in throw ErroreGiro.nonRiuscito("niente occhio") }
        ok("nessuno che la guarda: una figura inventata non si usa", try await f.crea(due, domanda: "", seme: 5).isEmpty)
        f.foto = occhio(vede); f.disegna = { t, _ in [Data(t[0].utf8)] }
        ok("figure e descrizioni in numero diverso: non si indovina quale e' quale", try await f.crea(due, domanda: "", seme: 5).isEmpty)
        f.disegna = { _, _ in throw ErroreGiro.nonRiuscito("memoria piena") }; D.note = []
        ok("il pittore si ferma: si dice, e si va avanti", try await f.crea(due, domanda: "", seme: 5).isEmpty && D.note.contains { $0.contains("memoria piena") }, "\(D.note)")
        f.disegna = { _, _ in throw CancellationError() }
        do { _ = try await f.crea(due, domanda: "", seme: 5); ok("fermato dalla persona: ci si ferma", false) } catch { ok("fermato dalla persona: ci si ferma", error is CancellationError) }
        f.disegna = pittore
    } catch { ok("figura generata", false, "\(error)") }

    // il soggetto che manca: prima il disegno, poi la foto di oggi
    do {
        let cred = CreditoImmagine(id: "commons:1", titolo: "T", autore: "Chi l'ha fatta", licenza: .cc0, archivio: "Wikimedia Commons", pagina: "https://commons.wikimedia.org/?curid=1")
        let G = f, chi: Giro.Chiedi = { a, s, p, c in s == Creatore.soggettoSystem ? (p.contains("singolare") ? "conchiglia" : "conchiglia") : try await penna(a, s, p, c) }
        var C = Creatore(catalogo: vero, chiedi: chi, foto: { c, _ in D.cercate.append(c); return FotoCreata.soggetto(c, buona, parti: [], credito: cred, altre: []) })
        D.cercate = []
        C.disegna = { try await G.crea($0.map { .init(cosa: $0) }, domanda: "Come nasce una conchiglia?", seme: 3) }
        let a = try await C.crea("Come nasce una conchiglia?", fonti: [])
        ok("manca il soggetto: si disegna, e la foto non si cerca", a.creati["creato_conchiglia"]?.generata == true && D.cercate.isEmpty, "\(a.creati.keys) \(D.cercate)")
        C.disegna = { _ in [:] }
        let b = try await C.crea("Come nasce una conchiglia?", fonti: [])
        ok("il disegno manca: niente foto al suo posto, le figure sono solo quelle della nostra AI", b.creati.isEmpty && b.falliti == ["conchiglia"] && D.cercate.isEmpty, "\(b.creati.keys) \(b.falliti) \(D.cercate)")
        C.disegna = nil; let senza = try await C.crea("Come nasce una conchiglia?", fonti: [])
        ok("senza disegnatore sul telefono: la foto libera, col suo autore", senza.creati["creato_conchiglia"]?.foto?.credito?.autore == "Chi l'ha fatta")
        let S = DisegnoSaltato.self, sc = [S.init(cosa: "conchiglia", genere: .figura, perche: .caldo)]
        ok("la scheda dice che cosa c'e' davvero al posto del disegno", S.alPosto(sc, creati: Array(senza.creati.values)).contains("Al posto di conchiglia c'è una foto") && !S.alPosto(sc, creati: []).contains("foto") && S.alPosto([.init(cosa: "un prato", genere: .posto, perche: .caldo)], creati: []) == "Gli sfondi li fa il motore." && S.alPosto(nil, creati: []).isEmpty, S.alPosto(sc, creati: Array(senza.creati.values)))
        final class N: @unchecked Sendable { var n = 0 }; let k = N()
        var V = Creatore(catalogo: vero, chiedi: { _, s, _, _ in s == Creatore.genereSystem ? "2" : s == Creatore.soggettoSystem ? "Napoleone" : "1" }); V.disegna = { _ in k.n += 1; return [:] }
        let c = try await V.crea("", cose: nil, fonti: [])
        for (cosa, si) in [("COSA", true), ("CONCETTO", false)] { let x = try await Creatore.nonSiCrea("occhio umano") { _, s, p, _ in s == Creatore.genereSystem ? "5" : p.hasSuffix("CONCETTO.") ? cosa : "NO" }; ok("\"5\" da solo non basta per dire che e' un'idea: \(cosa)", (x == nil) == si) }
        let parte = try await Creatore.nonSiCrea("cuore umano") { _, s, p, _ in s == Creatore.genereSystem ? "5" : p.hasSuffix("CONCETTO.") ? "CONCETTO" : "SI" }; ok("una parte del corpo non e' un'idea", parte == nil)
        for n in ["2", "3", "4"] { let x = try await Creatore.nonSiCrea("qualcuno") { _, s, _, _ in s == Creatore.genereSystem ? n : "COSA" }; ok("persone, marche e personaggi restano fuori anche se esistono davvero: \(n)", x != nil) }
        ok("una persona vera non si disegna", c.creati.isEmpty && c.perche != nil && k.n == 0, "\(c) \(k.n)")
        let e = try await C.crea("Come cresce una foglia?", cose: nil, fonti: []); _ = e
        ok("quello che il catalogo ha non si disegna", e.creati["creato_foglia"] == nil)
    } catch { ok("catena con il disegno", false, "\(error)") }

    // la figura c'e' ma non sa mostrare quello che dice la frase
    do {
        let frasi = ["Perché le foglie cambiano colore?", "In autunno la clorofilla sparisce e la foglia diventa gialla.", "Una conchiglia resta uguale per tutto l'anno.", "Il vulcano si scalda, la conchiglia no."]
        let chi: Giro.Chiedi = { a, s, p, c in s == Giro.figureSystem ? "3 | clorofilla\n1 | conchiglia\n2 | vulcano\n1 | Luna" : p.contains("Ho solo questa figura") ? "1" : try await penna(a, s, p, c) }
        let g = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: chi)
        var l = TestoTuo.lavoro(id: "gen", seme: 3, domanda: frasi[0], frasi: frasi)
        l = try await g.scriviComunque(l, crea: nil, salva: { _ in })
        let da = g.frasiDaDisegnare(l)
        ok("frasi povere: solo quelle senza una figura loro", !da.isEmpty && !da.contains { $0.id == "F1" || $0.id == "F2" }, "\(da) \(l.senzaImmagine ?? []) \(l.immaginiSemplici ?? [:])")
        let P: [(id: String, testo: String)] = [("F3", frasi[2]), ("F4", frasi[3])]
        let q = g.leggiFigure("1 | la clorofilla\n1 | conchiglia\n2 | conchiglia\n2 | foglia\n1 | vulcano\n2 | vulcano\n9 | sasso\n2 | Nike\nNESSUNA", P, l, posti: 3)
        ok("scelta: solo cose dette in quella frase e che non si vedono gia'", q == [.init(cosa: "conchiglia", frasi: ["F3", "F4"]), .init(cosa: "vulcano", frasi: ["F4"])], "\(q)")
        ok("scelta: mai piu' dei posti", g.leggiFigure("1 | conchiglia\n2 | vulcano", P, l, posti: 1).count == 1 && g.leggiFigure("1 | conchiglia", P, l, posti: 0).isEmpty)
        D.testi = []
        var solo = l; solo.senzaImmagine = ["F3"]; solo.immaginiSemplici = ["F3": "x"]
        let chi2: Giro.Chiedi = { a, s, p, c in s == Giro.figureSystem ? "1 | conchiglia" : try await chi(a, s, p, c) }
        let g2 = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: chi2), n = try await g2.conFigure(solo, f), F3 = n.scena?.frasi.first { $0.id == "F3" }
        ok("la figura va nella sua frase, quando la voce la nomina", F3?.immagini.count == 1 && F3?.immagini.first?.parte == "creato_conchiglia.insieme" && ScriptParser.fold(F3?.immagini.first?.parola ?? "").hasPrefix("conchiglia") && n.scena?.creati?["creato_conchiglia"]?.generata == true, "\(F3?.immagini ?? [])")
        ok("le parole e le altre frasi non cambiano", n.scena?.frasi.map(\.testo) == l.scena?.frasi.map(\.testo) && n.scena?.frasi.prefix(2).map(\.immagini) == l.scena?.frasi.prefix(2).map(\.immagini))
        ok("la scena passa i controlli", n.scena.map { !ControlloScena(catalogo: vero.con(n.creati)).controlla($0).contains { $0.blocca } } == true)
        ok("il pilota automatico aspetta una persona", n.creatiVisti != true && !n.tutteProvate && n.creatiUsati.contains { $0.generata })
        let cr = n.scena.map { vero.con(n.creati).crediti($0) } ?? []
        ok("nessun credito finto in descrizione", !cr.contains { $0.id.hasPrefix("foto_") }, "\(cr)")
        // rifatta: cambia lei, la scena resta
        if var s = n.creati?["creato_conchiglia"] {
            s.foto?.inglese = "shell"; s.parti = []; s.foto?.zone = nil
            let r = g2.sostituisci(n, "creato_conchiglia", s)
            ok("rifatta: stesse immagini, figura nuova, da riguardare", r?.scena?.immagini == n.scena?.immagini && r?.scena?.creati?["creato_conchiglia"]?.foto?.inglese == "shell" && r?.creatiVisti == nil)
            var u = s; u.nome = "altro"; ok("rifatta: un altro soggetto no", g2.sostituisci(n, "creato_conchiglia", u) == nil)
        }
        // la frase dice che cosa le succede: si vede succedere
        var caldo = l; caldo.senzaImmagine = ["F4"]; caldo.immaginiSemplici = ["F4": "x"]
        let vul = try await f.crea([due[0]], domanda: "", seme: 1)["vulcano"]
        let h = vul.flatMap { g.mettiFigura(caldo, frase: "F4", $0) }
        ok("la frase dice che si scalda: si vede", h?.scena?.frasi.first { $0.id == "F4" }?.immagini.first?.evento == "scalda", "\(h?.scena?.frasi.first { $0.id == "F4" }?.immagini ?? [])")
        // nella libreria c'e' una scultura con quel nome: in una frase sola non entra, quindi si disegna lo stesso; una figura ritagliata invece si riusa
        let lib = LibreriaCreati(cartella: FileManager.default.temporaryDirectory.appendingPathComponent("lib-\(UUID().uuidString)")); defer { try? FileManager.default.removeItem(at: lib.cartella) }
        if let fatta = n.creati?["creato_conchiglia"] {
            var scolpita = fatta; scolpita.via = .scultura; scolpita.foto = nil; scolpita.parti = [.init(id: "base", dice: "la base", parole: ["base"]), .init(id: "cima", dice: "la cima", parole: ["cima"])]
            scolpita.righe = ["base", "cima"].map { RigaScultura(id: $0, nome: $0, forma: "palla", m: [50, 50, 50], dove: $0 == "base" ? "base" : "sopra", quante: 1, colore: "beige", mat: "pietra") }
            try lib.salva(scolpita); D.testi = []
            let s = try await g2.conFigure(solo, f, libreria: lib)
            ok("libreria: una scultura non prende il posto del disegno", lib.cerca("conchiglia")?.via == .scultura && D.testi.count == 1 && s.creati?["creato_conchiglia"]?.generata == true, "\(lib.tutti.map(\.nome)) \(D.testi.count)")
            try lib.salva(fatta); D.testi = []
            let r = try await g2.conFigure(solo, f, libreria: lib)
            ok("libreria: una figura gia' approvata si riusa senza ridisegnarla", D.testi.isEmpty && r.creati?["creato_conchiglia"]?.generata == true)
        }
        // un lavoro salvato prima di queste novita': si legge, e quello che si riscrive non ha campi nuovi
        let vecchio = #"{"immagine":"data:image/jpeg;base64,AA==","maschera":"data:image/jpeg;base64,AA==","propria":true}"#, letto = try JSONDecoder().decode(SoggettoCreato.Foto.self, from: Data(vecchio.utf8)), riscritto = String(decoding: try Scena.scrittore.encode(letto), as: UTF8.self)
        ok("lavori di prima: si leggono e si riscrivono uguali", letto.propria == true && letto.generata == nil && letto.profondita == nil && !riscritto.contains("generata") && !riscritto.contains("profondita"), riscritto)
        // niente posto, schema, o figura non venuta: tutto com'era
        D.testi = []; let v1 = try await g2.conFigure(solo, f, riservati: 5); ok("niente posto: non si disegna", v1.scena == solo.scena && D.testi.isEmpty)
        // senza disegnatore: la cosa concreta detta nella frase si cerca fra le foto, un'idea no, e non si chiede mai niente
        do {
            final class Cercate: @unchecked Sendable { var n: [String] = [] }
            let C = Cercate(), conchiglia = n.creati?["creato_conchiglia"]
            func prova(_ r: String, genere: String = "1", concetto: String = "COSA", pezzo: String = "NO", c: SoggettoCreato?, solo pilota: Bool = false) async throws -> Giro.Lavoro {
                C.n = []
                let chi: Giro.Chiedi = { a, s, p, k in s == Giro.figureSystem ? r : s == Creatore.genereSystem ? genere : p.contains("Se smonto o apro") ? pezzo : p.contains("COSA o CONCETTO") ? concetto : p.contains("parte del corpo") ? "NO" : try await penna(a, s, p, k) }
                var g = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: chi); g.daSolo = pilota
                return try await g.conFoto(solo) { x in C.n.append(x); return c }
            }
            let a = try await prova("1 | conchiglia", c: conchiglia)
            ok("foto: la cosa concreta della frase si vede", C.n == ["conchiglia"] && a.scena?.frasi.first { $0.id == "F3" }?.immagini.first?.parte == "creato_conchiglia.insieme" && a.senzaImmagine?.contains("F3") != true, "\(C.n)")
            let b = try await prova("NESSUNA", c: conchiglia); ok("foto: niente di concreto, resta il soggetto", b.scena == solo.scena && C.n.isEmpty)
            let d = try await prova("1 | anno", genere: "5", concetto: "CONCETTO", c: conchiglia); ok("foto: un'idea non si cerca", d.scena == solo.scena && C.n.isEmpty, "\(C.n)")
            let z = try await prova("1 | conchiglia", concetto: "CONCETTO", c: conchiglia); ok("foto: passata per cosa ma e' un'idea, non si cerca", z.scena == solo.scena && C.n.isEmpty, "\(C.n)")
            let e = try await prova("1 | sottomarino", c: conchiglia); ok("foto: una cosa che la frase non dice non vale", e.scena == solo.scena && C.n.isEmpty, "\(C.n)")
            let h = try await prova("1 | conchiglia", pezzo: "SI", c: nil); ok("foto: un pezzo si cerca col nome del soggetto; se non c'e' resta com'era", h.scena == solo.scena && C.n.count == 1 && C.n[0] == "conchiglia delle foglie", "\(C.n)")
            let p = try await prova("1 | conchiglia", c: conchiglia, solo: true); ok("foto: il pilota automatico non aggiunge niente da approvare", p.scena == solo.scena && C.n.isEmpty)
            ok("nome intero del pezzo", [("piani", "sottomarino", "Come funziona un sottomarino?", "piani del sottomarino"), ("ala", "ape", "Come vola un'ape?", "ala dell'ape"), ("coda", "volpe", "Perché la volpe ha la coda folta?", "coda della volpe"), ("lacci", "zaini", "Come reggono gli zaini?", "lacci degli zaini")].allSatisfy { Giro.delSoggetto($0.0, $0.1, domanda: $0.2) == $0.3 })
        }
        var rotto = f; rotto.disegna = { _, _ in throw ErroreGiro.nonRiuscito("no") }; let v2 = try await g2.conFigure(solo, rotto); ok("il disegno non viene: la scena resta com'era", v2.scena == solo.scena)
        var pil = g2; pil.daSolo = true; var bene = solo; bene.immaginiSemplici = nil; bene.creati = nil; D.testi = []; let v3 = try await pil.conFigure(bene, f); ok("pilota automatico, video che si spiega gia': niente da approvare", v3.scena == bene.scena && D.testi.isEmpty)
    } catch { ok("figure nelle frasi", false, "\(error)") }

    // la mappa: una palla storta di lato, con la rampa sporca che una stima ha sull'orlo, e un'antenna sottile
    do {
        let w = 120, h = 90; var d = [Float](repeating: 0.05, count: w * h), m = [Float](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w {
            let a = Float(x) - 60, b = Float(y) - 50, r = (a * a + b * b).squareRoot(), i = y * w + x
            if r < 30 { m[i] = 1; d[i] = 1 + (900 - r * r).squareRoot() / 30; if r > 28 { d[i] *= 0.4 } }
            if x == 60 || x == 61, y > 5, y < 25 { m[i] = 1; d[i] = 1.5 }
        } }
        let g = MappaProfondita.pulita(d, m, w, h)!, p = { (x: Int, y: Int) in Int(g[y * w + x]) }
        ok("mappa: il mezzo e' il piu' vicino, e scende fino in fondo senza buche sull'orlo", p(60, 50) > 245 && p(40, 50) < p(50, 50) && p(31, 50) > p(33, 50) - 16 && p(31, 50) > 40, "\([60, 50, 40, 33, 31].map { p($0, 50) })")
        ok("mappa: fuori dalla sagoma continua il bordo, mai nero", p(0, 50) > 40 && p(119, 89) > 40 && abs(p(28, 50) - p(31, 50)) < 20, "\(p(0, 50)) \(p(119, 89)) \(p(28, 50))")
        ok("mappa: una cosa sottile tiene la sua distanza", abs(p(60, 12) - p(60, 18)) < 6, "\(p(60, 12)) \(p(60, 18))")
        ok("mappa: piatta, vuota o storta: niente", MappaProfondita.pulita(d.map { _ in 1 }, m, w, h) == nil && MappaProfondita.pulita(d, m.map { _ in 0 }, w, h) == nil && MappaProfondita.pulita(d.map { _ in .nan }, m, w, h) == nil && MappaProfondita.pulita([], m, w, h) == nil)
        let entra = [(392, 336), (283, 459), (1280, 170), (170, 1280)].allSatisfy { (a: Int, b: Int) -> Bool in
            guard let q = MappaProfondita.posto(a, b) else { return false }
            let prima = Double(a) / Double(b), dopo = Double(q.w) / Double(q.h)
            return abs(dopo / prima - 1) < 0.02 && q.x >= 0 && q.y >= 0 && q.x + q.w <= 518 && q.y + q.h <= 392
        }
        ok("mappa: la figura entra intera e la cornice resta quella", entra && MappaProfondita.posto(3000, 40) == nil)
        ok("misure: lette da un JPEG e da un PNG", LatiImmagine.lati([UInt8](bianca)).map { $0.w == 16 && $0.h == 16 } == true && LatiImmagine.lati([UInt8](png(518, 392))).map { $0.w == 518 && $0.h == 392 } == true && LatiImmagine.lati([1, 2]) == nil && LatiImmagine.dati("https://esempio.it/a.png") == nil)
    }

    // l'etichetta di YouTube non dipende da niente
    let yt = (try? String(contentsOfFile: "CanaliAI/YouTube/YouTubeAPI.swift", encoding: .utf8)) ?? ""
    ok("YouTube: l'etichetta dei contenuti AI e' sempre accesa", yt.contains("\"containsSyntheticMedia\": true") && !yt.contains("\"containsSyntheticMedia\": false"))
}
