import Foundation

// Musica originale generata sul telefono: nessun file scaricato, nessun diritto di terzi.
// Il "kit" (strumenti e ritmo) viene dal look del video, tempo e tonalita' dall'atmosfera, il resto dal seme.

/// Atmosfera del video. I nomi coincidono con quelli del look system; un nome sconosciuto diventa nil.
enum MusicMood: String, Codable, CaseIterable {
    case energetic, tense, calm, epic, warm, mysterious
}

/// Gli 8 generi musicali, uno per look.
enum MusicKit: String, Codable, CaseIterable {
    case neon, cinematic, documentary, pastel, synthwave, nature, blueprint, luxury

    /// Senza look si sceglie tra i generi adatti all'atmosfera, cosi' i video non suonano mai tutti uguali.
    static func pick(look: String?, mood: MusicMood, seed: Int) -> MusicKit {
        if let look, let k = MusicKit(rawValue: look.lowercased()) { return k }
        let c: [MusicKit] = switch mood {
        case .energetic: [.neon, .synthwave, .blueprint]
        case .tense: [.cinematic, .blueprint, .neon]
        case .calm: [.nature, .documentary, .pastel]
        case .epic: [.cinematic, .synthwave]
        case .warm: [.pastel, .luxury, .documentary]
        case .mysterious: [.blueprint, .cinematic, .nature]
        }
        var r = AudioRandom(seed, 11)
        return c[r.int(c.count)]
    }
}

/// Tutte le decisioni musicali di un video. Calcolato prima della voce (serve il tempo per i tagli), completato dopo.
struct MusicPlan: Codable, Hashable {
    enum Part: String, Codable { case hook, light, groove, full, breakdown, final }
    var kit: MusicKit
    var mood: MusicMood
    var seed: Int
    var framesPerBeat: Int
    /// Nota fondamentale (semitoni da Do) e scala.
    var root: Int
    var scale: [Int]
    var mode: String
    var progression: [Int]
    var drumVariant: Int
    var total: Double = 0
    /// Una voce per battuta da 4 tempi.
    var bars: [Part] = []
    /// Battute in cui inizia un capitolo (piatto + variazione).
    var accents: [Int] = []

    var bpm: Double { 1_800 / Double(framesPerBeat) }
    var beatSeconds: Double { Double(framesPerBeat) / 30 }
    var beatSamples: Int { framesPerBeat * AudioClock.samplesPerFrame }
    /// Firma per non ripetere la stessa musica in due video di fila.
    var signature: String {
        "\(kit.rawValue):\(Int(bpm.rounded())):\(root)\(mode):\(progression.map(String.init).joined(separator: "-")):\(drumVariant)"
    }
    var beats: [Double] {
        let n = Int((total / beatSeconds).rounded(.down))
        return (0...max(0, n)).map { Double($0) * beatSeconds }.filter { $0 < total }
    }

    /// Un tempo e' sempre un numero intero di fotogrammi: 69, 75, 90, 100, 112.5, 120, 128.6 bpm.
    private static let tempos = [26, 24, 20, 18, 16, 15, 14]

    /// Prima parte: genere, tempo, tonalita'. `avoid` = firma del video precedente del canale.
    static func make(look: String?, mood: MusicMood, seed: Int, avoid: String? = nil) -> MusicPlan {
        var p = draft(look: look, mood: mood, seed: seed)
        var k = 1
        while p.signature == avoid, k < 6 { p = draft(look: look, mood: mood, seed: seed &+ k &* 7_919); k += 1 }
        return p
    }

    private static func draft(look: String?, mood: MusicMood, seed: Int) -> MusicPlan {
        let kit = MusicKit.pick(look: look, mood: mood, seed: seed)
        var t = switch kit {
        case .neon: 5
        case .cinematic, .nature, .luxury: 1
        case .documentary, .pastel: 2
        case .synthwave: 4
        case .blueprint: 3
        }
        if mood == .energetic { t += 1 }
        if mood == .calm || mood == .warm { t -= 1 }
        t = min(tempos.count - 1, max(0, t))

        var r = AudioRandom(seed, 23)
        let modes: [String] = switch mood {
        case .energetic: kit == .neon || kit == .synthwave ? ["m", "dor", "M"] : ["M", "mix", "dor"]
        case .tense: ["m", "phr"]
        case .calm: ["M", "lyd"]
        case .epic: ["m", "m", "dor"]
        case .warm: ["M", "M", "mix"]
        case .mysterious: ["dor", "m", "phr"]
        }
        let mode = modes[r.int(modes.count)]
        let scale: [Int] = switch mode {
        case "M": [0, 2, 4, 5, 7, 9, 11]
        case "lyd": [0, 2, 4, 6, 7, 9, 11]
        case "mix": [0, 2, 4, 5, 7, 9, 10]
        case "dor": [0, 2, 3, 5, 7, 9, 10]
        case "phr": [0, 1, 3, 5, 7, 8, 10]
        default: [0, 2, 3, 5, 7, 8, 10]
        }
        let progs: [[Int]] = switch mode {
        case "M": [[0, 4, 5, 3], [0, 5, 3, 4], [3, 4, 5, 0], [0, 2, 3, 4], [5, 3, 0, 4]]
        case "lyd": [[0, 1, 0, 4], [0, 4, 1, 5], [0, 1, 5, 4]]
        case "mix": [[0, 6, 3, 0], [0, 3, 6, 3], [0, 4, 3, 6]]
        case "dor": [[0, 3, 0, 6], [0, 6, 3, 0], [0, 2, 3, 6]]
        case "phr": [[0, 1, 0, 6], [0, 1, 5, 1], [0, 5, 1, 0]]
        default: [[0, 5, 2, 6], [0, 3, 5, 4], [0, 6, 5, 6], [5, 6, 0, 2], [0, 2, 6, 3]]
        }
        return MusicPlan(kit: kit, mood: mood, seed: seed, framesPerBeat: tempos[t], root: r.int(12), scale: scale, mode: mode,
                         progression: progs[r.int(progs.count)], drumVariant: r.int(3))
    }

