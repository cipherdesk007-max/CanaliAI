import Foundation

/// Sottotitoli .srt dai tempi veri delle parole. Nelle altre lingue ogni frase segue il ritmo della voce: a meta' della frase tradotta
/// corrisponde meta' della frase detta. Misure comuni dei sottotitoli: 2 righe, 42 lettere per riga, almeno 0,8 secondi.
enum Sottotitoli {
    struct Pezzo: Hashable { var inizio: Double; var fine: Double; var testo: String }
    static let minimo = 0.8, stacco = 0.04

    /// `tradotte` nil = le frasi originali.
    static func pezzi(_ shots: [Shot], tradotte: [String]? = nil, lingua: String) -> [Pezzo] {
        var out: [Pezzo] = [], inizio = 0.0
        let cinese = ["ja", "zh"].contains(String(lingua.prefix(2)).lowercased()), riga = cinese ? 18 : 42
        for (i, s) in shots.enumerated() {
            defer { inizio += s.duration }
            let testo = pulito(tradotte.map { i < $0.count ? $0[i] : "" } ?? s.narration)
            guard testo.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            let curva = tempi(s), totale = Double(max(1, testo.count))
            var fatti = 0
            let gruppi = dividi(testo, riga: riga, senzaSpazi: cinese)
            for (k, g) in gruppi.enumerated() {
                // posizione del pezzo dentro la frase -> istante della voce
                let da = inizio + istante(Double(fatti) / totale, curva)
                fatti += g.count + (cinese ? 0 : 1)
                let a = k == gruppi.count - 1 ? min(inizio + s.duration - stacco, inizio + (curva.last?.1 ?? s.duration) + 0.35) : inizio + istante(Double(fatti) / totale, curva) - stacco
                out.append(Pezzo(inizio: da, fine: max(a, da + 0.1), testo: aCapo(g, riga: riga, senzaSpazi: cinese)))
            }
        }
        // durata minima, senza mai sovrapporsi al pezzo dopo
        for k in out.indices {
            let limite = k + 1 < out.count ? out[k + 1].inizio - stacco : max(out[k].fine, inizio)
            out[k].fine = max(out[k].inizio + 0.05, min(limite, max(out[k].fine, out[k].inizio + minimo)))
        }
        return out
    }

    /// (frazione di frase, secondi nella scena), crescente: dai tempi delle parole o, se mancano, uniforme sulla voce.
    private static func tempi(_ s: Shot) -> [(Double, Double)] {
        let w = s.narration.split(whereSeparator: \.isWhitespace).map(String.init)
        let da = RuleBook.speechLead, a = s.speech > 0 ? min(s.duration, da + s.speech) : max(da + 0.3, s.duration - 0.4)
        guard let t = s.wordTimes, t.count == w.count, t.count > 1, zip(t, t.dropFirst()).allSatisfy({ $0 <= $1 }) else { return [(0, da), (1, a)] }
        let tot = Double(w.reduce(-1) { $0 + $1.count + 1 })
        var fatti = 0, out: [(Double, Double)] = []
        for (x, y) in zip(w, t) { out.append((Double(fatti) / tot, y)); fatti += x.count + 1 }
        return out + [(1, max(a, (t.last ?? 0) + 0.1))]
    }
    private static func istante(_ f: Double, _ c: [(Double, Double)]) -> Double {
        guard let k = c.lastIndex(where: { $0.0 <= f }) else { return c.first?.1 ?? 0 }
        if k + 1 >= c.count { return c[k].1 }
        let d = c[k + 1].0 - c[k].0
        return d <= 0 ? c[k].1 : c[k].1 + (c[k + 1].1 - c[k].1) * (f - c[k].0) / d
    }

    /// Pezzi da due righe al massimo; si preferisce chiudere dopo un segno di punteggiatura.
    static func dividi(_ s: String, riga: Int, senzaSpazi: Bool = false) -> [String] {
        let p = senzaSpazi ? s.map(String.init) : s.split(separator: " ").map(String.init), giunta = senzaSpazi ? "" : " "
        var out: [String] = [], cur = ""
        for x in p {
            let n = cur.isEmpty ? x : cur + giunta + x
            if !cur.isEmpty && (n.count > riga * 2 || (senzaSpazi ? n.count > riga * 2 : righe(n, riga) > 2)) { out.append(cur); cur = x } else { cur = n }
            if let c = cur.last, ".!?;:。！？…".contains(c), cur.count >= riga * 2 / 3 { out.append(cur); cur = "" }
        }
        if !cur.isEmpty { // coda di una parola sola: meglio attaccata al pezzo prima, se ci sta
            if let u = out.last, !cur.contains(" "), !senzaSpazi, righe(u + " " + cur, riga) <= 2 { out[out.count - 1] = u + " " + cur } else { out.append(cur) }
        }
        return out
    }
    private static func righe(_ s: String, _ riga: Int) -> Int {
        var n = 1, k = 0
        for w in s.split(separator: " ") { if k > 0 && k + 1 + w.count > riga { n += 1; k = w.count } else { k += (k > 0 ? 1 : 0) + w.count } }
        return n
    }
    /// Una o due righe, piu' pari possibile.
    static func aCapo(_ s: String, riga: Int, senzaSpazi: Bool = false) -> String {
        if s.count <= riga { return s }
        if senzaSpazi { return String(s.prefix(riga)) + "\n" + s.dropFirst(riga) }
        let w = s.split(separator: " ").map(String.init)
        guard w.count > 1 else { return s }
        let k = (1..<w.count).min { a, b in
            func v(_ i: Int) -> Int { max(w[..<i].joined(separator: " ").count, w[i...].joined(separator: " ").count) }
            return v(a) < v(b)
        } ?? 1
        return w[..<k].joined(separator: " ") + "\n" + w[k...].joined(separator: " ")
    }
    private static func pulito(_ s: String) -> String {
        s.replacingOccurrences(of: "-->", with: "→").replacingOccurrences(of: #"[<>]"#, with: "", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func srt(_ p: [Pezzo]) -> String {
        p.enumerated().map { "\($0.offset + 1)\n\(ora($0.element.inizio)) --> \(ora($0.element.fine))\n\($0.element.testo)\n" }.joined(separator: "\n")
    }
    static func ora(_ t: Double) -> String {
        let ms = max(0, Int((t * 1000).rounded()))
        return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }
}
