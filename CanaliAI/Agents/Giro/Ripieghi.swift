import Foundation

// Quello che un modello piccolo sbaglia sempre lo mette il codice: nomi dei soggetti, parte scritta a meta', argomenti obbligatori, parola d'aggancio,
// frase e immagine sulla stessa riga. Che cosa si dice e che cosa succede restano al modello; se dopo le correzioni un'immagine non va,
// si fa vedere la parte di cui parla la frase, mai una forma a caso.
extension Compilatore {
    typealias Soggetti = [(nome: String, sog: Scena.Soggetto)]

    /// Un soggetto per costruttore, col suo nome e i parametri scelti dalle parole della domanda e dei fatti.
    func predefiniti(_ costruttori: [String], testo: String) -> Soggetti {
        let w = ScriptParser.content(testo.replacingOccurrences(of: "buco", with: "foro"))
        func dice(_ s: String) -> Int { ScriptParser.content(s.replacingOccurrences(of: "[_.]", with: " ", options: .regularExpression)).filter { x in w.contains { ScriptParser.sameWord(x, $0) } }.count }
        return costruttori.compactMap { n in
            guard let c = catalogo.costruttori[n], c.pronto else { return nil }
            var s = Scena.Soggetto(costruttore: n, parametri: [:])
            for (k, p) in c.parametri.sorted(by: { $0.key < $1.key }) where p.tipo == "scelta" {
                if let v = (p.valori ?? []).map({ ($0, dice($0)) }).max(by: { $0.1 < $1.1 }), v.1 > 0 { s.parametri[k] = .testo(v.0) } else if p.obbligatorio, let v = p.valori?.first { s.parametri[k] = .testo(v) }
            }
            for (k, p) in c.parametri where p.tipo == "parte" && dice(k) > 0 {
                let r = catalogo.parti(s).filter { x in (p.fra ?? []).contains { Catalogo.combacia(x, $0) } }.map { ($0, dice(String($0.split(separator: ".").last ?? ""))) }
                if let v = r.max(by: { $0.1 < $1.1 }) { s.parametri[k] = .testo(v.0) }
            }
            return (n, s)
        }
    }

    /// Le righe del modello messe in ordine prima di compilarle.
    func sistema(_ righe: [RigaCopione], _ sog: Soggetti, schede: [SchedaFatto]) -> [RigaCopione] {
        guard !sog.isEmpty else { return righe }
        let veri = sog.map { s in (nome: s.nome, costruttore: String?.some(s.sog.costruttore), parametri: s.sog.parametri.mapValues { v -> String in switch v { case .testo(let t): t; case .numero(let n): NumeriIt.corto(n); case .siNo(let b): b ? "si" : "no"; case .fatto(let f): f } }) }
        // il modello ha dato nomi suoi a costruttori che ci sono: si tengono; se no valgono i nomi dell'elenco
        let suoi = righe.compactMap { r -> RigaCopione.Atto? in if case .atto(let a) = r.tipo { a } else { nil } }
        var visti: Set<String> = []
        let buoni = !suoi.isEmpty && suoi.allSatisfy { a in !a.soggetti.isEmpty && a.soggetti.allSatisfy { s in
            let ok = s.costruttore.map { catalogo.costruttori[$0]?.pronto == true } ?? visti.contains(s.nome) || catalogo.costruttori[s.nome]?.pronto == true
            visti.insert(s.nome); return ok } }
        var out: [RigaCopione] = [], frase = "", soggetti = sog
        if buoni { soggetti = []; for a in suoi { for s in a.soggetti where !soggetti.contains(where: { $0.nome == s.nome }) { let k = s.costruttore ?? s.nome; soggetti.append((s.nome, .init(costruttore: k, parametri: valori(s.parametri, catalogo.costruttori[k]?.parametri ?? [:], [])))) } } }
        for r in righe {
            switch r.tipo {
            case .atto(var a):
                if !buoni { a.soggetti = veri }
                out.append(.init(testo: r.testo, tipo: .atto(a)))
            case .frase(let t0, let ids):
                // un'ipotesi della fonte resta un'ipotesi
                var t = t0
                let f = schede.filter { ids.contains($0.id) }.map(\.citazione).joined(separator: " ")
                if Giro.troppoSicura(t, f), !t.contains("?"), t.split(whereSeparator: \.isWhitespace).count < 18, let a = t.first {
                    let nome = f.contains(" " + t.prefix { $0.isLetter })       // "Saturno" resta maiuscolo
                    t = "Probabilmente " + (nome ? String(a) : a.lowercased()) + t.dropFirst()
                }
                if t != t0 { out.append(.init(testo: r.testo, tipo: .frase(testo: t, fatti: ids))) } else { out.append(r) }
                frase = self.frase(t, ids, "", schede).frase.testo
            case .immagine(let m): out.append(.init(testo: r.testo, tipo: .immagine(sistema(m, frase, soggetti))))
            case .rotta: out.append(r)
            }
        }
        return out
    }

