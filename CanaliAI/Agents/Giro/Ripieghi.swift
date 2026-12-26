import Foundation

// I soggetti del video coi parametri scelti dalle parole, e il nome di ogni parte per chi legge.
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
                // quale parte lo dice la frase che nomina tutt'e due: "il buco nella lastra di mezzo" -> foro in lastra.mezzo. Senza una frase non si indovina
                let r = catalogo.parti(s).filter { x in (p.fra ?? []).contains { Catalogo.combacia(x, $0) } }
                var voti: [String: Int] = [:]
                for f in ScriptParser.splitSentences(testo.replacingOccurrences(of: "buco", with: "foro")) {
                    let w = ScriptParser.words(f)
                    guard let qui = w.firstIndex(where: { ScriptParser.sameWord($0, k) }) else { continue }
                    let vicine = r.compactMap { x in w.indices.filter { ScriptParser.sameWord(w[$0], String(x.split(separator: ".").last ?? "")) }.map { abs($0 - qui) }.min().map { (x, $0) } }
                    if let v = vicine.min(by: { $0.1 < $1.1 }) { voti[v.0, default: 0] += 1 }
                }
                if let v = voti.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }) { s.parametri[k] = .testo(v.key) }
            }
            return (n, s)
        }
    }

    /// Il nome di una parte per chi legge: quelle ripetute ("lastra.mezzo") col loro nome, le altre con la descrizione.
    func chiama(_ q: Catalogo.Parte, _ p: String) -> String { q.dice.contains("nome dato dal modello") ? p.replacingOccurrences(of: "[._]", with: " ", options: .regularExpression) : q.dice }
}
