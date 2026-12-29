import Foundation

// Atti e immagini si decidono DOPO le frasi, e li decide il codice: parola d'aggancio presa dalla frase, soggetti ed eventi dal catalogo.
// Il modello risponde solo con un numero, e solo dove le possibilita' sono piu' d'una. Se niente c'entra resta l'immagine di prima: mai una che non c'entra.
extension Giro {
    /// Una cosa che si puo' far vedere mentre si dice la frase. `sicura`: la nomina la frase ed e' un soggetto della domanda.
    struct Opzione: Hashable, Sendable { var nome: String, parte: String, parola: String, punti: Int, sicura: Bool, dice: String }

    /// I soggetti di questo video: quelli della domanda, poi delle voci lette, poi quelli nominati da almeno due frasi. Al massimo quattro (contratto).
    func soggettiVideo(_ l: Lavoro, _ frasi: [FraseDetta]) -> (sog: Compilatore.Soggetti, domanda: Set<String>) {
        let usate = Set(frasi.flatMap(\.citate)), titoli = Set((l.schede ?? []).filter { usate.contains($0.id) }.map(\.titolo)).sorted()
        let suoi = chiesti(l), a = Array(suoi.prefix(3)), b = catalogo.scelti(titoli.joined(separator: " "))
        var conta: [String: Int] = [:]
        let coperti = catalogo.scelti(frasi.map(\.testo).joined(separator: " "), fra: a)
        for f in frasi { for n in catalogo.adatti(f.testo) where coperti.contains(n) { conta[n, default: 0] += 1 } }
        let c = conta.filter { $0.value >= 2 }.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        // una vasca d'acqua serve se la domanda parla dell'acqua; "l'acqua di Marte" non sta in un recipiente
        let luogo = a.contains { catalogo.costruttori[$0]?.scalaVera == true }, chiesti = Set(suoi)
        func serve(_ n: String) -> Bool { catalogo.costruttori[n]?.soloSeChiesto != true || (chiesti.contains(n) && !luogo) }
        let nomi = Array((a + b + c).filter(serve).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(4))
        return (Compilatore(catalogo, controllo: controllo).predefiniti(nomi, testo: ([l.domanda] + frasi.map(\.testo)).joined(separator: " ")), Set(a.filter(serve)))
    }

