import Foundation

/// Il testo scritto dalla persona, per il giro degli Short: si divide in frasi e si misura. Le parole restano quelle, nello stesso ordine.
enum TestoTuo {
    static let fonte = "testo tuo"
    static let massimo = ControlloScena.frasi
    private static let lettere = 155

    private static func w(_ t: String) -> [String] { t.split(whereSeparator: \.isWhitespace).map(String.init) }
    /// Le frasi intere. Una riga che continua in minuscolo e' la stessa frase andata a capo.
    private static func intere(_ testo: String) -> [String] {
        var righe: [String] = []
        for r in testo.components(separatedBy: .newlines).map({ w($0).joined(separator: " ") }) where !r.isEmpty {
            if let u = righe.last, let z = u.last, !".!?…:".contains(z), r.first?.isLowercase == true { righe[righe.count - 1] = u + " " + r } else { righe.append(r) }
        }
        return righe.flatMap(ScriptParser.splitSentences)
    }
    private static func limite(_ i: Int) -> Int { i == 0 ? ControlloScena.paroleGancio : ControlloScena.paroleFrase }
    private static let legano: Set<String> = ["e", "ma", "o", "oppure", "perche", "perché", "perche'", "perchè", "quando", "mentre", "così", "se", "dove", "che", "come", "poi", "quindi", "finché", "con", "per"]

    /// Una frase troppo lunga per lo schermo si divide dopo una virgola, o prima di una parola che lega. Mai una parola cambiata.
    static func spezza(_ f: String, _ primo: Int) -> [String] {
        var out: [String] = [], p = w(f)
        while !p.isEmpty {
            let max = limite(primo + out.count)
            var n = p.count
            if n > max || p.joined(separator: " ").count > lettere {
                var quante = 0, l = -1
                for x in p { l += x.count + 1; if l > lettere || quante == max { break }; quante += 1 }
                quante = Swift.max(1, quante)
                // se bastano due pezzi si taglia vicino a meta', se no il piu' avanti possibile
                let mira = p.count <= limite(primo + out.count + 1) + quante ? p.count / 2 : quante, da = Swift.min(quante, Swift.max(3, p.count - 2 * ControlloScena.paroleFrase))
                func vicino(_ buono: (Int) -> Bool) -> Int? { (da...quante).filter { $0 <= p.count - 2 && buono($0) }.min { abs($0 - mira) < abs($1 - mira) } }
                n = vicino { ",;:)—–".contains(p[$0 - 1].last!) || p[$0] == "–" || p[$0] == "—" } ?? vicino { legano.contains(p[$0].lowercased()) } ?? vicino { !RigheSchermo.legano.contains(p[$0 - 1].lowercased()) } ?? quante
            }
            out.append(p.prefix(n).joined(separator: " ")); p.removeFirst(n)
        }
        return out
    }

    static func frasi(_ testo: String) -> [String] {
        var out: [String] = []
        for f in intere(testo) { out += spezza(f, out.count) }
        func unite(_ i: Int) -> String? {
            guard i >= 0, i + 1 < out.count, let z = out[i].last, ".!?…,;:".contains(z) else { return nil }
            let x = out[i] + " " + out[i + 1]
            return w(x).count <= limite(i) && x.count <= lettere ? x : nil
        }
        // "Guarda." da sola e' un lampo sullo schermo: sta con la frase accanto
        var i = 0
        while i < out.count {
            if w(out[i]).count < 4 {
                if let x = unite(i) { out[i] = x; out.remove(at: i + 1); continue }
                if let x = unite(i - 1) { out[i - 1] = x; out.remove(at: i); continue }
            }
            i += 1
        }
        while out.count > massimo, let k = out.indices.filter({ unite($0) != nil }).min(by: { unite($0)!.count < unite($1)!.count }) { out[k] = unite(k)!; out.remove(at: k + 1) }
        return out
    }