    /// Durata di una scena: se arrotondare al tempo musicale costa poco, il taglio cade sul battito.
    /// `start` e `need` in fotogrammi; il risultato e' in fotogrammi.
    func shotFrames(start: Int, need: Int, maxExtra: Double = 0.45) -> Int {
        let end = start + need
        // sul battito; con i tempi lenti anche a meta' battito
        for grid in framesPerBeat % 2 == 0 ? [framesPerBeat, framesPerBeat / 2] : [framesPerBeat] {
            let snap = (end + grid - 1) / grid * grid
            if Double(snap - end) / 30 <= maxExtra { return snap - start }
        }
        return need
    }

    /// Seconda parte: arrangiamento sulle scene vere. Shorts: gancio, crescita, pausa prima del finale, finale.
    /// Video lunghi: ogni capitolo riparte con un accento e la musica cambia ogni 20 secondi circa.
    mutating func arrange(shotStarts: [Double], chapters: [Int?], total: Double) {
        self.total = total
        let bar = beatSeconds * 4
        let n = max(1, Int((total / bar).rounded(.up)))
        bars = [Part](repeating: .groove, count: n)
        accents = []
        let at: (Double) -> Int = { min(n - 1, Int(($0 / bar).rounded())) }
        let long = chapters.contains { $0 != nil }
        if long {
            var starts = [0]
            for i in 1..<max(1, shotStarts.count) where i < chapters.count && chapters[i] != chapters[i - 1] { starts.append(at(shotStarts[i])) }
            accents = Array(Set(starts)).sorted()
            let span = max(4, Int((20 / bar).rounded()))
            let cycle: [Part] = [.groove, .full, .light, .full]
            for (c, s) in accents.enumerated() {
                let e = c + 1 < accents.count ? accents[c + 1] : n
                for b in s..<max(s, e) {
                    bars[b] = cycle[(b - s) / span % cycle.count]
                    if (b - s) % span == span - 1 || b == e - 1 { bars[b] = .breakdown }
                }
            }
            bars[0] = .hook
        } else {
            let s = shotStarts
            let half = at(total * 0.45)
            for b in 0..<n { bars[b] = b >= half ? .full : .groove }
            if s.count > 1 { for b in 0..<min(n, at(s[1])) { bars[b] = .light } }
            if s.count >= 5, let last = s.last {
                let a = at(s[s.count - 2]), z = at(last)
                if a < z { for b in a..<z { bars[b] = .breakdown } }
                if z < n { accents = [z] }
            }
            bars[0] = .hook
        }
        bars[n - 1] = n > 1 ? .final : .hook
    }

    /// Grado dell'accordo di una battuta: l'ultima torna sempre a casa (accordo di tonica).
    func degree(_ bar: Int) -> Int {
        if bar >= bars.count - 1, bars.count > 1 { return 0 }
        let chapter = accents.lastIndex { $0 <= bar } ?? 0
        let p = progression
        // nei capitoli dispari la progressione parte da meta': stesso brano, colore diverso
        return p[(bar + (chapter % 2) * 2) % p.count]
    }
    /// Nota MIDI di un grado della scala (anche oltre l'ottava), a partire da `base` + fondamentale.
    func pitch(_ step: Int, base: Int) -> Int {
        let o = Int((Double(step) / 7).rounded(.down))
        return base + root + scale[step - o * 7] + 12 * o
    }
}

// MARK: - Motore

/// Suona un MusicPlan a blocchi. Le chiamate a `next` vanno fatte in ordine; stesso piano = stessi campioni.
final class MusicEngine {
    enum Voice: Hashable {
        case kick, softKick, taiko, snare, gated, rim, clap, hat, openHat, shaker, tick, crash
        case subBass, sawBass, roundBass
        case superPad, strings, warmPad, airPad
        case pluck, arp, piano, epiano, kalimba, bell, spiccato, lead
    }
    private struct Note {
        var at: Int
        var voice: Voice
        var midi: Int
        var dur: Double
        var gain: Float
        var pan: Float
    }
    private struct Key: Hashable { var voice: Voice; var midi: Int; var dur: Int }

    private let plan: MusicPlan
    private var notes: [Note] = []
    private(set) var kicks: [(time: Double, gain: Float)] = []
    private var nextNote = 0
    private var pos = 0
    private var drums = StereoBuffer(count: 0), tonal = StereoBuffer(count: 0), wet = StereoBuffer(count: 0)
    private var cache: [Key: StereoBuffer] = [:]
    private var cacheSize = 0
    private var reverb: Reverb
    private var delayL: [Float], delayR: [Float], delayPos = 0
    private var pump: Float = 0
    private var kickIndex = 0
    private let pumpDepth: Float
    private let echo: Float
    // via il fango sotto i 45 Hz, un po' d'aria sugli alti
    private var cutL = Biquad.highPass(45), cutR = Biquad.highPass(45)
    private var airL = Biquad.highShelf(2_500, gainDb: 5), airR = Biquad.highShelf(2_500, gainDb: 5)

    init(plan: MusicPlan) {
        self.plan = plan
        let roomy: Bool = switch plan.kit { case .cinematic, .nature, .luxury: true; default: false }
        reverb = Reverb(decay: roomy ? 0.86 : 0.74, damp: roomy ? 0.35 : 0.45)
        // eco a croma puntata, in ping-pong
        let d = max(1, plan.beatSamples * 3 / 4)
        delayL = [Float](repeating: 0, count: d); delayR = delayL
        pumpDepth = switch plan.kit {
        case .neon: 0.65
        case .synthwave: 0.5
        case .luxury, .pastel, .blueprint: 0.3
        default: 0.12
        }
        echo = switch plan.kit { case .documentary, .cinematic: 0.12; default: 0.3 }
        compose()
        notes.sort { $0.at < $1.at }
        kicks.sort { $0.time < $1.time }
    }

    /// Battito della musica a 60 campioni/s (0...1): la scena puo' pulsare a tempo (window.__audio.low).
    func lowEnvelope() -> [Float] {
        let n = Int((plan.total * 60).rounded())
        var out = [Float](repeating: 0, count: n)
        let src: [(time: Double, gain: Float)] = kicks.isEmpty ? plan.beats.map { ($0, 0.35) } : kicks
        for k in src {
            let a = Int((k.time * 60).rounded(.up))
            for i in max(0, a)..<max(0, a, min(n, a + 40)) { out[i] = max(out[i], k.gain * Float(exp(-(Double(i) / 60 - k.time) * 8))) }
        }
        return out
    }

