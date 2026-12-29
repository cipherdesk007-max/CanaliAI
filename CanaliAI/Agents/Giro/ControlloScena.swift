import Foundation

/// Il controllo di una scena contro il catalogo: stessi codici di progetto/contratto/controlla.py (prove in tools/prove/giro).
/// Gira tre volte: mentre l'Autore e' ancora in memoria, dopo ogni modifica, e nella pagina.
struct ControlloScena {
    let catalogo: Catalogo
    /// Gli schemi del contratto: senza, la forma resta garantita solo dai tipi di Scena.swift.
    var schemaScena: SchemaJSON.J? = nil, schemaTempi: SchemaJSON.J? = nil

    /// Gli stessi numeri stanno in Resources/Scene/lib/scena-controlla.js. Meglio uno Short corto che uno riempito: da 20 secondi.
    static let paroleGancio = 14, paroleFrase = 20, durate = 20.0...100.0
    /// Uno Short finisce quando la spiegazione e' finita: qui c'e' solo il tetto di sicurezza.
    static let atti = 3...9
    /// Gli stessi numeri stanno in contratto/*.schema.json: oltre, la pagina rifiuta tutto.
    static let soggetti = 8, frasi = 24

    // MARK: parole

    /// NFC, minuscolo, solo a-z 0-9 à-ö ø-ÿ: "buco?" = "buco", ma "e" ed "è" restano diverse.
    static func norma(_ s: String) -> String {
        String(String.UnicodeScalarView(s.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars.filter {
            switch $0.value { case 0x61...0x7A, 0x30...0x39, 0xE0...0xF6, 0xF8...0xFF: true; default: false }
        }))
    }
    /// Agli spazi e subito dopo ogni apostrofo: "dell'aereo" -> "dell'", "aereo".
    static func taglia(_ s: String) -> [String] {
        var out: [String] = [], cur = ""
        func chiudi() { if !norma(cur).isEmpty { out.append(cur) }; cur = "" }
        for u in s.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(u) { chiudi(); continue }
            cur.unicodeScalars.append(u)
            if u == "'" || u == "\u{2019}" { chiudi() }
        }
        chiudi()
        return out
    }

    // MARK: conti fra schede

    static func calcola(_ f: Scena.Fatto, _ F: [String: Scena.Fatto]) -> Double? {
        let da = (f.da ?? []).compactMap { F[$0] }, a = da.map(\.valore), pc = f.unita == "%" ? 100.0 : 1.0
        guard let x = a.first else { return nil }
        let y = a.count > 1 ? a[1] : nil
        switch f.conto {
        case "somma": return a.reduce(0, +)
        case "prodotto": return a.reduce(1, *)
        case "differenza": return y.map { x - $0 }
        case "rapporto": return y.flatMap { $0 == 0 ? nil : x / $0 }
        case "complemento": return (1 - x) * pc
        case "aumento": return y.flatMap { $0 == 0 ? nil : (x / $0 - 1) * pc }
        case "converti": return da[0].unita == "Pa" && f.unita == "kg" ? x / 98066.5 : nil
        default: return nil
        }
    }

    // MARK: controllo

    /// Dal file cosi' com'e': prima la forma, poi il significato.
    func controlla(file: Data, tempi: Data? = nil, pubblica: Bool = false) -> [ErroreScena] {
        do {
            if let s = schemaScena {
                let e = SchemaJSON.errori(try SchemaJSON.leggi(file), s)
                if !e.isEmpty { return e.prefix(20).map { ErroreScena("forma_non_valida", $0.dove, $0.che) } }
            }
            let scena = try JSONDecoder().decode(Scena.self, from: file)
            guard let tempi else { return controlla(scena, pubblica: pubblica) }
            var fuori: [ErroreScena] = []
            if let s = schemaTempi { fuori = SchemaJSON.errori(try SchemaJSON.leggi(tempi), s).prefix(20).map { ErroreScena("forma_non_valida", "tempi/" + $0.dove, $0.che) } }
            if !fuori.isEmpty { return controlla(scena, pubblica: pubblica) + fuori }
            return controlla(scena, tempi: try JSONDecoder().decode(TempiScena.self, from: tempi), pubblica: pubblica)
        } catch { return [ErroreScena("forma_non_valida", "file", "\(error)")] }
    }

    func controlla(_ sc: Scena, tempi te: TempiScena? = nil, pubblica: Bool = false) -> [ErroreScena] {
        // i soggetti creati apposta viaggiano dentro la scena: prima si controllano loro, poi valgono come gli altri
        let guasti = SoggettoCreato.guasti(sc.creati)
        if !guasti.isEmpty { return guasti }
        let posti = sc.guastiPosti
        if !posti.isEmpty { return posti }
        let cat = catalogo.con(sc.creati)
        var E: [ErroreScena] = []
        func e(_ c: String, _ dove: String, _ che: String = "", avvisa: Bool = false) { E.append(ErroreScena(c, dove, che, avvisa: avvisa)) }
        guard sc.catalogo == cat.impronta else { return [ErroreScena("catalogo_diverso", "catalogo", "la scena e' scritta per un altro catalogo")] }

        for (n, s) in sc.soggetti where s.costruttore.hasPrefix("creato_") && sc.creati?[s.costruttore] == nil { e("costruttore_ignoto", n, "il soggetto creato non viaggia con la scena") }
        var F: [String: Scena.Fatto] = [:]
        for f in sc.fatti {
            if F[f.id] != nil { e("doppione", f.id, "due schede con lo stesso nome") }
            if f.origine == "calcolo" {
                if (f.da ?? []).contains(where: { F[$0] == nil }) { e("fatto_ignoto", f.id, "il conto usa una scheda che non c'e'"); continue }
                let v = Self.calcola(f, F)
                if v == nil || abs(v! - f.valore) > abs(v!) * 0.002 { e("conto_sbagliato", f.id, v.map { "il conto da' \($0)" } ?? "conto impossibile") }
            } else if f.verifica != "letta" || (f.citazione ?? "").isEmpty { e("fatto_non_letto", f.id, "citazione da riaprire: \(f.sito ?? "")", avvisa: !pubblica) }
            F[f.id] = f
        }
        func fatto(_ i: String, _ dove: String) -> Scena.Fatto? { if let f = F[i] { return f }; e("fatto_ignoto", dove, "la scheda \(i) non c'e'"); return nil }

        for (k, tutti, v) in [("tinta", cat.tinte, sc.aspetto.tinta), ("luce", cat.luci, sc.aspetto.luce)] {
            if let c = tutti[v] { if c.stato != "pronto" { e("non_pronto", k, v, avvisa: true) } } else { e("aspetto_ignoto", k, v) }
        }

        func spezza(_ p: String) -> (nome: String, resto: String, parte: Catalogo.Parte)? {
            guard let i = p.firstIndex(of: ".") else { return nil }
            let n = String(p[..<i]), r = String(p[p.index(after: i)...])
            guard let s = sc.soggetti[n], let q = cat.parte(s, r) else { return nil }
            return (n, r, q)
        }
        func vale(_ p: Catalogo.Parametro, _ v: Valore, _ sog: String, _ dove: String) {
            var v = v
            if case .fatto(let i) = v { guard let f = fatto(i, dove) else { return }; v = .numero(f.valore) }
            let ok: Bool = switch (p.tipo, v) {
            case ("numero", .numero(let n)): n >= p.min ?? -.infinity && n <= p.max ?? .infinity
            case ("si_no", .siNo): true
            case ("scelta", .testo(let t)): p.valori?.contains(t) == true
            case ("parte", .testo(let t)): (p.fra ?? []).contains { Catalogo.combacia(t, $0) } && sc.soggetti[sog].flatMap { cat.parte($0, t) } != nil
            case ("parte_altro_soggetto", .testo(let t)): t.split(separator: ".").first.map(String.init) != sog && spezza(t) != nil
            default: false
            }
            if !ok { e("argomento_non_valido", dove, "valore non ammesso; \(Self.ammessi(p, sc.soggetti[sog].map(cat.parti) ?? []))") }
        }
        func tutti(_ P: [String: Catalogo.Parametro], _ V: [String: Valore], _ sog: String, _ dove: String) {
            for k in V.keys.sorted() { if let p = P[k] { vale(p, V[k]!, sog, "\(dove).\(k)") } else { e("argomento_non_valido", "\(dove).\(k)", "\(k) qui non esiste" + (P.isEmpty ? "" : "; ammessi: " + P.keys.sorted().joined(separator: ", "))) } }
            for k in P.keys.sorted() where V[k] == nil && P[k]!.obbligatorio { e("argomento_non_valido", "\(dove).\(k)", "manca \(k)=...; \(Self.ammessi(P[k]!, sc.soggetti[sog].map(cat.parti) ?? []))") }
        }
        for n in sc.soggetti.keys.sorted() {
            let s = sc.soggetti[n]!
            guard let c = cat.costruttori[s.costruttore] else { e("costruttore_ignoto", n, cat.nonSo(s.costruttore)); continue }
            if !c.pronto { e("non_pronto", n, s.costruttore, avvisa: true) }
            tutti(c.parametri, s.parametri, n, "soggetti.\(n)")
        }
        if E.contains(where: { $0.codice == "costruttore_ignoto" }) { return E }

        func evento(_ p: String, _ ev: String, _ A: [String: Valore], _ dove: String) -> (nome: String, resto: String)? {
            guard let z = spezza(p) else {
                let s = sc.soggetti[String(p.prefix { $0 != "." })]
                e("parte_ignota", dove, "\(p) non esiste; parti: " + (s.map(cat.parti) ?? sc.soggetti.keys.sorted()).joined(separator: ", ")); return nil
            }
            if cat.eventi[ev] == nil { e("evento_ignoto", dove, "\(ev) non esiste; per \(z.resto): " + z.parte.eventi.keys.sorted().joined(separator: ", ")) }
            else if let P = z.parte.eventi[ev] { tutti(P, A, z.nome, dove) }
            else { e("evento_non_ammesso", dove, "\(ev) non si puo' su \(z.resto); ammessi: " + z.parte.eventi.keys.sorted().joined(separator: ", ")) }
            return (z.nome, z.resto)
        }
        func ancora(_ p: String) -> Bool {
            guard let z = spezza(p), let c = sc.soggetti[z.nome].flatMap({ cat.costruttori[$0.costruttore] }) else { return false }
            return c.ancore.contains { Catalogo.combacia(z.resto, $0) }
        }
        var ids: Set<String> = [], prec: String?, frasi = 0
        for a in sc.atti {
            for n in a.stato.keys.sorted() {
                if let c = sc.soggetti[n].flatMap({ cat.costruttori[$0.costruttore] }) { tutti(c.stati.mapValues { var p = $0; p.facoltativo = true; return p }, a.stato[n]!, n, a.id + ".stato") }
                else { e("parte_ignota", a.id, n) }
            }
            var primo = true
            let ni = a.immagini.count
            if !(1...5).contains(ni) { e("troppe_o_poche_immagini", a.id, "\(ni) immagini, ne servono da 1 a 5") } else if !(2...4).contains(ni) { e("ritmo_atto", a.id, "\(ni) immagini", avvisa: true) }
            for f in a.frasi {
                frasi += 1
                let w = Self.taglia(f.testo).map(Self.norma)
                for i in f.fatti { _ = fatto(i, f.id) }
                let max = frasi == 1 ? Self.paroleGancio : Self.paroleFrase
                if f.testo.split(whereSeparator: \.isWhitespace).count > max { e("frase_lunga", f.id, "massimo \(max) parole") }
                if !f.sottotitoli.isEmpty, Self.norma(f.sottotitoli.joined()) != Self.norma(f.testo) { e("sottotitoli_diversi", f.id) }
                if f.testo.contains(where: \.isNumber), f.fatti.isEmpty { e("numero_a_mano", f.id, "una frase con cifre deve citare la sua scheda") }
                for m in f.immagini {
                    let d = m.id
                    if !ids.insert(d).inserted { e("doppione", d) }
                    if w.filter({ $0 == Self.norma(m.parola) }).count < m.volta { e("parola_non_trovata", d, "\"\(m.parola)\" non e' nella frase; parole: " + Self.taglia(f.testo).joined(separator: " ")) }
                    if let t = m.taglioParola, m.taglio != "parola" || !w.contains(Self.norma(t)) { e("parola_non_trovata", d, t) }
                    let z = evento(m.parte, m.evento, m.argomenti, d)
                    for x in m.insieme { _ = evento(x.parte, x.evento, x.argomenti, d + ".insieme") }
                    if primo, m.taglio == "no", m.evento != "zoom_scala" { e("primo_senza_taglio", d) }
                    primo = false
                    if prec == m.parte + "|" + m.evento { e("evento_ripetuto", d, "\(m.evento) su \(m.parte) due volte di fila", avvisa: true) }
                    prec = m.parte + "|" + m.evento
                    for p in m.nascondi { if spezza(p) == nil { e("parte_ignota", d, p) } else if p == m.parte { e("soggetto_nascosto", d, p) } }
                    guard let z, let s = sc.soggetti[z.nome], let c = cat.costruttori[s.costruttore] else { continue }
                    if !c.piani.contains(m.vista.piano) { e("piano_non_ammesso", d, "\(m.vista.piano); ammessi: " + c.piani.joined(separator: ", ")) }
                    if !cat.ambienti(s).contains(m.vista.ambiente) { e("ambiente_non_ammesso", d, m.vista.ambiente) }
                    for x in m.etichette {
                        if !ancora(x.ancora) { e("ancora_ignota", d, x.ancora) }
                        if let i = x.fatto { _ = fatto(i, d) } else if x.testo?.contains(where: \.isNumber) == true { e("numero_a_mano", d, x.testo ?? "") }
                    }
                    if let q = m.misura {
                        let i = q.quale.firstIndex(of: ".") ?? q.quale.startIndex, n = String(q.quale[..<i]), r = String(q.quale[i...].dropFirst())
                        let k = sc.soggetti[n].flatMap { cat.costruttori[$0.costruttore] }
                        if k?.misure[r] == nil || k?.scalaVera != true { e("misura_non_ammessa", d, q.quale) }
                        if let i = q.fatto { _ = fatto(i, d) }
                    }
                }
            }
        }
        if sc.frasi.map(\.id) != (0..<frasi).map({ "F\($0 + 1)" }) || sc.atti.map(\.id) != sc.atti.indices.map({ "A\($0 + 1)" }) { e("ordine_sbagliato", "atti") }
        if sc.soggetti.count > Self.soggetti { e("troppi_soggetti", "soggetti", "nella scena ci sono \(sc.soggetti.count) soggetti: al massimo \(Self.soggetti)") }
        if frasi > Self.frasi { e("troppe_frasi", "atti", "il video ha \(frasi) frasi: al massimo \(Self.frasi)") }
        if let te { E += controlla(te, sc) }
        return E
    }
    /// La forma che pretende la pagina: chi la rompe si scopre qui, e non alla fine sul telefono. I soggetti creati (megabyte di immagini) li ha gia' guardati SoggettoCreato.guasti, i fondali Scena.guastiPosti.
    func forma(_ sc: Scena, tempi te: TempiScena? = nil) -> ErroreScena? {
        var x = sc.senzaFondali
        x.creati = nil
        if let s = schemaScena, let j = try? SchemaJSON.leggi(x.json()), let e = SchemaJSON.errori(j, s).first { return ErroreScena("forma_non_valida", e.dove, "il file ha una forma sbagliata: \(e.dove), \(e.che)") }
        if let te, let s = schemaTempi, let j = try? SchemaJSON.leggi(te.json()), let e = SchemaJSON.errori(j, s).first { return ErroreScena("forma_non_valida", "tempi/" + e.dove, "i tempi hanno una forma sbagliata: \(e.dove), \(e.che)") }
        return nil
    }

    private func controlla(_ te: TempiScena, _ sc: Scena) -> [ErroreScena] {
        var E: [ErroreScena] = []
        let nfr = sc.frasi
        if te.scena != sc.id { E.append(ErroreScena("tempi_non_combaciano", "scena")) }
        else if te.frasi.map(\.id) != nfr.map(\.id) || zip(te.frasi, nfr).contains(where: { t, f in t.parole.map(\.testo) != Self.taglia(f.testo) }) { E.append(ErroreScena("tempi_non_combaciano", "parole")) }
        else {
            var u = 0.0
            for f in te.frasi { for p in f.parole { if p.da < u - 1e-6 || p.a <= p.da { E.append(ErroreScena("tempi_disordinati", f.id, p.testo)) }; u = p.da } }
            if u > te.durata { E.append(ErroreScena("tempi_disordinati", "durata")) }
        }
        if !Self.durate.contains(te.durata) { E.append(ErroreScena("durata", String(format: "%.1f", te.durata), "il video durerebbe \(Int(te.durata.rounded())) secondi: ne servono da 20 a 100")) }
        return E
    }

    /// "da 0 a 1", "finestrino_aereo, vetro_blindato"...: si mette nella richiesta al modello.
    static func ammessi(_ p: Catalogo.Parametro, _ parti: [String]) -> String {
        switch p.tipo {
        case "numero": "numero da \(NumeriIt.corto(p.min ?? 0)) a \(NumeriIt.corto(p.max ?? 1))"
        case "si_no": "si oppure no"
        case "scelta": "uno fra " + (p.valori ?? []).joined(separator: ", ")
        case "parte": "uno fra " + parti.filter { n in (p.fra ?? []).contains { Catalogo.combacia(n, $0) } }.joined(separator: ", ")
        default: "una parte di un altro soggetto (nome.parte)"
        }
    }
}

