import Foundation

/// Un modello 3D libero, ridotto a sola forma: punti, triangoli e per ogni gruppo una delle nostre materie. Niente immagini, animazioni, indirizzi o testo del file di partenza.
struct Modello3D: Codable, Hashable, Sendable {
    struct Gruppo: Codable, Hashable, Sendable { var materia: String, triangoli: Int }
    /// Tre Int16 per punto (little endian, 32767 = 1) e tre UInt16 per triangolo, in base64.
    var punti: String, facce: String
    var gruppi: [Gruppo]
    var credito: SoggettoCreato.Credito
    /// Il nome inglese con cui si e' cercato: "Rifallo" riparte da qui.
    var inglese: String? = nil

    static let maxTriangoli = 12_000, maxPunti = 12_000, materie = ["grigio", "scuro", "metallo", "bianco", "nero", "colore"], maxGruppi = 6

    /// Come guastiModello di cs-modelli.js.
    var guasti: [String] {
        guard let p = Data(base64Encoded: punti), let f = Data(base64Encoded: facce) else { return ["modello: dati illeggibili"] }
        let n = p.count / 6, t = f.count / 6
        guard p.count % 6 == 0, f.count % 6 == 0, (4...Self.maxPunti).contains(n), (4...Self.maxTriangoli).contains(t) else { return ["modello: numero di punti o triangoli"] }
        guard (1...Self.maxGruppi).contains(gruppi.count), gruppi.allSatisfy({ Self.materie.contains($0.materia) && (1...Self.maxTriangoli).contains($0.triangoli) }), gruppi.map(\.triangoli).reduce(0, +) == t else { return ["modello: gruppi"] }
        guard f.withUnsafeBytes({ b in (0..<t * 3).allSatisfy { Int(UInt16(littleEndian: b.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self))) < n } }) else { return ["modello: triangolo senza punto"] }
        return credito.pagina.hasPrefix("https://") && !credito.autore.isEmpty && ["CC0", "CC BY 4.0"].contains(credito.licenza) ? [] : ["modello: credito"]
    }
}

/// Una rete di triangoli mentre si lavora. `m` = materia di ogni triangolo.
struct Rete3D {
    var p: [SIMD3<Double>] = [], t: [(Int, Int, Int)] = [], m: [Int] = []
}

/// Legge un GLB scaricato da un archivio. Il file e' un dato non fidato: ogni numero si controlla prima di usarlo, e tutto quello che non e' forma si ignora.
enum LettoreGLB {
    struct Guasto: Error, CustomStringConvertible { var description: String; init(_ s: String) { description = s } }
    static let maxPeso = 9_000_000, maxTriangoli = 400_000, maxNodi = 4_000

    /// Il colore di partenza serve solo a scegliere fra le nostre materie. nil = c'e' un'immagine, non si sa.
    struct Tinta { var c: SIMD3<Double>?, vetro = false }

