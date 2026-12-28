import Foundation

/// Le figure viste dalla parte giusta: 6 soggetti venuti male davvero, 6 mai visti. Rete, disegnatore e occhio sono finti; le risposte dell'occhio segnate "vera" sono del 4B.
func provaRiferimenti() async {
    typealias F = FiguraGenerata; typealias R = Riferimenti
    struct Caso { var it: String, en: String, pezzi: [(it: String, en: String, dentro: Bool)], file: [(nome: String, licenza: String, visto: String)], vista: R.Vista }
    let by = "CC BY 4.0", sa = "CC BY-SA 3.0", zero = "CC0"
    let casi: [Caso] = [
        .init(it: "motore a scoppio", en: "combustion engine", pezzi: [("pistone", "piston", true), ("biella", "connecting rod", false), ("cilindro", "cylinder", false)], file: [("Moto Guzzi engine cutaway", zero, "A metallic object with cylindrical shapes, grey and silver colors, and visible internal openings.")], vista: .dentro),   // vera
        .init(it: "frigorifero", en: "refrigerator", pezzi: [("serpentina", "condenser coil", false), ("porta", "door", false)], file: [("Refrigerator comp and coil", sa, "A white rectangular object with black zigzag lines and a black circular opening at the bottom."), ("Open refrigerator", by, "A white rectangular box with a black handle and a small green digital display")], vista: .dietro),   // vere
        .init(it: "piramide", en: "great pyramid", pezzi: [("camera del re", "king's chamber", true), ("base", "base", false), ("blocchi", "stone blocks", false)], file: [("East-West cut view of the Great Pyramid", by, "A triangle with narrow tunnels, small chambers and grey lines")], vista: .dentro),
        .init(it: "occhio", en: "human eye", pezzi: [("retina", "retina", true), ("pupilla", "pupil", false), ("iride", "iris", false)], file: [("Schematic diagram of the human eye", sa, "Red retina, blue sclera, clear lens, dark pupil, orange muscle, white optic disc.")], vista: .dentro),   // vera
        .init(it: "telescopio", en: "telescope", pezzi: [("lente", "lens", true), ("tubo", "tube", false), ("oculare", "eyepiece", false)], file: [("Kepschem", sa, "A long tube with a curved lens on the left and thin yellow lines")], vista: .fuori),   // il nome non dice che e' uno schema
        .init(it: "ascensore", en: "elevator", pezzi: [("ganasce", "safety jaws", false), ("fune", "cable", false)], file: [("Elevator cross section", by, "A steel box between two rails with metal jaws and a thick cable")], vista: .dentro),
        .init(it: "ape", en: "honey bee", pezzi: [("ali", "wings", false), ("stomaco", "stomach", true)], file: [("Honey bee diagram", sa, "A striped insect with four thin wings and six legs")], vista: .fuori),
        .init(it: "dente", en: "tooth", pezzi: [("smalto", "enamel", false), ("nervo", "nerve", true), ("radice", "root", false)], file: [("Cross section of a tooth", by, "White enamel over a yellow layer, red nerve in the middle")], vista: .dentro),
        .init(it: "televisore", en: "television set", pezzi: [("prese", "sockets", false), ("griglia", "vent", false)], file: [("Rear view of a television", by, "Black panel with a wide vent and many round sockets")], vista: .dietro),
        .init(it: "castello", en: "castle", pezzi: [("torre", "tower", false), ("mura", "wall", false)], file: [("Castle dating back to 1200", by, "A grey stone tower and a high wall with small windows")], vista: .fuori),
        .init(it: "orologio", en: "mechanical watch", pezzi: [("ingranaggi", "gears", true), ("lancette", "hands", false), ("cassa", "case", false)], file: [("Watch movement exploded view", sa, "Many brass wheels, small screws and a round dial")], vista: .dentro),
        .init(it: "chitarra", en: "guitar", pezzi: [("corde", "strings", false), ("ponte", "bridge", false)], file: [], vista: .fuori)
    ]
    // MARK: rete e modello finti
    let bianca = Data(base64Encoded: bianca16)!
    let buona = Scontorno(immagine: bianca, maschera: bianca, area: 0.4, bordi: 0, unico: 1, lato: 400, griglia: [Double](repeating: 1, count: 576))
    @Sendable func voce(_ t: String, _ l: String, _ n: Int, autore: String = "Anna", lato: Int = 1200) -> String { #"{"title":"File:\#(t).jpg","imageinfo":[{"width":\#(lato),"height":900,"mime":"image/jpeg","url":"https://upload.wikimedia.org/\#(n).jpg","extmetadata":{"LicenseShortName":{"value":"\#(l)"},"Artist":{"value":"\#(autore)"}}}]}"# }
    @Sendable func pagina(_ v: [String]) -> Data { Data(("{\"query\":{\"pages\":[" + v.joined(separator: ",") + "]}}").utf8) }
    final class Diario: @unchecked Sendable { var testi: [[String]] = [], note: [String] = [], occhi = 0, rete = 0 }
    let D = Diario(), C = casi
    @Sendable func prendi(_ u: URL) async -> Data? {
        D.rete += 1
        if u.host == "en.wikipedia.org" { return C.firstIndex { c in URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "titles" && $0.value == c.en } == true }.map { i in pagina(C[i].file.enumerated().map { voce($0.element.nome, $0.element.licenza, i * 10 + $0.offset) }) } }
        return Data(u.lastPathComponent.utf8)
    }
    @Sendable func guardaFoto(_ d: [Data]) async -> [String?] {
        D.occhi += 1
        return d.map { x in Int(String(decoding: x, as: UTF8.self).split(separator: ".")[0]).map { C[$0 / 10].file[$0 % 10].visto } }
    }
    let penna: Giro.Chiedi = { _, s, p, _ in
        guard let c = C.first(where: { p.contains($0.it) || p.contains($0.en) }) else { return "" }
        if s == F.system { return "CAPIRE: x\nPARTI: \(c.pezzi.map(\.it).joined(separator: ", "))\nPARTI IN INGLESE: \(c.pezzi.map(\.en).joined(separator: ", "))" }
        if s == F.systemInglese { return p.contains("NAME:") ? "NAME: \(c.en)\nCOLOUR: gray metal" : c.pezzi.enumerated().map { "\($0.offset + 1). \($0.element.en) | gray metal | on one side" }.joined(separator: "\n") }
        return c.pezzi.first { p.contains("The \($0.en) of") }?.dentro == true ? "INSIDE" : "OUTSIDE"
    }
    /// `alla`: che cosa vede alla cieca nel disegno.
    @Sendable func catena(_ alla: @escaping @Sendable (String) -> String, nome: (@Sendable (String) -> String?)? = nil, confronto: String = "NO") -> F {
        var f = F(chiedi: penna, disegna: { t, _ in D.testi.append(t); return t.map { Data($0.utf8) } },
                  foto: FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { x in var s = buona; s.ritaglio = x; return s }, guarda: { im, q, _ in
            let t = String(decoding: im.last!, as: UTF8.self), c = C.first { t.contains($0.en) }
            switch q {
            case FotoCreata.domandaCiecaInglese: return nome?(t) ?? c?.en ?? "?"
            case FotoCreata.domandaCieca: return nome?(t) ?? c?.it ?? "?"
            case FotoCreata.domandaMarchio: return "NO"
            case R.domandaCieca: return alla(t)
            case R.domandaConfronto: return im.count == 2 ? confronto : "?"
            default: return q.hasPrefix("Scrivi quattro righe") ? "\(c?.it ?? "?")\nSI\nSI\nNO" : "[]"
            }
        }), log: { D.note.append($0) })
        f.riferimenti = { n in await R.guarda(n, prendi: prendi, caldo: { false }, occhio: guardaFoto) }
        return f
    }
    func azzera() { D.testi = []; D.note = []; D.occhi = 0; D.rete = 0 }
    /// Ripete i pezzi chiesti: un disegno riuscito.
    let riuscito: @Sendable (String) -> String = { t in "Grey object showing " + (C.first { t.contains($0.en) }?.pezzi.map(\.en).joined(separator: " and ") ?? "") }

    // MARK: la vista
    do {
        for c in casi {
            azzera()
            let x = try await catena(riuscito).crea([.init(cosa: c.it)], domanda: "Come funziona?", seme: 1), t = D.testi.first?.first ?? ""
            let v: R.Vista = t.contains("cutaway") ? .dentro : t.contains("seen from behind") ? .dietro : .fuori
            ok("vista di \(c.it): \(c.vista.rawValue)", v == c.vista && x.count == 1 && D.testi.count == 1, "\(v) \(D.testi) \(D.note)")
            ok("diario di \(c.it): dice che cosa ha guardato, o perche' no", c.file.isEmpty ? D.note.contains { $0.contains("nessuna immagine libera guardata") && $0.contains("Scelgo io") } : D.note.contains { $0.contains(c.file[0].nome) && $0.contains(c.file[0].visto.prefix(30)) }, "\(D.note)")
        }
        azzera()
        let tre = try await catena(riuscito).crea(casi[0...2].map { .init(cosa: $0.it) }, domanda: "", seme: 1)
        ok("tre cose: l'occhio si apre una volta sola sulle foto libere, e si disegna tutto insieme", tre.count == 3 && D.occhi == 1 && D.testi.map(\.count) == [3], "\(D.occhi) \(D.testi.map(\.count))")
        // da dietro si nominano solo i pezzi visti li'
        azzera(); _ = try await catena(riuscito).crea([.init(cosa: "frigorifero")], domanda: "", seme: 1)
        ok("da dietro: la serpentina si', la porta no", D.testi[0][0].contains("Clearly visible: condenser coil.") && !D.testi[0][0].contains("door"), D.testi[0][0])
        azzera(); _ = try await catena(riuscito).crea([.init(cosa: "frigorifero", frasi: ["All'interno del frigorifero fa freddo."])], domanda: "", seme: 1)
        ok("la voce dice \"all'interno\": non si gira da dietro", D.testi[0][0].contains("cutaway"), D.testi[0][0])

        // MARK: senza rete, caldo, lento: come oggi
        var oggi = catena(riuscito); oggi.riferimenti = nil; azzera()
        for c in casi { _ = try await oggi.crea([.init(cosa: c.it)], domanda: "", seme: 1) }
        let prima = D.testi
        func uguale(_ n: String, _ e: @escaping @Sendable ([String]) async -> [R.Esito], _ dice: String) async throws {
            var f = catena(riuscito); f.riferimenti = e; azzera()
            for c in casi { _ = try await f.crea([.init(cosa: c.it)], domanda: "", seme: 1) }
            ok(n, D.testi == prima && D.note.contains { $0.contains(dice) }, "\(D.note.prefix(3))")
        }
        try await uguale("senza rete: gli stessi disegni di oggi, e lo dice", { await R.guarda($0, prendi: { _ in nil }, caldo: { false }, occhio: guardaFoto) }, "la rete non risponde")
        try await uguale("telefono caldo: idem, e non cerca", { await R.guarda($0, prendi: prendi, caldo: { true }, occhio: guardaFoto) }, "il telefono e' caldo")
        ok("telefono caldo: niente rete e niente occhio", D.rete == 0 && D.occhi == 0)
        try await uguale("l'occhio non risponde: idem", { await R.guarda($0, prendi: prendi, caldo: { false }, occhio: { $0.map { _ in nil } }) }, "non ha risposto")
        let da = Date(), lento = await R.guarda(["telescope"], prendi: { _ in try? await Task.sleep(nanoseconds: 5_000_000_000); return nil }, caldo: { false }, occhio: guardaFoto, attesa: 0.3)
        ok("rete lenta: dopo l'attesa si va avanti", lento.first?.perche != nil && Date().timeIntervalSince(da) < 3, "\(Date().timeIntervalSince(da))")

        // MARK: il disegno
        let cieco: @Sendable (String) -> String = { _ in "A smooth grey box with a black handle" }
        azzera(); var x = try await catena(cieco).crea([.init(cosa: "dente")], domanda: "", seme: 1)
        ok("nessun pezzo in vista: si rifa' una volta sola, chiedendo meglio, e non si scarta", D.testi.count == 2 && D.testi[1][0].contains("sliced exactly in half") && D.testi[1][0].contains("enamel, nerve") && x.count == 1 && D.note.contains { $0.contains("tengo la prima") }, "\(D.testi) \(D.note)")
        ok("il confronto con la foto sta solo nel diario", D.note.contains { $0.contains("solo per saperlo: NO") }, "\(D.note)")
        azzera(); x = try await catena({ $0.contains("sliced") ? riuscito($0) : cieco($0) }).crea([.init(cosa: "dente")], domanda: "", seme: 1)
        ok("la seconda fa vedere i pezzi: si tiene quella", D.testi.count == 2 && x.count == 1 && D.note.contains { $0.contains("tengo questa") }, "\(D.note)")
        azzera(); x = try await catena(cieco, nome: { $0.contains("sliced") ? "Snail" : nil }).crea([.init(cosa: "dente")], domanda: "", seme: 1)
        ok("la seconda non si riconosce: resta la prima", D.testi.count == 2 && x.count == 1 && D.note.contains { $0.contains("la seconda non va") }, "\(D.note)")
        azzera(); var rotto = catena(cieco); rotto.disegna = { t, _ in D.testi.append(t); if D.testi.count > 1 { throw ErroreGiro.nonRiuscito("memoria piena") }; return t.map { Data($0.utf8) } }
        ok("il disegnatore si ferma alla seconda: resta la prima", try await rotto.crea([.init(cosa: "dente")], domanda: "", seme: 1).count == 1 && D.testi.count == 2)
        azzera(); var caldo = catena(cieco); caldo.caldo = { true }
        ok("telefono caldo: non si rifa'", try await caldo.crea([.init(cosa: "dente")], domanda: "", seme: 1).count == 1 && D.testi.count == 1 && D.note.contains { $0.contains("caldo: tengo questa") }, "\(D.note)")
        azzera(); _ = try await catena({ _ in "[]" }).crea([.init(cosa: "dente")], domanda: "", seme: 1)
        ok("una risposta vuota non fa rifare niente", D.testi.count == 1)
        azzera(); x = try await catena(cieco).crea([.init(cosa: "chitarra")], domanda: "", seme: 1)
        ok("una cosa vista da fuori non si rifa' per i pezzi", D.testi.count == 1 && x.count == 1 && !D.note.contains { $0.contains("nel disegno") })
        azzera(); x = try await catena(riuscito, nome: { $0.contains("behind") ? "Cabinet" : nil }).crea([.init(cosa: "frigorifero")], domanda: "", seme: 1)
        ok("da dietro non si riconosce: il secondo tentativo torna davanti, come oggi", D.testi.count == 2 && D.testi[1][0].contains("typical refrigerator") && !D.testi[1][0].contains("behind") && x.count == 1, "\(D.testi) \(D.note)")
    } catch { ok("riferimenti", false, "\(error)") }

    // MARK: i due elenchi
    let T = R.leggi(pagina([voce("Pump cutaway", "CC BY-SA 4.0", 1), voce("Pump section", by, 2), voce("Pump interior", by, 3, autore: ""), voce("Pump cross section", "CC BY-NC 4.0", 4), voce("Pump cutaway nd", "CC BY-ND 4.0", 5), voce("Pump logo", zero, 6), voce("Pump piccola", zero, 7, lato: 150), voce("Pump GFDL", "GFDL", 8)]), massimo: 9)
    ok("guardare: anche BY-SA e senza autore; NC, ND, GFDL, logo e piccole no", Set(T.map(\.titolo)) == ["Pump cutaway", "Pump section", "Pump interior"], "\(T.map(\.titolo))")
    ok("disegnare: solo licenza aperta e con l'autore", R.daDisegnare(T).map(\.titolo) == ["Pump section"], "\(R.daDisegnare(T).map(\.titolo))")
    ok("rotto o vuoto", R.leggi(Data("x".utf8)).isEmpty && R.leggi(Data("{}".utf8)).isEmpty)
    ok("pezzi: anche dalla forma; mai da una cosa qualsiasi", R.visti("black zigzag lines", ["condenser coil"]).count == 1 && R.visti("A round, pale pink sphere with a central black opening surrounded by textured rings.", ["retina", "lens"]).isEmpty)

    await provaNera()
}

