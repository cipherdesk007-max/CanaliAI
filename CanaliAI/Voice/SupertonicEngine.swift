import Foundation
import os
#if canImport(OnnxRuntimeBindings)
import OnnxRuntimeBindings
#endif

/// Voce neurale italiana sul telefono: Supertonic 3 (Supertone) con ONNX Runtime, sul processore.
/// Riceve la battuta intera e la "recita" (VoicePerformance): frasi, pause, respiri, piu' prese, finitura.
/// Se il modello manca, la memoria non basta o qualcosa si rompe, parla la migliore voce di Apple e `notice` dice perche'.
///
///     let voce = SupertonicEngine()
///     let opzioni = SpeechOptions(voiceId: "F2", wordsPerMinute: 160)
///     try await voce.prepare(options: opzioni)                    // dopo MLXEngine.shared.unload()
///     let audio = try await voce.synthesize("Costa 20€, e dura anni!", options: opzioni)
///     voce.finish()                                               // prima del rendering 3D
///     if let avviso = voce.notice(options: opzioni) { ... }
///
/// Un motore piu' espressivo si aggiunge scrivendo un altro SpeechEngine; VoicePerformance e il normalizzatore si riusano.
/// Inferenza ricavata dall'esempio Swift ufficiale github.com/supertone-inc/supertonic (MIT, Copyright (c) 2025 Supertone Inc.).
final class SupertonicEngine: SpeechEngine {
    struct Voice: Identifiable, Hashable {
        let id: String
        let label: String
    }

    static let voices: [Voice] = [
        Voice(id: "F2F5", label: "Donna, naturale (consigliata)"), Voice(id: "F2", label: "Donna 2"), Voice(id: "F1", label: "Donna 1"), Voice(id: "F3", label: "Donna 3"), Voice(id: "F4", label: "Donna 4"),
        Voice(id: "F5", label: "Donna 5"), Voice(id: "M1", label: "Uomo 1"), Voice(id: "M2", label: "Uomo 2"), Voice(id: "M3", label: "Uomo 3"),
        Voice(id: "M4", label: "Uomo 4"), Voice(id: "M5", label: "Uomo 5"),
    ]
    static let defaultVoice = "F2F5"
    /// Voci ottenute mescolando due timbri del modello.
    static let blends: [String: [(style: String, weight: Float)]] = ["F2F5": [("F2", 0.7), ("F5", 0.3)]]

    struct Settings {
        /// Passi del modello: 8 basta all'ascolto automatico, 16 costa il doppio.
        var steps = 12
        /// Prese per frase, tra cui si sceglie la migliore. Se il telefono e' lento scendono da sole fino a 2.
        var takes = 5
        var breaths = true
        /// Timbro e volume finali; false se se ne occupa il montaggio (le frasi vengono comunque pareggiate tra loro).
        var mastering = true
    }

    let name = "Supertonic 3"
    let splitsSentences = false
    private let settings: Settings
    private let fallback: SpeechEngine
    private let queue = DispatchQueue(label: "canaliai.voce", qos: .userInitiated)
    private let lock = NSLock()
    /// Perche' si usa la riserva; nil = voce neurale.
    private var problem: String?
    private var usingFallback = false

    /// `fallback`: chi parla se la voce neurale non si puo' usare (di serie la migliore voce di Apple).
    init(settings: Settings = Settings(), fallback: SpeechEngine = AVSpeechEngine()) {
        self.settings = settings
        self.fallback = fallback
    }

    /// true se l'ultima preparazione (o una battuta) e' finita sulla voce di sistema.
    var isUsingFallback: Bool { lock.lock(); defer { lock.unlock() }; return usingFallback }

    /// "F2", "supertonic:F2"; qualsiasi altra cosa (vuoto, identificatore di Apple) = voce predefinita.
    static func voice(for id: String) -> String {
        let v = id.replacingOccurrences(of: "supertonic:", with: "")
        return voices.contains { $0.id == v } ? v : defaultVoice
    }

    private static let languages: Set<String> = ["en", "ko", "ja", "ar", "bg", "cs", "da", "de", "el", "es", "et", "fi", "fr", "hi", "hr", "hu", "id", "it", "lt", "lv",
                                                 "nl", "pl", "pt", "ro", "ru", "sk", "sl", "sv", "tr", "uk", "vi"]

