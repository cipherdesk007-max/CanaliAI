import Foundation

// Dal disegno all'oggetto 3D: ritaglio pulito, scultore finto, tre viste, ritorno al rilievo, una volta sola, libreria, scena. Rete 3D, Vision, occhio e pagina sono finti.

/// Un oggetto vero in piccolo: una palla di macchie, nel formato di save_splat.
func pallaMacchie(_ n: Int = 300, colore: (UInt8, UInt8, UInt8) = (200, 120, 60)) -> Data {
    var d = Data()
    func f(_ v: Double) { withUnsafeBytes(of: Float(v).bitPattern.littleEndian) { d.append(contentsOf: $0) } }
    for i in 0..<n {
        let y = 1 - 2 * (Double(i) + 0.5) / Double(n), r = (1 - y * y).squareRoot(), a = Double(i) * 2.399963
        f((r * cos(a) * 1000).rounded() / 2000); f((y * 1000).rounded() / 2000); f((r * sin(a) * 1000).rounded() / 2000); for _ in 0..<3 { f(0.03125) }
        d.append(contentsOf: [colore.0, colore.1, colore.2, 255, 255, 128, 128, 128])
    }
    return d
}

func provaUnione() async {
    typealias F = FiguraGenerata
    typealias M = SoggettoCreato.Macchie

    // MARK: il ritaglio pulito
    do {
        let w = 160, h = 160
        /// Una scena finta: fondo, ombra che sfuma, oggetto. Ritorna i colori e la sagoma di Vision, storta come si chiede.
        func quadro(fondo: Double, oggetto: (Double, Double, Double), ombra: Bool, manico: Bool = false, sagoma: (_ x: Int, _ y: Int, _ dentro: Bool, _ ombra: Bool) -> Bool) -> ([UInt8], [UInt8]) {
            var c = [UInt8](repeating: 0, count: w * h * 3), m = [UInt8](repeating: 0, count: w * h)
            for y in 0..<h { for x in 0..<w {
                let i = y * w + x, vuoto = manico && (60..<100).contains(x) && (50..<66).contains(y)
                let dentro = (40..<120).contains(x) && (30..<120).contains(y) && !vuoto
                let q = (Double(x) - 80) / 70, z = (Double(y) - 122) / 18, r = (q * q + z * z).squareRoot(), o = ombra && r < 1 && !dentro
                let v = dentro ? oggetto : (fondo * (o ? 0.55 + 0.45 * r : 1), fondo * (o ? 0.55 + 0.45 * r : 1), fondo * (o ? 0.55 + 0.45 * r : 1)), g = dentro ? Double((x + y) % 7) - 3 : 0
                c[i * 3] = UInt8(max(0, min(255, v.0 + g))); c[i * 3 + 1] = UInt8(max(0, min(255, v.1 + g))); c[i * 3 + 2] = UInt8(max(0, min(255, v.2 + g)))
                m[i] = sagoma(x, y, dentro, o && r < 0.9) ? 255 : 0
            } }
            return (c, m)
        }
        func quanti(_ m: [UInt8], _ x: Range<Int>, _ y: Range<Int>) -> Int { y.reduce(0) { s, b in s + x.filter { m[b * w + $0] > 127 }.count } }
        let a = quadro(fondo: 250, oggetto: (180, 60, 60), ombra: true) { _, _, d, o in d || o }, ea = RitaglioPulito.pulisci(a.0, a.1, w, h)
        ok("ritaglio: l'ombra per terra va via, l'oggetto resta", quanti(ea.maschera, 0..<w, 124..<h) < 60 && quanti(ea.maschera, 42..<118, 32..<118) == 76 * 86 && ea.guasto == nil && ea.ombra > 0.05, "\(quanti(ea.maschera, 0..<w, 124..<h)) \(ea.ombra)")
        let b = quadro(fondo: 250, oggetto: (180, 60, 60), ombra: false) { x, y, d, _ in d && !((70..<90).contains(x) && (60..<80).contains(y)) }, eb = RitaglioPulito.pulisci(b.0, b.1, w, h)
        ok("ritaglio: un buco in una cosa piena si chiude", quanti(eb.maschera, 70..<90, 60..<80) == 400 && eb.guasto == nil, "\(quanti(eb.maschera, 70..<90, 60..<80))")
        let c = quadro(fondo: 160, oggetto: (180, 60, 60), ombra: false, manico: true) { _, _, d, _ in d }, ec = RitaglioPulito.pulisci(c.0, c.1, w, h)
        ok("ritaglio: il buco vero, un manico, resta aperto", quanti(ec.maschera, 62..<98, 52..<64) == 0 && ec.guasto == nil && ec.chiusi == 0)
        // la sagoma ha preso anche il chiaro fra le stecche: su una cosa colorata va via, su una grigia no
        func stecche(_ o: (Double, Double, Double)) -> ([UInt8], [UInt8]) { var q = quadro(fondo: 252, oggetto: o, ombra: false) { _, _, d, _ in d }; for y in 50..<66 { for x in 60..<100 { for k in 0..<3 { q.0[(y * w + x) * 3 + k] = 232 } } }; return q }
        let st = stecche((160, 100, 50)), es = RitaglioPulito.pulisci(st.0, st.1, w, h), sg = stecche((205, 206, 207)), eg2 = RitaglioPulito.pulisci(sg.0, sg.1, w, h)
        ok("ritaglio: il fondo che si vede fra le stecche va via, un riflesso sul metallo resta", quanti(es.maschera, 64..<96, 53..<63) == 0 && quanti(es.maschera, 42..<118, 70..<118) == 76 * 48 && quanti(eg2.maschera, 64..<96, 53..<63) == 320, "\(quanti(es.maschera, 64..<96, 53..<63)) \(quanti(es.maschera, 42..<118, 70..<118)) \(quanti(eg2.maschera, 64..<96, 53..<63))")
        let d = quadro(fondo: 250, oggetto: (247, 247, 247), ombra: false) { _, _, d, _ in d }, ed = RitaglioPulito.pulisci(d.0, d.1, w, h)
        ok("ritaglio: bianco sul bianco, il bordo non si vede e si dice", ed.guasto != nil, "\(ed.guasto as Any)")
        let g = quadro(fondo: 160, oggetto: (247, 247, 247), ombra: true) { _, _, d, o in d || o }, eg = RitaglioPulito.pulisci(g.0, g.1, w, h)
        ok("ritaglio: la stessa cosa bianca sul grigio va bene", eg.guasto == nil && quanti(eg.maschera, 42..<118, 32..<118) == 76 * 86 && quanti(eg.maschera, 0..<w, 126..<h) < 80, "\(eg.guasto as Any) \(quanti(eg.maschera, 0..<w, 126..<h))")
        // l'ombra di un sole finto: bordo netto, azzurrina, da un lato. Vision la lascia attaccata
        func dipingi(_ c: inout [UInt8], _ m: inout [UInt8], _ x: Range<Int>, _ y: Range<Int>, _ v: (Int, Int, Int), dentro: Bool = true) { for b in y { for a in x where m[b * w + a] == 0 || !dentro { let i = b * w + a; c[i * 3] = UInt8(v.0); c[i * 3 + 1] = UInt8(v.1); c[i * 3 + 2] = UInt8(v.2); m[i] = 255 } } }
        var az = quadro(fondo: 254, oggetto: (180, 150, 110), ombra: false) { _, _, d, _ in d }; dipingi(&az.0, &az.1, 14..<40, 108..<120, (139, 158, 189)); let eaz = RitaglioPulito.pulisci(az.0, az.1, w, h)
        ok("ritaglio: l'ombra azzurra col bordo netto va via, la cosa resta", quanti(eaz.maschera, 0..<38, 0..<h) == 0 && quanti(eaz.maschera, 42..<118, 32..<118) == 76 * 86 && eaz.guasto == nil, "\(quanti(eaz.maschera, 0..<38, 0..<h)) \(eaz.ombra)")
        // le parti azzurre vere restano: un piede sotto tutta la cosa, e una cosa azzurra con un pezzo che sporge di lato
        var pi = quadro(fondo: 254, oggetto: (180, 150, 110), ombra: false) { _, _, d, _ in d }; dipingi(&pi.0, &pi.1, 30..<130, 112..<126, (139, 158, 189)); let epi = RitaglioPulito.pulisci(pi.0, pi.1, w, h)
        var bl = quadro(fondo: 254, oggetto: (120, 150, 200), ombra: false) { _, _, d, _ in d }; dipingi(&bl.0, &bl.1, 14..<40, 108..<120, (139, 158, 189)); let ebl = RitaglioPulito.pulisci(bl.0, bl.1, w, h)
        ok("ritaglio: le parti azzurre vere restano", quanti(epi.maschera, 32..<128, 114..<124) == 960 && quanti(ebl.maschera, 16..<38, 110..<118) == 176, "\(quanti(epi.maschera, 32..<128, 114..<124)) \(quanti(ebl.maschera, 16..<38, 110..<118))")
        // un fondo grigio che schiarisce verso il pavimento, preso dentro la sagoma fino alla cornice; la cosa ha un'asta sottile e un pezzo bianco
        var gr = quadro(fondo: 150, oggetto: (200, 60, 60), ombra: false) { _, _, d, _ in d }
        for y in 0..<h { for x in 0..<w where gr.1[y * w + x] == 0 { let v = UInt8(140 + 0.22 * Double(y)); for k in 0..<3 { gr.0[(y * w + x) * 3 + k] = v }; if y > 90, x < 40 { gr.1[y * w + x] = 255 } } }
        dipingi(&gr.0, &gr.1, 78..<81, 8..<30, (60, 40, 30)); dipingi(&gr.0, &gr.1, 90..<112, 60..<90, (250, 250, 250), dentro: false); let egr = RitaglioPulito.pulisci(gr.0, gr.1, w, h)
        ok("ritaglio: il fondo che arriva alla cornice va via, l'asta sottile e il pezzo bianco restano", quanti(egr.maschera, 0..<38, 0..<h) == 0 && quanti(egr.maschera, 78..<81, 10..<30) == 60 && quanti(egr.maschera, 42..<118, 32..<118) == 76 * 86 && egr.guasto == nil, "\(quanti(egr.maschera, 0..<38, 0..<h)) \(quanti(egr.maschera, 78..<81, 10..<30)) \(egr.guasto as Any)")
        var r = SystemRandomNumberGenerator(); let sporco = (0..<w * h * 3).map { _ in UInt8.random(in: 0...255, using: &r) }
        ok("ritaglio: senza un fondo uguale, o con misure storte, non si tocca niente", RitaglioPulito.pulisci(sporco, a.1, w, h).maschera == a.1 && RitaglioPulito.pulisci([], a.1, w, h).maschera == a.1)
        var s = Scontorno(immagine: Data(), maschera: Data(), area: 0.4, bordi: 0, unico: 1, lato: 400)
        s.guasto = .bordo; let x = F.difetto(s); s.guasto = .buchi
        ok("ritaglio: un guasto fa rifare il disegno, sul grigio", x == .sagoma && F.difetto(s) == .bucata)
    }

    // MARK: le parole
    do {
        let v = F.leggi("NOME: refrigerator\nVISTA: FUORI\nASPETTO: tall white box with a steel handle, floating in deep blue water, water rushing past, resting on a platform\nPARTI: porta, maniglia", cosa: "frigorifero")!
        ok("descrizione: mare, moto e appoggi si tolgono", v.aspetto == "tall white box with a steel handle", v.aspetto)
        ok("una cosa bianca si disegna sul grigio, le altre sul bianco", F.testo(v).contains("medium gray") && !F.testo(v).contains("pure white") && F.testo(.init(cosa: "ape", inglese: "bee", aspetto: "yellow body")).contains("pure white"))
        ok("la sagoma non si staccava: il secondo tentativo e' sul grigio", F.corretta(.init(cosa: "ape", inglese: "bee"), .sagoma).contains("medium gray") && F.corretta(v, .altro("x")).contains("medium gray") && F.corretta(.init(cosa: "ape", inglese: "bee"), .tagliata).contains("pure white"))
        let t = F.corretta(.init(cosa: "sottomarino", inglese: "submarine", aspetto: "gray hull"), .attorno("acqua"))
        ok("c'era il mare: si chiede la cosa da sola, senza nominarlo", t.contains("full underside visible") && t.range(of: #"\b(?:water|sea|no|without)\b"#, options: .regularExpression) == nil, t)
        let m = F.Descrizione(cosa: "microscopio", inglese: "microscope", parti: ["supporto"])
        ok("attorno: conta solo un SI che dice che cosa, e non un pezzo suo", F.attorno("SI, un pezzo di mare", m) == .attorno("mare") && F.attorno("NO", m) == nil && F.attorno("SI", m) == nil && F.attorno("Si', il supporto", m) == nil && F.attorno("[]", m) == nil)
        ok("lati: ci vogliono due SI", F.leggiLati("1. SI\n2. SI") && F.leggiLati("Si'\nsi") && !F.leggiLati("1. SI\n2. NO") && !F.leggiLati("SI") && !F.leggiLati(""))
    }

    // MARK: i numeri dell'oggetto
    let palla = pallaMacchie()
    ok("macchie: un file buono passa", M.guasto(palla) == nil, M.guasto(palla) ?? "")
    func rotta(_ f: (inout Data) -> Void) -> String? { var d = palla; f(&d); return M.guasto(d) }
    func mette(_ d: inout Data, _ dove: Int, _ v: Float) { withUnsafeBytes(of: v.bitPattern.littleEndian) { d.replaceSubrange(dove..<dove + 4, with: $0) } }
    ok("macchie: misure, numeri impossibili, rotazioni nulle, vuoto e trasparente no", M.guasto(Data()) != nil && M.guasto(palla.dropLast()) != nil && M.guasto(palla.prefix(32 * 255)) != nil && M.guasto(pallaMacchie(65_536 + 1)) != nil
       && rotta { mette(&$0, 64, .nan) } == "posizione" && rotta { mette(&$0, 64, 1e9) } == "posizione" && rotta { mette(&$0, 32 + 12, 0) } == "misura di una macchia" && rotta { $0.replaceSubrange(32 + 28..<64, with: [128, 128, 128, 128]) } == "rotazione"
       && rotta { d in for i in 0..<300 { d[i * 32 + 27] = 3 } } == "quasi tutto trasparente" && rotta { d in for i in 0..<300 { for k in 0..<3 { mette(&d, i * 32 + k * 4, 0.5) } } } == "macchie tutte in un punto")
    let jpg = Data(base64Encoded: bianca16)!
    let sc = Scontorno(immagine: jpg, maschera: jpg, area: 0.4, bordi: 0, unico: 1, lato: 400, griglia: [Double](repeating: 1, count: 576))
    var piatta = FotoCreata.soggetto("vulcano", sc, parti: [("cratere", [0.1, 0.0, 0.9, 0.4]), ("bordo", [0.0, 0.5, 0.02, 0.9])], credito: nil, altre: [])
    piatta.foto?.propria = nil; piatta.foto?.generata = true; piatta.foto?.inglese = "volcano"
    let tondo = SoggettoCreato.tondo(piatta, .init(splat: palla, camera: [0.4, 0.2]))
    if let t = tondo {
        ok("3D: niente immagini, solo numeri, e la provenienza", t.via == .macchie && t.foto == nil && t.generata && t.cosa && t.ritagliata && t.inglese == "volcano" && t.macchie?.camera == [0.4, 0.2] && t.macchie?.aria == nil && t.comeFatto.contains("3D"))
        let z = t.macchie?.zone?["cratere"] ?? []
        ok("3D: i riquadri delle parti sono stretti sull'oggetto; chi cade nel margine si perde", z.count == 4 && abs(z[0] - (0.1 - 0.0283) / 0.9434) < 0.002 && z[1] == 0 && t.macchie?.zone?["bordo"] == nil, "\(z)")
        let c = t.costruttore
        ok("3D: la scheda dice che i lati nascosti li ha inventati l'AI, e sa fare di piu' di una foto", c.schedaVisiva?.semplificato?.first?.contains("inventato dall'AI") == true && c.parti["insieme"]?.eventi["orbita"] != nil && c.parti["cratere"]?.eventi["gonfia"] != nil && c.crediti == nil)
        func no(_ g: (inout SoggettoCreato) -> Void) -> Bool { var y = t; g(&y); return !SoggettoCreato.guasti([y.chiave: y]).isEmpty }
        ok("3D: dati storti, zone, camera e provenienza finta si fermano qui", no { $0.macchie = nil } && no { $0.macchie?.dati = "data:x" } && no { $0.macchie?.dati = "" } && no { $0.macchie?.zone = ["altro": [0, 0, 1, 1]] } && no { $0.macchie?.zone = ["cratere": [0, 0, 0, 1]] } && no { $0.macchie?.camera = [9, 0] } && no { $0.macchie?.generata = nil }
           && no { $0.macchie?.propria = true } && !no { $0.macchie?.zone = ["cratere": [0, 0, 0, 1, 1, 1]] })
    } else { ok("3D: si costruisce", false) }
    ok("3D: un file rotto non diventa un soggetto", SoggettoCreato.tondo(piatta, .init(splat: Data([1, 2, 3]))) == nil)
    var luna = piatta; luna.foto?.inglese = "full moon"; ok("3D: la Luna sta in aria, niente ombra per terra", SoggettoCreato.tondo(luna, .init(splat: palla))?.macchie?.aria == true)

    // MARK: la catena
    final class Conta: @unchecked Sendable { var disegni = 0, scolpite: [Int] = [], mappe = 0, note: [String] = [], viste = 0 }
    let K = Conta(), cart = FileManager.default.temporaryDirectory.appendingPathComponent("prova-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: cart) }
    let penna: Giro.Chiedi = { _, s, p, _ in pennaFigure(s, p, tagliato: false) ?? "1" }
    /// `lati` = la risposta sulle tre viste; `cieca3D` = il nome che ci vede.
    @Sendable func fatta(lati: String = "1. SI\n2. SI", cieca3D: String? = nil) -> F {
        let foto = FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { x in var s = sc; s.ritaglio = x; return s }, guarda: { im, q, _ in
            let t = String(decoding: im[0], as: UTF8.self), v = t.contains("volcano") || t.contains("vulcano"), tre = t.hasPrefix("LATO")
            if q.hasPrefix("Sono tre viste") { K.viste += im.count; return lati }
            if tre, let c = cieca3D { return c }
            return q == FotoCreata.domandaCiecaInglese ? (v ? "Volcano" : "Shell") : q == FotoCreata.domandaCieca ? (v ? "Vulcano" : "Conchiglia") : q.hasPrefix("Scrivi quattro righe") ? "\(v ? "Vulcano" : "Conchiglia")\nSI\nSI\nNO" : "NO"
        })
        var f = F(chiedi: penna, disegna: { t, _ in K.disegni += t.count; return t.map { Data($0.utf8) } }, foto: foto, profondita: { K.mappe += $0.count; return $0.map { _ in nil } }, log: { K.note.append($0) })
        f.scolpisci = { x, _ in K.scolpite.append(x.count); return x.map { _ in Oggetto3D(splat: palla, camera: [0.3, 0.1]) } }
        f.lati = { O in O.map { o in ["a", "b", "c"].map { Data("LATO \($0) \(o.nome)".utf8) } } }
        return f
    }
    func zero() { K.disegni = 0; K.scolpite = []; K.mappe = 0; K.note = []; K.viste = 0 }
    let due: [F.Richiesta] = [.init(cosa: "vulcano"), .init(cosa: "conchiglia")]
    do {
        let a = try await fatta().crea(due, domanda: "", seme: 1)
        ok("catena 3D: tutti insieme, guardati da tre lati, senza rilievo", a.count == 2 && a.values.allSatisfy { $0.via == .macchie } && K.scolpite == [2] && K.viste == 6 && K.mappe == 0, "\(a.values.map(\.via)) \(K.scolpite) \(K.viste) \(K.mappe) \(K.note)")
        zero(); let b = try await fatta(lati: "1. SI\n2. NO").crea([due[0]], domanda: "", seme: 1)
        ok("un 3D piatto o rotto: resta la figura col rilievo, e non si ridisegna", b["vulcano"]?.via == .foto && K.mappe == 1 && K.disegni == 1, "\(b["vulcano"]?.via as Any) \(K.note)")
        zero(); let c = try await fatta(cieca3D: "Ciambella").crea([due[0]], domanda: "", seme: 1)
        ok("un 3D che alla cieca e' un'altra cosa: resta la figura", c["vulcano"]?.via == .foto && K.note.contains { $0.contains("ciambella") }, "\(K.note)")
        zero(); var f = fatta(); f.scolpisci = { _, _ in throw ErroreGiro.nonRiuscito("il telefono e' caldo") }
        let d = try await f.crea(due, domanda: "", seme: 1)
        ok("troppo caldo per il 3D: rilievo per tutte, e si dice", d.values.allSatisfy { $0.via == .foto } && d.count == 2 && K.mappe == 2 && K.note.contains { $0.contains("caldo") })
        zero(); f = fatta(); f.scolpisci = { _, _ in [nil, Oggetto3D(splat: palla)] }
        let e = try await f.crea(due, domanda: "", seme: 1); ok("uno viene e uno no: ognuno ha il suo", e["vulcano"]?.via == .foto && e["conchiglia"]?.via == .macchie && K.mappe == 1, "\(e.mapValues(\.via))")
        f.lati = { O in O.map { _ in [] } }; f.scolpisci = fatta().scolpisci; ok("la pagina non lo disegna, nessuno lo guarda: niente 3D", try await f.crea([due[0]], domanda: "", seme: 1)["vulcano"]?.via == .foto)
        f.scolpisci = { _, _ in throw CancellationError() }
        do { _ = try await f.crea(due, domanda: "", seme: 1); ok("fermato mentre scolpisce: ci si ferma", false) } catch { ok("fermato mentre scolpisce: ci si ferma", error is CancellationError) }

        // una volta sola
        let casa = CreatiInProva(cartella: cart); zero(); f = fatta(); f.tenute = casa
        _ = try await f.crea([due[0]], domanda: "", seme: 1); zero()
        let g = try await f.crea([due[0]], domanda: "", seme: 2); ok("gia' fatto in 3D: non si disegna e non si scolpisce piu'", g["vulcano"]?.via == .macchie && K.disegni == 0 && K.scolpite.isEmpty, "\(K.disegni) \(K.scolpite) \(K.note)")
        let x = casa.gia(.init(cosa: "vulcano", inglese: "volcano"))
        ok("quella in casa ha gli stessi numeri", x?.finita == true && x?.s.macchie?.dati == palla.base64EncodedString() && casa.gia(.init(cosa: "vulcano", inglese: "volcano", dentro: true)) == nil && casa.gia(.init(cosa: "vulcano", inglese: "cake")) == nil)
        f.riusa = false; zero(); _ = try await f.crea([due[0]], domanda: "", seme: 3); ok("Rifallo: si rifa' davvero", K.disegni == 1 && K.scolpite == [1])
        casa.togli("creato_vulcano"); f.riusa = true; ok("tolta: non torna", casa.gia(.init(cosa: "vulcano", inglese: "volcano")) == nil)
        zero(); f.scolpisci = { _, _ in throw ErroreGiro.nonRiuscito("caldo") }; _ = try await f.crea([due[0]], domanda: "", seme: 4)
        zero(); f.scolpisci = fatta().scolpisci; let h = try await f.crea([due[0]], domanda: "", seme: 5)
        ok("ieri solo disegnata, oggi si scolpisce la stessa: niente disegno nuovo", h["vulcano"]?.via == .macchie && K.disegni == 0 && K.scolpite == [1], "\(K.disegni) \(K.scolpite)")
        casa.togli("creato_vulcano"); var brutta = fatta(lati: "1. NO\n2. NO"); brutta.tenute = casa; _ = try await brutta.crea([due[0]], domanda: "", seme: 6); zero()
        let i = try await brutta.crea([due[0]], domanda: "", seme: 7); ok("il 3D gia' scartato dall'occhio non si riprova ogni volta", i["vulcano"]?.via == .foto && K.scolpite.isEmpty && K.disegni == 0, "\(K.scolpite)")
        f.scolpisci = { _, _ in throw CancellationError() }; f.disegna = { t, _ in t.map { Data($0.utf8) } }
        _ = try? await f.crea([due[1]], domanda: "", seme: 8); ok("l'app si chiude mentre scolpisce: il disegno buono e' salvo", casa.gia(.init(cosa: "conchiglia", inglese: "seashell"))?.finita == false)

        // il 3D che non arriva al giudizio: due tentativi e basta, finche' non si rifa' il disegno o non cambia la rete
        do {
            var qui = CreatiInProva(cartella: cart.appendingPathComponent("tentativi"), rete: "A"); let vul = F.Descrizione(cosa: "vulcano", inglese: "volcano")
            func prova(_ g: (inout F) -> Void = { _ in }) async throws -> SoggettoCreato? { var f = fatta(); f.tenute = qui; g(&f); zero(); return try await f.crea([due[0]], domanda: "", seme: 9)["vulcano"] }
            let nulla: (inout F) -> Void = { $0.scolpisci = { x, _ in K.scolpite.append(x.count); return x.map { _ in nil } } }, cieca: (inout F) -> Void = { $0.lati = { O in O.map { _ in [] } } }, rotta: (inout F) -> Void = { $0.scolpisci = { x, _ in K.scolpite.append(x.count); return x.map { _ in Oggetto3D(splat: Data([1, 2, 3])) } } }
            var volte: [Int] = []; for g in [nulla, cieca, rotta, cieca] { let s = try await prova(g); volte.append(K.scolpite.count); if s?.via != .foto { volte.append(-1) } }
            ok("la rete non da' un oggetto, la pagina non lo mostra: dopo due volte non ci si riprova, e la figura resta", volte == [1, 1, 0, 0] && qui.gia(vul)?.finita == true, "\(volte)")
            qui.rete = "B"; let b = try await prova(); ok("cambiata la rete: si riprova, dallo stesso disegno", b?.via == .macchie && K.scolpite == [1] && K.disegni == 0, "\(K.scolpite) \(K.disegni)")
            qui.togli("creato_vulcano"); for _ in 0..<2 { _ = try await prova(nulla) }; _ = try await prova { $0.riusa = false; nulla(&$0) }
            ok("Rifallo: disegno nuovo, tentativi da capo", K.disegni == 1 && K.scolpite == [1] && qui.tentativi(vul) == 1, "\(K.disegni) \(K.scolpite) \(qui.tentativi(vul))")
            qui.togli("creato_vulcano"); for _ in 0..<3 { _ = try await prova { $0.scolpisci = { _, _ in throw ErroreGiro.nonRiuscito("caldo") } } }
            let c = try await prova(); ok("adesso non si puo' (caldo, memoria) non e' un tentativo", c?.via == .macchie && K.scolpite == [1])

            // approvata piatta, prima di avere lo Scultore
            let lib = LibreriaCreati(cartella: cart.appendingPathComponent("approvate"), rete: "A"); qui = CreatiInProva(cartella: cart.appendingPathComponent("approvate/In prova"), rete: "A")
            var f = fatta(); f.tenute = qui; f.libreria = lib; try lib.salva(piatta); let S = ["creato_vulcano": piatta]
            zero(); f.lati = nil; ok("approvata piatta, senza Scultore: resta quella", try await f.inTondo(S, seme: 1) == S && K.note.isEmpty)
            f.lati = fatta().lati; let t = try await f.inTondo(S, seme: 1)["creato_vulcano"]
            ok("approvata piatta: dallo stesso disegno il 3D, guardato da tre lati, senza ridisegnare", t?.via == .macchie && t?.parti == piatta.parti && K.disegni == 0 && K.scolpite == [1] && K.viste == 3, "\(t?.via as Any) \(K.note)")
            ok("finche' il 3D non e' approvato in libreria resta il disegno", lib.prendi(chiave: "creato_vulcano") == piatta && lib.tutti.count == 1)
            zero(); ok("un altro video prima di approvarlo: si usa lo stesso 3D", try await f.inTondo(S, seme: 2)["creato_vulcano"] == t && K.scolpite.isEmpty)
            if let t { try qui.approva(t, in: lib); ok("approvato: prende il posto del disegno", lib.cerca("vulcano") == t && qui.gia(vul) == nil) }
            try lib.salva(piatta); f = fatta(lati: "1. NO\n2. SI"); f.tenute = qui; f.libreria = lib; zero(); let no = try await f.inTondo(S, seme: 3), n1 = K.scolpite; _ = try await f.inTondo(S, seme: 4)
            ok("il 3D non va bene: resta l'approvata, com'era, e non ci si riprova", no == S && n1 == [1] && K.scolpite == [1] && K.mappe == 0 && lib.prendi(chiave: "creato_vulcano") == piatta && qui.gia(vul) == nil, "\(K.scolpite) \(K.mappe)")
            try qui.approva(piatta, in: lib); ok("riapprovata com'e': i tentativi restano contati", lib.tentativi("creato_vulcano") == LibreriaCreati.tentativi3D)
            var nuova = piatta; nuova.foto?.immagine += " "; ok("un'altra figura con lo stesso nome non e' l'approvata", !lib.ha(nuova))
            var foto = piatta; foto.foto?.generata = nil; foto.foto?.propria = true; try lib.salva(foto); zero(); ok("una foto vera non si scolpisce", try await f.inTondo(["creato_vulcano": foto], seme: 5)["creato_vulcano"] == foto && K.scolpite.isEmpty)
            // disegnata e provata due volte, poi approvata: i tentativi la seguono
            lib.togli("creato_vulcano"); qui.togli("creato_vulcano"); for _ in 0..<2 { _ = try await prova(nulla) }; if let s = qui.gia(vul)?.s { try qui.approva(s, in: lib); ok("approvata dopo due tentativi: non si ricomincia", lib.tentativi("creato_vulcano") == 2 && lib.ha(s)) }
            // dentro il video, per una frase sola
            lib.togli("creato_vulcano"); qui.togli("creato_vulcano"); try lib.salva(piatta); var x = fatta(); x.tenute = qui; x.libreria = lib; zero()
            let vero = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json"))), parole = ["Perché le foglie cambiano colore?", "In autunno la clorofilla sparisce e la foglia diventa gialla.", "Il vulcano invece resta uguale per tutto l'anno."]
            let gi = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { a, s, p, c in s == Giro.figureSystem ? "1 | vulcano" : p.contains("Ho solo questa figura") ? "1" : try await penna(a, s, p, c) })
            var l = TestoTuo.lavoro(id: "ton", seme: 3, domanda: parole[0], frasi: parole); l = try await gi.scriviComunque(l, crea: nil, salva: { _ in }); l.senzaImmagine = ["F3"]; l.immaginiSemplici = ["F3": "x"]
            let y = try await gi.conFigure(l, x, libreria: lib); ok("in un video nuovo l'approvata piatta entra gia' in 3D, senza ridisegnarla", y.creati?["creato_vulcano"]?.via == .macchie && K.disegni == 0 && K.scolpite == [1], "\(y.creati?.mapValues(\.via) ?? [:]) \(K.note)")
        }

        // la libreria tiene i numeri a parte
        let lib = LibreriaCreati(cartella: cart.appendingPathComponent("lib"), tetto: 3, tettoMacchie: 2)
        if let t = tondo {
            try lib.salva(t)
            let peso = (try? Data(contentsOf: lib.cartella.appendingPathComponent(t.chiave + ".json")).count) ?? 0, numeri = try? Data(contentsOf: lib.cartella.appendingPathComponent(t.chiave + ".splat"))
            ok("libreria: scheda leggera, numeri in un file loro, e si rilegge uguale", peso < 2000 && numeri == palla && lib.cerca("vulcano") == t && lib.nominati("Come erutta un vulcano?")["creato_vulcano"] == t && lib.tutti == [t], "\(peso)")
            try FileManager.default.removeItem(at: lib.cartella.appendingPathComponent(t.chiave + ".splat")); ok("libreria: senza i suoi numeri non vale", lib.cerca("vulcano") == nil && lib.tutti.isEmpty)
            for n in ["uno", "due", "tre", "quattro"] { var y = t; y.nome = n; y.parole = [n]; try lib.salva(y); Thread.sleep(forTimeInterval: 0.02) }
            let f = try FileManager.default.contentsOfDirectory(atPath: lib.cartella.path).sorted(); ok("libreria: gli oggetti pesanti hanno un tetto loro, e non restano avanzi", f == ["creato_quattro.json", "creato_quattro.splat", "creato_tre.json", "creato_tre.splat"], "\(f)")
            try lib.salva({ var y = piatta; y.nome = "tre"; y.parole = ["tre"]; return y }()); ok("libreria: rifatta come figura, i vecchi numeri vanno via", !FileManager.default.fileExists(atPath: lib.cartella.appendingPathComponent("creato_tre.splat").path) && lib.cerca("tre")?.via == .foto)
        }

        // dentro il video: la frase, i controlli, il lavoro salvato una volta sola
        let vero = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
        let frasi = ["Perché le foglie cambiano colore?", "In autunno la clorofilla sparisce e la foglia diventa gialla.", "Una conchiglia resta uguale per tutto l'anno.", "Il vulcano si scalda, la conchiglia no."]
        let gi = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero, schemaScena: try SchemaJSON.leggi(Data(contentsOf: URL(fileURLWithPath: "tools/prove/giro/contratto/scena.schema.json")))), chiedi: { a, s, p, c in p.contains("Ho solo questa figura") ? "1" : try await penna(a, s, p, c) })
        var l = TestoTuo.lavoro(id: "uni", seme: 3, domanda: frasi[0], frasi: frasi); l = try await gi.scriviComunque(l, crea: nil, salva: { _ in })
        if let t = tondo, let n = gi.mettiFigura(l, frase: "F4", t), let s = n.scena {
            ok("l'oggetto 3D entra nella frase e fa quello che la frase dice", s.frasi.first { $0.id == "F4" }?.immagini.first?.evento == "scalda", "\(s.frasi.first { $0.id == "F4" }?.immagini ?? [])")
            let ctl = ControlloScena(catalogo: vero.con(n.creati), schemaScena: gi.controllo.schemaScena), male = ctl.controlla(file: try s.json()).filter(\.blocca)
            ok("la scena passa i controlli, forma compresa", male.isEmpty, "\(male.prefix(3))")
            let cg = try CartellaGiro(cart.appendingPathComponent("lavoro")); try cg.salva(n)
            let una = String(decoding: try Data(contentsOf: cg.file("lavoro.json")), as: UTF8.self).components(separatedBy: "\"dati\"").count - 1, tutta = String(decoding: try Data(contentsOf: cg.file("scena.json")), as: UTF8.self).components(separatedBy: "\"dati\"").count - 1
            ok("lavoro.json porta i numeri una volta sola, scena.json resta intera, e si rilegge uguale", una == 1 && tutta == 1 && cg.lavoro?.scena == n.scena && cg.lavoro?.creati == n.creati, "\(una) \(tutta)")
        } else { ok("l'oggetto 3D entra nella frase", false) }
        if let t = tondo {
            let s = Provino.giroAttorno(t, catalogo: vero), K = URL(fileURLWithPath: "tools/prove/giro/contratto")
            for (n, d) in [("scena", try s.json()), ("tempi", try TempiScena.stima(s).json())] {
                let u = K.appendingPathComponent("provino3d.\(n).json"); if ProcessInfo.processInfo.environment["RISCRIVI"] != nil { try d.write(to: u) }
                ok("provino: la pagina prova questa \(n) (altrimenti RISCRIVI=1)", (try? JSONSerialization.jsonObject(with: Data(contentsOf: u)) as? NSDictionary) == (try? JSONSerialization.jsonObject(with: d) as? NSDictionary))
            }
        }
        if let t = tondo { let s = Provino.giroAttorno(t, catalogo: vero), testo = String(decoding: try s.json(), as: UTF8.self).lowercased(); ok("provino: tre lati, e il nome della cosa non si legge da nessuna parte", s.immagini.prefix(3).map(\.vista.lato) == Provino.lati && !testo.contains("vulcano") && !testo.contains("volcano\"") , String(testo.prefix(200))) }
    } catch { ok("unione", false, "\(error)") }
}
