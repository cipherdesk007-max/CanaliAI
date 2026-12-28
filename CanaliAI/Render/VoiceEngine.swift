import AVFoundation

/// Voci di Apple, offline: la migliore installata (Premium, poi Avanzata) o la Voce personale.
/// Si scaricano da Impostazioni > Accessibilita' > Contenuti letti e pronunciati > Voci.
final class AVSpeechEngine: SpeechEngine {
    let name = "Voci Apple"
    private let synth = AVSpeechSynthesizer()
    private var voice: AVSpeechSynthesisVoice?
    private var prepared: String?

    // MARK: scelta della voce

    private static func isPersonal(_ v: AVSpeechSynthesisVoice) -> Bool { v.voiceTraits.contains(.isPersonalVoice) }
    /// Voci "Eloquence" (Eddy, Flo, Nonna...) : robotiche, compaiono anche in italiano con qualita' di base.
    private static func isRobotic(_ v: AVSpeechSynthesisVoice) -> Bool { v.identifier.lowercased().contains("eloquence") }

    /// Le voci della lingua, dalla migliore. Escluse quelle per gioco; quelle robotiche solo in fondo.
    static func voices(language: String) -> [AVSpeechSynthesisVoice] {
        let prefix = String(language.prefix(2))
        func score(_ v: AVSpeechSynthesisVoice) -> Int {
            var s = v.quality == .premium ? 30 : v.quality == .enhanced ? 20 : 10
            if isRobotic(v) { s -= 9 }
            if v.language == language { s += 1 }
            return s
        }
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { score($0) != score($1) ? score($0) > score($1) : $0.name < $1.name }
    }

    /// La voce salvata nel canale, ma se e' solo quella di base e nel frattempo ne e' stata scaricata una migliore, quella.
    static func choose(_ o: SpeechOptions) -> [AVSpeechSynthesisVoice] {
        let all = voices(language: o.language)
        guard !o.voiceId.isEmpty, let saved = AVSpeechSynthesisVoice(identifier: o.voiceId) else { return all }
        let basic = saved.quality == .default && !isPersonal(saved)
        if basic, let best = all.first, best.quality != .default { return all }
        if basic, isRobotic(saved), let best = all.first, !isRobotic(best) { return all }
        return [saved] + all.filter { $0.identifier != saved.identifier }
    }

    func notice(options: SpeechOptions) -> String? {
        guard let v = Self.choose(options).first else {
            return "Nessuna voce installata per questa lingua. Scaricane una da Impostazioni > Accessibilità > Contenuti letti e pronunciati > Voci."
        }
        guard v.quality == .default, !Self.isPersonal(v) else { return nil }
        let where_ = options.language.hasPrefix("it") ? "Voci > Italiano" : "Voci"
        return "Sul telefono c'è solo la voce di base (\(v.name)), che suona robotica. Scarica una voce Premium o Avanzata, è gratis: Impostazioni > Accessibilità > Contenuti letti e pronunciati > \(where_). L'app la userà da sola."
    }

    // MARK: SpeechEngine

    /// Frase di prova nella lingua del canale: la velocita' di una voce si misura solo su parole della sua lingua.
    private static let trials = [
        "it": "Ogni giorno milioni di persone guardano lo stesso cielo, ma quasi nessuno si accorge di quello che succede davvero lassù, sopra le nuvole.",
        "en": "Every day millions of people look at the same sky, but almost nobody notices what is really happening up there, high above the clouds.",
        "es": "Cada día millones de personas miran el mismo cielo, pero casi nadie se da cuenta de lo que ocurre de verdad allá arriba, sobre las nubes.",
        "fr": "Chaque jour des millions de personnes regardent le même ciel, mais presque personne ne remarque ce qui se passe vraiment là-haut, au-dessus des nuages.",
        "de": "Jeden Tag schauen Millionen Menschen in denselben Himmel, aber fast niemand bemerkt, was dort oben über den Wolken wirklich passiert.",
        "pt": "Todos os dias milhões de pessoas olham para o mesmo céu, mas quase ninguém percebe o que acontece de verdade lá em cima, acima das nuvens.",
    ]
    private var speeds: [Double]?