/// Una figura nera coi tempi veri: si cambia da sola una volta, se no si dice come prima.
private actor PaginaNera: PaginaScena {
    let vera = PaginaFinta(); var nera: String, sempre: Bool, prima: Scena?, figure: [String] = []
    init(_ n: String, sempre: Bool = false) { nera = n; self.sempre = sempre }
    func esito() async throws -> EsitoPagina { await vera.esito() }
    func carica(_ s: Data, _ t: Data) async throws -> EsitoPagina { prima = prima ?? (try? JSONDecoder().decode(Scena.self, from: s)); return await vera.carica(s, t) }
    func linea() async throws -> LineaScena { await vera.linea() }
    func conti(_ ids: [String]?) async throws -> ContiScena {
        var c = await vera.conti(ids); let ora = await vera.scena
        for i in c.immagini.indices where c.immagini[i].id == nera && (sempre || ora?.immagini.first { $0.id == nera } == prima?.immagini.first { $0.id == nera }) { c.immagini[i].nera = true; c.immagini[i].ok = false }
        return c
    }
    func ferma(_ id: String, lato: Int) async throws -> FermaScena { figure.append(id); return await vera.ferma(id, lato: lato) }
    func libera() async { await vera.libera() }
}
private func provaNera() async {
    // l'esempio e' scritto a mano: nell'app una scena e' sempre gia' passata dal compilatore
    guard let s0 = try? JSONDecoder().decode(Scena.self, from: file("esempio-finestrino.scena.json")), let s = try? Compilatore(catalogo, controllo: controllo).verificata(s0).get() else { ok("nera: scena di esempio", false); return }
    let dir = try! CartellaGiro(FileManager.default.temporaryDirectory.appendingPathComponent("nera-\(UUID().uuidString)"))
    defer { try? FileManager.default.removeItem(at: dir.url) }
    var l = lavoro(); l.scena = s
    try! dir.salva(l)
    let tempi = TempiScena.stima(s), off = Officina(cartella: dir, giro: giro(Finto([:]))), id = s.immagini[1].id
    let resta = PaginaNera(id, sempre: true)
    do { _ = try await off.prepara(tempi) { resta }; ok("nera: se non migliora si ferma e lo dice", false) } catch { ok("nera: se non migliora si ferma e lo dice", error.localizedDescription.contains("esce nera"), error.localizedDescription) }
    ok("nera: e la scena resta quella di prima", dir.lavoro?.scena == s)
    var f = dir.figure; f.scena = CartellaGiro.impronta(try! s.json()); f.impronte[id] = "x"; try! dir.scrivi(f, "conti.json")
    let va = PaginaNera(id), r = try? await off.prepara(tempi) { va }
    let n = dir.lavoro?.scena
    ok("nera: si cambia da sola una volta e si va avanti", r != nil && n != nil && n != s && r?.scena == (try? n!.json()) && r?.linea.intera == true, "\(r == nil)")
    ok("nera: cambia solo quella figura, parole e tempi restano", n?.frasi.map(\.testo) == s.frasi.map(\.testo) && zip(n?.immagini ?? [], s.immagini).filter { $0 != $1 }.map(\.0.id) == [id] && r?.tempi == (try? tempi.json()), "\(zip(n?.immagini ?? [], s.immagini).filter { $0 != $1 }) \(n?.frasi.map(\.testo) == s.frasi.map(\.testo)) \(r?.tempi == (try? tempi.json()))")
    ok("nera: la scheda ha la figura nuova", dir.figure.scena == n.flatMap { try? CartellaGiro.impronta($0.json()) } && dir.c_e(id + ".jpg") && dir.figure.impronte[id] == nil && dir.figure.difetti.isEmpty)
    let a = await va.vera.caricate; _ = try? await off.prepara(tempi) { va }
    ok("nera: la volta dopo non si rifa'", await va.vera.caricate == a)
}
