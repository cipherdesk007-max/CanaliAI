import AVFoundation
import UIKit
import WebKit

/// La pagina 3D di un video, aperta una volta e usata per piu' atti (aprirla costa parecchi secondi).
@MainActor
final class PaginaAtti {
    let lavoro: LavoroAtti
    private let disegno = SceneRenderer()
    private let formato: VideoFormat
    private var wv: WKWebView?, overlay: RenderOverlay?
    private var durata: Double { Double(lavoro.quadri) / Double(disegno.fps) }

    init(_ l: LavoroAtti) { lavoro = l; formato = VideoFormat(rawValue: l.formato) ?? .vertical }

    /// Apre la pagina e controlla le immagini. `correzioni`: quelle gia' decise dall'altra macchina, che qui si usano uguali.
    /// Restituisce le correzioni di questo video e le note per il registro.
    func apri(_ correzioni: Data?) async throws -> (Data, [String]) {
        guard let spec = lavoro.spec else { throw SceneRenderer.RenderError.notReady("mancano le scene") }
        let w = try disegno.makeWebView(spec: spec, rms: lavoro.rms.map(Float.init), low: lavoro.basso.map(Float.init), format: formato)
        if let c = correzioni.flatMap({ String(data: $0, encoding: .utf8) }) {
            w.configuration.userContentController.addUserScript(WKUserScript(source: "(function(){ var c = \(c); for (var i in c) { var s = window.__spec.shots[i]; if (s) Object.assign(s, c[i]); } })();",
                                                                             injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let o = RenderOverlay(webView: w, format: formato)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let f = scene.compactMap(\.keyWindow).first ?? scene.flatMap(\.windows).first(where: { !($0 is FinestraNotte) }) else {
            throw SceneRenderer.RenderError.writer("tieni l'app aperta sullo schermo mentre faccio il video")
        }
        o.frame = f.bounds
        o.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        f.addSubview(o)
        wv = w; overlay = o
        SchermoAcceso.tieni("3D")
        w.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html")!))
        try await SceneRenderer.waitReady(w)
        o.setText("Controllo le immagini: non chiudere l'app")
        // tutte e due le macchine fanno il controllo; le correzioni le decide solo chi arriva prima
        let hz = max(0.3, min(3, 150 / max(1, durata)))
        let uscite = PrimoPiano.uscite
        // interrotto = pagina nuova: sulla stessa le correzioni sono gia' dentro, il secondo controllo direbbe "nessuna" e gli altri atti verrebbero diversi
        let r = try? await LavoroGPU.fotogramma(limite: 900, viva: { false }) {
            try await w.callAsyncJavaScript("return JSON.stringify(await window.__qa.preflight({ hz: hz, repair: repair }));", arguments: ["hz": hz, "repair": correzioni == nil], in: nil, contentWorld: .page) as? String
        }
        // le correzioni valgono per tutto il video: se il controllo e' stato interrotto si rifa', non si va avanti senza
        if r == nil, PrimoPiano.uscite != uscite { throw PrimoPiano.AppDietro() }
        try Task.checkCancellation()
        let q = r.flatMap { $0 }.flatMap { try? JSONDecoder().decode(SceneQA.self, from: Data($0.utf8)) }
        if let correzioni { return (correzioni, []) }
        let fatte = r.flatMap { $0 }.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }?["fixes"] as? [String: Any] ?? [:]
        return ((try? JSONSerialization.data(withJSONObject: fatte, options: [.sortedKeys])) ?? Data("{}".utf8), q?.notes(after: false) ?? [])
    }

    func scrivi(_ s: String) { overlay?.setText(s) }

    /// Disegna i fotogrammi dell'atto in `url`. Se il controllo trova un difetto nuovo, l'atto si rifa' una volta sola con la correzione.
    func atto(_ a: AttoVideo, in url: URL, avanza: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        guard let wv, let overlay, let spec = lavoro.spec else { throw SceneRenderer.RenderError.notReady("pagina chiusa") }
        var note: [String] = []
        for giro in 0..<2 {
            try await disegno.encode(wv, spec: spec, duration: durata, format: formato, to: url, thumbnail: nil, overlay: overlay, da: a.da, a: a.a, passo: a.passo, onFrame: avanza)
            guard a.passo == 1, let q = await SceneQA.verdict(wv, repair: giro == 0), !q.freshList.isEmpty else { break }
            note += q.notes(after: true)
            if q.fixes.isEmpty { break }
        }
        return note
    }

    func chiudi() {
        guard let o = overlay else { return }
        o.removeFromSuperview()
        overlay = nil; wv = nil
        SchermoAcceso.lascia("3D")
    }
}

extension UnisciAtti {
    /// Nel file della prova ci sono prima i fotogrammi del telefono, poi gli stessi del Mac.
    static func confronta(_ u: URL) async -> ProvaUguali.Esito {
        let n = ProvaUguali.fotogrammi, a = AVURLAsset(url: u)
        guard let t = try? await a.loadTracks(withMediaType: .video).first, let r = try? AVAssetReader(asset: a) else { return ProvaUguali.giudica([]) }
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        r.add(o)
        guard r.startReading() else { return ProvaUguali.giudica([]) }
        var primi: [CVPixelBuffer] = [], out: [(media: Double, riquadri: Double)] = []
        while let b = o.copyNextSampleBuffer() {
            guard let p = CMSampleBufferGetImageBuffer(b) else { continue }
            if primi.count < n { primi.append(p); continue }
            guard out.count < n else { out.append((255, 1)); break }
            guard let d = differenza(p, primi[out.count]) else { return ProvaUguali.giudica([]) }
            out.append(d)
        }
        return ProvaUguali.giudica(out)
    }

    /// nil = misure diverse: non si possono nemmeno confrontare.
    private static func differenza(_ p: CVPixelBuffer, _ q: CVPixelBuffer) -> (media: Double, riquadri: Double)? {
        CVPixelBufferLockBaseAddress(p, .readOnly); CVPixelBufferLockBaseAddress(q, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(p, .readOnly); CVPixelBufferUnlockBaseAddress(q, .readOnly) }
        let w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p)
        guard w == CVPixelBufferGetWidth(q), h == CVPixelBufferGetHeight(q), let x = CVPixelBufferGetBaseAddress(p), let y = CVPixelBufferGetBaseAddress(q) else { return nil }
        return ProvaUguali.differenza(x.assumingMemoryBound(to: UInt8.self), y.assumingMemoryBound(to: UInt8.self), larga: w, alta: h,
                                      rigaA: CVPixelBufferGetBytesPerRow(p), rigaB: CVPixelBufferGetBytesPerRow(q))
    }

    /// Il fotogramma `n` di un atto del Mac contro lo stesso fotogramma ridisegnato dal telefono.
    static func confronta(_ u: URL, _ n: Int, con mio: CVPixelBuffer, solo: Bool) async -> ProvaUguali.Esito {
        let a = AVURLAsset(url: u)
        guard let t = try? await a.loadTracks(withMediaType: .video).first, let r = try? AVAssetReader(asset: a) else { return ProvaUguali.giudicaAtto(nil) }
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        r.add(o)
        guard r.startReading() else { return ProvaUguali.giudicaAtto(nil) }
        var i = 0
        while let b = o.copyNextSampleBuffer() {
            guard let p = CMSampleBufferGetImageBuffer(b) else { continue }
            if i == n { r.cancelReading(); return ProvaUguali.giudicaAtto(differenza(p, mio), solo: solo) }
            i += 1
        }
        return ProvaUguali.giudicaAtto(nil)
    }
}
