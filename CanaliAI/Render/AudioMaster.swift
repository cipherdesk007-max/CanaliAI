import Foundation

// Audio dei video: base comune, pulizia della voce, mixaggio e master.
// Solo Foundation: lo stesso codice si compila e si prova anche su Linux (tools/tests/audio).

/// Frequenza interna 48 kHz: un fotogramma a 30 fps = 1600 campioni esatti, niente deriva tra audio e video.
enum AudioClock {
    static let sampleRate = 48_000
    static let rate = 48_000.0
    static let fps = 30
    static let samplesPerFrame = 1_600
}

/// Su Apple FileHandle crea oggetti autorilasciati: senza svuotarli a ogni blocco la memoria cresce con la durata del video.
@inline(__always) func pooled<T>(_ body: () throws -> T) rethrows -> T {
    #if canImport(ObjectiveC)
    return try autoreleasepool(invoking: body)
    #else
    return try body()
    #endif
}

struct StereoBuffer {
    var l: [Float]
    var r: [Float]
    init(count: Int) { l = [Float](repeating: 0, count: max(0, count)); r = l }
    var count: Int { l.count }
}

/// Generatore casuale con seme (SplitMix64): stesso seme = stesso audio, bit per bit.
struct AudioRandom {
    private var state: UInt64
    init(_ seed: Int, _ salt: Int = 0) {
        state = UInt64(bitPattern: Int64(seed)) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(bitPattern: Int64(salt)) &* 0xD1B5_4A32_D192_ED03
    }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0..<1
    mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992.0 }
    /// -1..<1
    mutating func bipolar() -> Double { unit() * 2 - 1 }
    mutating func int(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }
}

@inline(__always) func dbToGain(_ db: Double) -> Double { pow(10, db / 20) }
@inline(__always) func gainToDb(_ g: Double) -> Double { 20 * log10(max(g, 1e-9)) }

struct Biquad {
    var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    private var z1 = 0.0, z2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }
    @inline(__always) mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
    static func highPass(_ f: Double, q: Double = 0.7071) -> Biquad {
        let w = 2 * Double.pi * f / AudioClock.rate, c = cos(w), al = sin(w) / (2 * q), a0 = 1 + al
        return Biquad(b0: (1 + c) / 2 / a0, b1: -(1 + c) / a0, b2: (1 + c) / 2 / a0, a1: -2 * c / a0, a2: (1 - al) / a0)
    }
    static func highShelf(_ f: Double, gainDb: Double) -> Biquad {
        let a = pow(10, gainDb / 40), w = 2 * Double.pi * f / AudioClock.rate, c = cos(w)
        let al = sin(w) / 2 * sqrt(2.0), s = 2 * sqrt(a) * al
        let a0 = (a + 1) - (a - 1) * c + s
        return Biquad(b0: a * ((a + 1) + (a - 1) * c + s) / a0, b1: -2 * a * ((a - 1) + (a + 1) * c) / a0,
                      b2: a * ((a + 1) + (a - 1) * c - s) / a0, a1: 2 * ((a - 1) - (a + 1) * c) / a0,
                      a2: ((a + 1) - (a - 1) * c - s) / a0)
    }
}

// MARK: - Misura del volume (ITU-R BS.1770 / EBU R128)

/// Volume integrato in LUFS, a flusso: filtro K, blocchi da 400 ms sovrapposti al 75%, soglia assoluta e relativa.
struct LoudnessMeter {
    private var s1l = LoudnessMeter.stage1, s1r = LoudnessMeter.stage1
    private var s2l = LoudnessMeter.stage2, s2r = LoudnessMeter.stage2
    private var hopEnergy = 0.0, hopCount = 0
    private var hops: [Double] = []
    private static let hop = AudioClock.sampleRate / 10
    private static let stage1 = Biquad(b0: 1.53512485958697, b1: -2.69169618940638, b2: 1.19839281085285,
                                       a1: -1.69065929318241, a2: 0.73248077421585)
    private static let stage2 = Biquad(b0: 1, b1: -2, b2: 1, a1: -1.99004745483398, a2: 0.99007225036621)

