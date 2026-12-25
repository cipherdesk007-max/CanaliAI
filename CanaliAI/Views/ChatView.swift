import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// Chat con l'AI del telefono, nello stile di una chat con un assistente: i tuoi messaggi in bolla a destra,
/// le risposte a tutta larghezza con il testo formattato, i passi di lavoro dal vivo, i video come schede.
struct ChatView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    @ObservedObject var eye = AgentBrowser.shared
    @State private var text = ""
    @State private var sentAt = Date()
    @State private var browser: BrowserLink?
    @FocusState private var focused: Bool
    // foto e video da mandare
    @State private var allegati: [ChatMedia] = []
    @State private var scelti: [PhotosPickerItem] = []
    @State private var apriFoto = false
    @State private var apriFile = false
    @State private var preparo = false
    @State private var canale: UUID?

    private let suggestions = ["Fammi uno Short sull'intelligenza artificiale", "Video lungo su come funziona ChatGPT",
                               "Come vanno i video?", "Pubblica l'ultimo", "Crea il canale AI"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if eye.url != nil { LivePreviewPanel() }
                ModelBanner()
                USBBanner()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(chat.messages) { m in
                                MessageRow(message: m, browser: $browser).id(m.id)
                            }
                            if chat.thinking || (store.busy != nil && chat.messages.last?.fromUser == false && Date().timeIntervalSince(sentAt) < 3600) {
                                WorkingSteps(since: sentAt).id("working")
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: chat.messages.count) { withAnimation { proxy.scrollTo(chat.messages.last?.id, anchor: .bottom) } }
                    .onChange(of: store.logs.count) { if chat.thinking || store.busy != nil { proxy.scrollTo("working", anchor: .bottom) } }
                    .onAppear { proxy.scrollTo(chat.messages.last?.id, anchor: .bottom) }
                }
                if text.isEmpty && !chat.thinking && allegati.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(suggestions, id: \.self) { s in
                                Button(s) { send(s) }
                                    .font(.footnote).padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                            }
                        }.padding(.horizontal, 16)
                    }.padding(.bottom, 6)
                }
                if preparo || !allegati.isEmpty { vassoio }
                inputBar
            }
            .onAppear { USBLink.shared.start() }
            .photosPicker(isPresented: $apriFoto, selection: $scelti, maxSelectionCount: 5, matching: .any(of: [.images, .videos]))
            .onChange(of: scelti) { if !scelti.isEmpty { let s = scelti; scelti = []; Task { await dalRullino(s) } } }
            .sheet(isPresented: $apriFile) {
                PartPicker(tipi: [.image, .movie, .video]) { u in apriFile = false; if !u.isEmpty { Task { await daFile(u) } } }.ignoresSafeArea()
            }
            .navigationTitle("Chat")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Button { apriFoto = true } label: { Label("Foto o video dal rullino", systemImage: "photo.on.rectangle") }
                Button { apriFile = true } label: { Label("Foto o video da File", systemImage: "folder") }
            } label: {
                Image(systemName: "plus.circle.fill").font(.system(size: 30)).foregroundStyle(.secondary)
            }
            .disabled(preparo || chat.thinking || allegati.count >= 5)
            .accessibilityLabel("Aggiungi foto o video")
            TextField(allegati.isEmpty ? "Scrivi a CanaliAI… (anche un link)" : "Vuoi dirmi qualcosa? (facoltativo)", text: $text, axis: .vertical)
                .lineLimit(1...6)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
            Button { send(text) } label: {
                Image(systemName: chat.thinking ? "hourglass" : "arrow.up.circle.fill").font(.system(size: 32))
            }
            .disabled((text.trimmingCharacters(in: .whitespaces).isEmpty && allegati.isEmpty) || chat.thinking || preparo)
            .accessibilityLabel("Invia")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.bar)
    }

    private func send(_ s: String) {
        let msg = s
        text = ""
        sentAt = Date()
        if allegati.isEmpty {
            Task { await chat.send(msg, store: store) }
        } else {
            let m = allegati, c = canaleScelto?.id
            allegati = []
            Task { await chat.sendMedia(msg, media: m, channelId: c, store: store) }
        }
    }

    // MARK: foto e video

    private var canaleScelto: Channel? { canale.flatMap { store.channel($0) } ?? store.channels.first }

    /// Allegati pronti da mandare e canale a cui va lo stile.
    private var vassoio: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(allegati) { m in
                    MediaThumb(media: m, lato: 60).overlay(alignment: .topTrailing) {
                        Button { allegati.removeAll { $0.id == m.id }; MediaFiles.elimina(m) } label: {
                            Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.6))
                        }
                        .offset(x: 6, y: -6).accessibilityLabel("Togli")
                    }
                }
                if preparo { ProgressView().frame(width: 60, height: 60) }
            }
            if store.channels.count > 1 {
                Menu {
                    ForEach(store.channels) { c in Button(c.title) { canale = c.id } }
                } label: { Label("Stile per: \(canaleScelto?.title ?? "")", systemImage: "chevron.up.chevron.down").font(.caption) }
            } else if let c = store.channels.first {
                Text("Lo stile va nella memoria di \(c.title)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private func dalRullino(_ items: [PhotosPickerItem]) async {
        preparo = true
        defer { preparo = false }
        for i in items where allegati.count < 5 {
            do {
                if i.supportedContentTypes.contains(where: { $0.conforms(to: .image) }) {
                    guard let d = try await i.loadTransferable(type: Data.self) else { throw MediaFiles.Errore.illeggibile }
                    allegati.append(try await Task.detached { try MediaFiles.foto(d) }.value)
                } else {
                    guard let v = try await i.loadTransferable(type: VideoScelto.self) else { throw MediaFiles.Errore.video }
                    defer { try? FileManager.default.removeItem(at: v.url) }
                    allegati.append(try await MediaFiles.video(v.url))
                }
            } catch { store.errorMessage = error.localizedDescription }
        }
    }

    private func daFile(_ urls: [URL]) async {
        preparo = true
        defer { preparo = false }
        for u in urls {
            defer { try? FileManager.default.removeItem(at: u) }   // e' la copia temporanea fatta da iOS
            guard allegati.count < 5 else { continue }
            do { allegati.append(try await MediaFiles.file(u)) } catch { store.errorMessage = error.localizedDescription }
        }
    }
}

