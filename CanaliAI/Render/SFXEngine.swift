import Foundation

// Effetti sonori generati (nessun file esterno) e regole su quando usarli.

/// Un effetto: `t` e' il momento in cui deve "arrivare" (il picco del whoosh, la fine del riser, il colpo dell'impatto).
struct SFXCue: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case impact, braam, riser, whoosh, swell, hit, tick, glitch, shimmer, pop, wind, blip
        case punch, guard_ = "guard"
    }
    var t: Double
    var kind: Kind
    var gainDb: Double
}

/// Il suono di una cosa che si vede succedere in una figura degli Short 3D. Lo scrive `TempiScena.suoni`, l'istante lo trova `SFXRules.daScena`.
struct SuonoScena: Codable, Hashable, Sendable {
    /// Un punto del parlato: la frase, e quante parole vengono prima (3,5 = a meta' della quarta). `posto` nil = dove comincia la scena della frase.
    struct Punto: Codable, Hashable, Sendable { var frase: Int, posto: Double? = nil }
    /// Come si chiama nel catalogo ("scoppio", "soffio"...).
    var nome: String
    var parola: Punto
    /// La prima figura parte col video, senza aspettare la sua parola.
    var primo = false
    /// Quanto dura l'evento, in secondi, e a che punto (0...1) c'e' il colpo: il sasso tocca la Luna dopo tre decimi.
    var dura: Double, colpo = 0.0
    /// Dove comincia l'inquadratura dopo: se arriva prima della fine, l'evento va piu' svelto. nil = la fine del video.
    var fino: Punto? = nil
}

enum SFXRules {
    struct Scene {
        var start: Double
        var duration: Double
        var style: String
        var hasTitle: Bool
        var opensChapter: Bool
        var duel: DuelScene? = nil
    }

    /// Un colpo = fruscio che arriva + urto (o parata) nell'istante esatto dell'impatto; l'energia si carica prima.
    static func fight(_ d: DuelScene, start: Double, duration: Double) -> [SFXCue] {
        zip(d.beats, DuelScene.tempi(d.beats, durata: duration)).flatMap { b, at -> [SFXCue] in
            let t = start + at
            var out = [SFXCue(t: t, kind: b.mossa == .energia ? .swell : .whoosh, gainDb: voiceDb - 12)]
            switch b.esito {
            case .schiva: break
            case .parata: out.append(SFXCue(t: t, kind: .guard_, gainDb: voiceDb - 9))
            case .colpo, .ko:
                out.append(SFXCue(t: t, kind: .punch, gainDb: voiceDb - (b.forte ? 6 : 8)))
                if b.forte || b.esito == .ko { out.append(SFXCue(t: t, kind: .impact, gainDb: voiceDb - 8)) }
            }
            return out
        }
    }
    /// Livello della voce dopo la pulizia (RMS): gli effetti si regolano rispetto a questo.
    static let voiceDb = -20.0
    /// Quando il titolo entra nella scena (vedi Resources/Scene/lib/main.js); nella prima e' subito visibile.
    static let titleDelay = 0.3

