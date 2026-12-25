import Combine
import SwiftUI
import WebKit

/// Il browser dell'AI: UNA sola pagina, quella che vedi nel pannello in cima alla chat. La freccia, l'elenco degli
/// elementi e i clic li fa browser-agent.js dentro la pagina; qui ci sono il caricamento, i blocchi e le domande.
/// Parte sempre senza accessi (dati non salvati). YouTube Studio, caricamenti, accessi Google e pagamenti non si aprono.
@MainActor
final class AgentBrowser: NSObject, ObservableObject {
    static let shared = AgentBrowser()

    /// La pagina mostrata: nil = pannello chiuso.
    @Published var url: URL?
    @Published var title = ""
    @Published var expanded = true
    @Published var fullScreen = false
    /// L'AI sta usando la pagina (bordo acceso e Stop sempre visibile).
    @Published private(set) var acting = false
    /// L'utente ha preso il controllo: la pagina risponde al tocco e l'AI e' ferma.
    @Published private(set) var userControl = false
    @Published private(set) var status = ""
    @Published private(set) var question: PilotQuestion?
    @Published var notice: String?

    let web: WKWebView
    private var job: Task<PilotResult, Never>?
    private var reading: Task<Void, Never>?
    private var answer: OneShot<Bool>?
    private var blockedSubmit: String?
    private var allowPostUntil = Date.distantPast
    private var loadFailed = false
    private var crashes = 0
    private var arrow = CGPoint(x: -1, y: -1)
    private var localHosts: Set<String> = []       // indirizzi di casa scritti dall'utente
    private var busyWatch: AnyCancellable?
    private var memoryWatch: AnyCancellable?

