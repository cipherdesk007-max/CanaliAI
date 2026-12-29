import Foundation

/// Il prompt completo incollato in chat: si legge in tutti i modi in cui lo si puo' scrivere, e le scene scritte arrivano nel video come sono. Modello, pittore e occhio sono finti; catalogo, controlli e montaggio sono veri.
func provaRegiaScritta() async {
    typealias S = CopioneScene
    func ok(_ n: String, _ b: Bool, _ x: @autoclosure () -> String = "") { mostraOK("scene scritte: " + n, b, x()) }
    func caso(_ n: String) -> String { struct C: Decodable { var frase: String }; return try! JSONDecoder().decode(C.self, from: Data(contentsOf: URL(fileURLWithPath: "tools/prove/intero/registrate/\(n)/caso.json"))).frase }
    let mare = caso("sottomarino-scene"), pietra = caso("piramide-scene")

    // --- leggere
    let a = S.leggi(mare)
    ok("il prompt pulito", a?.canale == "Aperto a Metà" && a?.argomento == "Come fa un sottomarino a scendere e a risalire?" && a?.protagonista?.nome == "sottomarino" && a?.protagonista?.colore == "grigio" && a?.protagonista?.pezzi == ["casse di zavorra", "elica", "timoni"] && a?.frasi.count == 13 && a?.manca == [], "\(a as Any)")
    ok("le parti di una scena", a?.frasi[4].cosa == "le casse di zavorra" && a?.frasi[4].dove == "sott'acqua" && a?.frasi[4].cambia == "si riempiono d'acqua" && a?.frasi[1].etichetta == "casse di zavorra")
    let b = S.leggi(pietra)
    ok("tabella e grassetti", b?.frasi.count == 11 && b?.altre.map(\.nome) == ["blocco di pietra", "slitta di legno", "rampa di mattoni", "barca a vela", "martello"] && b?.frasi[4].cambia == "avanza" && b?.frasi[4].etichetta == "" && b?.canale == "Aperto a Metà", "\(b as Any)")
    // la stessa cosa scritta in altri modi
    let base = S.leggi(mare)!, modi: [(String, (String) -> String)] = [
        ("tutto maiuscolo nelle chiavi", { ["Canale", "Argomento", "Protagonista", "Pezzi", "Voce", "Si vede", "cosa", "dove", "cambia", "etichetta", "Colore"].reduce($0) { t, k in t.replacingOccurrences(of: k + ":", with: k.uppercased() + ":") } }),
        ("apostrofi curvi", { $0.replacingOccurrences(of: "'", with: "\u{2019}") }),
        ("grassetti", { ["Canale:", "Argomento:", "Protagonista:", "Voce:", "Si vede:"].reduce($0) { t, k in t.replacingOccurrences(of: k, with: "**\(k)**") } }),
        ("righe vuote ovunque", { $0.replacingOccurrences(of: "\n", with: "\n\n\n") }),
        ("trattini al posto dei numeri", { $0.replacingOccurrences(of: #"(?m)^\d+\. "#, with: "- ", options: .regularExpression) }),
        ("numeri con la parentesi", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "$1) ", options: .regularExpression) }),
        ("Frase 1:", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "Frase $1:\n", options: .regularExpression) }),
        ("### Scena 1", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "### Scena $1\n", options: .regularExpression) }),
        ("una chiave per riga, coi trattini", { $0.replacingOccurrences(of: "; ", with: "\n   - ") }),
        ("tutto su una riga", { $0.replacingOccurrences(of: "\n", with: " ") }),
        ("a capo di Windows", { $0.replacingOccurrences(of: "\n", with: "\r\n") }),
        ("davanti una richiesta", { "Fai questo video, segui le scene.\n\n" + $0 }),
        ("saluti in fondo", { $0 + "\n\nNote: niente musica forte." }),
    ]
    for (n, f) in modi {
        let x = S.leggi(f(mare))
        let bene = x.map { x in x.canale.map { $0.replacingOccurrences(of: "\u{2019}", with: "'") } == base.canale && x.argomento == base.argomento && x.protagonista?.nome == base.protagonista?.nome && x.frasi.map(\.voce) == base.frasi.map(\.voce) && x.frasi.map(\.cambia) == base.frasi.map(\.cambia) && x.frasi.map(\.cosa) == base.frasi.map(\.cosa) && x.frasi.map(\.dove) == base.frasi.map(\.dove) } == true
        ok("si legge uguale: " + n, bene, x.map { x in "\(x.canale ?? "-") \(x.argomento) \(x.protagonista?.nome ?? "-") \(x.frasi.count): " + (zip(x.frasi, base.frasi).first { $0 != $1 }.map { "\($0)\n   doveva \($1)" } ?? "") } ?? "nil")
    }
    // quello che manca si dice, e il resto si capisce
    let c = S.leggi("1. L'ape sente il profumo.\nSi vede: l'ape sul fiore\n2. Poi torna a casa.\n3. Voce: E dorme.\nSi vede: l'ape, ferma")
    ok("pezzi mancanti: si capisce il resto e si dice", c?.frasi.count == 3 && c?.manca.contains { $0.contains("canale") } == true && c?.manca.contains { $0.contains("argomento") } == true && c?.manca.contains { $0.contains("protagonista") } == true && c?.manca.contains { $0.contains("frase 2") } == true, "\(c as Any)")
    ok("una scena senza voce si dice", S.leggi(mare + "\n14. Si vede: il mare vuoto")?.manca.contains { $0.contains("scena 14") } == true, "\(S.leggi(mare + "\n14. Si vede: il mare vuoto")?.manca ?? [])")
    // senza scene tutto resta come prima
    for t in ["Fai uno short dove spieghi il sottomarino per il canale Aperto a Meta'", "fai un video con questo testo: Il mare è blu. Il cielo pure.", "Titolo: il mare\nIl mare è blu.\nIl cielo pure.", "cambia la voce: più lenta. E nel video si vede: poco", "Voce: più lenta\nMusica: più bassa", "Che cosa si vede: il mare o il cielo?", "Argomento: il sottomarino\nCanale: Aperto a Metà", a!.testo] { ok("non e' un prompt con le scene: " + t.prefix(40), S.leggi(t) == nil, "\(S.leggi(t) as Any)") }
    if case .leggi(let t, let q)? = CopioneMio.leggi(mare) { ok("in chat: tutto intero, col suo canale", t == mare.trimmingCharacters(in: .whitespacesAndNewlines) && q == "per il canale \"Aperto a Metà\"", q) } else { ok("in chat: tutto intero", false) }
    ok("il titolo e' l'argomento", CopioneMio.titolo(mare).titolo.hasPrefix("Come fa un sottomarino"), CopioneMio.titolo(mare).titolo)
    let m = TestoTuo.misura(mare); ok("si misura solo la voce", !m.corto && !m.lungo && (45...100).contains(m.secondi), "\(m)")

    // --- i cambiamenti: ogni esempio dell'elenco si legge, e porta a un evento che il motore ha davvero
    var figura = SoggettoCreato(nome: "cosa", dice: "una cosa", parole: ["cosa"], via: .foto, parti: [.init(id: "pezzo", dice: "pezzo", parole: ["pezzo"])]); figura.nome = "cosa"
    let interi = Set(figura.eventi("insieme") + ["avvicina", "allontana", "sorvola"]), parti = Set(figura.eventi("pezzo") + ["avvicina", "allontana", "sorvola"])
    for (k, x) in CambioScena.tutti.enumerated() {
        ok("si legge: " + x.esempio, CambioScena.trova(x.esempio).first?.k == k, "\(CambioScena.trova(x.esempio).map { $0.cambio.dice })")
        ok("il motore lo sa fare: " + x.dice, x.intero.map(interi.contains) ?? true && x.parte.map(parti.contains) ?? true && (x.intero != nil || x.parte != nil || x.azione != nil))
        if let a = x.azione { ok("schema completo: " + x.dice, SchemaVideo.completo(.init(id: "p1", azione: a, cosa: a == .rompe ? nil : "nave", voci: a == .rompe ? ["nave"] : nil))) }
    }
    ok("nessun evento della figura resta fuori dall'elenco", interi.isSubset(of: Set(CambioScena.tutti.compactMap(\.intero))) && parti.subtracting(["allontana", "sorvola"]).isSubset(of: Set(CambioScena.tutti.compactMap(\.parte))), "\(interi.subtracting(CambioScena.tutti.compactMap(\.intero))) \(parti.subtracting(CambioScena.tutti.compactMap(\.parte)))")
    ok("negato non vale", CambioScena.trova("non scende e non si riempie").isEmpty, "\(CambioScena.trova("non scende e non si riempie"))")
    ok("due cambiamenti, nell'ordine detto", CambioScena.trova("scende e poi escono bolle").compactMap(\.cambio.intero) == ["cade", "libera"])

    // --- atti e posti
    for D in [["a", "a", "a", "a", "a"], ["a", "b", "b"], Array("abcdefghijkl").map(String.init), Array(repeating: "a", count: 24), ["a", "a", "b", "b", "b", "b", "c"]] { let t = Giro.attiScritti(D); ok("atti: \(D.joined())", t.reduce(0, +) == D.count && (3...9).contains(t.count) && t.allSatisfy { (1...3).contains($0) }, "\(t)") }
    for (t, p) in [("in fondo al mare", Posto.Tipo.sottacqua), ("sott'acqua", .sottacqua), ("sul mare", .acqua), ("in cucina", .stanza), ("nello spazio", .spazio), ("nel deserto, al tramonto", .terra), ("in officina", .stanza), ("nel cielo", .cielo), ("in una cava", .terra), ("sul fiume", .acqua)] { ok("posto: " + t, Giro.postoScritto(t)?.tipo == p, "\(Giro.postoScritto(t)?.tipo as Any)") }

    // --- la scena
    let bianca = Data(base64Encoded: bianca16)!, buona = Scontorno(immagine: bianca, maschera: bianca, area: 0.4, bordi: 0, unico: 1, lato: 400, griglia: [Double](repeating: 1, count: 576))
    final class Diario: @unchecked Sendable { var testi: [String] = [], note: [String] = [], prompt: [(String, String)] = [] }
    let D = Diario()
    let inglese = ["sottomarino": "submarine", "piramide": "pyramid", "blocco": "stone block", "slitta": "sled", "rampa": "ramp", "barca": "sailing boat", "martello": "hammer", "zavorra": "ballast tanks", "elica": "propeller", "timoni": "rudders"]
    @Sendable func risponde(_ s: String, _ p: String) -> String {
        D.prompt.append((s, p))
        if s == FiguraGenerata.systemScritta {
            let nome = p.components(separatedBy: "in Italian: \"").dropFirst().first?.components(separatedBy: "\"").first ?? ""
            var out = "NAME: \(inglese.first { nome.contains($0.key) }?.value ?? "thing")\nLOOK: long and slender"
            for (i, x) in p.components(separatedBy: "\n").filter({ $0.range(of: #"^\d\. "#, options: .regularExpression) != nil }).enumerated() { out += "\n\(i + 1). \(inglese.first { x.contains($0.key) }?.value ?? "part") | \(x.contains("casse") ? "INSIDE" : "OUTSIDE")" }
            return out
        }
        if s == Giro.traduciPostiSystem { return "1. calm open sea at noon\n2. deep blue sea" }
        return ""
    }
    let g = Giro(catalogo: vero, controllo: controllo, chiedi: { _, s, p, _ in risponde(s, p) }, log: { a, t in D.note.append("[\(a)] \(t)") })
    func pittore(tranne: String = "-") -> FiguraGenerata {
        final class Ora: @unchecked Sendable { var nomi: [Data: String] = [:] }; let O = Ora()
        // ogni "disegno" porta la sua descrizione; l'occhio la rilegge
        let foto = FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { d in var x = buona; x.ritaglio = d; O.nomi[bianca] = String(decoding: d, as: UTF8.self); return x }, guarda: { I, q, _ in
            let t = I.compactMap { O.nomi[$0] ?? String(data: $0, encoding: .utf8) }.last ?? ""
            if q.contains("NO, oppure SI") { return "NO" }
            return t.contains(tranne) ? "una scarpa" : inglese.first { t.contains($0.value) }.map { $0.key } ?? "SI" })
        var F = FiguraGenerata(chiedi: g.chiedi, disegna: { T, _ in D.testi += T; return T.map { Data($0.utf8) } }, foto: foto, log: { D.note.append("[Scultore] \($0)") }); F.inglese = { _ in nil }; return F
    }
    /// Il giudizio vero e' provato altrove (generata.swift): qui le figure sono gia' pronte.
    func pronte(_ S: [(String, [String], [String])]) -> [String: SoggettoCreato] {
        Dictionary(uniqueKeysWithValues: S.map { n, p, d in var x = FotoCreata.soggetto(n, buona, parti: p.map { ($0, [0.2, 0.2, 0.5, 0.5]) }, credito: nil, altre: []); x.foto?.generata = true; x.foto?.propria = nil; x.foto?.inglese = "thing"; return (n, x.conInterni(d)) })
    }
    func gira(_ t: String, _ F: [String: SoggettoCreato]) async -> Giro.Lavoro? {
        do { return try await g.daScene(S.leggi(t)!, id: "prova", seme: 7, figure: { _, _, _ in F }) } catch { ok("il giro non si ferma", false, "\(error)"); return nil }
    }
    func eventi(_ l: Giro.Lavoro?, _ n: Int) -> [String] { l?.scena?.frasi.first { $0.id == "F\(n)" }?.immagini.map { $0.parte + " " + $0.evento } ?? [] }

    if let l = await gira(mare, pronte([("sottomarino", ["elica"], ["casse di zavorra"])])), let s = l.scena {
        let voluti = ["sottomarino.insieme galleggia", "sottomarino.casse_zavorra accende", "sottomarino.insieme galleggia", "sottomarino.insieme libera", "sottomarino.casse_zavorra riempie", "sottomarino.insieme cade", "sottomarino.insieme spinge", "sottomarino.insieme sorvola", "sottomarino.insieme scorre", "sottomarino.insieme allinea", "sottomarino.casse_zavorra svuota", "sottomarino.insieme solleva", "sottomarino.insieme galleggia"]
        // una voce di due frasi resta una scena sola: si guarda la prima immagine di ogni frase scritta
        var k = 0; let prime = S.leggi(mare)!.frasi.map { f -> Int in defer { k += TestoTuo.spezza(f.voce, k).count }; return k + 1 }
        for (i, v) in voluti.enumerated() { ok("sottomarino, frase \(i + 1): \(v)", eventi(l, prime[i]).first?.hasPrefix(v) == true, "\(eventi(l, prime[i]))") }
        ok("un protagonista solo per tutto il video", Set(s.immagini.map { String($0.parte.prefix { $0 != "." }) }) == ["sottomarino"])
        ok("le parole sono quelle scritte", s.frasi.map(\.testo).joined(separator: " ") == S.leggi(mare)!.frasi.map(\.voce).joined(separator: " "))
        ok("etichette: quella scritta, senza inventarne", s.immagini.flatMap(\.etichette).compactMap(\.testo).contains("casse di zavorra") && s.immagini.flatMap(\.etichette).compactMap(\.testo).contains("timoni"), "\(s.immagini.flatMap(\.etichette))")
        ok("posti: mare e sott'acqua, ogni atto ha il suo", Set(l.posti?.voci.values.map(\.tipo) ?? []) == [.acqua, .sottacqua] && s.atti.allSatisfy { $0.posto != nil }, "\(l.posti as Any)")
        ok("la traduzione dei posti la fa l'AI dell'app", l.posti?.voci["P1"]?.inglese == "calm open sea at noon", "\(l.posti?.voci["P1"]?.inglese ?? "-")")
        ok("la scena passa tutti i controlli", { let c = vero.con(l.creati); return ControlloScena(catalogo: c, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi).controlla(s).first(where: \.blocca) == nil }())
        ok("niente da dire: si e' fatto tutto", l.regia?.note == [], "\(l.regia?.note ?? [])")
        ok("e' un testo della persona: nessuno lo tocca", l.tuo == true && l.scritta && l.mie?.count == s.frasi.count && l.dubbi == [:])
        let j = try? JSONDecoder().decode(Giro.Lavoro.self, from: JSONEncoder().encode(l)); ok("si salva e si riapre", j?.regia == l.regia && j?.scena == l.scena)
    }
    if let l = await gira(pietra, pronte(["piramide", "blocco di pietra", "slitta di legno", "rampa di mattoni", "barca a vela", "martello"].map { ($0, [], []) })), l.scena != nil {
        let passi = l.passiSchema.map { "\($0.azione) " + $0.nomi.joined(separator: "+") + " \($0.esito?.rawValue ?? "")" }
        ok("due cose insieme: ognuna col suo disegno", l.passiSchema.count == 3 && Set(l.oggettiFatti.map(\.nome)) == ["martello", "blocco di pietra", "slitta di legno", "rampa di mattoni"], "\(passi) \(l.oggettiFatti.map(\.nome)) \(l.regia?.note ?? [])")
        ok("il blocco sta sulla slitta", l.passiSchema.contains { $0.esito == .sopra && $0.da == "blocco di pietra" && $0.a == "slitta di legno" }, "\(passi)")
        ok("la piramide si costruisce, cresce, si copre", eventi(l, 8).first == "piramide.insieme forma" && eventi(l, 9).first == "piramide.insieme gonfia" && eventi(l, 10).first == "piramide.insieme ricopre", "\((8...11).map { eventi(l, $0) })")
        ok("la barca avanza", eventi(l, 6).first == "barca_vela.insieme scorre", "\(eventi(l, 6))")
        ok("note: \(l.regia?.note.count ?? -1)", (l.regia?.note.count ?? 9) <= 1, "\(l.regia?.note ?? [])")
    }
    // quello che non si sa fare: la cosa piu' vicina, e si dice
    let strano = mare.replacingOccurrences(of: "cambia: si inclina", with: "cambia: balla il tango").replacingOccurrences(of: "dove: sul mare", with: "dove: nel paese dei balocchi").replacingOccurrences(of: "cosa: le casse di zavorra; dove: sott'acqua; cambia: si svuotano", with: "cosa: le casse di zavorra; dove: sott'acqua; cambia: galleggiano")
    if let l = await gira(strano, pronte([("sottomarino", [], ["casse di zavorra"])])) {
        let N = l.regia?.note ?? []
        ok("impossibile: si dice e si va avanti", N.contains { $0.contains("frase 10") && $0.contains("balla il tango") } && N.contains { $0.contains("balocchi") } && N.contains { $0.contains("frase 11") }, "\(N)")
        ok("e la scheda lo sa", l.immaginiSemplici?.isEmpty == false && l.scena != nil)
    }
    let mancaUna = pronte(["piramide", "blocco di pietra", "rampa di mattoni", "barca a vela", "martello"].map { ($0, [], []) })
    if let l = await gira(pietra, mancaUna) { ok("un disegno non viene: il video si fa e si dice", l.scena != nil && l.regia?.note.contains { $0.contains("slitta") } == true, "\(l.regia?.note ?? [])") }
    if let l = await gira("Canale: x\nArgomento: il cuore\n1. Voce: Il cuore batte ogni secondo della tua vita.\nSi vede: il cuore\n2. Voce: Spinge il sangue in tutto il corpo.\nSi vede: il cuore, si gonfia\n3. Voce: Non si ferma mai, nemmeno quando dormi.\nSi vede: il cuore che si restringe", pronte([("cuore", [], [])])) { ok("senza righe \"cosa\" e senza protagonista", l.scena.map { Set($0.immagini.map { String($0.parte.prefix { $0 != "." }) }).count == 1 } == true, "\((1...3).map { eventi(l, $0) }) \(l.regia?.note ?? [])") }
    do { _ = try await g.daScene(S.leggi(mare)!, id: "x", seme: 1, figure: { _, _, _ in [:] }); ok("niente disegni: lo si dice, e l'app torna alle immagini sue", false) } catch ErroreGiro.nonSo(let t) { ok("niente disegni: lo si dice", t.contains("sottomarino"), t) } catch { ok("niente disegni", false, "\(error)") }

    // --- la figura descritta dalla persona
    do {
        let F = pittore(), giallo = S.cosa("un sottomarino giallo, lungo e affusolato")!
        ok("il colore si capisce", giallo.colore == "giallo" && giallo.nome == "sottomarino" && S.coloreInglese("giallo scuro") == "dark yellow" && S.coloreInglese("azzurro") == "light blue" && S.coloreInglese("rossa") == "red", "\(giallo)")
        let d = try await F.descrivi(.init(cosa: "sottomarino", scritta: a!.protagonista), domanda: "x")
        ok("descritta: nome col colore, aspetto e pezzi tradotti", d?.inglese == "gray submarine" && d?.aspetto.contains("long and slender") == true && d?.aspetto.contains("propeller") == true && d?.aspetto.contains("ballast") == false && d?.interni == ["casse di zavorra"], "\(d as Any)")
        ok("il colore resta anche quando si rifa'", d.map { F.corretta($0, .altro("scarpa")).contains("gray submarine") } == true)
        ok("una domanda sola", D.prompt.filter { $0.0 == FiguraGenerata.systemScritta }.count == 1)
        let no = try await F.descrivi(.init(cosa: "topolino", scritta: .init(nome: "topolino", aspetto: "di disney")), domanda: "x"); ok("marchi e persone no", no == nil)
    } catch { ok("figura descritta", false, "\(error)") }
}
private extension FiguraGenerata { func corretta(_ d: Descrizione, _ x: Difetto) -> String { Self.corretta(d, x) } }