    static func misura(_ testo: String) -> CopioneMio.Misura {
        // col prompt completo si dicono solo le voci, e non si divide in due video da solo: le scene sono scritte per uno
        if let c = CopioneScene.leggi(testo) {
            let f = c.frasi.reduce(into: [String]()) { $0 += spezza($1.voce, $0.count) }, s = TempiScena.stima(f)
            return .init(secondi: Int(s.rounded()), corto: s < ControlloScena.durate.lowerBound, lungo: s > ControlloScena.durate.upperBound || f.count > massimo, frasi: f.count, posti: massimo, scene: true, prima: c.frasi.indices.max { c.frasi[$0].voce.count < c.frasi[$1].voce.count }.map { $0 + 1 } ?? 1)
        }
        func quanto(_ t: String) -> (Double, Bool) { let f = frasi(t), s = TempiScena.stima(f); return (s, ControlloScena.durate.contains(s) && (3...massimo).contains(f.count)) }
        let (s, bene) = quanto(testo)
        if bene { return .init(secondi: Int(s.rounded())) }
        if s < ControlloScena.durate.lowerBound { return .init(secondi: Int(s.rounded(.down)), corto: true) }
        let quante = frasi(testo).count
        // in parti quasi uguali, divise solo fra una frase e l'altra
        let tutte = intere(testo), n = Int((s / 48).rounded(.up))
        for k in Swift.max(2, n)...Swift.max(2, n) + 2 where tutte.count >= k {
            var parti = [[String]](repeating: [], count: k), fatto = 0.0
            let pesi = tutte.map { Double($0.count) + 9 }, tot = pesi.reduce(0, +)
            for (f, x) in zip(tutte, pesi) { parti[Swift.min(k - 1, Int((fatto + x / 2) / tot * Double(k)))].append(f); fatto += x }
            let t = parti.map { $0.joined(separator: "\n") }
            if t.allSatisfy({ quanto($0).1 }) { return .init(secondi: Int(s.rounded(.up)), lungo: true, parti: t, frasi: quante, posti: massimo) }
        }
        return .init(secondi: Int(s.rounded(.up)), lungo: true, frasi: quante, posti: massimo)
    }

    // MARK: schede

    /// La fonte di ogni frase e' la frase stessa: le cifre dette da te valgono, e la scheda dice che nessuno le ha controllate.
    static func scheda(_ id: String, _ frase: String) -> SchedaFatto { LettoreFatti.aParole(id, .init(title: fonte, text: frase, article: 0, index: 0, url: fonte)) }
    /// Una frase con delle cifre deve portare una scheda con un valore, anche quando non sono un numero vero e proprio ("3D", "B12").
    static func numeri(_ frase: String, da id: String, schede: [SchedaFatto]) -> [SchedaFatto] {
        let n = LettoreFatti.numeri(frase, citate: [id], schede: schede, domanda: "")
        guard n.isEmpty, let r = frase.range(of: #"[0-9]{1,9}"#, options: .regularExpression), !schede.contains(where: { $0.valore != nil && $0.citazione == frase }),
              var x = schede.first(where: { $0.id == id }), let libero = (1...99).map({ "S\($0)" }).first(where: { i in !schede.contains { $0.id == i } }) else { return n.filter { $0.citazione == frase } }
        x.id = libero; x.proprieta = "numero detto nella frase"; x.valore = Double(frase[r]); x.da = [id]
        return [x]
    }
    /// Il lavoro pronto per le immagini: niente fonti da cercare, niente Autore, niente Controllore.
    static func lavoro(id: String, seme: Int, domanda: String, frasi: [String]) -> Giro.Lavoro {
        var l = Giro.Lavoro(id: id, seme: seme, domanda: domanda, fonti: [])
        l.tuo = true
        l.schede = frasi.enumerated().map { scheda("S\($0 + 1)", $1) }
        l.frasi = frasi.enumerated().map { .init(testo: $1, citate: ["S\($0 + 1)"]) }
        l.portaPassata = true; l.catena = ""; l.controllate = true
        return l
    }
}

extension Giro.Lavoro {
    /// La persona riscrive una frase del suo testo: la fonte di quella frase diventa la frase nuova.
    mutating func riscrivi(_ frase: String, _ testo: String) {
        guard tuo == true, var s = schede, let id = citate?[frase]?.first(where: { i in s.contains { $0.id == i && $0.valore == nil } }), let k = s.firstIndex(where: { $0.id == id }) else { return }
        s[k] = TestoTuo.scheda(id, testo)
        s.removeAll { $0.valore != nil && ($0.da ?? []).contains(id) }
        s += TestoTuo.numeri(testo, da: id, schede: s)
        schede = s; citate?[frase] = [id]
    }
}
