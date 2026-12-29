// Prova su Linux/Mac del vero codice audio dell'app (CanaliAI/Render/*.swift), senza AVFoundation.
//   audio-test check                      controlli automatici
//   audio-test demo voce.f32 fuori/ look mood seed   video di prova con la voce data (f32 mono 48 kHz)
//   audio-test words voce.f32 "testo"     tempi delle parole stimati dall'audio
import Foundation

enum RuleBook { static let speechLead = 0.12; static let minShot = 2.0 }

var failed = 0
func check(_ ok: Bool, _ what: String) { print((ok ? "ok    " : "FALLITO ") + what); if !ok { failed += 1 } }

func readF32(_ p: String) -> [Float] {
    let d = try! Data(contentsOf: URL(fileURLWithPath: p))
    return d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
}

/// WAV stereo float a 48 kHz.
final class WavOut {
    private var data = Data(), url: URL
    private(set) var l: [Float] = [], r: [Float] = []
    init(_ p: String) { url = URL(fileURLWithPath: p) }
    func add(_ a: [Float], _ b: [Float]) { l += a; r += b }
    func close() throws {
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { data.append(contentsOf: $0) } }
        let bytes = l.count * 8
        data.append(contentsOf: "RIFF".utf8); u32(36 + bytes); data.append(contentsOf: "WAVEfmt ".utf8); u32(16); u16(3); u16(2)
        u32(48_000); u32(384_000); u16(8); u16(32); data.append(contentsOf: "data".utf8); u32(bytes)
        var x = [Float](repeating: 0, count: l.count * 2)
        for i in l.indices { x[2 * i] = l[i]; x[2 * i + 1] = r[i] }
        x.withUnsafeBytes { data.append(contentsOf: $0) }
        try data.write(to: url)
    }
}

/// Motore finto: consegna in ordine i pezzi di una registrazione vera, divisa nelle pause piu' lunghe.
final class FileEngine: SpeechEngine {
    let name = "file"
    private var parts: [[Float]]
    private var i = 0
    init(_ x: [Float], pieces: Int) {
        let w = 480, lv = VoiceChain.rmsWindows(x, w), g = (lv.max() ?? 0) * 0.02
        var gaps: [(Int, Int)] = [], s = -1
        for (k, v) in lv.enumerated() { if v < g { if s < 0 { s = k } } else { if s > 0 { gaps.append((s, k)) }; s = -1 } }
        let cuts = gaps.sorted { $0.1 - $0.0 > $1.1 - $1.0 }.prefix(pieces - 1).map { ($0.0 + $0.1) / 2 * w }.sorted()
        parts = []
        var a = 0
        for c in cuts + [x.count] { parts.append(Array(x[a..<c])); a = c }
    }
    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        defer { i += 1 }
        return SpeechAudio(samples: parts[i % parts.count], sampleRate: 48_000)
    }
}
/// Motore finto: rumore modulato come una voce, con i tempi veri delle parole.
final class FakeEngine: SpeechEngine {
    let name = "finto"
    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        var r = AudioRandom(text.utf16.count)
        var x = [Float](repeating: 0, count: 9_600), marks: [SpeechWordMark] = [], off = 0
        for w in text.split(separator: " ") {
            marks.append(SpeechWordMark(utf16Offset: off, seconds: Double(x.count) / 48_000))
            off += w.utf16.count + 1
            let n = Int(4_800 * WordTiming.weight(w) / 1.6)
            for i in 0..<n { x.append(Float(sin(Double(i) / Double(n) * .pi) * r.bipolar() * 0.3)) }
            x += [Float](repeating: 0, count: 480)
        }
        return SpeechAudio(samples: x + [Float](repeating: 0, count: 14_400), sampleRate: 48_000, marks: marks)
    }
}

func lufs(_ l: [Float], _ r: [Float]) -> Double { var m = LoudnessMeter(); for i in l.indices { m.add(l[i], r[i]) }; return m.integrated ?? -99 }
func tone(_ hz: Double, _ db: Double, _ sec: Double) -> [Float] { (0..<Int(sec * 48_000)).map { Float(dbToGain(db) * sin(2 * .pi * hz * Double($0) / 48_000)) } }

