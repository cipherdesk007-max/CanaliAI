import Foundation

/// Dalle righe del modello alla scena: puro, senza modello, senza rete, senza coordinate. Quello che il modello non deve scrivere
/// (id, tagli, lato, mossa, luce, tinta, struttura, ritmo, etichette) lo mette qui, dal contenuto e dal catalogo.
struct Compilatore {
    let catalogo: Catalogo
    var controllo: ControlloScena
    /// Il testo e' della persona: niente punti aggiunti, niente segnaposti, le cifre valgono perche' le ha scritte lei.
    var comeScritto = false
    init(_ c: Catalogo, controllo: ControlloScena? = nil, comeScritto: Bool = false) { catalogo = c; self.controllo = controllo ?? ControlloScena(catalogo: c); self.comeScritto = comeScritto }

    struct Domanda { var id: String, seme: Int, domanda: String, risposta: String }
    struct Esito {
        var scena: Scena?
        /// Con la riga da correggere; nil = riguarda tutto il copione.
        var errori: [(riga: Int?, errore: ErroreScena)] = []
        var note: [String] = []
        /// Per ogni frase le schede su cui poggia, anche quelle a parole (che in scena.json non vanno).
        var citate: [String: [String]] = [:]
        var bloccanti: [(riga: Int?, errore: ErroreScena)] { errori.filter(\.errore.blocca) }
    }