    mutating func add(_ l: Float, _ r: Float) {
        let a = s2l.process(s1l.process(Double(l))), b = s2r.process(s1r.process(Double(r)))
        hopEnergy += a * a + b * b
        hopCount += 1
        if hopCount == Self.hop { hops.append(hopEnergy / Double(Self.hop)); hopEnergy = 0; hopCount = 0 }
    }
    /// nil se il materiale e' silenzio o piu' corto di 400 ms.
    var integrated: Double? {
        guard hops.count >= 4 else { return nil }
        var blocks: [Double] = []
        for i in 0...(hops.count - 4) { blocks.append((hops[i] + hops[i + 1] + hops[i + 2] + hops[i + 3]) / 4) }
        let loud: (Double) -> Double = { -0.691 + 10 * log10(max($0, 1e-12)) }
        let abs = blocks.filter { loud($0) > -70 }
        guard !abs.isEmpty else { return nil }
        let gate = loud(abs.reduce(0, +) / Double(abs.count)) - 10
        let rel = abs.filter { loud($0) > gate }
        return rel.isEmpty ? nil : loud(rel.reduce(0, +) / Double(rel.count))
    }
}

// MARK: - Limitatore a picco reale

/// Limitatore con 5 ms di anticipo sul picco reale (sovracampionamento 4x): non supera mai il tetto e non scricchiola.
struct TruePeakLimiter {
    private static let look = 240
    private static let taps = 12
    /// Coefficienti polifase (3 fasi intermedie x 12) di una sinc con finestra di Hann.
    private static let phases: [[Float]] = (1...3).map { p in
        let frac = Double(p) / 4
        var h = (0..<taps).map { k -> Double in
            let x = Double(k) - Double(taps / 2 - 1) - frac
            let s = abs(x) < 1e-9 ? 1 : sin(Double.pi * x) / (Double.pi * x)
            return s * (0.5 + 0.5 * cos(Double.pi * x / Double(taps / 2 + 1)))
        }
        let sum = h.reduce(0, +)
        h = h.map { $0 / sum }
        return h.map { Float($0) }
    }
    private let ceiling: Float
    private let release: Float
    private var dl: [Float], dr: [Float], gains: [Float], held: [Float]
    private var pos = 0
    private var hl = [Float](repeating: 0, count: 24), hr = [Float](repeating: 0, count: 24), hp = 0
    private var minVal: Float = 1, minAge = 0
    private var env: Float = 1
    private var boxSum: Double
    private(set) var maxReductionDb = 0.0
    /// Ritardo totale: anticipo + ritardo del filtro che cerca il picco.
    static let latency = look + taps / 2

    init(ceilingDb: Double, releaseMs: Double = 60) {
        ceiling = Float(dbToGain(ceilingDb))
        release = Float(1 - exp(-1 / (releaseMs / 1000 * AudioClock.rate)))
        dl = [Float](repeating: 0, count: Self.latency)
        dr = dl
        gains = [Float](repeating: 1, count: Self.look)
        held = gains
        boxSum = Double(Self.look)
    }

    mutating func process(_ l: Float, _ r: Float) -> (Float, Float) {
        // picco reale attorno al campione di 6 posti fa
        let n = Self.taps
        hl[hp] = l; hl[hp + n] = l; hr[hp] = r; hr[hp + n] = r
        hp = (hp + 1) % n
        var peak = max(abs(hl[hp + n / 2 - 1]), abs(hr[hp + n / 2 - 1]))
        for h in Self.phases {
            var a: Float = 0, b: Float = 0
            for k in 0..<n { a += hl[hp + k] * h[k]; b += hr[hp + k] * h[k] }
            peak = max(peak, abs(a), abs(b))
        }
        let need: Float = peak > ceiling ? ceiling / peak : 1
        // minimo mobile sulla finestra di anticipo
        let gi = pos % Self.look
        held[gi] = need
        if need <= minVal { minVal = need; minAge = 0 } else {
            minAge += 1
            if minAge >= Self.look {
                minVal = 1; minAge = 0
                for k in 0..<Self.look {   // dal piu' recente al piu' vecchio
                    let v = held[(gi - k + Self.look) % Self.look]
                    if v < minVal { minVal = v; minAge = k }
                }
            }
        }
        env = minVal < env ? minVal : env + (minVal - env) * release
        // media mobile: la discesa diventa una rampa di 5 ms
        boxSum += Double(env) - Double(gains[gi])
        gains[gi] = env
        let g = min(1, Float(boxSum / Double(Self.look)))
        maxReductionDb = min(maxReductionDb, gainToDb(Double(g)))
        let di = pos % Self.latency
        let out = (dl[di] * g, dr[di] * g)
        dl[di] = l; dr[di] = r
        pos += 1
        return out
    }
}

