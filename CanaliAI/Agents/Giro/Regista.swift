import Foundation

/// Il regista: si vede quello che la voce sta dicendo? Prima lo controlla il codice (`daMontatore`), poi l'AI guarda ogni figura e quelle venute male si rifanno da sole.
/// Lei dice solo che cosa vede, il codice decide e sceglie la figura nuova, e la nuova resta solo se riguardandola il difetto non c'e' piu'.
extension Giro {
    /// Figure rifatte al massimo per video: ogni prova costa disegno e sguardo.
    static let rifatteMassime = 3

    // Misurato il 28/12 col 4B: se gli si dice la frase risponde "SI, c'entra" quasi sempre, anche davanti alla figura sbagliata, e legge la scritta invece di guardare.
    // Percio' guarda senza frase, con la fascia della scritta tagliata via (`senzaScritta`), e a confrontare e' il codice.
    static func registaPrompt() -> String {
        """
        Che cosa si vede? Non guardare le palline dello sfondo. Rispondi in 2 righe:
        VEDO: il nome dell'oggetto grande al centro, una o due parole
        QUANTI: quante volte si vede quell'oggetto, un numero. 0 se non c'e' nessun oggetto
        """
    }
    /// La seconda domanda, solo quando la prima risposta non nomina la figura: un numero fra quelle del video. Senza dirle qual e' quella giusta.
    static func sceltaPrompt(_ nomi: [String]) -> String {
        "Quale di queste cose si vede nell'immagine?\n" + nomi.enumerated().map { "\($0 + 1) = \($1)" }.joined(separator: "\n") + "\n\(nomi.count + 1) = nessuna di queste\nRispondi solo col numero."
    }
    /// La parte di figura che si guarda: sotto la scritta.
    static let senzaScritta = [0, 0.265, 1, 1]

    /// Che cosa dovrebbe esserci in un'immagine. `parole`: i nomi che vanno bene, anche di un pezzo; `scelte`: le figure del video, `giusta` = la sua. Uno schema non ha un nome da riconoscere: scelte vuote.
    struct Attesa: Hashable, Sendable { var nome: String, parole: [String], scelte: [String], giusta: Int }
    enum Sguardo1: Hashable, Sendable { case bene, dubbio, male(String) }

