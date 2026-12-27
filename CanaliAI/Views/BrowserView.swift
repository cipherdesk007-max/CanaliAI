import SwiftUI
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// Il pannello in cima alla chat con la pagina che l'AI sta usando: si vede chi guida, cosa fa, e Stop e' sempre li'.
struct LivePreviewPanel: View {
    @ObservedObject var eye = AgentBrowser.shared
    @State private var tastiera = false

    private var altezza: CGFloat { tastiera ? (eye.question == nil ? 220 : 110) : (eye.acting || eye.userControl ? 360 : 260) }

    var body: some View {
        VStack(spacing: 0) {
            BrowserHeader()
            BrowserNotices(tastiera: tastiera)
            if eye.expanded { BrowserBar() }
            // ridotto = nascosto, non tolto: una pagina fuori dallo schermo iOS la rallenta e il lavoro si blocca
            if eye.expanded || eye.acting {
                Group {
                    if eye.fullScreen { Color.black.overlay(Text("A schermo intero").font(.caption).foregroundStyle(.secondary)) }
                    else { BrowserPage() }
                }
                .frame(height: altezza)
                .padding(.horizontal, 10).padding(.bottom, 8)
                .frame(height: eye.expanded ? nil : 1, alignment: .top)
                .clipped()
                .allowsHitTesting(eye.expanded)
            }
        }
        .background(Color.white.opacity(0.05))
        // con la tastiera aperta la pagina si accorcia: la chat e il campo di testo restano visibili
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in tastiera = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in tastiera = false }
        .fullScreenCover(isPresented: $eye.fullScreen) {
            VStack(spacing: 0) {
                BrowserHeader()
                BrowserNotices()
                BrowserBar()
                BrowserPage().padding(.horizontal, 6).padding(.bottom, 6)
            }
            .background(Color.black)
            .preferredColorScheme(.dark)
        }
    }
}

private struct BrowserHeader: View {
    @ObservedObject var eye = AgentBrowser.shared
    @State private var safari: BrowserLink?