    func next(_ n: Int) -> StereoBuffer {
        var out = StereoBuffer(count: n)
        while nextNote < notes.count, notes[nextNote].at < pos + n { place(notes[nextNote]); nextNote += 1 }
        grow(&drums, n); grow(&tonal, n); grow(&wet, n)
        let rel = Float(exp(-1 / (0.11 * AudioClock.rate)))
        for i in 0..<n {
            let now = pos + i
            while kickIndex < kicks.count, Int(kicks[kickIndex].time * AudioClock.rate) <= now { pump = max(pump, kicks[kickIndex].gain); kickIndex += 1 }
            pump *= rel
            let duck = 1 - pumpDepth * min(1, pump)
            // eco solo sul bus "wet", riverbero su wet + eco
            let eL = delayL[delayPos], eR = delayR[delayPos]
            delayL[delayPos] = wet.l[i] + eR * 0.42
            delayR[delayPos] = wet.r[i] * 0.3 + eL * 0.42
            delayPos += 1
            if delayPos == delayL.count { delayPos = 0 }
            let rv = reverb.process(wet.l[i] + eL * echo, wet.r[i] + eR * echo)
            let a = Double(drums.l[i] + (tonal.l[i] + eL * echo + rv.0) * duck), b = Double(drums.r[i] + (tonal.r[i] + eR * echo + rv.1) * duck)
            out.l[i] = Float(airL.process(cutL.process(a))) * 0.5
            out.r[i] = Float(airR.process(cutR.process(b))) * 0.5
        }
        drop(&drums, n); drop(&tonal, n); drop(&wet, n)
        pos += n
        return out
    }

    private func grow(_ b: inout StereoBuffer, _ n: Int) {
        if b.count < n { let k = n - b.count; b.l.append(contentsOf: repeatElement(0, count: k)); b.r.append(contentsOf: repeatElement(0, count: k)) }
    }
    private func drop(_ b: inout StereoBuffer, _ n: Int) { let k = min(n, b.count); b.l.removeFirst(k); b.r.removeFirst(k) }

    private func place(_ note: Note) {
        let key = Key(voice: note.voice, midi: note.midi, dur: Int((note.dur * 200).rounded()))
        let snd: StereoBuffer
        if let c = cache[key] { snd = c } else {
            snd = Synth.render(note.voice, midi: note.midi, dur: note.dur, seed: plan.seed)
            if cacheSize > 6_000_000 { cache.removeAll(); cacheSize = 0 }   // al massimo circa 50 MB
            cache[key] = snd
            cacheSize += snd.count
        }
        let off = note.at - pos
        let g = note.gain * Synth.trim(note.voice)
        let gl = g * min(1, 1 - note.pan), gr = g * min(1, 1 + note.pan)
        let (isDrum, send) = Synth.routing(note.voice)
        if isDrum { add(snd, to: &drums, at: off, gl, gr) } else { add(snd, to: &tonal, at: off, gl, gr) }
        if send > 0 { add(snd, to: &wet, at: off, gl * send, gr * send) }
    }
    private func add(_ s: StereoBuffer, to b: inout StereoBuffer, at off: Int, _ gl: Float, _ gr: Float) {
        grow(&b, off + s.count)
        let n = s.count
        s.l.withUnsafeBufferPointer { p in b.l.withUnsafeMutableBufferPointer { q in for i in 0..<n { q[off + i] += p[i] * gl } } }
        s.r.withUnsafeBufferPointer { p in b.r.withUnsafeMutableBufferPointer { q in for i in 0..<n { q[off + i] += p[i] * gr } } }
    }

    // MARK: composizione

    private struct Drums { var kick: String; var snare: String; var hat: String }

    /// Tre ritmi per genere, a sedicesimi: X = forte, x = piano, . = pausa.
    private static func patterns(_ kit: MusicKit) -> [Drums] {
        switch kit {
        case .neon: [Drums(kick: "X...X...X...X...", snare: "....X.......X...", hat: "x.X.x.X.x.X.x.Xx"),
                     Drums(kick: "X.....X...X.....", snare: "....X.......X..x", hat: "X.x.X.x.X.xxX.x."),
                     Drums(kick: "X..X..X...X..X..", snare: "....X.......X...", hat: "x.x.xxx.x.x.xxxx")]
        case .synthwave: [Drums(kick: "X...X...X...X...", snare: "....X.......X...", hat: "x.x.x.x.x.x.x.x."),
                          Drums(kick: "X.......X.X.....", snare: "....X.......X...", hat: "X.x.X.x.X.x.X.x."),
                          Drums(kick: "X.....X.X.......", snare: "....X.......X...", hat: "xxX.xxX.xxX.xxX.")]
        case .pastel: [Drums(kick: "X......xX.x.....", snare: "....X.......X...", hat: "x.x.x.x.x.x.x.x."),
                       Drums(kick: "X.x.......X.....", snare: "....X.......X..x", hat: "x.xxx.x.x.xxx.x."),
                       Drums(kick: "X.....x..xX.....", snare: "....X.......X...", hat: "..x...x...x...x.")]
        case .luxury: [Drums(kick: "X......X..X.....", snare: "........X.......", hat: "x.xxx.x.x.xxx.xx"),
                       Drums(kick: "X.........X..x..", snare: "........X......x", hat: "x.x.x.xxx.x.x.x."),
                       Drums(kick: "X..x......X.....", snare: "........X.......", hat: "xxx.x.xxx.x.xxx.")]
        case .blueprint: [Drums(kick: "X.......X.......", snare: "...x..x...x.x...", hat: "x.x.x.x.x.x.x.x."),
                          Drums(kick: "X.....X.........", snare: "..x..x..x..x..x.", hat: "x...x...x...x.xx"),
                          Drums(kick: "X...X...X...X...", snare: "...x..x.....x..x", hat: "..x...x...x...x.")]
        case .documentary: [Drums(kick: "X.......X.......", snare: "", hat: "x.x.x.x.x.x.x.x."),
                            Drums(kick: "X.....X.........", snare: "....x.......x...", hat: "..x...x...x...x."),
                            Drums(kick: "X.........X.....", snare: "............x...", hat: "x.xxx.xxx.xxx.xx")]
        case .cinematic: [Drums(kick: "X.......x.x.....", snare: "............X...", hat: ""),
                          Drums(kick: "X..x..x.X.......", snare: "............X.x.", hat: ""),
                          Drums(kick: "X.....x.X.....xx", snare: "........X.......", hat: "")]
        case .nature: [Drums(kick: "", snare: "", hat: "..x...x...x...x."), Drums(kick: "", snare: "", hat: "x..x..x.x..x..x."),
                       Drums(kick: "", snare: "", hat: "")]
        }
    }

