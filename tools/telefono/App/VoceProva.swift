// Compilato solo da telefono.yml, per il telefono simulato di GitHub. Nell'app vera questo file non c'e'.
#if PROVA_TELEFONO
#if !targetEnvironment(simulator)
#error("PROVA_TELEFONO vale solo nel simulatore: mai nell'app consegnata")
#endif
import AVFoundation

/// Prima prova la voce di Apple, la stessa dell'app. Se il simulatore non ce l'ha, usa un suono finto a sillabe:
/// cosi' musica, 3D e MP4 si provano lo stesso. Il registro dice sempre quale delle due ha parlato.
final class VoceProva: SpeechEngine {
    let name = "Voce di prova"
    private let apple = AVSpeechEngine()
    private static var finta = false

    func notice(options: SpeechOptions) -> String? { nil }
    func finish() { apple.finish() }

    func prepare(options: SpeechOptions) async throws {
        guard !Self.finta else { return }
        do {
            _ = try await entro(45) { [apple] in try await apple.prepare(options: options); return nil }
        } catch { passaAFinta(error) }
    }

    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        if !Self.finta {
            do {
                if let a = try await entro(25, { [apple] in try await apple.synthesize(text, options: options) }) {
                    AppStore.diary("PROVA voce: ha parlato la voce di Apple")
                    return a
                }
            } catch { passaAFinta(error) }
        }
        return Self.sillabe(text)
    }

    private func passaAFinta(_ e: Error) {
        Self.finta = true
        AppStore.diary("PROVA voce: finta, quella di Apple non parla nel simulatore (\(e.localizedDescription))")
    }

    private final class Esito: @unchecked Sendable {
        private let lucchetto = NSLock()
        private var valore: Result<SpeechAudio?, Error>?
        func metti(_ v: Result<SpeechAudio?, Error>) { lucchetto.withLock { valore = v } }
        func leggi() -> Result<SpeechAudio?, Error>? { lucchetto.withLock { valore } }
    }

    /// Non aspetta per sempre: nel simulatore il servizio vocale a volte non risponde.
    private func entro(_ secondi: Double, _ lavoro: @escaping () async throws -> SpeechAudio?) async throws -> SpeechAudio? {
        let esito = Esito()
        let t = Task { do { esito.metti(.success(try await lavoro())) } catch { esito.metti(.failure(error)) } }
        let fine = Date().addingTimeInterval(secondi)
        while Date() < fine {
            if let r = esito.leggi() { return try r.get() }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        t.cancel()
        throw SpeechError.noAudio("di Apple: nessuna risposta in \(Int(secondi)) secondi")
    }

    /// Una nota corta per ogni gruppo di vocali, una pausa tra le parole.
    static func sillabe(_ text: String) -> SpeechAudio {
        let sr = 22_050.0
        var out: [Float] = []
        for (i, parola) in text.split(separator: " ").enumerated() {
            let n = max(1, parola.lowercased().filter { "aeiouàèéìòù".contains($0) }.count)
            for k in 0..<n {
                let campioni = Int(0.14 * sr), f = 130.0 + Double((i * 7 + k * 11) % 5) * 12
                for s in 0..<campioni {
                    let t = Double(s) / sr, forma = sin(Double.pi * Double(s) / Double(campioni))
                    let onda = sin(2 * Double.pi * f * t) + 0.5 * sin(4 * Double.pi * f * t) + 0.3 * sin(12 * Double.pi * f * t)
                    out.append(Float(0.3 * forma * onda))
                }
            }
            out += [Float](repeating: 0, count: Int(0.05 * sr))
        }
        return SpeechAudio(samples: out, sampleRate: sr)
    }
}
#endif