    func compila(_ righe: [RigaCopione], soggetti dati: [String: Scena.Soggetto] = [:], _ q: Domanda, schede: [SchedaFatto], verifica: (String, [String]) -> Prova = { .init(problema: nil, schede: $1) }) -> Esito {
        var out = Esito()
        var atti: [Scena.Atto] = [], soggetti = dati, dove: [String: Int] = [:], rigaSoggetto: [String: Int] = [:], principale = ""
        var nf = 0, ni = 0
        func no(_ i: Int?, _ c: String, _ d: String, _ m: String) { out.errori.append((i, ErroreScena(c, d, m))) }

        // i soggetti si definiscono una volta: un atto puo' usare quelli degli altri
        for (i, r) in righe.enumerated() {
            guard case .atto(let a) = r.tipo else { continue }
            for s in a.soggetti where soggetti[s.nome] == nil {
                guard let k = s.costruttore ?? (catalogo.costruttori[s.nome] != nil ? s.nome : nil) else { continue }
                rigaSoggetto[s.nome] = i
                soggetti[s.nome] = .init(costruttore: k, parametri: valori(s.parametri, catalogo.costruttori[k]?.parametri ?? [:], schede))
            }
        }
        var rottaAtto = false
        // meno di tre atti scritti: le frasi si dividono da sole, due per atto
        let perAtto = righe.filter { if case .atto = $0.tipo { true } else { false } }.count < 3 ? 2 : 3
        for (i, r) in righe.enumerated() {
            switch r.tipo {
            case .rotta(let m):
                no(i, "riga_ignota", "riga \(i + 1)", m)
                if r.testo.hasPrefix("A") { rottaAtto = true }
            case .atto(let a):
                rottaAtto = false
                let id = "A\(atti.count + 1)"
                for s in a.soggetti where soggetti[s.nome] == nil { no(i, "costruttore_ignoto", id, "\(s.nome): " + catalogo.nonSo(s.nome) + " Scrivi nome = costruttore, con uno di: " + catalogo.pronti.joined(separator: ", ")) }
                for s in a.soggetti { if let c = s.costruttore, let gia = soggetti[s.nome], gia.costruttore != c { no(i, "doppione", id, "\(s.nome) e' gia' un \(gia.costruttore): usa un altro nome") } }
                principale = a.soggetti.first?.nome ?? principale
                for s in a.soggetti { if let k = soggetti[s.nome]?.costruttore, let c = catalogo.costruttori[k], !c.pronto { no(i, "costruttore_ignoto", id, catalogo.nonSo(k)) } }
                atti.append(.init(id: id, causa: a.causa, continua: !atti.isEmpty && !a.daCapo))
                dove[id] = i
            case .frase(let testo, let citati):
                guard !atti.isEmpty else { if !rottaAtto { no(i, "riga_ignota", "riga \(i + 1)", "la frase viene prima del suo atto: comincia con A1 causa: ... | scena: ...") }; continue }
                if atti[atti.count - 1].frasi.count == perAtto {
                    // quella in piu' apre un atto suo, con la stessa causa: si perde solo l'etichetta, non il testo
                    let u = atti[atti.count - 1]
                    atti.append(.init(id: "A\(atti.count + 1)", causa: u.causa, continua: true)); dove[atti.last!.id] = dove[u.id]
                    out.note.append("\(u.id) aveva piu' di \(perAtto) frasi: l'ho diviso")
                }
                nf += 1
                let id = "F\(nf)", f = frase(testo, citati, id, schede)
                var g = f.frase
                if let m = f.problema { no(i, "numero_a_mano", id, m) } else {
                    let p = verifica(g.testo, g.fatti)
                    if let m = p.problema { no(i, "fatto_non_letto", id, m) }
                    out.citate[id] = p.schede
                    g.fatti += p.schede.filter { !g.fatti.contains($0) }
                }
                g.fatti = Array(g.fatti.filter { x in schede.contains { $0.id == x && $0.valore != nil } }.prefix(4))
                atti[atti.count - 1].frasi.append(g)
                dove[id] = i
            case .immagine(let m):
                guard let a = atti.indices.last, let f = atti[a].frasi.indices.last else { if !rottaAtto { no(i, "riga_ignota", "riga \(i + 1)", "l'immagine viene prima della sua frase") }; continue }
                if atti[a].frasi[f].immagini.count == 4 || atti[a].immagini.count == 5 { out.note.append("troppe immagini in \(atti[a].frasi[f].id): tolta \"\(r.testo.prefix(50))\""); continue }
                ni += 1
                let x = immagine(m, id: "I\(ni)", frase: atti[a].frasi[f], prima: atti[a].frasi[f].immagini.last, principale: principale, soggetti: soggetti, schede: schede, note: &out.note)
                atti[a].frasi[f].immagini.append(x)
                dove[x.id] = i
            }
        }
        guard !atti.isEmpty else { no(nil, "forma_non_valida", "atti", "nessun atto"); return out }
        Self.varia(&atti, piani: { m in soggetti[String(m.parte.prefix { $0 != "." })].flatMap { catalogo.costruttori[$0.costruttore]?.piani } ?? [] }, camera: { catalogo.eventi[$0]?.tipo == "camera" }, sa: { m, e in
            let n = String(m.parte.prefix { $0 != "." })
            return soggetti[n].flatMap { catalogo.parte($0, String(m.parte.dropFirst(n.count + 1)))?.eventi[e] } != nil
        })
        for a in atti.indices { for f in atti[a].frasi.indices { etichetta(&atti[a].frasi[f], soggetti, schede); atti[a].frasi[f].sottotitoli = RigheSchermo.fai(atti[a].frasi[f]) } }

        // solo i soggetti usati davvero
        let usati = Set(atti.flatMap(\.immagini).compactMap { $0.parte.split(separator: ".").first.map(String.init) })
        for n in soggetti.keys where !usati.contains(n) && soggetti.count > 1 { soggetti[n] = nil }
        var s = Scena(id: q.id, catalogo: catalogo.impronta, seme: q.seme, domanda: Self.lunga(String(q.domanda.prefix(90)), "Video su: "), risposta: Self.lunga(String(q.risposta.prefix(120)), "Risposta: "), struttura: "", aspetto: .init(tinta: "", luce: "", ritmo: "normale"),
                      fatti: usate(schede, atti).compactMap(\.perLaScena), soggetti: soggetti, atti: atti)
        s.creati = catalogo.creati(usati: soggetti)
        s.struttura = Self.struttura(s)
        s.aspetto = aspetto(s)
        out.scena = s
        if !ControlloScena.atti.contains(atti.count) { no(nil, "forma_non_valida", "atti", "\(atti.count) atti: ne servono da 3 a 9") }
        for e in controllo.controlla(s) {
            if e.codice == "troppe_o_poche_immagini", let a = s.atti.first(where: { $0.id == e.dove }), a.immagini.isEmpty, let f = a.frasi.last {
                out.errori.append((dove[f.id], ErroreScena("manca_immagine", f.id, "sotto questa frase manca l'immagine: scrivi solo la riga \(RigaCopione.formaImmagine)"))); continue
            }
            let k = String(e.dove.split(separator: ".").first ?? ""), r = dove[k] ?? (e.dove.hasPrefix("soggetti.") ? e.dove.split(separator: ".").dropFirst().first.flatMap { rigaSoggetto[String($0)] } : rigaSoggetto[k])
            if e.codice == "numero_a_mano", let r, out.errori.contains(where: { $0.riga == r && $0.errore.codice == e.codice }) { continue }
            out.errori.append((r, e))
        }
        return out
    }

    /// Le schede citate, piu' quelle da cui vengono i conti, nell'ordine di prima.
    private func usate(_ schede: [SchedaFatto], _ atti: [Scena.Atto]) -> [SchedaFatto] {
        var ids = Set(atti.flatMap(\.frasi).flatMap(\.fatti))
        for m in atti.flatMap(\.immagini) { for v in m.argomenti.values { if case .fatto(let f) = v { ids.insert(f) } }; ids.formUnion(m.etichette.compactMap(\.fatto)) }
        for s in schede.reversed() where ids.contains(s.id) { ids.formUnion(s.da ?? []) }
        return schede.filter { ids.contains($0.id) }
    }

