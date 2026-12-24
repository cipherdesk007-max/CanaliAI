import AVFoundation

/// Voci sintetiche offline con AVSpeechSynthesizer (voci "Premium"/"Migliorata" scaricabili da
/// Impostazioni > Accessibilita' > Contenuto letto > Voci, oppure la tua Voce personale).
/// Ogni frase viene sintetizzata a parte: la sua durata decide la durata dello shot.
final class VoiceEngine {
    static let sampleRate: Double = 44_100
    static let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!

    private let synth = AVSpeechSynthesizer()

    static func voices(language: String) -> [AVSpeechSynthesisVoice] {
        let prefix = String(language.prefix(2))
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) }
            .sorted { $0.quality.rawValue > $1.quality.rawValue }
    }

    static func requestPersonalVoice() async {
        if #available(iOS 17.0, *) { _ = await AVSpeechSynthesizer.requestPersonalVoiceAuthorization() }
    }

    /// Sintetizza una frase in un buffer PCM a 44.1 kHz mono.
    func synthesize(_ text: String, voiceId: String, language: String) async throws -> AVAudioPCMBuffer {
        let utt = AVSpeechUtterance(string: text)
        // senza scelta: la voce italiana di qualita' piu' alta installata (Premium/Avanzata), non quella compatta
        utt.voice = AVSpeechSynthesisVoice(identifier: voiceId) ?? Self.voices(language: language).first
            ?? AVSpeechSynthesisVoice(language: language)
        utt.rate = AVSpeechUtteranceDefaultSpeechRate * 1.08
        utt.postUtteranceDelay = 0

        // frase senza nulla da leggere (solo emoji o punteggiatura): mezzo secondo di silenzio
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return Self.silence(seconds: 0.5) }
        final class Box: @unchecked Sendable {
            let lock = NSLock(); var chunks: [AVAudioPCMBuffer] = []; var finished = false
            func finish(_ cont: CheckedContinuation<Void, Never>) {
                lock.lock(); defer { lock.unlock() }
                if !finished { finished = true; cont.resume() }
            }
        }
        let box = Box()
        // tempo massimo: alcune voci non mandano il buffer vuoto finale, senza limite si resterebbe fermi
        let words = text.split(separator: " ").count
        let timeout = UInt64(max(10, words * 2)) * 1_000_000_000
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            synth.write(utt) { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 { box.finish(cont) }
                else { box.lock.lock(); if !box.finished { box.chunks.append(pcm) }; box.lock.unlock() }
            }
            Task { try? await Task.sleep(nanoseconds: timeout); box.finish(cont) }
        }
        box.lock.lock(); let chunks = box.chunks; box.lock.unlock()
        if chunks.isEmpty { return Self.silence(seconds: 0.5) }
        return try Self.convertAndJoin(chunks)
    }

    static func silence(seconds: Double) -> AVAudioPCMBuffer {
        let n = AVAudioFrameCount(seconds * sampleRate)
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n)!
        b.frameLength = n
        if let p = b.floatChannelData?[0] { p.update(repeating: 0, count: Int(n)) }
        return b
    }

    /// Un solo convertitore per tutti i pezzi della frase (stesso formato), con fine flusso esplicita:
    /// niente sillabe tagliate quando la voce non e' a 44.1 kHz.
    private static func convertAndJoin(_ chunks: [AVAudioPCMBuffer]) throws -> AVAudioPCMBuffer {
        var samples: [Float] = []
        guard let first = chunks.first, let conv = AVAudioConverter(from: first.format, to: format) else { return silence(seconds: 0.5) }
        let totalIn = chunks.reduce(0) { $0 + Int($1.frameLength) }
        let cap = AVAudioFrameCount(Double(totalIn) * sampleRate / first.format.sampleRate) + 4096
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return silence(seconds: 0.5) }
        var idx = 0
        var err: NSError?
        let status = conv.convert(to: out, error: &err) { _, st in
            if idx < chunks.count { st.pointee = .haveData; idx += 1; return chunks[idx - 1] }
            st.pointee = .endOfStream; return nil
        }
        if status == .error, let err { throw err }
        if let p = out.floatChannelData?[0] { samples.append(contentsOf: UnsafeBufferPointer(start: p, count: Int(out.frameLength))) }
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(1, samples.count)))!
        buf.frameLength = AVAudioFrameCount(samples.count)
        if !samples.isEmpty {
            samples.withUnsafeBufferPointer { src in buf.floatChannelData![0].update(from: src.baseAddress!, count: samples.count) }
        }
        return buf
    }

    struct Narration {
        let url: URL
        let shotDurations: [Double]
        /// Secondi di voce effettiva in ogni scena (per i sottotitoli parola per parola).
        let speechDurations: [Double]
        /// Inviluppo di volume a 60 campioni/s, iniettato nella scena come window.__audio (le scene pulsano con la voce).
        let rms: [Float]
    }

    /// Crea la traccia vocale completa: ogni frase all'inizio del suo shot, poi silenzio fino alla fine dello shot.
    func buildNarration(lines: [String], voiceId: String, language: String, music: Float = 0.12, seed: Int = 7,
                        to url: URL) async throws -> Narration {
        var all: [Float] = []
        var durations: [Double] = []
        var speech: [Double] = []
        let lead = Int(RuleBook.speechLead * Self.sampleRate) // piccola pausa prima di ogni frase
        for line in lines {
            let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
            var shotSamples = [Float](repeating: 0, count: lead)
            if !text.isEmpty {
                let b = try await synthesize(text, voiceId: voiceId, language: language)
                shotSamples.append(contentsOf: UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength)))
            }
            speech.append(Double(shotSamples.count - lead) / Self.sampleRate)
            let seconds = max(RuleBook.minShot, Double(shotSamples.count) / Self.sampleRate + 0.35)
            // arrotonda a un multiplo di 1/30 s, cosi' audio e fotogrammi restano allineati
            let rounded = (seconds * 30).rounded(.up) / 30
            shotSamples.append(contentsOf: [Float](repeating: 0, count: max(0, Int(rounded * Self.sampleRate) - shotSamples.count)))
            all.append(contentsOf: shotSamples)
            durations.append(rounded)
        }
        // l'inviluppo per le scene si calcola sulla sola voce, prima di aggiungere la musica
        let voiceOnly = all
        if music > 0 { Self.addMusicBed(&all, voice: voiceOnly, level: music, seed: seed) }

        try? FileManager.default.removeItem(at: url)
        let file = try AVAudioFile(forWriting: url, settings: Self.format.settings)
        let buf = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(all.count))!
        buf.frameLength = AVAudioFrameCount(all.count)
        all.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: all.count) }
        try file.write(from: buf)
        file.close() // il file deve essere chiuso prima che il Muxer lo legga

        let hop = Int(Self.sampleRate / 60)
        var rms: [Float] = []
        var i = 0
        while i < voiceOnly.count {
            let end = min(voiceOnly.count, i + hop)
            var s: Float = 0
            for k in i..<end { s += voiceOnly[k] * voiceOnly[k] }
            rms.append(sqrt(s / Float(max(1, end - i))))
            i = end
        }
        let peak = max(rms.max() ?? 1, 0.0001)
        return Narration(url: url, shotDurations: durations, speechDurations: speech, rms: rms.map { min(1, $0 / peak) })
    }

    /// Musica di sottofondo generata (nessun copyright): accordi lenti di pad con un battito leggero,
    /// che si abbassano quando parla la voce ("ducking"), con dissolvenza iniziale e finale.
    static func addMusicBed(_ out: inout [Float], voice: [Float], level: Float, seed: Int) {
        let sr = Float(sampleRate)
        // quattro progressioni (semitoni dal La 220 Hz); il seed del video sceglie quale
        let progressions: [[[Float]]] = [
            [[0, 3, 7], [-4, 0, 3], [-7, -3, 0], [-2, 2, 5]],
            [[0, 4, 7], [-3, 0, 4], [-5, -1, 2], [-7, -3, 0]],
            [[0, 3, 7], [5, 8, 12], [3, 7, 10], [-2, 2, 5]],
            [[0, 4, 9], [2, 5, 9], [-3, 0, 4], [-5, -1, 2]],
        ]
        let prog = progressions[abs(seed) % progressions.count]
        let bar = Int(sr * 2.4) // un accordo ogni 2,4 s (100 bpm, 4/4)
        let beat = bar / 4
        var env: Float = 0
        let n = out.count
        for i in 0..<n {
            let chord = prog[(i / bar) % prog.count]
            let t = Float(i) / sr
            var pad: Float = 0
            for (k, semi) in chord.enumerated() {
                let f = 220 * powf(2, semi / 12)
                pad += sinf(2 * .pi * f * t) * 0.5 + sinf(2 * .pi * f * 0.5 * t + Float(k)) * 0.35
            }
            pad /= Float(chord.count)
            // battito morbido sul tempo: un "tum" grave che decade
            let bt = Float(i % beat) / sr
            let kick = sinf(2 * .pi * 55 * bt) * expf(-bt * 9) * 0.6
            // ducking: segue il volume della voce con attacco veloce e rilascio lento
            let v = abs(i < voice.count ? voice[i] : 0)
            env = v > env ? env + (v - env) * 0.01 : env * 0.99985
            let duck = 1 - min(0.7, env * 6)
            let fade = min(1, t / 1.5) * min(1, Float(n - i) / (sr * 1.5))
            out[i] += (pad * 0.7 + kick) * level * duck * fade
        }
        // limitatore semplice per evitare distorsioni
        let peak = out.reduce(0) { max($0, abs($1)) }
        if peak > 0.98 { let k = 0.98 / peak; for i in 0..<n { out[i] *= k } }
    }
}