    private func compose() {
        let p = plan
        guard !p.bars.isEmpty else { return }
        var r = AudioRandom(p.seed, 31)
        let sixteenth = p.beatSamples / 4
        let barS = p.beatSamples * 4, barSec = p.beatSeconds * 4
        let swing: Double = switch p.kit { case .pastel: 0.22; case .luxury: 0.14; default: 0 }
        let lofi = p.mood == .calm || p.mood == .warm
        let d = Self.patterns(p.kit)[p.drumVariant]
        let kickV: Voice, snareV: Voice, hatV: Voice
        switch p.kit {
        case .neon: kickV = .kick; snareV = p.drumVariant == 1 ? .snare : .clap; hatV = .hat
        case .synthwave: kickV = .kick; snareV = .gated; hatV = .hat
        case .pastel: kickV = .softKick; snareV = .rim; hatV = .hat
        case .luxury: kickV = .softKick; snareV = .clap; hatV = .shaker
        case .blueprint: kickV = .softKick; snareV = .tick; hatV = .tick
        case .documentary: kickV = .softKick; snareV = .rim; hatV = .shaker
        case .cinematic: kickV = .taiko; snareV = .taiko; hatV = .shaker
        case .nature: kickV = .softKick; snareV = .rim; hatV = .shaker
        }
        let drumLevel: Float = lofi ? 0.7 : p.mood == .epic ? 1.1 : 1
        let motif = Motif(&r, sparse: p.kit == .cinematic || p.kit == .nature || p.mood == .mysterious || p.mood == .calm)
        let arpShape = [[0, 1, 2, 3], [0, 2, 1, 3], [0, 2, 3, 1], [3, 2, 1, 0]][r.int(4)]
        var center = 60.0

        func step(_ bar: Int, _ s: Int) -> Int {
            bar * barS + s * sixteenth + (s % 2 == 1 ? Int(Double(sixteenth) * swing) : 0)
        }
        func hit(_ v: Voice, _ at: Int, _ g: Float, _ pan: Float = 0, midi: Int = 0) {
            guard Double(at) / AudioClock.rate < p.total else { return }
            notes.append(Note(at: at, voice: v, midi: midi, dur: 0.1, gain: g, pan: pan))
        }
        func play(_ v: Voice, _ at: Int, _ midi: Int, _ dur: Double, _ g: Float, _ pan: Float = 0) {
            guard Double(at) / AudioClock.rate < p.total else { return }
            notes.append(Note(at: at, voice: v, midi: midi, dur: dur, gain: g, pan: pan))
        }

        for b in p.bars.indices {
            let part = p.bars[b]
            let deg = p.degree(b)
            let last = b == p.bars.count - 1 && b > 0
            // accordo: triade + settima o nona secondo il genere, con il rivolto piu' vicino a quello di prima
            var steps = [0, 2, 4]
            switch p.kit {
            case .luxury: steps = [2, 4, 6, 8]
            case .pastel: steps = [0, 2, 4, 6]
            case .nature, .documentary: steps = [0, 2, 4, 8]
            case .blueprint: steps = [0, 4, 8]
            default: break
            }
            var chord = steps.map { p.pitch(deg + $0, base: 48) }
            for k in chord.indices {
                while Double(chord[k]) < center - 6.5 { chord[k] += 12 }
                while Double(chord[k]) > center + 6.5 { chord[k] -= 12 }
            }
            chord.sort()
            center = center * 0.7 + 0.3 * min(64, max(56, Double(chord.reduce(0, +)) / Double(chord.count)))
            var bass = p.pitch(deg, base: 24)
            while bass < 31 { bass += 12 }
            while bass > 42 { bass -= 12 }
            let fifth = p.pitch(deg + 4, base: 24) % 12
            let bassFifth = bass + ((fifth - bass % 12) + 12) % 12

            let drumsOn = part != .breakdown && !last
            let busy = part == .groove || part == .full
            let start = b * barS

            // --- batteria
            if drumsOn {
                for (i, c) in d.kick.enumerated() where c != "." {
                    if part == .light, i % 8 != 0 { continue }
                    let g: Float = (c == "X" ? 0.95 : 0.55) * drumLevel
                    let at = step(b, i)
                    hit(kickV, at, g, 0, midi: kickV == .taiko ? 30 + (i % 3) * 3 : 0)
                    if kickV != .taiko, Double(at) / AudioClock.rate < p.total { kicks.append((Double(at) / AudioClock.rate, min(1, g))) }
                    if kickV == .taiko { kicks.append((Double(at) / AudioClock.rate, g * 0.8)) }
                }
                if part != .light && part != .hook {
                    for (i, c) in d.snare.enumerated() where c != "." {
                        hit(snareV, step(b, i), (c == "X" ? 0.6 : 0.28) * drumLevel, snareV == .tick ? (i % 4 < 2 ? -0.5 : 0.5) : 0.05, midi: snareV == .taiko ? 38 : 80)
                    }
                }
                if part != .hook {
                    for (i, c) in d.hat.enumerated() where c != "." {
                        if part == .light, i % 4 != 2 { continue }
                        // leggera irregolarita' umana di volume
                        let g: Float = (c == "X" ? 0.3 : 0.17) * Float(0.82 + 0.36 * r.unit()) * drumLevel
                        hit(hatV, step(b, i), g, i % 2 == 0 ? 0.25 : -0.2, midi: 96)
                    }
                    if part == .full, p.kit == .neon || p.kit == .synthwave || p.kit == .luxury { for i in [2, 6, 10, 14] { hit(.openHat, step(b, i), 0.1 * drumLevel, 0.3) } }
                }
                // rullata prima di un cambio di sezione
                if b + 1 < p.bars.count, p.bars[b + 1] != part || p.accents.contains(b + 1), !d.kick.isEmpty, part != .hook {
                    let fill: Voice = p.kit == .cinematic ? .taiko : p.kit == .pastel || p.kit == .documentary || p.kit == .blueprint ? .rim : .snare
                    for (k, i) in [12, 13, 14, 15].enumerated() where fill != .rim || k % 2 == 0 {
                        hit(fill, step(b, i), Float(0.18 + 0.1 * Double(k)) * drumLevel, Float(k) * 0.15 - 0.2, midi: 45 - 3 * k)
                    }
                }
            }
            if !d.kick.isEmpty, b == 0 || p.accents.contains(b) { hit(.crash, start, p.kit == .pastel || p.kit == .documentary ? 0.12 : 0.26, 0.15) }

            // --- tappeto armonico
            let len = last ? max(0.5, p.total - Double(start) / AudioClock.rate) : barSec
            let padV: Voice, padG: Float
            switch p.kit {
            case .neon: padV = .superPad; padG = 0.115
            case .synthwave: padV = .superPad; padG = 0.12
            case .cinematic: padV = .strings; padG = 0.17
            case .nature: padV = .airPad; padG = 0.2
            case .luxury, .pastel: padV = .warmPad; padG = 0.08
            case .blueprint, .documentary: padV = .warmPad; padG = 0.11
            }
            let padMul: Float = part == .breakdown ? 1.25 : part == .light ? 0.85 : 1
            for (k, m) in chord.enumerated() { play(padV, start, m, len, padG * padMul, Float(k) * 0.3 - 0.35) }
            if p.kit == .cinematic || p.mood == .epic { play(padV, start, bass + 12, len, padG * 0.9) }

            // --- basso
            if last { play(p.kit == .neon || p.kit == .synthwave ? .sawBass : .subBass, start, bass, len, 0.42) } else {
                switch p.kit {
                case .neon:
                    if part != .breakdown {
                        let pat = [[2, 6, 10, 14], [0, 3, 6, 10, 11], [0, 3, 6, 8, 11, 14]][p.drumVariant]
                        for i in pat { play(.sawBass, step(b, i), i == 14 ? bass + 12 : bass, p.beatSeconds * 0.42, 0.34) }
                    }
                    play(.subBass, start, bass, barSec, 0.2)
                case .synthwave:
                    if part == .breakdown { play(.subBass, start, bass, barSec, 0.35) } else {
                        for i in 0..<8 { play(.sawBass, step(b, i * 2), i % 2 == 1 && p.drumVariant != 1 ? bass + 12 : bass, p.beatSeconds * 0.4, 0.36) }
                    }
                case .luxury, .pastel:
                    play(.roundBass, step(b, 0), bass, p.beatSeconds * 1.4, 0.5)
                    if busy {
                        play(.roundBass, step(b, 7), bassFifth, p.beatSeconds * 0.4, 0.36)
                        play(.roundBass, step(b, 10), bass, p.beatSeconds * 1.1, 0.44)
                        if b % 2 == 1 { play(.roundBass, step(b, 14), bass + 12, p.beatSeconds * 0.4, 0.3) }
                    }
                case .blueprint:
                    for i in part == .breakdown ? [0] : [0, 6, 12] { play(.roundBass, step(b, i), i == 12 ? bassFifth : bass, p.beatSeconds * 0.9, 0.42) }
                case .cinematic:
                    play(.subBass, start, bass, barSec, 0.42)
                case .documentary, .nature:
                    play(.subBass, start, bass, barSec * 0.98, 0.3)
                }
            }

            // --- figure ripetute
            let tones = chord + [chord[0] + 12]
            if last {
                // finale: accordo arpeggiato che risuona fino alla fine
                let v: Voice = switch p.kit { case .neon, .synthwave: .pluck; case .blueprint, .nature: .kalimba; case .pastel, .luxury: .epiano; default: .piano }
                for (k, m) in tones.enumerated() { play(v, start + k * sixteenth / 2, m + (v == .kalimba ? 12 : 0), max(1, len), 0.3, Float(k) * 0.25 - 0.35) }
            } else {
                switch p.kit {
                case .neon, .synthwave:
                    if part != .hook || p.kit == .synthwave {
                        for i in 0..<16 where p.kit == .synthwave ? true : (i * 3) % 8 < 5 {
                            var m = tones[arpShape[i % 4] % tones.count] + (part == .full && i % 8 > 3 ? 24 : 12)
                            if m > 90 { m -= 12 }
                            play(.arp, step(b, i), m, p.beatSeconds * 0.24, part == .light || part == .breakdown ? 0.085 : 0.12, i % 2 == 0 ? -0.45 : 0.45)
                        }
                    }
                case .cinematic:
                    if part != .breakdown {
                        for i in 0..<8 { play(.spiccato, step(b, i * 2), i % 4 == 3 ? chord[1] : i % 4 == 2 ? bass + 24 : chord[0], p.beatSeconds * 0.3, (i % 4 == 0 ? 0.2 : 0.13) * (part == .light ? 0.7 : 1), -0.3) }
                    }
                case .documentary:
                    for i in 0..<8 where part != .breakdown || i % 4 == 0 {
                        play(.piano, step(b, i * 2), tones[[0, 2, 1, 3, 2, 1, 3, 2][i] % tones.count] + (i == 0 ? 0 : 12), p.beatSeconds * 1.6, i == 0 ? 0.26 : 0.15, Float(i % 3) * 0.2 - 0.2)
                    }
                case .pastel:
                    for i in (b % 2 == 0 ? [0, 6, 11] : [2, 8]) where part != .hook || i == 0 {
                        for m in chord { play(.epiano, step(b, i) + Int(r.unit() * 500), m, p.beatSeconds * 1.3, 0.13, 0.1) }
                    }
                case .luxury:
                    for i in (b % 2 == 0 ? [0, 7] : [3, 10]) { for (k, m) in chord.enumerated() { play(.epiano, step(b, i) + k * 260, m, p.beatSeconds * 2, 0.14, Float(k) * 0.15 - 0.2) } }
                case .nature:
                    for i in [0, 3, 6, 8, 11, 14] where part != .breakdown || i % 8 == 0 {
                        play(.kalimba, step(b, i), tones[(i * arpShape[1] + i / 3) % tones.count] + 12, 1.2, 0.17, i % 4 < 2 ? -0.4 : 0.4)
                    }
                case .blueprint:
                    // figura di 3 su 4: si incastra in modo diverso a ogni battuta
                    for i in stride(from: (3 - (b * 16) % 3) % 3, to: 16, by: 3) where part != .breakdown || i % 2 == 0 {
                        play(.kalimba, step(b, i), tones[arpShape[(b * 16 + i) / 3 % 4] % tones.count] + 12, 0.7, 0.16, i % 2 == 0 ? -0.35 : 0.35)
                    }
                }
            }

            // --- melodia: un'idea di due battute, ripetuta e variata, solo nelle parti piene e nella pausa
            if part == .full || (part == .breakdown && p.kit != .neon) || (part == .hook && p.kit == .cinematic) {
                let v: Voice, g: Float
                switch p.kit {
                case .neon: v = .pluck; g = 0.24
                case .synthwave: v = .lead; g = 0.11
                case .cinematic: v = .piano; g = 0.3
                case .documentary: v = .bell; g = 0.09
                case .pastel: v = .kalimba; g = 0.2
                case .luxury: v = .bell; g = 0.1
                case .nature: v = .piano; g = 0.2
                case .blueprint: v = .bell; g = 0.1
                }
                for n in motif.bar(b % 4) {
                    var m = p.pitch(deg + n.step, base: 60)
                    while m > 84 { m -= 12 }
                    while m < 67 { m += 12 }
                    play(v, step(b, n.at), m, Double(n.len) * p.beatSeconds / 4, g * (n.at % 4 == 0 ? 1 : 0.8), 0.12)
                }
            }
        }
    }