func runChecks() async throws {
    // misura del volume: EBU Tech 3341, casi 1 e 2, piu' la soglia
    let a = tone(1_000, -23, 20), b = tone(1_000, -33, 20)
    check(abs(lufs(a, a) + 23) < 0.1, "metro: 1 kHz a -23 dBFS = \(lufs(a, a)) LUFS")
    check(abs(lufs(b, b) + 33) < 0.1, "metro: 1 kHz a -33 dBFS = \(lufs(b, b)) LUFS")
    let g = tone(1_000, -36, 10) + tone(1_000, -23, 60) + tone(1_000, -36, 10)
    check(abs(lufs(g, g) + 23) < 0.1, "metro: soglia relativa (caso 3) = \(lufs(g, g)) LUFS")

    // limitatore
    var lim = TruePeakLimiter(ceilingDb: -1.5), top: Float = 0
    var r = AudioRandom(1)
    for i in 0..<96_000 { let v = Float(sin(Double(i) * .pi / 2 + 0.7) * (i % 9_000 < 200 ? 3 : 0.4) + r.bipolar() * 0.1); let o = lim.process(v, v); top = max(top, abs(o.0)) }
    check(top <= Float(dbToGain(-1.5)) * 1.01, "limitatore: picco \(gainToDb(Double(top))) dBFS")

    // testo
    let say: [(String, String)] = [("l'acqua è 3,5 volte", "l'acqua è tre virgola cinque volte"), ("100 euro", "cento euro"), ("80%", "ottanta per cento"),
        ("1.000", "mille"), ("nel 1998", "nel millenovecentonovantotto"), ("l'AI", "l'ei ai"), ("ai canali", "ai canali"), ("GPU.", "gi pi u."), ("20€", "venti euro"),
        ("alle 10:30", "alle dieci e trenta"), ("23", "ventitré"), ("ECCO", "ecco"), ("di Cheope, e d'Euclide.", "di Kéope, e d'Euclìde."), ("E' vero", "È vero"), ("5km", "cinque chilometri"), ("180", "centottanta"), ("3D", "tre di"), ("2.500.000", "due milioni e cinquecentomila"), ("0,05", "zero virgola zero cinque"), ("GPT-4", "gi pi ti quattro"), ("Perché?", "Perché?")]
    for (x, y) in say { let z = SpeechText.tokens(x, language: "it-IT").map(\.spoken).joined(separator: " "); check(z == y, "testo: \(x) -> \(z)") }
    let tk = SpeechText.tokens("Ciao 🚀 mondo! Come va?", language: "it-IT")
    check(tk.count == 5 && tk[1].spoken.isEmpty, "testo: l'emoji resta nei sottotitoli e non si legge")
    check(SpeechText.segments(tk).map(\.text) == ["Ciao mondo!", "Come va?"], "testo: diviso in frasi")
    check(SpeechText.tokens("AI in 5 min", language: "en-US").map(\.spoken) == ["AI", "in", "5", "min"], "testo: altre lingue intatte")

    // ritaglio e volume della voce
    var x = [Float](repeating: 0, count: 24_000); for i in 0..<48_000 { x.append(Float(r.bipolar() * 0.05 * (0.6 + 0.4 * sin(Double(i) / 900)))) }; x += [Float](repeating: 0, count: 24_000)
    let t = VoiceChain.trim(x)
    check(abs(Double(24_000 - t.removedAtStart) / 48 - 30) <= 5, "voce: silenzio iniziale ridotto a \(Double(24_000 - t.removedAtStart) / 48) ms")
    check(abs(VoiceChain.speechRmsDb(VoiceChain.process(t.samples)) + 20) < 0.6, "voce: RMS \(VoiceChain.speechRmsDb(VoiceChain.process(t.samples))) dB")
    var hp = Biquad.highPass(80); let lowT = tone(40, 0, 1).map { Float(hp.process(Double($0))) }
    check(gainToDb(Double(lowT[24_000...].max()!)) < -6, "voce: 40 Hz a \(gainToDb(Double(lowT[24_000...].max()!))) dB")

    // tempi delle parole con segni veri
    let line = "L'acqua del mare è 3,5 volte più salata. Ma perché?"
    let eng = FakeEngine()
    let sp = try await AudioPipeline.speakLine(line, engine: eng, options: SpeechOptions(), mood: .energetic, hook: true) { s, _ in s }
    check(sp.words.count == line.split(separator: " ").count && sp.marked == sp.words.count, "parole: \(sp.marked)/\(sp.words.count) con tempo vero")
    check(zip(sp.words, sp.words.dropFirst()).allSatisfy { $0 < $1 } && sp.words[0] < 0.06, "parole: in ordine, la prima a \(sp.words[0]) s")

    // piani musicali
    var sigs = Set<String>()
    for look in MusicKit.allCases { for seed in 0..<12 { sigs.insert(MusicPlan.make(look: look.rawValue, mood: .energetic, seed: seed * 7_919).signature) } }
    check(sigs.count > 70, "musica: \(sigs.count) firme diverse su 96 video")
    var kits = Set<MusicKit>(); for s in 0..<40 { kits.insert(MusicPlan.make(look: nil, mood: AudioPipeline.mood(nil, seed: s), seed: s).kit) }
    check(kits.count >= 6, "musica: senza look escono \(kits.count) generi")
    let p1 = MusicPlan.make(look: "neon", mood: .energetic, seed: 5)
    check(MusicPlan.make(look: "neon", mood: .energetic, seed: 5, avoid: p1.signature).signature != p1.signature, "musica: mai uguale al video precedente")

    // intera catena, Short e video lungo, tutti i generi
    let lines = ["Perché il mare è salato, ma i fiumi no?", "La pioggia scioglie i sali delle rocce e li porta verso il mare.", "Il sole fa evaporare l'acqua, ma il sale resta lì.", "Ogni anno arrivano 4.000 milioni di tonnellate di sali.", "Ma non è la parte più strana.", "Il mare era salato già 3,8 miliardi di anni fa. Iscriviti per altri."]
    let styles = ["reveal", "city", "orbs", "turntable", "flythrough", "reveal"]
    for look in MusicKit.allCases {
        for mood in [MusicMood.energetic, .calm] {
            var q = NarrationRequest(lines: lines, styles: styles, hasTitle: styles.map { _ in true })
            q.look = look.rawValue; q.mood = mood.rawValue; q.seed = 42
            let w = WavOut("/dev/null")
            let u = URL(fileURLWithPath: NSTemporaryDirectory() + "t-\(look.rawValue).caf")
            let n = try await AudioPipeline.build(q, engine: FakeEngine(), url: u, resample: { s, _ in s }) { w.add($0, $1) }
            let rep = n.report!, total = n.shotDurations.reduce(0, +)
            let ok = abs(rep.lufs + 14) < 0.5 && w.l.count == Int((total * 48_000).rounded()) && n.rms.count == Int((total * 60).rounded()) && n.musicLow.count == n.rms.count
            check(ok, String(format: "%@/%@: %.1f s, %.2f LUFS, limitatore %.1f dB, musica sotto la voce %.1f LU, %d effetti", look.rawValue, mood.rawValue, total, rep.lufs, rep.limiterDb, rep.musicUnderVoice ?? 0, n.cues.count))
            check((rep.musicUnderVoice ?? 0) < -17, "  voce sempre davanti")
            check(!FileManager.default.fileExists(atPath: u.deletingPathExtension().appendingPathExtension("music.tmp").path), "  file temporaneo cancellato")
            var t = 0.0, beat = 0
            let half = (n.beats[1] - n.beats[0]) / 2
            for d in n.shotDurations { t += d; if n.beats.contains(where: { abs($0 - t) < 0.001 || abs($0 + half - t) < 0.001 }) || t == total { beat += 1 } }
            check(n.shotDurations.allSatisfy { abs($0 * 30 - ($0 * 30).rounded()) < 1e-6 } && beat * 10 >= n.shotDurations.count * 7, "  \(beat)/\(n.shotDurations.count) tagli sul battito, tutti su un fotogramma")
            let e0 = VoiceChain.rmsWindows(Array(w.l[0..<4_800]), 4_800)[0]
            check(gainToDb(Double(e0)) > -30, String(format: "  suono dal primo istante (%.1f dBFS)", gainToDb(Double(e0))))
        }
    }
    // stesso seme = stesso audio
    let pl: MusicPlan = { var p = MusicPlan.make(look: "pastel", mood: .warm, seed: 9); p.arrange(shotStarts: [0, 4, 8], chapters: [nil, nil, nil], total: 12); return p }()
    let e1 = MusicEngine(plan: pl), e2 = MusicEngine(plan: pl)
    var same = true
    for _ in 0..<40 { let u = e1.next(4_096), v = e2.next(1_000), v2 = e2.next(3_096); same = same && u.l == v.l + v2.l && u.r == v.r + v2.r }
    check(same, "musica: identica bit per bit, qualunque sia la dimensione dei blocchi")

    // video lungo con capitoli
    var q = NarrationRequest(lines: (0..<24).map { _ in lines[1] + " " + lines[2] }, styles: (0..<24).map { styles[$0 % 6] }, hasTitle: (0..<24).map { $0 % 4 == 0 }, chapters: (0..<24).map { $0 / 6 })
    q.look = "documentary"; q.mood = "calm"
    let w = WavOut("/dev/null"), t0 = Date()
    let n = try await AudioPipeline.build(q, engine: FakeEngine(), url: URL(fileURLWithPath: NSTemporaryDirectory() + "long.caf"), resample: { s, _ in s }) { w.add($0, $1) }
    let tot = n.shotDurations.reduce(0, +)
    check(abs(n.report!.lufs + 14) < 0.5, String(format: "lungo: %.0f s fatti in %.0f s, %.2f LUFS", tot, Date().timeIntervalSince(t0), n.report!.lufs))
    // senza musica
    q.music = false; q.chapters = []; q.lines = Array(q.lines.prefix(3))
    let w2 = WavOut("/dev/null")
    let n2 = try await AudioPipeline.build(q, engine: FakeEngine(), url: URL(fileURLWithPath: NSTemporaryDirectory() + "nm.caf"), resample: { s, _ in s }) { w2.add($0, $1) }
    check(n2.cues.isEmpty && n2.musicLow.isEmpty && abs(n2.report!.lufs + 14) < 0.5, String(format: "senza musica: %.2f LUFS", n2.report!.lufs))

    // i suoni delle figure 3D: quando la cosa si vede succedere, non a turno
    var f = NarrationRequest(lines: ["La Luna ha tanti crateri.", "Un sasso colpisce la superficie e scava.", "Poi il bordo cede piano.", "Il vento non soffia mai lassù."])
    f.look = "neon"; f.mood = "energetic"; f.seed = 42
    f.eventi = [.init(nome: "scoppio", parola: .init(frase: 1, posto: 2), dura: 1.9, colpo: 0.3), .init(nome: "spinta", parola: .init(frase: 2, posto: 3), dura: 0.6), .init(nome: "scoppio", parola: .init(frase: 2, posto: 4), dura: 0.95),
                .init(nome: "soffio", parola: .init(frase: 3, posto: 3.5), dura: 1), .init(nome: "nuovo", parola: .init(frase: 0, posto: 1), dura: 1)]
    func fai(_ q: NarrationRequest) async throws -> Narration { let w = WavOut("/dev/null"); return try await AudioPipeline.build(q, engine: FakeEngine(), url: URL(fileURLWithPath: NSTemporaryDirectory() + "ev.caf"), resample: { s, _ in s }) { w.add($0, $1) } }
    let e = try await fai(f), st = e.shotDurations.indices.map { e.shotDurations[..<$0].reduce(0, +) }, W = e.wordTimes.map { $0! }
    let attesi = [st[1] + W[1][2] - 0.14 + 0.57, st[2] + W[2][4] - 0.14, st[3] + (W[3][3] + W[3][4]) / 2 - 0.14]
    check(e.cues.map(\.kind) == [.impact, .impact, .wind] && zip(e.cues, attesi).allSatisfy { abs($0.t - $1) < 0.1 }, "figure: suoni \(e.cues.map { ($0.t * 100).rounded() / 100 }) dove si vede il colpo \(attesi.map { ($0 * 100).rounded() / 100 }), mai due in due secondi")
    check(abs(e.report!.lufs + 14) < 0.5 && e.cues.allSatisfy { $0.gainDb <= -28 && $0.gainDb >= -34 }, String(format: "figure: %.2f LUFS, effetti sotto la voce", e.report!.lufs))
    let primaParola = SFXRules.daScena([.init(nome: "scoppio", parola: .init(frase: 1, posto: 0), dura: 1)], inizi: [0, 4], totale: 9, mood: .epic) { i, _ in [0, 4][i] + RuleBook.speechLead }
    check(primaParola.count == 1 && !(primaParola[0].t > 4 + RuleBook.speechLead - 0.15 && primaParola[0].t < 4 + RuleBook.speechLead) && abs(primaParola[0].t - 4) < 0.1, "figure: nessun colpo nei 150 ms prima della voce \(primaParola.map(\.t))")
    f.eventi = []; let vuoto = try await fai(f); f.music = false; f.eventi = [.init(nome: "scoppio", parola: .init(frase: 1, posto: 2), dura: 1)]; let muto = try await fai(f)
    check(vuoto.cues.isEmpty && muto.cues.isEmpty && vuoto.shotDurations == e.shotDurations, "figure: niente che succede o musica spenta = zero effetti, e la voce dura uguale")
}

