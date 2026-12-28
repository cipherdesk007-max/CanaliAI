import Foundation

/// Cosa serve per costruire tutto l'audio di un video.
struct NarrationRequest {
    var lines: [String]
    /// Per ogni scena: stile ("reveal", "city"...), se ha un titolo a schermo, capitolo (nil negli Shorts).
    var styles: [String] = []
    var hasTitle: [Bool] = []
    var chapters: [Int?] = []
    /// Scene d'azione: i suoni dei colpi cadono negli stessi istanti dell'immagine.
    var duels: [DuelScene?] = []
    var voiceId: String = ""
    var language: String = "it-IT"
    var music: Bool = true
    var seed: Int = 7
    /// Nomi del look system (VideoLook.rawValue, VideoMood.rawValue); nil o sconosciuti = scelti dal seme.
    var look: String? = nil
    var mood: String? = nil
    /// `signature` del video precedente del canale: la musica nuova sara' diversa.
    var avoidSignature: String? = nil
    /// Voce un filo piu' svelta (>1) o piu' distesa (<1), per stare nei tempi di uno Short.
    var svelta = 1.0
    /// Short 3D: i suoni delle cose che si vedono succedere. nil = effetti scelti dallo stile delle scene, come sempre; vuoto = nessun effetto.
    var eventi: [SuonoScena]? = nil
    /// Altra lingua dello stesso video: gli istanti gia' trovati con la voce italiana (le parole tradotte cadono altrove, le figure no).
    var effetti: [SFXCue]? = nil
}

/// Audio finito e tutto cio' che serve alla scena per andare a tempo.
struct Narration {
    var url: URL
    var shotDurations: [Double] = []
    /// Secondi dalla prima all'ultima sillaba in ogni scena.
    var speechDurations: [Double] = []
    /// Per ogni scena, inizio (s dall'inizio della scena) di ogni parola del sottotitolo divisa dagli spazi. nil = da stimare.
    var wordTimes: [[Double]?] = []
    /// Volume della voce a 60 campioni/s, 0...1 (window.__audio.rms).
    var rms: [Float] = []
    /// Battito della musica a 60 campioni/s, 0...1 (window.__audio.low); vuoto senza musica.
    var musicLow: [Float] = []
    /// Istanti dei battiti (s) ed effetti: per lampi e colpi di camera a tempo.
    var beats: [Double] = []
    var cues: [SFXCue] = []
    var signature: String? = nil
    /// Perche' ha parlato (anche solo da un certo punto) la voce di riserva di Apple; nil = quella scelta.
    var riserva: String? = nil
    var report: MasterReport? = nil
    /// Parole con il tempo dato dal motore vocale / parole totali (il resto e' stimato).
    var markedWords = 0, totalWords = 0
}

/// Dal testo all'audio finito: voce frase per frase, tagli sul battito, musica, effetti, mixaggio, master.
/// Non dipende da AVFoundation: il motore vocale, il ricampionamento e la scrittura del file arrivano da fuori.
enum AudioPipeline {
    static let tail = 0.35

    static func mood(_ name: String?, seed: Int) -> MusicMood {
        if let name, let m = MusicMood(rawValue: name.lowercased()) { return m }
        var r = AudioRandom(seed, 7)
        return [MusicMood.energetic, .warm, .mysterious, .epic][r.int(4)]
    }

    static func options(_ q: NarrationRequest, mood: MusicMood, line: Int) -> SpeechOptions {
        let long = q.chapters.contains { $0 != nil }
        var wpm = long ? 150.0 : 165.0
        var pitch = 1.0
        switch mood {
        case .energetic: wpm += 8; pitch = 1.03
        case .tense, .mysterious: wpm -= 12; pitch = 0.95
        case .epic: wpm -= 6; pitch = 0.96
        case .calm, .warm: wpm -= 5
        }
        if line == 0 { wpm *= 1.04; pitch *= 1.02 }                           // gancio: un filo piu' vivo
        if !long, line > 0, line == q.lines.count - 1 { wpm *= 0.97 }         // invito finale: piu' disteso
        return SpeechOptions(voiceId: q.voiceId, language: q.language, wordsPerMinute: wpm * q.svelta, pitch: pitch)
    }

    private static func pause(_ mark: Character?, mood: MusicMood, hook: Bool) -> Double {
        if hook, mark == "?" || mark == ":" || mark == "…" { return 0.35 }
        if mark == ":" || mark == ";" || mark == "—" { return 0.16 }
        return switch mood { case .energetic: 0.18; case .tense, .mysterious, .epic: 0.25; default: 0.22 }
    }