    /// Melodia di 4 battute: idea, risposta, idea, chiusura. Le note forti sono note dell'accordo.
    private struct Motif {
        struct N { var at: Int; var len: Int; var step: Int }
        private var phrases: [[N]] = []
        init(_ r: inout AudioRandom, sparse: Bool) {
            let rhythms: [[Int]] = sparse ? [[0, 8], [0, 6, 12], [4, 12], [0, 10]] : [[0, 3, 6, 10], [0, 4, 6, 12], [2, 4, 8, 11, 14], [0, 6, 8, 14]]
            func phrase(_ rh: [Int], _ r: inout AudioRandom) -> [N] {
                var s = [0, 2, 4][r.int(3)]
                return rh.enumerated().map { k, at in
                    if at % 8 == 0 || k == 0 { s = [0, 2, 4, 7].min { abs($0 - s) < abs($1 - s) } ?? 0 } else { s = max(-1, min(9, s + [-2, -1, 1, 1, 2][r.int(5)])) }
                    let end = k + 1 < rh.count ? rh[k + 1] : 16
                    return N(at: at, len: max(2, end - at), step: s)
                }
            }
            let ra = rhythms[r.int(rhythms.count)], rb = rhythms[r.int(rhythms.count)]
            let a = phrase(ra, &r), b = phrase(rb, &r)
            var c = a
            if var e = c.last { e.step += 1; c[c.count - 1] = e }
            phrases = [a, b, c, [N(at: 0, len: 6, step: 4), N(at: 6, len: 10, step: 2)]]
        }
        func bar(_ i: Int) -> [N] { phrases[i % 4] }
    }
}