    /// I suoni scritti nel catalogo degli eventi -> quelli che sappiamo fare, col loro volume.
    private static func suono(_ nome: String) -> (SFXCue.Kind, Double)? {
        switch nome {
        case "scoppio": (.impact, 8)
        case "spinta", "colpo", "crepa": (.hit, 14)
        case "soffio": (.wind, 11)
        case "stacco": (.pop, 12)
        case "graffio": (.whoosh, 13)
        case "acqua": (.swell, 14)
        default: nil
        }
    }
    /// Un suono solo se nella figura succede qualcosa, e quando succede: stessi conti di `compila` in Resources/Scene/lib/scena.js (l'evento parte 0,14 s prima della parola, mai prima del taglio).
    /// Al massimo uno ogni due secondi, mai un colpo secco nei 150 ms prima che la voce attacchi. `parola`: secondi di un punto del parlato.
    static func daScena(_ eventi: [SuonoScena], inizi: [Double], totale: Double, mood: MusicMood, parola: (Int, Double) -> Double) -> [SFXCue] {
        let soft = mood == .calm || mood == .warm ? -4.0 : 0
        var out: [SFXCue] = []
        // vicini fra loro resta il piu' forte: lo scoppio non cede il posto a una spinta detta un attimo prima
        for e in eventi.filter({ $0.nome == "scoppio" }) + eventi.filter({ $0.nome != "scoppio" }) {
            guard let (k, sotto) = suono(e.nome), inizi.indices.contains(e.parola.frase) else { continue }
            let da = e.primo ? 0 : max(inizi[e.parola.frase], parola(e.parola.frase, e.parola.posto ?? 0) - 0.14)
            let fine = e.fino.flatMap { f in inizi.indices.contains(f.frase) ? f.posto.map { parola(f.frase, $0) - 0.32 } ?? inizi[f.frase] : nil } ?? totale
            var t = da + e.colpo * max(0.1, min(e.dura, fine - da))
            if [.impact, .hit, .pop].contains(k), let a = inizi.map({ $0 + RuleBook.speechLead }).first(where: { t > $0 - 0.15 && t < $0 }) { t = max(0, t < a - 0.075 ? a - 0.15 : a) }
            if t < totale - 0.2, out.allSatisfy({ abs($0.t - t) >= 2 }) { out.append(SFXCue(t: t, kind: k, gainDb: voiceDb - sotto + soft)) }
        }
        return out.sorted { $0.t < $1.t }
    }

    private static func cut(_ kit: MusicKit) -> SFXCue.Kind? {
        switch kit {
        case .neon: .whoosh
        case .cinematic: .swell
        case .documentary: nil
        case .pastel: .pop
        case .synthwave: .glitch
        case .nature: .wind
        case .blueprint: .blip
        case .luxury: .shimmer
        }
    }

    /// 1) impatto all'inizio; 2) riser che finisce sulla rivelazione; 3) whoosh nei voli e nelle citta';
    /// 4) altrimenti il suono del look, al massimo un taglio su due; 5) tocco quando entra un titolo.
    /// Mai un suono percussivo nei 150 ms prima che la voce attacchi.
    static func cues(_ scenes: [Scene], kit: MusicKit, mood: MusicMood) -> [SFXCue] {
        guard !scenes.isEmpty else { return [] }
        let quiet = mood == .calm || mood == .warm
        let soft = quiet ? -4.0 : 0
        var out = [SFXCue(t: 0, kind: kit == .cinematic || mood == .epic ? .braam : .impact, gainDb: voiceDb - 7 + soft)]
        var lastCutUsed = 0
        for i in scenes.indices.dropFirst() {
            let s = scenes[i]
            var used = false
            if let d = s.duel {
                // scena d'azione: contano i suoi colpi, non lo stacco
                if d.mode != .dialogo { out.append(SFXCue(t: s.start, kind: .whoosh, gainDb: voiceDb - 13 + soft)); lastCutUsed = i }
                continue
            }
            if s.style == "reveal" || s.opensChapter {
                let len = scenes[i - 1].duration
                if !quiet, len >= SFXBank.riserSeconds {
                    out.append(SFXCue(t: s.start, kind: .riser, gainDb: voiceDb - 13)); used = true
                    out.append(SFXCue(t: s.start, kind: .impact, gainDb: voiceDb - 10))
                } else { out.append(SFXCue(t: s.start, kind: .swell, gainDb: voiceDb - 14 + soft)); used = true }
            } else if s.style == "flythrough" || s.style == "city" {
                let k: SFXCue.Kind = kit == .nature ? .wind : .whoosh
                out.append(SFXCue(t: s.start, kind: k, gainDb: voiceDb - 11 + soft)); used = true
            } else if i - lastCutUsed >= 2, let k = cut(kit) {
                // suoni brevi: un attimo prima del taglio, cosi' non coprono la prima sillaba
                let percussive = k == .pop || k == .blip || k == .glitch
                out.append(SFXCue(t: percussive ? s.start - 0.06 : s.start, kind: k, gainDb: voiceDb - 12 + soft)); used = true
            }
            if used { lastCutUsed = i }
            if s.hasTitle, !(quiet && used), s.duration > titleDelay + 1 {
                let k: SFXCue.Kind = switch kit { case .documentary, .blueprint, .luxury: .tick; default: .hit }
                out.append(SFXCue(t: s.start + titleDelay, kind: k, gainDb: voiceDb - (k == .tick ? 17 : 14) + soft))
            }
        }
        for s in scenes { if let d = s.duel { out += fight(d, start: s.start, duration: s.duration) } }
        return out.sorted { $0.t < $1.t }
    }
}

