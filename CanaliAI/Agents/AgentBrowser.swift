import Combine
import SwiftUI
import Vision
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
    /// In pausa: chi guida e se (e fra quanto) l'AI riparte da sola.
    @Published private(set) var fasePausa = PausaAI.Fase.guidaAI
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
    private var pausa = PausaAI()                  // le regole della ripartenza: vedi BrowserPausa
    private var guardia: Task<Void, Never>?        // conta il silenzio mentre guida l'utente
    private var volte = 0                          // quante volte l'utente ha preso la guida
    private var fattoDaUtente: [String] = []       // cosa ha fatto intanto, da dire al modello
    private var primaDellaPausa: URL?
    private var coda = CodaAI()                    // quello che un clic dell'AI fa partire in ritardo: vedi BrowserPausa
    private var conDisegno = false                 // takeSnapshot ha dato nero: si prova drawHierarchy
    private var riquadroVideo: CGRect?             // dov'e' il video nella pagina vera di YouTube
    private var dito = false                       // un dito e' sullo schermo
    private var tastiera = false
    private var barraInUso = false
    private var lettoreDi: URL?                    // si sta guardando questo video nel lettore ufficiale (la pagina e' nostra)
    private var provvisoria = false                // una pagina nuova e' stata chiesta ma non e' ancora arrivata
    private var busyWatch: AnyCancellable?
    private var memoryWatch: AnyCancellable?
    private var statoWatch: Set<AnyCancellable> = []

    private static let script: String? = Bundle.main.url(forResource: "browser-agent", withExtension: "js")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        // come Safari: un video muto puo' partire, l'audio lo accende solo un dito. Con .all non partiva nemmeno il lettore ufficiale muto,
        // e un tocco fatto dal JavaScript per iOS non conta.
        cfg.mediaTypesRequiringUserActionForPlayback = .audio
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
        for (nome, aperta) in [(UIResponder.keyboardWillShowNotification, true), (UIResponder.keyboardWillHideNotification, false)] {
            NotificationCenter.default.publisher(for: nome).sink { [weak self] _ in Task { @MainActor in self?.tastiera = aperta; self?.toccoUtente() } }.store(in: &statoWatch)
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
        if url != nil, let u = web.url, u.absoluteString != "about:blank", !web.isLoading, lettoreDi == nil, u != url { url = u }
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
        return lettoreDi ?? u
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
        barraToccata()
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

    func indietro() { barraToccata(); if puoIndietro { notice = nil; sua = true; web.goBack() } }
    func avanti() { barraToccata(); if puoAvanti { notice = nil; sua = true; web.goForward() } }
    func ricarica() {
        barraToccata()
        if carica { fermaGuida(); web.stopLoading(); return }
        notice = nil
        if let u = lettoreDi { let era = sua; vai(u); sua = era; return }   // la nostra pagina non sta su nessun sito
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
        lettoreDi = nil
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
        fineGuardia()
        fermaGuida()
        reading?.cancel()
        reading = nil
        answer?.finish(.success(false))
        question = nil
        allowPostUntil = .distantPast
        coda.ferma()
        web.stopLoading()
        if lettoreDi != nil { web.evaluateJavaScript("window.__lettore && window.__lettore.pausa()", completionHandler: nil) }
        web.callAsyncJavaScript("return window.__cai ? window.__cai.stop() : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
        acting = false
        status = ""
        if url != nil { lascia() }
    }

    /// L'utente prende la guida (tocco, barra o "Prendo io"): la pagina passa a lui cosi' com'e', la freccia resta ferma dov'era.
    /// Se c'e' un compito resta in pausa: riprende da solo dopo un po' che non si tocca niente, o con "Riprendi".
    func takeOver() {
        guard inCompito, acting else { stop(); giveToUser(); return }
        guard !userControl else { toccoUtente(); return }
        volte += 1
        primaDellaPausa = pagina
        fattoDaUtente = []
        status = "in pausa: guidi tu"
        allowPostUntil = .distantPast
        blockedSubmit = nil
        userControl = true                    // da qui nessuna azione dell'AI parte piu' (vedi `act`)
        coda.ferma()                          // e quello che i suoi clic fanno partire in ritardo non passa
        web.callAsyncJavaScript("return window.__cai ? window.__cai.pausa() : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
        web.scrollView.setContentOffset(web.scrollView.contentOffset, animated: false)   // lo scorrimento dolce si ferma li'
        // il clic aveva gia' chiesto un'altra pagina: non deve cambiare sotto le dita (un modulo gia' partito invece si lascia finire)
        if provvisoria, metodo == "GET", let qui = web.backForwardList.currentItem, qui.url.absoluteString != "about:blank" { web.stopLoading() }
        pausa.prendi(Self.ora)
        giveToUser()
        if question != nil { question = nil; answer?.finish(.success(false)) }   // la domanda cade: non si fa niente
    }

    // MARK: tocchi dell'utente

    /// Un tocco sulla pagina mentre guida l'AI (la pagina in quel momento non riceve tocchi: qui arrivano solo dita vere).
    /// Con una domanda aperta la freccia e' gia' ferma: si puo' scorrere per guardare, ma si risponde li' o con "Prendo io".
    func toccoPagina() {
        guard acting, !userControl else { return }
        if let q = question {
            if q.kind == .secret { fillYourself(q) }
            return
        }
        takeOver()
    }

    /// Mentre guida l'AI lo scorrimento del primo tocco lo porta avanti il pannello: cosi' chi scorre non deve ripetere.
    func scorri(di dy: CGFloat, animato: Bool = false) {
        let s = web.scrollView, alto = -s.adjustedContentInset.top
        let basso = max(alto, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: min(basso, max(alto, s.contentOffset.y + dy))), animated: animato)
    }

    /// Qualunque dito sullo schermo dell'app (lo dice SensoreTocchi): mentre guida l'utente il silenzio ricomincia.
    func ditoSulloSchermo(_ giu: Bool) { dito = giu; toccoUtente() }

    /// La barra dell'indirizzo e' stata toccata (o lasciata).
    func usaBarra(_ si: Bool) {
        barraInUso = si
        if si { barraToccata() } else { toccoUtente() }
    }
    private func barraToccata() { if acting, !userControl { takeOver() } else { toccoUtente() } }

    private func toccoUtente() {
        guard guidaUtente, inCompito else { return }
        pausa.tocco(Self.ora)
        mostraFase()
    }

    // MARK: quando l'AI riparte da sola

    /// Secondi senza tocchi prima di ripartire; 0 = mai da sola.
    static var attesaSalvata: Int { UserDefaults.standard.object(forKey: "browserRiparti") as? Int ?? PausaAI.serie }
    private static var ora: Double { ProcessInfo.processInfo.systemUptime }

    /// "Aspetta" sul conto alla rovescia: resta tutto fermo finche' non tocchi Riprendi.
    func aspettami() { pausa.ferma(); mostraFase() }

    private func mostraFase() { if fasePausa != pausa.fase { fasePausa = pausa.fase } }

    private func avviaGuardia() {
        guardia?.cancel()
        guardia = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.guidaUtente, self.inCompito {
                let p = await self.statoPagina()
                guard !Task.isCancelled, self.guidaUtente, self.inCompito else { return }
                self.pausa.attesa = PausaAI.attesa(salvata: Self.attesaSalvata)
                let esito = self.pausa.passo(Self.ora, self.mondo(p))
                self.mostraFase()
                switch esito {
                case .riparti: self.riprendi(daSola: true); return
                case .scaduta:
                    self.stop()
                    self.notice = "Ti ho aspettato 10 minuti e poi mi sono fermata. Scrivi \"continua\" per riprendere da qui."
                    return
                case .resta: break
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
    }

    private func fineGuardia() {
        guardia?.cancel()
        guardia = nil
        pausa.riprendi(daSola: false)
        mostraFase()
    }

    private struct StatoPagina: Decodable { let scritto: Bool; let riservata: Bool; let video: Bool; let riquadro: Bool }
    private func statoPagina() async -> StatoPagina? { decode(StatoPagina.self, await js("return JSON.stringify(window.__cai.stato())", timeout: 1.5)) }

    private func mondo(_ p: StatoPagina?) -> PausaAI.Mondo {
        var m = PausaAI.Mondo()
        m.dito = dito
        m.davanti = PrimoPiano.davanti
        m.conferma = question != nil
        m.tastiera = tastiera || barraInUso
        m.scritto = p?.scritto ?? false
        m.riquadro = (p?.riquadro ?? false) && !barraInUso && lettoreDi == nil
        m.riservata = (p?.riservata ?? false) || pagina.map(PausaAI.riservata) == true
        m.video = (p?.video ?? false) || web.fullscreenState != .notInFullscreen
        m.coperto = coperta
        m.carica = web.isLoading
        m.leggibile = p != nil
        return m
    }

    /// La pagina non si vede: un'altra sezione dell'app, una scheda aperta sopra, il video di un riquadro a tutto schermo.
    private var coperta: Bool {
        guard let w = web.window else { return true }
        var sopra = 0, vc = w.rootViewController?.presentedViewController
        while let v = vc { sopra += 1; vc = v.presentedViewController }
        if sopra > (fullScreen ? 1 : 0) { return true }
        if let k = w.windowScene?.keyWindow, k !== w {
            let nome = String(describing: type(of: k))
            return !nome.contains("Text") && !nome.contains("Keyboard")
        }
        return false
    }

    /// "Riprendi": l'AI va avanti dalla pagina com'e' adesso, senza ricaricarla.
    func guidaAI() { riprendi(daSola: false) }

    private func riprendi(daSola: Bool) {
        guard inCompito, acting, userControl, question == nil else { return }
        guardia?.cancel()
        guardia = nil
        let riquadro = pausa.scrittoNelRiquadro
        pausa.riprendi(daSola: daSola)
        mostraFase()
        fermaGuida()
        web.endEditing(true)
        // i numeri degli elementi di prima non valgono piu': si rilegge tutto
        web.callAsyncJavaScript("return window.__cai ? window.__cai.riparti(riquadro) : false", arguments: ["riquadro": riquadro], in: nil, in: .defaultClient, completionHandler: nil)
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
        if che == .aspetta || (che == .no && userControl && question == nil) {
            if !userControl || question != nil { takeOver() }
            aspettami()
            return true
        }
        if userControl, question == nil, BrowserIntent.continua(testo) { guidaAI(); return true }
        if let q = question {
            if che == .no { reply(q, yes: false); return true }
            // per le azioni delicate serve il tocco: un "si'" scritto puo' riferirsi ad altro
            if che == .si { notice = q.kind == .action ? "Per dare il permesso tocca \"Conferma\" qui sopra." : "Quando hai finito tocca \"Ho finito, continua\"."; return true }
        }
        // un lavoro dell'app ("fai uno Short") non e' un passo del browser
        if let q = ChatBrain.quickIntent(testo)?.name, q.hasPrefix("crea_") || ["autopilota", "addestra"].contains(q) { return false }
        if case .altro(let t) = che { guard pilota.istruzione(t) else { return false } }
        // "aspetta, prima ..." mentre guidi tu: l'istruzione resta, ma la guida non te la toglie
        if userControl, BrowserIstruzione.iniziaConAspetta(testo) { aspettami(); return true }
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
        if acting, inCompito { avviaGuardia() }
    }

    func close() {
        stop()
        UserDefaults.standard.set(false, forKey: "browserMode")   // pannello chiuso = mappamondo spento
        userControl = false
        web.isUserInteractionEnabled = false
        fullScreen = false
        url = nil
        lettoreDi = nil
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
        let keep = lettoreDi == nil && pagina.map { NavPolicy.same($0.absoluteString, start.absoluteString) } == true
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
        pausa.nuovoCompito()
        fattoDaUtente = []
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
        fineGuardia()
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
        let once = OneShot<Bool>(), prima = volte
        answer = once
        expanded = true
        question = q
        // nessuna risposta = no
        let yes = (try? await once.value(timeout: q.kind == .secret ? 300 : 120)) ?? false
        if question?.id == q.id { question = nil }
        if q.kind == .secret, userControl, acting, volte == prima {   // se l'utente ha preso la guida per altro, resta sua
            userControl = false
            web.isUserInteractionEnabled = false
            fineGuardia()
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
        pausa.prendi(Self.ora)
        giveToUser()
        web.callAsyncJavaScript("return window.__cai ? window.__cai.setActing(false) : false", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
    }

    // MARK: guardare un video di YouTube

    /// Quello che resta dopo aver guardato: numeri e al massimo 4 immagini piccole, solo in memoria. Chi chiama le butta subito.
    final class Guardato { var occhi = Occhiata(); var immagini: [(t: Double, img: CGImage)] = []; var durata: Double?; var problema: String?; var visione: Visione { occhi.esito(durata: durata) } }
    fileprivate static var casaLettore: URL { URL(string: LettoreYouTube.origine(Bundle.main.bundleIdentifier))! }

    /// Apre il lettore ufficiale nel pannello, fa partire il video muto e lo guarda mentre scorre. Freccia, tocco che mette in pausa,
    /// Riprendi e Stop sono quelli di ogni compito. Niente si salva; la pubblicita' va come vuole YouTube e non si guarda.
    func guardaVideo(_ id: String, titolo: String, short: Bool, store: AppStore) async -> Guardato {
        let g = Guardato()
        guard job == nil else { g.problema = "Sto gia' usando il browser."; return g }
        guard store.busy == nil else { g.problema = "Sto lavorando (\(store.busy ?? "")): lo guardo quando ho finito."; return g }
        if reading != nil { stop() }
        fermaGuida()
        let pagina = LinkVideo.indirizzo(id, short: short)
        open(pagina)
        title = titolo
        chiudiSeRendering(store)
        pausa.nuovoCompito()
        acting = true
        inCompito = true
        status = "apro il video"
        let t = Task { @MainActor () -> PilotResult in
            await self.guardaLettore(id, pagina, titolo, short, g)
            return PilotResult(outcome: .done, text: "", sources: [])
        }
        job = t
        _ = await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }
        job = nil
        fineGuardia()
        inCompito = false
        acting = false
        status = ""
        if lettoreDi != nil { _ = await lettore("window.__lettore.pausa(); return null") }
        if url != nil { lascia() }
        await sync()
        if t.isCancelled || Task.isCancelled, g.problema == nil { g.problema = "Fermato." }
        return g
    }

    private func guardaLettore(_ id: String, _ pagina: URL, _ titolo: String, _ short: Bool, _ g: Guardato) async {
        guard let html = LettoreYouTube.pagina(id, origine: Self.casaLettore.absoluteString) else { g.problema = LettoreYouTube.spiega(2); return }
        lettoreDi = pagina
        caricamento = -1                                   // e' un caricamento nostro: la coda dei clic non lo ferma
        web.loadHTMLString(html, baseURL: Self.casaLettore)
        await settle()
        if caricamento == -1 { caricamento = 0 }
        title = titolo
        arrow = CGPoint(x: Double(web.bounds.width) - 40, y: Double(web.bounds.height) - 24)   // nella striscia sotto, mai sopra al lettore
        await sync()
        var s = LettoreYouTube.Stato(), scade = Date().addingTimeInterval(20)
        while !Task.isCancelled, !s.pronto, s.errore == 0, Date() < scade { s = await lettore() ?? s; await attimo(300) }
        if Task.isCancelled { return }
        if s.errore == 0, !s.pronto { s.errore = -2 }
        if s.errore == 0 { s = await parti(s) { await self.lettore() } }
        if Task.isCancelled { return }
        if s.errore != 0, LettoreYouTube.fuoriDaYouTube(s.errore) {   // non si puo' qui: la pagina vera, e play lo tocca l'utente
            notice = LettoreYouTube.spiega(s.errore) + " Provo la pagina di YouTube."
            await guardaPagina(pagina, short, g)
            return
        }
        guard s.errore == 0 else { g.problema = LettoreYouTube.spiega(s.errore); return }
        guard s.va else { g.problema = "Il video non e' partito."; return }
        s = await LettoreYouTube.conDurata(s) { await self.lettore() }
        if Task.isCancelled { return }
        g.durata = s.durata > 0 ? s.durata : nil
        scade = Date().addingTimeInterval(480)
        var tratti = LettoreYouTube.tratti(s.durata), i = -1
        while i + 1 < tratti.count {
            i += 1
            let r = tratti[i]
            if i > 0 { _ = await lettore("window.__lettore.a(t); return null", r.lowerBound) }
            await scorri(fino: r.upperBound, da: i > 0 ? r.lowerBound - 3 : 0, scade: scade, short, g) { await self.lettore() }
            if Task.isCancelled || g.occhi.tuttoNero { break }
            if i == 0, s.durata <= 0, let d = g.durata { tratti += LettoreYouTube.restano(d) }   // l'ha detta solo dopo
        }
        notice = nil
    }

    /// Il proprietario non lo lascia fuori da YouTube: si guarda la pagina vera. Play e pubblicita' sono dell'utente, qui si legge solo a che punto e'.
    private func guardaPagina(_ u: URL, _ short: Bool, _ g: Guardato) async {
        lettoreDi = nil
        guard await load(u) else { g.problema = notice ?? "La pagina di YouTube non si apre."; return }
        func stato() async -> LettoreYouTube.Stato? {
            struct V: Decodable { let t: Double; let d: Double; let va: Bool; let r: [Double] }
            guard let v = decode(V.self, await js("const v = [...document.querySelectorAll('video')].sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0]; if (!v) return null; const r = v.getBoundingClientRect(); const ad = !!document.querySelector('.ad-showing'); return JSON.stringify({t: v.currentTime || 0, d: isFinite(v.duration) ? v.duration : 0, va: !v.paused && !ad, r: [r.x, r.y, r.width, r.height]})", timeout: 2)) else { return nil }
            riquadroVideo = v.r.count == 4 && v.r[2] > 100 ? CGRect(x: v.r[0], y: v.r[1], width: v.r[2], height: v.r[3]) : nil
            var s = LettoreYouTube.Stato(); s.pronto = true; s.stato = v.va ? 1 : 2; s.t = v.t; s.durata = v.d; s.fermo = !v.va
            return s
        }
        defer { riquadroVideo = nil }
        let s = await parti(LettoreYouTube.Stato(pronto: true, fermo: true), stato)
        guard !Task.isCancelled else { return }
        guard s.va else { g.problema = "Il video non e' partito nemmeno sulla pagina di YouTube (puo' chiedere l'accesso o l'eta': quelli non li tocco)."; return }
        g.durata = s.durata > 0 ? s.durata : nil
        await scorri(fino: min(200, s.durata > 0 ? s.durata : 200), da: 0, scade: Date().addingTimeInterval(420), short, g, stato)
    }

    /// Aspetta che il video vada. Se iOS non lo fa partire da solo lo chiede all'utente: basta un tocco su play, poi si riprende da qui.
    private func parti(_ s0: LettoreYouTube.Stato, _ stato: () async -> LettoreYouTube.Stato?) async -> LettoreYouTube.Stato {
        var s = s0
        let inizio = Date()
        var chiesto = false
        while !Task.isCancelled, s.errore == 0, !s.va, Date().timeIntervalSince(inizio) < 120 {
            if !chiesto, s.fermo || Date().timeIntervalSince(inizio) > 6 {
                chiesto = true
                pausa.prendi(Self.ora)
                giveToUser()
                aspettami()
                await sync()
                notice = "Tocca play sul video: iOS lo fa partire solo con un dito. Poi lo guardo io."
            }
            await attimo(300)
            s = await stato() ?? s
        }
        if chiesto, s.va { riprendi(daSola: false) } else if chiesto { notice = nil }
        return s
    }

    /// Guarda finche' il video arriva a `fino`. Solo quando va davvero e il tempo avanza: in pausa, in pubblicita' o dietro ad altre app no.
    private func scorri(fino: Double, da: Double, scade: Date, _ short: Bool, _ g: Guardato, _ stato: () async -> LettoreYouTube.Stato?) async {
        var ultimo = -1.0, n = 0, fermoDal = Date(), scade = scade
        while !Task.isCancelled, Date() < scade {
            if guidaUtente || !PrimoPiano.davanti {      // hai toccato, o l'app e' dietro: si aspetta e poi si riparte da li'
                let prima = Date()
                await turno()
                if Task.isCancelled { return }
                scade += Date().timeIntervalSince(prima); fermoDal = Date()
                if lettoreDi != nil { _ = await lettore("window.__lettore.vai(); return null") }
            }
            guard let s = await stato() else { await attimo(300); continue }
            if g.durata == nil, s.durata > 0 { g.durata = s.durata }
            if s.finito || (s.t >= fino && s.t >= da) { return }
            if s.errore != 0 { g.problema = LettoreYouTube.spiega(s.errore); return }
            guard s.va, s.t >= da, abs(s.t - ultimo) > 0.05 else {
                status = s.va ? "aspetto il video (pubblicita' o caricamento)" : "video in pausa"
                if Date().timeIntervalSince(fermoDal) > 90 { g.problema = "Il video si e' fermato a \(Int(s.t)) secondi."; return }
                await attimo(250); continue
            }
            ultimo = s.t; fermoDal = Date()
            status = "guardo il video · \(Int(s.t)) s" + (s.durata > 0 ? " su \(Int(s.durata))" : "")
            if let i = await fotogramma(short), let q = Self.quadro(i, s.t), !guidaUtente {
                g.occhi.guarda(q)
                if n % 5 == 0, let v = await Self.viso(i) { g.occhi.viso(v, t: s.t) }
                // poche immagini per il modello che sa guardare: distanti fra loro, mai piu' di 4
                if Misura(q).luce > 0.05, g.immagini.count < 4, s.t - (g.immagini.last?.t ?? -99) > max(3, min(fino, 200) / 5) { g.immagini.append((s.t, i)) }
                n += 1
                if g.occhi.tuttoNero {
                    if !conDisegno { conDisegno = true; g.occhi = Occhiata(); continue }   // l'altro modo di iOS, poi ci si arrende
                    return
                }
            }
            await attimo(180)
        }
    }

    /// Quello che si vede nel riquadro del video, piccolo e solo in memoria. iOS puo' dare nero al posto di un video: lo dice Occhiata.
    private func fotogramma(_ short: Bool) async -> CGImage? {
        var area = riquadroVideo ?? CGRect(x: 0, y: 0, width: web.bounds.width, height: max(1, web.bounds.height - LettoreYouTube.striscia))
        // senza le fasce nere ai lati
        let forma: CGFloat = short ? 9 / 16 : 16 / 9, w = min(area.width, area.height * forma), h = w / forma
        area = CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h).intersection(web.bounds)
        guard area.width > 60, area.height > 60 else { return nil }
        if conDisegno {
            let f = UIGraphicsImageRendererFormat(); f.scale = 320 / area.width
            return UIGraphicsImageRenderer(size: area.size, format: f).image { _ in
                web.drawHierarchy(in: CGRect(origin: CGPoint(x: -area.minX, y: -area.minY), size: web.bounds.size), afterScreenUpdates: false)
            }.cgImage
        }
        let c = WKSnapshotConfiguration()
        c.rect = area; c.snapshotWidth = 320; c.afterScreenUpdates = false
        return await withCheckedContinuation { k in web.takeSnapshot(with: c) { i, _ in k.resume(returning: i?.cgImage) } }
    }
    nonisolated static func quadro(_ i: CGImage, _ t: Double) -> Quadro? {
        let v = i.height > i.width, w = v ? 90 : 160, h = v ? 160 : 90
        var b = [UInt8](repeating: 0, count: w * h * 4)
        guard let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .medium
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        var rgb = [UInt8](); rgb.reserveCapacity(w * h * 3)
        for p in stride(from: 0, to: b.count, by: 4) { rgb += b[p..<(p + 3)] }
        return Quadro(w: w, h: h, rgb: rgb, t: t)
    }
    /// Quanto e' alto il viso piu' grande (0 = nessuno). Solo la misura: non si riconosce chi e'.
    nonisolated static func viso(_ i: CGImage) async -> Double? {
        await Task.detached(priority: .utility) {
            let r = VNDetectFaceRectanglesRequest()
            guard (try? VNImageRequestHandler(cgImage: i).perform([r])) != nil else { return nil }
            return (r.results ?? []).map { Double($0.boundingBox.height) }.max() ?? 0
        }.value
    }
    private func attimo(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }

    /// Parla con la NOSTRA pagina del lettore (non con YouTube: quello sta nel suo riquadro).
    private func lettore(_ corpo: String = "return window.__lettore.leggi()", _ t: Double = 0) async -> LettoreYouTube.Stato? {
        let once = OneShot<String?>()
        web.callAsyncJavaScript("if (!window.__lettore) return null; " + corpo, arguments: ["t": t], in: nil, in: .page) { r in once.finish(.success((try? r.get()) as? String)) }
        return LettoreYouTube.leggi((try? await once.value(timeout: 2)) ?? nil)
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
        _ = await js("window.__cai.setActing(on, x, y, p); return 'ok'", ["on": acting && !userControl, "p": guidaUtente && inCompito && question == nil, "x": Double(arrow.x), "y": Double(arrow.y)], timeout: 2)
    }
}

// MARK: - Quello che chiede il pilota

extension AgentBrowser: PilotBrowser {
    var currentURL: URL? { web.url }

    var guidaUtente: Bool { userControl && acting }
    var prese: Int { volte }
    func novita() -> String {
        var x = Array(fattoDaUtente.suffix(5))
        if let p = pagina, let prima = primaDellaPausa, !NavPolicy.same(p.absoluteString, prima.absoluteString) { x.append("ha cambiato pagina") }
        fattoDaUtente = []
        primaDellaPausa = nil
        return x.joined(separator: ", ")
    }
    var interruzioni: Int { PrimoPiano.uscite }
    var problema: String? { codice == 0 ? nil : BrowserErrori.testo(codice: codice, sito: (daRiaprire ?? web.url)?.host ?? "") }

    /// Aspetta che la guida torni all'AI e che l'app sia davanti. I 10 minuti al massimo senza un tocco li conta la guardia.
    func turno() async {
        while !Task.isCancelled, guidaUtente || !PrimoPiano.davanti {
            if guidaUtente, guardia == nil { avviaGuardia() }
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
        // la pagina la voleva l'AI: se intanto l'utente prende la guida non si insiste, decide lui dove andare
        let dellAI = acting && !userControl
        var presa: Bool { dellAI && userControl }
        var tentativo = 1
        while true {
            loadFailed = false
            codice = 0
            let prima = arrivi, scade = Date().addingTimeInterval(21)
            web.load(URLRequest(url: u, timeoutInterval: 20))
            await settle()
            while arrivi == prima, !loadFailed, Date() < scade, !Task.isCancelled, !presa { try? await Task.sleep(nanoseconds: 150_000_000) }
            if Task.isCancelled || presa { return false }
            if arrivi == prima, !loadFailed { web.stopLoading(); loadFailed = true; codice = BrowserErrori.scaduto }
            guard let s = codice == 0 ? nil : BrowserErrori.attesa(codice: codice, tentativo: tentativo) else { break }
            tentativo += 1
            if acting { status = "la pagina non si apre: riprovo" } else { notice = "La pagina non si apre: riprovo…" }
            try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
            if Task.isCancelled || presa { return false }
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
        if a.azione != "scorri" { coda.azione(Self.ora) }
        if confirmed { allowPostUntil = Date().addingTimeInterval(8) }   // la freccia ci mette un po' ad arrivare
        let out = await js("const r = await window.__cai.act(a); r.pos = window.__cai.where(); return JSON.stringify(r)", ["a": args], timeout: 20)
        struct Pos: Decodable { struct P: Decodable { let x: Double; let y: Double }; let pos: P }
        if let p = decode(Pos.self, out)?.pos { arrow = CGPoint(x: p.x, y: p.y) }
        let r = decode(ActResult.self, out) ?? ActResult(ok: false, err: "la pagina non risponde")
        if a.azione != "scorri" { coda.partita(Self.ora) }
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

    fileprivate static let invioTardivo = "Ho fermato un invio partito da un mio clic di prima. Se lo vuoi davvero, premi tu il pulsante."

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
        case "tocco":   // un evento vero dell'utente dentro la pagina (mai uno fatto dall'AI)
            if acting, !userControl { toccoPagina() } else { toccoUtente() }
        case "scelta":  // un clic o un Invio vero su qualcosa della pagina: quello che parte adesso lo vuole l'utente
            if !acting || userControl { coda.chiudi() }
        case "utente":
            guard guidaUtente, let c = m["cosa"] as? String else { return }
            let pulita = c.filter { !"\n|<>{}".contains($0) }.prefix(80)
            if fattoDaUtente.last != String(pulita), fattoDaUtente.count < 40 { fattoDaUtente.append(String(pulita)) }
        case "submitBlocked":
            if acting, !userControl { blockedSubmit = (m["action"] as? String) ?? "" } else { notice = Self.invioTardivo }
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
        let invio = (action.request.httpMethod ?? "GET").uppercased() != "GET"
        let daBarra = [.backForward, .reload].contains(action.navigationType)
        // un clic dell'AI partito prima del tocco dell'utente (o di Stop): la pagina non cambia sotto le dita
        // un modulo gia' partito si lascia finire, anche se il sito poi rimanda a un'altra pagina
        let moduloInViaggio = provvisoria && metodo != "GET"
        if !invio, !daBarra, !moduloInViaggio, guida == nil, caricamento == 0, u.absoluteString != "about:blank", coda.blocca(invio: false, principale: main, Self.ora) { decisionHandler(.cancel); return }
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
        // un invio (POST) mentre guida l'AI, o partito in ritardo da un suo clic, passa solo se l'utente ha appena confermato, e una volta sola
        let guidaLei = acting && !userControl
        if invio, guidaLei || (!daBarra && coda.blocca(invio: true, principale: main, Self.ora)) {
            if Date() < allowPostUntil {
                if main { allowPostUntil = .distantPast }
            } else {
                if guidaLei { if main { blockedSubmit = u.absoluteString } } else { notice = Self.invioTardivo }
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

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { provvisoria = true }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        provvisoria = false
        coda.chiudi()
        pausa.paginaNuova()
        guard url != nil, let u = webView.url, u.absoluteString != "about:blank" else { return }
        arrivi += 1
        loadFailed = false
        ripetute = 0
        if let l = lettoreDi { if u.host == Self.casaLettore.host { url = l; return }; lettoreDi = nil }
        url = u
        title = u.host ?? u.absoluteString
        daRiaprire = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if url != nil, lettoreDi == nil, let t = webView.title, !t.isEmpty { title = t }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }

    private func failed(_ error: Error) {
        provvisoria = false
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
        if crashes == 1, lettoreDi == nil { webView.reload() } else { stop(); notice = "La pagina e' troppo pesante per la memoria del telefono: mi fermo." }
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
