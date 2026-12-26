import AVFoundation
import UIKit
import WebKit

/// La pagina 3D vera, comandata con window.__video (contratto della scena, sezione 4). Una per volta: aprirla libera il modello, chiuderla lo lascia tornare.
@MainActor
final class PaginaWebKit: PaginaScena {
    private var wv: WKWebView?
    private var overlay: RenderOverlay?
    private var carica = false
    private let anteprima: (UIImage) -> Void
    private let scritta: String

    init(scritta: String, anteprima: @escaping (UIImage) -> Void = { _ in }) { self.scritta = scritta; self.anteprima = anteprima }

    /// La pagina si apre con la scena gia' dentro: `carica` la prima volta apre, dopo cambia scena.
    private func apri(_ scena: Data, _ tempi: Data) async throws {
        await MLXEngine.shared.cediAl3D()       // il 3D e l'AI non stanno mai insieme in memoria
        carica = true
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SceneSchemeHandler(), forURLScheme: SceneSchemeHandler.scheme)
        let boot = """
        window.__errors = [];
        window.addEventListener('error', function(e){ window.__errors.push(String(e.message || e.type) + ' @ ' + (e.filename||'').split('/').pop() + ':' + (e.lineno||'')); }, true);
        window.addEventListener('unhandledrejection', function(e){ window.__errors.push('promise: ' + String(e.reason)); });
        window.__scena = \(String(decoding: scena, as: UTF8.self));
        window.__tempi = \(String(decoding: tempi, as: UTF8.self));
        """
        config.userContentController.addUserScript(WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let w = WKWebView(frame: CGRect(origin: .zero, size: VideoFormat.vertical.points), configuration: config)
        w.isOpaque = true; w.scrollView.isScrollEnabled = false; w.backgroundColor = .black
        let o = RenderOverlay(webView: w, format: .vertical)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.compactMap(\.keyWindow).first ?? scenes.flatMap(\.windows).first(where: { !($0 is FinestraNotte) }) else {
            throw SceneRenderer.RenderError.writer("tieni l'app aperta in primo piano mentre faccio le immagini")
        }
        o.frame = window.bounds; o.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        o.setText(scritta)
        window.addSubview(o)
        SchermoAcceso.tieni("3D")
        wv = w; overlay = o
        w.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html")!))
        try await SceneRenderer.waitReady(w)
    }