/// Suoni pronti, creati una volta sola e intonati alla tonalita' della musica. Ogni suono ha RMS di picco 0 dB:
/// il volume lo decide la regola (`gainDb`).
final class SFXBank {
    struct Sound { var audio: StereoBuffer; var anchor: Int }
    static let riserSeconds = 1.4
    private let root: Int
    private let minor: Bool
    private let seed: Int
    private var cache: [SFXCue.Kind: Sound] = [:]

    init(root: Int, minor: Bool, seed: Int) { self.root = root; self.minor = minor; self.seed = seed }

    func buffer(_ k: SFXCue.Kind) -> Sound {
        if let c = cache[k] { return c }
        var s = make(k)
        // chiusura morbida, poi volume normalizzato sulla finestra da 50 ms piu' forte
        let n = s.audio.count, tail = min(n, 480)
        for i in 0..<tail { let g = Float(i) / Float(tail); s.audio.l[n - 1 - i] *= g; s.audio.r[n - 1 - i] *= g }
        let win = AudioClock.sampleRate / 20
        let top = max(VoiceChain.rmsWindows(s.audio.l, win).max() ?? 0, VoiceChain.rmsWindows(s.audio.r, win).max() ?? 0)
        if top > 0 { for i in 0..<n { s.audio.l[i] /= top; s.audio.r[i] /= top } }
        cache[k] = s
        return s
    }

