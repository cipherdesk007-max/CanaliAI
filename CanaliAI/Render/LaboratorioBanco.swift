import UIKit
import WebKit

/// La pagina chiusa del laboratorio sull'iPhone. Ogni prova: una WebView nuova, senza dati salvati, con ogni rete bloccata; alla fine si butta.
/// La pagina non ha nessun ponte verso l'app (nessun messageHandler): l'app chiama `laboratorio(richiesta)` e riceve una riga di testo.
@MainActor
final class LaboratorioBanco: NSObject, BancoLab {
    static let shared = LaboratorioBanco()
    static let indirizzo = URL(string: "laboratorio://chiuso/")!
    /// Tutto bloccato, tranne la nostra pagina (che sta gia' in memoria) e il Worker fatto in memoria da lei.
    static let regole = #"[{"trigger":{"url-filter":".*"},"action":{"type":"block"}},{"trigger":{"url-filter":"^laboratorio://chiuso/"},"action":{"type":"ignore-previous-rules"}},{"trigger":{"url-filter":"^blob:"},"action":{"type":"ignore-previous-rules"}}]"#
    private static let lib = testo("laboratorio-lib", "js"), pagina = testo("laboratorio", "html")
    private static func testo(_ nome: String, _ tipo: String) -> String? {
        for b in [Bundle.main, Bundle(for: LaboratorioBanco.self)] { if let u = b.url(forResource: nome, withExtension: tipo), let s = try? String(contentsOf: u, encoding: .utf8) { return s } }
        return nil
    }
    private var regola: WKContentRuleList?
    private var aperto = false
    private var web: WKWebView?
    private var fine: OneShot<EsitoBanco>?
    private var pronta: OneShot<Bool>?
    private var guardie: [NSObjectProtocol] = []

