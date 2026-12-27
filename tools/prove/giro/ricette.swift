import Foundation

/// Esempi fatti bene e ricette, con il catalogo vero dell'app (la prova gira dalla cartella del progetto).
func provaRicette() async {
    let R = URL(fileURLWithPath: "CanaliAI/Resources")
    guard let cat = (try? Data(contentsOf: R.appendingPathComponent("Scene/catalogo.json"))).flatMap({ try? JSONDecoder().decode(Catalogo.self, from: $0) }) else { ok("ricette: catalogo vero", false); return }
    let a = RaccoltaEsempi.dellApp { try? Data(contentsOf: R.appendingPathComponent("Esempi/" + $0)) }, k = ControlloScena(catalogo: cat), C = Compilatore(cat, controllo: k)
    let E = RaccoltaEsempi(ricette: a.ricette, dentro: a.esempi, miei: []), r = E.ricettario
    ok("esempi: ci sono tutti", ["finestrino", "rialto", "dita", "terremoti", "diamanti", "neve"].allSatisfy { n in a.esempi.contains { $0.esempio.id == n } } && a.ricette.count == 4, "\(a.esempi.map(\.esempio.id))")
    for v in a.esempi {
        let n = v.esempio.id
        if case .failure(let p) = C.verificata(v.scena) { ok("esempio \(n): si disegna col catalogo di oggi", false, "\(p)") } else { ok("esempio \(n)", true) }
        ok("esempio \(n): completo", v.tempi != nil && !v.esempio.perche.isEmpty && !v.esempio.fonti.isEmpty && a.ricette.contains { $0.id == v.esempio.ricetta } && FileManager.default.fileExists(atPath: R.path + "/Esempi/esempio-\(n).jpg"))
        ok("esempio \(n): sta nel tipo giusto", r.tipo(v.scena.domanda)?.id == v.esempio.ricetta, r.tipo(v.scena.domanda)?.id ?? "nessuno")
    }
    for (q, t) in [("Come si forma un arcobaleno?", "forma"), ("Come nasce un vulcano?", "forma"), ("Come funziona un motore di ricerca?", "funziona"), ("Come fanno gli aerei a volare?", "funziona"), ("Perché il mare è salato?", "succede"), ("Perche' le navi galleggiano?", "succede"), ("Perché Saturno ha gli anelli?", "fatto_cosi"), ("Chi era Giulio Cesare?", nil), ("I 5 animali piu' veloci", nil)] as [(String, String?)] {
        ok("tipo di domanda: \(q)", r.tipo(q)?.id == t, r.tipo(q)?.id ?? "nessuno")
    }

    // applicata: testo, fatti ed eventi che spiegano non si toccano, e la scena passa sempre
    for v in a.esempi {
        guard case .success(let s) = C.verificata(v.scena), let (x, id) = r.per(s.domanda, scena: s) else { ok("ricetta su \(v.esempio.id)", false); continue }
        let (d, passi) = C.conRicetta(s, x)
        ok("ricetta su \(v.esempio.id): testo e fatti restano", d.frasi.map(\.testo) == s.frasi.map(\.testo) && d.fatti == s.fatti && d.frasi.map(\.fatti) == s.frasi.map(\.fatti) && d.soggetti == s.soggetti && id != nil)
        let eventi = { (z: Scena) in z.immagini.filter { cat.spiega(evento: $0.evento) }.map { $0.parte + $0.evento } }
        ok("ricetta su \(v.esempio.id): gli eventi che spiegano ci sono ancora", Set(eventi(s)).isSubset(of: Set(eventi(d))), "\(passi)")
        if case .failure(let p) = C.verificata(d) { ok("ricetta su \(v.esempio.id): passa i controlli", false, "\(p)") }
        ok("ricetta su \(v.esempio.id): due volte uguale", C.conRicetta(s, x).scena == d)
        // e mai le parole di un esempio in un altro video
        ok("ricetta: nei dati non c'e' testo di un esempio", !a.esempi.flatMap { $0.scena.frasi.map(\.testo) }.contains { t in (try? JSONEncoder().encode(x)).map { String(decoding: $0, as: UTF8.self).contains(t) } == true })
    }
    if let s = a.esempi.first?.scena {
        ok("nessuna ricetta: non cambia niente", r.per("Chi era Giulio Cesare?", scena: s) == nil)
        ok("scelto dalla persona: vale per ogni domanda", r.per("Chi era Giulio Cesare?", scena: s, scelto: "neve").map { $0.esempio == "neve" && $0.ricetta.aspetto != nil } == true)
        ok("esempio che non c'e' piu': si torna a scegliere", r.per("Perché il mare è salato?", scena: s, scelto: "mio-x")?.ricetta.id == "succede")
        // tenuto dalla persona: si salva, si rilegge, vale prima di quelli dell'app, non si scrive su un file rovinato
        let m = E.nuovo(s, tempi: nil, titolo: "Perché le balene cantano", fonti: [], foto: nil, video: UUID()), u = FileManager.default.temporaryDirectory.appendingPathComponent("esempi-\(UUID()).json")
        try? JSONEncoder().encode([m]).write(to: u); defer { try? FileManager.default.removeItem(at: u) }
        ok("tuo esempio: si rilegge uguale", RaccoltaEsempi.mieiDa(u) == [m] && m.esempio.nomi == ["balene", "cantano"], "\(m.esempio.nomi)")
        try? Data("{rotto".utf8).write(to: u)
        ok("tuo esempio: file rovinato si riconosce", RaccoltaEsempi.mieiDa(u) == nil && RaccoltaEsempi.mieiDa(u.appendingPathExtension("no")) == [])
        let mia = RaccoltaEsempi(ricette: a.ricette, dentro: a.esempi, miei: [m])
        ok("tuo esempio: si puo' chiamare per nome", mia.leggi("fanne uno come quello delle balene: perché i gatti fanno le fusa") == .fallo(esempio: m.esempio.id, tema: "perché i gatti fanno le fusa"))
    }

    // "fanne uno come quello del finestrino"
    for (t, e, q) in [("Fanne uno come quello del finestrino sui vulcani", "finestrino", "vulcani"), ("fanne uno come quello del finestrino, ma su perché il mare è salato", "finestrino", "perché il mare è salato"),
                      ("fai uno short sui buchi neri come quello di Rialto", "rialto", "buchi neri"), ("Fanne uno come \"Il buco nel finestrino\": Come funziona il Wi-Fi?", "finestrino", "Come funziona il Wi-Fi?"),
                      ("fammi un video come quello del ponte di Rialto su come nasce un'isola", "rialto", "come nasce un'isola"), ("ok fanne uno tipo quello dei diamanti che parla di oro", "diamanti", "oro"), ("fanne uno come quello del buco nel finestrino dell'aereo sulle api", "finestrino", "api")] {
        ok("in chat: \(t)", E.leggi(t) == .fallo(esempio: e, tema: q), "\(String(describing: E.leggi(t)))")
    }
    ok("in chat: manca l'argomento", E.leggi("fanne uno come quello del finestrino") == .manca(esempio: "finestrino", titolo: "Il buco nel finestrino"), "\(String(describing: E.leggi("fanne uno come quello del finestrino")))")
    for t in ["fai uno short su come funziona il finestrino", "com'e' fatto il ponte di Rialto?", "fai un video come quello di ieri", "non fare video come quello del finestrino", "mi piace come quello del finestrino"] {
        let x = E.leggi(t)
        ok("in chat non c'entra: \(t)", x == nil || { if case .nonTrovato = x! { return true }; return false }(), "\(String(describing: x))")
    }
}
