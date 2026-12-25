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
    /// La chat che sta usando questa pagina (la imposta la chat): serve a riaprirla quando si tocca il browser.
    @Published var conversazione: UUID?
    /// Un compito e' in corso (anche in pausa, mentre guidi tu): quello che scrivi in chat arriva con `istruzione`.
    @Published private(set) var inCompito = false
    @Published private(set) var carica = false
    @Published private(set) var puoIndietro = false
    @Published private(set) var puoAvanti = false
    /// Una pagina che non si e' aperta, o messa via per liberare memoria: "ricarica" la riapre.
    @Published private(set) var daRiaprire: URL?

    let web: WKWebView
    private var job: Task<PilotResult, Never>?
    private var reading: Task<Void, Never>?
    private var answer: OneShot<Bool>?
    private var blockedSubmit: String?
    private var allowPostUntil = Date.distantPast
    private var pilota: BrowserPilot?
    private var guida: Task<Void, Never>?          // caricamento chiesto dall'utente dalla barra
    private var richiesta: URL?                     // l'indirizzo che l'utente ha appena chiesto e che sta arrivando
    private var ultimo: (task: String, said: String)?   // per "continua"
    private var ultima: URL?                       // pagina da ritrovare se il browser si chiude per un rendering
    private var sua = false                        // su questa pagina ci e' arrivato l'utente navigando
    private var usataIl = Date()
    private var loadFailed = false
    private var codice = 0                         // ultimo errore di rete o risposta del sito (0 = bene)
    private var arrivi = 0                         // pagine davvero arrivate: dice se un caricamento e' riuscito
    private var caricamento = 0                    // numero del caricamento in corso, 0 = nessuno
    private var ripetute = 0
    private var metodo = "GET"
    private var crashes = 0
    private var arrow = CGPoint(x: -1, y: -1)
    private var localHosts: Set<String> = []       // indirizzi di casa scritti dall'utente
    private var busyWatch: AnyCancellable?
    private var memoryWatch: AnyCancellable?
    private var statoWatch: Set<AnyCancellable> = []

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
                Task { @MainActor in self?.alleggerisci() }
            }
        let aggiorna: () -> Void = { [weak self] in Task { @MainActor in self?.aggiornaBarra() } }
        web.publisher(for: \.isLoading).sink { _ in aggiorna() }.store(in: &statoWatch)
        web.publisher(for: \.canGoBack).sink { _ in aggiorna() }.store(in: &statoWatch)
        web.publisher(for: \.canGoForward).sink { _ in aggiorna() }.store(in: &statoWatch)
        web.publisher(for: \.url).sink { _ in aggiorna() }.store(in: &statoWatch)
    }

    private func aggiornaBarra() {
        carica = web.isLoading
        puoIndietro = web.canGoBack && web.backForwardList.backItem?.url.absoluteString != "about:blank"
        puoAvanti = web.canGoForward && web.backForwardList.forwardItem?.url.absoluteString != "about:blank"
        // i siti fatti a "pagina unica" cambiano indirizzo senza ricaricare
        if url != nil, let u = web.url, u.absoluteString != "about:blank", !web.isLoading, u != url { url = u }
    }

    /// Poca memoria: una pagina ferma da un po' (di piu' se la stai guardando) si mette via, ma l'indirizzo resta e "ricarica" la riapre.
    private func alleggerisci() {
        guard url != nil, !acting, guida == nil, Date().timeIntervalSince(usataIl) > (expanded ? 300 : 60) else { return }
        daRiaprire = pagina ?? daRiaprire
        web.load(URLRequest(url: URL(string: "about:blank")!))
        notice = "Ho messo via la pagina per liberare memoria: tocca Ricarica per riaprirla."
    }

    /// La pagina vera che si vede adesso.
    private var pagina: URL? {
        guard url != nil, let u = web.url, u.absoluteString != "about:blank", !u.absoluteString.isEmpty else { return nil }
        return u
    }

    /// La pagina su cui lavorare: quella che si vede, o quella da riaprire. nil = browser chiuso.
    var paginaAperta: URL? { url == nil ? nil : (richiesta ?? pagina ?? daRiaprire) }
    /// La pagina attuale non e' (solo) una ricerca vuota: "riassumi", "trova il prezzo qui" parlano di lei.
    var haPagina: Bool { paginaAperta.map { !NavPolicy.isSearchHost($0) || ($0.query ?? "").contains("q=") } ?? false }

    /// Su questa pagina ci sei arrivato tu.
    var navigataDaTe: Bool { sua }

    /// Il testo della pagina che hai davanti ("fai un video su questa pagina").
    func leggiAperta() async -> LinkReader.Page? {
        guard job == nil, haPagina, let u = pagina, let t = await js("return window.__cai.fullText(5000)"), t.count > 80 else { return nil }
        return LinkReader.Page(url: u, title: title, text: t, isVideo: false)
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
            guard ok else { self.reading = nil; self.lascia(); return }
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
            self.lascia()
            await self.sync()
        }
    }

    /// Il mappamondo appena acceso: si apre subito una pagina che l'utente puo' usare da solo (l'ultima, se il browser
    /// si era chiuso per un rendering). Se poi scrive un compito in chat, l'AI prosegue da quella pagina.
    func openForUser(_ store: AppStore) {
        guard store.busy == nil, job == nil else { return }
        chiudiSeRendering(store)
        if url != nil { if reading == nil { giveToUser() }; expanded = true; return }
        let u = ultima ?? URL(string: "https://duckduckgo.com/")!
        ultima = nil
        open(u)
        giveToUser()
        vai(u)
        sua = false
    }

    // MARK: la barra, quando guida l'utente

    /// Indirizzo o ricerca scritti nella barra.
    func vai(_ testo: String) {
        guard let u = BrowserBarra.risolvi(testo) else { return }
        guard !NavPolicy.blocked(u) else { notice = BrowserPilot.blockedText; return }
        if NavPolicy.isLocal(u) { localHosts.insert(u.host ?? "") }   // l'ha scritto lui
        vai(u)
    }

    private func vai(_ u: URL) {
        guard !acting || userControl else { return }
        guida?.cancel()
        notice = nil
        sua = true
        if url == nil { url = u }
        richiesta = u
        guida = Task { @MainActor [weak self] in
            _ = await self?.load(u)
            if !Task.isCancelled { self?.guida = nil; self?.richiesta = nil }
        }
    }

    private func fermaGuida() { guida?.cancel(); guida = nil; richiesta = nil }

    func indietro() { if puoIndietro { notice = nil; sua = true; web.goBack() } }
    func avanti() { if puoAvanti { notice = nil; sua = true; web.goForward() } }
    func ricarica() {
        if carica { fermaGuida(); web.stopLoading(); return }
        notice = nil
        if let u = daRiaprire ?? (pagina == nil ? url : nil) { let era = sua; vai(u); sua = era } else { web.reload() }
    }

    /// Un rendering che parte ha bisogno di tutta la memoria: il browser si chiude.
    private func chiudiSeRendering(_ store: AppStore) {
        busyWatch = store.$busy.dropFirst().sink { [weak self] b in
            if b != nil { Task { @MainActor in
                guard let self, let u = self.paginaAperta else { self?.close(); return }
                self.close()
                self.ultima = u      // al prossimo tocco sul mappamondo si riparte da qui
            } }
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
        daRiaprire = nil
        sua = false
        usataIl = Date()
    }

    /// Stop: vale subito, anche a meta' di una parola. Quello che non e' ancora partito non parte.
    func stop() {
        job?.cancel()
        fermaGuida()
        reading?.cancel()
        reading = nil
        answer?.finish(.success(false))
        question = nil
        allowPostUntil = .distantPast
        web.stopLoading()
        web.callAsyncJavaScript("return window.__cai ? window.__cai.stop() : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
        acting = false
        status = ""
        if url != nil { lascia() }
    }

    /// "Prendo io": la pagina passa all'utente cosi' com'e'. Se c'e' un compito resta in pausa e riprende con `guidaAI`.
    func takeOver() {
        guard inCompito, acting else { stop(); giveToUser(); return }
        status = "in pausa: guidi tu"
        allowPostUntil = .distantPast
        giveToUser()
        web.callAsyncJavaScript("return window.__cai ? window.__cai.stop() : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
        if question != nil { question = nil; answer?.finish(.success(false)) }   // la domanda cade: non si fa niente
    }

    /// "Guida l'AI": riprende il compito dalla pagina com'e' adesso, senza ricaricarla.
    func guidaAI() {
        guard inCompito, acting, userControl, question == nil else { return }
        web.endEditing(true)
        userControl = false
        web.isUserInteractionEnabled = false
        notice = nil
        status = "riprendo da qui"
        Task { await sync() }
    }

    /// Un messaggio scritto in chat mentre l'AI lavora nel browser. true = preso (lo legge al passo dopo, o ha fermato tutto);
    /// false = non riguarda il browser, ci pensa la chat. Sono parole dell'utente: quelle delle pagine non passano mai di qui.
    @discardableResult
    func istruzione(_ testo: String) -> Bool {
        let che = BrowserIstruzione.leggi(testo)
        if che == .ferma, acting || inCompito { stop(); return true }
        guard inCompito, acting, let pilota else { return false }
        if let q = question {
            if che == .no { reply(q, yes: false); return true }
            // per le azioni delicate serve il tocco: un "si'" scritto puo' riferirsi ad altro
            if che == .si { notice = q.kind == .action ? "Per dare il permesso tocca \"Conferma\" qui sopra." : "Quando hai finito tocca \"Ho finito, continua\"."; return true }
        }
        // un lavoro dell'app ("fai uno Short") non e' un passo del browser
        if let q = ChatBrain.quickIntent(testo)?.name, q.hasPrefix("crea_") || ["autopilota", "addestra"].contains(q) { return false }
        if case .altro(let t) = che { guard pilota.istruzione(t) else { return false } }
        if let q = question { reply(q, yes: false) }     // la domanda di prima non vale piu'
        guidaAI()
        return true
    }

    /// Finito il lavoro la pagina torna all'utente, senza aprire il pannello se l'aveva ridotto.
    private func lascia() {
        userControl = true
        web.isUserInteractionEnabled = true
        usataIl = Date()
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
        daRiaprire = nil
        conversazione = nil
        ultimo = nil
        ultima = nil
        sua = false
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
        fermaGuida()
        if NavPolicy.blocked(start) { return PilotResult(outcome: .failed, text: BrowserPilot.blockedText, sources: []) }
        let keep = pagina.map { NavPolicy.same($0.absoluteString, start.absoluteString) } == true
        // "continua": lo stesso compito di prima, con le stesse parole dell'utente; se non c'era, si guarda cosa c'e' qui
        let riprende = BrowserIntent.continua(said)
        let compito = riprende ? (keep ? ultimo?.task : nil) ?? "lavoraci" : task
        let parole = riprende ? (keep ? ultimo.map { $0.said + "\n" + said } : nil) ?? "lavoraci" : said
        ultimo = (compito, parole)
        // stessa pagina: resta com'e', con il suo titolo e il permesso dato all'indirizzo di casa scritto nella barra
        let casa = NavPolicy.isLocal(start) ? localHosts : [], era = keep && sua, nome = title
        open(start)
        localHosts = casa
        sua = era
        if keep { title = nome; web.endEditing(true) }
        if !keep || codice < 0 { codice = 0 }   // un vecchio errore di rete non riguarda la pagina che si vede
        for a in BrowserIntent.addresses(in: parole) where NavPolicy.isLocal(a) { localHosts.insert(a.host ?? "") }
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
        inCompito = true
        pilota = pilot
        let t = Task { @MainActor in
            await self.sync()
            if keep, self.web.isLoading { await self.settle() }   // l'aveva appena aperta l'utente
            return await pilot.run(task: compito, said: parole, start: start)
        }
        job = t
        let r = await t.value
        job = nil
        pilota = nil
        inCompito = false
        question = nil
        acting = false
        status = ""
        if url != nil { lascia() }
        await sync()
        return r
    }

    /// Risponde alle domande del pilota nel pannello e scrive i passi nel registro (si vedono in chat).
    private final class Guide: PilotUser {
        let browser: AgentBrowser
        let store: AppStore
        init(browser: AgentBrowser, store: AppStore) { self.browser = browser; self.store = store }

        func progress(step: Int, of: Int, _ text: String) {
            guard browser.acting, !browser.userControl else { return }
            browser.status = step > 0 ? "passo \(step)/\(of) · \(text)" : text
            store.log("Browser", text)
        }
        func ask(_ q: PilotQuestion) async -> Bool {
            store.log("Browser", "aspetto te: \(q.title)")
            return await browser.ask(q)
        }
    }

    private func ask(_ q: PilotQuestion) async -> Bool {
        guard acting, !userControl else { return false }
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

    var guidaUtente: Bool { userControl && acting }
    var interruzioni: Int { PrimoPiano.uscite }
    var problema: String? { codice == 0 ? nil : BrowserErrori.testo(codice: codice, sito: (daRiaprire ?? web.url)?.host ?? "") }

    /// Aspetta che l'utente ridia la guida (al massimo 10 minuti) e che l'app sia davanti.
    func turno() async {
        var fine = Date().addingTimeInterval(600)
        while !Task.isCancelled, guidaUtente || !PrimoPiano.davanti {
            if !PrimoPiano.davanti { fine = Date().addingTimeInterval(600) }
            if Date() > fine { stop(); notice = "Ti ho aspettato 10 minuti e poi mi sono fermata. Scrivi \"continua\" per riprendere da qui."; return }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    /// Carica una pagina; se la rete fa i capricci riprova da sola, se non c'e' verso dice perche'.
    func load(_ u: URL) async -> Bool {
        if Task.isCancelled { return false }
        guard permitted(u) else { codice = 0; notice = BrowserPilot.blockedText; return false }
        let u = Self.secure(u)
        usataIl = Date()
        let mio = arrivi &* 1000 &+ Int.random(in: 1...999)
        caricamento = mio
        defer { if caricamento == mio { caricamento = 0 } }   // se ne e' partito un altro, il segno e' suo
        // solo un punto diverso della stessa pagina: non arriva niente di nuovo dalla rete
        if u.fragment != nil, let p = pagina, NavPolicy.same(p.absoluteString, u.absoluteString) {
            web.load(URLRequest(url: u)); await settle(); return true
        }
        var tentativo = 1
        while true {
            loadFailed = false
            codice = 0
            let prima = arrivi, scade = Date().addingTimeInterval(21)
            web.load(URLRequest(url: u, timeoutInterval: 20))
            await settle()
            while arrivi == prima, !loadFailed, Date() < scade, !Task.isCancelled { try? await Task.sleep(nanoseconds: 150_000_000) }
            if Task.isCancelled { return false }
            if arrivi == prima, !loadFailed { web.stopLoading(); loadFailed = true; codice = BrowserErrori.scaduto }
            guard let s = codice == 0 ? nil : BrowserErrori.attesa(codice: codice, tentativo: tentativo) else { break }
            tentativo += 1
            if acting { status = "la pagina non si apre: riprovo" } else { notice = "La pagina non si apre: riprovo…" }
            try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
            if Task.isCancelled { return false }
        }
        if loadFailed {
            if codice != 0 { daRiaprire = u; notice = BrowserErrori.testo(codice: codice, sito: u.host ?? "") }
            return false
        }
        daRiaprire = nil
        notice = codice == 0 ? nil : BrowserErrori.testo(codice: codice, sito: u.host ?? "")
        return pagina != nil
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
            if userControl { return nil }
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
            let ok = u.absoluteString == "about:blank" || !main
            if !ok { loadFailed = true; codice = 0 }
            decisionHandler(ok ? .allow : .cancel); return
        }
        if action.shouldPerformDownload { if main { loadFailed = true; codice = 0 }; notice = "I file non si scaricano da qui."; decisionHandler(.cancel); return }
        guard permitted(u) else {
            if main { loadFailed = true; codice = 0; notice = scheme.hasPrefix("http") ? BrowserPilot.blockedText : "Questo link apre un'altra app: non lo seguo." }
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
        if main {
            metodo = (action.request.httpMethod ?? "GET").uppercased()
            if userControl, [.linkActivated, .formSubmitted].contains(action.navigationType) { sua = true; usataIl = Date(); notice = nil; ripetute = 0 }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame {
            if !response.canShowMIMEType { loadFailed = true; codice = 0; notice = "I file non si scaricano da qui." }
            let stato = (response.response as? HTTPURLResponse)?.statusCode ?? 200
            codice = response.canShowMIMEType && stato >= 400 ? stato : 0
        }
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
        arrivi += 1
        loadFailed = false
        ripetute = 0
        url = u
        title = u.host ?? u.absoluteString
        daRiaprire = nil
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
        codice = e.code
        guard caricamento == 0 else { return }     // riprova e avvisa `load`
        let u = (e.userInfo[NSURLErrorFailingURLErrorKey] as? URL) ?? url
        // un link toccato dall'utente: si riprova da soli, ma un modulo inviato non si rimanda mai due volte
        if userControl, !acting, metodo == "GET", let u, permitted(u), let s = BrowserErrori.attesa(codice: e.code, tentativo: ripetute + 1) {
            ripetute += 1
            notice = "La pagina non si apre: riprovo…"
            guida?.cancel()
            guida = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
                if Task.isCancelled { return }
                self?.guida = nil
                self?.web.load(URLRequest(url: u, timeoutInterval: 20))
            }
            return
        }
        ripetute = 0
        if metodo == "GET" { daRiaprire = u }
        notice = BrowserErrori.testo(codice: e.code, sito: u?.host ?? "")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard url != nil else { return }
        crashes += 1
        if crashes > 1 { daRiaprire = web.url ?? url }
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
    /// La pagina aperta e' di questa conversazione (o di nessuna): "riassumi" detto altrove non parla di lei.
    static var paginaMia: Bool { AgentBrowser.shared.conversazione.map { $0 == (ContestoChat.conversazione ?? Conversazione.generale) } ?? true }
    /// Il compito va al browser? (chiamata da `elabora` prima della lettura dei link)
    static func isBrowserTask(_ text: String) -> Bool {
        BrowserIntent.wants(text, mode: UserDefaults.standard.bool(forKey: "browserMode"), quick: ChatBrain.quickIntent(text)?.name,
                            aperta: AgentBrowser.shared.haPagina && paginaMia)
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
        let aperta = browser.paginaAperta
        var start = BrowserIntent.start(said, open: aperta, sua: browser.navigataDaTe)
        if NavPolicy.isSearchHost(start), start != aperta {   // l'utente non ha scritto un indirizzo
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
