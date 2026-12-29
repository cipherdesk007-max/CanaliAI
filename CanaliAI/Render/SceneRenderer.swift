import AVFoundation
import UIKit
import WebKit

/// Porta su iPhone la pipeline di cinematic-3d-video:
///   scene (HTML + Three.js) --window.seek(t)--> WKWebView --snapshot--> AVAssetWriter (H.264) --> MP4
/// Come render.mjs fa avanzare un orologio virtuale: il risultato e' deterministico e una scena pesante
/// non scatta, rende solo piu' lentamente.
@MainActor
final class SceneRenderer: NSObject {
    enum RenderError: LocalizedError {
        case notReady(String), snapshot, black, writer(String)
        var errorDescription: String? {
            switch self {
            case .notReady(let why): "La scena 3D non si e' caricata: \(why)"
            case .snapshot: "Non sono riuscito a fotografare la scena: riprova."
            case .black: "La scena 3D esce nera. Chiudi le altre app, tieni YT Manager AI in primo piano e riprova."
            case .writer(let s): "Il file del video non si e' scritto: \(s)"
            }
        }
    }

    let fps: Int32 = 30
    private var webView: WKWebView?

    /// Crea una WebView con lo spec e l'inviluppo audio gia' iniettati prima degli script della scena.
    func makeWebView(spec: SceneSpec, rms: [Float], low: [Float] = [], format: VideoFormat) throws -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SceneSchemeHandler(), forURLScheme: SceneSchemeHandler.scheme)
        let specJSON = String(data: try JSONEncoder().encode(spec), encoding: .utf8)!
        let rmsJSON = "[" + rms.map { String(format: "%.3f", $0) }.joined(separator: ",") + "]"
        // bassi = battito della musica (le scene pulsano a tempo); senza musica, la voce
        let lowJSON = low.isEmpty ? "r" : "[" + low.map { String(format: "%.3f", $0) }.joined(separator: ",") + "]"
        let boot = """
        window.__spec = \(specJSON);
        (function(){ var r = \(rmsJSON); window.__audio = { rate: 60, rms: r, low: \(lowJSON), mid: r, high: r }; })();
        """
        config.userContentController.addUserScript(WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // raccoglie gli errori JavaScript: se la scena non parte, sappiamo perche'
        let errs = """
        \(Self.contaMotori)
        window.__errors = [];
        window.addEventListener('error', function(e){ window.__errors.push(String(e.message || e.type) + ' @ ' + (e.filename||'').split('/').pop() + ':' + (e.lineno||'')); }, true);
        window.addEventListener('unhandledrejection', function(e){ window.__errors.push('promise: ' + String(e.reason)); });
        """
        config.userContentController.addUserScript(WKUserScript(source: errs, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.suppressesIncrementalRendering = false
        let wv = WKWebView(frame: CGRect(origin: .zero, size: format.points), configuration: config)
        wv.isOpaque = true
        wv.scrollView.isScrollEnabled = false
        wv.backgroundColor = .black
        return wv
    }

    /// __gl: i motori 3D aperti dalla pagina. Se iOS toglie la scheda grafica three.js non lo dice e l'immagine resta ferma: cosi' ce ne accorgiamo.
    static let contaMotori = "(function(){ var f = HTMLCanvasElement.prototype.getContext, l = window.__gl = []; HTMLCanvasElement.prototype.getContext = function(t){ var c = f.apply(this, arguments); if (c && /webgl/.test(t) && l.indexOf(c) < 0) l.push(c); return c; }; })();"
    /// La pagina ha ancora la sua scheda grafica?
    static func viva(_ wv: WKWebView) async -> Bool {
        ((try? await wv.evaluateJavaScript("!(window.__gl || []).some(function(g){ return g.isContextLost(); })")) as? Bool) ?? false
    }

    /// Aspetta window.__ready (fino a 60 s, contati solo mentre l'app puo' disegnare). Se la scena e' caricata e window.seek esiste ma __ready
    /// non e' stato impostato, lo imposta l'app e prosegue. Altrimenti spiega il motivo (anche nel registro).
    static func waitReady(_ wv: WKWebView) async throws {
        let uscite = PrimoPiano.uscite
        func chiedi(_ js: String) async throws -> Any? { try await LavoroGPU.fotogramma(limite: 120, disegna: false) { try? await wv.evaluateJavaScript(js) } }
        for i in 0..<600 {
            try await Task.sleep(nanoseconds: 100_000_000)
            if try await chiedi("window.__ready === true") as? Bool == true { return }
            if i == 150 || i == 599 {  // dopo 15 s e alla fine: se la scena c'e', imposta __ready
                let forced = try await chiedi(
                    "(document.readyState === 'complete' && typeof window.seek === 'function') ? (window.__ready = true, true) : false"
                ) as? Bool ?? false
                if forced {
                    AppStore.diary("Scena 3D: window.__ready impostato dall'app")
                    return
                }
            }
        }
        let state = (try? await wv.evaluateJavaScript(
            "JSON.stringify({stato: document.readyState, seek: typeof window.seek, three: typeof window.THREE, errori: (window.__errors||[]).slice(0,5)})"
        )) as? String ?? "pagina non caricata"
        if PrimoPiano.uscite != uscite { throw PrimoPiano.AppDietro() }       // interrotta mentre si apriva: si riapre
        let why = SceneSchemeHandler.root == nil ? "cartella Scene non trovata nell'app" : state
        AppStore.diary("Scena 3D NON pronta: \(why)")
        throw RenderError.notReady(why)
    }

    /// Anteprima dal vivo (?live): usata nell'editor.
    func previewWebView(spec: SceneSpec, format: VideoFormat) throws -> WKWebView {
        let wv = try makeWebView(spec: spec, rms: [], format: format)
        wv.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html?live")!))
        return wv
    }

    /// Rende il video (solo immagine) in `videoURL`. `onFrame` riceve il progresso e un fotogramma di anteprima.
    /// Controlla i fotogrammi prima (passata veloce, con correzioni) e durante il rendering; uno Short con difetti nuovi si rifa' una volta sola.
    /// Restituisce cosa ha trovato e corretto, per il registro.
    @discardableResult
    func render(spec: SceneSpec, rms: [Float], low: [Float] = [], format: VideoFormat, to videoURL: URL, thumbnail: URL? = nil,
                onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        let wv = try makeWebView(spec: spec, rms: rms, low: low, format: format)
        webView = wv
        // La WebView deve essere visibile per disegnare WebGL: la mostriamo a schermo intero durante il rendering.
        let overlay = RenderOverlay(webView: wv, format: format)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.compactMap(\.keyWindow).first ?? scenes.flatMap(\.windows).first(where: { !($0 is FinestraNotte) }) else {
            AppStore.diary("Rendering: nessuna finestra (app non in primo piano?)")
            throw RenderError.writer("tieni l'app aperta sullo schermo mentre faccio il video")
        }
        overlay.frame = window.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(overlay)
        defer { overlay.removeFromSuperview(); webView = nil }
        SchermoAcceso.tieni("3D")
        defer { SchermoAcceso.lascia("3D") }

        wv.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html")!))
        try await Self.waitReady(wv)
        let fallback = max(1, spec.shots.reduce(0) { $0 + $1.duration })
        var duration = (try? await wv.evaluateJavaScript("window.__duration")) as? Double ?? fallback
        if !duration.isFinite || duration <= 0 || duration > 900 { duration = fallback }

        var notes: [String] = [], guardato = false       // guardato = il controllo ha risposto davvero
        overlay.setText("Controllo le immagini: non chiudere l'app")
        if let q = await SceneQA.preflight(wv, duration: duration) {
            notes += q.notes(after: false)
            guardato = true
            try Task.checkCancellation()
        }
        var corretti = Set<String>()       // "scena:difetto" che il secondo giro doveva togliere
        for attempt in 0..<2 {
            overlay.setText(attempt == 0 ? "Faccio il video: non chiudere l'app" : "Correggo le immagini e rifaccio il video: non chiudere l'app")
            try await encode(wv, spec: spec, duration: duration, format: format, to: videoURL, thumbnail: thumbnail, overlay: overlay, onFrame: onFrame)
            guard let q = await SceneQA.verdict(wv, repair: attempt == 0 && duration <= SceneQA.maxRedoSeconds) else { break }
            guardato = true
            notes += q.rimasti(corretti)
            if q.freshList.isEmpty { break }
            corretti = Set(q.freshList)
            notes += q.notes(after: true)
            if q.fixes.isEmpty { break }
            notes.append(FotogrammiDelVideo.rifatto)
        }
        if notes.isEmpty { notes = [guardato ? "tutto a posto" : FotogrammiDelVideo.nonGuardato] }
        onFrame(1, nil)
        return notes
    }

    /// H.264 uguale per il video intero e per i singoli atti (PaginaWebKit).
    static func uscitaVideo(_ px: CGSize, fps: Int32, riordina: Bool = true) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(px.width),
            AVVideoHeightKey: Int(px.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: Int(fps),
                AVVideoAllowFrameReorderingKey: riordina,      // gli atti si uniscono senza ricomprimere: fotogrammi in ordine
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ]
    }

    /// Una passata completa: fotogrammi -> H.264.
    /// `da`, `a`, `passo`: solo quei fotogrammi (un atto, vedi AttiRenderer.swift).
    func encode(_ wv: WKWebView, spec: SceneSpec, duration: Double, format: VideoFormat, to videoURL: URL, thumbnail: URL?,
                        overlay: RenderOverlay, da: Int = 0, a: Int? = nil, passo: Int = 1, onFrame: @escaping (Double, UIImage?) -> Void) async throws {

        try? FileManager.default.removeItem(at: videoURL)
        let writer = try AVAssetWriter(outputURL: videoURL, fileType: .mp4)
        let px = format.pixels
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: Self.uscitaVideo(px, fps: fps, riordina: a == nil))
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(px.width),
            kCVPixelBufferHeightKey as String: Int(px.height),
        ])
        writer.add(input)
        writer.shouldOptimizeForNetworkUse = true // come +faststart
        guard writer.startWriting() else { throw RenderError.writer(writer.error.map(AppStore.dettaglio) ?? "") }
        writer.startSession(atSourceTime: .zero)

        let snapConfig = WKSnapshotConfiguration()
        snapConfig.afterScreenUpdates = true
        snapConfig.snapshotWidth = NSNumber(value: Double(format.points.width))

        let quadri = Array(stride(from: da, to: a ?? max(1, Int((duration * Double(fps)).rounded())), by: passo)), total = quadri.count
        // miniatura: il fotogramma in cui il titolo della prima scena e' gia' entrato del tutto
        let thumbFrame = min(total - 1, Int(min(2.2, (spec.shots.first?.duration ?? 3) - 1) * Double(fps)))
        let qaEvery = SceneQA.frameStep(total: total)
        var blackRun = 0
        let started = Date()
        var writerDone = false
        defer { if !writerDone { writer.cancelWriting() } }  // niente file a meta' se qualcosa va storto
        for i in quadri.indices {
            try Task.checkCancellation()
            let partenza = Date()
            let t = Double(quadri[i]) / Double(fps)
            // se l'app esce qui ci si ferma, e si riprende da questo fotogramma
            let image = try await LavoroGPU.fotogramma(viva: { await Self.viva(wv) }) {
                let r = try await wv.callAsyncJavaScript(
                    "window.seek(t); if (qa && window.__qa) { try { window.__qa.sample(t); } catch (e) {} } await new Promise(r => requestAnimationFrame(() => r())); return (window.__gl || []).some(g => g.isContextLost()) ? 2 : 1;",
                    arguments: ["t": t, "qa": i % qaEvery == 0], in: nil, contentWorld: .page) as? Int
                if r == 2 { throw PrimoPiano.AppDietro() }
                return try await wv.takeSnapshot(configuration: snapConfig)
            }
            // `writing`: se iOS ha interrotto la codifica mentre l'app era dietro, non torna piu' pronta
            while writer.status == .writing, !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            if i % qaEvery == 0 {
                // la pagina puo' disegnare bene e la cattura uscire nera (app in secondo piano, memoria grafica finita): meglio dirlo subito
                blackRun = SceneQA.isBlack(image) ? blackRun + 1 : 0
                if blackRun >= 5 { throw await PrimoPiano.verifica(.pagina, giro: PrimoPiano.uscite) ? RenderError.black : PrimoPiano.AppDietro() }
            }
            // autoreleasepool: ogni fotogramma 1080x1920 pesa ~8 MB, senza svuotare la memoria cresce fino al crash
            let ok: Bool = autoreleasepool {
                guard let pool = adaptor.pixelBufferPool, let buffer = Self.pixelBuffer(from: image, pool: pool, size: px) else {
                    return false
                }
                if !adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps)) { return false }
                if i == thumbFrame, let thumbnail, let jpg = image.jpegData(compressionQuality: 0.9) {
                    try? jpg.write(to: thumbnail)
                }
                return true
            }
            if !ok { throw RenderError.writer(writer.error.map(AppStore.dettaglio) ?? "fotogramma \(i)") }
            // tempo che manca, misurato davvero sui fotogrammi gia' fatti (nei video lunghi puo' essere tanto)
            if i >= 60, i % 150 == 0 {
                let left = Date().timeIntervalSince(started) / Double(i + 1) * Double(total - i)
                if left > 90 { overlay.setText("Faccio il video, mancano circa \(Int((left / 60).rounded(.up))) min: non chiudere l'app") }
            }
            let costo = Date().timeIntervalSince(partenza)     // prima dell'eventuale attesa: quella e' riposo, non lavoro
            // un respiro dopo ogni fotogramma, in proporzione a quanto e' costato; a calore critico ci si ferma finche' scende
            if i % 30 == 0 {
                RitmoVivo.leggiBatteria()
                RitmoVivo.segna()
                if RitmoVivo.daFermare {     // caldo, o batteria sotto il 20% senza carica
                    if LavoroGPU.cediCaldo() { throw LavoroGPU.CaldoColMac() }     // col Mac al lavoro questo atto lo finisce lui
                    try await overlay.riposa("disegno il video")
                    overlay.setText("Faccio il video, riprendo: non chiudere l'app")
                }
            }
            let respiro = max(Notte.respiro(Livelli.calore, notte: ModalitaNotte.shared.attiva), RitmoVivo.fotogramma(costo))
            if respiro > 0 { try await Task.sleep(nanoseconds: UInt64(respiro * 1_000_000_000)) }
            if i % 15 == 0 {
                overlay.setProgress(Double(i + 1) / Double(total))
                onFrame(Double(i + 1) / Double(total), i % 60 == 0 ? image : nil)
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        writerDone = true
        if writer.status != .completed { throw RenderError.writer(writer.error.map(AppStore.dettaglio) ?? "finish") }
    }

    static func pixelBuffer(from image: UIImage, pool: CVPixelBufferPool, size: CGSize) -> CVPixelBuffer? {
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb, let cg = image.cgImage else { return nil }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: Int(size.width), height: Int(size.height),
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(origin: .zero, size: size))
        return pb
    }
}