    static func leggi(_ d: Data) throws -> (rete: Rete3D, tinte: [Tinta]) {
        guard d.count > 28, d.count <= maxPeso else { throw Guasto("peso") }
        let b = [UInt8](d)
        func u32(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 | Int(b[i + 2]) << 16 | Int(b[i + 3]) << 24 }
        guard u32(0) == 0x46546C67, u32(4) == 2 else { throw Guasto("non e' un GLB") }
        var i = 12, testo: Range<Int>?, bin = 0..<0
        while i + 8 <= b.count {
            let n = u32(i), k = u32(i + 4), r = i + 8
            guard n <= b.count - r else { throw Guasto("tagliato") }
            if k == 0x4E4F534A, testo == nil { testo = r..<r + n } else if k == 0x004E4942, bin.isEmpty { bin = r..<r + n }
            i = r + n
        }
        guard let testo, testo.count < 4_000_000, let j = try? JSONSerialization.jsonObject(with: Data(b[testo])) as? [String: Any] else { throw Guasto("intestazione") }
        // compressioni e trucchi che non sappiamo leggere: si passa a un altro modello
        let serve = Set(j["extensionsRequired"] as? [String] ?? [])
        guard serve.isSubset(of: ["KHR_materials_unlit", "KHR_materials_pbrSpecularGlossiness", "KHR_texture_transform", "KHR_mesh_quantization"]) else { throw Guasto("estensioni \(serve.sorted())") }
        func lista(_ k: String) -> [[String: Any]] { j[k] as? [[String: Any]] ?? [] }
        func int(_ x: Any?) -> Int? { (x as? NSNumber).flatMap { let v = $0.doubleValue; return v >= 0 && v < 1e9 && v == v.rounded() ? Int(v) : nil } }
        func num(_ x: Any?, _ quanti: Int) -> [Double]? { (x as? [NSNumber]).map { $0.map(\.doubleValue) }.flatMap { $0.count == quanti && $0.allSatisfy(\.isFinite) ? $0 : nil } }
        let accessi = lista("accessors"), viste = lista("bufferViews"), maglie = lista("meshes"), nodi = lista("nodes"), buffer = lista("buffers")
        guard buffer.first?["uri"] == nil else { throw Guasto("dati fuori dal file") }

        /// Dove stanno `count` elementi di `comp` numeri: inizio, passo, tipo.
        func accesso(_ k: Int?, comp: Int, tipo: String) throws -> (da: Int, passo: Int, quanti: Int, c: Int, normale: Bool) {
            guard let k, accessi.indices.contains(k), let a = accessi[k] as [String: Any]?, a["sparse"] == nil, a["type"] as? String == tipo, let n = int(a["count"]), let c = int(a["componentType"]),
                  let w = [5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4][c], let v = int(a["bufferView"]), viste.indices.contains(v), (int(viste[v]["buffer"]) ?? 0) == 0, n > 0, n <= 3 * maxTriangoli else { throw Guasto("accesso") }
            guard [viste[v]["byteOffset"], viste[v]["byteStride"], a["byteOffset"]].allSatisfy({ $0 == nil || int($0) != nil }) else { throw Guasto("posizione") }
            let o = (int(viste[v]["byteOffset"]) ?? 0) + (int(a["byteOffset"]) ?? 0), passo = int(viste[v]["byteStride"]) ?? w * comp
            guard passo >= w * comp, passo <= 252, o + passo * (n - 1) + w * comp <= bin.count else { throw Guasto("accesso fuori dal file") }
            return (bin.lowerBound + o, passo, n, c, a["normalized"] as? Bool == true)
        }
        func numero(_ o: Int, _ c: Int, _ normale: Bool) -> Double {
            switch c {
            case 5126: return Double(Float(bitPattern: UInt32(truncatingIfNeeded: u32(o))))
            case 5125: return Double(u32(o))
            case 5123: let v = Double(Int(b[o]) | Int(b[o + 1]) << 8); return normale ? v / 65535 : v
            case 5122: let v = Double(Int16(bitPattern: UInt16(b[o]) | UInt16(b[o + 1]) << 8)); return normale ? max(-1, v / 32767) : v
            case 5121: return normale ? Double(b[o]) / 255 : Double(b[o])
            default: let v = Double(Int8(bitPattern: b[o])); return normale ? max(-1, v / 127) : v
            }
        }
        typealias M = [Double]          // 4x4 per colonne, come nel file
        func per(_ a: M, _ b: M) -> M { var o = M(repeating: 0, count: 16); for c in 0..<4 { for r in 0..<4 { var s = 0.0; for k in 0..<4 { s += a[k * 4 + r] * b[c * 4 + k] }; o[c * 4 + r] = s } }; return o }
        func matrice(_ n: [String: Any]) -> M {
            if let m = num(n["matrix"], 16) { return m }
            let t = num(n["translation"], 3) ?? [0, 0, 0], s = num(n["scale"], 3) ?? [1, 1, 1], q = num(n["rotation"], 4) ?? [0, 0, 0, 1], (x, y, z, w) = (q[0], q[1], q[2], q[3])
            return [(1 - 2 * (y * y + z * z)) * s[0], 2 * (x * y + z * w) * s[0], 2 * (x * z - y * w) * s[0], 0, 2 * (x * y - z * w) * s[1], (1 - 2 * (x * x + z * z)) * s[1], 2 * (y * z + x * w) * s[1], 0, 2 * (x * z + y * w) * s[2], 2 * (y * z - x * w) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0, t[0], t[1], t[2], 1]
        }
        let tinte: [Tinta] = lista("materials").map { m in
            let r = m["pbrMetallicRoughness"] as? [String: Any], e = (m["extensions"] as? [String: Any])?["KHR_materials_pbrSpecularGlossiness"] as? [String: Any]
            let c = num(r?["baseColorFactor"], 4) ?? num(e?["diffuseFactor"], 4), immagine = r?["baseColorTexture"] != nil || e?["diffuseTexture"] != nil
            return Tinta(c: immagine ? nil : c.map { SIMD3($0[0], $0[1], $0[2]) } ?? SIMD3(repeating: 0.8), vetro: m["alphaMode"] as? String == "BLEND" && !immagine && (c?[3] ?? 1) < 0.5)
        } + [Tinta(c: nil)]
        var R = Rete3D(), visti = 0
        func maglia(_ k: Int, _ m: M) throws {
            guard maglie.indices.contains(k) else { throw Guasto("maglia") }
            // specchiato: i triangoli si girano, se no si vedrebbero da dentro
            let det = m[0] * (m[5] * m[10] - m[9] * m[6]) - m[4] * (m[1] * m[10] - m[9] * m[2]) + m[8] * (m[1] * m[6] - m[5] * m[2])
            for q in maglie[k]["primitives"] as? [[String: Any]] ?? [] where (int(q["mode"]) ?? 4) == 4 {
                let a = try accesso(int((q["attributes"] as? [String: Any])?["POSITION"]), comp: 3, tipo: "VEC3"), base = R.p.count, w = a.c == 5126 ? 4 : (a.c == 5122 || a.c == 5123 ? 2 : 1)
                guard base + a.quanti <= 3 * maxTriangoli else { throw Guasto("troppi punti") }
                for v in 0..<a.quanti {
                    let o = a.da + v * a.passo, x = numero(o, a.c, a.normale), y = numero(o + w, a.c, a.normale), z = numero(o + 2 * w, a.c, a.normale)
                    let P = SIMD3(m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14])
                    guard P.x.isFinite, P.y.isFinite, P.z.isFinite, abs(P.x) < 1e7, abs(P.y) < 1e7, abs(P.z) < 1e7 else { throw Guasto("punto infinito") }
                    R.p.append(P)
                }
                var I: [Int] = []
                if q["indices"] != nil {
                    let s = try accesso(int(q["indices"]), comp: 1, tipo: "SCALAR")
                    guard [5121, 5123, 5125].contains(s.c) else { throw Guasto("indici") }
                    I = (0..<s.quanti).map { Int(numero(s.da + $0 * s.passo, s.c, false)) }
                } else { I = Array(0..<a.quanti) }
                guard R.t.count + I.count / 3 <= maxTriangoli, I.allSatisfy({ $0 < a.quanti }) else { throw Guasto("troppi triangoli o indici sbagliati") }
                let mm = min(tinte.count - 1, int(q["material"]) ?? tinte.count - 1)
                for f in stride(from: 0, to: I.count - 2, by: 3) { R.t.append(det < 0 ? (base + I[f], base + I[f + 2], base + I[f + 1]) : (base + I[f], base + I[f + 1], base + I[f + 2])); R.m.append(mm) }
            }
        }
        func scendi(_ k: Int, _ su: M, _ fondo: Int) throws {
            visti += 1
            guard nodi.indices.contains(k), fondo < 64, visti <= maxNodi else { throw Guasto("nodi") }
            let m = per(su, matrice(nodi[k]))
            if let x = int(nodi[k]["mesh"]) { try maglia(x, m) }
            for f in nodi[k]["children"] as? [NSNumber] ?? [] { try scendi(int(f) ?? -1, m, fondo + 1) }
        }
        let uno: M = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], scene = lista("scenes"), s = int(j["scene"]) ?? 0
        guard scene.indices.contains(s) else { throw Guasto("scena") }
        for n in scene[s]["nodes"] as? [NSNumber] ?? [] { try scendi(int(n) ?? -1, uno, 0) }
        guard R.t.count >= 12 else { throw Guasto("vuoto") }
        return (R, tinte)
    }
}