    /// Le cose nominate dalla frase, la piu' vicina per prima.
    func opzioni(_ frase: String, _ sog: Compilatore.Soggetti, domanda: Set<String>) -> [Opzione] {
        let parole = ControlloScena.taglia(frase).filter { !ScriptParser.content($0).isEmpty }
        func pulita(_ p: String) -> String { ScriptParser.fold(p).replacingOccurrences(of: "buco", with: "foro").filter { $0.isLetter || $0.isNumber } }
        func trova(_ nomi: [String]) -> [String] { parole.filter { p in nomi.contains { Catalogo.nomina(ScriptParser.fold($0), pulita(p)) } } }
        func vuota(_ w: String) -> Bool { ["tutto", "soggetto", "nome", "dato", "modello", "insieme"].contains(w) }
        var out: [Opzione] = []
        let comp = Compilatore(catalogo)
        for (n, s) in sog {
            guard let c = catalogo.costruttori[s.costruttore] else { continue }
            let intero = trova(c.parole.filter { domanda.contains(n) || !Catalogo.vaghe.contains($0) } + s.parametri.values.compactMap { if case .testo(let t) = $0 { t } else { nil } }.flatMap { $0.split(whereSeparator: { "._".contains($0) }).map(String.init) })
            // "la pelle" e' il soggetto pelle, non quella di un polpastrello: vince chi porta il nome della cosa
            func altrui(_ w: String) -> Bool { !Catalogo.nomina(s.costruttore, pulita(w)) && sog.contains { $0.nome != n && $0.sog.costruttore != s.costruttore && Catalogo.nomina($0.sog.costruttore, pulita(w)) } }
            // la frase nomina un altro soggetto della domanda e non questo: parla di quello
            if intero.isEmpty, sog.contains(where: { x in x.nome != n && domanda.contains(x.nome) && !trova((catalogo.costruttori[x.sog.costruttore]?.parole ?? []).filter { !Catalogo.vaghe.contains($0) }).isEmpty }) { continue }
            var soloVerbo = Set<String>(), nominate = false
            for p in catalogo.parti(s) {
                guard let q = catalogo.parte(s, p), case let sa = comp.sicuri(q, frase: frase, di: s), !sa.isEmpty else { continue }
                // la frase dice una cosa che questa parte sa far succedere ("lascia passare l'aria"): vale piu' di una parte solo nominata
                let succede = sa.contains(where: catalogo.spiega(evento:)) ? 5 : 0
                if p == "insieme" { if let w = intero.first(where: { !altrui($0) }) { out.append(.init(nome: n, parte: p, parola: w, punti: 2 + succede, sicura: domanda.contains(n), dice: c.dice)) }; continue }
                // "la luce rossa" non parla dei globuli rossi: di un nome in due parole conta la prima, l'aggettivo da solo no
                let cosa = p.split(separator: "_").first.map(String.init) ?? p, nome = p.contains("_") && trova([cosa]).isEmpty
                let suoi = (nome ? [] : trova(p.split(whereSeparator: { "._".contains($0) }).map(String.init))), altri = trova(q.parole ?? []), detti = nome || q.parole != nil ? [] : trova(ScriptParser.content(q.dice).filter { x in x.count >= 5 && !vuota(x) && (q.diventa == nil || !c.parole.contains { Catalogo.nomina(ScriptParser.fold($0), x) }) })
                // "le foglie perdono acqua" non parla della clorofilla: per un pigmento il nome del soggetto intero non basta (sopra)
                // "il nucleo di Edinger-Westphal" non e' quello della cellula: un pezzo vale se il suo soggetto e' della domanda o lo nomina la frase
                guard domanda.contains(n) || !intero.isEmpty else { continue }
                // "la pelle arrossisce": la parte non e' nominata, ma il verbo e' proprio il suo
                func verbo() -> String? {
                    guard succede > 0, !frase.hasSuffix("?"), !intero.isEmpty, let d = q.dicono else { return nil }
                    // "queste sostanze arrivano al cervello": il soggetto e' solo il posto dove qualcosa arriva, il verbo e' di qualcos'altro
                    let w = ScriptParser.words(frase), nomi = Set(intero.map(pulita))
                    if w.indices.filter({ nomi.contains(w[$0]) }).allSatisfy({ $0 > 0 && ["al", "allo", "alla", "all", "ai", "agli", "alle"].contains(w[$0 - 1]) }) { return nil }
                    // "la Terra gira", "si muove": verbi di tutti, da soli non dicono che si parla di un pezzo di dentro
                    return parole.first { x in !Catalogo.verboDiTutti(pulita(x)) && d.contains { e, r in sa.contains(e) && r.contains { ScriptParser.fold(pulita(x)).hasPrefix($0) } } }
                }
                guard let w = suoi.first ?? altri.first ?? detti.first ?? verbo() else { continue }
                if altrui(w) { continue }
                if suoi.isEmpty && altri.isEmpty && detti.isEmpty { soloVerbo.insert(p) } else { nominate = true }
                out.append(.init(nome: n, parte: p, parola: w, punti: Set(suoi).count * 3 + Set(altri).subtracting(suoi).count * 2 + Set(detti).count + succede, sicura: domanda.contains(n), dice: comp.chiama(q, p) + " (" + c.dice + ")"))
            }
            // "il blu arriva ai nostri occhi": si parla del blu, non dell'onda del suono che sa arrivare
            if nominate { out.removeAll { $0.nome == n && soloVerbo.contains($0.parte) } }
        }
        return Array(out.enumerated().sorted { a, b in a.element.sicura != b.element.sicura ? a.element.sicura : a.element.punti != b.element.punti ? a.element.punti > b.element.punti : a.offset < b.offset }.map(\.element).prefix(4))
    }
    /// Una sola possibilita', o una nettamente piu' vicina, e il soggetto e' quello della domanda: qui il modello non serve.
    static func certa(_ o: [Opzione]) -> Opzione? {
        guard let a = o.first, a.sicura else { return nil }
        return o.dropFirst().allSatisfy { $0.punti < a.punti } ? a : nil
    }

    /// Per ogni frase le sue immagini, vuoto = niente nel catalogo c'entra.
    func scegliImmagini(_ l: Lavoro, _ frasi: [FraseDetta], _ sog: Compilatore.Soggetti, domanda: Set<String>) async throws -> [[Opzione]] {
        let tutte = frasi.map { opzioni($0.testo, sog, domanda: domanda) }
        var scelte = tutte.map { Self.certa($0) }
        let dubbie = frasi.indices.filter { scelte[$0] == nil && !tutte[$0].isEmpty }
        if !dubbie.isEmpty {
            func modello() async throws -> String { try await chiedi("Immagini", MetodoFrasi.immaginiSystem, "Domanda del video: \(l.domanda)\(daVedere)\n\n" + dubbie.map { i in
                "F\(i + 1)) \(frasi[i].testo)\n" + tutte[i].enumerated().map { "   \($0 + 1) = \($1.dice)" }.joined(separator: "\n") }.joined(separator: "\n"), MetodoFrasi.immagini) }
            var raw = ""
            // il testo e' della persona: senza il modello si prende la possibilita' piu' vicina, e la scheda la fa cambiare
            do { raw = try await modello() } catch where l.tuo == true && !(error is CancellationError) && !Task.isCancelled {
                for i in dubbie { scelte[i] = tutte[i].first { $0.sicura } }
            }
            for r in LettoreFatti.righe(raw) {
                let n = r.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                guard r.uppercased().hasPrefix("F"), n.count == 2, dubbie.contains(n[0] - 1), tutte[n[0] - 1].indices.contains(n[1] - 1) else { continue }
                scelte[n[0] - 1] = tutte[n[0] - 1][n[1] - 1]
            }
        }
        return frasi.indices.map { i in
            guard let a = scelte[i] else { return [] }
            // una frase lunga che nomina due pezzi dello stesso soggetto li fa vedere tutti e due, quando li dice
            let w = ControlloScena.taglia(frasi[i].testo)
            func dove(_ o: Opzione) -> Int { w.firstIndex(of: o.parola) ?? 0 }
            guard w.count >= 12, let b = tutte[i].first(where: { $0.nome == a.nome && $0.parte != a.parte && $0.parte != "insieme" && $0.punti >= 3 && abs(dove($0) - dove(a)) >= 4 }) else { return [a] }
            return [a, b].sorted { dove($0) < dove($1) }
        }
    }

