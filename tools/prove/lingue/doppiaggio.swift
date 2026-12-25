import Foundation

/// Voce finta: un tono lungo quanto servirebbe davvero a quella velocita'.
final class VoceFinta: SpeechEngine {
    let name = "finta"
    var veloce = 0.0
    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio {
        veloce = max(veloce, options.wordsPerMinute)
        let n = Int(Double(text.split(separator: " ").count) / options.wordsPerMinute * 60 * 48_000)
        let x = (0..<n).map { (i: Int) -> Float in let t = Double(i), g = 0.3 - 0.15 * cos(t / 3_000); return Float(sin(t * 0.03) * g) }
        return SpeechAudio(samples: x, sampleRate: 48_000)
    }
}

func proveDoppiaggio() async throws {
    let durate = [3.0, 4.0, 3.5], tmp = FileManager.default.temporaryDirectory.appendingPathComponent("dopp-\(getpid()).tmp")
    var q = NarrationRequest(lines: ["The octopus has three hearts.", "Its blood is blue because it contains copper in it, my friend.", "Subscribe now."], styles: ["reveal", "city", "orbs"], hasTitle: [true, false, true], chapters: [nil, nil, nil])
    q.language = "en"; q.look = "neon"; q.mood = "energetic"; q.seed = 42
    func fai(_ q: NarrationRequest, _ firma: String?) async throws -> ([Float], Double) {
        var l: [Float] = []; let v = VoceFinta()
        _ = try await Doppiaggio.costruisci(q, durate: durate, firma: firma, engine: v, temp: tmp, resample: { x, _ in x }) { a, _ in l += a }
        return (l, v.veloce)
    }
    q.music = false
    let (l, base) = try await fai(q, nil)
    check(l.count == Int(10.5 * 48_000), "lungo come il video: \(Double(l.count) / 48_000)")
    let rms = { (a: Double, b: Double) in l[Int(a * 48_000)..<Int(b * 48_000)].reduce(Float(0)) { $0 + $1 * $1 } }
    check(rms(3.2, 3.6) > 0.1 && rms(7.2, 7.5) > 0.1, "ogni frase parte con la sua scena"); check(rms(2.6, 2.95) < 0.05, "silenzio prima della scena 2")
    q.lines[1] = "Its blood is blue because it contains copper in it, my dear friend, and that works better."
    let (_, svelto) = try await fai(q, nil); check(svelto > base * 1.05, "accelera se serve: \(base) -> \(svelto)")
    q.lines[1] = String(repeating: "word ", count: 40)
    do { _ = try await fai(q, nil); check(false, "frase impossibile accettata") } catch { check("\(error.localizedDescription)".contains("frase"), "\(error)") }
    q.lines[1] = "Its blood is blue."; q.music = true
    let vero = MusicPlan.make(look: "neon", mood: .energetic, seed: 42), altro = MusicPlan.make(look: "neon", mood: .energetic, seed: 42, avoid: vero.signature)
    check(Doppiaggio.musica(q, firma: vero.signature)?.signature == vero.signature && Doppiaggio.musica(q, firma: altro.signature)?.signature == altro.signature, "stessa musica del video")
    let (m, _) = try await fai(q, vero.signature); check(m.count == Int(10.5 * 48_000) && m.allSatisfy { abs($0) <= 1 }, "con la musica")
}