    /// Trova una voce che produce davvero audio e misura una volta sola quanto corre (parole al minuto a due velocita').
    func prepare(options: SpeechOptions) async throws {
        let key = options.voiceId + "|" + options.language
        if prepared == key, voice != nil { return }
        var candidates = Array(Self.choose(options).prefix(4))
        if candidates.isEmpty, let v = AVSpeechSynthesisVoice(language: options.language) { candidates = [v] }
        let lang = String(options.language.prefix(2)).lowercased()
        for v in candidates {
            var known = Self.speeds(v, lang)
            if let trial = Self.trials[lang], known == nil {
                var wpm: [Double] = []
                for rate in [0.45, 0.55] {
                    guard let a = try await render(trial, voice: v, rate: Float(rate), pitch: 1) else { break }
                    let s = VoiceChain.trim(try VoiceEngine.resample(a.samples, from: a.sampleRate)).samples
                    guard s.count > 48_000 else { break }
                    wpm.append(Double(trial.split(separator: " ").count) / (Double(s.count) / AudioClock.rate) * 60)
                }
                guard wpm.count == 2 else { AppStore.diary("Voce \(v.name): non produce audio, provo la prossima"); continue }
                UserDefaults.standard.set(wpm, forKey: Self.speedKey(v, lang))
                known = wpm
                AppStore.diary(String(format: "Voce %@: %.0f parole/min a 0.45, %.0f a 0.55", v.name, wpm[0], wpm[1]))
            } else if Self.trials[lang] == nil {
                // lingua senza frase di prova: velocita' normale, si controlla solo che la voce mandi audio
                guard try await render("1, 2, 3, 4, 5.", voice: v, rate: 0.5, pitch: 1) != nil else { AppStore.diary("Voce \(v.name): non produce audio, provo la prossima"); continue }
            }
            speeds = known
            voice = v
            prepared = key
            return
        }
        throw SpeechError.noAudio(candidates.first?.name ?? options.language)
    }

    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        try await prepare(options: options)
        guard let voice else { throw SpeechError.noAudio(options.language) }
        var rate = 0.5
        if let w = speeds, w[1] - w[0] > 5 { rate = 0.45 + 0.1 * (options.wordsPerMinute - w[0]) / (w[1] - w[0]) }
        rate = min(0.60, max(0.42, rate))
        // seconda prova: a volte il servizio vocale di iOS salta una richiesta
        for _ in 0..<2 {
            if let a = try await render(text, voice: voice, rate: Float(rate), pitch: Float(options.pitch)) { return a }
        }
        throw SpeechError.noAudio(voice.name)
    }

    /// "voceVelocita." (senza lingua) era misurata sempre con la frase italiana: chiave nuova = si rimisura.
    private static func speedKey(_ v: AVSpeechSynthesisVoice, _ lang: String) -> String { "voceVelocita2.\(lang)." + v.identifier }
    private static func speeds(_ v: AVSpeechSynthesisVoice, _ lang: String) -> [Double]? {
        guard let a = UserDefaults.standard.array(forKey: speedKey(v, lang)) as? [Double], a.count == 2 else { return nil }
        return a
    }

    // MARK: sintesi

    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var chunks: [AVAudioPCMBuffer] = []
        var frames = 0
        /// posizione nel testo, byte dichiarati, fotogrammi gia' ricevuti quando il segno e' arrivato
        var marks: [(offset: Int, bytes: Int, before: Int)] = []
        var finished = false
        func finish(_ cont: CheckedContinuation<Void, Never>) {
            lock.lock(); defer { lock.unlock() }
            if !finished { finished = true; cont.resume() }
        }
        func result() -> (chunks: [AVAudioPCMBuffer], marks: [(offset: Int, bytes: Int, before: Int)]) {
            lock.lock(); defer { lock.unlock() }
            return (chunks, marks)
        }
    }

    /// nil = la voce non ha mandato audio.
    private func render(_ text: String, voice: AVSpeechSynthesisVoice, rate: Float, pitch: Float) async throws -> SpeechAudio? {
        let utt = AVSpeechUtterance(string: text)
        utt.voice = voice
        utt.rate = rate
        utt.pitchMultiplier = pitch
        utt.postUtteranceDelay = 0
        let box = Box()
        // tempo massimo: alcune voci non mandano il buffer vuoto finale, senza limite si resterebbe fermi
        let timeout = UInt64(max(10, text.split(separator: " ").count * 2)) * 1_000_000_000
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            synth.write(utt, toBufferCallback: { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 { box.finish(cont) } else {
                    box.lock.lock()
                    if !box.finished { box.chunks.append(pcm); box.frames += Int(pcm.frameLength) }
                    box.lock.unlock()
                }
            }, toMarkerCallback: { markers in
                box.lock.lock()
                for m in markers where m.mark == .word { box.marks.append((m.textRange.location, Int(m.byteSampleOffset), box.frames)) }
                box.lock.unlock()
            })
            Task { try? await Task.sleep(nanoseconds: timeout); box.finish(cont) }
        }
        let (chunks, marks) = box.result()
        guard let first = chunks.first else { return nil }
        let sr = first.format.sampleRate
        var out: [Float] = []
        for c in chunks { out.append(contentsOf: Self.floats(c)) }
        guard out.contains(where: { abs($0) > 0.001 }) else { return nil }
        let frameBytes = max(1, Int(first.format.streamDescription.pointee.mBytesPerFrame))
        return SpeechAudio(samples: out, sampleRate: sr, marks: Self.decode(marks, text: text, samples: out, sampleRate: sr, frameBytes: frameBytes))
    }

    /// `byteSampleOffset` non vale uguale per tutte le voci (dall'inizio della frase o del singolo pezzo, a 16 o 32 bit):
    /// si prova ogni lettura e si tiene quella piu' vicina a dove le parole si sentono davvero. Se nessuna torna, niente segni.
    private static func decode(_ marks: [(offset: Int, bytes: Int, before: Int)], text: String, samples: [Float], sampleRate: Double,
                               frameBytes: Int) -> [SpeechWordMark] {
        guard !marks.isEmpty, let y = try? VoiceEngine.resample(samples, from: sampleRate) else { return [] }
        let seg = SpeechText.segments(SpeechText.tokens(text, language: "xx"), whole: true)
        guard let s = seg.first else { return [] }
        let (clean, cut) = VoiceChain.trim(y)
        let shift = Double(cut) / AudioClock.rate
        let guess = WordTiming.estimate(s, samples: clean).map { $0 + shift }
        var best: (gap: Double, marks: [SpeechWordMark])?
        for bytes in Set([frameBytes, 2, 4]) {
            for relative in [false, true] {
                let m = marks.map { SpeechWordMark(utf16Offset: $0.offset, seconds: Double($0.bytes / bytes + (relative ? $0.before : 0)) / sampleRate) }
                guard let t = WordTiming.fromMarks(s, marks: m, length: Double(samples.count) / sampleRate, guess: guess) else { continue }
                let gap = WordTiming.meanGap(t, guess)
                if gap < best?.gap ?? 9 { best = (gap, m) }
            }
        }
        return best?.marks ?? []
    }

    /// Primo canale in Float, qualunque sia il formato della voce.
    private static func floats(_ b: AVAudioPCMBuffer) -> [Float] {
        let n = Int(b.frameLength), step = b.stride
        if let p = b.floatChannelData?[0] { return (0..<n).map { p[$0 * step] } }
        if let p = b.int16ChannelData?[0] { return (0..<n).map { Float(p[$0 * step]) / 32_768 } }
        if let p = b.int32ChannelData?[0] { return (0..<n).map { Float(Double(p[$0 * step]) / 2_147_483_648) } }
        return []
    }
}