// MARK: - Pulizia della voce

enum VoiceChain {
    /// Toglie il silenzio iniziale e finale (sotto -45 dB rispetto al picco), lasciando 30 ms.
    /// Restituisce anche quanti campioni sono stati tolti all'inizio, per spostare i tempi delle parole.
    static func trim(_ x: [Float]) -> (samples: [Float], removedAtStart: Int) {
        let win = AudioClock.sampleRate / 200
        guard x.count > win * 4 else { return (x, 0) }
        let level = rmsWindows(x, win)
        let gate = max((level.max() ?? 0) * Float(dbToGain(-45)), 0.0004)
        guard let a = level.firstIndex(where: { $0 > gate }), let b = level.lastIndex(where: { $0 > gate }) else { return ([], 0) }
        let keep = AudioClock.sampleRate * 30 / 1000
        let s = max(0, a * win - keep), e = min(x.count, (b + 1) * win + keep)
        return (Array(x[s..<e]), s)
    }

    /// Taglio dei bassi a 80 Hz, compressione 3:1, un po' di chiarezza sugli alti, volume uguale per ogni frase,
    /// micro-dissolvenze ai bordi (niente clic).
    static func process(_ x: [Float], targetRmsDb: Double = -20) -> [Float] {
        guard !x.isEmpty else { return x }
        var y = x
        // porta la frase a un livello noto, cosi' la soglia del compressore vale per ogni voce
        normalize(&y, targetRmsDb: targetRmsDb)
        var hp = Biquad.highPass(80), hs = Biquad.highShelf(3_500, gainDb: 2)
        let att = 1 - exp(-1 / (0.005 * AudioClock.rate)), rel = 1 - exp(-1 / (0.080 * AudioClock.rate))
        var env = 0.0
        for i in y.indices {
            let v = hp.process(Double(y[i]))
            let a = v * v
            env += (a - env) * (a > env ? att : rel)
            let over = 10 * log10(max(env, 1e-10)) + 18
            let g = over > 0 ? dbToGain(-over * (1 - 1 / 3.0)) : 1
            y[i] = Float(hs.process(v * g))
        }
        normalize(&y, targetRmsDb: targetRmsDb)
        let f = min(AudioClock.sampleRate / 100, y.count / 2)
        for i in 0..<f {
            let g = Float(i) / Float(f)
            y[i] *= g; y[y.count - 1 - i] *= g
        }
        return y
    }

    /// RMS calcolato solo dove c'e' voce (finestre da 20 ms oltre -35 dB dal picco).
    static func speechRmsDb(_ x: [Float]) -> Double {
        let lv = rmsWindows(x, AudioClock.sampleRate / 50)
        let top = lv.max() ?? 0
        guard top > 0.00001 else { return -100 }
        let act = lv.filter { $0 > top * 0.0178 }
        let e = act.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(max(1, act.count))
        return 10 * log10(max(e, 1e-10))
    }

    private static func normalize(_ x: inout [Float], targetRmsDb: Double) {
        let now = speechRmsDb(x)
        guard now > -90 else { return }
        let g = Float(dbToGain(min(40, targetRmsDb - now)))
        for i in x.indices { x[i] *= g }
    }

    static func rmsWindows(_ x: [Float], _ win: Int) -> [Float] {
        var out: [Float] = []
        out.reserveCapacity(x.count / win + 1)
        var i = 0
        while i < x.count {
            let e = min(x.count, i + win)
            var s: Float = 0
            for k in i..<e { s += x[k] * x[k] }
            out.append((s / Float(e - i)).squareRoot())
            i = e
        }
        return out
    }
}