    /// Quante frasi per atto, da 3 a 9 atti di al massimo 3 frasi: si preferisce cominciare un atto dove c'e' un'immagine nuova.
    static func atti(_ haImmagine: [Bool]) -> [Int] {
        let n = haImmagine.count
        // il modo migliore di finire da qui con ancora tanti atti: pochi passi anche con ventiquattro frasi
        var note: [Int: (costo: Int, tagli: [Int])?] = [:]
        func resto(_ da: Int, _ atti: Int) -> (costo: Int, tagli: [Int])? {
            if atti == 0 { return da == n ? (0, []) : nil }
            if let x = note[da * 100 + atti] { return x }
            var m: (costo: Int, tagli: [Int])?
            for k in 1...3 where da + k <= n {
                guard let r = resto(da + k, atti - 1) else { continue }
                let c = r.costo + (da > 0 && !haImmagine[da] ? 3 : 0) + (k == 2 ? 0 : 1)
                if m == nil || c < m!.costo { m = (c, [k] + r.tagli) }
            }
            note[da * 100 + atti] = .some(m)
            return m
        }
        return ControlloScena.atti.compactMap { a in resto(0, a).map { (costo: $0.costo + abs(a * 2 - n), tagli: $0.tagli) } }.min { $0.costo == $1.costo ? $0.tagli.lexicographicallyPrecedes($1.tagli) : $0.costo < $1.costo }?.tagli ?? []
    }

    /// Frasi controllate -> scena.json, nello stesso formato di prima.
    func immagini(_ l: inout Lavoro) async throws {
        if l.schema == true { return try await immaginiSchema(&l) }
        // lo schema di prima si rifa' dalle frasi; i soggetti che non c'entrano qui non esistono
        let via = (l.esclusi ?? []) + [SoggettoCreato.chiaveSchema] + rubate(l)
        l.creati?[SoggettoCreato.chiaveSchema] = nil; if l.creati?.isEmpty == true { l.creati = nil }
        if via.contains(where: { catalogo.costruttori[$0] != nil }) { return try await con(catalogo.senza(via)).immagini(&l) }
        let F = l.frasi ?? [], comp = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true), (sog, domanda) = soggettiVideo(l, F)
        guard !sog.isEmpty else { throw ErroreGiro.nonSo(catalogo.nonSo(cosa(l.domanda))) }
        var scelte = try await scegliImmagini(l, F, sog, domanda: domanda)
        // il soggetto c'e' ma nessuna frase lo nomina: si guarda quello, e la scheda lo dice
        if scelte.allSatisfy(\.isEmpty) {
            guard let (n, s) = sog.first(where: { x in !catalogo.parti(x.sog).isEmpty }).map({ ($0.nome, $0.sog) }), let p = catalogo.parte(s, "insieme") != nil ? "insieme" : catalogo.parti(s).sorted().first else { throw ErroreGiro.nonSo(catalogo.nonSo(cosa(l.domanda))) }
            scelte[0] = [.init(nome: n, parte: p, parola: "", punti: 0, sicura: false, dice: "")]
            l.senzaImmagine = scelte.indices.map { "F\($0 + 1)" }
        } else {
            l.senzaImmagine = scelte.indices.filter { scelte[$0].isEmpty }.map { "F\($0 + 1)" }
        }
        // un soggetto da foto ha poche parti con un nome: se e' l'unico del video, le frasi che non lo nominano ("si deposita sulle penne") non lasciano lo schermo fermo sull'immagine di prima
        var riempitive = Set<Int>()
        if sog.count == 1, let s = sog.first, catalogo.creati?[s.sog.costruttore]?.ritagliata == true {
            for i in scelte.indices where i > 0 && scelte[i].isEmpty { scelte[i] = [.init(nome: s.nome, parte: "insieme", parola: "", punti: 0, sicura: false, dice: "")]; riempitive.insert(i) }
            l.senzaImmagine?.removeAll { x in riempitive.contains { "F\($0 + 1)" == x } }
        }
        // si comincia sempre con qualcosa: il soggetto del video
        if scelte[0].isEmpty, let p = scelte.first(where: { !$0.isEmpty })?[0] {
            var o = p
            if let s = sog.first(where: { $0.nome == p.nome }), catalogo.parte(s.sog, "insieme") != nil { o.parte = "insieme" }
            o.parola = ""; scelte[0] = [o]
        }
        var tagli = Self.atti(scelte.map { !$0.isEmpty })
        guard !tagli.isEmpty else { throw ErroreGiro.nonRiuscito("Restano solo \(F.count) frasi sicure: sono poche per un video. Prova una domanda piu' ricca.") }

