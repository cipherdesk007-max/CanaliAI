import Foundation

/// La sagoma di un disegno dell'AI, ripulita. Vision ritaglia bene una foto, ma un disegno sta su un fondo tutto uguale, e quel fondo dice di piu': dove l'ombra per terra sfuma nel fondo,
/// dove la sagoma ha un buco in mezzo a una cosa piena, e quando il bordo non si vede affatto (un frigorifero bianco sul bianco). Da un ritaglio sbagliato la rete 3D fa un oggetto sbagliato.
/// Solo conti: si prova senza telefono.
enum RitaglioPulito {
    /// Perche' da questo disegno non si ritaglia bene: si rifa' su un fondo di un altro colore.
    enum Guasto: String, Sendable { case bordo, buchi }
    /// `ombra`, `chiusi`, `aggiunto`: quanto e' cambiato, rispetto all'oggetto.
    struct Esito: Sendable { var maschera: [UInt8], guasto: Guasto? = nil, ombra = 0.0, chiusi = 0.0, aggiunto = 0.0 }

    /// Si allaga il fondo partendo dalla cornice: si passa solo fra punti quasi uguali e del colore del fondo, anche piu' scuro (l'ombra sfumata). `sagoma`: 0...255, chiaro = oggetto.
    static func pulisci(_ rgb: [UInt8], _ sagoma: [UInt8], _ w: Int, _ h: Int) -> Esito {
        var out = Esito(maschera: sagoma)
        guard w >= 32, h >= 32, rgb.count == w * h * 3, sagoma.count == w * h, let fondo = colore(rgb, w, h) else { return out }
        let n = w * h, liscia = sfuma(rgb, w, h), bianco = fondo.min()! > 225
        /// Quanta luce del fondo c'e' in un punto, e quanto il suo colore e' un altro.
        var luce = [Float](repeating: 0, count: n), scarto = luce
        let quadro = fondo.reduce(0) { $0 + $1 * $1 }
        for i in 0..<n {
            let c = (liscia[i * 3], liscia[i * 3 + 1], liscia[i * 3 + 2]), k = (c.0 * fondo[0] + c.1 * fondo[1] + c.2 * fondo[2]) / quadro
            let d = (c.0 - k * fondo[0], c.1 - k * fondo[1], c.2 - k * fondo[2])
            luce[i] = k; scarto[i] = (d.0 * d.0 + d.1 * d.1 + d.2 * d.2).squareRoot()
        }
        func vicini(_ i: Int, _ f: (Int) -> Void) { let x = i % w; if x > 0 { f(i - 1) }; if x < w - 1 { f(i + 1) }; if i >= w { f(i - w) }; if i < n - w { f(i + w) } }
        /// Gruppi di punti attaccati che soddisfano `vale`.
        func gruppi(_ vale: (Int) -> Bool) -> [[Int]] {
            var visti = [Bool](repeating: false, count: n), g: [[Int]] = []
            for s in 0..<n where !visti[s] && vale(s) {
                var pila = [s], q: [Int] = []; visti[s] = true
                while let i = pila.popLast() { q.append(i); vicini(i) { j in if !visti[j], vale(j) { visti[j] = true; pila.append(j) } } }
                g.append(q)
            }
            return g
        }

        // 1. il fondo
        func simile(_ i: Int) -> Bool { luce[i] > 0.22 && luce[i] < 1.06 && scarto[i] < 16 }
        var acqua = [Bool](repeating: false, count: n), pila: [Int] = []
        for i in 0..<n where (i % w == 0 || i % w == w - 1 || i < w || i >= n - w) && simile(i) && luce[i] > 0.8 { acqua[i] = true; pila.append(i) }
        while let i = pila.popLast() { vicini(i) { j in if !acqua[j], simile(j), abs(luce[j] - luce[i]) < 0.016 { acqua[j] = true; pila.append(j) } } }

        var m = sagoma.map { $0 > 127 }
        let prima = Double(max(1, m.reduce(0) { $0 + ($1 ? 1 : 0) })), righe = m.indices.lazy.filter { m[$0] }.map { $0 / w }
        guard let y0 = righe.first, let y1 = righe.max(), y1 > y0 else { return out }
        let alta = Double(y1 - y0 + 1)
        func inFondo(_ g: [Int]) -> Bool { let y = g.map { $0 / w }; return (Double(y.reduce(0, +)) / Double(g.count) - Double(y0)) / alta > 0.55 && Double(y.max()! - y.min()!) < 0.55 * alta }

        // il fondo arriva fino alla cornice, la cosa no: sta in mezzo. Un pezzo della sagoma che tocca la cornice ed e' ancora fondo (un grigio che schiarisce piano verso il pavimento) si toglie fin dove il colore salta
        var tolto = [Bool](repeating: false, count: n); pila = m.indices.filter { m[$0] && ($0 % w == 0 || $0 % w == w - 1 || $0 < w || $0 >= n - w) && sfondo($0) }
        func sfondo(_ i: Int) -> Bool { luce[i] > 0.8 && luce[i] < 1.25 && scarto[i] < 5 }
        for i in pila { tolto[i] = true }
        while let i = pila.popLast() { vicini(i) { j in if m[j], !tolto[j], sfondo(j), abs(luce[j] - luce[i]) < 0.016 { tolto[j] = true; pila.append(j) } } }
        if tolto.contains(true) { for i in 0..<n where tolto[i] { m[i] = false } }

        // 2. l'ombra per terra: fondo piu' scuro, dentro la sagoma, in basso. Se e' tanta non e' un'ombra: e' l'oggetto, che ha il colore del fondo
        for g in gruppi({ m[$0] && acqua[$0] && luce[$0] < 0.985 }) where g.count > n / 20_000 && inFondo(g) && Double(g.count) < 0.6 * prima { for i in g { m[i] = false }; out.ombra += Double(g.count) / prima }
        // l'ombra di un sole finto: bordo netto e azzurrina, come fuori sotto il cielo. Si toglie solo se sta per terra, sporge da un lato, e la cosa di azzurro non ha altro
        func celeste(_ i: Int) -> Bool { let q = i * 3, k = luce[i]; return k > 0.3 && k < 0.93 && scarto[i] > 8 && scarto[i] < 75 * k && liscia[q + 2] - k * fondo[2] > 5 && liscia[q] - k * fondo[0] < -4 }
        let celesti = gruppi({ m[$0] && celeste($0) }), azzurro = celesti.reduce(0) { $0 + $1.count }, mezzo = m.indices.lazy.filter { m[$0] }.map { Double($0 % w) }.reduce(0, +) / prima
        for g in celesti where g.count > n / 5_000 && Double(g.count) < 0.12 * prima && Double(azzurro - g.count) < 0.03 * prima && inFondo(g) {
            var orla = 0, fuori = 0, salto: Float = 0
            for i in g { var b = false, f = false; vicini(i) { j in if !m[j] { f = true }; if !celeste(j) || !m[j] { b = true } else { salto += abs(luce[j] - luce[i]) } }; if b { orla += 1 }; if f { fuori += 1 } }
            let x = g.reduce(0.0) { $0 + Double($1 % w) } / Double(g.count)
            if fuori * 10 > orla * 3, salto / Float(4 * g.count) < 0.03, abs(x - mezzo) > 0.2 * alta {
                for i in g { m[i] = false; tolto[i] = true }
                // e la penombra del suo bordo, pochi punti piu' chiari dell'ombra: resterebbe un filo
                let media = g.reduce(Float(0)) { $0 + luce[$1] } / Float(g.count); var orlo = g
                for _ in 0..<4 { var altri: [Int] = []; for i in orlo { vicini(i) { j in let q = j * 3, k = luce[j]; if m[j], k > media, liscia[q + 2] - k * fondo[2] > 1, liscia[q] - k * fondo[0] < -1 { m[j] = false; tolto[j] = true; altri.append(j) } } }; orlo = altri }
                out.ombra += Double(g.count) / prima
            }
        }
        // l'orlo sfumato di quel che si e' tolto: se torna dentro (qui sotto, 3) gli fa un anello attorno, e il passo 4 lo richiude come un buco
        var orlo = tolto.indices.filter { tolto[$0] }
        for _ in 0..<2 where !orlo.isEmpty { var altri: [Int] = []; for i in orlo { vicini(i) { j in if !m[j], !tolto[j] { tolto[j] = true; altri.append(j) } } }; orlo = altri }
        // il fondo pari pari rimasto dentro: un alone si toglie; se e' tanto, l'acqua e' entrata in una cosa che ha il colore del fondo
        let alone = m.indices.filter { m[$0] && acqua[$0] && luce[$0] >= 0.985 && scarto[$0] < 8 }
        if Double(alone.count) > 0.2 * prima { out.guasto = .bordo } else { for i in alone { m[i] = false } }

        func vuoti(_ g: [Int]) -> Int { g.reduce(0) { $0 + (abs(luce[$1] - 1) < 0.03 && scarto[$1] < 9 ? 1 : 0) } }
        // 3. un pezzo lasciato fuori: attaccato alla sagoma, e del fondo non ha niente
        for g in gruppi({ !m[$0] && !acqua[$0] && !tolto[$0] }) where Double(g.count) > 0.004 * prima && Double(g.count) < prima {
            guard g.contains(where: { i in var t = false; vicini(i) { if m[$0] { t = true } }; return t }) else { continue }
            if vuoti(g) * 10 >= g.count * 7 { continue }                         // fondo pari pari chiuso dentro: si guarda sotto
            let ombra = g.reduce(0) { $0 + (luce[$1] < 1.2 && scarto[$1] < 24 ? 1 : 0) }
            if inFondo(g), ombra * 10 > g.count * 6 { continue }                 // quel che resta di un'ombra col bordo netto
            for i in g { m[i] = true }
            out.aggiunto += Double(g.count) / prima
        }

        // 4. i buchi chiusi. Se dentro si vede il fondo pari pari e' un buco vero (un manico), ma sul bianco uno grande puo' essere una porta bianca
        for g in gruppi({ !m[$0] }) where !g.contains(where: { $0 % w == 0 || $0 % w == w - 1 || $0 < w || $0 >= n - w }) {
            if vuoti(g) * 10 >= g.count * 7 { if bianco, Double(g.count) > 0.05 * prima { out.guasto = .buchi }; continue }
            for i in g { m[i] = true }
            out.chiusi += Double(g.count) / prima
        }

        // 5. una cosa colorata sul bianco: il chiaro senza colore che si vede fra le sue stecche, o in una striscia lungo il bordo, e' il fondo con la sua ombra, non lei.
        // Vale solo se lei di chiaro senza colore non ne ha quasi (un metallo, una vela, un'ala restano come sono)
        if bianco {
            func piano(_ i: Int) -> Bool { let x = i % w, y = i / w; return x > 0 && y > 0 && x < w - 1 && y < h - 1 && abs(luce[i + 1] - luce[i - 1]) + abs(luce[i + w] - luce[i - w]) < 0.055 }
            let ora = m, dentro = Double(max(1, ora.reduce(0) { $0 + ($1 ? 1 : 0) }))
            let veli = gruppi { ora[$0] && luce[$0] > 0.84 && luce[$0] < 1.03 && scarto[$0] < 9 && piano($0) }
            let suoi = Double(ora.indices.reduce(0) { $0 + (ora[$1] && luce[$1] > 0.6 && scarto[$1] < 14 ? 1 : 0) } - veli.reduce(0) { $0 + $1.count })
            if suoi < 0.1 * dentro {
                for g in veli where Double(g.count) > 0.01 * dentro { for i in g { m[i] = false } }
                // dal bordo verso dentro, finche' e' chiaro e senza colore
                var fila = m.indices.filter { i in guard m[i] else { return false }; var f = false; vicini(i) { if !m[$0] { f = true } }; return f }
                for _ in 0..<max(4, min(w, h) / 40) { var poi: [Int] = []; for i in fila where m[i] && luce[i] > 0.62 && scarto[i] < 12 { m[i] = false; vicini(i) { if m[$0] { poi.append($0) } } }; fila = poi }
            }
            // l'ombra azzurrina del cielo, attaccata di lato in basso a una cosa che azzurra non e'
            func azzurra(_ i: Int) -> Bool { luce[i] > 0.45 && luce[i] < 0.97 && scarto[i] > 9 && scarto[i] < 34 && liscia[i * 3 + 2] > liscia[i * 3 + 1] + 4 && liscia[i * 3 + 1] > liscia[i * 3] + 4 }
            let adesso = m, blu = gruppi { adesso[$0] && azzurra($0) }, tutte = Double(blu.reduce(0) { $0 + $1.count })
            if tutte < 0.05 * dentro {
                for g in blu where Double(g.count) > 0.003 * dentro && inFondo(g) && g.contains(where: { i in var f = false; vicini(i) { if !adesso[$0] { f = true } }; return f }) { for i in g { m[i] = false } }
            }
        }

        // le briciole allargherebbero la cornice del ritaglio
        let pezzi = gruppi({ m[$0] }), grosso = pezzi.map(\.count).max() ?? 0
        for g in pezzi where g.count * 60 < grosso { for i in g { m[i] = false } }

        // 6. il bordo si vede? Si guarda quanto cambia l'immagine li' attorno
        var giro = 0, deboli = 0
        for i in 0..<n where m[i] && i % 2 == 0 {
            let x = i % w, y = i / w
            guard x > 4, y > 4, x < w - 5, y < h - 5, !m[i - 1] || !m[i + 1] || !m[i - w] || !m[i + w] else { continue }
            giro += 1
            var lo = [Float](repeating: 999, count: 3), hi = [Float](repeating: -1, count: 3)
            for b in stride(from: -4, through: 4, by: 2) { for a in stride(from: -4, through: 4, by: 2) { let q = (i + b * w + a) * 3; for c in 0..<3 { lo[c] = min(lo[c], liscia[q + c]); hi[c] = max(hi[c], liscia[q + c]) } } }
            if zip(hi, lo).map(-).max()! < 14 { deboli += 1 }
        }
        if giro > 0, Double(deboli) > 0.18 * Double(giro) { out.guasto = .bordo }

        // dove la sagoma e' cambiata il bordo nuovo si sfuma di un punto; dove no resta quello di Vision
        for i in 0..<n where m[i] != (sagoma[i] > 127) { out.maschera[i] = m[i] ? 255 : 0 }
        let netta = out.maschera
        for i in 0..<n where m[i] != (sagoma[i] > 127) || sagoma[i] < 250 && m[i] {
            var tutti = m[i], uno = false
            vicini(i) { if m[$0] { uno = true } else { tutti = false } }
            if tutti { out.maschera[i] = 255 } else if m[i], !uno { out.maschera[i] = 0 } else if m[i] != (sagoma[i] > 127) { var s = Int(netta[i]) * 2, t = 2; vicini(i) { s += Int(netta[$0]); t += 1 }; out.maschera[i] = UInt8(s / t) }
        }
        // attorno a quel che si e' tolto restava il bordo sfumato di prima: un filo chiaro nel vuoto
        for i in 0..<n where tolto[i] && !m[i] && out.maschera[i] > 0 { var t = false; vicini(i) { if m[$0] { t = true } }; if !t { out.maschera[i] = 0 } }
        return out
    }