    private func sistema(_ m: RigaCopione.Immagine, _ frase: String, _ sog: Soggetti) -> RigaCopione.Immagine {
        var m = m
        if let p = trova(m.parte, sog) { m.parte = p }
        cambiaColore(&m, frase, sog)
        let n = String(m.parte.prefix { $0 != "." }), r = String(m.parte.dropFirst(n.count + 1))
        if let s = sog.first(where: { $0.nome == n })?.sog, let P = catalogo.parte(s, r)?.eventi[m.evento] {
            m.argomenti = m.argomenti.filter { P[$0.key] != nil }       // argomenti di un altro evento: via
            for (k, p) in P where p.obbligatorio && m.argomenti[k] == nil {
                switch p.tipo {
                case "scelta": m.argomenti[k] = p.valori?.first
                case "numero": m.argomenti[k] = NumeriIt.corto(p.max ?? 1)
                case "parte":
                    let w = ScriptParser.content(frase + " " + m.dopo)
                    let x = catalogo.parti(s).filter { q in q != r && (p.fra ?? []).contains { Catalogo.combacia(q, $0) } }
                    m.argomenti[k] = x.first { q in w.contains { ScriptParser.sameWord($0, String(q.split(separator: ".").last ?? "")) } } ?? x.first
                default: break
                }
            }
        }
        let dette = ControlloScena.taglia(frase), norme = dette.map(ControlloScena.norma)
        if !norme.contains(ControlloScena.norma(m.parola)) {
            // una parola del significato: quella scritta quasi uguale, quella che nomina la parte, o quella a meta' frase
            let nomi = ScriptParser.content([m.parola, r, m.evento, m.dopo].joined(separator: " ").replacingOccurrences(of: "[_.]", with: " ", options: .regularExpression))
            let piene = dette.filter { !ScriptParser.content($0).isEmpty && !$0.contains("{") }
            m.parola = (piene.first { p in nomi.contains { ScriptParser.sameWord($0, ScriptParser.fold(p)) } } ?? (piene.isEmpty ? dette.first : piene[piene.count / 2]) ?? m.parola).trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»'"))
        }
        return m
    }

    /// La frase dice un colore ("diventano rosse") e il soggetto lo sa prendere: si vede succedere, non basta accendere la parte.
    private func cambiaColore(_ m: inout RigaCopione.Immagine, _ frase: String, _ sog: Soggetti) {
        guard ["accende", "avvicina", "allontana", "sorvola", "trasforma"].contains(m.evento), let s = sog.first(where: { $0.nome == String(m.parte.prefix { $0 != "." }) }) else { return }
        let w = ScriptParser.fold(frase).components(separatedBy: CharacterSet.letters.inverted).filter { $0.count > 3 }
        for p in catalogo.parti(s.sog).sorted() {
            guard let q = catalogo.parte(s.sog, p), let c = q.eventi["trasforma"]?["colore"]?.valori?.first(where: { v in w.contains { $0.hasPrefix(v.dropLast()) } }) else { continue }
            m.parte = s.nome + "." + p; m.evento = "trasforma"; m.argomenti = ["colore": c]
            m.prima = "\(chiama(q, p)), del suo colore"; m.dopo = "\(chiama(q, p)), di colore \(c)"
            return
        }
    }

