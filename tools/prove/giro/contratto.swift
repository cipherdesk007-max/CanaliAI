import Foundation

/// Gli stessi file e gli stessi codici di progetto/contratto/controlla.py.
func provaContratto() {
    for n in ["finestrino", "ghiaccio"] {
        let s = file("esempio-\(n).scena.json"), t = file("esempio-\(n).tempi.json"), e = controllo.controlla(file: s, tempi: t)
        ok("\(n) valido", !e.contains(where: \.blocca), "\(e.filter(\.blocca))")
        // riscritta da Swift resta la stessa scena (campi, tipi e forma)
        let x = try! JSONDecoder().decode(Scena.self, from: s), j = try! x.json()
        ok("\(n) riscritta uguale", try! SchemaJSON.leggi(j) == SchemaJSON.leggi(s))
        ok("\(n) tempi riscritti", try! SchemaJSON.leggi(JSONDecoder().decode(TempiScena.self, from: t).json()) == SchemaJSON.leggi(t))
        // stima contro voce del campione
        let st = TempiScena.stima(x), vera = try! JSONDecoder().decode(TempiScena.self, from: t)
        print("     \(n): stima \(st.durata) s, voce \(vera.durata) s")
        ok("\(n) stima entro 12%", abs(st.durata - vera.durata) / vera.durata < 0.12)
        ok("\(n) stima valida", !controllo.controlla(file: s, tempi: try! st.json()).contains(where: \.blocca))
    }
    let e = controllo.controlla(file: file("esempio-finestrino.scena.json"), tempi: file("esempio-finestrino.tempi.json")).filter { !$0.blocca }.map { $0.codice + ":" + $0.dove }.sorted()
    ok("avvisi finestrino", e == ["fatto_non_letto:S1", "fatto_non_letto:S2", "fatto_non_letto:S3", "ritmo_atto:A2"], "\(e)")
    ok("pubblicare senza citazione letta blocca", controllo.controlla(file: file("esempio-finestrino.scena.json"), pubblica: true).contains { $0.codice == "fatto_non_letto" && $0.blocca })

    let P = try! JSONSerialization.jsonObject(with: file("prove-sbagliate.json")) as! [[String: Any]]
    ok("13 modi di sbagliare", P.count == 13)
    for p in P {
        let base = p["base"] as! String
        let o: [String: Any] = ["scena": try! JSONSerialization.jsonObject(with: file(base + ".scena.json")), "tempi": try! JSONSerialization.jsonObject(with: file(base + ".tempi.json"))]
        func metti(_ x: Any, _ d: ArraySlice<Any>) -> Any {
            guard let k = d.first else { return p["metti"]! }
            if let i = k as? Int { var l = x as! [Any]; l[i] = metti(l[i], d.dropFirst()); return l }
            var m = x as! [String: Any]; m[k as! String] = metti(m[k as! String] ?? 0, d.dropFirst()); return m
        }
        let r = metti(o, (p["dove"] as! [Any])[...]) as! [String: Any]
        func dati(_ k: String) -> Data { try! JSONSerialization.data(withJSONObject: r[k]!) }
        let c = Set(controllo.controlla(file: dati("scena"), tempi: dati("tempi")).filter(\.blocca).map(\.codice)).sorted()
        ok(p["nome"] as! String, c == p["attesi"] as! [String], "\(c)")
    }
    ok("numeri all'italiana", NumeriIt.scrivi(75262.36, 2) == "75.262,36" && NumeriIt.conUnita(30.07, 0, "%") == "30%" && NumeriIt.conUnita(0.5367, 2, "kg") == "0,54 kg" && NumeriIt.leggi("11.000") == 11000 && NumeriIt.leggi("3,5") == 3.5 && NumeriIt.leggi("0.3") == 0.3)
}