/// Schermata mostrata durante il rendering: la scena 3D a grandezza reale (360x640 pt = 1080x1920 px)
/// e una barra di avanzamento. La WebView non viene scalata, cosi' i fotogrammi catturati restano nitidi.
@MainActor
final class RenderOverlay: UIView {
    private let bar = UIProgressView(progressViewStyle: .default)
    private let label = UILabel()
    private let notte = UIButton(type: .system)
    private let ferma = UIButton(type: .system)
    private let riduci = UIButton(type: .system)
    private let avanti = UIButton(type: .system)
    private let webView: WKWebView
    private let size: CGSize

    init(webView: WKWebView, format: VideoFormat) {
        self.webView = webView
        self.size = format.points
        super.init(frame: .zero)
        backgroundColor = .black
        addSubview(webView)
        SondaGPU.aperta = webView
        label.text = "Faccio il video: non chiudere l'app"
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textAlignment = .center
        label.numberOfLines = 2
        addSubview(label)
        addSubview(bar)
        notte.setTitle("Modalità notte", for: .normal)
        notte.setImage(UIImage(systemName: "moon.fill"), for: .normal)
        notte.addAction(UIAction { _ in ModalitaNotte.shared.entra() }, for: .touchUpInside)
        addSubview(notte)
        riduci.setTitle("Riduci", for: .normal)
        riduci.setImage(UIImage(systemName: "pip.enter"), for: .normal)
        riduci.addAction(UIAction { [weak self] _ in
            Task { @MainActor in if await !Finestrella.shared.riduci() { self?.setText(Finestrella.shared.problema ?? "La finestrella non si apre.") } }
        }, for: .touchUpInside)
        riduci.isHidden = !(Finestrella.possibile && Finestrella.shared.accesa)
        addSubview(riduci)
        // questa schermata copre tutto: senza un tasto qui un'attesa lunga (caldo, batteria) non si potrebbe fermare
        ferma.setTitle("Ferma", for: .normal)
        ferma.setImage(UIImage(systemName: "stop.fill"), for: .normal)
        ferma.addAction(UIAction { [weak self] _ in if ChatStore.shared.negozio?.fermaRendering() == true { self?.setText("Mi fermo…") } }, for: .touchUpInside)
        addSubview(ferma)
        // al posto di "Modalità notte" mentre il telefono riposa
        avanti.setTitle("Vai avanti adesso", for: .normal)
        avanti.addAction(UIAction { _ in RitmoVivo.vaiAvanti() }, for: .touchUpInside)
        avanti.isHidden = true
        addSubview(avanti)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Il formato orizzontale (640 pt) e' piu' largo dello schermo in verticale: lo mostriamo
        // ridotto con un transform, che non cambia la risoluzione dei fotogrammi catturati.
        let k = min(1, (bounds.width - 16) / size.width, (bounds.height - 140) / size.height)
        webView.bounds = CGRect(origin: .zero, size: size)
        webView.transform = CGAffineTransform(scaleX: k, y: k)
        webView.center = CGPoint(x: bounds.midX, y: bounds.midY - 20)
        let bottom = webView.center.y + size.height * k / 2
        label.frame = CGRect(x: 16, y: bottom + 2, width: bounds.width - 32, height: 36)
        bar.frame = CGRect(x: 32, y: bottom + 40, width: bounds.width - 64, height: 4)
        let primo = avanti.isHidden ? notte : avanti
        let tasti = riduci.isHidden ? [primo, ferma] : [primo, riduci, ferma]
        let largo = (bounds.width - 32) / CGFloat(tasti.count), sotto = min(bottom + 50, bounds.height - 48)
        for (i, t) in tasti.enumerated() { t.frame = CGRect(x: 16 + largo * CGFloat(i), y: sotto, width: largo, height: 44) }
    }