    private static let script: String? = Bundle.main.url(forResource: "browser-agent", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.mediaTypesRequiringUserActionForPlayback = .all
        cfg.allowsInlineMediaPlayback = true
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = false
        if let js = Self.script {
            cfg.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        }
        // una misura vera da subito: con .zero nessun elemento sarebbe "visibile"
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 480), configuration: cfg)
        super.init()
        cfg.userContentController.add(MessageRelay(self), contentWorld: .defaultClient, name: "cai")
        web.navigationDelegate = self
        web.uiDelegate = self
        web.isUserInteractionEnabled = false
        memoryWatch = NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .sink { [weak self] _ in
                Task { @MainActor in if let b = self, !b.acting, !b.userControl { b.close() } }
            }
    }

    // MARK: apertura e chiusura

    /// Mostra una pagina e la scorre fino in fondo con la freccia, come se la leggesse. Nessun clic.
    func show(_ u: URL) {
        guard job == nil else { return }
        if reading != nil { stop() }
        guard !NavPolicy.blocked(u), !NavPolicy.isLocal(u) else { return }   // si legge comunque con LinkReader; qui non si apre
        open(u)
        reading = Task { @MainActor [weak self] in
            guard let self else { return }
            let ok = await self.load(u)
            if Task.isCancelled { return }            // chi ha annullato ha gia' spento tutto
            guard ok else { self.reading = nil; return }
            self.acting = true
            await self.sync()
            for _ in 0..<10 {
                self.status = "leggo la pagina"
                let r = await self.act(PilotAction(azione: "scorri", dir: "giu"), confirmed: false, label: nil)
                if Task.isCancelled { return }
                if !r.ok { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
                if Task.isCancelled { return }
            }
            self.acting = false
            self.status = ""
            self.reading = nil
            await self.sync()
        }
    }

    /// Il mappamondo appena acceso: si apre subito una pagina di ricerca che l'utente puo' usare da solo.
    /// Se poi scrive un compito in chat, la guida passa all'AI.
    func openForUser(_ store: AppStore) {
        guard url == nil, job == nil, reading == nil, store.busy == nil, let u = URL(string: "https://duckduckgo.com/") else { return }
        open(u)
        giveToUser()
        chiudiSeRendering(store)
        web.load(URLRequest(url: u, timeoutInterval: 20))
    }

    /// Un rendering che parte ha bisogno di tutta la memoria: il browser si chiude.
    private func chiudiSeRendering(_ store: AppStore) {
        busyWatch = store.$busy.dropFirst().sink { [weak self] b in
            if b != nil { Task { @MainActor in self?.close() } }
        }
    }

    private func open(_ u: URL) {
        url = u
        title = u.host ?? u.absoluteString
        expanded = true
        notice = nil
        crashes = 0
        userControl = false
        web.isUserInteractionEnabled = false
        localHosts = []
    }

    /// Stop: vale subito, anche a meta' di una parola. Quello che non e' ancora partito non parte.
    func stop() {
        job?.cancel()
        reading?.cancel()
        reading = nil
        answer?.finish(.success(false))
        question = nil
        allowPostUntil = .distantPast
        web.stopLoading()
        web.callAsyncJavaScript("return window.__cai ? window.__cai.stop() : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
        acting = false
        status = ""
    }

    /// "Prendo io": l'AI si ferma e la pagina passa all'utente.
    func takeOver() {
        stop()
        giveToUser()
    }

    private func giveToUser() {
        userControl = true
        expanded = true
        web.isUserInteractionEnabled = true
    }

    func close() {
        stop()
        UserDefaults.standard.set(false, forKey: "browserMode")   // pannello chiuso = mappamondo spento
        userControl = false
        web.isUserInteractionEnabled = false
        fullScreen = false
        url = nil
        notice = nil
        web.load(URLRequest(url: URL(string: "about:blank")!))   // libera la memoria della pagina
    }

    // MARK: il compito

    /// Una sola navigazione alla volta. Durante un rendering o l'autopilota non parte (memoria).
    func run(task: String, said: String, start: URL, engine: any LLMEngine, store: AppStore) async -> PilotResult {
        guard Self.script != nil else {
            return PilotResult(outcome: .failed, text: "Browser non disponibile in questa installazione (manca browser-agent.js).", sources: [])
        }
        guard job == nil else { return PilotResult(outcome: .failed, text: "Sto gia' usando il browser.", sources: []) }
        if reading != nil { stop() }
        let keep = url != nil && web.url.map { NavPolicy.same($0.absoluteString, start.absoluteString) } == true
        if NavPolicy.blocked(start) { return PilotResult(outcome: .failed, text: BrowserPilot.blockedText, sources: []) }
        open(start)
        for a in BrowserIntent.addresses(in: said) where NavPolicy.isLocal(a) { localHosts.insert(a.host ?? "") }
        if !keep { web.stopLoading() }
        chiudiSeRendering(store)
        let user = Guide(browser: self, store: store)
        let pilot = BrowserPilot(browser: self, user: user) { system, prompt, tokens, temperature in
            try await EngineLimits.$maxTokens.withValue(tokens) {
                try await EngineLimits.$temperature.withValue(temperature) {
                    try await engine.complete(system: system, prompt: prompt)
                }
            }
        }
        acting = true
        let t = Task { @MainActor in
            await self.sync()
            return await pilot.run(task: task, said: said, start: start)
        }
        job = t
        let r = await t.value
        job = nil
        question = nil
        acting = false
        status = ""
        await sync()
        return r
    }

    /// Risponde alle domande del pilota nel pannello e scrive i passi nel registro (si vedono in chat).
    private final class Guide: PilotUser {
        let browser: AgentBrowser
        let store: AppStore
        init(browser: AgentBrowser, store: AppStore) { self.browser = browser; self.store = store }

        func progress(step: Int, of: Int, _ text: String) {
            guard browser.acting else { return }
            browser.status = step > 0 ? "passo \(step)/\(of) · \(text)" : text
            store.log("Browser", text)
        }
        func ask(_ q: PilotQuestion) async -> Bool {
            store.log("Browser", "aspetto te: \(q.title)")
            return await browser.ask(q)
        }
    }

    private func ask(_ q: PilotQuestion) async -> Bool {
        guard acting else { return false }
        let once = OneShot<Bool>()
        answer = once
        expanded = true
        question = q
        // nessuna risposta = no
        let yes = (try? await once.value(timeout: q.kind == .secret ? 300 : 120)) ?? false
        if question?.id == q.id { question = nil }
        if q.kind == .secret, userControl, acting {
            userControl = false
            web.isUserInteractionEnabled = false
            await sync()
        }
        return yes
    }

    func reply(_ q: PilotQuestion, yes: Bool) {
        guard question?.id == q.id else { return }
        question = nil
        answer?.finish(.success(yes))
    }

    /// Campo riservato: l'utente lo compila da solo, mentre il compito aspetta.
    func fillYourself(_ q: PilotQuestion) {
        guard question?.id == q.id, acting else { return }
        giveToUser()
        web.callAsyncJavaScript("return window.__cai ? window.__cai.setActing(false) : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
    }

    // MARK: JavaScript

    private func js(_ body: String, _ args: [String: Any] = [:], timeout: Double = 10) async -> String? {
        let once = OneShot<String?>()
        web.callAsyncJavaScript("if (!window.__cai) return null; " + body, arguments: args, in: nil, in: .defaultClient) { r in
            once.finish(.success((try? r.get()) as? String))
        }
        return (try? await once.value(timeout: timeout)) ?? nil
    }

    private func decode<T: Decodable>(_ type: T.Type, _ s: String?) -> T? {
        s.flatMap { try? JSONDecoder().decode(T.self, from: Data($0.utf8)) }
    }

    /// Dice alla pagina chi guida adesso (guardia sugli invii, freccia, avviso).
    private func sync() async {
        _ = await js("window.__cai.setActing(on, x, y); return 'ok'", ["on": acting && !userControl, "x": Double(arrow.x), "y": Double(arrow.y)], timeout: 2)
    }
}

// MARK: - Quello che chiede il pilota

extension AgentBrowser: PilotBrowser {
    var currentURL: URL? { web.url }

    func load(_ u: URL) async -> Bool {
        guard permitted(u) else { return false }
        loadFailed = false
        web.load(URLRequest(url: Self.secure(u), timeoutInterval: 20))
        await settle()
        return !loadFailed && web.url != nil && web.url?.absoluteString != "about:blank"
    }

    func goBack() async -> Bool {
        guard web.canGoBack, let u = web.backForwardList.backItem?.url, u.absoluteString != "about:blank", permitted(u) else { return false }
        web.goBack()
        await settle()
        return true
    }

    func snapshot(task: String) async -> PageSnap? {
        for i in 0..<3 {
            if Task.isCancelled { return nil }
            if acting, let s = decode(PageSnap.self, await js("window.__cai.setActing(true, x, y); return JSON.stringify(window.__cai.snapshot({maxEls: 40, maxText: 1200, task: task}))",
                                                              ["task": task, "x": Double(arrow.x), "y": Double(arrow.y)])) {
                if !s.title.isEmpty { title = s.title }
                if !s.els.isEmpty || !s.text.isEmpty || i == 2 { return s }
            }
            try? await Task.sleep(nanoseconds: 800_000_000)   // pagina ancora vuota: un attimo in piu'
        }
        return nil
    }

    func act(_ a: PilotAction, confirmed: Bool, label: String?) async -> ActResult {
        guard acting, !userControl else { return ActResult(ok: false, err: "fermato") }
        var args: [String: Any] = ["azione": a.azione, "invio": a.invio, "confermato": confirmed]
        if let v = a.id { args["id"] = v }
        if let v = a.testo { args["testo"] = v }
        if let v = a.dir { args["dir"] = v }
        if confirmed, let label { args["etichetta"] = label }
        if confirmed { allowPostUntil = Date().addingTimeInterval(8) }   // la freccia ci mette un po' ad arrivare
        let out = await js("const r = await window.__cai.act(a); r.pos = window.__cai.where(); return JSON.stringify(r)", ["a": args], timeout: 20)
        struct Pos: Decodable { struct P: Decodable { let x: Double; let y: Double }; let pos: P }
        if let p = decode(Pos.self, out)?.pos { arrow = CGPoint(x: p.x, y: p.y) }
        let r = decode(ActResult.self, out) ?? ActResult(ok: false, err: "la pagina non risponde")
        if !r.ok { allowPostUntil = .distantPast }
        return r
    }

    func fullText(_ n: Int) async -> String { await js("return window.__cai.fullText(n)", ["n": n]) ?? "" }

    /// Aspetta che la pagina si fermi: prima il caricamento (se parte), poi il contenuto che si muove. Massimo ~16 s.
    func settle() async {
        try? await Task.sleep(nanoseconds: 350_000_000)
        let end = Date().addingTimeInterval(12)
        while web.isLoading, Date() < end, !Task.isCancelled { try? await Task.sleep(nanoseconds: 100_000_000) }
        if Task.isCancelled { return }
        _ = await js("await window.__cai.idle(400, 3500); return 'ok'", timeout: 5)
        await sync()
    }

    func takeBlocked() -> String? {
        defer { blockedSubmit = nil }
        return blockedSubmit
    }

    // MARK: permessi

    private func permitted(_ u: URL) -> Bool {
        !NavPolicy.blocked(u) && (!NavPolicy.isLocal(u) || localHosts.contains(u.host ?? ""))
    }

    /// iOS non apre http in chiaro fuori dalla rete di casa: si prova con https.
    private static func secure(_ u: URL) -> URL {
        guard u.scheme?.lowercased() == "http", !NavPolicy.isLocal(u), var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { return u }
        c.scheme = "https"
        if c.port == 80 { c.port = nil }
        return c.url ?? u
    }

    fileprivate func received(_ body: Any) {
        guard let m = body as? [String: Any], let kind = m["kind"] as? String else { return }
        switch kind {
        case "ready":   // pagina nuova: la guardia parte accesa, qui si dice chi guida
            Task { await sync() }
        case "submitBlocked":
            if acting { blockedSubmit = (m["action"] as? String) ?? "" }
        default: break
        }
    }
}

// MARK: - Navigazione: qui si decide davvero dove si va

extension AgentBrowser: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        guard let u = action.request.url else { decisionHandler(.cancel); return }
        let main = action.targetFrame?.isMainFrame ?? true
        let scheme = u.scheme?.lowercased() ?? ""
        if ["about", "blob", "data"].contains(scheme) {
            decisionHandler(u.absoluteString == "about:blank" || !main ? .allow : .cancel); return
        }
        if action.shouldPerformDownload { notice = "I file non si scaricano da qui."; decisionHandler(.cancel); return }
        guard permitted(u) else {
            if main { loadFailed = true; notice = scheme.hasPrefix("http") ? BrowserPilot.blockedText : "Questo link apre un'altra app: non lo seguo." }
            decisionHandler(.cancel); return
        }
        // un invio (POST) mentre guida l'AI passa solo se l'utente ha appena confermato, e una volta sola
        if acting, !userControl, (action.request.httpMethod ?? "GET").uppercased() != "GET" {
            if Date() < allowPostUntil {
                if main { allowPostUntil = .distantPast }
            } else {
                if main { blockedSubmit = u.absoluteString }
                decisionHandler(.cancel); return
            }
        }
        if main, scheme == "http", !NavPolicy.isLocal(u), (action.request.httpMethod ?? "GET") == "GET" {
            decisionHandler(.cancel)
            webView.load(URLRequest(url: Self.secure(u), timeoutInterval: 20))
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
        if !response.canShowMIMEType, response.isForMainFrame { notice = "I file non si scaricano da qui." }
        decisionHandler(response.canShowMIMEType ? .allow : .cancel)
    }

    /// Le finestre nuove si aprono in questa stessa pagina, con gli stessi controlli. Avvisi e conferme del sito:
    /// senza un metodo qui WebKit li chiude da solo rispondendo "annulla", che e' quello che vogliamo.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = action.request.url, (action.request.httpMethod ?? "GET") == "GET", permitted(u) { webView.load(URLRequest(url: Self.secure(u), timeoutInterval: 20)) }
        return nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard url != nil, let u = webView.url, u.absoluteString != "about:blank" else { return }
        url = u
        title = u.host ?? u.absoluteString
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if url != nil, let t = webView.title, !t.isEmpty { title = t }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }

    private func failed(_ error: Error) {
        let e = error as NSError
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && e.code == 102) { return }  // fermata da noi o sostituita
        loadFailed = true
        notice = "La pagina non si apre: \(e.localizedDescription)"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard url != nil else { return }
        crashes += 1
        AppStore.diary("Browser: iOS ha chiuso la pagina (memoria), volta \(crashes)")
        if crashes == 1 { webView.reload() } else { stop(); notice = "La pagina e' troppo pesante per la memoria del telefono: mi fermo." }
    }
}