    func notice(options: SpeechOptions) -> String? {
        lock.lock()
        let active = usingFallback, why = problem
        lock.unlock()
        if active { return [why, fallback.notice(options: options)].compactMap { $0 }.joined(separator: " ") }
        return VoiceModelStore.isReady ? nil : Self.missingModel
    }

    private static let missingModel = "La voce naturale non è ancora scaricata (circa \(VoiceModelStore.totalMB) MB, una sola volta): intanto uso la voce di sistema."

    private func useFallback(_ why: String?) {
        lock.lock()
        usingFallback = why != nil
        problem = why
        lock.unlock()
    }

    func prepare(options: SpeechOptions) async throws {
        useFallback(nil)
        #if canImport(OnnxRuntimeBindings)
        do {
            guard VoiceModelStore.isReady else { throw EngineError(message: Self.missingModel) }
            try await perform { [self] in _ = try loaded(options) }
            return
        } catch let e where !(e is CancellationError) {
            finish()
            useFallback(Self.reason(e))
        }
        #else
        useFallback("Questa versione dell'app non contiene la voce naturale: uso la voce di sistema.")
        #endif
        try await fallback.prepare(options: options)
    }

    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        #if canImport(OnnxRuntimeBindings)
        if !isUsingFallback {
            guard VoiceModelStore.isReady else {
                useFallback(Self.missingModel)
                try await fallback.prepare(options: options)
                return try await fallback.synthesize(text, options: options)
            }
            do {
                return try await perform { [self] in try speak(text, options) }
            } catch let e where !(e is CancellationError) {
                // da qui in poi tutta la riserva: meglio un video con avviso che nessun video
                finish()
                useFallback(Self.reason(e))
                try await fallback.prepare(options: options)
            }
        }
        #endif
        return try await fallback.synthesize(text, options: options)
    }

    func finish() {
        #if canImport(OnnxRuntimeBindings)
        // aspetta l'eventuale frase in corso, poi chiude le sessioni: tornano libere centinaia di MB
        queue.sync { model = nil }
        #if canImport(Darwin)
        // chiede al sistema di riprendersi subito le pagine liberate
        _ = malloc_zone_pressure_relief(nil, 0)
        #endif
        #endif
        fallback.finish()
    }

    private struct EngineError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static func reason(_ e: Error) -> String {
        if let e = e as? EngineError { return e.message }
        return "La voce naturale si è fermata (\(e.localizedDescription)): uso la voce di sistema."
    }

    // MARK: - Lavoro pesante, sempre sulla coda

    #if !canImport(OnnxRuntimeBindings)
    static func provaInclusa() async -> Bool? { nil }
    #else
    private var model: SupertonicModel?
    private lazy var takesNow = settings.takes
    private static let nudge = [0, 0.03, -0.03, 0.015, -0.015]

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var on = false
        var isOn: Bool { lock.lock(); defer { lock.unlock() }; return on }
        func set() { lock.lock(); on = true; lock.unlock() }
    }

    /// Solo sulla coda: annullamento della frase in corso.
    private var stop: Flag?

    private func perform<T>(_ job: @escaping () throws -> T) async throws -> T {
        let flag = Flag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<T, Error>) in
                queue.async { [self] in
                    stop = flag
                    defer { stop = nil }
                    c.resume(with: Result { try autoreleasepool(invoking: job) })
                }
            }
        } onCancel: { flag.set() }
    }

    private var soloInclusa = false, senzaMemoria = false

    /// La voce dentro l'app si carica e parla? Si prova prima di togliere la copia scaricata, con l'AI fuori dalla memoria.
    /// nil = adesso non si puo' provare.
    static func provaInclusa() async -> Bool? {
        guard VoiceModelStore.usaInclusa else { return false }
        let e = SupertonicEngine(settings: .init(steps: 4, takes: 1))
        e.soloInclusa = true
        defer { e.finish() }
        do { return try await e.perform { try !e.speak("Pronta a parlare.", SpeechOptions()).samples.isEmpty } } catch {
            if e.senzaMemoria || error is CancellationError { return nil }
            AppStore.diary("Voce: quella dentro l'app non si apre: \(error.localizedDescription)")
            return false
        }
    }

    private func loaded(_ options: SpeechOptions) throws -> SupertonicModel {
        if model == nil {
            #if os(iOS)
            // il modello pesa 400 MB e lavorando ne usa altri; 0 = iOS non lo dice
            let free = Double(os_proc_available_memory()) / 1_048_576
            if free > 0, free < 800 {
                senzaMemoria = true
                throw EngineError(message: "Memoria insufficiente per la voce naturale (\(Int(free)) MB liberi, ne servono 800): uso la voce di sistema. Chiudi le altre app e riprova.")
            }
            #endif
            let d = VoiceModelStore.directory
            do { model = try SupertonicModel(directory: d) } catch {
                // quella dentro l'app non si apre: se c'e' anche la copia scaricata si usa quella
                guard !soloInclusa, d != VoiceModelStore.scaricata, VoiceModelStore.intera(VoiceModelStore.scaricata) else { throw error }
                model = try SupertonicModel(directory: VoiceModelStore.scaricata)
            }
        }
        guard let m = model else { throw EngineError(message: "La voce naturale non si è caricata: uso la voce di sistema.") }
        try m.select(voice: Self.voice(for: options.voiceId))
        return m
    }

    private func speak(_ text: String, _ options: SpeechOptions) throws -> SpeechAudio {
        let rate = VoicePerformance.sampleRate
        let m = try loaded(options)
        let code = String(options.language.prefix(2)).lowercased()
        let language = Self.languages.contains(code) ? code : "na"
        var toks = ItalianTextNormalizer.tokens(text)
        // le regole di lettura sono italiane: per le altre lingue il testo resta com'e'
        if language != "it" { for i in toks.indices { toks[i].spoken = toks[i].raw } }
        let seed = VoicePerformance.seed(text)
        let clauses = VoicePerformance.clauses(toks, seed: seed)
        guard clauses.contains(where: { $0.syllables > 0 }) || clauses.contains(where: { $0.text.contains(where: \.isLetter) }) else {
            return SpeechAudio(samples: [], sampleRate: Double(rate))
        }
        // velocita' voluta rispetto a quella naturale di questa voce
        let base = min(1.25, max(0.9, options.wordsPerMinute / m.naturalWordsPerMinute))
        var out: [Float] = []
        var marks: [SpeechWordMark] = []
        for (k, c) in clauses.enumerated() {
            let breath = c.breath && settings.breaths
            var takes: [[Float]] = []
            let began = Date()
            for t in 0..<max(1, takesNow) {
                if stop?.isOn == true { throw CancellationError() }
                // ogni presa ha un passo appena diverso: piu' scelta, stessa battuta
                let speed = base * c.pace * (1 + Self.nudge[t % Self.nudge.count])
                let input = try m.encode((breath ? "<breath> " : "") + c.text, language: language, speed: Float(speed))
                takes.append(try autoreleasepool { try m.take(input, steps: max(4, settings.steps), seed: UInt64(seed) &+ 97 &* UInt64(k) &+ UInt64(t)) })
            }
            guard let best = VoicePerformance.bestTake(takes, clause: c) else { throw SpeechError.noAudio("\(name) \(m.voice)") }
            let y = VoicePerformance.matched(VoicePerformance.trim(takes[best], breath: breath))
            // piu' di 2 s di lavoro per ogni secondo di voce: meno prese, altrimenti un video lungo non finisce mai
            if takesNow > 2, Date().timeIntervalSince(began) > 2 * Double(y.count) / Double(rate) { takesNow -= 1 }
            let start = Double(out.count) / Double(rate)
            let commas = c.words.map { w in toks[w.token].spoken.last.map { ItalianTextNormalizer.end.contains($0) } ?? false }
            for (w, t) in zip(c.words, VoicePerformance.wordTimes(y, weights: c.words.map(\.weight), commas: commas, breath: breath)) {
                marks.append(SpeechWordMark(utf16Offset: toks[w.token].utf16Offset, seconds: start + t))
            }
            out += y
            out += [Float](repeating: 0, count: Int(c.pause * Double(rate)))
        }
        return SpeechAudio(samples: settings.mastering ? VoicePerformance.master(out) : out, sampleRate: Double(rate), marks: marks)
    }
    #endif
}

