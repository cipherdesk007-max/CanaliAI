import SwiftUI
import WebKit

/// Il pannello in cima alla chat con la pagina che l'AI sta usando: si vede chi guida, cosa fa, e Stop e' sempre li'.
struct LivePreviewPanel: View {
    @ObservedObject var eye = AgentBrowser.shared

    var body: some View {
        VStack(spacing: 0) {
            BrowserHeader()
            BrowserNotices()
            // ridotto = nascosto, non tolto: una pagina fuori dallo schermo iOS la rallenta e il lavoro si blocca
            if eye.expanded || eye.acting {
                Group {
                    if eye.fullScreen { Color.black.overlay(Text("A schermo intero").font(.caption).foregroundStyle(.secondary)) }
                    else { BrowserPage() }
                }
                .frame(height: eye.acting || eye.userControl ? 380 : 260)
                .padding(.horizontal, 10).padding(.bottom, 8)
                .frame(height: eye.expanded ? nil : 1, alignment: .top)
                .clipped()
                .allowsHitTesting(eye.expanded)
            }
        }
        .background(Color.white.opacity(0.05))
        .fullScreenCover(isPresented: $eye.fullScreen) {
            VStack(spacing: 0) {
                BrowserHeader()
                BrowserNotices()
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
        if eye.userControl { return "Guidi tu" }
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
                Button { eye.web.goBack() } label: { Image(systemName: "chevron.left") }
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

/// Le domande (Conferma / Annulla) e gli avvisi: si vedono anche col pannello ridotto.
private struct BrowserNotices: View {
    @ObservedObject var eye = AgentBrowser.shared

    var body: some View {
        if let q = eye.question {
            VStack(alignment: .leading, spacing: 8) {
                Text(q.title).font(.footnote.bold())
                if !q.detail.isEmpty { Text(q.detail).font(.caption).foregroundStyle(.secondary).lineLimit(8) }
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
                .font(.footnote)
            }
            .padding(10)
            .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 10).padding(.bottom, 8)
        }
        if let n = eye.notice {
            HStack(alignment: .top) {
                Text(n).font(.caption)
                Spacer()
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

/// Una WKWebView sola per pannello e schermo intero: chi compare se la prende.
private struct WebHost: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = .black
        web.removeFromSuperview()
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