// MARK: - Riverbero

/// Riverbero a 8 linee di ritardo incrociate (matrice di Householder), stereo.
struct Reverb {
    private static let len = [1_687, 1_933, 2_153, 2_383, 2_689, 2_971, 3_271, 3_607]
    private var lines: [[Float]] = Reverb.len.map { [Float](repeating: 0, count: $0) }
    private var idx = [Int](repeating: 0, count: 8)
    private var lp = [Float](repeating: 0, count: 8)
    private let decay: Float, damp: Float
    init(decay: Float, damp: Float) { self.decay = decay; self.damp = damp }
    mutating func process(_ l: Float, _ r: Float) -> (Float, Float) {
        var sum: Float = 0, oL: Float = 0, oR: Float = 0
        for k in 0..<8 {
            let v = lines[k][idx[k]]
            lp[k] = v + (lp[k] - v) * damp
            sum += lp[k]
            if k % 2 == 0 { oL += k % 4 == 0 ? v : -v } else { oR += k % 4 == 1 ? v : -v }
        }
        sum *= 0.25
        for k in 0..<8 {
            lines[k][idx[k]] = (k % 2 == 0 ? l : r) * 0.5 + (lp[k] - sum) * decay
            idx[k] += 1
            if idx[k] == Reverb.len[k] { idx[k] = 0 }
        }
        return (oL * 0.7, oR * 0.7)
    }
}

// MARK: - Strumenti

/// Filtro a stato variabile (12 dB/ottava), stabile anche con taglio in movimento.
struct SVF {
    private var ic1 = 0.0, ic2 = 0.0
    private(set) var low = 0.0, band = 0.0, high = 0.0
    @inline(__always) mutating func process(_ x: Double, cutoff: Double, q: Double) {
        let g = tan(Double.pi * min(cutoff, 20_000) / AudioClock.rate), k = 1 / q
        let a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2
        let v3 = x - ic2, v1 = a1 * ic1 + a2 * v3, v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2 * v1 - ic1; ic2 = 2 * v2 - ic2
        low = v2; band = v1; high = x - k * v1 - v2
    }
}

/// Onda a dente di sega senza aliasing (PolyBLEP).
struct SawOsc {
    private var ph: Double
    private let dt: Double
    init(freq: Double, phase: Double) { dt = freq / AudioClock.rate; ph = phase }
    @inline(__always) mutating func next() -> Double {
        var v = 2 * ph - 1
        if ph < dt { let t = ph / dt; v -= t + t - t * t - 1 } else if ph > 1 - dt { let t = (ph - 1) / dt; v -= t * t + t + t + 1 }
        ph += dt
        if ph >= 1 { ph -= 1 }
        return v
    }
}

enum Synth {
    /// (va sul bus della batteria, quantita' mandata a eco e riverbero)
    static func routing(_ v: MusicEngine.Voice) -> (Bool, Float) {
        switch v {
        case .kick, .softKick: (true, 0)
        case .taiko: (true, 0.3)
        case .snare, .rim, .tick: (true, 0.12)
        case .clap, .gated: (true, 0.16)
        case .hat, .openHat, .shaker: (true, 0.03)
        case .crash: (true, 0.2)
        case .subBass, .sawBass, .roundBass: (false, 0)
        case .superPad, .warmPad: (false, 0.18)
        case .strings, .airPad: (false, 0.35)
        case .pluck, .arp, .lead, .kalimba, .bell: (false, 0.35)
        case .piano, .epiano: (false, 0.25)
        case .spiccato: (false, 0.22)
        }
    }