    /// Una battuta: voce pulita, inizio di ogni parola (s dall'inizio della voce), parole con tempo vero.
    static func speakLine(_ text: String, engine: SpeechEngine, options: SpeechOptions, mood: MusicMood, hook: Bool,
                          resample: ([Float], Double) throws -> [Float]) async throws -> (samples: [Float], words: [Double], marked: Int) {
        let tokens = SpeechText.tokens(text, language: options.language)
        var y: [Float] = []
        var times = [Double?](repeating: nil, count: tokens.count)
        var marked = 0
        let segs = SpeechText.segments(tokens, whole: !engine.splitsSentences)
        for (k, seg) in segs.enumerated() {
            let a = try await engine.synthesize(seg.text, options: options)
            let raw = a.sampleRate == AudioClock.rate ? a.samples : try resample(a.samples, a.sampleRate)
            var (clean, cut) = VoiceChain.trim(raw)
            guard !clean.isEmpty else { throw SpeechError.noAudio(engine.name) }
            let shift = Double(cut) / AudioClock.rate
            let marks = a.marks.map { SpeechWordMark(utf16Offset: $0.utf16Offset, seconds: $0.seconds - shift) }
            let guess = WordTiming.estimate(seg, samples: clean)
            let real = WordTiming.fromMarks(seg, marks: marks, length: Double(clean.count) / AudioClock.rate, guess: guess)
            if real != nil { marked += seg.words.count }
            let base = Double(y.count) / AudioClock.rate
            for (w, t) in zip(seg.words, real ?? guess) { times[w.token] = base + t }
            let f = min(240, clean.count / 2)
            for i in 0..<f { let g = Float(i) / Float(f); clean[i] *= g; clean[clean.count - 1 - i] *= g }
            y += clean
            if k + 1 < segs.count {
                y += [Float](repeating: 0, count: Int((pause(seg.endMark, mood: mood, hook: hook) - 0.06) * AudioClock.rate)) // 60 ms li lascia gia' il taglio dei silenzi
            }
        }
        // parole mute (emoji, trattini): stesso istante della parola dopo
        var next = Double(y.count) / AudioClock.rate
        var words = [Double](repeating: 0, count: tokens.count)
        for i in tokens.indices.reversed() { next = min(next, times[i] ?? next); words[i] = next }
        return (VoiceChain.process(y), words, marked)
    }

    /// Costruisce tutto. `sink` riceve il master stereo a 48 kHz, a blocchi (sinistra, destra).
    static func build(_ q: NarrationRequest, engine: SpeechEngine, url: URL,
                      resample: ([Float], Double) throws -> [Float],
                      sink: ([Float], [Float]) throws -> Void) async throws -> Narration {
        let mood = Self.mood(q.mood, seed: q.seed)
        var plan = q.music ? MusicPlan.make(look: q.look, mood: mood, seed: q.seed, avoid: q.avoidSignature) : nil
        var out = Narration(url: url)
        var voice: [Float] = []
        var starts: [Double] = []
        let lead = Int(RuleBook.speechLead * AudioClock.rate)
        var frame = 0
        try await engine.prepare(options: options(q, mood: mood, line: 0))
        for (i, raw) in q.lines.enumerated() {
            try Task.checkCancellation()
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            var samples: [Float] = []
            var words: [Double]? = nil
            if line.contains(where: { $0.isLetter || $0.isNumber }) {
                let r = try await speakLine(line, engine: engine, options: options(q, mood: mood, line: i), mood: mood, hook: i == 0, resample: resample)
                samples = r.samples
                words = r.words.map { $0 + RuleBook.speechLead }
                out.markedWords += r.marked
                out.totalWords += r.words.count
            }
            let spoken = Double(samples.count) / AudioClock.rate
            let need = Int((max(RuleBook.minShot, RuleBook.speechLead + spoken + tail) * Double(AudioClock.fps)).rounded(.up))
            let frames = plan?.shotFrames(start: frame, need: need) ?? need
            starts.append(Double(frame) / Double(AudioClock.fps))
            voice += [Float](repeating: 0, count: lead) + samples
            voice += [Float](repeating: 0, count: max(0, (frame + frames) * AudioClock.samplesPerFrame - voice.count))
            frame += frames
            out.shotDurations.append(Double(frames) / Double(AudioClock.fps))
            out.speechDurations.append(spoken)
            out.wordTimes.append(words)
        }
        engine.finish()

        let total = Double(frame) / Double(AudioClock.fps)
        let chapters = q.chapters.count == starts.count ? q.chapters : [Int?](repeating: nil, count: starts.count)
        let long = chapters.contains { $0 != nil }
        let kit = plan?.kit ?? MusicKit.pick(look: q.look, mood: mood, seed: q.seed)
        plan?.arrange(shotStarts: starts, chapters: chapters, total: total)
        let scenes = starts.indices.map { i in
            SFXRules.Scene(start: starts[i], duration: out.shotDurations[i], style: i < q.styles.count ? q.styles[i] : "",
                           hasTitle: i < q.hasTitle.count && q.hasTitle[i], opensChapter: i > 0 && chapters[i] != chapters[i - 1], duel: i < q.duels.count ? q.duels[i] : nil)
        }
        out.cues = !q.music ? [] : q.eventi.map { e in
            SFXRules.daScena(e, inizi: starts, totale: total, mood: mood) { i, p in
                let w = out.wordTimes[i] ?? [], a = Int(p), fine = RuleBook.speechLead + out.speechDurations[i]
                guard w.indices.contains(a) else { return starts[i] + fine }
                return starts[i] + w[a] + (p - Double(a)) * ((a + 1 < w.count ? w[a + 1] : fine) - w[a])
            }
        } ?? SFXRules.cues(scenes, kit: kit, mood: mood)
        if let plan {
            out.musicLow = MusicEngine(plan: plan).lowEnvelope()
            out.beats = plan.beats
            out.signature = plan.signature
        }
        let minor = plan.map { $0.scale[2] == 3 } ?? true
        let master = AudioMaster(voice: voice, plan: plan, cues: out.cues, bank: SFXBank(root: plan?.root ?? 0, minor: minor, seed: q.seed),
                                 fadeOut: long ? 1.5 : 0.6, temp: url.deletingPathExtension().appendingPathExtension("music.tmp"))
        out.report = try master.render(sink: sink)

        let env = VoiceChain.rmsWindows(voice, AudioClock.sampleRate / 60)
        let peak = max(env.max() ?? 1, 0.0001)
        out.rms = env.map { min(1, $0 / peak) }
        return out
    }
}