    private var color: Color { eye.question != nil ? .orange : (eye.acting ? .pink : (eye.userControl ? .blue : .green)) }
    private var who: String {
        if eye.question != nil && !eye.userControl { return "Aspetto te" }
        if eye.userControl { return eye.inCompito ? "In pausa: guidi tu" : "Guidi tu" }
        return eye.acting ? "L'AI sta navigando" : "Anteprima"
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(who).font(.caption.bold())
                Text(eye.acting && !eye.status.isEmpty ? eye.status : eye.title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if eye.acting {
                Button { eye.stop() } label: { Label("Stop", systemImage: "stop.fill").font(.caption.bold()) }
                    .buttonStyle(.borderedProminent).tint(.red).controlSize(.small)
            }
            if eye.userControl {
                if eye.inCompito, eye.question == nil {
                    Button("Riprendi") { eye.guidaAI() }.font(.caption.bold()).buttonStyle(.bordered).controlSize(.small)
                }
            } else if eye.question?.kind != .secret {
                Button("Prendo io") { eye.takeOver() }.font(.caption)
            }
            if !eye.acting, let u = eye.url {
                Button { safari = BrowserLink(url: u) } label: { Image(systemName: "safari") }.accessibilityLabel("Apri in Safari")
            }
            Button { eye.fullScreen.toggle() } label: { Image(systemName: eye.fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
                .accessibilityLabel(eye.fullScreen ? "Riduci" : "Schermo intero")
            if !eye.fullScreen {
                Button { withAnimation { eye.expanded.toggle() } } label: { Image(systemName: eye.expanded ? "chevron.up" : "chevron.down") }
                Button { eye.close() } label: { Image(systemName: "xmark") }.accessibilityLabel("Chiudi")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .sheet(item: $safari) { WebBrowser(url: $0.url).ignoresSafeArea() }
    }
}

/// Avanti, indietro, indirizzo o ricerca, ricarica. Usarla mentre guida l'AI la mette in pausa.
private struct BrowserBar: View {
    @ObservedObject var eye = AgentBrowser.shared
    @State private var testo = ""
    @FocusState private var scrive: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button { eye.indietro() } label: { Image(systemName: "chevron.left").frame(width: 30, height: 34) }
                .disabled(!eye.puoIndietro).accessibilityLabel("Pagina prima")
            Button { eye.avanti() } label: { Image(systemName: "chevron.right").frame(width: 30, height: 34) }
                .disabled(!eye.puoAvanti).accessibilityLabel("Pagina dopo")
            HStack(spacing: 6) {
                if !scrive, eye.url?.scheme == "https" { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary) }
                TextField("Cerca o scrivi un indirizzo", text: $testo)
                    .font(.footnote)
                    .keyboardType(.webSearch)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($scrive)
                    .onSubmit { eye.vai(testo) }
                if scrive, !testo.isEmpty {
                    Button { testo = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.accessibilityLabel("Cancella")
                }
                if eye.carica { ProgressView().controlSize(.mini) }
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            Button { eye.ricarica() } label: { Image(systemName: eye.carica ? "xmark" : "arrow.clockwise").frame(width: 30, height: 34) }
                .accessibilityLabel(eye.carica ? "Ferma il caricamento" : "Ricarica")
            ImmagineBrowserButton()
        }
        .padding(.horizontal, 12).padding(.bottom, 6)
        .onAppear { testo = BrowserBarra.mostra(eye.url) }
        .onChange(of: eye.url) { if !scrive { testo = BrowserBarra.mostra(eye.url) } }
        // toccata: l'indirizzo intero, da correggere; lasciata: solo il sito
        .onChange(of: scrive) { testo = scrive ? (eye.url?.absoluteString ?? "") : BrowserBarra.mostra(eye.url); eye.usaBarra(scrive) }
        .onChange(of: eye.userControl) { if !eye.userControl { scrive = false } }   // riprende l'AI: la barra si lascia
        .onDisappear { if scrive { eye.usaBarra(false) } }
    }
}

/// Guidi tu: dice se e fra quanto l'AI riparte da sola, e lascia scegliere.
private struct BrowserPausaCard: View {
    @ObservedObject var eye = AgentBrowser.shared
    @AppStorage("browserRiparti") private var attesa = PausaAI.serie

    private var testo: String {
        switch eye.fasePausa {
        case .guidaAI: return ""
        case .utente: return "Guidi tu. Riparto da sola quando non tocchi lo schermo per \(PausaAI.attesa(salvata: attesa).map { Int($0) } ?? 0) secondi."
        case .conto(let n): return "Riparto tra \(n)..."
        case .ferma(let m): return m.testo
        }
    }
    private var conta: Bool { if case .conto = eye.fasePausa { return true }; return false }

    var body: some View {
        if eye.userControl, eye.inCompito, eye.question == nil, eye.fasePausa != .guidaAI {
            HStack(spacing: 10) {
                Text(testo).font(conta ? .footnote.bold() : .caption).monospacedDigit()
                Spacer(minLength: 4)
                // c'e' anche prima del conto: il tocco azzera il conto, e un pulsante che sparisce sotto il dito non funziona
                if conta || eye.fasePausa == .utente {
                    Button("Aspetta") { eye.aspettami() }.font(.caption.bold()).buttonStyle(.borderedProminent).controlSize(.small)
                }
                Menu {
                    Picker("Riparto da sola dopo", selection: $attesa) {
                        ForEach([3, 6, 10, 15, 20, 30], id: \.self) { Text("dopo \($0) secondi").tag($0) }
                        Text("non ripartire da sola").tag(0)
                    }
                } label: { Image(systemName: "timer").font(.footnote).frame(width: 30, height: 30) }
                .accessibilityLabel("Quando riparto da sola")
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.blue.opacity(conta ? 0.35 : 0.18), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 10).padding(.bottom, 8)
        }
    }
}

/// La domanda dell'AI che naviga, coi suoi tasti. Sta sopra la pagina: si vede col pannello ridotto, con la tastiera e a schermo intero.
struct DomandaBrowser: View {
    @ObservedObject var eye = AgentBrowser.shared
    var tastiera = false

    var body: some View {
        if let q = eye.question {
            VStack(alignment: .leading, spacing: 8) {
                Text(q.title).font(.footnote.bold()).fixedSize(horizontal: false, vertical: true)
                if !q.detail.isEmpty { Text(q.detail).font(.caption).foregroundStyle(.secondary).lineLimit(tastiera ? 2 : 8) }
                HStack {
                    Button("Annulla", role: .cancel) { eye.reply(q, yes: false) }.buttonStyle(.bordered)
                    Spacer()
                    if q.kind == .action {
                        Button("Conferma") { eye.reply(q, yes: true) }.buttonStyle(.borderedProminent).tint(.orange)
                    } else if eye.userControl {
                        Button("Ho finito, continua") { eye.reply(q, yes: true) }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Compilo io") { eye.fillYourself(q) }.buttonStyle(.borderedProminent)
                    }
                }
                .font(.footnote).controlSize(.regular)
            }
            .padding(10)
            .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 10).padding(.bottom, 8)
        }
    }
}

/// Hai cambiato scheda mentre l'AI aspetta una conferma: la domanda ti segue. Per compilare un campo riservato serve la pagina, che e' in Chat.
struct DomandaBrowserAltrove: View {
    @ObservedObject var eye = AgentBrowser.shared
    var body: some View {
        if let q = eye.question {
            if q.kind == .action { DomandaBrowser().background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12)) }
            else {
                HStack { Text(q.title).font(.footnote.bold()); Spacer(); Text("Ti aspetto in Chat").font(.caption) }
                    .padding(10).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 10)
            }
        }
    }
}

