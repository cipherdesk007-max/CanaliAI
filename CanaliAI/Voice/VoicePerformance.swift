import Foundation

/// La "recitazione": divide la battuta in frasi naturali, decide ritmo, pause e respiri, sceglie la presa migliore,
/// taglia i silenzi, stima i tempi delle parole e rifinisce il suono. Non sa niente del modello che parla,
/// quindi serve anche per un altro motore. Copia in Python, con le prove: tools/voce/voce.py.
enum VoicePerformance {
    static let sampleRate = 44_100
    /// Finestra di misura: 10 ms.
    static let window = 441

    // MARK: - Frasi

    struct Clause {
        /// Parole della frase: indice nel testo di partenza e peso in sillabe.
        var words: [(token: Int, weight: Double)] = []
        var text = ""
        var end: Character?
        /// Silenzio dopo la frase, in secondi.
        var pause = 0.0
        /// Moltiplica la velocita' di base.
        var pace = 1.0
        var breath = false
        var syllables = 0
    }

    static func clauses(_ tokens: [ItalianTextNormalizer.Token], seed: UInt32) -> [Clause] {
        let end = ItalianTextNormalizer.end
        let words = tokens.indices.filter { !tokens[$0].spoken.isEmpty && !tokens[$0].spoken.hasPrefix("<") }.map { (i: $0, w: tokens[$0].spoken) }
        func count(_ w: String) -> Int { w.split(separator: " ").count }
        func untilPunctuation(_ k: Int) -> Int {
            var n = 0
            for x in words[min(k, words.count)...] { n += count(x.w); if let c = x.w.last, end.contains(c) { break } }
            return n
        }
        // 1. taglio alla punteggiatura; alla virgola solo se restano pezzi abbastanza lunghi
        var raw: [[(i: Int, w: String)]] = [], cur: [(i: Int, w: String)] = []
        var n = 0
        for (k, x) in words.enumerated() {
            cur.append(x); n += count(x.w)
            let last = x.w.last ?? " ", after = untilPunctuation(k + 1)
            var cut = strong.contains(last) || (";:".contains(last) && n >= 2) || (last == "," && n >= 4 && after >= 3)
            // frase lunga senza punteggiatura: si riprende fiato prima di una congiunzione
            if !cut, n >= 11, after >= 4, k + 1 < words.count, conjunctions.contains(words[k + 1].w.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: end))) { cut = true }
            if !cut, n >= 18, after >= 4 { cut = true }
            if cut { raw.append(cur); cur = []; n = 0 }
        }
        if !cur.isEmpty { raw.append(cur) }
        // 2. pezzi troppo corti ("Allora.") uniti al vicino: il modello li legge meglio in compagnia
        func syl(_ c: [(i: Int, w: String)]) -> Int { c.reduce(0) { $0 + nuclei($1.w) } }
        var merged: [[(i: Int, w: String)]] = []
        for c in raw {
            if let p = merged.last, syl(c) < 5 || syl(p) < 5, (p + c).reduce(0, { $0 + $1.w.count + 1 }) < 110 { merged[merged.count - 1] += c }
            else { merged.append(c) }
        }
        var out: [Clause] = []
        var since = 99
        for (k, c) in merged.enumerated() {
            var x = Clause()
            x.words = c.map { w in (w.i, w.w.split(separator: " ").reduce(0) { $0 + weight($1) }) }
            x.text = c.map(\.w).joined(separator: " ")
            x.end = x.text.last.flatMap { end.contains($0) ? $0 : nil }
            x.syllables = syl(c)
            let isLast = k == merged.count - 1
            let base: [Character: Double] = [",": 0.15, ";": 0.24, ":": 0.26, ".": 0.34, "!": 0.36, "?": 0.40, "…": 0.42]
            x.pause = isLast ? 0 : (x.end.flatMap { base[$0] } ?? 0.10) * (1 + 0.18 * jitter(seed, k))
            // esclamazioni, domande e chiusura piu' distese; incisi e passaggi lunghi piu' svelti
            var p = 1.0
            switch x.end {
            case "!": p -= 0.04
            case "?", "…": p -= 0.03
            case ",", ":": p += 0.02
            default: break
            }
            if x.syllables >= 18 { p += 0.04 }
            if isLast, merged.count > 1 { p -= 0.05 }
            x.pace = p + 0.02 * jitter(seed &+ 7, k)
            // respiro dopo una frase finita, prima di un pezzo lungo, mai troppo spesso
            let afterStrong = out.last?.end.map { strong.contains($0) } ?? false
            x.breath = afterStrong && x.syllables >= 9 && since >= 22
            if let f = c.first?.i, f > 0, tokens[f - 1].spoken == "<breath>" { x.breath = true }
            since = x.breath || out.isEmpty ? x.syllables : since + x.syllables
            out.append(x)
        }
        return out
    }

    private static let strong = ".!?…"
    private static let conjunctions: Set<String> = ["che", "perché", "ma", "però", "quando", "se", "mentre", "quindi", "così", "come", "dove", "anche", "oppure", "poi", "finché", "e", "o"]
    private static let vowels = "aeiouàèéìíòóùúy"

    /// Durata relativa di una parola: gruppi di vocali, piu' un poco per vocali vicine e consonanti.
    static func weight(_ w: Substring) -> Double {
        var g = 0.0, c = 0.0, inside = false
        for ch in w.lowercased() {
            if vowels.contains(ch) { g += inside ? 0.25 : 1; inside = true } else { inside = false; if ch.isLetter { c += 1 } }
        }
        return 0.35 + g + 0.28 * c
    }

    static func nuclei(_ w: String) -> Int {
        var n = 0, inside = false
        for ch in w.lowercased() { let v = vowels.contains(ch); if v, !inside { n += 1 }; inside = v }
        return n
    }

    /// -1...1, sempre uguale per lo stesso testo: due montaggi dello stesso copione suonano identici.
    static func jitter(_ seed: UInt32, _ k: Int) -> Double {
        var v = seed &* 2_654_435_761 &+ UInt32(truncatingIfNeeded: k) &* 40_503 &+ 12_345
        v ^= v >> 13; v = v &* 1_274_126_177; v ^= v >> 16
        return Double(v) / Double(UInt32.max) * 2 - 1
    }

    static func seed(_ text: String) -> UInt32 { text.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 } }

    // MARK: - Misure

    static func rmsWindows(_ x: [Float]) -> [Double] {
        var out: [Double] = []
        out.reserveCapacity(x.count / window)
        x.withUnsafeBufferPointer { p in
            var i = 0
            while i + window <= p.count {
                var s = 0.0
                for k in i..<(i + window) { let v = Double(p[k]); s += v * v }
                out.append((s / Double(window)).squareRoot())
                i += window
            }
        }
        return out
    }

    /// Toglie il silenzio ai lati lasciando un filo d'aria, e sfuma i bordi. Col respiro la soglia e' piu' bassa: e' molto piano.
    static func trim(_ x: [Float], breath: Bool = false) -> [Float] {
        let e = rmsWindows(x)
        guard let top = e.max(), top >= 1e-4 else { return [] }
        let gate = top * (breath ? 0.004 : 0.010)
        guard let f = e.firstIndex(where: { $0 > gate }), let l = e.lastIndex(where: { $0 > gate }) else { return [] }
        var y = Array(x[max(0, (f - 3) * window)..<min(x.count, (l + 7) * window)])
        let fade = min(353, y.count / 2)
        for i in 0..<fade { let g = Float(i) / Float(fade); y[i] *= g; y[y.count - 1 - i] *= g }
        return y
    }

    /// Altezza della voce (Hz) ogni 20 ms, per autocorrelazione a 11 kHz; solo dove la voce e' intonata.
    static func pitch(_ x: [Float]) -> [Double] {
        var y = [Float](repeating: 0, count: x.count / 4)
        for i in y.indices { let j = i * 4; let s: Float = x[j] + x[j + 1] + x[j + 2] + x[j + 3]; y[i] = s / 4 }
        guard !y.isEmpty else { return [] }
        let r = Double(sampleRate) / 4, w = 440, lo = Int(r / 420), hi = Int(r / 110)
        let top = (y.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(y.count)).squareRoot()
        var out: [Double] = []
        var c = [Double](repeating: 0, count: hi - lo)
        y.withUnsafeBufferPointer { p in
            var i = 0
            while i < p.count - w - hi {
                defer { i += 220 }
                var ea: Float = 0
                for k in 0..<w { ea += p[i + k] * p[i + k] }
                if (Double(ea) / Double(w)).squareRoot() < top * 0.35 { continue }
                for l in lo..<hi {
                    var ab: Float = 0, eb: Float = 0
                    for k in 0..<w { let b = p[i + l + k]; ab += p[i + k] * b; eb += b * b }
                    c[l - lo] = Double(ab) / (Double(ea) * Double(eb) + 1e-9).squareRoot()
                }
                guard let m = c.max(), m >= 0.55 else { continue }
                // il primo picco quasi massimo: evita di scambiare l'ottava sotto
                let k = c.indices.first { c[$0] >= m * 0.93 && ($0 == 0 || c[$0] >= c[$0 - 1]) && ($0 == c.count - 1 || c[$0] >= c[$0 + 1]) } ?? 0
                out.append(r / Double(lo + k))
            }
        }
        return out
    }

    /// Quanto si muove l'intonazione, in semitoni (senza gli estremi).
    static func pitchSpread(_ f: [Double]) -> Double {
        guard f.count >= 8 else { return 0 }
        let med = f.sorted()[f.count / 2]
        let all = f.map { 12 * log2($0 / med) }.sorted()
        let st = all[Int(Double(all.count) * 0.05)..<max(1, Int(Double(all.count) * 0.95))]
        let mean = st.reduce(0, +) / Double(st.count)
        var sum = 0.0
        for v in st { sum += (v - mean) * (v - mean) }
        return (sum / Double(st.count)).squareRoot()
    }

    /// Picchi di energia, circa i nuclei di sillaba: si nota se una presa ha saltato o ripetuto qualcosa.
    static func bumps(_ e: [Double]) -> Int {
        guard e.count >= 5 else { return 0 }
        let k: [Double] = e.indices.map { i in
            let near = e[max(0, i - 2)...min(e.count - 1, i + 2)]
            return near.reduce(0, +) / 5
        }
        let top = k.max() ?? 0
        var n = 0, low = k[0], hi = 0.0, up = false
        for v in k {
            if up {
                hi = max(hi, v)
                if v < hi * 0.72 { if hi > top * 0.12 { n += 1 }; up = false; low = v }
            } else {
                low = min(low, v)
                if v > low * 1.4 + top * 0.01 { up = true; hi = v }
            }
        }
        return n + (up && hi > top * 0.12 ? 1 : 0)
    }

    // MARK: - Scelta della presa

    struct TakeMetrics {
        var pitchSpread = 0.0, longestGap = 0.0, bumps = 0.0, clipping = 0.0, tail = 0.0, seconds = 0.0
    }

    static func measure(_ take: [Float], syllables: Int) -> TakeMetrics? {
        let y = trim(take)
        guard y.count >= sampleRate / 8 else { return nil }
        let e = rmsWindows(y), top = percentile95(e)
        var gap = 0, run = 0
        for v in e { run = v > top * 0.03 ? 0 : run + 1; gap = max(gap, run) }
        let end = rmsWindows(take).suffix(2)
        return TakeMetrics(pitchSpread: pitchSpread(pitch(y)), longestGap: Double(gap) / 100, bumps: Double(bumps(e)) / Double(max(1, syllables)),
                           clipping: Double(y.lazy.filter { abs($0) > 0.99 }.count) / Double(y.count),
                           tail: end.reduce(0, +) / Double(max(1, end.count)) / max(top, 1e-9), seconds: Double(y.count) / Double(sampleRate))
    }

    /// Piu' alto = meglio: premia l'intonazione mossa; punisce buchi, finali tagliati, distorsione e prese diverse dal gruppo.
    static func score(_ m: TakeMetrics, medianBumps: Double, medianSeconds: Double, innerPunctuation: Bool) -> Double {
        var s = 0.25 * min(m.pitchSpread, 4.5)
        s -= 2.0 * max(0, m.longestGap - (innerPunctuation ? 0.45 : 0.22))
        s -= 40 * m.clipping
        s -= 1.5 * max(0, m.tail - 0.08)
        s -= 1.2 * abs(m.bumps - medianBumps)
        s -= 2.0 * abs(m.seconds / max(medianSeconds, 0.01) - 1)
        if m.pitchSpread > 6 { s -= 0.3 * (m.pitchSpread - 6) }
        return s
    }

    /// Indice della presa migliore; nil se nessuna contiene voce.
    static func bestTake(_ takes: [[Float]], clause: Clause) -> Int? {
        let ms = takes.map { measure($0, syllables: clause.syllables) }
        let ok = ms.compactMap { $0 }
        guard !ok.isEmpty else { return nil }
        let mb = median(ok.map(\.bumps)), md = median(ok.map(\.seconds))
        let inner = clause.text.dropLast().contains { ItalianTextNormalizer.end.contains($0) }
        let sc = ms.map { $0.map { score($0, medianBumps: mb, medianSeconds: md, innerPunctuation: inner) } ?? -.infinity }
        return sc.indices.max { sc[$0] < sc[$1] }
    }

    private static func median(_ v: [Double]) -> Double {
        let s = v.sorted(), n = s.count
        return n == 0 ? 0 : (s[(n - 1) / 2] + s[n / 2]) / 2
    }

    private static func percentile95(_ e: [Double]) -> Double {
        e.isEmpty ? 0 : e.sorted()[Int(Double(e.count) * 0.95)]
    }

    // MARK: - Tempi delle parole

    /// Inizio (s) di ogni parola dentro una frase gia' ripulita. `commas[i]` = la parola i finisce con punteggiatura.
    /// Le sillabe si distribuiscono solo dove si sente la voce, le pause vere si agganciano alla punteggiatura,
    /// poi ogni inizio scivola sul punto piu' silenzioso li' vicino.
    static func wordTimes(_ y: [Float], weights: [Double], commas: [Bool], breath: Bool) -> [Double] {
        let n = weights.count
        guard n > 0 else { return [] }
        let e = rmsWindows(y), top = percentile95(e)
        // il respiro iniziale e' piano: la voce comincia dove l'energia sale davvero
        let start = top * (breath ? 0.10 : 0.03)
        guard top > 0, let l0 = e.firstIndex(where: { $0 > start }), let l1 = e.lastIndex(where: { $0 > start }) else { return [Double](repeating: 0, count: n) }
        let first = max(0, l0 - (breath ? 2 : 0)), last = l1 + 1
        let on = e.indices.map { $0 >= first && $0 < last && e[$0] > top * 0.03 }
        var gaps: [(a: Int, b: Int)] = []
        var s0 = -1
        for i in first..<last {
            if !on[i] { if s0 < 0 { s0 = i } } else { if s0 >= 0, i - s0 >= 8 { gaps.append((s0, i)) }; s0 = -1 }
        }
        func spread(_ w0: Int, _ w1: Int, _ a: Int, _ b: Int) -> [Int] {
            var act = (a..<max(a + 1, b)).filter { $0 < on.count && on[$0] }
            if act.isEmpty { act = [a] }
            let tot = max(weights[w0..<w1].reduce(0, +), 1e-9)
            var acc = 0.0
            return (w0..<w1).map { w in defer { acc += weights[w] }; return act[min(act.count - 1, Int(acc / tot * Double(act.count)))] }
        }
        let guess = spread(0, n, first, last)
        var out: [Int] = []
        var w0 = 0, a = first, used = 0
        for i in 1..<max(1, n) where commas[i - 1] {
            var best = -1, bd = 60
            for g in used..<max(used, gaps.count) { let d = abs(gaps[g].b - guess[i]); if d < bd { bd = d; best = g } }
            if best >= 0 { out += spread(w0, i, a, gaps[best].a); w0 = i; a = gaps[best].b; used = best + 1 }
        }
        out += spread(w0, n, a, last)
        let k: [Double] = e.indices.map { i in
            let before = i > 0 ? e[i - 1] : 0, after = i + 1 < e.count ? e[i + 1] : 0
            return 0.5 * e[i] + 0.25 * (before + after)
        }
        for i in 1..<max(1, n) {
            if !gaps.contains(where: { $0.b == out[i] }) {
                let was = out[i], lo = max(out[i - 1] + 4, was - 6), hi = min(k.count, was + 7)
                func cost(_ j: Int) -> Double { k[j] / top + Double(abs(j - was)) * 0.025 }
                if lo < hi, let j = (lo..<hi).min(by: { cost($0) < cost($1) }) { out[i] = j }
            }
            out[i] = max(out[i], out[i - 1])
        }
        return out.map { Double($0) / 100 }
    }

    // MARK: - Finitura

    /// Volume medio delle sole parti parlate.
    static func level(_ x: [Float]) -> Double {
        let e = rmsWindows(x), top = e.max() ?? 0
        let v = e.filter { $0 > top * 0.08 }
        return v.isEmpty ? 0 : (v.reduce(0) { $0 + $1 * $1 } / Double(v.count)).squareRoot()
    }

    /// Porta una frase al volume comune prima di unirla alle altre.
    static func matched(_ y: [Float], to target: Double = 0.06) -> [Float] {
        let l = level(y)
        guard l > 0 else { return y }
        let g = Float(min(2, max(0.5, target / l)))
        return y.map { $0 * g }
    }

    /// Passa-alto a 75 Hz, un filo di presenza, compressione dolce 2:1, volume costante, picchi sotto -1 dB.
    static func master(_ input: [Float], target: Double = 0.11, ceiling: Double = 0.89) -> [Float] {
        let sr = Double(sampleRate)
        var x = input.map(Double.init)
        do {
            let w = 2 * Double.pi * 75 / sr, c = cos(w), al = sin(w) / (2 * 0.7071), a0 = 1 + al
            biquad(&x, (1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - al) / a0)
        }
        do {
            let g = pow(10, 1.5 / 40), w = 2 * Double.pi * 3_400 / sr, c = cos(w), al = sin(w) / (2 * 0.8), a0 = 1 + al / g
            biquad(&x, (1 + al * g) / a0, -2 * c / a0, (1 - al * g) / a0, -2 * c / a0, (1 - al / g) / a0)
        }
        let l = level(x.map(Float.init))
        guard l >= 1e-5 else { return input }
        let th = target * 1.1, ga = exp(-1 / (sr * 0.006)), gr = exp(-1 / (sr * 0.12))
        var env = 0.0
        for i in x.indices {
            x[i] *= target / l
            let v = abs(x[i])
            env = v + (v > env ? ga : gr) * (env - v)
            if env > th { x[i] *= (th / env).squareRoot() }
        }
        let l2 = level(x.map(Float.init))
        if l2 > 0 { for i in x.indices { x[i] *= target / l2 } }
        // limitatore con 2 ms di anticipo: minimo del guadagno nella finestra (coda monotona)
        let look = 88, rel = exp(-1 / (sr * 0.08)), n = x.count
        var out = [Float](repeating: 0, count: n)
        var queue = [Int](), head = 0, g = 1.0
        queue.reserveCapacity(n)
        func need(_ i: Int) -> Double { min(1, ceiling / max(abs(x[i]), 1e-9)) }
        for i in 0..<(n + look) {
            if i < n {
                while queue.count > head, need(queue[queue.count - 1]) >= need(i) { queue.removeLast() }
                queue.append(i)
            }
            let j = i - look
            if j < 0 { continue }
            while queue.count > head, queue[head] < j { head += 1 }
            let t = queue.count > head ? need(queue[head]) : 1
            g = j == 0 ? t : (t < g ? g + (t - g) * 0.06 : t + (g - t) * rel)
            out[j] = Float(max(-ceiling, min(ceiling, x[j] * g)))
        }
        return out
    }

    private static func biquad(_ x: inout [Double], _ b0: Double, _ b1: Double, _ b2: Double, _ a1: Double, _ a2: Double) {
        var z1 = 0.0, z2 = 0.0
        for i in x.indices {
            let v = x[i], y = b0 * v + z1
            z1 = b1 * v - a1 * y + z2
            z2 = b2 * v - a2 * y
            x[i] = y
        }
    }
}
