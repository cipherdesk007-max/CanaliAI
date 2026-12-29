import Foundation

// Per ogni frase deve succedere qualcosa che la spiega: da lontano, da vicino, dentro. Qui si guarda la scena finita e si cambiano solo le immagini in cui la camera guarda di nuovo la cosa intera mentre la voce parla d'altro.
// Regole che valgono per qualsiasi argomento, senza domande al modello. Si usa solo quello che il video ha gia', o una cosa pronta dell'app che fa proprio il verbo della frase. Una scena che non passa i controlli resta com'era.
extension Giro {
    /// Quante immagini cambiate, e perche'. nil = andava bene cosi'.
    func racconta(_ l0: Lavoro) -> (lavoro: Lavoro, perche: [String])? {
        guard let inizio = l0.scena, inizio.lingua == "it" else { return nil }
        let C = catalogo.con(l0.creati), comp = Compilatore(C, controllo: ControlloScena(catalogo: C, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l0.tuo == true)
        var s = inizio, perche: [String] = []
        func nome(_ m: Scena.Immagine) -> String { PianoVideo.nome(m.parte) }
        func camera(_ m: Scena.Immagine) -> Bool { C.eventi[m.evento]?.tipo == "camera" && m.evento != "zoom_scala" && m.misura == nil }
        func schema(_ m: Scena.Immagine) -> Bool { SchemaVideo.suo(m.parte) || DisegnoVideo.suo(m.parte) }
        func creato(_ n: String) -> SoggettoCreato? { s.soggetti[n].flatMap { C.creati?[$0.costruttore] } }
        /// Le immagini nuove di una frase, e il soggetto che entra. Chi non serve piu' a nessuno esce.
        func metti(_ nuove: [Scena.Immagine], _ id: String, entra: (String, Scena.Soggetto)? = nil) -> Bool {
            var x = s
            for a in x.atti.indices { for i in x.atti[a].frasi.indices where x.atti[a].frasi[i].id == id { x.atti[a].frasi[i].immagini = nuove } }
            if let (n, q) = entra { x.soggetti[n] = q }
            func usa(_ y: Scena, _ k: String) -> Bool { y.immagini.contains { m in ([m.parte] + m.nascondi + m.insieme.map(\.parte) + m.etichette.map(\.ancora) + [m.misura?.quale ?? ""]).contains { $0.hasPrefix(k + ".") } } || y.atti.contains { $0.stato[k] != nil } }
            for k in x.soggetti.keys where usa(s, k) && !usa(x, k) { x.soggetti[k] = nil }
            x.creati = C.creati(usati: x.soggetti)
            x.rinumera()
            guard case .success(let y) = comp.verificata(x) else { return false }
            s = y; return true
        }
        /// Solo la camera che guarda `parte`, al posto di `m` e sulla stessa parola.
        func guarda(_ m: Scena.Immagine, _ parte: String, _ piano: String, _ dopo: String) -> Scena.Immagine {
            var x = m
            x.parte = parte; x.evento = "avvicina"; x.argomenti = [:]; x.insieme = []; x.nascondi = []; x.etichette = []; x.durata = nil; x.vista.piano = piano; x.vista.mossa = "entra"; x.dopo = String(dopo.prefix(80))
            return x
        }

        for f0 in inizio.frasi where l0.mie?.contains(f0.id) != true && !f0.immagini.isEmpty {
            guard let f = s.frasi.first(where: { $0.id == f0.id }) else { continue }
            let F = FraseLetta(f.testo)

            // 1. la frase dice un verbo che una cosa pronta sa fare ("il ghiaccio galleggia"), e qui si vede altro
            if let x = chiFa(f, F, s, C, comp) {
                let restano = f.immagini.filter { m in schema(m) || !camera(m) && F.w.indices.contains(C.quando(m.evento, in: f.testo, di: s.soggetti[nome(m)].flatMap { C.parte($0, PianoVideo.resto(m.parte)) }) ?? -1) }
                if restano.isEmpty, metti([x.immagine], f.id, entra: (x.nome, x.sog)) { perche.append("\(f.id): ora si vede \(x.dice)"); continue }
            }

            // 2. la frase parla di quello che c'e' dentro: niente cosa intera, si resta dentro
            var M = f.immagini, cambiate = false
            for i in M.indices where camera(M[i]) && !schema(M[i]) {
                let n = nome(M[i]), r = PianoVideo.resto(M[i].parte)
                guard let c = creato(n) else { continue }
                // un recipiente nascosto che si riempie o si svuota: la figura si vede dentro da subito, non solo quando il livello si muove
                if r == "insieme", let q = M.first(where: { nome($0) == n && c.interna(PianoVideo.resto($0.parte)) && Scala.recipiente($0.parte, s) }) {
                    let vicina = M.contains { $0.parte == q.parte && $0.vista.piano != "macro" && camera($0) }
                    M[i] = guarda(M[i], q.parte, vicina ? "macro" : "medio", "si vede dentro"); cambiate = true
                } else if r != "insieme", c.interna(r), !Scala.recipiente(M[i].parte, s), case let d = n + SoggettoCreato.dentro, C.creati?[d] != nil, s.soggetti[d] != nil || s.soggetti.count < ControlloScena.soggetti, !M.contains(where: { nome($0) == d }) {
                    // un pezzo nascosto, e c'e' il disegno di dentro
                    M[i] = guarda(M[i], d + ".insieme", "medio", "si vede dentro"); if metti(M, f.id, entra: (d, .init(costruttore: d, parametri: [:]))) { perche.append("\(f.id): si guarda dentro") } else { M[i] = f.immagini[i] }
                }
            }
            if cambiate, metti(M, f.id) { perche.append("\(f.id): si guarda dentro") }

            // 3. la camera guarda una parte proprio sulla parola che dice che cosa le succede: succede
            guard let g = s.frasi.first(where: { $0.id == f0.id }) else { continue }
            for (i, m) in g.immagini.enumerated() where camera(m) && !schema(m) && creato(nome(m)) == nil {
                guard let q = s.soggetti[nome(m)].flatMap({ C.parte($0, PianoVideo.resto(m.parte)) }), let d = q.dicono else { continue }
                let w = ScriptParser.words(m.parola).first ?? "", posto = F.posto(m)
                guard F.w.indices.contains(posto), Catalogo.affermate(f.testo, [posto]) == [posto], let e = d.keys.sorted().first(where: { e in q.eventi[e] != nil && !(q.eventi[e]?.values.contains(where: \.obbligatorio) ?? false) && d[e]!.contains { w.hasPrefix($0) } && !g.immagini.contains { $0.parte == m.parte && $0.evento == e } }) else { continue }
                var N = g.immagini
                N[i].evento = e; N[i].argomenti = [:]; N[i].insieme = []; N[i].durata = nil; N[i].dopo = String("\(comp.chiama(q, PianoVideo.resto(m.parte))): \(Self.nome(evento: e))".prefix(80))
                if metti(N, f.id) { perche.append("\(f.id): succede quello che la frase dice") }
                break
            }
        }
        // 4. due frasi di fila in cui alla stessa figura succede la stessa cosa: la seconda volta la si guarda da vicino
        for (a, b) in zip(s.frasi, s.frasi.dropFirst()) where l0.mie?.contains(b.id) != true {
            guard let g = s.frasi.first(where: { $0.id == b.id }), let i = g.immagini.firstIndex(where: { Self.daVicino.contains($0.evento) }), case let m = g.immagini[i], PianoVideo.resto(m.parte) == "insieme", creato(nome(m))?.ritagliata == true, m.vista.piano != "macro",
                  s.frasi.first(where: { $0.id == a.id })?.immagini.contains(where: { $0.parte == m.parte && $0.evento == m.evento && $0.vista.piano != "macro" }) == true else { continue }
            var N = g.immagini; N[i].vista.piano = "macro"
            if metti(N, b.id) { perche.append("\(b.id): la stessa cosa, ora da vicino") }
        }
        // 5. una cosa pronta fatta di piu' pezzi, guardata tutta insieme, si guarda da lontano: da vicino la camera sta in mezzo, dove non c'e' niente
        for f in s.frasi where l0.mie?.contains(f.id) != true {
            guard let i = f.immagini.firstIndex(where: { camera($0) && !schema($0) && creato(nome($0)) == nil && PianoVideo.resto($0.parte) == "insieme" && ["medio", "macro"].contains($0.vista.piano) }) else { continue }
            var N = f.immagini; N[i].vista.piano = "intero"
            if metti(N, f.id) { perche.append("\(f.id): si vede tutta intera") }
        }
        guard !perche.isEmpty else { return nil }
        var l = l0; l.scena = s
        return (l, perche)
    }

    /// Quello che si capisce anche senza vedere la cosa tutta intera (`vista` in cs-creato.js).
    static let daVicino: Set<String> = ["spinge", "galleggia"]

    /// Una cosa pronta dell'app che fa proprio quel verbo: la frase nomina il pezzo che lo fa, subito prima del verbo, e anche dove succede ("il ghiaccio galleggia sull'acqua"). Due nomi e un verbo tutti detti: con meno si indovinerebbe.
    /// E non basta: le stesse parole dicono anche altro ("i massi pesanti cadono a terra" non parla del pianeta). La cosa pronta deve essere gia' nel video, o la domanda deve chiedere proprio quel fatto.
    private func chiFa(_ f: Scena.Frase, _ F: FraseLetta, _ s: Scena, _ C: Catalogo, _ comp: Compilatore) -> (nome: String, sog: Scena.Soggetto, immagine: Scena.Immagine, dice: String)? {
        guard let modello = f.immagini.first, modello.misura == nil else { return nil }
        for k in catalogo.pronti {
            guard let c = catalogo.costruttori[k], c.modelli.isEmpty, !c.parametri.values.contains(where: \.obbligatorio) else { continue }
            for (p, q) in c.parti.sorted(by: { $0.key < $1.key }) where p != "insieme" && !p.contains("*") {
                let nomi = [p] + (q.parole ?? []), chi = F.dove(nomi).filter(F.nominata)
                guard !chi.isEmpty else { continue }
                // dove succede: un'altra parola, che non sia lo stesso nome
                let dove = F.dove(c.parole.filter { x in !nomi.contains { Catalogo.nomina($0, x) } }).filter { !chi.contains($0) && F.nominata($0) }
                guard !dove.isEmpty else { continue }
                for e in q.eventi.keys.sorted() where C.spiega(evento: e) && !(q.eventi[e]?.values.contains(where: \.obbligatorio) ?? false) {
                    guard let v = C.quando(e, in: f.testo, di: q), let i = chi.last(where: { $0 < v && v - $0 <= 4 }), !dove.contains(where: { $0 > i && $0 < v }) else { continue }
                    guard s.soggetti.values.contains(where: { $0.costruttore == k }) || Self.chiesto(s.domanda, nomi, e, q, C) else { continue }
                    // qualcuno lo fa gia'
                    if f.immagini.contains(where: { $0.evento == e }) { return nil }
                    let nome = s.soggetti.sorted { $0.key < $1.key }.first { $0.value.costruttore == k }?.key ?? k, sog = s.soggetti[nome] ?? .init(costruttore: k, parametri: [:]), g = F.aggancio(i)
                    guard ParolaForte.buona(g.parola), s.soggetti[nome] != nil || s.soggetti.count < ControlloScena.soggetti else { continue }
                    var m = modello
                    let luoghi = C.ambienti(sog), gia = s.immagini.filter { $0.parte == nome + "." + p }.count
                    m.parola = g.parola; m.volta = g.volta; m.parte = nome + "." + p; m.evento = e; m.argomenti = [:]; m.nascondi = []; m.insieme = []; m.etichette = []; m.durata = nil; m.taglio = "frase"
                    m.prima = String("prima: \(q.dice)".prefix(80)); m.dopo = String("\(q.dice): \(Self.nome(evento: e))".prefix(80))
                    m.vista = .init(piano: ["medio", "intero", "macro"][gia % 3], ambiente: luoghi.contains(m.vista.ambiente) ? m.vista.ambiente : luoghi.first ?? "vuoto", lato: gia % 2 == 0 ? "tre_quarti" : "davanti", mossa: "entra")
                    return (nome, sog, m, q.dice)
                }
            }
        }
        return nil
    }
    /// La domanda del video chiede di quel pezzo che fa quel verbo: "Perche' il ghiaccio galleggia?".
    private static func chiesto(_ domanda: String, _ nomi: [String], _ evento: String, _ parte: Catalogo.Parte, _ C: Catalogo) -> Bool {
        let D = FraseLetta(domanda)
        guard let v = C.quando(evento, in: domanda, di: parte) else { return false }
        return D.dove(nomi).contains { $0 < v && v - $0 <= 4 && D.nominata($0) }
    }
}

extension Scala {
    /// Una parte che la pagina mostra dentro la figura, col suo livello: e' un recipiente fatto dall'uomo, e una frase dice quale liquido o gas ci entra o ne esce.
    /// Solo cosi' il serbatoio disegnato e' vero: una sala piena di gente, un seme o uno stomaco non sono serbatoi. Stesse regole in cs-flussi.js (`recipiente`, `contenuto`), e una prova le confronta.
    static func recipiente(_ parte: String, _ s: Scena) -> Bool {
        guard cavo(PianoVideo.resto(parte)) else { return false }
        return s.frasi.contains { f in contenuto(f.testo) && f.immagini.contains { $0.parte == parte && ["riempie", "svuota"].contains($0.evento) } }
    }
    static func cavo(_ id: String) -> Bool { id.range(of: "^(?:" + recipienti + ")(?:_|$)", options: .regularExpression) != nil }
    /// Il liquido o il gas e' quello che riempie: "si riempie d'acqua", "l'acqua riempie", "si svuota dell'aria". "Si riempie di animali che bevono acqua" no.
    static func contenuto(_ frase: String) -> Bool {
        let t = frase.lowercased().replacingOccurrences(of: "\u{2019}", with: "'"), f = "(?:" + fluidi + ")\\b"
        if let r = t.range(of: "\\b(?:riemp|svuot)\\p{L}*\\s+(?:(?!(?:il|lo|la|i|gli|le|un|uno|una)\\s)\\p{L}+\\s+){0,2}?(?:di\\s+|d'|del\\s+|dell'|dello\\s+|della\\s+|con\\s+(?:l'|il\\s+|la\\s+)?)(\\p{L}+)", options: .regularExpression) {
            return t[r].range(of: f + "$", options: .regularExpression) != nil
        }
        return t.range(of: "\\b" + f, options: .regularExpression) != nil
    }
    static let recipienti = "cass[ae](?!_(?:armonic|toracic|acustic|di_risonanza))|serbato\\w*|vasc\\w*|cistern\\w*|caldai\\w*|tanic\\w*|bott[ei]|bottigli\\w*|baril\\w*|bidon\\w*|bombol\\w*|contenitor\\w*|recipient\\w*"
    static let fluidi = "acqua|mare|pioggia|sangue|lava|magma|benzina|gasolio|petrolio|olio|latte|aria|gas|vapore|ossigeno|fumo"
}
