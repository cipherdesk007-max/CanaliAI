import AVFoundation
import UIKit
import WebKit

/// La pagina 3D vera, comandata con window.__video (contratto della scena, sezione 4). Una per volta: aprirla libera il modello, chiuderla lo lascia tornare.
/// `conTurno` = false: il turno del 3D l'ha gia' preso chi la usa (Insieme.swift, che disegna gli atti di piu' video uno dopo l'altro).
@MainActor
final class PaginaWebKit: PaginaScena {
    private var wv: WKWebView?
    private var overlay: RenderOverlay?
    private var carica = false
    private let anteprima: (UIImage) -> Void
    private var scritta: String
    private let conTurno: Bool
    /// Aperta solo per guardare un fotogramma: sta sotto le schermate dell'app, che restano dov'erano. `mostra` la porta davanti.
    private var coperta: Bool

    init(scritta: String, conTurno: Bool = true, coperta: Bool = false, anteprima: @escaping (UIImage) -> Void = { _ in }) { self.scritta = scritta; self.conTurno = conTurno; self.coperta = coperta; self.anteprima = anteprima }
    func mostra() { coperta = false; if let overlay { overlay.isUserInteractionEnabled = true; overlay.accessibilityElementsHidden = false; overlay.superview?.bringSubviewToFront(overlay) } }
    func dici(_ s: String) { scritta = s; overlay?.setText(s) }