    /// Il colore di mezzo della cornice; nil = attorno non c'e' un fondo tutto uguale, e allora non si tocca niente.
    static func colore(_ rgb: [UInt8], _ w: Int, _ h: Int) -> [Float]? {
        var q: [Int] = []
        for y in 0..<h { for x in 0..<w where x < 3 || y < 3 || x >= w - 3 || y >= h - 3 { q.append(y * w + x) } }
        let c = (0..<3).map { k in Float(q.map { rgb[$0 * 3 + k] }.sorted()[q.count / 2]) }
        let fuori = q.filter { i in (0..<3).contains { abs(Float(rgb[i * 3 + $0]) - c[$0]) > 45 } }.count
        return c.min()! > 40 && fuori * 5 < q.count ? c : nil
    }
    /// Media di 3x3: via i quadretti del JPEG.
    private static func sfuma(_ rgb: [UInt8], _ w: Int, _ h: Int) -> [Float] {
        var a = [Float](repeating: 0, count: rgb.count), o = a
        for y in 0..<h { for x in 0..<w { let l = max(0, x - 1), r = min(w - 1, x + 1); for k in 0..<3 { a[(y * w + x) * 3 + k] = (Float(rgb[(y * w + l) * 3 + k]) + Float(rgb[(y * w + x) * 3 + k]) + Float(rgb[(y * w + r) * 3 + k])) / 3 } } }
        for y in 0..<h { let s = max(0, y - 1) * w, g = min(h - 1, y + 1) * w; for x in 0..<w { for k in 0..<3 { o[(y * w + x) * 3 + k] = (a[(s + x) * 3 + k] + a[(y * w + x) * 3 + k] + a[(g + x) * 3 + k]) / 3 } } }
        return o
    }
}