#if canImport(OnnxRuntimeBindings)
/// Le quattro reti di Supertonic 3: durata, testo, diffusione, vocoder. Non e' sicuro da piu' thread insieme.
private final class SupertonicModel {
    private let env: ORTEnv
    private let duration, encoder, estimator, vocoder: ORTSession
    private let index: [Int64]
    private let directory: URL
    private(set) var voice = ""
    private var styleText: ORTValue?
    private var styleDuration: ORTValue?
    private(set) var naturalWordsPerMinute = 139.0

    private static let channels = 144
    private static let samplesPerFrame = 3_072

    init(directory: URL) throws {
        self.directory = directory
        let e = try ORTEnv(loggingLevel: .warning)
        env = e
        let o = try ORTSessionOptions()
        try o.setIntraOpNumThreads(Int32(min(4, max(2, ProcessInfo.processInfo.activeProcessorCount - 2))))
        func open(_ n: String) throws -> ORTSession {
            try ORTSession(env: e, modelPath: directory.appendingPathComponent("onnx/\(n).onnx").path, sessionOptions: o)
        }
        duration = try open("duration_predictor")
        encoder = try open("text_encoder")
        estimator = try open("vector_estimator")
        vocoder = try open("vocoder")
        index = try JSONDecoder().decode([Int64].self, from: Data(contentsOf: directory.appendingPathComponent("onnx/unicode_indexer.json")))
    }