/// Da un modello qualunque a uno dei nostri: senza pavimento, dritto, centrato, leggero, con le nostre materie.
enum Tornio {
    static func scatola(_ P: some Sequence<SIMD3<Double>>) -> (a: SIMD3<Double>, b: SIMD3<Double>) {
        var a = SIMD3(repeating: Double.infinity), b = SIMD3(repeating: -Double.infinity)
        for p in P { a = pointwiseMin(a, p); b = pointwiseMax(b, p) }
        return (a, b)
    }

    /// Punti uguali = un punto solo; via i triangoli senza area e quelli doppi.
    static func salda(_ r: Rete3D) -> Rete3D {
        let (a, b) = scatola(r.p), d = b - a, passo = max(d.x, d.y, d.z) / 60_000
        guard passo > 0, passo.isFinite else { return Rete3D() }
        return raggruppa(r) { p in let q = (p - a) / passo; return UInt64(q.x.rounded()) << 40 | UInt64(q.y.rounded()) << 20 | UInt64(q.z.rounded()) } rappresenta: { $0.first! }
    }
    private static func raggruppa(_ r: Rete3D, cella: (SIMD3<Double>) -> UInt64, rappresenta: ([Int]) -> Int) -> Rete3D {
        var dove: [UInt64: Int] = [:], gruppi: [[Int]] = [], nuovo = [Int](repeating: 0, count: r.p.count)
        for (i, p) in r.p.enumerated() { let c = cella(p); if let k = dove[c] { gruppi[k].append(i); nuovo[i] = k } else { dove[c] = gruppi.count; nuovo[i] = gruppi.count; gruppi.append([i]) } }
        var o = Rete3D(), visti = Set<SIMD3<Int32>>()
        let P = gruppi.map { r.p[rappresenta($0)] }
        for (t, m) in zip(r.t, r.m) {
            let (a, b, c) = (nuovo[t.0], nuovo[t.1], nuovo[t.2]), s = [a, b, c].sorted()
            guard a != b, b != c, a != c, visti.insert(SIMD3(Int32(s[0]), Int32(s[1]), Int32(s[2]))).inserted else { continue }
            o.t.append((a, b, c)); o.m.append(m)
        }
        // solo i punti che servono
        var usa = [Int](repeating: -1, count: P.count)
        for i in o.t.indices { func k(_ x: Int) -> Int { if usa[x] < 0 { usa[x] = o.p.count; o.p.append(P[x]) }; return usa[x] }; o.t[i] = (k(o.t[i].0), k(o.t[i].1), k(o.t[i].2)) }
        return o
    }