    /// Equilibrio generale del mix: bassi contenuti (gli altoparlanti del telefono non li fanno), melodie e piatti presenti.
    static func trim(_ v: MusicEngine.Voice) -> Float {
        switch v {
        case .kick, .softKick: 0.62
        case .taiko: 0.6
        case .subBass: 0.3
        case .sawBass: 0.62
        case .roundBass: 0.45
        case .superPad: 1.5
        case .strings: 1.7
        case .warmPad: 1.7
        case .airPad: 1.7
        case .arp, .pluck: 2.2
        case .spiccato: 2
        case .lead: 1.6
        case .piano: 1.5
        case .epiano: 1.2
        case .kalimba: 1.5
        case .bell: 1.6
        case .hat, .openHat: 0.8
        case .shaker: 1.3
        case .crash: 1.2
        case .snare, .gated, .clap: 1.1
        case .rim, .tick: 1.2
        }
    }

    static func hz(_ midi: Int) -> Double { 440 * pow(2, (Double(midi) - 69) / 12) }

    static func render(_ v: MusicEngine.Voice, midi: Int, dur: Double, seed: Int) -> StereoBuffer {
        var rnd = AudioRandom(seed, midi &* 131 &+ 977)
        let sr = AudioClock.rate, tau = 2 * Double.pi
        let f = hz(midi)
        func mono(_ sec: Double, _ body: (Int, Double) -> Double) -> StereoBuffer {
            var b = StereoBuffer(count: Int(sec * sr))
            let n = b.count, tail = min(n, 240)
            for i in 0..<n {
                let e = i >= n - tail ? Double(n - i) / Double(tail) : 1   // chiusura sempre morbida
                b.l[i] = Float(body(i, Double(i) / sr) * e)
            }
            b.r = b.l
            return b
        }
        switch v {
        case .kick, .softKick:
            let soft = v == .softKick
            var ph = 0.0, lp = 0.0
            return mono(soft ? 0.32 : 0.4) { _, t in
                ph += (soft ? 46 + 62 * exp(-t * 34) : 47 + 150 * exp(-t * 38)) / sr
                lp += (rnd.bipolar() - lp) * 0.35
                let click = lp * exp(-t * 350) * (soft ? 0.12 : 0.45)
                return tanh((sin(tau * ph) * exp(-t * (soft ? 10 : 7.5)) + click) * (soft ? 1 : 1.5)) * min(1, t * 1500)
            }
        case .taiko:
            var ph = 0.0
            var flt = SVF()
            let f0 = hz(midi + 6)
            return mono(1.1) { _, t in
                ph += f0 * (1 + 0.7 * exp(-t * 28)) / sr
                flt.process(rnd.bipolar(), cutoff: 260 + 1400 * exp(-t * 40), q: 0.8)
                let body = sin(tau * ph) * exp(-t * 4.6)
                let skin = 0.35 * sin(tau * ph * 1.59) * exp(-t * 9)
                let stick = flt.low * exp(-t * 16) * 1.1
                return tanh((body + skin + stick) * 1.2) * min(1, t * 1200)
            }
        case .snare, .gated:
            let gate = v == .gated
            var flt = SVF()
            return mono(gate ? 0.24 : 0.22) { _, t in
                flt.process(rnd.bipolar(), cutoff: gate ? 3_200 : 4_200, q: 0.6)
                let env = gate ? (t < 0.17 ? 0.75 * exp(-t * 2) : 0.75 * exp(-(t - 0.17) * 90)) : exp(-t * 19)
                let tone = sin(tau * (185 * t + 1.6 * (1 - exp(-t * 60)))) * exp(-t * 22)
                return tanh((flt.band * 0.9 + flt.high * 0.22) * env * 1.3 + tone * 0.7) * min(1, t * 2500)
            }
        case .clap:
            var flt = SVF()
            return mono(0.25) { _, t in
                flt.process(rnd.bipolar(), cutoff: 1_500, q: 1.4)
                var e = 0.0
                for o in [0.0, 0.011, 0.023] where t >= o { e = max(e, exp(-(t - o) * 190)) }
                if t >= 0.032 { e = max(e, 0.75 * exp(-(t - 0.032) * 24)) }
                return flt.band * e * 1.5
            }
        case .rim, .tick:
            let a = v == .rim ? 1_720.0 : 2_350.0
            return mono(v == .rim ? 0.09 : 0.05) { _, t in
                let hi = sin(tau * a * t) * 0.6
                let lo = sin(tau * a * 0.47 * t) * (v == .rim ? 0.7 : 0.15)
                let noise = rnd.bipolar() * 0.25 * exp(-t * 400)
                return (hi + lo + noise) * exp(-t * (v == .rim ? 65 : 130)) * min(1, t * 4000)
            }
        case .hat, .openHat, .shaker, .crash:
            var hp = Biquad.highPass(v == .crash ? 3_200 : v == .shaker ? 4_800 : 7_000), hp2 = hp
            let decay = switch v { case .hat: 55.0; case .openHat: 13.0; case .shaker: 34.0; default: 2.6 }
            let len = switch v { case .hat: 0.09; case .openHat: 0.3; case .shaker: 0.13; default: 1.8 }
            // piatti metallici: sei onde quadre non in armonia piu' rumore
            let part = [3_140.0, 4_210, 5_330, 6_120, 7_570, 8_830]
            var b = mono(len) { _, t in
                var m = 0.0
                if v != .shaker { for p in part { m += sin(tau * p * t) > 0 ? 0.16 : -0.16 } }
                let att = v == .shaker ? min(1, t * 70) : min(1, t * 3000)
                return hp2.process(hp.process(rnd.bipolar() * 0.8 + m)) * exp(-t * decay) * att
            }
            if v == .crash { let d = 480; b.r = [Float](repeating: 0, count: d) + b.l.dropLast(d) }
            return b
        case .subBass, .roundBass:
            let rnd2 = v == .roundBass
            return mono(dur + 0.08) { _, t in
                let e = min(1, t * 90) * (t < dur ? 1 : max(0, 1 - (t - dur) / 0.08)) * (rnd2 ? 0.35 + 0.65 * exp(-t * 3) : 1)
                let w = tau * f * t
                let h2 = sin(w * 2) * (rnd2 ? 0.28 : 0.18)
                let h3 = sin(w * 3) * (rnd2 ? 0.12 * exp(-t * 9) : 0.05)
                return tanh(sin(w) * 1.3 + h2 + h3) * 0.8 * e
            }
        case .sawBass:
            var o1 = SawOsc(freq: f, phase: 0.1), o2 = SawOsc(freq: f * 1.006, phase: 0.6)
            var flt = SVF()
            return mono(dur + 0.05) { _, t in
                flt.process((o1.next() + o2.next()) * 0.5, cutoff: 180 + 1_500 * exp(-t * 14), q: 1.3)
                let e = min(1, t * 400) * (t < dur ? 1 : max(0, 1 - (t - dur) / 0.05))
                return tanh((flt.low * 1.2 + sin(tau * f * t) * 0.6) * 1.2) * 0.8 * e
            }
        case .superPad, .strings, .warmPad, .airPad:
            return pad(v, f: f, dur: dur, &rnd)
        case .pluck, .arp, .spiccato:
            let sp = v == .spiccato
            var o1 = SawOsc(freq: f, phase: rnd.unit()), o2 = SawOsc(freq: f * 1.0055, phase: rnd.unit()), o3 = SawOsc(freq: f * 0.995, phase: rnd.unit())
            var flt = SVF()
            let len = v == .pluck ? 0.6 : sp ? 0.3 : 0.26
            return mono(len) { _, t in
                flt.process((o1.next() + o2.next() + o3.next()) / 3, cutoff: (sp ? 700 : 500) + (v == .pluck ? 5_200 : sp ? 1_400 : 3_000) * exp(-t * (v == .pluck ? 11 : 20)), q: sp ? 0.8 : 1.6)
                return flt.low * min(1, t * (sp ? 120 : 600)) * exp(-t * (v == .pluck ? 6 : sp ? 13 : 15))
            }
        case .lead:
            var o1 = SawOsc(freq: f, phase: 0), o2 = SawOsc(freq: f * 1.007, phase: 0.3)
            var flt = SVF()
            return mono(dur + 0.15) { _, t in
                flt.process((o1.next() + o2.next()) * 0.5, cutoff: 1_300 + 1_600 * min(1, t * 6), q: 1.1)
                return flt.low * min(1, t * 60) * (t < dur ? 1 : max(0, 1 - (t - dur) / 0.15)) * (1 + 0.12 * sin(tau * 5.2 * t) * min(1, t * 2))
            }
        case .piano:
            // pianoforte morbido: armoniche leggermente stonate, le alte si spengono prima, piu' il tocco del martelletto
            let n = min(9, max(2, Int(9_000 / f)))
            let amp = (1...n).map { 1 / pow(Double($0), 1.75) }
            let par = (1...n).map { (k: Int) -> Double in
                let h = Double(k)
                return f * h * (1 + 0.00035 * h * h).squareRoot()
            }
            let base = 1.1 + f / 420
            var lp = 0.0
            return mono(min(3.2, dur + 0.9)) { _, t in
                var s = 0.0
                for k in 0..<n { s += amp[k] * sin(tau * par[k] * t) * exp(-t * base * (1 + 0.55 * Double(k))) }
                lp += (rnd.bipolar() - lp) * 0.12
                let rel = t < dur + 0.3 ? 1 : exp(-(t - dur - 0.3) * 7)
                return (s * 0.62 + lp * exp(-t * 90) * 0.35) * min(1, t * 420) * rel
            }
        case .epiano:
            return mono(min(2.6, dur + 0.5)) { _, t in
                let bodyM = sin(tau * f * t) * (0.25 + 0.95 * exp(-t * 5))
                let tine = sin(tau * f * 14 * t) * exp(-t * 24) * (f < 700 ? 0.1 : 0.03)
                let rel = t < dur ? 1 : exp(-(t - dur) * 9)
                return (sin(tau * f * t + bodyM) + tine) * 0.6 * exp(-t * 1.5) * min(1, t * 500) * rel * (1 + 0.1 * sin(tau * 4.6 * t))
            }
        case .kalimba:
            return mono(min(1.5, dur + 0.5)) { _, t in
                let w = tau * f * t
                let a = sin(w) * exp(-t * 4.5)
                let b = 0.22 * sin(w * 3.93) * exp(-t * 16)
                let c = 0.08 * sin(w * 9.1) * exp(-t * 45)
                return (a + b + c) * 0.75 * min(1, t * 900)
            }
        case .bell:
            return mono(2.2) { _, t in
                let mod = 1.1 * exp(-t * 3.2) * sin(tau * f * 3.51 * t)
                return sin(tau * f * t + mod) * exp(-t * 2.4) * 0.6 * min(1, t * 700)
            }
        }
    }