    private struct StyleFile: Decodable {
        struct Part: Decodable { let data: [[[Float]]]; let dims: [Int] }
        let style_ttl: Part
        let style_dp: Part
    }

    /// Carica la voce e misura il suo passo naturale con la sola rete delle durate (pochi millisecondi).
    func select(voice v: String) throws {
        guard v != voice else { return }
        var text: [Float] = [], length: [Float] = [], textDims: [Int] = [], lengthDims: [Int] = []
        for part in SupertonicEngine.blends[v] ?? [(style: v, weight: 1)] {
            let f = try JSONDecoder().decode(StyleFile.self, from: Data(contentsOf: directory.appendingPathComponent("voice_styles/\(part.style).json")))
            let a = f.style_ttl.data.flatMap { $0.flatMap { $0 } }, b = f.style_dp.data.flatMap { $0.flatMap { $0 } }
            if text.isEmpty {
                text = [Float](repeating: 0, count: a.count); length = [Float](repeating: 0, count: b.count)
                textDims = f.style_ttl.dims; lengthDims = f.style_dp.dims
            }
            guard a.count == text.count, b.count == length.count else { throw Self.failure }
            for i in a.indices { text[i] += part.weight * a[i] }
            for i in b.indices { length[i] += part.weight * b[i] }
        }
        styleText = try Self.tensor(text, textDims)
        styleDuration = try Self.tensor(length, lengthDims)
        let sample = "Con un trucco semplice puoi risparmiare tempo ogni giorno, e quasi nessuno lo conosce davvero."
        // circa 0,8 s sono silenzio ai lati
        let s = Double(try seconds(try tokens(sample, language: "it"))) - 0.8
        naturalWordsPerMinute = s > 1 ? Double(sample.split(separator: " ").count) / s * 60 : 139
        voice = v
    }

    private struct Tokens { let ids: ORTValue; let mask: ORTValue }

    struct Input {
        fileprivate let mask: ORTValue
        fileprivate let embedding: ORTValue
        fileprivate let samples: Int
    }

    private func tokens(_ text: String, language: String) throws -> Tokens {
        var t = text.decomposedStringWithCompatibilityMapping
        for (a, b) in [("–", "-"), ("—", "-"), ("_", " "), ("/", " ")] { t = t.replacingOccurrences(of: a, with: b) }
        t = t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if let l = t.unicodeScalars.last, !".!?;:,'\")".unicodeScalars.contains(l) { t += "." }
        // i caratteri che il modello non conosce si saltano
        let ids = "<\(language)>\(t)</\(language)>".unicodeScalars.compactMap { u -> Int64? in
            let i = Int(u.value)
            return i < index.count && index[i] >= 0 ? index[i] : nil
        }
        return Tokens(ids: try Self.tensor(ids, [1, ids.count]), mask: try Self.tensor([Float](repeating: 1, count: ids.count), [1, 1, ids.count]))
    }