    /// I pezzi staccati fra loro (un punto in comune = stesso pezzo).
    static func pezzi(_ r: Rete3D) -> [[Int]] {
        var su = Array(r.p.indices)
        func capo(_ x: Int) -> Int { var x = x; while su[x] != x { su[x] = su[su[x]]; x = su[x] }; return x }
        for t in r.t { let a = capo(t.0); su[capo(t.1)] = a; su[capo(t.2)] = a }
        return Array(Dictionary(grouping: r.t.indices) { capo(r.t[$0].0) }.values)
    }
    static func senza(_ r: Rete3D, _ via: Set<Int>) -> Rete3D { var o = r; o.t = []; o.m = []; for i in r.t.indices where !via.contains(i) { o.t.append(r.t[i]); o.m.append(r.m[i]) }; return o }

    /// Molti modelli arrivano appoggiati su un pavimento o dentro una sfera di cielo: un pezzo piatto (o che avvolge tutto) molto piu' largo del resto non e' la cosa.
    static func senzaPavimento(_ r: Rete3D) -> Rete3D {
        var r = r
        for _ in 0..<3 {
            let Q = pezzi(r)
            guard Q.count > 1 else { return r }
            let B = Q.map { q in scatola(q.lazy.flatMap { [r.p[r.t[$0].0], r.p[r.t[$0].1], r.p[r.t[$0].2]] }) }
            func largo(_ k: Int) -> Double { let d = B[k].b - B[k].a; return max(d.x, d.y, d.z) }
            let g = B.indices.max { largo($0) < largo($1) }!, d = B[g].b - B[g].a, resto = B.indices.filter { $0 != g }
            let a = resto.map { B[$0].a }.reduce(B[resto[0]].a, pointwiseMin), b = resto.map { B[$0].b }.reduce(B[resto[0]].b, pointwiseMax), e = b - a, altri = resto.map { Q[$0].count }.reduce(0, +)
            let piatto = d.y < 0.03 * max(d.x, d.z) && Q[g].count < altri && e.y > 0.12 * max(e.x, e.z), avvolge = d.x > 2 * e.x && d.y > 2 * e.y && d.z > 2 * e.z && Q[g].count < altri
            guard (piatto && max(d.x, d.z) > 1.25 * max(e.x, e.z)) || avvolge else { return r }
            r = senza(r, Set(Q[g]))
        }
        return r
    }

