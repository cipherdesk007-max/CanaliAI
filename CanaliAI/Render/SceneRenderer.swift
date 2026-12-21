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
        case notReady, snapshot, writer(String)
        var errorDescription: String? {
            switch self {
            case .notReady: "La scena 3D non si e' caricata (window.__ready mai impostato)."
            case .snapshot: "Impossibile catturare il fotogramma."
            case .writer(let s): "Errore di codifica video: \(s)"
            }
        }
    }

    let fps: Int32 = 30
    private var webView: WKWebView?

    /// Crea una WebView con lo spec e l'inviluppo audio gia' iniettati prima degli script della scena.
    func makeWebView(spec: SceneSpec, rms: [Float], format: VideoFormat) throws -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SceneSchemeHandler(), forURLScheme: SceneSchemeHandler.scheme)
        let specJSON = String(data: try JSONEncoder().encode(spec), encoding: .utf8)!
        let rmsJSON = "[" + rms.map { String(format: "%.3f", $0) }.joined(separator: ",") + "]"
        let boot = """
        window.__spec = \(specJSON);
        (function(){ var r = \(rmsJSON); window.__audio = { rate: 60, rms: r, low: r, mid: r, high: r }; })();
        """
        config.userContentController.addUserScript(WKUserScript(source: boot, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.suppressesIncrementalRendering = false
        let wv = WKWebView(frame: CGRect(origin: .zero, size: format.points), configuration: config)
        wv.isOpaque = true
        wv.scrollView.isScrollEnabled = false
        wv.backgroundColor = .black
        return wv
    }

    /// Anteprima dal vivo (?live): usata nell'editor.
    func previewWebView(spec: SceneSpec, format: VideoFormat) throws -> WKWebView {
        let wv = try makeWebView(spec: spec, rms: [], format: format)
        wv.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html?live")!))
        return wv
    }

    /// Rende il video (solo immagine) in `videoURL`. `onFrame` riceve il progresso e un fotogramma di anteprima.
    func render(spec: SceneSpec, rms: [Float], format: VideoFormat, to videoURL: URL, thumbnail: URL? = nil,
                onFrame: @escaping (Double, UIImage?) -> Void) async throws {
        let wv = try makeWebView(spec: spec, rms: rms, format: format)
        webView = wv
        // La WebView deve essere visibile per disegnare WebGL: la mostriamo a schermo intero durante il rendering.
        let overlay = RenderOverlay(webView: wv, format: format)
        if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            overlay.frame = window.bounds
            overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            window.addSubview(overlay)
        }
        defer { overlay.removeFromSuperview(); webView = nil }
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        wv.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html")!))
        var ready = false
        for _ in 0..<300 { // fino a 30 s
            try await Task.sleep(nanoseconds: 100_000_000)
            if (try? await wv.evaluateJavaScript("window.__ready === true")) as? Bool == true { ready = true; break }
        }
        guard ready else { throw RenderError.notReady }
        let duration = (try? await wv.evaluateJavaScript("window.__duration")) as? Double ?? spec.shots.reduce(0) { $0 + $1.duration }

        try? FileManager.default.removeItem(at: videoURL)
        let writer = try AVAssetWriter(outputURL: videoURL, fileType: .mp4)
        let px = format.pixels
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(px.width),
            AVVideoHeightKey: Int(px.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: Int(fps),
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(px.width),
            kCVPixelBufferHeightKey as String: Int(px.height),
        ])
        writer.add(input)
        writer.shouldOptimizeForNetworkUse = true // come +faststart
        guard writer.startWriting() else { throw RenderError.writer(writer.error?.localizedDescription ?? "") }
        writer.startSession(atSourceTime: .zero)

        let snapConfig = WKSnapshotConfiguration()
        snapConfig.afterScreenUpdates = true
        snapConfig.snapshotWidth = NSNumber(value: Double(format.points.width))

        let total = Int((duration * Double(fps)).rounded())
        // miniatura: il fotogramma in cui il titolo della prima scena e' gia' entrato del tutto
        let thumbFrame = min(total - 1, Int(min(2.2, (spec.shots.first?.duration ?? 3) - 1) * Double(fps)))
        for i in 0..<total {
            try Task.checkCancellation()
            let t = Double(i) / Double(fps)
            _ = try await wv.callAsyncJavaScript(
                "window.seek(t); await new Promise(r => requestAnimationFrame(() => r())); return 1;",
                arguments: ["t": t], in: nil, contentWorld: .page)
            let image = try await wv.takeSnapshot(configuration: snapConfig)
            guard let pool = adaptor.pixelBufferPool, let buffer = Self.pixelBuffer(from: image, pool: pool, size: px) else {
                throw RenderError.snapshot
            }
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            if !adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps)) {
                throw RenderError.writer(writer.error?.localizedDescription ?? "append")
            }
            if i == thumbFrame, let thumbnail, let jpg = image.jpegData(compressionQuality: 0.9) {
                try? jpg.write(to: thumbnail)
            }
            if i % 6 == 0 {
                overlay.setProgress(Double(i + 1) / Double(total))
                onFrame(Double(i + 1) / Double(total), image)
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw RenderError.writer(writer.error?.localizedDescription ?? "finish") }
        onFrame(1, nil)
    }

    private static func pixelBuffer(from image: UIImage, pool: CVPixelBufferPool, size: CGSize) -> CVPixelBuffer? {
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
    private let webView: WKWebView
    private let size: CGSize

    init(webView: WKWebView, format: VideoFormat) {
        self.webView = webView
        self.size = format.points
        super.init(frame: .zero)
        backgroundColor = .black
        addSubview(webView)
        label.text = "Rendering 3D in corso: non chiudere l'app"
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textAlignment = .center
        addSubview(label)
        addSubview(bar)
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
        label.frame = CGRect(x: 16, y: bottom + 12, width: bounds.width - 32, height: 20)
        bar.frame = CGRect(x: 32, y: bottom + 40, width: bounds.width - 64, height: 4)
    }

    func setProgress(_ f: Double) { bar.setProgress(Float(f), animated: false) }
}

/// Serve i file di Resources/Scene con lo schema scene:// (i moduli ES non si caricano da file://).
final class SceneSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "scene"
    private let root = Bundle.main.resourceURL!.appendingPathComponent("Scene")

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let rel = url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path
        let file = root.appendingPathComponent(rel.isEmpty ? "index.html" : rel)
        guard file.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path),
              let data = try? Data(contentsOf: file) else {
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
                                   headerFields: ["Content-Type": mime, "Content-Length": "\(data.count)"])!
        task.didReceive(resp)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

/// Unisce video e voce in un MP4 finale (AAC).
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
    }
}