        let veri = sog.map { (nome: $0.nome, costruttore: String?.some($0.sog.costruttore), parametri: [String: String]()) }
        var righe: [RigaCopione] = [], schede = l.schede ?? [], ultima: RigaCopione.Immagine?, i = 0, colori = Compilatore.Colori(futuri: F.map(\.testo)), tutte: [[RigaCopione.Immagine]] = []
        // prima le immagini di ogni frase, poi si guarda se nell'insieme si vede succedere abbastanza
        var daCapo = false, comincia = false, lunghi = tagli
        for j in F.indices {
            if j == i { comincia = true; i += lunghi.isEmpty ? F.count : lunghi.removeFirst() } else { comincia = false }
            let f = F[j]; colori.frase = j
            // l'ultima frase ridice un cambiamento di colore gia' visto: si rifa' vedere da capo, in un atto suo (uno stacco, non un ritorno indietro)
            if j == F.count - 1, j > 0, !colori.visti.isEmpty, comincia || tagli.count < ControlloScena.atti.upperBound {
                var c = colori; c.daCapo()
                func cambia(_ C: inout Compilatore.Colori) -> Bool { scelte[j].contains { comp.semplice($0, frase: f.testo, sog, dopo: nil, colori: &C).cambiaColore(catalogo, sog) } }
                var d = c, o = colori
                if !cambia(&o), cambia(&d) { colori = c; daCapo = true; if !comincia { tagli[tagli.count - 1] -= 1; tagli.append(1); comincia = true } }
            }
            // quelle muovono solo la camera, a meno che la frase parli di qualcosa che si deposita sul soggetto: il gas "che si libera" potrebbe essere di qualcos'altro
            let ferme = riempitive.contains(j) && !(catalogo.parte(sog[0].sog, "insieme").map { comp.sicuri($0, frase: f.testo, di: sog[0].sog).contains("ricopre") } ?? false)
            var mie = scelte[j].map { comp.semplice($0, frase: f.testo, sog, dopo: ultima, soloCamera: ferme, colori: &colori) }
            // un atto comincia con un'immagine: se la frase non ne ha una sua si resta su quella di prima, muovendo solo la camera
            if mie.isEmpty, comincia, let u = ultima, let (n, r) = Self.spezza(u.parte), let s = sog.first(where: { $0.nome == n })?.sog {
                // se quella parte non si puo' inquadrare da sola, si inquadra tutto il soggetto
                let r = comp.sicuri(catalogo.parte(s, r), frase: "", soloCamera: true).isEmpty ? "insieme" : r
                mie = [comp.semplice(.init(nome: n, parte: r, parola: "", punti: 0, sicura: false, dice: ""), frase: f.testo, sog, dopo: u, soloCamera: true, colori: &colori)]
            }
            tutte.append(mie); ultima = mie.last ?? ultima
        }
        let sole = tutte
        rinforza(&tutte, F, sog)
        // un evento ripreso dalla frase prima, ma che anche questa dice ("l'acqua che evapora raffredda la pelle"), e' il suo
        func suo(_ m: RigaCopione.Immagine, _ t: String) -> Bool { guard let (n, r) = Self.spezza(m.parte), let s = sog.first(where: { $0.nome == n })?.sog else { return false }; return catalogo.spiega(evento: m.evento) && catalogo.detto(m.evento, in: t, di: catalogo.parte(s, r)) }
        let ripetute = Set(tutte.indices.filter { j in tutte[j].map { $0.parte + $0.evento } != sole[j].map { $0.parte + $0.evento } && !sole[j].contains { catalogo.spiega(evento: $0.evento) } && !tutte[j].contains { suo($0, F[j].testo) } }.map { "F\($0 + 1)" })
        if tutte.joined().filter({ catalogo.spiega(evento: $0.evento) }).count * 5 < tutte.joined().count * ControlloScena.spieganoSuCinque { migliora(&tutte, F, sog, domanda: domanda) }
        comp.partiDalVerbo(&tutte, F.map(\.testo), sog)
        comp.dueNelleLunghe(&tutte, F.map(\.testo), sog)
        comp.giraViste(&tutte, F.map(\.testo), sog)
        i = 0
        var fatti = 0
        for k in tagli {
            fatti += 1
            let causa = F[i..<(i + k)].map(\.testo).first { !$0.hasSuffix("?") } ?? F[i].testo
            righe.append(.init(testo: "A", tipo: .atto(.init(causa: String(causa.prefix(160)), soggetti: veri, daCapo: daCapo && fatti == tagli.count))))
            for j in i..<(i + k) {
                let f = F[j], n = l.tuo == true ? TestoTuo.numeri(f.testo, da: f.citate.first ?? "", schede: schede) : LettoreFatti.numeri(f.testo, citate: f.citate, schede: schede, domanda: l.domanda)
                schede += n
                righe.append(.init(testo: "F\(j + 1)", tipo: .frase(testo: f.testo, fatti: Self.fatti(f, nuove: n, schede))))
                for m in tutte[j] { righe.append(.init(testo: "I", tipo: .immagine(m))) }
            }
            i += k
        }
        let e = comp.compila(righe, soggetti: Dictionary(uniqueKeysWithValues: sog.map { ($0.nome, $0.sog) }), .init(id: l.id, seme: l.seme, domanda: l.domanda, risposta: F.last?.testo ?? ""), schede: schede)
        guard var s = e.scena, e.bloccanti.isEmpty else { throw ErroreGiro.nonRiuscito("Non sono riuscito a mettere le immagini: " + (e.bloccanti.first?.errore.messaggio ?? "scena vuota") + ".") }
        // il colore da cui si parte sta nello stato del primo atto, non in un cambiamento che riporta indietro
        for (n, c) in colori.partenza where s.soggetti[n] != nil { for a in s.atti.indices where !s.atti[a].continua { s.atti[a].stato[n, default: [:]]["colore"] = .testo(c) } }
        comp.luoghi(&s)
        if let g = controllo.controlla(s).first(where: \.blocca) { throw ErroreGiro.nonRiuscito("Non sono riuscito a mettere le immagini: \(g.messaggio).") }
        if let g = ControlloScena.nonSpiega(s, catalogo) { await log("Immagini", "non spiega: " + s.immagini.map { "\($0.id) \($0.parte) \($0.evento)" }.joined(separator: "; ")); await log("Immagini", "immagini semplici, vado avanti: \(g.messaggio)") }
        l.immaginiSemplici = immaginiSemplici(s, senza: l.senzaImmagine ?? [])
        l.schede = schede; l.scena = s; l.citate = e.citate
        l.dubbi = Dictionary(uniqueKeysWithValues: F.enumerated().compactMap { k, f in f.dubbio.map { ("F\(k + 1)", $0) } })
        l.note += e.note
        await log("Immagini", s.immagini.map { "\($0.id) \"\($0.parola)\" \($0.parte) \($0.evento)" }.joined(separator: "; ") + ((l.senzaImmagine ?? []).isEmpty ? "" : ". Senza un soggetto adatto, resta l'immagine di prima: " + l.senzaImmagine!.joined(separator: ", ")))
        let puntate = await puntaParti(&l)
        try await conSchemi(&l, ripetute: ripetute, tranne: puntate)
    }
    private static func spezza(_ p: String) -> (String, String)? { p.firstIndex(of: ".").map { (String(p[..<$0]), String(p[p.index(after: $0)...])) } }
}