let arg = CommandLine.arguments
switch arg.count > 1 ? arg[1] : "check" {
case "demo":
    let voice = readF32(arg[2]), dir = arg[3], look = arg[4], mood = arg[5], seed = Int(arg[6]) ?? 7
    let lines = ["Questo trucco ti fa risparmiare cento euro al mese, e quasi nessuno lo conosce!", "Bastano cinque minuti per attivarlo dal telefono.",
                 "Guarda fino alla fine, perché il terzo passaggio è quello che cambia davvero tutto."]
    // la registrazione ha tre frasi: ripetuta due volte fa uno Short di sei scene
    var q = NarrationRequest(lines: lines + lines, styles: ["reveal", "city", "orbs", "turntable", "flythrough", "reveal"], hasTitle: [true, true, false, true, false, true])
    q.look = look; q.mood = mood; q.seed = seed
    let base = dir + "/\(look)-\(mood)"
    let out = WavOut(base + ".wav")
    let t0 = Date()
    let n = try await AudioPipeline.build(q, engine: FileEngine(voice, pieces: 3), url: URL(fileURLWithPath: base + ".caf"), resample: { s, _ in s }) { out.add($0, $1) }
    try out.close()
    let info = String(format: "{\"file\":\"%@-%@\",\"signature\":\"%@\",\"seconds\":%.2f,\"render\":%.1f,\"lufs\":%.2f,\"limiter\":%.1f,\"musicUnderVoice\":%.1f}", look, mood, n.signature ?? "",
                      n.shotDurations.reduce(0, +), Date().timeIntervalSince(t0), n.report!.lufs, n.report!.limiterDb, n.report!.musicUnderVoice ?? 0)
    print(info)
    // tracce separate e piano, per i controlli in test_audio.py
    struct Plan: Encodable { let durations: [Double], words: [[Double]?], beats: [Double], cues: [SFXCue], speech: [Double] }
    try JSONEncoder().encode(Plan(durations: n.shotDurations, words: n.wordTimes, beats: n.beats, cues: n.cues, speech: n.speechDurations)).write(to: URL(fileURLWithPath: base + ".json"))
    if arg.count > 7 {
        var p = MusicPlan.make(look: look, mood: MusicMood(rawValue: mood)!, seed: seed)
        var s = 0.0; let st = n.shotDurations.map { d -> Double in defer { s += d }; return s }
        p.arrange(shotStarts: st, chapters: st.map { _ in nil }, total: s)
        let m = MusicEngine(plan: p), w = WavOut(base + ".musica.wav")
        for _ in 0..<Int(s * 48_000) / 4_800 { let b = m.next(4_800); w.add(b.l, b.r) }
        try w.close()
    }
case "words":
    let (clean, cut) = VoiceChain.trim(readF32(arg[2]))
    let tk = SpeechText.tokens(arg[3], language: "it-IT"), seg = SpeechText.segments(tk, whole: true)[0]
    let t = WordTiming.estimate(seg, samples: clean)
    for (w, s) in zip(seg.words, t) { print(String(format: "%.3f\t", s + Double(cut) / 48_000) + tk[w.token].caption) }
default:
    try await runChecks()
    print(failed == 0 ? "TUTTO OK" : "\(failed) controlli falliti")
    exit(failed == 0 ? 0 : 1)
}