    override init() {
        super.init()
        for (n, tipo, perche) in [(UIApplication.didReceiveMemoryWarningNotification, "memoria", "Il telefono sta finendo la memoria: programmino spento."),
                                  (UIApplication.didEnterBackgroundNotification, "interrotto", "L'app e' uscita dallo schermo: programmino spento. Riapri e riprova.")] {
            guardie.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.spegni(.no(tipo, perche)) } })
        }
    }

    /// L'AI fuori dalla memoria e il turno in mano: mai insieme a modello e 3D. Se il telefono scotta si aspetta, poi si rinuncia e lo si dice.
    func apri() async throws {
        guard Self.lib != nil, Self.pagina != nil else { throw BancoFermo(motivo: "Manca un pezzo dell'app: il laboratorio non parte.") }
        guard UIApplication.shared.applicationState != .background else { throw BancoFermo(motivo: "Tieni aperta l'app mentre provo il programmino.") }
        try await RitmoVivo.aspettaFresco()
        guard Livelli.calore != .critico else { throw BancoFermo(motivo: "Il telefono e' troppo caldo: riprovo quando si raffredda.") }
        if Livelli.calore == .caldo { try await Task.sleep(nanoseconds: 10_000_000_000) }
        if regola == nil { regola = try? await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "laboratorio-1", encodedContentRuleList: Self.regole) }
        guard regola != nil else { throw BancoFermo(motivo: "Il blocco della rete non si e' acceso: senza quello il laboratorio non parte.") }
        // se sta nascendo un video l'attesa e' lunga: "Ferma" deve valere subito
        try await MLXEngine.shared.cediSeNonFermato()
        let liberi = Livelli.liberiOra
        guard !Task.isCancelled, liberi == 0 || liberi > 500 * MiB else {
            await MLXEngine.shared.fine3D()
            try Task.checkCancellation()
            throw BancoFermo(motivo: "Poca memoria libera: chiudi le altre app e riprova.")
        }
        aperto = true
        SchermoAcceso.tieni("laboratorio")
    }
    func chiudi() async {
        guard aperto else { return }
        aperto = false
        SchermoAcceso.lascia("laboratorio")
        await MLXEngine.shared.fine3D()
    }

    func prova(_ r: RichiestaBanco) async -> EsitoBanco {
        guard aperto, let regola, let lib = Self.lib else { return .no("interrotto", "Il laboratorio non e' aperto.") }
        guard web == nil else { return .no("occupato", "C'e' gia' un programmino acceso.") }
        // fuori dallo schermo iOS ferma la pagina: sembrerebbe un programmino lento, e l'AI correggerebbe codice buono
        guard UIApplication.shared.applicationState != .background else { return .no("interrotto", "L'app e' uscita dallo schermo: riapri e riprova.") }
        guard let richiesta = Self.richiesta(r, lib) else { return .no("grande", "Dati troppo grandi per il laboratorio.") }
        guard let finestra = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return .no("interrotto", "Tieni aperta l'app mentre provo il programmino.") }

        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.preferences.javaScriptCanOpenWindowsAutomatically = false
        c.mediaTypesRequiringUserActionForPlayback = .all
        c.userContentController.add(regola)
        c.setURLSchemeHandler(PaginaChiusa(Self.pagina ?? ""), forURLScheme: "laboratorio")
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: c)
        // iOS rallenta le pagine che non stanno in una finestra: questa c'e', ma non si vede e non si tocca
        wv.alpha = 0.02
        wv.isUserInteractionEnabled = false
        wv.navigationDelegate = self
        wv.uiDelegate = self
        finestra.insertSubview(wv, at: 0)
        web = wv
        let arrivo = OneShot<Bool>(), esito = OneShot<EsitoBanco>()
        pronta = arrivo; fine = esito
        defer { // spento da fuori sempre, anche se e' andato bene: via la pagina, via il suo processo
            wv.stopLoading(); wv.navigationDelegate = nil; wv.uiDelegate = nil; wv.removeFromSuperview()
            web = nil; pronta = nil; fine = nil
        }
        wv.load(URLRequest(url: Self.indirizzo))
        guard (try? await arrivo.value(timeout: 10)) == true else { return Task.isCancelled ? .no("interrotto", "Fermato.") : .no("interrotto", "La pagina del laboratorio non si e' aperta.") }
        wv.callAsyncJavaScript("return await window.laboratorio(r)", arguments: ["r": richiesta], in: nil, in: .page) { esito.finish(.success(Self.leggi($0))) }
        // la pagina spegne il Worker da sola; se non risponde nemmeno lei, qui si butta tutto
        do { return try await esito.value(timeout: r.secondi + 3) } catch {
            return Task.isCancelled ? .no("interrotto", "Fermato.") : .no("tempo", "Il programmino non ha finito in tempo: l'ho spento da fuori.")
        }
    }
    private static func leggi(_ r: Result<Any, Error>) -> EsitoBanco {
        switch r {
        case .success(let v): .leggi(v as? String)
        case .failure(let e): .no("memoria", "La pagina si e' chiusa: troppa memoria o un guasto (\(e.localizedDescription)).")
        }
    }
    private static func richiesta(_ r: RichiestaBanco, _ lib: String) -> String? {
        struct Tutta: Encodable {
            var r: RichiestaBanco, lib: String
            enum K: String, CodingKey { case lib }
            func encode(to e: Encoder) throws { try r.encode(to: e); var c = e.container(keyedBy: K.self); try c.encode(lib, forKey: .lib) }
        }
        guard r.dati.utf8.count <= 2_000_000 else { return nil }
        return (try? JSONEncoder().encode(Tutta(r: r, lib: lib))).flatMap { String(data: $0, encoding: .utf8) }
    }
    private func spegni(_ e: EsitoBanco) { fine?.finish(.success(e)); pronta?.finish(.success(false)) }

    /// Sul telefono vero, dopo un iOS nuovo o da Impostazioni: la pagina chiusa regge anche qui? Una riga per prova, "NO" davanti a chi non va.
    func provino() async -> [String] {
        do { try await apri() } catch { return ["NO: \(error.localizedDescription)"] }
        var out: [String] = []
        for (nome, codice, disegno, va) in [
            ("conto", "function fai(){return somma([1,2,3])}", false, { (e: EsitoBanco) in e.valore == "6" }), ("ciclo infinito", "function fai(){for(;;){}}", false, { $0.tipo == "tempo" }), ("riparte dopo", "function fai(){return 1}", false, { $0.valore == "1" }),
            ("rete", "function fai(){return typeof fetch+typeof XMLHttpRequest+typeof WebSocket+typeof importScripts+typeof Worker+typeof indexedDB+typeof caches+typeof navigator+typeof postMessage}", false, { $0.valore == "\"" + String(repeating: "undefined", count: 9) + "\"" }),
            ("import da rete", "async function fai(){await import('https://example.com/a.js');return 1}", false, { !$0.ok }), ("codice da testo", "function fai(){return eval('1')}", false, { !$0.ok }), ("memoria", "function fai(){const a=[];for(;;)a.push(new Float64Array(1e6))}", false, { $0.tipo == "memoria" }),
            ("disegno", "function disegna(p,t){p.sfondo('#123');p.cerchio(vai(t,100,900),900,90)}", true, { $0.ok && $0.misure?.stabile == true && $0.misure?.diverse == 3 }),
        ] as [(String, String, Bool, (EsitoBanco) -> Bool)] {
            let e = await prova(RichiestaBanco(codice: codice, dati: "null", disegno: disegno, tempi: [0, 0.5, 1], secondi: disegno ? 8 : 2))
            out.append((va(e) ? "" : "NO: ") + nome + (va(e) ? "" : " (\(e.tipo ?? "ok") \(e.errore ?? e.valore ?? ""))"))
        }
        await chiudi()
        return out
    }
}