    // MARK: frasi

    /// {S3} -> valore e unita'. Una cifra senza scheda: si aggancia da sola se una scheda ha proprio quel valore, altrimenti la riga e' da rifare.
    func frase(_ t: String, _ citati: [String], _ id: String, _ schede: [SchedaFatto]) -> (frase: Scena.Frase, problema: String?) {
        if comeScritto {
            // solo gli accenti scritti con l'apostrofo, se no la voce li legge male
            let testo = Grounding.accents(t.split(whereSeparator: \.isWhitespace).joined(separator: " ").replacingOccurrences(of: "\u{2019}", with: "'"))
            return (.init(id: id, testo: testo, detto: String(Unita.detto(testo).prefix(240)), fatti: schede.filter { $0.citazione == t }.map(\.id)), testo.count > 160 ? "e' lunga \(testo.count) lettere, sullo schermo ce ne stanno 160: dividila in due" : nil)
        }
        var ids = citati.filter { c in schede.contains { $0.id == c } }, problema: String?
        let ignoti = citati.filter { c in !schede.contains { $0.id == c } }
        if !ignoti.isEmpty { problema = "\(ignoti.joined(separator: ", ")) non esiste; schede: " + schede.map(\.id).joined(separator: ", ") }
        // l'unita' riscritta dopo il segnaposto ("{S3} metri") non si ripete
        var testo = t
        for s in schede where s.valore != nil && !s.unita.isEmpty {
            testo = testo.replacingOccurrences(of: #"\{\#(s.id)\}\s*(?=\p{L})"#, with: "{\(s.id)} ", options: .regularExpression)
            for u in [s.unita] + ScriptParser.spoken(Unita.detto("1 " + s.unita)).dropFirst().prefix(1) { testo = testo.replacingOccurrences(of: "{\(s.id)} \(u)", with: "{\(s.id)}", options: .caseInsensitive) }
        }
        for s in schede where testo.contains("{\(s.id)}") {
            if s.valore == nil { testo = testo.replacingOccurrences(of: "{\(s.id)}", with: ""); continue }
            if !ids.contains(s.id) { ids.append(s.id) }
        }
        testo = Grounding.accents(Spiegazione.testoSolo(testo, schede))
        testo = testo.replacingOccurrences(of: "\u{2019}", with: "'")
        if let l = testo.last, !".!?…".contains(l) { testo += "." }
        if testo.contains("{") { problema = problema ?? "segnaposto sconosciuto: usa {S1} con una scheda che ha un numero" }
        for n in Grounding.numbers(testo) {
            guard case .value(let v) = n.what, v > 3 || testo.contains(where: \.isNumber) else { continue }
            func pari(_ s: SchedaFatto) -> Bool { guard let y = s.valore else { return false }; return abs(v - abs(y)) <= max(abs(y) * 0.001, pow(10, -Double(s.decimali)) * 0.51) || (n.about && abs(v - abs(y)) <= abs(y) * 0.08) }
            if v <= 3, !testo.contains(where: { $0.wholeNumberValue == Int(v) }) { continue }
            if schede.contains(where: { ids.contains($0.id) && pari($0) }) { continue }
            if let s = schede.first(where: { pari($0) && Grounding.tie(testo, $0.fatto) >= Grounding.minTie }) { ids.append(s.id); continue }
            problema = problema ?? "il numero \(NumeriIt.corto(v)) non viene da una scheda: scrivi {S..} al posto del numero, oppure toglilo"
        }
        return (.init(id: id, testo: String(testo.prefix(160)), detto: String(Unita.detto(testo).prefix(240)), fatti: ids), problema)
    }

    // MARK: immagini

    /// Gli argomenti scritti dal modello, col tipo che vuole il catalogo. Quelli sconosciuti restano: li segnala il controllo.
    func valori(_ a: [String: String], _ P: [String: Catalogo.Parametro], _ schede: [SchedaFatto]) -> [String: Valore] {
        var out: [String: Valore] = [:]
        for (k, grezzo) in a {
            let v = grezzo.trimmingCharacters(in: CharacterSet(charactersIn: "{}\"'. ")), i = v.uppercased()
            if schede.contains(where: { $0.id == i }) { out[k] = .fatto(i); continue }
            switch P[k]?.tipo {
            case "numero": out[k] = NumeriIt.leggi(v).map { .numero($0) } ?? .testo(v)
            case "si_no": out[k] = ["si", "sì", "true", "vero"].contains(v.lowercased()) ? .siNo(true) : ["no", "false", "falso"].contains(v.lowercased()) ? .siNo(false) : .testo(v)
            default: out[k] = .testo(v.split(separator: ".").map { RigaCopione.nome(String($0)) }.joined(separator: "."))
            }
        }
        return out
    }

    func immagine(_ m: RigaCopione.Immagine, id: String, frase f: Scena.Frase, prima: Scena.Immagine?, principale: String, soggetti: [String: Scena.Soggetto], schede: [SchedaFatto], note: inout [String]) -> Scena.Immagine {
        var parte = m.parte
        let testa = parte.split(separator: ".").first.map(String.init) ?? ""
        if soggetti[testa] == nil { parte = principale + (parte.isEmpty ? "" : "." + parte) } else if !parte.contains("."), let s = soggetti[testa], catalogo.parte(s, "insieme") != nil { parte += ".insieme" }
        let nome = String(parte.prefix { $0 != "." }), resto = String(parte.dropFirst(nome.count + 1)), s = soggetti[nome]
        let scheda = s.flatMap { catalogo.parte($0, resto) }
        var arg = valori(m.argomenti, scheda?.eventi[m.evento] ?? [:], schede)
        // "su=finestrino.lastra.mezzo": il nome del soggetto davanti e' di troppo
        for (k, v) in arg { if case .testo(let t) = v, scheda?.eventi[m.evento]?[k]?.tipo == "parte", t.hasPrefix(nome + ".") { arg[k] = .testo(String(t.dropFirst(nome.count + 1))) } }

        // la parola: se non c'e' uguale ma una sola parola della frase e' la stessa coniugata, si prende quella
        var parola = m.parola
        let w = ControlloScena.taglia(f.testo), tutte = w.map(ControlloScena.norma)
        if !tutte.contains(ControlloScena.norma(parola)) {
            let pezzi = ControlloScena.taglia(parola).map(ControlloScena.norma).filter { $0.count > 2 && tutte.contains($0) }
            let simili = w.filter { ScriptParser.sameWord(ScriptParser.fold(ControlloScena.norma($0)), ScriptParser.fold(ControlloScena.norma(parola))) }
            if let p = pezzi.last, let i = tutte.firstIndex(of: p) { parola = w[i] } else if simili.count == 1 { parola = simili[0] }
            if parola != m.parola { note.append("\(id): \"\(m.parola)\" -> \"\(parola)\", com'e' scritta nella frase") }
        }
        parola = parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»"))

        let c = s.flatMap { catalogo.costruttori[$0.costruttore] }, piani = c?.piani ?? [], ambienti = s.map(catalogo.ambienti) ?? []
        let lati = ["davanti", "tre_quarti", "fianco", "dietro", "alto", "basso"], mosse = ["ferma", "entra", "esce", "gira", "scorre"]
        var piano = m.vista.first { catalogo.piani[$0] != nil } ?? ""
        if !piani.contains(piano) {
            let messo = piani.first { $0 == Self.pianoPer(m.evento) } ?? piani.first { $0 == "medio" && catalogo.spiega(evento: m.evento) } ?? piani.first ?? "medio"
            note.append("\(id): piano \(piano.isEmpty ? "mancante" : piano) -> \(messo)"); piano = messo
        }
        let camera = catalogo.eventi[m.evento]?.tipo == "camera"
        let vista = Scena.Vista(piano: piano, ambiente: m.vista.first { ambienti.contains($0) } ?? ambienti.first ?? "vuoto",
                                lato: m.vista.first { lati.contains($0) } ?? (piano == "sezione" || piano == "esploso" ? "fianco" : "tre_quarti"),
                                mossa: m.vista.first { mosse.contains($0) } ?? Self.mossa(m.evento, camera: camera))
        let taglio = prima == nil ? "frase" : prima!.parte == parte && prima!.vista.piano == piano ? "no" : "parola"
        return .init(id: id, parola: parola.isEmpty ? m.parola : parola, parte: parte, evento: m.evento, argomenti: arg, prima: m.prima, dopo: m.dopo, taglio: taglio, vista: vista)
    }
    /// La stessa parte con lo stesso evento, vista allo stesso modo, sembra un fermo immagine: dalla seconda volta cambiano lato e distanza, mai il fatto mostrato.
    /// Il lato cambia solo quando l'evento e' della camera: girare attorno a una cosa che succede potrebbe nasconderla.
    static func varia(_ atti: inout [Scena.Atto], piani: (Scena.Immagine) -> [String], camera: (String) -> Bool, sa: (Scena.Immagine, String) -> Bool = { _, _ in true }) {
        var viste: [String: [Scena.Vista]] = [:], colori: [String: Valore] = [:], prima: Scena.Immagine?
        for a in atti.indices { if !atti[a].continua { colori = [:]; prima = nil }; for f in atti[a].frasi.indices { for i in atti[a].frasi[f].immagini.indices {
            var m = atti[a].frasi[f].immagini[i]
            // gia' accesa, o gia' di quel colore: rifarlo non cambia niente sullo schermo, allora si muove la camera
            let accesa = m.evento == "accende" && m.taglio == "no" && prima?.evento == "accende" && prima?.parte == m.parte
            let colorata = m.evento == "trasforma" && m.argomenti["colore"] != nil && colori[m.parte] == m.argomenti["colore"]
            if m.evento == "trasforma" { colori[m.parte] = m.argomenti["colore"] }
            prima = m
            if accesa || colorata, let e = ["sorvola", "avvicina"].first(where: { sa(m, $0) }) {
                m.evento = e; m.argomenti = [:]; m.vista.mossa = mossa(e, camera: true); atti[a].frasi[f].immagini[i] = m
            }
            let k = m.parte + " " + (camera(m.evento) ? "camera" : m.evento), gia = viste[k] ?? []
            func uguale(_ v: Scena.Vista) -> Bool { gia.contains { $0.piano == v.piano && $0.lato == v.lato } }
            if m.taglio != "no", uguale(m.vista) {
                let distanze = ["intero", "medio", "macro"].filter { piani(m).contains($0) }
                var prove: [Scena.Vista] = []
                for l in camera(m.evento) ? ["alto", "davanti", "basso", "tre_quarti"] : [m.vista.lato] {
                    for p in distanze.isEmpty ? [m.vista.piano] : distanze { var v = m.vista; v.lato = l; v.piano = p; prove.append(v) }
                }
                // la piu' lontana da quelle gia' viste, e soprattutto dall'ultima
                func nuova(_ v: Scena.Vista) -> Int { (gia.last?.piano == v.piano ? 0 : 2) + (gia.last?.lato == v.lato ? 0 : 1) + (gia.contains { $0.lato == v.lato } ? 0 : 1) }
                let libere = prove.filter { !uguale($0) }
                if let v = libere.indices.max(by: { (nuova(libere[$0]), -$0) < (nuova(libere[$1]), -$1) }).map({ libere[$0] }) { m.vista = v; atti[a].frasi[f].immagini[i] = m }
            }
            viste[k, default: []].append(m.vista)
        } } }
    }
    /// Contratto, sezione 7: il piano viene dall'evento.
    static func pianoPer(_ e: String) -> String {
        switch e { case "attraversa", "graffia": "macro"; case "apre", "chiude": "esploso"; case "riempie", "svuota", "spinge", "carica", "scarica", "cede": "sezione"; case "sorvola": "panorama"; default: "medio" }
    }
    private static func mossa(_ e: String, camera: Bool) -> String {
        switch e { case "allontana", "conta": "esce"; case "sorvola", "scorre": "scorre"; case "apre", "chiude": "gira"; case "riempie", "svuota", "immerge": "ferma"; default: "entra" }
    }

    /// Il numero detto nella frase si scrive sull'immagine che parte proprio su quel numero o sulla sua unita', se la parte ha un punto per l'etichetta.
    private func etichetta(_ f: inout Scena.Frase, _ soggetti: [String: Scena.Soggetto], _ schede: [SchedaFatto]) {
        for s in schede where s.valore != nil && f.fatti.contains(s.id) {
            let parole = Set(ControlloScena.taglia(s.scritto).map(ControlloScena.norma))
            guard let i = f.immagini.firstIndex(where: { parole.contains(ControlloScena.norma($0.parola)) && $0.etichette.isEmpty }) else { continue }
            let p = f.immagini[i].parte, n = String(p.prefix { $0 != "." }), r = String(p.dropFirst(n.count + 1))
            guard let c = soggetti[n].flatMap({ catalogo.costruttori[$0.costruttore] }), c.ancore.contains(where: { Catalogo.combacia(r, $0) }) else { continue }
            f.immagini[i].etichette.append(.init(ancora: p, testo: nil, fatto: s.id))
        }
    }

    // MARK: aspetto (contratto, sezione 7: dal contenuto, non dal caso)

    static func struttura(_ s: Scena) -> String {
        let ev = s.immagini.map(\.evento), t = " " + ScriptParser.fold(s.frasi.map(\.testo).joined(separator: " ")) + " "
        if ev.contains("zoom_scala") { return "salto_di_scala" }
        if ev.filter({ $0 == "confronta" }).count >= 1 && s.atti.count <= 4 { return "confronto" }
        if t.range(of: #" (?:tutti (?:pensano|credono)|sembra|si crede|in realta|non e (?:un|una|colpa|per)) "#, options: .regularExpression) != nil { return "credenza_ribaltata" }
        if ev.contains("apre") || ev.contains("seziona") { return "smontaggio" }
        if ev.filter({ $0 == "sorvola" || $0 == "scorre" }).count >= 2 { return "viaggio" }
        return "catena_di_cause"
    }
    func aspetto(_ s: Scena) -> Scena.Aspetto {
        let t = ScriptParser.content(([s.domanda, s.risposta] + s.atti.map(\.causa) + s.frasi.map(\.testo) + s.immagini.map(\.dopo)).joined(separator: " "))
        func meglio(_ d: [String: Catalogo.Colore], fra: Set<String>? = nil) -> String {
            let pronti = d.filter { $0.value.stato == "pronto" && fra?.contains($0.key) ?? true }
            func punti(_ c: Catalogo.Colore) -> Int { (c.evoca ?? []).reduce(0) { n, e in n + t.filter { ScriptParser.sameWord(ScriptParser.fold(e), $0) }.count } }
            return pronti.sorted { let a = punti($0.value), b = punti($1.value); return a != b ? a > b : $0.key < $1.key }.first?.key ?? ""
        }
        // le luci che quell'ambiente ammette; i luoghi veri hanno la loro
        var usate: Set<String> = []
        for m in s.immagini { if let x = s.soggetti[String(m.parte.prefix { $0 != "." })], m.vista.ambiente == "vuoto" { usate.formUnion(catalogo.costruttori[x.costruttore]?.ambienti["vuoto"] ?? []) } }
        let luce = meglio(catalogo.luci, fra: usate)
        let d = TempiScena.stima(s).durata
        // il colore che ricopre una foto e' quello di cui si parla: "si deposita un pigmento rosso" tingeva di verde un fenicottero
        var tinta = meglio(catalogo.tinte)
        if s.immagini.contains(where: { ["ricopre", "scalda"].contains($0.evento) }), s.soggetti.values.contains(where: { catalogo.creati?[$0.costruttore]?.ritagliata == true }) {
            let nomi = [("ross", "rosso"), ("rosa", "rosso"), ("aranc", "arancio"), ("giall", "giallo"), ("dorat", "giallo"), ("verd", "verde"), ("blu", "ciano"), ("azzurr", "ciano"), ("viol", "viola")]
            var conta: [String: Int] = [:]
            for w in t { if let c = nomi.first(where: { w.hasPrefix($0.0) })?.1, catalogo.tinte[c]?.stato == "pronto" { conta[c, default: 0] += 1 } }
            tinta = conta.max { a, b in a.value != b.value ? a.value < b.value : a.key < b.key }?.key ?? tinta
        }
        return .init(tinta: tinta, luce: luce.isEmpty ? meglio(catalogo.luci) : luce, ritmo: d > 43 ? "serrato" : d < 30 ? "calmo" : "normale")
    }
}

// MARK: - Tempi

extension TempiScena {
    private static func ms(_ x: Double) -> Double { (x * 1000).rounded() / 1000 }
    /// Quanto pesa una parola a dirla: lettere, piu' un respiro alla punteggiatura.
    private static func peso(_ p: String) -> Double { 1.5 + Double(ControlloScena.norma(p).count) }
    private static func pausa(_ p: String) -> Double { switch p.last { case ".", "?", "!": 0.35; case ",", ":", ";": 0.18; default: 0 } }

    /// Prima della voce: dalle lettere. 0,0467 s a punto e 0,42 s fra le frasi tornano con la voce dei due esempi (tools/prove/giro).
    static func stima(_ s: Scena) -> TempiScena { stima(s.id, s.frasi) }
    /// Quanto dura questo testo detto a voce, circa.
    static func stima(_ testi: [String]) -> Double { stima("x", testi.map { .init(id: "F", testo: $0, detto: Unita.detto($0), fatti: []) }).durata }
    static func stima(_ id: String, _ frasi: [Scena.Frase]) -> TempiScena {
        var t = 0.5, out: [Frase] = []
        for f in frasi {
            let inizio = t
            // i numeri si leggono per esteso: "75.262" e' lungo da dire
            let extra = max(0, Double(SpeechText.tokens(f.detto, language: "it-IT").reduce(0) { $0 + $1.spoken.count } - f.detto.filter { !$0.isWhitespace }.count))
            let w = ControlloScena.taglia(f.testo), u = 0.0467, piu = w.isEmpty ? 0 : extra * u / Double(max(1, w.filter { $0.contains(where: \.isNumber) }.count))
            var p: [Parola] = []
            for x in w { let d = peso(x) * u + (x.contains(where: \.isNumber) ? piu : 0); p.append(.init(x, ms(t), ms(t + d))); t += d + (x == w.last ? 0 : min(0.18, pausa(x))) }
            out.append(.init(id: f.id, inizio: ms(inizio), fine: ms(t), parole: p))
            t += 0.42
        }
        return .init(scena: id, origine: "stima", durata: ms(t + 0.6), frasi: out)
    }

    /// I suoni delle figure in cui succede qualcosa: quale, e su che parola di `detto` (la voce legge quello, la figura si aggancia a `testo`). Gli istanti li mette SFXRules.daScena.
    static func suoni(_ s: Scena, _ cat: Catalogo) -> [SuonoScena] {
        let F = s.frasi, ritmo = s.aspetto.ritmo == "calmo" ? 1.2 : s.aspetto.ritmo == "serrato" ? 0.85 : 1.0
        func posto(_ i: Int, _ parola: String, _ volta: Int) -> Double {
            let w = ControlloScena.taglia(F[i].testo).map(ControlloScena.norma), dove = w.indices.filter { w[$0] == ControlloScena.norma(parola) }
            let dette = F[i].detto.split(whereSeparator: \.isWhitespace), pezzi = dette.enumerated().flatMap { k, d -> [(String, Double, Double)] in
                let q = ControlloScena.taglia(String(d)), tot = q.reduce(0) { $0 + peso($1) }; var x = Double(k)
                return q.map { let a = x; x += peso($0) / tot; return (ControlloScena.norma($0), a, x) }
            }
            guard let k = dove.indices.contains(volta - 1) ? dove[volta - 1] : dove.first else { return 0 }
            return allinea(w, pezzi, da: 0, a: Double(dette.count))[k].0
        }
        let tutte = F.indices.flatMap { i in F[i].immagini.map { (i, $0) } }
        return tutte.enumerated().compactMap { n, x -> SuonoScena? in
            let (i, m) = x
            guard let e = cat.eventi[m.evento], let nome = e.suono, let d = e.durata, d.count == 3 else { return nil }
            let dopo = tutte.dropFirst(n + 1).first { $0.1.taglio != "no" }.map { SuonoScena.Punto(frase: $0.0, posto: $0.1.taglio == "frase" ? nil : posto($0.0, $0.1.parola, $0.1.volta)) }
            let chi = s.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore ?? ""
            let dura = m.durata ?? min(d[2], max(d[0], d[1] * ritmo)), qui = colpo[m.evento + " " + chi] ?? colpo[m.evento] ?? 0
            return SuonoScena(nome: nome, parola: .init(frase: i, posto: posto(i, m.parola, m.volta)), primo: n == 0, dura: dura, colpo: qui, fino: dopo)
        }
    }
    /// A che punto dell'evento si vede il colpo (0 = subito). I numeri vengono dai disegni: scienza-eventi.js, scienza-dinosauro.js, cs-schema.js, cs-terreno.js, scienza-processi.js.
    private static let colpo: [String: Double] = ["colpisce": 0.3, "colpisce dinosauro": 0.55, "colpisce creato_schema": 0.36, "spinge creato_schema": 0.42, "scocca": 0.3, "batte terreno_a_strati_con_pali": 0.28]

    /// Il contratto vuole da 20 a 100 secondi e la voce vera non dura mai come la stima: di quanto accelerarla o distenderla. nil = va bene cosi'.
    static func svelta(_ durata: Double) -> Double? {
        durata > 100 ? min(1.25, durata / 97) : durata < 20 ? max(0.88, durata / 21) : nil
    }

    /// Dalla voce vera. `inizi`: per ogni frase l'istante di ogni parola di `detto` divisa dagli spazi (come li da' AudioPipeline), nil = la voce non li ha dati.
    /// Le parole si riallineano a quelle di `testo` (contratto, sezione 2). `segno` riceve le parole senza un tempo credibile.
    static func daVoce(_ s: Scena, frasi: [(inizio: Double, fine: Double, parole: [Double]?)], durata: Double, segno: (ErroreScena) -> Void = { _ in }) -> TempiScena {
        var out: [Frase] = [], ultimo = 0.0
        let stimati = stima(s).frasi
        for ((f, v), st) in zip(zip(s.frasi, frasi), stimati) {
            let dette = f.detto.split(whereSeparator: \.isWhitespace).map(String.init), w = ControlloScena.taglia(f.testo)
            var pezzi: [(String, Double, Double)] = []      // pezzi di `detto`, con inizio e fine
            if let t = v.parole, t.count == dette.count, zip(t, t.dropFirst()).allSatisfy({ $0 <= $1 }), t.allSatisfy({ $0 >= v.inizio - 0.05 && $0 <= v.fine + 0.05 }) {
                for (i, d) in dette.enumerated() {
                    let a = t[i], b = i + 1 < t.count ? t[i + 1] : v.fine, sotto = ControlloScena.taglia(d), tot = sotto.reduce(0) { $0 + peso($1) }
                    var x = a
                    for q in sotto { let y = x + (b - a) * peso(q) / tot; pezzi.append((ControlloScena.norma(q), x, y)); x = y }
                }
            } else {
                // niente tempi veri: la stima, stirata sulla frase vera
                segno(ErroreScena("parola_senza_tempo", f.id, "la voce non da' i tempi di questa frase: uso la stima", avvisa: true))
                let k = (v.fine - v.inizio) / max(0.1, st.fine - st.inizio)
                pezzi = st.parole.map { (ControlloScena.norma($0.testo), v.inizio + ($0.da - st.inizio) * k, v.inizio + ($0.a - st.inizio) * k) }
            }
            let tempi = allinea(w.map(ControlloScena.norma), pezzi, da: v.inizio, a: v.fine)
            var p: [Parola] = []
            for (x, t) in zip(w, tempi) { let da = max(ms(t.0), p.last.map { ms($0.da + 0.001) } ?? ms(ultimo)), a = max(ms(t.1), ms(da + 0.02)); p.append(.init(x, da, a)); ultimo = da }
            out.append(.init(id: f.id, inizio: ms(v.inizio), fine: ms(max(v.fine, p.last?.a ?? 0)), parole: p))
        }
        return .init(scena: s.id, origine: "misurati", durata: ms(durata), frasi: out)
    }
    /// Le parole uguali si agganciano (sottosequenza comune piu' lunga); fra due agganci, i pezzi di `testo` si dividono l'intervallo di quelli detti.
    static func allinea(_ testo: [String], _ detti: [(String, Double, Double)], da: Double, a: Double) -> [(Double, Double)] {
        let n = testo.count, m = detti.count
        var L = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) { for j in stride(from: m - 1, through: 0, by: -1) { L[i][j] = testo[i] == detti[j].0 ? L[i + 1][j + 1] + 1 : max(L[i + 1][j], L[i][j + 1]) } }
        var coppie: [(Int, Int)] = [], i = 0, j = 0
        while i < n, j < m { if testo[i] == detti[j].0 { coppie.append((i, j)); i += 1; j += 1 } else if L[i + 1][j] >= L[i][j + 1] { i += 1 } else { j += 1 } }
        var out = [(Double, Double)](repeating: (da, a), count: n)
        for (x, y) in coppie { out[x] = (detti[y].1, detti[y].2) }
        var pi = -1, pj = -1
        for (x, y) in coppie + [(n, m)] {
            if x - pi > 1 {
                let t0 = pj + 1 < y ? detti[pj + 1].1 : pj >= 0 ? detti[pj].2 : da, t1 = pj + 1 < y ? detti[y - 1].2 : y < m ? detti[y].1 : a
                let fra = Array(testo[(pi + 1)..<x]), tot = fra.reduce(0) { $0 + peso($1) }
                var t = t0
                for (k, q) in fra.enumerated() { let e = t + max(0, t1 - t0) * peso(q) / tot; out[pi + 1 + k] = (t, e); t = e }
            }
            (pi, pj) = (x, y)
        }
        return out
    }
}

/// I video non devono somigliarsi (contratto, sezione 7): impronta contro gli ultimi del canale. E' un avviso, mai una tinta a caso.
enum Varieta {
    /// Quanta parte delle immagini sta sul nero, e in quante si muove solo la camera.
    static func nero(_ s: Scena) -> Double { let m = s.immagini; return s.aspetto.luce == "studio_nero" || s.aspetto.luce.isEmpty ? Double(m.filter { $0.vista.ambiente == "vuoto" }.count) / Double(max(1, m.count)) : 0 }
    static func soloCamera(_ s: Scena, _ cat: Catalogo) -> Double { let m = s.immagini; return Double(m.filter { !cat.spiega(evento: $0.evento) }.count) / Double(max(1, m.count)) }
    static func troppoSimile(_ s: Scena, a ultimi: [Scena], _ cat: Catalogo? = nil) -> String? {
        if let u = ultimi.first {
            if nero(s) > 0.7, nero(u) > 0.7 { return "anche \"\(u.domanda)\" ha sempre la stessa luce" }
            if let cat, soloCamera(s, cat) > 0.6, soloCamera(u, cat) > 0.6 { return "come in \"\(u.domanda)\" si muove quasi solo la camera" }
        }
        for (i, u) in ultimi.prefix(10).enumerated() {
            if i < 3, u.aspetto.tinta == s.aspetto.tinta, u.aspetto.luce == s.aspetto.luce, u.struttura == s.struttura { return "stessa struttura, tinta e luce di \"\(u.domanda)\"" }
            let a = s.immagini.map { $0.evento }, b = u.immagini.map { $0.evento }
            guard a.count > 3, !b.isEmpty else { continue }
            var L = [Int](repeating: 0, count: b.count + 1)
            for x in a { var d = 0; for j in b.indices { let su = L[j + 1]; L[j + 1] = x == b[j] ? d + 1 : max(L[j + 1], L[j]); d = su } }
            if Double(L[b.count]) / Double(max(a.count, b.count)) > 0.6 { return "gli eventi vanno quasi nello stesso ordine di \"\(u.domanda)\"" }
        }
        return nil
    }
}