    /// "lastra.mezzo", "mezzo", "buco nella lastra" -> "lastre.lastra.mezzo", "lastre.foro". nil = nessuna parte ci somiglia.
    private func trova(_ parte: String, _ sog: Soggetti) -> String? {
        let tutte = sog.flatMap { s in catalogo.parti(s.sog).map { (s.nome, $0, s.sog) } }
        if tutte.contains(where: { $0.0 + "." + $0.1 == parte }) { return nil }
        if sog.contains(where: { $0.nome == parte }) { return nil }        // solo il soggetto: ci pensa il compilatore
        if let x = tutte.first(where: { parte == $0.1 || parte.hasSuffix("." + $0.1) }) { return x.0 + "." + x.1 }
        let w = ScriptParser.content(parte.replacingOccurrences(of: "[_.]", with: " ", options: .regularExpression).replacingOccurrences(of: "buco", with: "foro"))
        return meglio(w, tutte).first.map { $0.0 + "." + $0.1 }
    }
    /// `soggetti`: conta anche il soggetto nominato. "Perche' la neve e' bianca?" mostra il fiocco, non il raggio di luce bianca del prisma.
    private func meglio(_ w: [String], _ tutte: [(String, String, Scena.Soggetto)], soggetti: Bool = false) -> [(String, String, Scena.Soggetto)] {
        func nominato(_ x: (String, String, Scena.Soggetto)) -> Double {
            guard soggetti, let c = catalogo.costruttori[x.2.costruttore], ScriptParser.content(([c.dice] + c.parole).joined(separator: " ")).contains(where: { k in w.contains { ScriptParser.sameWord(k, $0) } }) else { return 0 }
            return x.1 == "insieme" ? 2.2 : 2
        }
        func punti(_ x: (String, String, Scena.Soggetto)) -> Double {
            let nome = ScriptParser.content(x.1.replacingOccurrences(of: "[_.]", with: " ", options: .regularExpression)), dice = ScriptParser.content(catalogo.parte(x.2, x.1)?.dice ?? "")
            func in_(_ l: [String]) -> Double { Double(Set(l).filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count) }
            return in_(nome) * 2 / Double(max(1, nome.count)) + in_(nome) + in_(dice) * 0.5 + nominato(x)
        }
        var voti: [(x: (String, String, Scena.Soggetto), v: Double)] = []
        for x in tutte { let v = punti(x); if v > 0 { voti.append((x, v)) } }
        voti.sort { a, b in a.v != b.v ? a.v > b.v : a.x.1 < b.x.1 }
        return voti.map { $0.x }
    }

    /// Il nome di una parte per chi legge: quelle ripetute ("lastra.mezzo") col loro nome, le altre con la descrizione.
    func chiama(_ q: Catalogo.Parte, _ p: String) -> String { q.dice.contains("nome dato dal modello") ? p.replacingOccurrences(of: "[._]", with: " ", options: .regularExpression) : q.dice }

    /// Le immagini semplici e sicure per una frase, dalla piu' vicina a quello che dice: la parte nominata che si accende o si avvicina, poi l'oggetto intero.
    func ripieghi(_ frase: String, _ sog: Soggetti) -> [RigaCopione] {
        let tutte = sog.flatMap { s in catalogo.parti(s.sog).map { (s.nome, $0, s.sog) } }, w = ScriptParser.content(frase.replacingOccurrences(of: "buco", with: "foro"))
        var out: [RigaCopione] = []
        for (n, p, s) in Array(meglio(w, tutte, soggetti: true).prefix(4)) + tutte.filter({ $0.1 == "insieme" }) {
            guard let q = catalogo.parte(s, p) else { continue }
            var eventi: [String] = q.eventi.keys.sorted().filter { e in w.contains { ScriptParser.sameWord(e, $0) } }
            eventi += ["accende", "avvicina", "allontana", "sorvola"]
            for e in eventi {
                guard let P = q.eventi[e], !P.values.contains(where: \.obbligatorio) else { continue }
                let (a, b): (String, String)
                switch e {
                case "avvicina": (a, b) = ("da lontano", "da vicino")
                case "allontana": (a, b) = ("da vicino", "da lontano")
                case "accende": (a, b) = ("come gli altri pezzi", "acceso")
                case "sorvola": (a, b) = ("da un lato", "dall'altro lato")
                default: (a, b) = ("prima", Self.nome(evento: e))
                }
                let grezza = RigaCopione.Immagine(parola: "", parte: n + "." + p, evento: e, argomenti: [:], prima: "\(chiama(q, p)), \(a)", dopo: "\(chiama(q, p)), \(b)", vista: [])
                let m = sistema(grezza, frase, sog)
                let testo = [m.parola, m.parte, e, "prima: " + m.prima, "dopo: " + m.dopo, Self.pianoPer(e)].joined(separator: " | ")
                out.append(RigaCopione(testo: testo, tipo: .immagine(m)))
            }
        }
        return out
    }
}