// MARK: - Mixaggio e master

/// Risultato misurato del master: finisce nel registro dell'app, cosi' i problemi di volume si vedono.
struct MasterReport: Codable {
    var lufs: Double
    var gainDb: Double
    var limiterDb: Double
    var voiceLufs: Double?
    var musicLufs: Double?
    /// Livello della musica rispetto alla voce mentre si parla (LU, negativo).
    var musicUnderVoice: Double?
}

/// Unisce voce (mono, al centro), musica ed effetti (stereo) e porta tutto a -14 LUFS senza superare -1.5 dBTP.
/// La musica passa da un file temporaneo e il resto si ricalcola a blocchi: la memoria non cresce con la durata.
final class AudioMaster {
    static let targetLufs = -14.0
    /// mezzo dB sotto il limite di -1 dBTP: la codifica AAC puo' alzare un po' i picchi.
    static let ceilingDb = -1.5
    /// Musica rispetto alla voce nelle pause (LU) e abbassamento ulteriore mentre si parla (dB): bassi e resto.
    static let musicInGaps = -8.0
    static let duckLowDb = -10.0, duckHighDb = -12.0
    static let sfxDuckDb = -4.0
    static let block = 4_096
    private static let ctrl = AudioClock.sampleRate / 200   // curva di volume ogni 5 ms

    private let voice: [Float]
    private let plan: MusicPlan?
    private let cues: [SFXCue]
    private let bank: SFXBank
    private let total: Int
    private let fade: Double
    private let temp: URL

    /// - Parameters:
    ///   - voice: traccia vocale completa a 48 kHz, lunga quanto il video.
    ///   - temp: file temporaneo per la musica (viene cancellato alla fine).
    init(voice: [Float], plan: MusicPlan?, cues: [SFXCue], bank: SFXBank, fadeOut: Double, temp: URL) {
        self.voice = voice; self.plan = plan; self.cues = cues; self.bank = bank
        self.total = voice.count; self.fade = fadeOut; self.temp = temp
    }

    enum Stem { case all, voice, music, sfx }

    /// Scrive il master a blocchi in `sink` (sinistra, destra).
    func render(sink: ([Float], [Float]) throws -> Void) throws -> MasterReport {
        defer { try? FileManager.default.removeItem(at: temp) }
        var vm = LoudnessMeter()
        for v in voice { vm.add(v, v) }
        let voiceLufs = vm.integrated
        // 1) musica su file, misurandola
        var musicGain = 0.0
        var musicLufs: Double?
        if let plan {
            let m = try renderMusic(plan)
            musicLufs = m
            if let m { musicGain = dbToGain(min(30, (voiceLufs ?? -22) + (voiceLufs == nil ? 0 : Self.musicInGaps) - m)) }
        }
        let duck = duckCurve()
        // 2) misura del mix, poi con il limitatore: il guadagno si corregge finche' il volume finale e' quello voluto
        var pre = LoudnessMeter()
        try mix(.all, musicGain: musicGain, duck: duck) { l, r in for i in l.indices { pre.add(l[i], r[i]) } }
        var gain = pre.integrated.map { min(30, Self.targetLufs - $0) } ?? 0
        for _ in 0..<2 where pre.integrated != nil {
            var post = LoudnessMeter()
            _ = try limited(gain: gain, musicGain: musicGain, duck: duck) { l, r in for i in l.indices { post.add(l[i], r[i]) } }
            guard let got = post.integrated, abs(got - Self.targetLufs) > 0.1 else { break }
            gain += min(3, Self.targetLufs - got)
        }
        // 3) scrittura
        var fin = LoudnessMeter()
        let red = try limited(gain: gain, musicGain: musicGain, duck: duck) { l, r in
            for i in l.indices { fin.add(l[i], r[i]) }
            try sink(l, r)
        }
        let under = try musicUnderVoice(musicGain: musicGain, duck: duck)
        return MasterReport(lufs: fin.integrated ?? -70, gainDb: gain, limiterDb: red, voiceLufs: voiceLufs,
                            musicLufs: musicLufs, musicUnderVoice: under)
    }

