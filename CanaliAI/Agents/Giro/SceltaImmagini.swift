import Foundation

// Atti e immagini si decidono DOPO le frasi, e li decide il codice: parola d'aggancio presa dalla frase, soggetti ed eventi dal catalogo.
// Il modello risponde solo con un numero, e solo dove le possibilita' sono piu' d'una. Se niente c'entra resta l'immagine di prima: mai una che non c'entra.
extension Giro {
    /// Una cosa che si puo' far vedere mentre si dice la frase. `sicura`: la nomina la frase ed e' un soggetto della domanda.
    struct Opzione: Hashable, Sendable { var nome: String, parte: String, parola: String, punti: Int, sicura: Bool, dice: String }

    /// I soggetti di questo video: quelli della domanda, poi delle voci lette, poi quelli nominati da almeno due frasi. Al massimo quattro (contratto).
    func soggettiVideo(_ l: Lavoro, _ frasi: [FraseDetta]) -> (sog: Compilatore.Soggetti, domanda: Set<String>) {
        let usate = Set(frasi.flatMap(\.citate)), titoli = Set((l.schede ?? []).filter { usate.contains($0.id) }.map(\.titolo)).sorted()
        let a = Array(catalogo.adatti(l.domanda).prefix(3)), b = catalogo.adatti(titoli.joined(separator: " "))
        var conta: [String: Int] = [:]
        for f in frasi { for n in catalogo.adatti(f.testo) { conta[n, default: 0] += 1 } }
        let c = conta.filter { $0.value >= 2 }.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        let nomi = Array((a + b + c).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(4))
        return (Compilatore(catalogo, controllo: controllo).predefiniti(nomi, testo: ([l.domanda] + frasi.map(\.testo)).joined(separator: " ")), Set(a))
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
            func altrui(_ w: String) -> Bool { sog.contains { $0.nome != n && $0.sog.costruttore != s.costruttore && Catalogo.nomina($0.sog.costruttore, pulita(w)) } }
            for p in catalogo.parti(s) {
                guard let q = catalogo.parte(s, p), !comp.sicuri(q, frase: frase).isEmpty else { continue }
                if p == "insieme" { if let w = intero.first(where: { !altrui($0) }) { out.append(.init(nome: n, parte: p, parola: w, punti: 2, sicura: domanda.contains(n), dice: c.dice)) }; continue }
                // "la luce rossa" non parla dei globuli rossi: di un nome in due parole conta la prima, l'aggettivo da solo no
                let cosa = p.split(separator: "_").first.map(String.init) ?? p, nome = p.contains("_") && trova([cosa]).isEmpty
                let suoi = nome ? [] : trova(p.split(whereSeparator: { "._".contains($0) }).map(String.init)), detti = nome ? [] : trova(ScriptParser.content(q.dice).filter { $0.count >= 5 && !vuota($0) })
                // "il nucleo di Edinger-Westphal" non e' quello della cellula: un pezzo vale se il suo soggetto e' della domanda o lo nomina la frase
                guard let w = suoi.first ?? detti.first, domanda.contains(n) || !intero.isEmpty else { continue }
                if altrui(w) { continue }
                out.append(.init(nome: n, parte: p, parola: w, punti: Set(suoi).count * 3 + Set(detti).count, sicura: domanda.contains(n), dice: comp.chiama(q, p) + " (" + c.dice + ")"))
            }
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
            let raw = try await chiedi("Immagini", MetodoFrasi.immaginiSystem, "Domanda del video: \(l.domanda)\n\n" + dubbie.map { i in
                "F\(i + 1)) \(frasi[i].testo)\n" + tutte[i].enumerated().map { "   \($0 + 1) = \($1.dice)" }.joined(separator: "\n") }.joined(separator: "\n"), MetodoFrasi.immagini)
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

    /// Quante frasi per atto, da 3 a 6 atti di al massimo 3 frasi: si preferisce cominciare un atto dove c'e' un'immagine nuova.
    static func atti(_ haImmagine: [Bool]) -> [Int] {
        let n = haImmagine.count
        var meglio: (costo: Int, tagli: [Int])?
        func prova(_ fatti: [Int], _ da: Int, _ costo: Int) {
            if da == n { if (3...6).contains(fatti.count) { let c = costo + abs(fatti.count * 2 - n); if meglio == nil || c < meglio!.costo { meglio = (c, fatti) } }; return }
            if fatti.count == 6 { return }
            for k in 1...3 where da + k <= n { prova(fatti + [k], da + k, costo + (da > 0 && !haImmagine[da] ? 3 : 0) + (k == 2 ? 0 : 1)) }
        }
        prova([], 0, 0)
        return meglio?.tagli ?? []
    }

    /// Frasi controllate -> scena.json, nello stesso formato di prima.
    func immagini(_ l: inout Lavoro) async throws {
        let F = l.frasi ?? [], comp = Compilatore(catalogo, controllo: controllo), (sog, domanda) = soggettiVideo(l, F)
        guard !sog.isEmpty else { throw ErroreGiro.nonSo(catalogo.nonSo(cosa(l.domanda))) }
        var scelte = try await scegliImmagini(l, F, sog, domanda: domanda)
        let sue = scelte.filter { !$0.isEmpty }.count
        guard sue >= max(2, (F.count + 2) / 3) else { throw ErroreGiro.nonSo("Di questa spiegazione so far vedere in 3D solo \(sue) frasi su \(F.count): non ci metto immagini che non c'entrano. " + catalogo.nonSo(cosa(l.domanda))) }
        l.senzaImmagine = scelte.indices.filter { scelte[$0].isEmpty }.map { "F\($0 + 1)" }
        // si comincia sempre con qualcosa: il soggetto del video
        if scelte[0].isEmpty, let p = scelte.first(where: { !$0.isEmpty })?[0] {
            var o = p
            if let s = sog.first(where: { $0.nome == p.nome }), catalogo.parte(s.sog, "insieme") != nil { o.parte = "insieme" }
            o.parola = ""; scelte[0] = [o]
        }
        let tagli = Self.atti(scelte.map { !$0.isEmpty })
        guard !tagli.isEmpty else { throw ErroreGiro.nonRiuscito("Restano solo \(F.count) frasi sicure: sono poche per un video. Prova una domanda piu' ricca.") }

        let veri = sog.map { (nome: $0.nome, costruttore: String?.some($0.sog.costruttore), parametri: [String: String]()) }
        var righe: [RigaCopione] = [], schede = l.schede ?? [], ultima: RigaCopione.Immagine?, i = 0
        for k in tagli {
            let causa = F[i..<(i + k)].map(\.testo).first { !$0.hasSuffix("?") } ?? F[i].testo
            righe.append(.init(testo: "A", tipo: .atto(.init(causa: String(causa.prefix(160)), soggetti: veri))))
            for j in i..<(i + k) {
                let f = F[j], n = LettoreFatti.numeri(f.testo, citate: f.citate, schede: schede, domanda: l.domanda)
                schede += n
                righe.append(.init(testo: "F\(j + 1)", tipo: .frase(testo: f.testo, fatti: f.citate + (n + schede).filter { x in x.valore != nil && (n.contains(x) || (x.da ?? []).contains(where: f.citate.contains)) }.map(\.id).reduce(into: []) { if !$0.contains($1) { $0.append($1) } })))
                var mie = scelte[j].map { comp.semplice($0, frase: f.testo, sog, dopo: ultima) }
                // un atto comincia con un'immagine: se la frase non ne ha una sua si resta su quella di prima, muovendo solo la camera
                if mie.isEmpty, j == i, let u = ultima, let (n, r) = Self.spezza(u.parte), let s = sog.first(where: { $0.nome == n })?.sog { 
                    // se quella parte non si puo' inquadrare da sola, si inquadra tutto il soggetto
                    let r = comp.sicuri(catalogo.parte(s, r), frase: "", soloCamera: true).isEmpty ? "insieme" : r
                    mie = [comp.semplice(.init(nome: n, parte: r, parola: "", punti: 0, sicura: false, dice: ""), frase: f.testo, sog, dopo: u, soloCamera: true)]
                }
                for m in mie { righe.append(.init(testo: "I", tipo: .immagine(m))); ultima = m }
            }
            i += k
        }
        let e = comp.compila(righe, soggetti: Dictionary(uniqueKeysWithValues: sog.map { ($0.nome, $0.sog) }), .init(id: l.id, seme: l.seme, domanda: l.domanda, risposta: F.last?.testo ?? ""), schede: schede)
        guard let s = e.scena, e.bloccanti.isEmpty else { throw ErroreGiro.nonRiuscito("Non sono riuscito a mettere le immagini: " + (e.bloccanti.first?.errore.messaggio ?? "scena vuota") + ".") }
        l.schede = schede; l.scena = s; l.citate = e.citate
        l.dubbi = Dictionary(uniqueKeysWithValues: F.enumerated().compactMap { k, f in f.dubbio.map { ("F\(k + 1)", $0) } })
        l.note += e.note
        await log("Immagini", s.immagini.map { "\($0.id) \"\($0.parola)\" \($0.parte) \($0.evento)" }.joined(separator: "; ") + ((l.senzaImmagine ?? []).isEmpty ? "" : ". Senza un soggetto adatto, resta l'immagine di prima: " + l.senzaImmagine!.joined(separator: ", ")))
    }
    private static func spezza(_ p: String) -> (String, String)? { p.firstIndex(of: ".").map { (String(p[..<$0]), String(p[p.index(after: $0)...])) } }
}

extension Compilatore {
    /// Parti che coprono tutto il soggetto: "accenderle" tinge ogni cosa di colore (un dito arancione mentre si parla di abbronzatura) e non indica niente. Si guardano e basta.
    static let tutte: Set<String> = ["superficie_che_si_increspa.pelle", "foglia.superficie", "terra.superficie", "liquido.acqua", "bolla.bolla", "batterio.corpo", "prisma.vetro"]
    /// Gli eventi che si possono far vedere senza dire niente di piu' della frase. Vuoto = questa parte non si puo' mostrare qui.
    /// `tutta`: la parte e' tutto quello che si vede.
    func sicuri(_ q: Catalogo.Parte?, frase: String, soloCamera: Bool = false, tutta: Bool = false) -> [String] {
        let w = ScriptParser.content(frase), nega = ScriptParser.words(frase).contains { ["non", "senza", "mai", "invece"].contains($0) }
        func puo(_ e: String) -> Bool { q?.eventi[e].map { !$0.values.contains(where: \.obbligatorio) } ?? false }
        // un verbo negato, o un evento che vuole altri dati, non si mostra: farebbe vedere il contrario o una cosa inventata
        let detti = soloCamera || nega ? [] : (q?.eventi.keys.sorted() ?? []).filter { e in catalogo.eventi[e]?.tipo == "stato" && w.contains { Catalogo.nomina(ScriptParser.fold(e), $0) } }
        return (detti + (soloCamera || tutta ? [] : ["accende"]) + ["avvicina", "allontana", "sorvola"]).filter(puo)
    }
    /// La frase dice un colore ("diventano rosse") e il soggetto lo sa prendere: si vede succedere, non basta accendere la parte.
    private func cambiaColore(_ o: Giro.Opzione, _ s: Scena.Soggetto, frase: String) -> RigaCopione.Immagine? {
        let w = ScriptParser.fold(frase).split(whereSeparator: { !$0.isLetter }).map(String.init), nega = w.contains { ["non", "senza", "mai", "invece"].contains($0) }
        guard !nega, !o.parola.isEmpty else { return nil }
        for p in catalogo.parti(s).sorted() {
            guard let q = catalogo.parte(s, p), let v = q.eventi["trasforma"]?["colore"]?.valori, case let c = v.filter({ x in w.contains { $0.count > 3 && $0.count <= x.count + 1 && $0.hasPrefix(x.dropLast()) } }), c.count == 1 else { continue }
            return .init(parola: o.parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»")), parte: o.nome + "." + p, evento: "trasforma", argomenti: ["colore": c[0]],
                         prima: String("\(chiama(q, p)), del suo colore".prefix(80)), dopo: String("\(chiama(q, p)), di colore \(c[0])".prefix(80)), vista: [Self.pianoPer("trasforma")])
        }
        return nil
    }
    /// Un'immagine semplice e sicura: l'evento che la frase dice, se quella parte lo sa fare, se no si accende o si guarda da vicino. Mai due volte di fila la stessa.
    func semplice(_ o: Giro.Opzione, frase: String, _ sog: Soggetti, dopo prima: RigaCopione.Immagine?, soloCamera: Bool = false) -> RigaCopione.Immagine {
        let parte = o.nome + "." + o.parte, s = sog.first { $0.nome == o.nome }?.sog, q = s.flatMap { catalogo.parte($0, o.parte) }
        if !soloCamera, let s, let m = cambiaColore(o, s, frase: frase) { return m }
        let eventi = sicuri(q, frase: frase, soloCamera: soloCamera, tutta: s.map { Self.tutte.contains($0.costruttore + "." + o.parte) } ?? false)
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
        let parole = ControlloScena.taglia(frase), parola = o.parola.isEmpty ? parole.first { !ScriptParser.content($0).isEmpty } ?? parole.first ?? "" : o.parola
        return .init(parola: parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»")), parte: parte, evento: e, argomenti: [:], prima: String("\(nome), \(a)".prefix(80)), dopo: String("\(nome), \(b)".prefix(80)), vista: [Self.pianoPer(e)])
    }
}