    private static func pad(_ v: MusicEngine.Voice, f: Double, dur: Double, _ rnd: inout AudioRandom) -> StereoBuffer {
        let sr = AudioClock.rate, tau = 2 * Double.pi
        let (det, cut, att, rel): (Double, Double, Double, Double) = switch v {
        case .superPad: (0.011, 3_200, 0.02, 0.12)
        case .strings: (0.007, 2_600, 0.16, 0.35)
        case .airPad: (0.007, 1_700, 0.35, 0.6)
        default: (0.006, 1_500, 0.06, 0.25)
        }
        var b = StereoBuffer(count: Int((dur + rel) * sr))
        for ch in 0..<2 {
            var osc = (0..<3).map { k in SawOsc(freq: f * (1 + det * (Double(k) - 1) + (ch == 0 ? det : -det) * 0.5), phase: rnd.unit()) }
            var flt = SVF(), air = SVF()
            let lfo = rnd.unit() * tau
            var noise = rnd
            for i in 0..<b.count {
                let t = Double(i) / sr
                var s = 0.0
                for k in 0..<3 { s += osc[k].next() }
                flt.process(s / 3, cutoff: cut * (1 + 0.3 * sin(tau * 0.17 * t + lfo)), q: 0.75)
                var y = flt.low
                if v == .airPad { air.process(noise.bipolar(), cutoff: f * 4, q: 9); y += air.band * 0.05 }
                let e = min(1, t / att) * (t < dur ? 1 : max(0, 1 - (t - dur) / rel))
                let o = Float(y * e * e)
                if ch == 0 { b.l[i] = o } else { b.r[i] = o }
            }
        }
        return b
    }
}