    /// La pagina si apre con la scena gia' dentro: `carica` la prima volta apre, dopo cambia scena.
    private func apri(_ scena: Data, _ tempi: Data) async throws {
        if conTurno { await MLXEngine.shared.cediAl3D() }       // il 3D e l'AI non stanno mai insieme in memoria
        carica = true
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SceneSchemeHandler(), forURLScheme: SceneSchemeHandler.scheme)
        let boot = """
        \(SceneRenderer.contaMotori)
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
        if coperta { o.isUserInteractionEnabled = false; o.accessibilityElementsHidden = true; window.insertSubview(o, at: 0) } else { window.addSubview(o) }
        SchermoAcceso.tieni("3D")
        wv = w; overlay = o
        w.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html")!))
        try await SceneRenderer.waitReady(w)
    }

    private func chiama<T: Decodable>(_ corpo: String, _ arg: [String: Any] = [:]) async throws -> T {
        guard let wv else { throw SceneRenderer.RenderError.notReady("pagina chiusa") }
        guard let s = try await LavoroGPU.fotogramma(limite: 300, viva: { await SceneRenderer.viva(wv) }, {
            try await wv.callAsyncJavaScript("return await window.__video.\(corpo);", arguments: arg, in: nil, contentWorld: .page) as? String
        }) else {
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
        if let wv, PrimoPiano.puo(.pagina) { _ = try? await LavoroGPU.conLimite(10, sempre: true) { try await wv.callAsyncJavaScript("return window.__video ? await window.__video.libera() : null;", arguments: [:], in: nil, contentWorld: .page) } }
        if chiudi(), conTurno { await MLXEngine.shared.fine3D() }
    }
    /// Via la pagina, subito. true = era aperta (e il turno del 3D, se era suo, va ridato).
    @discardableResult func chiudi() -> Bool {
        overlay?.removeFromSuperview(); overlay = nil; wv = nil
        guard carica else { return false }
        carica = false
        SchermoAcceso.lascia("3D")
        return true
    }

    private struct Pronto: Decodable { var ok: Bool }

    /// Il fotogramma `f` del video, com'e' sullo schermo.
    private func scatta(_ wv: WKWebView, _ f: Int) async throws -> UIImage {
        try await LavoroGPU.fotogramma(viva: { await SceneRenderer.viva(wv) }) { try await self.scattaOra(wv, f) }
    }
    private func scattaOra(_ wv: WKWebView, _ f: Int) async throws -> UIImage {
        let ok = try await wv.callAsyncJavaScript("const r = JSON.parse(await window.__video.disegna(t, {})); await new Promise(x => requestAnimationFrame(() => x())); return (window.__gl || []).some(g => g.isContextLost()) ? 2 : r.ok ? 1 : 0;",
                                                  arguments: ["t": Double(f) / 30], in: nil, contentWorld: .page) as? Int
        if ok == 2 { throw PrimoPiano.AppDietro() }          // iOS ha tolto la scheda grafica alla pagina: si rifa' l'atto con una nuova
        guard ok == 1 else { throw SceneRenderer.RenderError.notReady("il fotogramma \(f) non si disegna") }
        let scatto = WKSnapshotConfiguration()
        scatto.afterScreenUpdates = true
        scatto.snapshotWidth = NSNumber(value: Double(VideoFormat.vertical.points.width))
        return try await wv.takeSnapshot(configuration: scatto)
    }
    /// Lo stesso, a grandezza del video: serve a confrontare un atto del Mac prima di usarlo.
    func fotogramma(_ f: Int, atto: String) async throws -> CVPixelBuffer {
        guard let wv else { throw SceneRenderer.RenderError.notReady("pagina chiusa") }
        let p: Pronto = try await chiama("prepara({atto: atto})", ["atto": atto]), px = VideoFormat.vertical.pixels
        guard p.ok else { throw SceneRenderer.RenderError.notReady("l'atto \(atto) non si prepara") }
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(px.width),
                                           kCVPixelBufferHeightKey as String: Int(px.height), kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as [String: Any] as CFDictionary, &pool)
        var img = try await scatta(wv, f)
        // nascosta sotto l'app non ha disegnato: si mostra e si riprova, un confronto col nero boccerebbe il Mac per niente
        if coperta, SceneQA.isBlack(img) { mostra(); img = try await scatta(wv, f) }
        guard let pool, let b = SceneRenderer.pixelBuffer(from: img, pool: pool, size: px) else { throw SceneRenderer.RenderError.writer("fotogramma di confronto") }
        return b
    }

    /// Un atto in un file: comincia a tempo zero, comincia con un fotogramma completo, si unisce agli altri senza ricomprimere.
    func scrivi(_ atto: LineaScena.Atto, in file: URL, avanzamento: @Sendable @escaping (Double) async -> Void) async throws {
        guard let wv else { throw SceneRenderer.RenderError.notReady("pagina chiusa") }
        let px = VideoFormat.vertical.pixels, fps: Int32 = 30
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: SceneRenderer.uscitaVideo(px, fps: fps, riordina: false))      // si attacca agli atti del Mac
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(px.width), kCVPixelBufferHeightKey as String: Int(px.height)])
        writer.add(input)
        guard writer.startWriting() else { throw SceneRenderer.RenderError.writer(writer.error.map(AppStore.dettaglio) ?? "") }
        writer.startSession(atSourceTime: .zero)
        var chiuso = false
        defer { if !chiuso { writer.cancelWriting() } }
        let p: Pronto = try await chiama("prepara({atto: atto})", ["atto": atto.id])
        guard p.ok else { throw SceneRenderer.RenderError.notReady("l'atto \(atto.id) non si prepara") }
        var neri = 0
        for f in atto.da..<atto.a {
            try Task.checkCancellation()
            let partenza = Date(), n = f - atto.da
            let img = try await scatta(wv, f)
            while writer.status == .writing, !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            if n % 10 == 0 { neri = SceneQA.isBlack(img) ? neri + 1 : 0; if neri >= 5 { throw await PrimoPiano.verifica(.pagina, giro: PrimoPiano.uscite) ? SceneRenderer.RenderError.black : PrimoPiano.AppDietro() } }
            let scritto: Bool = autoreleasepool {
                guard let pool = adaptor.pixelBufferPool, let b = SceneRenderer.pixelBuffer(from: img, pool: pool, size: px) else { return false }
                return adaptor.append(b, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: fps))
            }
            guard scritto else { throw SceneRenderer.RenderError.writer(writer.error.map(AppStore.dettaglio) ?? "fotogramma \(f)") }
            let costo = Date().timeIntervalSince(partenza)
            if n % 30 == 0 {
                RitmoVivo.leggiBatteria(); RitmoVivo.segna()
                if RitmoVivo.daFermare {     // caldo, o batteria sotto il 20% senza carica
                    if LavoroGPU.cediCaldo() { throw LavoroGPU.CaldoColMac() }     // col Mac al lavoro questo atto lo finisce lui
                    if let o = overlay { try await o.riposa("disegno il video") } else { try await RitmoVivo.fresco("disegno il video") }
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
        if writer.status != .completed { throw SceneRenderer.RenderError.writer(writer.error.map(AppStore.dettaglio) ?? "fine atto") }
        overlay?.setProgress(1)
    }
}