    // MARK: musica su file

    private func renderMusic(_ plan: MusicPlan) throws -> Double? {
        _ = FileManager.default.createFile(atPath: temp.path, contents: nil)
        let h = try FileHandle(forWritingTo: temp)
        defer { try? h.close() }
        let eng = MusicEngine(plan: plan)
        var meter = LoudnessMeter()
        var done = 0
        var inter = [Float](repeating: 0, count: Self.block * 2)
        while done < total {
            let n = min(Self.block, total - done)
            let b = eng.next(n)
            for i in 0..<n { inter[2 * i] = b.l[i]; inter[2 * i + 1] = b.r[i]; meter.add(b.l[i], b.r[i]) }
            try pooled { try h.write(contentsOf: inter.withUnsafeBytes { Data($0.prefix(n * 8)) }) }
            done += n
        }
        return meter.integrated
    }

    // MARK: ducking

    /// 0 = musica piena, 1 = musica abbassata. Attivita' della voce a finestre di 20 ms, tenuta di 150 ms
    /// (niente "pompaggio" tra le parole), 60 ms di anticipo, attacco 40 ms, rilascio con costante di 200 ms (circa 400 ms in tutto).
    private func duckCurve() -> [Float] {
        let n = total / Self.ctrl + 2
        let lv = VoiceChain.rmsWindows(voice, AudioClock.sampleRate / 50)
        let gate = Float(dbToGain(-40))
        var active = [Bool](repeating: false, count: n)
        for (i, v) in lv.enumerated() where v > gate {
            let a = max(0, i * 4 - 12), b = min(n - 1, i * 4 + 4 + 30)
            if a <= b { for k in a...b { active[k] = true } }
        }
        let att = Float(1 - exp(-0.005 / 0.040)), rel = Float(1 - exp(-0.005 / 0.200))
        var out = [Float](repeating: 0, count: n)
        // il primo colpo e' a volume pieno: per 0,3 s la musica non si abbassa
        var e: Float = 0
        for i in 0..<n {
            let t: Float = active[i] && i >= 40 ? 1 : 0
            e += (t - e) * (t > e ? att : rel)
            out[i] = e
        }
        return out
    }

    // MARK: passate

    private func mix(_ stem: Stem, musicGain: Double, duck: [Float], sink: ([Float], [Float]) throws -> Void) throws {
        var file: FileHandle?
        if plan != nil, stem == .all || stem == .music { file = try FileHandle(forReadingFrom: temp) }
        defer { try? file?.close() }
        let placed = stem == .all || stem == .sfx ? cues.map { ($0, bank.buffer($0.kind)) } : []
        let k = Float(1 - exp(-2 * Double.pi * 250 / AudioClock.rate))
        var lpL: Float = 0, lpR: Float = 0
        let mg = Float(musicGain)
        let dLow = Self.duckLowDb, dHigh = Self.duckHighDb
        let fadeN = max(1, Int(fade * AudioClock.rate))
        var pos = 0
        while pos < total {
            let n = min(Self.block, total - pos)
            var l = [Float](repeating: 0, count: n), r = l
            if stem == .all || stem == .voice {
                for i in 0..<n { l[i] = voice[pos + i]; r[i] = l[i] }
            }
            // copiata subito in un vettore Swift: fuori da `pooled` non resta niente di autorilasciato
            let music: [Float] = try pooled {
                guard let data = try file?.read(upToCount: n * 8), data.count == n * 8 else { return [] }
                return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            }
            if !music.isEmpty {
                music.withUnsafeBufferPointer { p in
                    var i = 0
                    while i < n {
                        // guadagno calcolato ogni 16 campioni e interpolato
                        let g0 = duckAt(duck, pos + i), g1 = duckAt(duck, pos + i + 16)
                        let lo0 = Float(dbToGain(dLow * g0)), lo1 = Float(dbToGain(dLow * g1))
                        let hi0 = Float(dbToGain(dHigh * g0)), hi1 = Float(dbToGain(dHigh * g1))
                        for j in 0..<min(16, n - i) {
                            let x = Float(j) / 16
                            let lo = (lo0 + (lo1 - lo0) * x) * mg, hi = (hi0 + (hi1 - hi0) * x) * mg
                            let a = p[2 * (i + j)], b = p[2 * (i + j) + 1]
                            lpL += (a - lpL) * k; lpR += (b - lpR) * k
                            let f = min(1, Float(total - pos - i - j) / Float(fadeN))
                            l[i + j] += (lpL * lo + (a - lpL) * hi) * f
                            r[i + j] += (lpR * lo + (b - lpR) * hi) * f
                        }
                        i += 16
                    }
                }
            }
            for (c, b) in placed {
                let s = Int((c.t * AudioClock.rate).rounded()) - b.anchor
                let a = max(0, pos - s), e = min(b.audio.count, pos + n - s)
                if a >= e { continue }
                let g = dbToGain(c.gainDb)
                for i in a..<e {
                    let o = s + i
                    let d = Float(g * dbToGain(Self.sfxDuckDb * duckAt(duck, o))) * min(1, Float(total - o) / Float(fadeN))
                    l[o - pos] += b.audio.l[i] * d
                    r[o - pos] += b.audio.r[i] * d
                }
            }
            try sink(l, r)
            pos += n
        }
    }