    func attesa(_ l: Lavoro, _ id: String) -> Attesa? {
        guard let s = l.scena, let f = s.frasi.first(where: { $0.immagini.contains { $0.id == id } }), let m = f.immagini.first(where: { $0.id == id }), let v = s.soggetti[String(m.parte.prefix { $0 != "." })] else { return nil }
        let C = catalogo.con(l.creati)
        guard let c = C.creati?[v.costruttore], c.cosa else { return .init(nome: "schema", parole: ScriptParser.content(f.testo + " " + m.dopo), scelte: [], giusta: 0) }
        let r = Self.famiglia(v.costruttore), base = C.creati?[r] ?? c
        var nomi = [base.nome]
        for x in s.soggetti.values.map(\.costruttore).sorted() { if let k = C.creati?[Self.famiglia(x)], k.cosa, !nomi.contains(k.nome) { nomi.append(k.nome) } }
        nomi = Array(nomi.prefix(5)).sorted()
        return .init(nome: base.nome, parole: base.parole + ScriptParser.content(base.nome) + (base.parti + c.parti).flatMap { ScriptParser.content($0.dice) + $0.parole }, scelte: nomi, giusta: (nomi.firstIndex(of: base.nome) ?? 0) + 1)
    }
    private static func riga(_ capo: String, _ raw: String) -> String {
        guard let r = raw.range(of: capo + #"\s*:"#, options: [.regularExpression, .caseInsensitive]) else { return "" }
        return raw[r.upperBound...].split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " *.")) } ?? ""
    }
    /// Quello che ha visto senza sapere niente. Il codice boccia solo quello che si conta: niente, due volte la stessa cosa, i cubetti di uno schema. Un nome diverso e' un dubbio, e serve la seconda domanda.
    static func primoSguardo(_ raw: String, _ a: Attesa) -> Sguardo1 {
        let vedo = riga("VEDO", raw), f = ScriptParser.words(vedo), n = riga("QUANTI", raw).split { !$0.isNumber }.first.flatMap { Int($0) }
        guard !f.isEmpty else { return .bene }          // non ha risposto: nel dubbio resta
        func dice(_ P: [String]) -> Bool { P.contains { p in ScriptParser.words(p).contains { x in x.count >= 3 && f.contains { Catalogo.nomina(x, $0) } } } }
        if n == 0 || ["niente", "nulla", "nessun", "nessuno", "nessuna", "vuoto"].contains(f[0]) { return a.scelte.isEmpty ? .male("non si vede niente") : .dubbio }
        // "due ali" e "due ruote" vanno bene; due piramidi no. Un nome gia' al plurale ne vuole tante
        let singolare = a.nome.split(separator: " ").first.map { !$0.hasSuffix("i") && !$0.hasSuffix("e") } ?? false
        if a.scelte.isEmpty {
            if f.contains(where: { $0.range(of: #"^(?:cub[oi]|cubett[oi]|blocc(?:o|hi)|blocchett[oi])$"#, options: .regularExpression) != nil }), !dice(a.parole) { return .male("al posto della cosa si vedono dei cubetti") }
            return .bene
        }
        if let n, n >= 2, n <= 3, singolare, dice([a.nome]) { return .male("si vede \(n) volte: \(vedo.prefix(60))") }
        if dice(a.parole) { return .bene }
        // "un triangolo", "una striscia": non sa dare un nome, e lo dice anche di una rampa e di una lastra fatte bene. Resta
        return f.contains { $0.range(of: #"^(?:triangol|quadrat|rettangol|cerchi|strisc|barr|line|form|oggett|figur)[a-z]*$"#, options: .regularExpression) != nil } ? .bene : .dubbio
    }
    /// La seconda risposta. nil = l'ha riconosciuta, o non si capisce che cosa dice.
    static func secondoSguardo(_ raw: String, _ a: Attesa) -> String? {
        guard let n = raw.split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }), (1...(a.scelte.count + 1)).contains(n), n != a.giusta else { return nil }
        return "non si riconosce: \(a.nome)" + (n <= a.scelte.count ? ", sembra \(a.scelte[n - 1])" : "")
    }

    /// Quelle da riguardare: schemi e oggetti inventati per questo video. Le figure pronte sono gia' provate e su quelle l'AI trova difetti che non ci sono.
    static func daRiguardare(_ s: Scena) -> [String] {
        s.immagini.filter { m in s.soggetti[String(m.parte.prefix { $0 != "." })].map { $0.costruttore.hasPrefix("creato_") && $0.costruttore != SoggettoCreato.chiaveDisegno } ?? false }.map(\.id)
    }

    /// Un'altra figura per la frase di questa: prima il soggetto vero del video visto da vicino, poi un altro piano della stessa o un'altra figura che la frase nomina. Mai una gia' provata.
    func altraFigura(_ l: Lavoro, _ id: String, giro: Int) -> Lavoro? {
        guard let s0 = l.scena, let k = s0.frasi.firstIndex(where: { f in f.immagini.contains { $0.id == id } }), let i = s0.frasi[k].immagini.firstIndex(where: { $0.id == id }) else { return nil }
        let ora = s0.frasi[k].immagini[i], comp = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true)
        var prove: [Scena.Immagine] = []
        if SchemaVideo.suo(ora.parte) {
            let vere = s0.frasi.enumerated().sorted { abs($0.offset - k) < abs($1.offset - k) }.flatMap { $0.element.immagini }.filter { v in !SchemaVideo.suo(v.parte) && s0.soggetti[String(v.parte.prefix { $0 != "." })]?.costruttore != SoggettoCreato.chiaveDisegno }
            var viste = Set<String>()
            for v in vere where viste.insert(v.parte).inserted {
                var m = v
                m.evento = "avvicina"; m.argomenti = [:]; m.etichette = []; m.misura = nil; m.insieme = []; m.volta = 1; m.parola = ora.parola; m.taglio = ora.taglio
                prove.append(m)
            }
        } else {
            for p in ["intero", "medio", "sezione", "macro"] where p != ora.vista.piano && comp.piani(s0, id).contains(p) { var m = ora; m.vista.piano = p; prove.append(m) }
            // gia' intera e non si riconosce: allontanarsi non serve. Prima un'altra figura del video che la frase nomina, anche per un pezzo ("dentro il torace i muscoli": l'ape)
            let F = FraseLetta(s0.frasi[k].testo), mia = Self.famiglia(s0.soggetti[String(ora.parte.prefix { $0 != "." })]?.costruttore ?? "")
            var altre: [Scena.Immagine] = [], viste = Set<String>()
            for v in s0.frasi.enumerated().sorted(by: { abs($0.offset - k) < abs($1.offset - k) }).flatMap({ $0.element.immagini }) where viste.insert(v.parte).inserted && v.misura == nil {
                guard let x = s0.soggetti[String(v.parte.prefix { $0 != "." })], let c = catalogo.con(l.creati).creati?[x.costruttore], c.cosa, Self.famiglia(x.costruttore) != mia else { continue }
                let pezzo = c.parti.first { v.parte.hasSuffix("." + $0.id) }
                guard let i = F.dove((pezzo.map(\.parole) ?? c.parole + c.parti.flatMap(\.parole)).filter { !Self.larghi.contains($0) }).first(where: F.vera), case let g = F.aggancio(i), ParolaForte.buona(g.parola) else { continue }
                var m = v
                m.evento = "avvicina"; m.argomenti = [:]; m.etichette = []; m.nascondi = []; m.insieme = []; m.parola = g.parola; m.volta = g.volta
                altre.append(m)
            }
            prove = ora.vista.piano == "intero" ? altre + prove : prove + altre
        }
        var buone: [Lavoro] = []
        for m in prove where buone.count <= giro {
            var s = s0
            for a in s.atti.indices { for j in s.atti[a].frasi.indices where s.atti[a].frasi[j].id == s0.frasi[k].id { s.atti[a].frasi[j].immagini[i] = m } }
            s.rinumera()
            if case .success(let y) = comp.verificata(s), y != s0 { var x = l; x.scena = y; buone.append(x) }
        }
        return giro < buone.count ? buone[giro] : nil
    }
}

// MARK: - Senza AI

/// Quello che un montatore vede leggendo la scena, senza aprire le immagini: la voce nomina una cosa che nel video c'e' gia' e se ne vede un'altra; la stessa inquadratura tre volte di fila.
/// Nel dubbio l'immagine resta: qui si tocca solo quello che le parole della frase dicono con chiarezza.
extension Giro {
    /// Una figura che questo video ha gia', coi nomi che la dicono da soli.
    struct FiguraPronta: Hashable, Sendable { var nome: String, sog: Scena.Soggetto, famiglia: String, nomi: [String], dice: String }

    /// Le parole di una frase, ognuna col pezzo di testo da cui viene: le immagini si agganciano ai pezzi.
    struct FraseLetta {
        let pezzi: [String], w: [String], di: [Int], testo: String
        init(_ t: String) {
            testo = t; pezzi = ControlloScena.taglia(t)
            var a: [String] = [], b: [Int] = []
            for (i, p) in pezzi.enumerated() { for x in ScriptParser.words(p) { a.append(x); b.append(i) } }
            w = a; di = b
        }
        /// Dove dice quel nome. Un nome di piu' parole vale solo tutto intero.
        func dove(_ nomi: [String]) -> [Int] {
            let N = nomi.map { ScriptParser.words($0) }.filter { !$0.isEmpty }
            return w.indices.filter { i in N.contains { n in i + n.count <= w.count && n.indices.allSatisfy { n[$0].count < 3 ? n[$0] == w[i + $0] : Catalogo.nomina(n[$0], w[i + $0]) } } }
        }
        /// La nomina davvero? "Senza ruote", "piu' di un'automobile", "come una nave", "fatta di pietra" non chiedono di vedere quella cosa.
        func vera(_ i: Int) -> Bool {
            guard Catalogo.affermate(testo, [i]) == [i] else { return false }
            let p = Array(w[max(0, i - 4)..<i])
            if p.contains(where: { ["senza", "quanto", "quanta", "quanti", "quante", "tranne", "sembra", "sembrano", "simile", "simili"].contains($0) }) { return false }
            if let k = p.lastIndex(of: "come"), i - p.count + k > 0 { return false }
            guard let k = p.lastIndex(where: { ["di", "del", "dello", "della", "dell", "dei", "degli", "delle", "d"].contains($0) }), k > 0 else { return true }
            return p[k - 1].range(of: #"^(?:piu|meno|fatt[oaie]|pien[oaie]|compost[oaie]|format[oaie]|copert[oaie]|ricopert[oaie]|rivestit[oaie]|tipo|forma|specie|sorta)$"#, options: .regularExpression) == nil
        }
        /// Si parla proprio di quella cosa, e non di un posto o di un materiale: "a terra", "sotto terra", "di ferro", "in mare" sono modi di dire, senza articolo. Con l'articolo ("sulla Terra", "il ferro") e' lei.
        func nominata(_ i: Int) -> Bool { vera(i) && !(i > 0 && ["a", "d", "di", "da", "in", "per", "sotto", "sopra", "su", "con", "verso", "contro", "raso"].contains(w[i - 1])) }
        /// Fa lei la cosa? Niente preposizione davanti: "le slitte portano" si', "con le slitte" no.
        func soggetto(_ i: Int) -> Bool { !w[max(0, i - 2)..<i].contains { Self.preposizioni.contains($0) } }
        /// "Le ali dell'ape": le ali sono dell'ape, non dell'altra cosa che ha le ali.
        func sue(_ i: Int, _ j: Int) -> Bool { j > i && j - i <= 3 && w[(i + 1)..<j].contains { $0.hasPrefix("de") || $0 == "di" || $0 == "d" } }
        private static let preposizioni = Set("di del dello della dell dei degli delle d a al allo alla all ai agli alle da dal dallo dalla dall dai dagli dalle in nel nello nella nell nei negli nelle su sul sullo sulla sull sui sugli sulle con col coi per tra fra senza verso dentro sopra sotto".split(separator: " ").map(String.init))
        /// La parola d'aggancio di quel posto, e quale delle uguali e'.
        func aggancio(_ i: Int) -> (parola: String, volta: Int) {
            let k = di[i], n = ControlloScena.norma(pezzi[k])
            return (pezzi[k].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), pezzi[...k].filter { ControlloScena.norma($0) == n }.count)
        }
        /// Il posto a cui e' agganciata un'immagine.
        func posto(_ m: Scena.Immagine) -> Int {
            let q = pezzi.indices.filter { ControlloScena.norma(pezzi[$0]) == ControlloScena.norma(m.parola) }
            guard !q.isEmpty else { return 0 }
            let k = q[min(max(0, m.volta - 1), q.count - 1)]
            return di.firstIndex { $0 >= k } ?? 0
        }
    }

    /// Lo spaccato e la figura intera sono la stessa cosa.
    private static func famiglia(_ costruttore: String) -> String { costruttore.hasPrefix("creato_") && costruttore.hasSuffix("_dentro") ? String(costruttore.dropLast(7)) : costruttore }
    private static func diParole(_ costruttore: String) -> Bool { [SoggettoCreato.chiaveSchema, SoggettoCreato.chiaveDisegno].contains(costruttore) }
    /// Nomi troppo larghi per dire da soli che si parla proprio di quella figura.
    private static let larghi: Set<String> = Catalogo.vaghe.union(["alto", "alta", "basso", "bassa", "dentro", "fuori", "centro", "fondo", "lato", "parte", "parti", "cosa", "cose", "forma", "acqua", "aria", "insieme", "grande", "piccolo", "piccola", "vecchio", "nuovo", "antico"])

    /// Le figure gia' nel video, prima quelle in scena; poi quelle create per lui e rimaste fuori.
    func figurePronte(_ l: Lavoro) -> [FiguraPronta] {
        guard let s = l.scena else { return [] }
        let C = catalogo.con(l.creati)
        func una(_ n: String, _ x: Scena.Soggetto) -> FiguraPronta? {
            guard !Self.diParole(x.costruttore), !x.costruttore.hasSuffix("_dentro"), let c = C.costruttori[x.costruttore] else { return nil }
            var nomi = c.parole
            if let k = C.creati?[x.costruttore] {
                // "casa di legno": la dice "casa", non "legno"
                let suo = ScriptParser.words(k.nome), delNome = Set(suo.dropFirst(suo.firstIndex { !ScriptParser.content($0).isEmpty && !Self.larghi.contains($0) }.map { $0 + 1 } ?? suo.count))
                nomi = [k.nome] + k.parole.filter { !delNome.contains(ScriptParser.fold($0)) }
            }
            nomi = nomi.map { ScriptParser.fold($0) }.filter { $0.count >= 3 && !Self.larghi.contains($0) && !ScriptParser.content($0).isEmpty }
            return nomi.isEmpty ? nil : .init(nome: n, sog: x, famiglia: Self.famiglia(x.costruttore), nomi: nomi, dice: c.dice)
        }
        let dentro = s.soggetti.sorted { $0.key < $1.key }.compactMap { una($0.key, $0.value) }
        return dentro + (l.creati ?? [:]).sorted { $0.key < $1.key }.filter { k, c in c.cosa && s.soggetti[k] == nil && !s.soggetti.values.contains { $0.costruttore == k } }.compactMap { una($0.key, .init(costruttore: $0.key, parametri: [:])) }
    }
    /// Le figure che la frase nomina e non fa vedere, nell'ordine in cui le dice.
    private func nominate(_ F: FraseLetta, _ P: [FiguraPronta], tranne viste: Set<String>) -> [(figura: FiguraPronta, i: Int)] {
        P.compactMap { p in viste.contains(p.famiglia) ? nil : F.dove(p.nomi).first(where: F.vera).map { (p, $0) } }.sorted { $0.1 < $1.1 }
    }

    /// Le immagini da cambiare, una volta per frase: `gia` = le frasi gia' guardate, che da allora puo' aver cambiato la persona. nil = va tutto bene.
    func daMontatore(_ l0: Lavoro, gia: Set<String> = []) -> (lavoro: Lavoro, perche: [(frase: String, motivo: String)])? {
        guard let inizio = l0.scena else { return nil }
        let C = catalogo.con(l0.creati), comp = Compilatore(C, controllo: ControlloScena(catalogo: C, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l0.tuo == true)
        let P = figurePronte(l0)
        var l = l0, s = inizio, perche: [(String, String)] = []
        func costruttore(_ m: Scena.Immagine) -> String { s.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore ?? "" }
        func camera(_ e: String) -> Bool { C.eventi[e]?.tipo == "camera" }
        func libera(_ f: Scena.Frase) -> Bool { !gia.contains(f.testo) && l0.mie?.contains(f.id) != true && !f.immagini.isEmpty && !f.immagini.contains { Self.diParole(costruttore($0)) || $0.misura != nil } }
        /// La scena con quelle immagini in quella frase, se passa i controlli. Chi non serve piu' a nessuno esce, cosi' un altro puo' entrare.
        func metti(_ nuove: [Scena.Immagine], _ id: String, _ p: FiguraPronta?) -> Scena? {
            var x = s
            for a in x.atti.indices { for i in x.atti[a].frasi.indices where x.atti[a].frasi[i].id == id { x.atti[a].frasi[i].immagini = nuove } }
            if let p {
                x.soggetti[p.nome] = p.sog
                func usa(_ y: Scena, _ k: String) -> Bool { y.immagini.contains { m in ([m.parte] + m.nascondi + m.insieme.map(\.parte) + m.etichette.map(\.ancora) + [m.misura?.quale ?? ""]).contains { $0.hasPrefix(k + ".") } } || y.atti.contains { $0.stato[k] != nil } }
                for k in x.soggetti.keys where usa(s, k) && !usa(x, k) { x.soggetti[k] = nil }
                x.creati = C.creati(usati: x.soggetti)
            }
            x.rinumera()
            guard case .success(let y) = comp.verificata(x) else { return nil }
            return y
        }
        func chiave(_ m: Scena.Immagine) -> String { m.parte + "|" + m.vista.piano + "|" + m.evento }
        /// Quella figura al posto di `m`, agganciata alla parola che la nomina: prima intera, ma mai uguale alle immagini accanto.
        func ritratti(_ p: FiguraPronta, _ F: FraseLetta, _ i: Int, al posto: Scena.Immagine, vicine: [Scena.Immagine]) -> [Scena.Immagine] {
            guard let c = C.costruttori[p.sog.costruttore], let parte = (["insieme"] + (c.giro ?? [])).first(where: { C.parte(p.sog, $0)?.eventi["avvicina"] != nil }) else { return [] }
            let k = F.aggancio(i), luoghi = C.ambienti(p.sog)
            guard ParolaForte.buona(k.parola) else { return [] }
            return ["intero", "medio", "macro"].filter(c.piani.contains).map { d in
                var m = posto
                m.parola = k.parola; m.volta = k.volta; m.parte = p.nome + "." + parte; m.evento = "avvicina"; m.argomenti = [:]; m.nascondi = []; m.insieme = []; m.misura = nil
                m.etichette = []; m.durata = nil
                m.prima = String("\(p.dice), da lontano".prefix(80)); m.dopo = String("si vede \(p.dice)".prefix(80))
                m.vista = .init(piano: d, ambiente: luoghi.contains(m.vista.ambiente) ? m.vista.ambiente : luoghi.first ?? "vuoto", lato: "tre_quarti", mossa: "entra")
                return m
            }.filter { m in !vicine.contains { chiave($0) == chiave(m) } }
        }
        func accanto(_ id: String) -> [Scena.Immagine] { let M = s.immagini; return M.firstIndex { $0.id == id }.map { i in [i - 1, i + 1].filter(M.indices.contains).map { M[$0] } } ?? [] }

        // 1. la frase nomina una cosa che c'e', e se ne vede un'altra
        for f0 in inizio.frasi where libera(f0) && P.count > 1 {
            guard let f = s.frasi.first(where: { $0.id == f0.id }) else { continue }
            let F = FraseLetta(f.testo), viste = Set(f.immagini.map { Self.famiglia(costruttore($0)) }), N = nominate(F, P, tranne: viste)
            guard let (p, i) = N.first else { continue }
            /// Quella che si vede c'entra: la nomina la frase, per nome o per un suo pezzo, oppure succede quello che la frase dice e non lo fa la cosa nominata.
            func centra(_ m: Scena.Immagine) -> Bool {
                let n = String(m.parte.prefix { $0 != "." })
                guard let v = s.soggetti[n], let c = C.costruttori[v.costruttore] else { return true }
                let r = Self.famiglia(v.costruttore), base = C.costruttori[r] ?? c
                if !F.dove(c.parole + base.parole).isEmpty { return true }
                let pezzi = [c, base].flatMap { $0.parti.flatMap { k, q in k == "insieme" ? [] : k.split(whereSeparator: { "._".contains($0) }).map(String.init) + (q.parole ?? []) } }.filter { $0.count >= 3 }
                if F.dove(pezzi).contains(where: { !F.sue($0, i) }) { return true }
                if case let q = C.parte(v, String(m.parte.dropFirst(n.count + 1))), F.dove(ScriptParser.content(q?.dice ?? "").filter { $0.count >= 4 && !Self.larghi.contains($0) }).contains(where: { !F.sue($0, i) }) { return true }
                return C.spiega(evento: m.evento) && !(F.soggetto(i) && i < (C.quando(m.evento, in: f.testo) ?? F.posto(m)))
            }
            var M = f.immagini, quale: Int?
            if !M.contains(where: centra) {
                // nessuna c'entra: cambia quella che si vede quando la voce dice il nome
                quale = M.indices.last { F.posto(M[$0]) <= i } ?? 0
            } else if M.count > 1, viste.count == 1, M.contains(where: { C.spiega(evento: $0.evento) }), let k = M.indices.last(where: { camera(M[$0].evento) && M[$0].etichette.isEmpty }) {
                // due volte la stessa figura, e una e' solo la camera che si muove: li' ci sta l'altra cosa nominata
                quale = k
            }
            guard let k = quale else { continue }
            for m in ritratti(p, F, i, al: M[k], vicine: accanto(M[k].id)) {
                M[k] = m
                guard let y = metti(M.sorted { F.posto($0) < F.posto($1) }, f.id, p) else { continue }
                perche.append((f.id, "la voce dice \"\(m.parola)\" e si vedeva altro: ora si vede \(p.dice)")); s = y
                l.senzaImmagine?.removeAll { $0 == f.id }
                break
            }
        }

        // 2. tre o piu' volte di fila la stessa inquadratura: se ne cambia una si' e una no
        var da = 0
        while da < s.immagini.count {
            let M = s.immagini, fine = M[da...].firstIndex { chiave($0) != chiave(M[da]) } ?? M.count
            defer { da = fine }
            guard fine - da >= 3, !Self.diParole(costruttore(M[da])) else { continue }
            for q in stride(from: da + 1, to: fine, by: 2) {
                guard let f = s.frasi.first(where: { $0.immagini.contains { $0.id == M[q].id } }), libera(f), let k = f.immagini.firstIndex(where: { $0.id == M[q].id }) else { continue }
                let F = FraseLetta(f.testo), m = f.immagini[k], vicine = accanto(m.id), v = String(m.parte.prefix { $0 != "." })
                var prove: [(m: Scena.Immagine, p: FiguraPronta?)] = []
                if f.immagini.count == 1, camera(m.evento), let (p, i) = nominate(F, P, tranne: [Self.famiglia(costruttore(m))]).first { prove += ritratti(p, F, i, al: m, vicine: vicine).map { ($0, p) } }
                let sa = s.soggetti[v].flatMap { C.parte($0, String(m.parte.dropFirst(v.count + 1))) }?.eventi ?? [:]
                // un evento che spiega resta quello: cambia solo la distanza
                let altri = camera(m.evento) ? ["sorvola", "avvicina", "allontana"].filter { $0 != m.evento && sa[$0] != nil } + [m.evento] : [m.evento]
                for d in ["macro", "medio", "intero"].filter({ $0 != m.vista.piano && comp.piani(s, m.id).contains($0) }) + [m.vista.piano] { for e in altri where d != m.vista.piano || e != m.evento {
                    var x = m; x.vista.piano = d
                    if e != m.evento { x.evento = e; x.argomenti = [:]; x.vista.mossa = e == "allontana" ? "esce" : e == "sorvola" ? "scorre" : "entra" }
                    prove.append((x, nil))
                } }
                for x in prove where !vicine.contains(where: { chiave($0) == chiave(x.m) }) {
                    var N = f.immagini; N[k] = x.m
                    guard let y = metti(N, f.id, x.p) else { continue }
                    s = y; perche.append((f.id, "la stessa immagine per \(fine - da) volte di fila: " + (x.p.map { "ora si vede \($0.dice)" } ?? "cambiata l'inquadratura"))); break
                }
            }
        }
        guard !perche.isEmpty else { return nil }
        l.scena = s
        return (l, perche)
    }
}
