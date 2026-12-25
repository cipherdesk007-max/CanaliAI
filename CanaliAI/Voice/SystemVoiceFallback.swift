import AVFoundation

/// Riserva quando la voce neurale non si puo' usare: la migliore voce di Apple installata.
final class SystemVoiceFallback: SpeechEngine {
    let name = "Voce di sistema"
    let splitsSentences = false
    private let synth = AVSpeechSynthesizer()

    /// La voce scelta se esiste, altrimenti la migliore della lingua (Premium, poi Avanzata), mai quelle "scherzose".
    static func bestVoice(_ options: SpeechOptions) -> AVSpeechSynthesisVoice? {
        if !options.voiceId.isEmpty, let v = AVSpeechSynthesisVoice(identifier: options.voiceId) { return v }
        let lang = String(options.language.prefix(2)).lowercased()
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix(lang) && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .max { ($0.quality.rawValue, $0.language == options.language ? 1 : 0) < ($1.quality.rawValue, $1.language == options.language ? 1 : 0) }
            ?? AVSpeechSynthesisVoice(language: options.language)
    }

    func notice(options: SpeechOptions) -> String? {
        guard let v = Self.bestVoice(options) else { return "Nessuna voce di sistema per questa lingua: scaricane una in Impostazioni > Accessibilità > Contenuto letto e pronunciato > Voci." }
        guard v.quality == .default else { return nil }
        return "È installata solo la voce di base. Scarica una voce Premium in Impostazioni > Accessibilità > Contenuto letto e pronunciato > Voci > Italiano."
    }

    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return SpeechAudio(samples: [], sampleRate: Double(VoicePerformance.sampleRate)) }
        let utt = AVSpeechUtterance(string: text.replacingOccurrences(of: "<breath>", with: ""))
        utt.voice = Self.bestVoice(options)
        utt.rate = AVSpeechUtteranceDefaultSpeechRate * Float(min(1.25, max(0.85, options.wordsPerMinute / 150)))
        utt.pitchMultiplier = Float(min(2, max(0.5, options.pitch)))
        utt.postUtteranceDelay = 0

        let box = Box()
        let timeout = UInt64(max(10, text.split(separator: " ").count * 2)) * 1_000_000_000
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            box.start(c)
            synth.write(utt) { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 { box.finish() } else { box.add(pcm) }
            }
            // alcune voci non mandano il pezzo vuoto finale: senza limite si resterebbe fermi
            Task { try? await Task.sleep(nanoseconds: timeout); box.finish() }
        }
        let x = VoicePerformance.trim(try Self.join(box.chunks))
        guard !x.isEmpty else { throw SpeechError.noAudio(utt.voice?.name ?? "di sistema") }
        let toks = ItalianTextNormalizer.tokens(text).filter { !$0.spoken.isEmpty && !$0.spoken.hasPrefix("<") }
        let times = VoicePerformance.wordTimes(x, weights: toks.map { $0.spoken.split(separator: " ").reduce(0) { $0 + VoicePerformance.weight($1) } },
                                               commas: toks.map { $0.spoken.last.map { ItalianTextNormalizer.end.contains($0) } ?? false }, breath: false)
        return SpeechAudio(samples: VoicePerformance.master(x), sampleRate: Double(VoicePerformance.sampleRate),
                           marks: zip(toks, times).map { SpeechWordMark(utf16Offset: $0.utf16Offset, seconds: $1) })
    }

    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [AVAudioPCMBuffer] = []
        private var cont: CheckedContinuation<Void, Never>?
        private var done = false
        var chunks: [AVAudioPCMBuffer] { lock.lock(); defer { lock.unlock() }; return list }
        func start(_ c: CheckedContinuation<Void, Never>) { lock.lock(); cont = c; lock.unlock() }
        func add(_ b: AVAudioPCMBuffer) { lock.lock(); if !done { list.append(b) }; lock.unlock() }
        func finish() { lock.lock(); done = true; let c = cont; cont = nil; lock.unlock(); c?.resume() }
    }

    /// Unisce i pezzi e li porta a 44,1 kHz mono con un solo convertitore.
    private static func join(_ chunks: [AVAudioPCMBuffer]) throws -> [Float] {
        guard let first = chunks.first,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(VoicePerformance.sampleRate), channels: 1, interleaved: false),
              let conv = AVAudioConverter(from: first.format, to: format) else { return [] }
        let total = chunks.reduce(0) { $0 + Int($1.frameLength) }
        let cap = AVAudioFrameCount(Double(total) * format.sampleRate / first.format.sampleRate) + 4_096
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return [] }
        var i = 0
        var err: NSError?
        let status = conv.convert(to: out, error: &err) { _, st in
            if i < chunks.count { st.pointee = .haveData; i += 1; return chunks[i - 1] }
            st.pointee = .endOfStream
            return nil
        }
        if status == .error, let err { throw err }
        guard let p = out.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: p, count: Int(out.frameLength)))
    }
}
