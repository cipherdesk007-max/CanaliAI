import Foundation
import UIKit
import WebKit

/// Controllo dei fotogrammi: solo misure (luce, contrasto dei testi, zone coperte da YouTube), nessuna AI.
/// Le misure e le correzioni le fa la pagina (Resources/Scene/lib/frameqa.js, window.__qa); qui si chiamano e si raccontano.
/// Non blocca mai un video: se il controllo non risponde, il rendering va avanti senza.
struct SceneQA: Decodable {
    struct ShotReport: Decodable {
        var shot: Int
        var failing: [String]
    }
    struct Fix: Decodable {
        var exposure: Double?
        var bloom: Double?
        var captionPlate: Bool?
        var titlePlate: Bool?
        var bigScale: Double?
        var titleScale: Double?
        var enterFast: Bool?
    }
    var ok: Bool
    var perShot: [ShotReport]
    /// Chiave = indice della scena.
    var fixes: [String: Fix]
    /// Solo dopo il rendering: "scena:difetto" che la passata veloce non aveva visto.
    var fresh: [String]?
    var freshList: [String] { fresh ?? [] }

    /// Oltre questa durata rifare il video costa troppo tempo e batteria: i difetti si scrivono solo nel registro.
    static let maxRedoSeconds = 75.0
    /// Un fotogramma misurato ogni tanto: 6 al secondo negli Shorts, al massimo circa 400 nei video lunghi.
    static func frameStep(total: Int) -> Int { max(5, total / 400) }

    /// Passata veloce prima del rendering: corregge da sola la pagina. nil = controllo non disponibile.
    @MainActor
    static func preflight(_ wv: WKWebView, duration: Double) async -> SceneQA? {
        let hz = max(0.3, min(3, 150 / max(1, duration)))
        return await call(wv, "return JSON.stringify(await window.__qa.preflight({ hz: hz }));", ["hz": hz])
    }

    /// Giudizio sui fotogrammi appena resi. Con `repair` la pagina e' gia' corretta per rifare il video.
    @MainActor
    static func verdict(_ wv: WKWebView, repair: Bool) async -> SceneQA? {
        await call(wv, "return JSON.stringify(window.__qa.verdict({ repair: repair }));", ["repair": repair], unaVolta: true)
    }

    /// `unaVolta`: legge i conti gia' fatti e li svuota. Rifarla dopo un'uscita direbbe "tutto a posto" e i difetti si perderebbero; e non disegna, quindi vale lo stesso.
    @MainActor
    private static func call(_ wv: WKWebView, _ js: String, _ arguments: [String: Any], unaVolta: Bool = false) async -> SceneQA? {
        do {
            func chiedi() async throws -> Any? { try await wv.callAsyncJavaScript(js, arguments: arguments, in: nil, contentWorld: .page) }
            let r: Any?
            if unaVolta { r = try await LavoroGPU.conLimite(900) { try await chiedi() } }
            else { r = try await LavoroGPU.fotogramma(limite: 900, viva: { await SceneRenderer.viva(wv) }) { try await chiedi() } }
            guard let s = r as? String else { return nil }
            return try JSONDecoder().decode(SceneQA.self, from: Data(s.utf8))
        } catch {
            AppStore.diary("Controllo immagini non riuscito: \(error.localizedDescription)")
            return nil
        }
    }

    /// Righe per il registro, in parole semplici.
    func notes(after rendering: Bool) -> [String] {
        var out: [String] = []
        for i in fixes.keys.compactMap({ Int($0) }).sorted() {
            guard let f = fixes[String(i)] else { continue }
            var what: [String] = []
            if let e = f.exposure { what.append(e < 1 ? "meno luce" : "piu' luce") }
            if f.captionPlate == true { what.append("sfondo dietro ai testi") }
            if f.bigScale != nil || f.titleScale != nil { what.append("testo piu' piccolo") }
            if f.enterFast == true { what.append("soggetto subito in scena") }
            if !what.isEmpty { out.append("scena \(i + 1) corretta: \(what.joined(separator: ", "))") }
        }
        for s in perShot {
            let bad = rendering ? s.failing.filter { freshList.contains("\(s.shot):\($0)") } : s.failing
            if !bad.isEmpty { out.append("scena \(s.shot + 1), \(rendering ? "trovato" : "resta"): \(bad.map(Self.name).joined(separator: ", "))") }
        }
        return out
    }

    /// Difetti visti al primo giro e ancora li' dopo averlo rifatto (la pagina li conosce gia' e non li ridice come nuovi).
    func rimasti(_ prima: Set<String>) -> [String] {
        perShot.compactMap { s in
            let bad = s.failing.filter { prima.contains("\(s.shot):\($0)") }
            return bad.isEmpty ? nil : "scena \(s.shot + 1), resta: \(bad.map(Self.name).joined(separator: ", "))"
        }
    }

    private static func name(_ check: String) -> String {
        switch check {
        case "black", "too-dark": "troppo buia"
        case "blank", "low-contrast", "empty-center": "quasi vuota"
        case "blown-out", "washed-out": "troppo chiara"
        case "flicker": "sfarfallio"
        case "frozen": "immagine ferma"
        case "no-subject": "soggetto assente dopo lo stacco"
        case "text:off-frame": "testo fuori dal bordo"
        case "text:contrast", "text:busy-bg": "testo poco leggibile"
        case "text:lines": "testo su troppe righe"
        default: check.hasPrefix("text:") ? "testo in una zona coperta da YouTube" : check
        }
    }

    /// Cattura del tutto nera: luce media sotto 2 su 255 e nessun punto chiaro (i sottotitoli da soli bastano a evitarlo).
    static func isBlack(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        let w = 36, h = 36
        var px = [UInt8](repeating: 0, count: w * h)
        let ok = px.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return false }
        let sum = px.reduce(0) { $0 + Int($1) }
        return sum < 2 * px.count && (px.max() ?? 0) < 12
    }
}