    @inline(__always) private func duckAt(_ d: [Float], _ s: Int) -> Double {
        let i = s / Self.ctrl
        guard i + 1 < d.count else { return Double(d.last ?? 0) }
        let f = Float(s % Self.ctrl) / Float(Self.ctrl)
        return Double(d[i] + (d[i + 1] - d[i]) * f)
    }

    private func limited(gain: Double, musicGain: Double, duck: [Float], sink: ([Float], [Float]) throws -> Void) throws -> Double {
        var lim = TruePeakLimiter(ceilingDb: Self.ceilingDb)
        let g = Float(dbToGain(gain))
        var skip = TruePeakLimiter.latency
        try mix(.all, musicGain: musicGain, duck: duck) { l, r in
            var ol: [Float] = [], or: [Float] = []
            ol.reserveCapacity(l.count); or.reserveCapacity(l.count)
            for i in l.indices {
                let o = lim.process(l[i] * g, r[i] * g)
                if skip > 0 { skip -= 1 } else { ol.append(o.0); or.append(o.1) }
            }
            if !ol.isEmpty { try sink(ol, or) }
        }
        var tl: [Float] = [], tr: [Float] = []
        for _ in 0..<min(total, TruePeakLimiter.latency) { let o = lim.process(0, 0); tl.append(o.0); tr.append(o.1) }
        try sink(tl, tr)
        return lim.maxReductionDb
    }

    /// Volume della musica (gia' abbassata) nei momenti in cui si parla, confrontato con la voce.
    private func musicUnderVoice(musicGain: Double, duck: [Float]) throws -> Double? {
        guard plan != nil else { return nil }
        var mm = LoudnessMeter(), vm = LoudnessMeter()
        var pos = 0
        try mix(.music, musicGain: musicGain, duck: duck) { l, r in
            for i in l.indices {
                if duckAt(duck, pos + i) > 0.9 { mm.add(l[i], r[i]); vm.add(voice[pos + i], voice[pos + i]) }
            }
            pos += l.count
        }
        guard let m = mm.integrated, let v = vm.integrated else { return nil }
        return m - v
    }

    /// Singole tracce, solo per le prove (stessi guadagni del master).
    func stems(_ s: Stem, sink: ([Float], [Float]) throws -> Void) throws {
        defer { try? FileManager.default.removeItem(at: temp) }
        var vm = LoudnessMeter()
        for v in voice { vm.add(v, v) }
        var g = 0.0
        if let plan, let m = try renderMusic(plan) { g = dbToGain(min(30, (vm.integrated ?? -22) + (vm.integrated == nil ? 0 : Self.musicInGaps) - m)) }
        try mix(s, musicGain: g, duck: duckCurve(), sink: sink)
    }
}
