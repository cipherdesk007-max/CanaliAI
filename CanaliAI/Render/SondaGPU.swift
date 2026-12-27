import Metal
import UIKit
import WebKit

/// La prova vera: iOS lascia usare la scheda grafica adesso? Un comando minimo per il modello, un fotogramma per la pagina 3D.
/// Un comando rifiutato non chiude l'app: torna un errore. Si fa una volta per uscita, mai a raffica.
enum SondaGPU {
    private final class Esito: @unchecked Sendable {
        private let lucchetto = NSLock()
        private var valore: Bool?
        func metti(_ v: Bool) { lucchetto.withLock { if valore == nil { valore = v } } }
        func leggi() -> Bool? { lucchetto.withLock { valore } }
    }

    /// Metal: riempie 64 byte e controlla che ci siano. Al massimo 3 secondi.
    static func modello() async -> Bool {
        guard let d = MTLCreateSystemDefaultDevice(), let fila = d.makeCommandQueue(), let b = d.makeBuffer(length: 64, options: .storageModeShared),
              let c = fila.makeCommandBuffer(), let e = c.makeBlitCommandEncoder() else { return false }
        e.fill(buffer: b, range: 0..<64, value: 7)
        e.endEncoding()
        let esito = Esito()
        c.addCompletedHandler { fatto in
            if let x = fatto.error { AppStore.diary("Scheda grafica: \(x.localizedDescription)") }
            esito.metti(fatto.status == .completed && fatto.error == nil && b.contents().load(as: UInt8.self) == 7)
        }
        c.commit()
        for _ in 0..<60 {
            if let r = esito.leggi() { return r }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return false
    }

    /// La pagina 3D aperta adesso (la segna RenderOverlay): si prova quella, che e' quella che deve lavorare.
    @MainActor static weak var aperta: WKWebView?

    /// WebGL: un quadratino colorato, un fotogramma e una foto della pagina. Al massimo 4 secondi.
    @MainActor static func pagina() async -> Bool {
        let esito = Esito()
        var mia: WKWebView?
        let w: WKWebView
        if let a = aperta, a.window != nil { w = a } else {
            guard let f = Finestrella.finestraApp else { return false }
            let c = WKWebViewConfiguration()
            c.websiteDataStore = .nonPersistent()
            w = WKWebView(frame: CGRect(x: 0, y: 0, width: 16, height: 16), configuration: c)
            w.alpha = 0.02
            w.isUserInteractionEnabled = false
            f.insertSubview(w, at: 0)
            _ = w.load(URLRequest(url: URL(string: "about:blank")!))
            mia = w
        }
        // nel mondo a parte: la pagina conta i suoi motori 3D, e questo non deve finirci in mezzo
        let js = """
        const c = document.createElement('canvas'); c.width = c.height = 8;
        const g = c.getContext('webgl2') || c.getContext('webgl'); if (!g) return false;
        g.clearColor(0, 1, 0, 1); g.clear(g.COLOR_BUFFER_BIT);
        const p = new Uint8Array(4); g.readPixels(1, 1, 1, 1, g.RGBA, g.UNSIGNED_BYTE, p);
        await new Promise(r => requestAnimationFrame(() => r()));
        const ok = p[1] === 255 && !g.isContextLost();
        const x = g.getExtension('WEBGL_lose_context'); if (x) x.loseContext();
        return ok;
        """
        Task { @MainActor in
            if mia != nil { try? await Task.sleep(nanoseconds: 300_000_000) }
            guard (try? await w.callAsyncJavaScript(js, arguments: [:], in: nil, contentWorld: .defaultClient)) as? Bool == true else { esito.metti(false); return }
            let s = WKSnapshotConfiguration()
            s.afterScreenUpdates = true
            s.snapshotWidth = 16
            esito.metti((try? await w.takeSnapshot(configuration: s)) != nil)
        }
        defer { mia?.removeFromSuperview() }
        for _ in 0..<80 {
            if let r = esito.leggi() { return r }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return false
    }
}