/// Le domande (Conferma / Annulla) e gli avvisi: si vedono anche col pannello ridotto.
private struct BrowserNotices: View {
    @ObservedObject var eye = AgentBrowser.shared
    var tastiera = false

    var body: some View {
        DomandaBrowser(tastiera: tastiera)
        BrowserPausaCard()
        if eye.userControl, !eye.inCompito, !eye.acting, eye.question == nil, eye.notice == nil {
            Text("Scrivi in chat cosa devo fare o cercare qui: vedrai la freccia muoversi.").font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.bottom, 6)
        }
        if let n = eye.notice {
            HStack(alignment: .top) {
                Text(n).font(.caption)
                Spacer()
                if eye.daRiaprire != nil, !eye.acting || eye.userControl { Button("Riprova") { eye.ricarica() }.font(.caption.bold()) }
                Button { eye.notice = nil } label: { Image(systemName: "xmark").font(.caption2) }
            }
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
    }
}

private struct BrowserPage: View {
    @ObservedObject var eye = AgentBrowser.shared
    @State private var pulse = false

    var body: some View {
        WebHost(web: eye.web)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                if eye.acting || eye.userControl {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(eye.userControl ? Color.blue : (eye.question != nil ? .orange : .pink), lineWidth: 3)
                        .opacity(eye.userControl || pulse ? 1 : 0.4)
                        .allowsHitTesting(false)
                }
            }
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

/// Il riquadro della pagina. Mentre guida l'AI la pagina non riceve tocchi (cosi' un dito non preme per sbaglio un bottone
/// che si sta muovendo): il tocco arriva qui, ferma l'AI subito e, se scorri, scorre la pagina. Dal tocco dopo e' tutto tuo.
private final class PaginaBox: UIView {
    private var ultimoY: CGFloat?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let window { SensoreTocchi.unico.ascolta(window) }
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        ultimoY = touches.first?.location(in: self).y
        AgentBrowser.shared.toccoPagina()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let y = touches.first?.location(in: self).y, let prima = ultimoY else { return }
        ultimoY = y
        AgentBrowser.shared.scorri(di: prima - y)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { ultimoY = nil }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { ultimoY = nil }
}

/// Sa solo se c'e' un dito sullo schermo dell'app: non riconosce niente, non toglie e non ritarda i tocchi agli altri.
private final class SensoreTocchi: UIGestureRecognizer {
    static let unico = SensoreTocchi(target: nil, action: nil)

    func ascolta(_ w: UIWindow) {
        guard view !== w else { return }
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        view?.removeGestureRecognizer(self)
        w.addGestureRecognizer(self)
        AgentBrowser.shared.ditoSulloSchermo(false)
    }
    private func conta(_ e: UIEvent) {
        let giu = e.allTouches?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
        AgentBrowser.shared.ditoSulloSchermo(giu)
        if !giu { state = .failed }     // pronto per il prossimo tocco
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { conta(event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { conta(event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { conta(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { conta(event) }
    override func reset() { super.reset(); AgentBrowser.shared.ditoSulloSchermo(false) }
    override func canPrevent(_ altro: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by altro: UIGestureRecognizer) -> Bool { false }
}

/// Una WKWebView sola per pannello e schermo intero: chi compare se la prende.
private struct WebHost: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> UIView {
        let box = PaginaBox()
        box.backgroundColor = .black
        web.removeFromSuperview()
        web.allowsBackForwardNavigationGestures = true   // scorri dal bordo, come in Safari (solo quando guidi tu)
        web.frame = CGRect(origin: .zero, size: web.frame.size)
        box.addSubview(web)
        web.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            web.leadingAnchor.constraint(equalTo: box.leadingAnchor), web.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            web.topAnchor.constraint(equalTo: box.topAnchor), web.bottomAnchor.constraint(equalTo: box.bottomAnchor),
        ])
        return box
    }
    func updateUIView(_ v: UIView, context: Context) {}
}

/// Il mappamondo accanto al campo di testo: acceso = quello che scrivi e' un compito per il browser.
struct BrowserModeButton: View {
    @EnvironmentObject var store: AppStore
    @AppStorage("browserMode") private var on = false
    var body: some View {
        Button {
            on.toggle()
            if on {
                if let b = store.busy { store.errorMessage = "Sto lavorando (\(b)). Il browser si apre quando ho finito."; on = false } else { AgentBrowser.shared.openForUser(store) }
            } else if AgentBrowser.shared.url != nil { AgentBrowser.shared.close() }
        } label: {
            Image(systemName: "globe").font(.system(size: 22)).frame(width: 34, height: 38)
                .foregroundStyle(on ? Color.green : Color.secondary)
        }
        .accessibilityLabel(on ? "Browser acceso" : "Browser spento")
    }
}
