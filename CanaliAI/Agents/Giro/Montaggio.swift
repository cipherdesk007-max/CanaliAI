import Foundation

/// L'ultimo montaggio, senza AI: chi e' il soggetto del secondo fatto di una frase si vede quando la voce lo dice, e la stessa figura non resta inquadrata uguale per tante frasi.
extension Giro {
    /// "Le rampe vengono tolte e la piramide brilla": dove comincia il secondo fatto, e chi lo fa. nil = la frase ne dice uno solo.
    static func secondoFatto(_ frase: String) -> (chi: LettoreSchema.Nome, da: Int)? {
        let L = LettoreSchema(frase), f = L.f
        guard f.count > 4, !frase.hasSuffix("?") else { return nil }
        let ausiliari = LettoreSchema.ausiliari, legami: Set<String> = ["e", "ed", "ma", "mentre", "poi", "allora", "cosi", "o", "che", "perche", "quando", "se"]
        /// Fra questi due posti si dice che succede qualcosa. "blocco", "giro", "calo" sono nomi, non verbi.
        func succede(_ r: Range<Int>) -> Bool {
            r.contains { i in ausiliari.contains(f[i]) || L.fatti.contains(i) && !f[i].hasSuffix("o") || L.fatti.contains(i) && f[i].hasSuffix("no") || !L.nomi.contains { ($0.da...$0.a).contains(i) } && f[i].range(of: #"^\w{2,}(?:[ae]no|ono|isce|iscono|ava|eva|iva|avano|evano|ivano)$"#, options: .regularExpression) != nil }
        }
        func chiusa(_ i: Int) -> Bool { L.grezze[i].last.map { ",;:".contains($0) } == true }
        for n in L.nomi.reversed() where n.prep.isEmpty && !senzaForma(n.testa) {
            // subito dopo "e", "ma" o una virgola; e dopo il nome viene un verbo, non un'altra cosa dell'elenco
            guard n.da > 1, let prima = (0..<n.da).last(where: { !legami.contains(f[$0]) }), chiusa(prima) || (prima + 1..<n.da).contains(where: { ["e", "ed", "ma", "mentre"].contains(f[$0]) }), n.a + 1 < f.count, !chiusa(n.a) else { continue }
            let dopo = f[n.a + 1]
            // "le slitte e le rampe hanno alzato": un fatto solo, fatto da tutte e due
            guard succede(0..<prima + 1), !legami.contains(dopo), LettoreSchema.base[dopo] == nil || dopo == "e" else { continue }
            // "la piramide di Cheope brilla": il verbo sta piu' avanti
            return (n, n.da)
        }
        return nil
    }

    /// Le frasi con due fatti che fanno vedere solo il primo. Il secondo entra quando la voce lo nomina, con quello che la frase dice che gli succede; se non ci sta, la frase resta com'era.
    func secondiFatti(_ l0: Lavoro) -> (lavoro: Lavoro, frasi: [String])? {
        guard let inizio = l0.scena else { return nil }
        let C = catalogo.con(l0.creati), comp = Compilatore(C, controllo: ControlloScena(catalogo: C, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l0.tuo == true), P = figurePronte(l0)
        var s = inizio, fatte: [String] = []
        func casa(_ c: String) -> String { c.hasPrefix("creato_") && c.hasSuffix("_dentro") ? String(c.dropLast(7)) : c }
        func chi(_ m: Scena.Immagine) -> String { casa(s.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore ?? "") }
        for f in inizio.frasi where l0.mie?.contains(f.id) != true && !f.immagini.isEmpty && !f.immagini.contains(where: { SchemaVideo.suo($0.parte) || DisegnoVideo.suo($0.parte) || $0.misura != nil }) {
            guard let (n, da) = Self.secondoFatto(f.testo), let p = P.first(where: { p in p.nomi.contains { Catalogo.nomina($0, ScriptParser.fold(n.testa)) } }), let c = C.costruttori[p.sog.costruttore], let q = C.parte(p.sog, "insieme") else { continue }
            let F = FraseLetta(f.testo), pezzi = ControlloScena.taglia(f.testo)
            guard let i = F.w.indices.first(where: { F.di[$0] == n.h }), F.vera(i), case let k = F.aggancio(i), ParolaForte.buona(k.parola) else { continue }
            /// Quelle del primo fatto restano; quelle che partono col secondo e mostrano altro lasciano il posto.
            let prime = f.immagini.filter { F.di[F.posto($0)] < da }
            guard !f.immagini.contains(where: { chi($0) == p.famiglia && F.di[F.posto($0)] >= da }), prime.last.map({ chi($0) != p.famiglia }) ?? true, prime.count < 3, let modello = f.immagini.last else { continue }
            let detto = pezzi[da...].joined(separator: " "), nomi = p.nomi
            let eventi = (LettorePunta(detto).momenti([], figura: nomi).compactMap(\.evento) + comp.sicuri(q, frase: detto, di: p.sog).filter { C.spiega(evento: $0) && $0 != "trasforma" }).filter { q.eventi[$0] != nil && comp.argomenti(q, $0, frase: detto, di: p.sog) != nil }
            let camera = ["avvicina", "sorvola"].filter { q.eventi[$0] != nil }
            // l'ultima volta che si e' vista questa figura, prima di qui: non la stessa distanza e lo stesso lato
            let dove = s.frasi.firstIndex { $0.id == f.id } ?? 0, scorsa = s.frasi[..<dove].flatMap(\.immagini).last { chi($0) == p.famiglia }
            let distanze = ["intero", "medio"].filter { c.piani.contains($0) }.sorted { $0 != scorsa?.vista.piano && $1 == scorsa?.vista.piano }
            prova: for e in eventi.prefix(2) + camera {
                for d in distanze {
                    var m = modello
                    m.id = "I0"; m.parola = k.parola; m.volta = k.volta; m.parte = p.nome + ".insieme"; m.evento = e; m.nascondi = []; m.insieme = []; m.misura = nil; m.etichette = []; m.durata = nil; m.taglio = "frase"
                    m.argomenti = comp.argomenti(q, e, frase: detto, di: p.sog)?.mapValues { .testo($0) } ?? [:]
                    m.prima = String("prima: \(c.dice)".prefix(80)); m.dopo = String("\(c.dice): \(Self.nome(evento: e))".prefix(80))
                    let luoghi = C.ambienti(p.sog); m.vista = .init(piano: d, ambiente: luoghi.contains(m.vista.ambiente) ? m.vista.ambiente : luoghi.first ?? "vuoto", lato: scorsa?.vista.lato == "tre_quarti" ? "fianco" : "tre_quarti", mossa: "entra")
                    var x = s
                    for a in x.atti.indices { for j in x.atti[a].frasi.indices where x.atti[a].frasi[j].id == f.id { x.atti[a].frasi[j].immagini = prime + [m] } }
                    if x.soggetti[p.nome] == nil { guard x.soggetti.count < ControlloScena.soggetti else { continue }; x.soggetti[p.nome] = p.sog; x.creati = C.creati(usati: x.soggetti) }
                    x.rinumera()
                    if case .success(let y) = comp.verificata(x) { s = y; fatte.append(f.id); break prova }
                }
            }
        }
        guard !fatte.isEmpty else { return nil }
        var l = l0; l.scena = s
        return (l, fatte)
    }

    /// Da tre immagini in fila della stessa figura in su: nessuna ha la distanza e il lato di una delle due volte prima, e la distanza cambia ogni volta che si puo'. Quello che succede non si tocca: cambia solo da dove si guarda.
    func inquadrature(_ l0: Lavoro) -> (lavoro: Lavoro, cambi: Int)? {
        guard var s = l0.scena else { return nil }
        let C = catalogo.con(l0.creati), comp = Compilatore(C, controllo: ControlloScena(catalogo: C, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l0.tuo == true)
        /// La figura di cui si vede qualcosa: "tutte le molecole", "la griglia", "tutte le molecole" sono sempre lei.
        func parte(_ m: Scena.Immagine) -> String { SchemaVideo.suo(m.parte) || DisegnoVideo.suo(m.parte) ? "" : String(m.parte.prefix { $0 != "." }) }
        func vista(_ m: Scena.Immagine) -> String { m.parte + "|" + m.vista.piano + "|" + (m.vista.lato ?? "") }
        let mie = Set(s.frasi.filter { l0.mie?.contains($0.id) == true }.flatMap(\.immagini).map(\.id))
        var da = 0, cambi = 0
        while da < s.immagini.count {
            let M = s.immagini, fine = M[da...].firstIndex { parte($0) != parte(M[da]) || parte($0).isEmpty } ?? M.count
            defer { da = max(fine, da + 1) }
            guard fine - da >= 3 else { continue }
            for q in da + 1..<fine where !mie.contains(M[q].id) {
                let T = s.immagini, m = T[q], due = Array(T[da..<q].filter { $0.parte == m.parte }.suffix(2)), altre = due.map(vista)
                guard let prima = due.last else { continue }
                guard altre.contains(vista(m)) || m.vista.piano == prima.vista.piano, m.taglio != "no" else { continue }
                let piani = ["medio", "macro", "intero"].filter { comp.piani(s, m.id).contains($0) }, usati = due.map(\.vista.piano)
                let lati = ["fianco", "tre_quarti", "davanti", "alto"], latiUsati = due.map { $0.vista.lato ?? "" }
                // prima le distanze che non si sono appena viste, poi i lati
                let P = piani.filter { $0 != prima.vista.piano }.sorted { (usati.contains($0) ? 1 : 0, $0 == m.vista.piano ? 0 : 1) < (usati.contains($1) ? 1 : 0, $1 == m.vista.piano ? 0 : 1) } + [m.vista.piano]
                let S = ([m.vista.lato ?? ""] + lati).filter { !$0.isEmpty }.enumerated().sorted { (latiUsati.contains($0.element) ? 1 : 0, $0.offset) < (latiUsati.contains($1.element) ? 1 : 0, $1.offset) }.map(\.element)
                prova: for d in P { for lato in S where !altre.contains(m.parte + "|" + d + "|" + lato) {
                    var x = s
                    for a in x.atti.indices { for j in x.atti[a].frasi.indices { for i in x.atti[a].frasi[j].immagini.indices where x.atti[a].frasi[j].immagini[i].id == m.id { x.atti[a].frasi[j].immagini[i].vista.piano = d; x.atti[a].frasi[j].immagini[i].vista.lato = lato } } }
                    if case .success(let y) = comp.verificata(x), y.immagini.count == s.immagini.count { s = y; cambi += 1; break prova }
                } }
            }
        }
        guard cambi > 0 else { return nil }
        var l = l0; l.scena = s
        return (l, cambi)
    }
}