    func setText(_ s: String) { label.text = s }
    /// Aspetta che il telefono sia di nuovo a posto. Questa schermata copre tutto: la scritta e "Vai avanti adesso" devono stare qui.
    func riposa(_ dove: String) async throws {
        let vedi = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.attesa(RitmoVivo.attesa)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        defer { vedi.cancel(); attesa(nil) }
        try await RitmoVivo.fresco(dove)
    }
    private func attesa(_ s: String?) {
        if let s { setText(s) }
        let puo = s != nil && RitmoVivo.puoAndareAvanti
        guard avanti.isHidden == puo else { return }
        avanti.isHidden = !puo; notte.isHidden = puo
        setNeedsLayout()
    }
    func setProgress(_ f: Double) { bar.setProgress(Float(f), animated: false) }
}

/// Serve i file di Resources/Scene con lo schema scene:// (i moduli ES non si caricano da file://).
final class SceneSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "scene"
    /// La cartella Scene dentro l'app. Con LiveContainer Bundle.main puo' non essere l'app stessa,
    /// quindi si prova anche il bundle dell'eseguibile.
    static let root: URL? = {
        var candidates: [URL] = []
        if let r = Bundle.main.resourceURL { candidates.append(r) }
        if let r = Bundle(for: SceneSchemeHandler.self).resourceURL { candidates.append(r) }
        if let exe = Bundle.main.executableURL { candidates.append(exe.deletingLastPathComponent()) }
        if let p = ProcessInfo.processInfo.arguments.first { candidates.append(URL(fileURLWithPath: p).deletingLastPathComponent()) }
        for c in candidates {
            let dir = c.appendingPathComponent("Scene", isDirectory: true)
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.html").path) { return dir }
        }
        AppStore.diary("Scene/index.html non trovato in: \(candidates.map(\.path))")
        return nil
    }()

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        guard let root = Self.root else { task.didFailWithError(URLError(.fileDoesNotExist)); return }
        let rel = url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path
        let file = root.appendingPathComponent(rel.isEmpty ? "index.html" : rel)
        guard file.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path),
              let data = try? Data(contentsOf: file) else {
            AppStore.diary("Scena 3D: file mancante \(rel)")
            task.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let mime: String = switch file.pathExtension.lowercased() {
        case "html": "text/html"
        case "js", "mjs": "text/javascript"
        case "json": "application/json"
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "glb": "model/gltf-binary"
        default: "application/octet-stream"
        }
        let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": mime, "Content-Length": "\(data.count)",
                                                  // senza questo WebKit tratta i file di scene:// come di un altro sito e li blocca
                                                  "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store"])!
        task.didReceive(resp)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