    private func make(_ k: SFXCue.Kind) -> Sound {
        let sr = AudioClock.rate, tau = 2 * Double.pi
        var rnd = AudioRandom(seed, 500 + (SFXCue.Kind.allCases.firstIndex(of: k) ?? 0))
        let f0 = Synth.hz(24 + root)                       // fondamentale grave della musica
        func stereo(_ sec: Double, anchor: Double, _ body: (Int, Double) -> (Double, Double)) -> Sound {
            var b = StereoBuffer(count: Int(sec * sr))
            for i in 0..<b.count { let v = body(i, Double(i) / sr); b.l[i] = Float(v.0); b.r[i] = Float(v.1) }
            return Sound(audio: b, anchor: Int(anchor * sr))
        }
        switch k {
        case .impact:
            var ph = 0.0
            var fl = SVF(), fr = SVF()
            return stereo(1.5, anchor: 0) { _, t in
                ph += (36 + 85 * exp(-t * 14)) / sr
                let body = tanh(sin(tau * ph) * exp(-t * 3.6) * 1.8)
                let c = 300 + 5_000 * exp(-t * 18), e = exp(-t * 9) * 0.8 + exp(-t * 2.5) * 0.12
                fl.process(rnd.bipolar(), cutoff: c, q: 0.7); fr.process(rnd.bipolar(), cutoff: c, q: 0.7)
                let a = min(1, t * 1500)
                return ((body + fl.low * e) * a, (body + fr.low * e) * a)
            }
        case .braam:
            // ottoni finti: seghe scure all'ottava e alla quinta che si aprono e si spengono
            let fs = [f0 * 2, f0 * 2.012, f0 * 3, f0 * 4.015, f0]
            var ol = fs.map { SawOsc(freq: $0, phase: rnd.unit()) }, or = fs.map { SawOsc(freq: $0 * 1.004, phase: rnd.unit()) }
            var fl = SVF(), fr = SVF()
            return stereo(2.2, anchor: 0) { _, t in
                var a = 0.0, b = 0.0
                for i in 0..<5 { a += ol[i].next(); b += or[i].next() }
                let c = 140 + 1_500 * exp(-t * 2.6), e = min(1, t * 200) * exp(-t * 1.7)
                fl.process(a / 5, cutoff: c, q: 0.9); fr.process(b / 5, cutoff: c, q: 0.9)
                let sub = sin(tau * (38 * t + 3 * (1 - exp(-t * 12)))) * exp(-t * 3) * 0.7
                return (tanh((fl.low * 2.4 + sub) * 1.2) * e, tanh((fr.low * 2.4 + sub) * 1.2) * e)
            }
        case .riser:
            let d = Self.riserSeconds
            var fl = SVF(), fr = SVF()
            var ph = 0.0
            return stereo(d, anchor: d) { i, t in
                let x = t / d
                ph += f0 * 8 * pow(2, x * x * 1.0) / sr
                let c = 300 * pow(2, x * 4.6)
                fl.process(rnd.bipolar(), cutoff: c, q: 1.3); fr.process(rnd.bipolar(), cutoff: c, q: 1.3)
                let trem = 0.7 + 0.3 * sin(tau * (4 * t + 6 * t * t / d))
                let e = pow(x, 2.2) * (i > Int(d * sr) - 240 ? Double(Int(d * sr) - i) / 240 : 1)
                let tone = tanh(sin(tau * ph) * 2) * 0.16
                return ((fl.band + tone) * e * trem, (fr.band + tone) * e * trem)
            }
        case .whoosh, .wind:
            let w = k == .wind
            let a = w ? 0.7 : 0.34, d = w ? 1.8 : 0.8
            var fl = SVF(), fr = SVF()
            return stereo(d, anchor: a) { _, t in
                // sale fino al taglio, poi scende: il suono attraversa da sinistra a destra
                let up = t < a
                let e = up ? pow(t / a, 2.4) : exp(-(t - a) * (w ? 3 : 9))
                let c = up ? 350 * pow(2, t / a * (w ? 1.6 : 3.2)) : (w ? 1_050 : 3_200) * exp(-(t - a) * (w ? 0.9 : 4)) + 250
                fl.process(rnd.bipolar(), cutoff: c, q: w ? 1.6 : 1.0); fr.process(rnd.bipolar(), cutoff: c * 1.07, q: w ? 1.6 : 1.0)
                let p = min(1, max(0, t / (2 * a)))
                return (fl.band * e * (1 - 0.6 * p), fr.band * e * (0.4 + 0.6 * p))
            }
        case .swell:
            // accordo al contrario che si chiude sul taglio
            let third = minor ? 1.1892 : 1.2599
            let fs = [f0 * 8, f0 * 8 * third, f0 * 8 * 1.4983, f0 * 16]
            let d = 1.1
            var fl = SVF(), fr = SVF()
            return stereo(d + 0.12, anchor: d) { _, t in
                let e = t < d ? pow(t / d, 3) : exp(-(t - d) * 45)
                var a = 0.0, b = 0.0
                for (i, f) in fs.enumerated() { a += sin(tau * f * t + Double(i)); b += sin(tau * f * 1.003 * t + Double(i) * 2) }
                fl.process(rnd.bipolar(), cutoff: 900 + 3_500 * min(1, t / d), q: 0.8); fr.process(rnd.bipolar(), cutoff: 900 + 3_500 * min(1, t / d), q: 0.8)
                return ((a * 0.2 + fl.band * 0.35) * e, (b * 0.2 + fr.band * 0.35) * e)
            }
        case .hit:
            let f = f0 * 16
            return stereo(0.7, anchor: 0) { _, t in
                let c = rnd.bipolar() * exp(-t * 300) * 0.4
                let w = tau * f * t
                let s1 = sin(w) * exp(-t * 8)
                let s2 = 0.5 * sin(w * 1.4983) * exp(-t * 10)
                let s = s1 + s2
                let g = sin(w * 2.76) * exp(-t * 22) * 0.35
                let a = min(1, t * 2000)
                return ((s * 0.6 + g + c) * a, (s * 0.6 - g + c) * a)
            }
        case .tick:
            return stereo(0.09, anchor: 0) { _, t in
                let tone = sin(tau * 1_900 * t) * 0.6 + sin(tau * 3_100 * t) * 0.3
                let noise = rnd.bipolar() * 0.3 * exp(-t * 500)
                let v = (tone + noise) * exp(-t * 85) * min(1, t * 4000)
                return (v, v)
            }
        case .glitch:
            var hold = 0.0, hold2 = 0.0
            return stereo(0.2, anchor: 0.1) { i, t in
                let slice = Int(t / 0.025)
                if i % (6 + slice * 5) == 0 { hold = rnd.bipolar(); hold2 = rnd.bipolar() }
                let on = slice % 3 == 1 ? 0.25 : 1.0
                let hz = f0 * Double(8 + (slice * 5) % 11)
                let z = sin(tau * hz * t) > 0 ? 0.35 : -0.35
                let e = on * min(1, t * 800) * exp(-t * 7)
                return ((hold * 0.45 + z) * e, (hold2 * 0.45 + z) * e)
            }
        case .shimmer:
            // granelli di campanella sulla scala dell'accordo
            let third = minor ? 1.1892 : 1.2599
            let ratios = [1.0, third, 1.4983, 2, 2 * third, 2.9966, 4]
            var grains: [(at: Double, f: Double, p: Double)] = []
            for g in 0..<16 {
                let at: Double = Double(g) * 0.045 + rnd.unit() * 0.02
                let f: Double = f0 * 32 * ratios[(g * 3) % 7]
                grains.append((at: at, f: f, p: rnd.unit()))
            }
            return stereo(1.6, anchor: 0.35) { _, t in
                var a = 0.0, b = 0.0
                for g in grains where t >= g.at {
                    let v = sin(tau * g.f * (t - g.at)) * exp(-(t - g.at) * 7) * min(1, (t - g.at) * 300)
                    a += v * (1 - g.p); b += v * g.p
                }
                return (a * 0.3, b * 0.3)
            }
        case .pop:
            var ph = 0.0
            return stereo(0.12, anchor: 0) { _, t in
                ph += (420 + 700 * min(1, t * 22)) / sr
                let v = sin(tau * ph) * exp(-t * 42) * min(1, t * 1200)
                return (v, v)
            }
        case .punch:
            // tonfo corto: corpo che scende di tono e schiocco filtrato
            var ph = 0.0
            var f = SVF()
            return stereo(0.32, anchor: 0) { _, t in
                ph += (62 + 150 * exp(-t * 38)) / sr
                f.process(rnd.bipolar(), cutoff: 700 + 3_200 * exp(-t * 60), q: 0.8)
                let v = (tanh(sin(tau * ph) * 2.2) * exp(-t * 15) + f.low * exp(-t * 34) * 1.3) * min(1, t * 2500)
                return (v, v)
            }
        case .guard_:
            // parata: legno e metallo smorzati
            return stereo(0.24, anchor: 0) { _, t in
                let a = sin(tau * 410 * t) * exp(-t * 26), b = sin(tau * 1_130 * t) * exp(-t * 40) * 0.5
                let v = (a + b + rnd.bipolar() * exp(-t * 160) * 0.6) * min(1, t * 3000)
                return (v, v)
            }
        case .blip:
            return stereo(0.14, anchor: 0) { _, t in
                let f = t < 0.05 ? f0 * 32 : f0 * 32 * 1.4983
                let e = t < 0.05 ? min(1, t * 900) * min(1, (0.05 - t) * 900) : exp(-(t - 0.05) * 45) * min(1, (t - 0.05) * 900)
                let v = (sin(tau * f * t) + 0.2 * sin(tau * f * 2 * t)) * e * 0.6
                return (v, v)
            }
        }
    }
}