extension LaboratorioBanco: WKNavigationDelegate, WKUIDelegate {
    /// Si apre solo la nostra pagina. Ogni altro indirizzo, anche about: o data:, si ferma.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        decisionHandler(a.request.url == Self.indirizzo && a.targetFrame?.isMainFrame == true && w === web ? .allow : .cancel)
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { if w === web { pronta?.finish(.success(true)) } }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { if w === web { pronta?.finish(.success(false)) } }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { if w === web { pronta?.finish(.success(false)) } }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { if w === web { spegni(.no("memoria", "Il programmino ha finito la memoria: iOS ha chiuso la sua pagina.")) } }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { nil }
}

/// Serve una pagina sola, dalla memoria. Non legge file: qualunque altro indirizzo e' un errore.
private final class PaginaChiusa: NSObject, WKURLSchemeHandler {
    let html: String
    init(_ h: String) { html = h }
    func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
        guard let u = t.request.url, u == LaboratorioBanco.indirizzo else { t.didFailWithError(URLError(.unsupportedURL)); return }
        let d = Data(html.utf8)
        t.didReceive(HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/html; charset=utf-8", "Content-Length": "\(d.count)", "Cache-Control": "no-store"])!)
        t.didReceive(d)
        t.didFinish()
    }
    func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
}

extension Laboratorio {
    /// Quello dell'app: il modello scelto dall'utente e la pagina chiusa. Il motore va passato da chi chiama (lo stesso degli agenti).
    @MainActor static func dellApp(_ motore: any LLMEngine) -> Laboratorio {
        Laboratorio(scrivi: { s, p, tetto in try await PassoAI.$tetto.withValue(tetto) { try await PassoAI.$lungo.withValue(true) { try await motore.complete(system: s, prompt: p) } } }, banco: LaboratorioBanco.shared)
    }
    /// Mette i fotogrammi dove li cerca la scena: il risultato va in `shot.media` (la scena ne mostra 6, uno dopo l'altro).
    @MainActor static func perLaScena(_ r: RisultatoLab, _ p: Programmino) throws -> [String] {
        try FileManager.default.createDirectory(at: MediaFiles.url("Esempi"), withIntermediateDirectories: true)
        let volta = UUID().uuidString.prefix(8)
        return try r.immagini.prefix(6).enumerated().compactMap { i, s in
            guard s.hasPrefix("data:image/jpeg;base64,"), let d = Data(base64Encoded: String(s.dropFirst(23))) else { return nil }
            let nome = "Esempi/lab-\(p.id.uuidString.prefix(8))-\(volta)-\(i).jpg"
            try d.write(to: MediaFiles.url(nome), options: .atomic)
            return nome
        }
    }
}