/// Punto d'ingresso dell'app: collega il motore vocale, il montaggio audio (AudioPipeline) e il file su disco.
final class VoiceEngine {
    /// Vuoto o "supertonic:..." = voce naturale sul telefono (se non si puo' usare parla la migliore voce di Apple); il resto = voce di Apple scelta.
    static func isNatural(_ voiceId: String) -> Bool { voiceId.isEmpty || voiceId.hasPrefix("supertonic:") }
    static func engine(for voiceId: String) -> SpeechEngine {
        #if PROVA_TELEFONO
        // solo nella prova sul telefono simulato (telefono.yml), mai nell'app consegnata
        if !isNatural(voiceId) { return VoceProva() }
        #endif
        return isNatural(voiceId) ? SupertonicEngine(settings: .init(mastering: false)) : AVSpeechEngine()
    }

    /// Le versioni vecchie scrivevano da sole una voce di Apple in ogni canale: solo la Voce personale era una scelta certa.
    static func migrated(_ voiceId: String) -> String {
        guard !isNatural(voiceId) else { return voiceId }
        return AVSpeechSynthesisVoice(identifier: voiceId)?.voiceTraits.contains(.isPersonalVoice) == true ? voiceId : ""
    }

    static func voices(language: String) -> [AVSpeechSynthesisVoice] { AVSpeechEngine.voices(language: language) }
    static func requestPersonalVoice() async { _ = await AVSpeechSynthesizer.requestPersonalVoiceAuthorization() }