/// Un messaggio: tuo (bolla a destra) o dell'AI (testo pieno, voti, copia, video allegato).
private struct MessageRow: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let message: ChatMessage
    @Binding var browser: BrowserLink?

    var body: some View {
        if message.fromUser {
            VStack(alignment: .trailing, spacing: 6) {
                if let media = message.media {
                    HStack(spacing: 6) { ForEach(media) { MediaThumb(media: $0, lato: media.count == 1 ? 180 : 60) } }
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                        .textSelection(.enabled)
                }
                ForEach(LinkReader.links(in: message.text), id: \.self) { u in
                    Button { browser = BrowserLink(url: u) } label: {
                        Label(u.host ?? u.absoluteString, systemImage: LinkReader.isYouTube(u) ? "play.rectangle" : "safari")
                            .font(.caption)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 40)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(Self.markdown(message.text)).textSelection(.enabled)
                if let l = message.link, let u = URL(string: l) {
                    LinkPreview(url: u) { browser = BrowserLink(url: u) }
                }
                if let path = message.image, let img = UIImage(contentsOfFile: store.docs.appendingPathComponent(path).path) {
                    Image(uiImage: img).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .contextMenu { ShareLink(item: store.docs.appendingPathComponent(path)) }
                }
                if let id = message.projectId, let p = store.projects.first(where: { $0.id == id }) {
                    VideoCard(project: p)
                }
                if message.record != nil {
                    HStack(spacing: 18) {
                        Button { UIPasteboard.general.string = message.text } label: { Image(systemName: "doc.on.doc") }
                        Button { chat.rate(message, 1, store: store) } label: {
                            Image(systemName: message.rating == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                        }
                        Button { chat.rate(message, -1, store: store) } label: {
                            Image(systemName: message.rating == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                        }
                    }
                    .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// Miniatura di una foto o di un video mandati da te.
private struct MediaThumb: View {
    let media: ChatMedia
    let lato: CGFloat

    var body: some View {
        Group {
            if let img = UIImage(contentsOfFile: MediaFiles.url(media.anteprima).path) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Color.white.opacity(0.08).overlay(Image(systemName: "photo").foregroundStyle(.secondary))
            }
        }
        .frame(width: lato, height: lato)
        .clipShape(RoundedRectangle(cornerRadius: lato > 100 ? 14 : 8))
        .overlay { if media.video { Image(systemName: "play.circle.fill").foregroundStyle(.white).shadow(radius: 2) } }
        .accessibilityLabel(media.video ? "Video" : "Foto")
    }
}

/// Il video allegato in chat: miniatura, play, condividi/salva, pubblica, apri nell'editor.
private struct VideoCard: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let project: VideoProject
    @State private var player: AVPlayer?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let url = store.videoURL(project), FileManager.default.fileExists(atPath: url.path) {
                if let player {
                    VideoPlayer(player: player)
                        .frame(height: project.format == .vertical ? 380 : 200)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Button { player = AVPlayer(url: url); player?.play() } label: {
                        ZStack {
                            thumbnail
                            Image(systemName: "play.circle.fill").font(.system(size: 48)).foregroundStyle(.white.opacity(0.9))
                        }
                    }.buttonStyle(.plain)
                }
                HStack {
                    ShareLink(item: url) { Label("Condividi", systemImage: "square.and.arrow.up") }
                    Spacer()
                    if project.status == .rendered {
                        Button { Task { await chat.send("pubblica", store: store) } } label: { Label("Pubblica", systemImage: "arrow.up.to.line") }
                            .disabled(store.working)
                    }
                    if let id = project.youtubeVideoId, let u = URL(string: "https://youtu.be/\(id)") {
                        Link(destination: u) { Label("YouTube", systemImage: "play.rectangle") }
                    }
                }.font(.footnote)
            } else {
                HStack { thumbnail.frame(width: 90); VStack(alignment: .leading) {
                    Text(project.youtubeTitle).font(.footnote.bold()).lineLimit(2)
                    Text(project.status.label + (project.isLong ? " · video lungo" : " · Short")).font(.caption).foregroundStyle(.secondary)
                } }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private var thumbnail: some View {
        if let t = project.thumbnailFile, let img = UIImage(contentsOfFile: store.videosDir.appendingPathComponent(t).path) {
            Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: project.format == .vertical ? 260 : 180)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)).frame(height: 120)
                .overlay(Image(systemName: "film").font(.title))
        }
    }
}

/// I passi di lavoro dal vivo (come gli strumenti che si vedono lavorare in una chat con un assistente).
private struct WorkingSteps: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let since: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(store.logs.filter { $0.date >= since }.suffix(8)) { l in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "checkmark.circle").font(.caption2).foregroundStyle(.green)
                    Text("**\(l.agent)** \(l.message)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            HStack(spacing: 8) {
                ProgressView()
                Text(store.busy ?? (chat.thinking ? "Sto pensando…" : "Lavoro…")).font(.caption.bold())
                if store.busy != nil, store.progress > 0 { Text("\(Int(store.progress * 100))%").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Anteprima di quello che l'AI sta guardando: miniatura per i video YouTube, pagina vera (ridotta) per i siti.
/// Tocca "Apri" per navigarla tu nel browser dell'app.
private struct LinkPreview: View {
    let url: URL
    let open: () -> Void

    private var youTubeId: String? {
        guard LinkReader.isYouTube(url) else { return nil }
        if url.host?.contains("youtu.be") == true { return url.pathComponents.dropFirst().first }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if let id = youTubeId, let thumb = URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg") {
                    AsyncImage(url: thumb) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.06) }
                        .frame(height: 180).clipped()
                        .overlay(Image(systemName: "play.circle.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.9)))
                } else {
                    WebSnapshot(url: url).frame(height: 220).allowsHitTesting(false)
                }
                Text("Anteprima").font(.caption2.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule()).padding(8)
            }
            HStack {
                Image(systemName: youTubeId == nil ? "safari" : "play.rectangle")
                Text(url.host ?? url.absoluteString).lineLimit(1)
                Spacer()
                Button("Apri", action: open)
            }
            .font(.caption).padding(10)
        }
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}

/// La pagina vera, caricata in un WKWebView senza interazione (come un'anteprima dal vivo).
private struct WebSnapshot: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.mediaTypesRequiringUserActionForPlayback = .all
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.scrollView.isScrollEnabled = false
        v.isUserInteractionEnabled = false
        v.load(URLRequest(url: url, timeoutInterval: 15))
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

/// Il "browser dell'AI": quando l'AI legge una pagina la vedi qui dal vivo, che scorre come se la stesse leggendo,
/// con un cursore che segue la lettura. Solo lettura di pagine pubbliche: niente accessi ai tuoi account,
/// niente clic su YouTube (quello passa solo dall'API ufficiale).
@MainActor
final class AgentBrowser: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = AgentBrowser()
    @Published var url: URL?
    @Published var title = ""
    @Published var cursor = CGPoint(x: 0.5, y: 0.3)
    @Published var expanded = true
    let web: WKWebView
    private var reading: Task<Void, Never>?

    override init() {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.mediaTypesRequiringUserActionForPlayback = .all
        web = WKWebView(frame: .zero, configuration: cfg)
        super.init()
        web.navigationDelegate = self
        web.isUserInteractionEnabled = false
    }

    /// Mostra la pagina e la "legge": scorre piano fino in fondo (massimo ~25 s).
    func show(_ u: URL) {
        url = u
        title = u.host ?? u.absoluteString
        expanded = true
        reading?.cancel()
        web.load(URLRequest(url: u, timeoutInterval: 20))
    }

    func close() { reading?.cancel(); web.stopLoading(); url = nil }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let t = webView.title, !t.isEmpty { title = t }
        read()
    }

    private func read() {
        reading?.cancel()
        reading = Task { @MainActor in
            for step in 0..<50 {
                if Task.isCancelled { return }
                let h = (try? await web.evaluateJavaScript("document.body.scrollHeight - window.innerHeight")) as? Double ?? 0
                let y = (try? await web.evaluateJavaScript("window.scrollY")) as? Double ?? 0
                if h <= 0 || y >= h - 2 { break }
                _ = try? await web.evaluateJavaScript("window.scrollBy({top: window.innerHeight * 0.18, behavior: 'smooth'})")
                withAnimation(.easeInOut(duration: 0.45)) {
                    cursor = CGPoint(x: 0.2 + 0.6 * Double((step * 37) % 10) / 10, y: 0.3 + 0.4 * Double(step % 4) / 4)
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }
}

/// Il pannello "Anteprima" in cima alla chat (si chiude o si riduce).
private struct LivePreviewPanel: View {
    @ObservedObject var eye = AgentBrowser.shared
    @State private var browser: BrowserLink?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text("Anteprima").font(.caption.bold())
                Text(eye.title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if let u = eye.url { Button { browser = BrowserLink(url: u) } label: { Image(systemName: "arrow.up.right.square") } }
                Button { withAnimation { eye.expanded.toggle() } } label: { Image(systemName: eye.expanded ? "chevron.up" : "chevron.down") }
                Button { eye.close() } label: { Image(systemName: "xmark") }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            if eye.expanded {
                GeometryReader { g in
                    ZStack(alignment: .topLeading) {
                        WebHost(web: eye.web)
                        Image(systemName: "cursorarrow").font(.title3).foregroundStyle(.white).shadow(radius: 2)
                            .position(x: g.size.width * eye.cursor.x, y: g.size.height * eye.cursor.y)
                    }
                }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 10).padding(.bottom, 8)
            }
        }
        .background(Color.white.opacity(0.05))
        .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
    }
}

private struct WebHost: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