    private func chiama<T: Decodable>(_ corpo: String, _ arg: [String: Any] = [:]) async throws -> T {
        guard let wv else { throw SceneRenderer.RenderError.notReady("pagina chiusa") }
        guard let s = try await wv.callAsyncJavaScript("return await window.__video.\(corpo);", arguments: arg, in: nil, contentWorld: .page) as? String else {
            throw SceneRenderer.RenderError.notReady("la pagina non ha risposto a \(corpo.prefix { $0 != "(" })")
        }
        return try JSONDecoder().decode(T.self, from: Data(s.utf8))
    }

    func esito() async throws -> EsitoPagina { try await chiama("esito()") }
    func carica(_ scena: Data, _ tempi: Data) async throws -> EsitoPagina {
        if wv == nil { try await apri(scena, tempi); return try await esito() }
        return try await chiama("carica(JSON.parse(s), JSON.parse(t))", ["s": String(decoding: scena, as: UTF8.self), "t": String(decoding: tempi, as: UTF8.self)])
    }
    func linea() async throws -> LineaScena { try await chiama("linea()") }
    func conti(_ ids: [String]?) async throws -> ContiScena { try await chiama("conti(ids)", ["ids": ids.map { $0 as Any } ?? NSNull()]) }
    func ferma(_ id: String, lato: Int) async throws -> FermaScena { try await chiama("ferma(id, {lato: lato, campioni: 16})", ["id": id, "lato": lato]) }

    func libera() async {
        if wv != nil { _ = try? await wv?.callAsyncJavaScript("return window.__video ? await window.__video.libera() : null;", arguments: [:], in: nil, contentWorld: .page) }
        overlay?.removeFromSuperview(); overlay = nil; wv = nil
        guard carica else { return }
        carica = false
        SchermoAcceso.lascia("3D")
        await MLXEngine.shared.fine3D()
    }

    private struct Pronto: Decodable { var ok: Bool }

    /// Un atto in un file: comincia a tempo zero, comincia con un fotogramma completo, si unisce agli altri senza ricomprimere.
    func scrivi(_ atto: LineaScena.Atto, in file: URL, avanzamento: @Sendable @escaping (Double) async -> Void) async throws {
        guard let wv else { throw SceneRenderer.RenderError.notReady("pagina chiusa") }
        let px = VideoFormat.vertical.pixels, fps: Int32 = 30
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: SceneRenderer.uscitaVideo(px, fps: fps))
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(px.width), kCVPixelBufferHeightKey as String: Int(px.height)])
        writer.add(input)
        guard writer.startWriting() else { throw SceneRenderer.RenderError.writer(writer.error?.localizedDescription ?? "") }
        writer.startSession(atSourceTime: .zero)
        var chiuso = false
        defer { if !chiuso { writer.cancelWriting() } }
        let p: Pronto = try await chiama("prepara({atto: atto})", ["atto": atto.id])
        guard p.ok else { throw SceneRenderer.RenderError.notReady("l'atto \(atto.id) non si prepara") }
        let scatto = WKSnapshotConfiguration()
        scatto.afterScreenUpdates = true
        scatto.snapshotWidth = NSNumber(value: Double(VideoFormat.vertical.points.width))
        var neri = 0
        for f in atto.da..<atto.a {
            try Task.checkCancellation()
            let partenza = Date(), n = f - atto.da
            let ok = try await wv.callAsyncJavaScript("const r = JSON.parse(await window.__video.disegna(t, {})); await new Promise(x => requestAnimationFrame(() => x())); return r.ok;",
                                                      arguments: ["t": Double(f) / Double(fps)], in: nil, contentWorld: .page) as? Bool
            guard ok == true else { throw SceneRenderer.RenderError.notReady("il fotogramma \(f) non si disegna") }
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            let img = try await wv.takeSnapshot(configuration: scatto)
            if n % 10 == 0 { neri = SceneQA.isBlack(img) ? neri + 1 : 0; if neri >= 5 { throw SceneRenderer.RenderError.black } }
            let scritto: Bool = autoreleasepool {
                guard let pool = adaptor.pixelBufferPool, let b = SceneRenderer.pixelBuffer(from: img, pool: pool, size: px) else { return false }
                return adaptor.append(b, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: fps))
            }
            guard scritto else { throw SceneRenderer.RenderError.writer(writer.error?.localizedDescription ?? "fotogramma \(f)") }
            let costo = Date().timeIntervalSince(partenza)
            if n % 30 == 0 {
                RitmoVivo.leggiBatteria(); RitmoVivo.segna()
                if Livelli.calore == .critico {
                    overlay?.setText("Telefono molto caldo: aspetto che si raffreddi, poi riprendo")
                    try await RitmoVivo.aspettaFresco()
                    overlay?.setText(scritta)
                }
            }
            let respiro = max(Notte.respiro(Livelli.calore, notte: ModalitaNotte.shared.attiva), RitmoVivo.fotogramma(costo))
            if respiro > 0 { try await Task.sleep(nanoseconds: UInt64(respiro * 1_000_000_000)) }
            if n % 15 == 0 {
                if n % 60 == 0 { anteprima(img) }
                await avanzamento(Double(n + 1) / Double(atto.a - atto.da))
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        chiuso = true
        if writer.status != .completed { throw SceneRenderer.RenderError.writer(writer.error?.localizedDescription ?? "fine atto") }
        overlay?.setProgress(1)
    }
}

extension Muxer {
    /// Gli atti uno dietro l'altro, senza ricomprimere.
    static func unisci(_ pezzi: [URL], in out: URL) async throws {
        let comp = AVMutableComposition()
        guard let traccia = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw SceneRenderer.RenderError.writer("traccia video") }
        var t = CMTime.zero
        for u in pezzi {
            let a = AVURLAsset(url: u), d = try await a.load(.duration)
            guard let v = try await a.loadTracks(withMediaType: .video).first else { throw SceneRenderer.RenderError.writer("atto senza immagini: \(u.lastPathComponent)") }
            try traccia.insertTimeRange(CMTimeRange(start: .zero, duration: d), of: v, at: t)
            t = CMTimeAdd(t, d)
        }
        try? FileManager.default.removeItem(at: out)
        guard let e = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else { throw SceneRenderer.RenderError.writer("unione degli atti") }
        try await e.export(to: out, as: .mp4)
    }
}