/// Numeri all'italiana, come `numero()` della pagina: 1.234,5; spazio prima dell'unita', niente spazio prima di %.
enum NumeriIt {
    static func scrivi(_ v: Double, _ decimali: Int) -> String {
        var s = String(format: "%.\(max(0, min(6, decimali)))f", abs(v))
        var coda = ""
        if let p = s.firstIndex(of: ".") { coda = String(s[s.index(after: p)...]); s = String(s[..<p]) }
        var out = ""
        for (i, c) in s.enumerated() { if i > 0, (s.count - i) % 3 == 0 { out += "." }; out.append(c) }
        let zero = !(out + coda).contains { $0 != "0" && $0 != "." }
        return (v < 0 && !zero ? "-" : "") + out + (coda.isEmpty ? "" : "," + coda)
    }
    static func corto(_ v: Double) -> String { v == v.rounded() ? scrivi(v, 0) : String(format: "%g", v).replacingOccurrences(of: ".", with: ",") }
    static func conUnita(_ v: Double, _ decimali: Int, _ unita: String) -> String { scrivi(v, decimali) + (unita.isEmpty ? "" : unita == "%" ? "%" : " " + unita) }
    /// "1.234,5" "0.3" "12 000" -> numero. nil = non e' un numero scritto bene.
    static func leggi(_ s: String) -> Double? {
        var t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "\u{a0}", with: " ")
        if t.range(of: #"^-?\d{1,3}(?:[. ]\d{3})+(?:,\d+)?$"#, options: .regularExpression) != nil { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "") }
        t = t.replacingOccurrences(of: ",", with: ".")
        return t.range(of: #"^-?\d+(?:\.\d+)?$"#, options: .regularExpression) != nil ? Double(t) : nil
    }
    static func decimali(_ s: String) -> Int {
        guard let v = leggi(s), v != v.rounded() else { return 0 }
        return min(6, s.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == "," || $0 == "." }).last?.count ?? 0)
    }
}