/// WKUserContentController tiene stretto chi ascolta: questo passaggio evita che il browser non si liberi mai.
private final class MessageRelay: NSObject, WKScriptMessageHandler {
    weak var browser: AgentBrowser?
    init(_ b: AgentBrowser) { browser = b }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) { browser?.received(message.body) }
}

// MARK: - La chat

extension ChatStore {
    /// Il compito va al browser? (chiamata da `send` prima della lettura dei link)
    static func isBrowserTask(_ text: String) -> Bool {
        BrowserIntent.wants(text, mode: UserDefaults.standard.bool(forKey: "browserMode"), quick: ChatBrain.quickIntent(text)?.name)
    }

    /// Usa il browser e scrive in chat cosa ha trovato, con le fonti. Restituisce le pagine lette ("fai un video su questo").
    /// `said`: le parole dell'utente, se `task` l'ha riscritto il modello; `hint`: un sito proposto dal modello (si usa solo la home).
    func browse(_ task: String, said: String? = nil, hint: String? = nil, store: AppStore) async -> [LinkReader.Page] {
        func say(_ t: String) { messages.append(ChatMessage(fromUser: false, text: t)); save() }
        // tra un giro e l'altro dell'autopilota (busy vuoto) il browser si puo' usare
        if let b = store.busy { say("Sto lavorando (\(b)): il browser lo apro quando ho finito."); return [] }
        guard let engine = store.engine else { say("Per usare il browser serve il modello AI: scaricalo in Impostazioni."); return [] }
        let browser = AgentBrowser.shared
        let said = said ?? task
        var start = BrowserIntent.start(said, open: browser.url == nil ? nil : browser.web.url)
        if NavPolicy.isSearchHost(start) {   // l'utente non ha scritto un indirizzo
            let site = hint.flatMap { BrowserIntent.addresses(in: $0).first?.host }.flatMap { URL(string: "https://\($0)/") }
            start = site.flatMap { NavPolicy.isLocal($0) || NavPolicy.blocked($0) ? nil : $0 } ?? NavPolicy.searchURL(BrowserIntent.query(task))
        }
        let r = await browser.run(task: task, said: said, start: start, engine: engine, store: store)
        var text = r.text
        if !r.sources.isEmpty {
            text += "\n\n**Fonti**\n" + r.sources.enumerated().map { i, s in "[\(i + 1)] [\(Self.linkText(s.title))](\(Self.linkTarget(s.url)))" }.joined(separator: "\n")
        }
        say(text)
        return r.sources.map { LinkReader.Page(url: $0.url, title: $0.title, text: $0.text, isVideo: false) }
    }

    /// Il titolo lo scrive il sito: niente segni che cambierebbero il link.
    private static func linkText(_ s: String) -> String { String(s.filter { !"[]()`*_\\<>\n".contains($0) }.prefix(90)) }
    private static func linkTarget(_ u: URL) -> String {
        u.absoluteString.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
    }
}