    /// Celle di una griglia: di ogni cella resta il punto che sta meglio sulle facce vicine (somma dei quadrati delle distanze dai loro piani). La griglia piu' fitta che sta nel tetto.
    static func riduci(_ r: Rete3D, a tetto: Int) -> Rete3D {
        guard r.t.count > tetto else { return r }
        let (a, b) = scatola(r.p), d = b - a, lato = max(d.x, d.y, d.z)
        // quadriche: a2 ab ac ad b2 bc bd c2 cd d2
        var Q = [[Double]](repeating: [Double](repeating: 0, count: 10), count: r.p.count)
        for t in r.t {
            let p = r.p[t.0], u = r.p[t.1] - p, v = r.p[t.2] - p, n = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x), l = (n * n).sum().squareRoot()
            guard l > 0 else { continue }
            let k = n / l, w = -(k * p).sum(), q = [k.x * k.x, k.x * k.y, k.x * k.z, k.x * w, k.y * k.y, k.y * k.z, k.y * w, k.z * k.z, k.z * w, w * w]
            for i in [t.0, t.1, t.2] { for j in 0..<10 { Q[i][j] += q[j] * l } }
        }
        func prova(_ n: Double) -> Rete3D {
            let k = n / lato
            return raggruppa(r) { p in let q = (p - a) * k; return UInt64(q.x) << 40 | UInt64(q.y) << 20 | UInt64(q.z) } rappresenta: { g in
                guard g.count > 2 else { return g[0] }
                var s = [Double](repeating: 0, count: 10)
                for i in g { for j in 0..<10 { s[j] += Q[i][j] } }
                func costo(_ i: Int) -> Double { let p = r.p[i]; return s[0] * p.x * p.x + 2 * s[1] * p.x * p.y + 2 * s[2] * p.x * p.z + 2 * s[3] * p.x + s[4] * p.y * p.y + 2 * s[5] * p.y * p.z + 2 * s[6] * p.y + s[7] * p.z * p.z + 2 * s[8] * p.z + s[9] }
                // il centro della cella vale quanto l'errore: senza, i punti si ammucchiano sugli spigoli
                return g.min { costo($0) < costo($1) }!
            }
        }
        var giu = 8.0, su = 1024.0, meglio = prova(giu)
        for _ in 0..<9 { let n = (giu * su).squareRoot(), x = prova(n); if x.t.count <= tetto { giu = n; if x.t.count > meglio.t.count { meglio = x } } else { su = n } }
        return meglio
    }

    /// Largo e di faccia: chi guarda deve vedere il lato lungo. Quello che sta sdraiato e sottile (una chitarra, una chiave) si alza in piedi.
    static func raddrizza(_ r: Rete3D, verso: Int = 0) -> Rete3D {
        var o = r
        let (a, b) = scatola(r.p), d = b - a
        if d.y < 0.2 * min(d.x, d.z) { o.p = o.p.map { SIMD3($0.x, -$0.z, $0.y) } }
        let (c, e) = scatola(o.p), f = e - c
        if f.z > 1.25 * f.x { o.p = o.p.map { SIMD3($0.z, $0.y, -$0.x) } }
        for _ in 0..<verso { o.p = o.p.map { SIMD3($0.z, $0.y, -$0.x) } }
        return o
    }

    /// La materia nostra piu' vicina al colore di partenza. Il pezzo piu' grande resta grigio come gli altri oggetti: lui si accende.
    static func materie(_ r: Rete3D, _ T: [LettoreGLB.Tinta]) -> [String] {
        var area = [Double](repeating: 0, count: T.count)
        for (t, m) in zip(r.t, r.m) { let p = r.p[t.0], u = r.p[t.1] - p, v = r.p[t.2] - p, n = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x); area[m] += (n * n).sum().squareRoot() }
        let tot = max(area.reduce(0, +), 1e-12), primo = area.indices.max { area[$0] < area[$1] }!
        return T.enumerated().map { i, t in
            guard i != primo, let c = t.c else { return "grigio" }
            if t.vetro { return "bianco" }
            let l = 0.3 * c.x + 0.55 * c.y + 0.15 * c.z, s = c.max() - c.min()
            if s > 0.35, c.x > c.z, area[i] / tot < 0.3 { return "colore" }
            return l < 0.02 ? "nero" : l < 0.16 ? "scuro" : l > 0.72 ? "bianco" : "grigio"
        }
    }

    static func fai(_ d: Data, credito: SoggettoCreato.Credito, inglese: String? = nil, verso: Int = 0) throws -> Modello3D {
        let (grezza, tinte) = try LettoreGLB.leggi(d)
        var r = riduci(raddrizza(senzaPavimento(salda(grezza)), verso: verso), a: Modello3D.maxTriangoli)
        guard r.t.count >= 12 else { throw LettoreGLB.Guasto("non resta niente") }
        let nomi = materie(r, tinte)
        // rivolto in dentro: volume negativo
        let v = r.t.reduce(0.0) { s, t in let (a, b, c) = (r.p[t.0], r.p[t.1], r.p[t.2]); return s + a.x * (b.y * c.z - b.z * c.y) - a.y * (b.x * c.z - b.z * c.x) + a.z * (b.x * c.y - b.y * c.x) }
        if v < 0 { r.t = r.t.map { ($0.0, $0.2, $0.1) } }
        let (a, b) = scatola(r.p), c = (a + b) / 2, k = 2 / max((b - a).max(), 1e-12)
        guard r.p.count <= Modello3D.maxPunti else { throw LettoreGLB.Guasto("troppi pezzi staccati") }
        var P = Data(capacity: r.p.count * 6), F = Data(capacity: r.t.count * 6), G: [Modello3D.Gruppo] = []
        for p in r.p { let q = (p - c) * k; for x in [q.x, q.y, q.z] { withUnsafeBytes(of: Int16((x * 32767).rounded()).littleEndian) { P.append(contentsOf: $0) } } }
        for m in Modello3D.materie {
            var n = 0
            for (i, t) in r.t.enumerated() where nomi[r.m[i]] == m { n += 1; for x in [t.0, t.1, t.2] { withUnsafeBytes(of: UInt16(x).littleEndian) { F.append(contentsOf: $0) } } }
            if n > 0 { G.append(.init(materia: m, triangoli: n)) }
        }
        let o = Modello3D(punti: P.base64EncodedString(), facce: F.base64EncodedString(), gruppi: G, credito: credito, inglese: inglese)
        if let g = o.guasti.first { throw LettoreGLB.Guasto(g) }
        return o
    }
}
