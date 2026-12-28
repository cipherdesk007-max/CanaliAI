import Foundation
#if os(iOS)      // non canImport: le prove sul Mac compilano questo file senza la voce e il 3D di `fai`
import AVFoundation
#endif

/// Audio completo in un'altra lingua (voce, musica, effetti) lungo ESATTAMENTE come il video: ogni frase parte con la sua scena.
/// L'API di YouTube non ha un modo per caricare tracce audio: il file si aggiunge a mano da YouTube Studio (vedi il LEGGIMI nella cartella).
enum Doppiaggio {
    enum Errore: LocalizedError {
        case lunga(Int), voce
        var errorDescription: String? {
            switch self {
            case .lunga(let n): return "la frase \(n) in questa lingua e' troppo lunga per la sua scena"
            case .voce: return "serve la voce naturale: scaricala nelle impostazioni del canale"
            }
        }
    }
    /// Una frase puo' finire un po' dentro alla scena dopo, ma mai partire in ritardo piu' di cosi'.
    static let ritardo = 1.0

    /// La stessa musica del video (dalla sua firma), cosi' i tagli restano sul battito.
    static func musica(_ q: NarrationRequest, firma: String?) -> MusicPlan? {
        guard q.music, let firma else { return nil }
        let mood = AudioPipeline.mood(q.mood, seed: q.seed)
        for k in 0..<6 { let p = MusicPlan.make(look: q.look, mood: mood, seed: k == 0 ? q.seed : q.seed &+ k &* 7_919); if p.signature == firma { return p } }
        return MusicPlan.make(look: q.look, mood: mood, seed: q.seed)
    }

    /// `q.lines` = frasi tradotte, `durate` = secondi di ogni scena del video gia' fatto.
    static func costruisci(_ q: NarrationRequest, durate: [Double], firma: String?, engine: SpeechEngine, temp: URL,
                           resample: ([Float], Double) throws -> [Float], sink: ([Float], [Float]) throws -> Void) async throws -> MasterReport {
        let mood = AudioPipeline.mood(q.mood, seed: q.seed), rate = AudioClock.rate
        var inizi: [Double] = [], t = 0.0
        for d in durate { inizi.append(t); t += d }
        let totale = Int((t * rate).rounded())
        var voce = [Float](repeating: 0, count: totale), libero = 0
        try await engine.prepare(options: AudioPipeline.options(q, mood: mood, line: 0))
        defer { engine.finish() }
        for (i, riga) in q.lines.enumerated() where i < inizi.count {
            try Task.checkCancellation()
            let testo = riga.trimmingCharacters(in: .whitespacesAndNewlines)
            guard testo.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            let voluto = Int((inizi[i] + RuleBook.speechLead) * rate), da = max(voluto, libero)
            // la frase dopo comincia insieme alla sua scena; dopo l'ultima si lascia un respiro
            let fine = i + 1 < inizi.count ? Int((inizi[i + 1] + RuleBook.speechLead - 0.06) * rate) : totale - Int(0.1 * rate)
            var o = AudioPipeline.options(q, mood: mood, line: i), y: [Float] = []
            let base = o.wordsPerMinute
            for prova in 0..<3 {
                y = try await AudioPipeline.speakLine(testo, engine: engine, options: o, mood: mood, hook: i == 0, resample: resample).samples
                let spazio = Double(max(1, fine - da)), k = Double(y.count) / spazio
                // troppo lunga: si parla un po' piu' in fretta, mai oltre il 30% (diventerebbe incomprensibile)
                if k <= 1 || prova == 2 || o.wordsPerMinute >= base * 1.3 - 0.5 { break }
                o.wordsPerMinute = min(base * 1.3, o.wordsPerMinute * k * 1.04)
            }
            guard Double(da - voluto) / rate <= ritardo, da + y.count <= totale else { throw Errore.lunga(i + 1) }
            for k in y.indices { voce[da + k] += y[k] }
            libero = da + y.count + Int(0.06 * rate)
        }
        var plan = musica(q, firma: firma)
        let capitoli = q.chapters.count == inizi.count ? q.chapters : [Int?](repeating: nil, count: inizi.count), lungo = capitoli.contains { $0 != nil }
        plan?.arrange(shotStarts: inizi, chapters: capitoli, total: t)
        let scene = inizi.indices.map { i in
            SFXRules.Scene(start: inizi[i], duration: durate[i], style: i < q.styles.count ? q.styles[i] : "", hasTitle: i < q.hasTitle.count && q.hasTitle[i],
                           opensChapter: i > 0 && capitoli[i] != capitoli[i - 1])
        }
        let kit = plan?.kit ?? MusicKit.pick(look: q.look, mood: mood, seed: q.seed)
        let master = AudioMaster(voice: voce, plan: plan, cues: q.music ? q.effetti ?? SFXRules.cues(scene, kit: kit, mood: mood) : [],
                                 bank: SFXBank(root: plan?.root ?? 0, minor: plan.map { $0.scale[2] == 3 } ?? true, seed: q.seed), fadeOut: lungo ? 1.5 : 0.6, temp: temp)
        return try master.render(sink: sink)
    }

    #if os(iOS)
    /// Scrive il file .m4a finito. Da chiamare con il modello AI fuori dalla memoria.
    static func fai(_ q: NarrationRequest, durate: [Double], firma: String?, to url: URL) async throws {
        guard VoiceModelStore.isReady else { throw Errore.voce }
        let caf = FileManager.default.temporaryDirectory.appendingPathComponent("doppiaggio-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: caf) }
        let file = try AVAudioFile(forWriting: caf, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: AudioClock.rate, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 24, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        let engine = VoiceEngine.engine(for: q.voiceId)
        _ = try await costruisci(q, durate: durate, firma: firma, engine: engine, temp: caf.appendingPathExtension("tmp"),
                                 resample: { try VoiceEngine.resample($0, from: $1) }) { l, r in
            guard !l.isEmpty, let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(l.count)), let ch = b.floatChannelData else { return }
            b.frameLength = AVAudioFrameCount(l.count)
            l.withUnsafeBufferPointer { ch[0].update(from: $0.baseAddress!, count: l.count) }
            r.withUnsafeBufferPointer { ch[1].update(from: $0.baseAddress!, count: r.count) }
            try file.write(from: b)
        }
        file.close()
        // a meta' ha finito una voce di Apple nella lingua sbagliata: meglio nessun file
        if let s = engine as? SupertonicEngine, s.isUsingFallback { throw Errore.voce }
        try? FileManager.default.removeItem(at: url)
        guard let export = AVAssetExportSession(asset: AVURLAsset(url: caf), presetName: AVAssetExportPresetAppleM4A) else { throw SceneRenderer.RenderError.writer("export audio") }
        try await export.export(to: url, as: .m4a)
    }
    #endif
}