    private func seconds(_ t: Tokens) throws -> Float {
        guard let style = styleDuration else { throw Self.failure }
        let r = try duration.run(withInputs: ["text_ids": t.ids, "style_dp": style, "text_mask": t.mask], outputNames: ["duration"], runOptions: nil)
        guard let d = try Self.floats(r["duration"]).first, d.isFinite, d > 0 else { throw Self.failure }
        return d
    }

    func encode(_ text: String, language: String, speed: Float) throws -> Input {
        guard let style = styleText else { throw Self.failure }
        let t = try tokens(text, language: language)
        let s = min(60, try seconds(t) / speed)
        let r = try encoder.run(withInputs: ["text_ids": t.ids, "style_ttl": style, "text_mask": t.mask], outputNames: ["text_emb"], runOptions: nil)
        guard let e = r["text_emb"] else { throw Self.failure }
        return Input(mask: t.mask, embedding: e, samples: max(1, Int(s * Float(VoicePerformance.sampleRate))))
    }

    /// Una presa: stesso testo, rumore iniziale diverso, quindi intonazione un po' diversa.
    func take(_ x: Input, steps: Int, seed: UInt64) throws -> [Float] {
        guard let style = styleText else { throw Self.failure }
        let frames = (x.samples + Self.samplesPerFrame - 1) / Self.samplesPerFrame
        var latent = try Self.tensor(Self.noise(Self.channels * frames, seed: seed), [1, Self.channels, frames])
        let mask = try Self.tensor([Float](repeating: 1, count: frames), [1, 1, frames])
        let total = try Self.tensor([Float(steps)], [1])
        for k in 0..<steps {
            let r = try estimator.run(withInputs: ["noisy_latent": latent, "text_emb": x.embedding, "style_ttl": style, "latent_mask": mask,
                                                   "text_mask": x.mask, "current_step": try Self.tensor([Float(k)], [1]), "total_step": total],
                                      outputNames: ["denoised_latent"], runOptions: nil)
            guard let n = r["denoised_latent"] else { throw Self.failure }
            latent = n
        }
        let r = try vocoder.run(withInputs: ["latent": latent], outputNames: ["wav_tts"], runOptions: nil)
        let wav = Array(try Self.floats(r["wav_tts"]).prefix(x.samples))
        guard wav.allSatisfy(\.isFinite) else { throw Self.failure }
        return wav
    }

    private static let failure = NSError(domain: "Supertonic", code: 1, userInfo: [NSLocalizedDescriptionKey: "il modello non ha dato un risultato valido"])

    private static func tensor(_ v: [Float], _ shape: [Int]) throws -> ORTValue { try raw(v, .float, shape) }
    private static func tensor(_ v: [Int64], _ shape: [Int]) throws -> ORTValue { try raw(v, .int64, shape) }

    private static func raw<T>(_ v: [T], _ type: ORTTensorElementDataType, _ shape: [Int]) throws -> ORTValue {
        let d = v.withUnsafeBytes { p in p.baseAddress.map { NSMutableData(bytes: $0, length: p.count) } ?? NSMutableData() }
        return try ORTValue(tensorData: d, elementType: type, shape: shape.map { NSNumber(value: $0) })
    }

    /// Copia i numeri finche' il valore e' vivo: la memoria restituita appartiene a ONNX Runtime.
    private static func floats(_ v: ORTValue?) throws -> [Float] {
        guard let v else { throw failure }
        return try withExtendedLifetime(v) {
            let d = try v.tensorData()
            var out = [Float](repeating: 0, count: d.length / MemoryLayout<Float>.size)
            out.withUnsafeMutableBytes { p in if let b = p.baseAddress { d.getBytes(b, length: p.count) } }
            return out
        }
    }

    /// Rumore gaussiano ripetibile (SplitMix64 e Box-Muller).
    private static func noise(_ n: Int, seed: UInt64) -> [Float] {
        var s = seed
        func next() -> Double {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
        return (0..<n).map { _ in Float((-2 * log(max(next(), 1e-12))).squareRoot() * cos(2 * .pi * next())) }
    }
}
#endif