extension Compilatore {
    /// Parti che coprono tutto il soggetto: "accenderle" tinge ogni cosa di colore (un dito arancione mentre si parla di abbronzatura) e non indica niente. Si guardano e basta.
    static let tutte: Set<String> = ["superficie_che_si_increspa.pelle", "foglia.superficie", "foglia.clorofilla", "foglia.antocianine", "terra.superficie", "liquido.acqua", "bolla.bolla", "batterio.corpo", "prisma.vetro"]
    /// Gli eventi che si possono far vedere senza dire niente di piu' della frase. Vuoto = questa parte non si puo' mostrare qui.
    /// `tutta`: la parte e' tutto quello che si vede.
    func sicuri(_ q: Catalogo.Parte?, frase: String, soloCamera: Bool = false, tutta: Bool = false, di s: Scena.Soggetto? = nil) -> [String] {
        func puo(_ e: String) -> Bool { q.map { argomenti($0, e, frase: frase, di: s) != nil } ?? false }
        // un verbo negato, o un evento che vuole altri dati, non si mostra: farebbe vedere il contrario o una cosa inventata
        // (quale verbo e' negato lo guarda `quando`). Se la frase ne dice piu' d'uno, prima quello detto prima.
        let detti = soloCamera ? [] : (q?.eventi.keys.sorted() ?? []).compactMap { e in catalogo.eventi[e]?.tipo == "stato" && !catalogo.soloPuntato(e, s) ? catalogo.quando(e, in: frase, di: q).map { (e, $0) } : nil }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.0)
        return (detti + (soloCamera || tutta ? [] : ["accende"]) + ["avvicina", "allontana", "sorvola"]).filter(puo)
    }
    /// La storia dei colori di tutto il video: di che colore e' adesso ogni soggetto, da quali e' gia' passato, da quale si parte.
    /// I dati che l'evento chiede e che la frase da' senza indovinare: "la spinta sulla lastra esterna" -> su=lastra.esterna; un posto solo possibile (il foro) si sa. nil = mancano.
    func argomenti(_ q: Catalogo.Parte, _ e: String, frase: String, di s: Scena.Soggetto?) -> [String: String]? {
        guard let P = q.eventi[e] else { return nil }
        var out: [String: String] = [:]
        let w = ScriptParser.words(frase.replacingOccurrences(of: "buco", with: "foro"))
        // di che colore e' la luce lo dice la frase; se dice un colore che qui non e' vero (la foglia non assorbe il verde), l'evento non si offre
        if let p = P["luce"], p.tipo == "scelta" {
            let detti = Set(Self.coloriLuce.filter { r, _ in w.contains { $0.hasPrefix(r) } }.map(\.value)), v = p.valori ?? []
            if detti.isEmpty { if p.obbligatorio { return nil } }
            else {
                guard let x = v.filter({ $0.components(separatedBy: "_e_").allSatisfy(detti.contains) }).max(by: { $0.count < $1.count }) else { return nil }
                out["luce"] = x
            }
        }
        for (k, p) in P where p.obbligatorio && k != "luce" {
            guard p.tipo == "parte", let s else { return nil }
            let r = catalogo.parti(s).filter { x in (p.fra ?? []).contains { Catalogo.combacia(x, $0) } }
            let dette = r.filter { x in x.split(separator: ".").allSatisfy { y in w.contains { Catalogo.nomina(ScriptParser.fold(String(y)), $0) } } }
            guard let x = r.count == 1 ? r.first : dette.count == 1 ? dette.first : nil else { return nil }
            out[k] = x
        }
        return out
    }
    private static let coloriLuce = ["ross": "rossa", "blu": "blu", "azzurr": "blu", "verd": "verde", "bianc": "bianca", "ultraviolett": "ultravioletta", "uv": "ultravioletta", "giall": "gialla", "aranci": "arancio", "viola": "viola"]
    func nativo(_ s: Scena.Soggetto) -> String { if case .testo(let x)? = catalogo.costruttori[s.costruttore]?.stati["colore"]?.predefinito { x } else { "" } }
    struct Colori {
        var futuri: [String] = [], frase = 0, ora: [String: String] = [:], visti: [String: Set<String>] = [:], partenza: [String: String] = [:]
        /// Va in un colore nuovo? No se c'e' gia' stato: niente ritorni.
        mutating func passa(_ n: String, a: String, nativo: String) -> Bool {
            let da = ora[n] ?? nativo
            if a == da || visti[n]?.contains(a) == true { return false }
            visti[n, default: []].formUnion([da, a]); ora[n] = a; return true
        }
        /// L'ultimo atto puo' far rivedere il cambiamento da capo (continua = false): si torna al colore di partenza con uno stacco, non con un evento.
        mutating func daCapo() { ora = partenza; visti = [:] }
    }
    private static let finisce = #"\b(?:si )?(?:interromp\w*|diminui\w*|scompa\w*|spari\w*|perd\w*|cala(?:no|re)?|smett\w*|cess\w*|degrad\w*|ridu[cr]\w*|svani\w*)\b"#
    /// "Diventano rosse quando la clorofilla scompare": a finire e' la clorofilla, il rosso arriva.
    private static func diventa(_ t: String) -> Bool { t.range(of: #"\b(?:divent\w*|rend(?:e|ono)|assum\w*|tinge|tingono)\b"#, options: .regularExpression) != nil }
    private static let cambia = #"\b(?:divent\w*|trasform\w*|assum\w*|vira(?:no|re)?|cambia\w*|pass(?:a|ano|are)|tinge|tingono|colora(?:no)?|rend(?:e|ono)|color[ei]|colorazione|appar\w*|compa\w*)\b"#
    /// La frase dice un colore ("diventano rosse") e il soggetto lo sa prendere: si vede succedere, non basta accendere la parte. Mai sulla domanda, mai all'indietro.
    private func cambiaColore(_ o: Giro.Opzione, _ s: Scena.Soggetto, frase: String, _ C: inout Colori) -> RigaCopione.Immagine? {
        let nega = ScriptParser.words(frase).contains { ["non", "senza", "mai"].contains($0) }, t = ScriptParser.fold(frase)
        guard !nega, !o.parola.isEmpty, !frase.hasSuffix("?") else { return nil }
        for p in catalogo.parti(s).sorted() {
            guard let q = catalogo.parte(s, p), let v = q.eventi["trasforma"]?["colore"]?.valori else { continue }
            let nativo = nativo(s)
            // i colori nominati, nell'ordine in cui si dicono
            func detti(_ f: String) -> [String] {
                var w = ScriptParser.fold(f).split(whereSeparator: { !$0.isLetter }).map(String.init)
                // "assorbe la luce rossa": e' rossa la luce, non la foglia
                for i in w.indices where w[..<i].suffix(3).contains(where: { x in ["luce", "raggi", "lunghezz", "onda", "onde"].contains { x.hasPrefix($0) } }) { w[i] = "" }
                func parola(_ c: String) -> Int? { let r = String(c.dropLast()); return w.firstIndex { (p: String) -> Bool in p.count > 3 && p.count <= c.count + 1 && p.hasPrefix(r) } }
                var out: [(nome: String, a: Int)] = []
                for x in Set(v + [nativo]).sorted() where !x.isEmpty {
                    let g = x.split(separator: "_").map(String.init), i = g.compactMap(parola)
                    if i.count == g.count, let m = i.min() { out.append((x, m)) }
                }
                return out.sorted { $0.a < $1.a }.map(\.nome)
            }
            let d = detti(frase), ora = C.ora[o.nome] ?? nativo, finito = !Self.diventa(t) && t.range(of: Self.finisce, options: .regularExpression) != nil
            var da = ora, a = ""
            if d.count == 1, finito { // "il verde si interrompe": si parte dal verde e si va al colore di cui si parla dopo
                da = d[0]
                let dopo = Array(C.futuri.dropFirst(C.frase + 1)) + C.futuri
                a = dopo.flatMap(detti).first { $0 != da } ?? ""
            } else if d.count == 1 { a = d[0] }
            else if d.count == 2, finito || t.range(of: Self.cambia, options: .regularExpression) != nil { da = d[0]; a = d[1] }
            guard v.contains(a), a != da, a != ora, !(C.visti[o.nome] ?? []).contains(a) else { continue }
            if C.visti[o.nome] == nil { if da != nativo { C.partenza[o.nome] = da } } else { da = ora }
            C.visti[o.nome, default: []].formUnion([da, a]); C.ora[o.nome] = a
            func dico(_ x: String) -> String { x.isEmpty ? "del suo colore" : x.replacingOccurrences(of: "_", with: " ") }
            return .init(parola: o.parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»")), parte: o.nome + "." + p, evento: "trasforma", argomenti: ["colore": a],
                         prima: String("\(chiama(q, p)): \(dico(da))".prefix(80)), dopo: String("\(chiama(q, p)): \(dico(a))".prefix(80)), vista: [Self.pianoPer("trasforma")])
        }
        return nil
    }
    /// "Il magma erutta espellendo lava, gas e ceneri": l'eruzione parte su "erutta", non su "ceneri". Solo se il verbo viene prima della parola di adesso: quando viene dopo, spostarsi sul verbo farebbe aspettare di piu'.
    /// Il verbo lo trova `quando`: e' lo stesso che ha scelto l'evento, e quelli negati non contano. Una parola detta due volte non dice a quale delle due si parte.
    func partiDalVerbo(_ tutte: inout [[RigaCopione.Immagine]], _ frasi: [String], _ sog: Soggetti) {
        for j in tutte.indices where tutte[j].count == 1 && !frasi[j].hasSuffix("?") && catalogo.spiega(evento: tutte[j][0].evento) {
            let m = tutte[j][0], n = String(m.parte.prefix { $0 != "." }), w = ControlloScena.taglia(frasi[j]), f = w.map { ScriptParser.fold(ControlloScena.norma($0)) }
            guard let s = sog.first(where: { $0.nome == n })?.sog, let v = catalogo.quando(m.evento, in: frasi[j], di: catalogo.parte(s, String(m.parte.dropFirst(n.count + 1)))) else { continue }
            let verbo = ScriptParser.words(frasi[j])[v]
            guard f.filter({ $0 == verbo }).count == 1, let a = f.firstIndex(of: verbo), let qui = f.firstIndex(of: ScriptParser.fold(ControlloScena.norma(m.parola))), a < qui, ParolaForte.buona(w[a]) else { continue }
            tutte[j][0].parola = w[a].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()"))
        }
    }
    /// Quanto puo' restare ferma una sola immagine: oltre, la frase ne ha due.
    static let fermaAlMassimo = 4.0
    /// Una frase lunga con una sola immagine ne prende una seconda sulla sua ultima parola forte, finche' restano abbastanza immagini in cui succede qualcosa.
    func dueNelleLunghe(_ tutte: inout [[RigaCopione.Immagine]], _ frasi: [String], _ sog: Soggetti) {
        for j in tutte.indices where tutte[j].count == 1 && TempiScena.stima([frasi[j]]) - 1.1 > Self.fermaAlMassimo {
            let m = tutte[j][0], n = tutte.joined().count + 1, si = tutte.joined().filter { catalogo.spiega(evento: $0.evento) }.count
            guard si * 5 >= n * ControlloScena.spieganoSuCinque, let s = sog.first(where: { m.parte.hasPrefix($0.nome + ".") }) else { continue }
            let w = ControlloScena.taglia(frasi[j]), qui = w.firstIndex { ControlloScena.norma($0) == ControlloScena.norma(m.parola) } ?? 0, meta = w.count / 2
            // meta' frase lontana dalla prima: dopo, se la prima parte presto; prima, se parte tardi
            let resto = qui < meta ? Array(w[max(qui + 3, meta)...]) : Array(w[..<max(0, min(qui - 2, meta))])
            guard let p = ParolaForte.scegli(resto.joined(separator: " ")), w.filter({ ControlloScena.norma($0) == ControlloScena.norma(p) }).count == 1 else { continue }
            let e = m.evento == "avvicina" ? "sorvola" : "avvicina", dice = catalogo.costruttori[s.sog.costruttore]?.dice ?? s.nome
            let due = RigaCopione.Immagine(parola: p, parte: catalogo.parte(s.sog, "insieme") != nil && qui >= meta ? s.nome + ".insieme" : m.parte, evento: e, argomenti: [:], prima: String("\(dice), \(e == "sorvola" ? "da un lato" : "da lontano")".prefix(80)), dopo: String("\(dice), \(e == "sorvola" ? "dall'altro lato" : "da vicino")".prefix(80)), vista: ["medio"])
            tutte[j] = qui < meta ? [m, due] : [due, m]
        }
    }
    /// La stessa Terra o lo stesso vaso sei volte di fila sembrano un fermo immagine: quando la frase parla del soggetto e basta, si guardano a turno le sue parti.
    /// Non tocca mai una frase che nomina la parte che si vede, ne' un'immagine in cui succede qualcosa.
    func giraViste(_ tutte: inout [[RigaCopione.Immagine]], _ frasi: [String], _ sog: Soggetti) {
        var viste: [String: [String]] = [:]
        for j in tutte.indices { for i in tutte[j].indices {
            let m = tutte[j][i], n = String(m.parte.prefix { $0 != "." }), p = String(m.parte.dropFirst(n.count + 1))
            guard let s = sog.first(where: { $0.nome == n })?.sog, let giro = catalogo.costruttori[s.costruttore]?.giro, !giro.isEmpty else { continue }
            let gia = viste[n] ?? [], w = ScriptParser.content(frasi[j]), q = catalogo.parte(s, p)
            let nominata = p != "insieme" && (p.split(separator: "_").map(String.init) + (q?.parole ?? [])).contains { x in w.contains { Catalogo.nomina(ScriptParser.fold(x), $0) } }
            guard catalogo.eventi[m.evento]?.tipo == "camera", gia.contains(p), !nominata || Array(gia.suffix(3)) == [p, p, p] else { viste[n] = gia + [p]; continue }
            // la meno vista, mai quella di prima
            let prove = giro.filter { x in x != gia.last && catalogo.parte(s, x) != nil }
            guard let x = prove.min(by: { a, b in gia.filter { $0 == a }.count < gia.filter { $0 == b }.count }) else { viste[n] = gia + [p]; continue }
            let nome = catalogo.parte(s, x).map { chiama($0, x) } ?? x
            tutte[j][i].parte = n + "." + x; tutte[j][i].evento = "avvicina"; tutte[j][i].argomenti = [:]; tutte[j][i].vista = ["medio"]
            tutte[j][i].prima = String("\(nome), da lontano".prefix(80)); tutte[j][i].dopo = String("\(nome), da vicino".prefix(80))
            viste[n] = gia + [x]
        } }
    }
    /// Un'immagine semplice e sicura: l'evento che la frase dice, se quella parte lo sa fare, se no si accende o si guarda da vicino. Mai due volte di fila la stessa.
    func semplice(_ o: Giro.Opzione, frase: String, _ sog: Soggetti, dopo prima: RigaCopione.Immagine?, soloCamera: Bool = false, colori: inout Colori) -> RigaCopione.Immagine {
        let parte = o.nome + "." + o.parte, s = sog.first { $0.nome == o.nome }?.sog, q = s.flatMap { catalogo.parte($0, o.parte) }
        if !soloCamera, Self.diventa(ScriptParser.fold(frase)), let s, let m = cambiaColore(o, s, frase: frase, &colori) { return m }
        let pigmento = !soloCamera && !frase.hasSuffix("?") ? q?.diventa : nil
        if let c = pigmento, let q, let e = q.eventi.keys.sorted().first(where: { catalogo.spiega(evento: $0) && catalogo.detto($0, in: frase, di: q) }), sicuri(q, frase: frase).contains(e), colori.passa(o.nome, a: c, nativo: s.flatMap { nativo($0) } ?? "") {
            return .init(parola: ParolaForte.buona(o.parola) ? o.parola : ParolaForte.scegli(frase) ?? o.parola, parte: parte, evento: e, argomenti: [:], prima: String("\(chiama(q, o.parte)), prima".prefix(80)), dopo: String("\(chiama(q, o.parte)): \(e == "svuota" ? "va via" : "arriva")".prefix(80)), vista: ["medio"])
        }
        if !soloCamera, let s, let m = cambiaColore(o, s, frase: frase, &colori) { return m }
        // un pigmento gia' andato via non se ne va due volte: si guarda e basta
        let eventi = sicuri(q, frase: frase, soloCamera: soloCamera || q?.diventa != nil, tutta: s.map { Self.tutte.contains($0.costruttore + "." + o.parte) } ?? false, di: s)
        let e = eventi.first { !(prima?.parte == parte && prima?.evento == $0) } ?? eventi.first ?? "avvicina"
        let nome = o.parte == "insieme" ? s.flatMap { catalogo.costruttori[$0.costruttore]?.dice } ?? o.parte : q.map { chiama($0, o.parte) } ?? o.parte
        let (a, b): (String, String) = switch e {
        case "avvicina": ("da lontano", "da vicino")
        case "allontana": ("da vicino", "da lontano")
        case "accende": ("come gli altri pezzi", "in evidenza")
        case "sorvola": ("da un lato", "dall'altro lato")
        default: ("prima", Self.nome(evento: e))
        }
        // l'aggancio e' la parola che nomina la cosa; se resta l'immagine di prima, l'inizio della frase
        let parola = !o.parola.isEmpty && ParolaForte.buona(o.parola) ? o.parola : ParolaForte.scegli(frase, parti: o.parte.split(whereSeparator: { "._".contains($0) }).map(String.init), azioni: catalogo.eventi[e]?.parole ?? []) ?? ControlloScena.taglia(frase).last ?? ""
        return .init(parola: parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»")), parte: parte, evento: e, argomenti: q.flatMap { argomenti($0, e, frase: frase, di: s) } ?? [:], prima: String("\(nome), \(a)".prefix(80)), dopo: String("\(nome), \(b)".prefix(80)), vista: [Self.pianoPer(e)])
    }
}