    /// Avviso per l'utente se la voce del canale suonera' male (nil = tutto bene).
    static func notice(voiceId: String, language: String) -> String? {
        engine(for: voiceId).notice(options: SpeechOptions(voiceId: voiceId, language: language))
    }

    /// Crea l'audio completo del video (CAF stereo a 48 kHz, -14 LUFS) in `url`.
    func buildNarration(_ request: NarrationRequest, to url: URL) async throws -> Narration {
        try? FileManager.default.removeItem(at: url)
        let engine = Self.engine(for: request.voiceId)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: AudioClock.rate, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        var result = try await AudioPipeline.build(request, engine: engine, url: url, resample: { try Self.resample($0, from: $1) }) { l, r in
            guard !l.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(l.count)),
                  let ch = b.floatChannelData else { return }
            b.frameLength = AVAudioFrameCount(l.count)
            l.withUnsafeBufferPointer { ch[0].update(from: $0.baseAddress!, count: l.count) }
            r.withUnsafeBufferPointer { ch[1].update(from: $0.baseAddress!, count: r.count) }
            try file.write(from: b)
        }
        // la voce naturale si e' fermata a meta' e ha finito quella di Apple: si dice perche'
        if let s = engine as? SupertonicEngine, s.isUsingFallback, let why = s.notice(options: SpeechOptions(voiceId: request.voiceId, language: request.language)) {
            AppStore.diary("Voce: " + why)
            result.riserva = why
        }
        file.close() // il file deve essere chiuso prima che il Muxer lo legga
        return result
    }

    /// Una battuta da sola in un file, per farla sentire.
    static func write(_ a: SpeechAudio, to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let y = try resample(a.samples, from: a.sampleRate)
        guard !y.isEmpty, let f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioClock.rate, channels: 1, interleaved: false),
              let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(y.count)) else { throw SpeechError.noAudio("scelta") }
        b.frameLength = AVAudioFrameCount(y.count)
        y.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: y.count) }
        let file = try AVAudioFile(forWriting: url, settings: f.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try file.write(from: b)
        file.close()
    }

    /// Mono da qualunque frequenza a 48 kHz, con fine flusso esplicita (niente sillabe tagliate).
    static func resample(_ x: [Float], from rate: Double) throws -> [Float] {
        if rate == AudioClock.rate || x.isEmpty { return x }
        guard let inF = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
              let outF = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioClock.rate, channels: 1, interleaved: false),
              let conv = AVAudioConverter(from: inF, to: outF),
              let src = AVAudioPCMBuffer(pcmFormat: inF, frameCapacity: AVAudioFrameCount(x.count)),
              let dst = AVAudioPCMBuffer(pcmFormat: outF, frameCapacity: AVAudioFrameCount(Double(x.count) * AudioClock.rate / rate) + 4_096)
        else { throw SpeechError.noAudio("(formato \(Int(rate)) Hz)") }
        src.frameLength = AVAudioFrameCount(x.count)
        x.withUnsafeBufferPointer { src.floatChannelData![0].update(from: $0.baseAddress!, count: x.count) }
        conv.sampleRateConverterQuality = AVAudioQuality.max.rawValue
        var given = false
        var err: NSError?
        let status = conv.convert(to: dst, error: &err) { _, st in
            if given { st.pointee = .endOfStream; return nil }
            given = true
            st.pointee = .haveData
            return src
        }
        if status == .error, let err { throw err }
        return Array(UnsafeBufferPointer(start: dst.floatChannelData![0], count: Int(dst.frameLength)))
    }
}