/// Unisce il video e l'audio gia' mixato (stereo 48 kHz, -14 LUFS) in un MP4 finale con audio AAC a 256 kbit/s.
enum Muxer {
    static func mux(video: URL, narration: URL, to out: URL) async throws {
        let m4a = narration.deletingPathExtension().appendingPathExtension("m4a")
        try? FileManager.default.removeItem(at: m4a)
        guard let audioExport = AVAssetExportSession(asset: AVURLAsset(url: narration), presetName: AVAssetExportPresetAppleM4A) else {
            throw SceneRenderer.RenderError.writer("export audio")
        }
        try await audioExport.export(to: m4a, as: .m4a)

        let comp = AVMutableComposition()
        let vAsset = AVURLAsset(url: video), aAsset = AVURLAsset(url: m4a)
        let vDur = try await vAsset.load(.duration)
        guard let vTrack = try await vAsset.loadTracks(withMediaType: .video).first,
              let ct = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw SceneRenderer.RenderError.writer("traccia video") }
        try ct.insertTimeRange(CMTimeRange(start: .zero, duration: vDur), of: vTrack, at: .zero)
        if let aTrack = try await aAsset.loadTracks(withMediaType: .audio).first,
           let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let aDur = try await aAsset.load(.duration)
            try ca.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(aDur, vDur)), of: aTrack, at: .zero)
        }
        try? FileManager.default.removeItem(at: out)
        guard let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else {
            throw SceneRenderer.RenderError.writer("export finale")
        }
        export.shouldOptimizeForNetworkUse = true
        try await export.export(to: out, as: .mp4)
        withExtendedLifetime((vAsset, aAsset)) {}      // la traccia non tiene vivo il suo file
    }
}
