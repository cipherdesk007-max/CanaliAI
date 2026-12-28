import AVKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Chat con l'AI del telefono, nello stile di una chat con un assistente: una conversazione per canale piu' quella generale,
/// i tuoi messaggi in bolla a destra, le risposte a tutta larghezza, i lavori come schede vive (AttivitaView.swift).
struct ChatView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    @ObservedObject var eye = AgentBrowser.shared
    @AppStorage("browserMode") private var browserMode = false
    @State private var text = ""
    /// Quello che stavi scrivendo nelle altre conversazioni.
    @State private var bozze: [UUID: String] = [:]
    @State private var elenco = false
    @State private var scheda: SchedaAperta?
    @State private var browser: BrowserLink?
    @FocusState private var focused: Bool
    // foto e video da mandare
    @State private var allegati: [ChatMedia] = []
    @State private var scelti: [PhotosPickerItem] = []
    @State private var apriFoto = false
    @State private var apriFile = false
    @State private var preparo = false
    @State private var canale: UUID?

    private var qui: Conversazione? { chat.conversazione(chat.aperta) }
    /// Il canale di questa conversazione (nil = generale).
    private var canaleQui: Channel? { store.channel(chat.aperta) }
    private var lavoraQui: Bool { chat.corrente?.conversazione == chat.aperta }
    private var suggestions: [String] {
        canaleQui == nil ? ["Fammi uno Short sull'intelligenza artificiale", "Video lungo su come funziona ChatGPT",
                            "Come vanno i video?", "Pubblica l'ultimo", "Crea il canale AI"]
            : (canaleQui?.istruzioni?.approvate == nil ? ["Istruisci il canale"] : []) + ["Fai uno Short", "Fai un video lungo", "Organizza la settimana", "Come vanno i video?", "Pubblica l'ultimo"]
    }

    var body: some View {
        NavigationStack {
            contenuto
            .overlay { if elenco { ElencoConversazioni(aperto: $elenco) } }
            .onAppear { USBLink.shared.start(); chat.collega(store); Battito.parti() }
            .onChange(of: eye.url == nil) { collegaPagina() }
            .onChange(of: eye.acting) { if eye.acting { focused = false } }     // parte l'AI: via la tastiera, il pannello torna alto
            .onChange(of: chat.aperta) { vecchia, nuova in
                bozze[vecchia] = text
                text = bozze[nuova] ?? ""
                canale = nil
            }
            .photosPicker(isPresented: $apriFoto, selection: $scelti, maxSelectionCount: 5, matching: .any(of: [.images, .videos]))
            .onChange(of: scelti) { if !scelti.isEmpty { let s = scelti; scelti = []; Task { await dalRullino(s) } } }
            .sheet(isPresented: $apriFile) {
                PartPicker(tipi: [.image, .movie, .video]) { u in apriFile = false; if !u.isEmpty { Task { await daFile(u) } } }.ignoresSafeArea()
            }
            .navigationTitle(qui?.titolo ?? "Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { tastoElenco }
                ToolbarItem(placement: .topBarTrailing) { Ingranaggio() }
                if let c = canaleQui {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { ChannelSettingsView(channelId: c.id) } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel("Impostazioni del canale")
                    }
                }
            }
            .sheet(item: $scheda) { AnteprimaAttivita(id: $0.id) }
            .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
        }
    }

    private var contenuto: some View {
        VStack(spacing: 0) {
            if eye.url != nil || eye.question != nil { LivePreviewPanel() }
            ModelBanner()
            USBBanner()
            AttesaTelefono()
            conversazione
            if lavoraQui { StaPensando(attivita: chat.messages.di(chat.aperta).last { $0.attivita?.stato == .inCorso }?.attivita).padding(.horizontal, 16).padding(.vertical, 6) }
            CodaMessaggi { text = $0; focused = true }
            if qui?.archiviata == nil && text.isEmpty && !lavoraQui && allegati.isEmpty {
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
            if qui?.archiviata == nil { inputBar }
            else { Text("Questo canale non c'è più: puoi rileggere la conversazione, non scriverci.").font(.footnote).foregroundStyle(.secondary).padding() }
        }
    }

    /// Messaggi e schede della conversazione aperta.
    private var conversazione: some View {
        let messaggi = chat.messages.di(chat.aperta)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if messaggi.isEmpty { ChatVuota(titolo: qui?.titolo ?? "Chat") }
                    ForEach(messaggi) { m in
                        if let a = m.attivita {
                            SchedaAttivita(attivita: a) { tocca(m) }.id(m.id)
                        } else if let l = m.lavoro {
                            SchedaLavoro(id: l, browser: $browser).id(m.id)
                        } else {
                            MessageRow(message: m, browser: $browser).id(m.id)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            // niente animazione, e la rotellina sta fuori dalla lista: con un messaggio lungo le due cose insieme facevano ridisegnare SwiftUI
            // all'infinito e l'app restava bloccata (provato sul telefono simulato, prova "Chat: messaggio lungo")
            .onChange(of: messaggi.count) { proxy.scrollTo(messaggi.last?.id, anchor: .bottom) }
            .onChange(of: chat.aperta) { proxy.scrollTo(messaggi.last?.id, anchor: .bottom) }
            .onAppear { proxy.scrollTo(messaggi.last?.id, anchor: .bottom) }
            .guidaLavori()
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            BrowserModeButton()
            Menu {
                Button { apriFoto = true } label: { Label("Foto o video dal rullino", systemImage: "photo.on.rectangle") }
                Button { apriFile = true } label: { Label("Foto o video da File", systemImage: "folder") }
            } label: {
                Image(systemName: "plus.circle.fill").font(.system(size: 30)).foregroundStyle(.secondary)
            }
            .disabled(preparo || allegati.count >= 5)
            .accessibilityLabel("Aggiungi foto o video")
            TextField(allegati.isEmpty ? (eye.inCompito ? "Aggiungi un'istruzione, o \"ferma\"" : browserMode ? "Cosa faccio in questa pagina? O cosa cerco?" : "Scrivi a YT Manager AI… (anche un link)") : "Vuoi dirmi qualcosa? (facoltativo)", text: $text, axis: .vertical)
                .lineLimit(1...6)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
            if lavoraQui {
                Button { chat.fermaRisposta() } label: {
                    Image(systemName: chat.fermando ? "hourglass.circle" : "stop.circle.fill").font(.system(size: 32)).foregroundStyle(.red)
                }
                .disabled(chat.fermando)
                .accessibilityLabel("Ferma")
            }
            if !lavoraQui || !vuoto {
                // si puo' sempre scrivere: se l'app lavora il messaggio va in coda
                Button { send(text) } label: { Image(systemName: "arrow.up.circle.fill").font(.system(size: 32)) }
                    .disabled(vuoto || preparo)
                    .accessibilityLabel(chat.thinking || store.busy != nil ? "Metti in coda" : "Invia")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.bar)
    }

    private var tastoElenco: some View {
        Button { focused = false; withAnimation { elenco.toggle() } } label: {
            Image(systemName: "sidebar.left").overlay(alignment: .topTrailing) {
                if chat.conversazioni.contains(where: { chat.nonLetti($0) > 0 }) { Circle().fill(Color.red).frame(width: 8, height: 8).offset(x: 3, y: -3) }
            }
        }
        .accessibilityLabel("Conversazioni")
    }

    /// Una pagina aperta col mappamondo si collega alla conversazione che stai guardando.
    private func collegaPagina() {
        if eye.url == nil { eye.conversazione = nil } else if eye.conversazione == nil { eye.conversazione = chat.aperta }
    }

    private var vuoto: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && allegati.isEmpty }

    private func send(_ s: String) {
        let m = allegati
        text = ""
        allegati = []
        chat.invia(s, media: m, canale: m.isEmpty ? nil : canaleScelto?.id, store: store)
    }

    /// Browser: si apre il pannello con la freccia. Il resto: l'anteprima viva.
    private func tocca(_ m: ChatMessage) {
        guard let a = m.attivita else { return }
        if a.tipo == .browser, chat.apriBrowser(a.link, store: store) { return }
        scheda = SchedaAperta(id: m.id)
    }

    // MARK: foto e video

    private var canaleScelto: Channel? { canale.flatMap { store.channel($0) } ?? canaleQui ?? store.channels.first }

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
    @State private var chiediOra = false
    @State private var ora = Date()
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
                Text(Self.markdown(Accenti.mostra(message.text))).textSelection(.enabled)
                if let l = message.link, let u = URL(string: l) {
                    LinkPreview(url: u) { if !chat.apriPagina(u, store: store) { browser = BrowserLink(url: u) } }
                }
                if let media = message.media {
                    HStack(spacing: 6) { ForEach(media.prefix(3)) { MediaThumb(media: $0, lato: media.count == 1 ? 260 : 100) } }
                    HStack(spacing: 6) { ForEach(media.dropFirst(3)) { MediaThumb(media: $0, lato: 100) } }
                }
                if !inScheda, let path = message.image, let img = UIImage(contentsOfFile: store.docs.appendingPathComponent(path).path) {
                    Image(uiImage: img).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .contextMenu { ShareLink(item: store.docs.appendingPathComponent(path)) }
                }
                if let id = message.projectId, let p = store.projects.first(where: { $0.id == id }) {
                    if !cartaDopo { VideoCard(project: p, sceglie: message.uscita != nil) }
                    if let x = message.uscita, p.status == .rendered, chat.caricamenti[p.id] == nil { sceltaUscita(x) }
                }
                if let t = message.tasti, !t.voci.isEmpty { TastiMessaggio(message: message, tasti: t) }
                if let a = message.aiuto { AiutoRiga(scheda: a) }
                if message.record != nil || message.projectId != nil {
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

    /// La figura della scheda e' gia' dentro la carta del video: non si mostra due volte.
    private var inScheda: Bool { message.tasti?.tipo == .scheda && message.projectId != nil }
    /// Lo stesso video ha una carta piu' sotto (la scheda, o "quando esce"): qui resta solo il testo.
    private var cartaDopo: Bool {
        guard let i = chat.messages.lastIndex(where: { $0.id == message.id }) else { return false }
        return chat.messages[(i + 1)...].contains { $0.projectId == message.projectId && $0.conversazione == message.conversazione && $0.attivita == nil && ($0.uscita != nil || $0.tasti?.tipo == .scheda) }
    }

    /// Una scelta sola: quando esce.
    private func sceltaUscita(_ x: SceltaUscita.Proposta) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Programmo per \(SceltaUscita.detta(x.quando))") { chat.tastoUscita(.consigliato, message.id, store: store) }.buttonStyle(.borderedProminent)
            HStack(spacing: 8) {
                Button("Pubblico adesso") { chat.tastoUscita(.adesso, message.id, store: store) }
                Button("Altro orario") { chiediOra = true }
                Button("Lo tengo") { chat.tastoUscita(.tieni, message.id, store: store) }
            }.buttonStyle(.bordered)
        }
        .font(.footnote).controlSize(.small)
        .sheet(isPresented: $chiediOra) {
            NavigationStack {
                DatePicker("Quando esce", selection: $ora, in: Date().addingTimeInterval(SceltaUscita.anticipo + 60)...Date().addingTimeInterval(365 * 86_400))
                    .datePickerStyle(.graphical).padding()
                    .navigationTitle("Quando esce").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiediOra = false } }
                        ToolbarItem(placement: .confirmationAction) { Button("Programma") { chiediOra = false; chat.tastoUscita(.programma(ora, nota: nil), message.id, store: store) } }
                    }
            }.presentationDetents([.large])
        }
        .onAppear { ora = x.quando }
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

/// Il video in chat. Finito: si guarda, si condivide, si pubblica. Prima: la prima figura, e toccandola l'anteprima.
private struct VideoCard: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let project: VideoProject
    /// Sotto ci sono gia' i tasti con la scelta di quando.
    var sceglie = false
    @ObservedObject private var schede = SchedeGiro.shared
    @State private var player: AVPlayer?
    @State private var figura: UIImage?
    @State private var guarda = false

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
                    if project.status == .rendered, project.youtubeVideoId == nil {
                        Button {
                            if store.channel(project.channelId)?.guidato == true { Gestione.shared.daPubblicare = .init(id: project.id) } else { chat.pubblica(project, store: store) }
                        } label: { Label("Pubblica", systemImage: "arrow.up.to.line") }
                    }
                    if let id = project.youtubeVideoId, let u = URL(string: "https://youtu.be/\(id)") {
                        Link(destination: u) { Label("YouTube", systemImage: "play.rectangle") }
                    }
                }.font(.footnote)
            } else {
                HStack(alignment: .top, spacing: 12) {
                    if let figura {
                        Button { guarda = true } label: {
                            Image(uiImage: figura).resizable().scaledToFill().frame(width: 108, height: 192).clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay { Image(systemName: "play.circle.fill").font(.system(size: 36)).foregroundStyle(.white.opacity(0.9)).shadow(radius: 4) }
                        }
                        .buttonStyle(.plain).accessibilityLabel("Guarda l'anteprima")
                    } else { thumbnail.frame(width: 90) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(project.youtubeTitle).font(.subheadline.bold()).lineLimit(4)
                        Text(project.status.label + (project.isLong ? " · video lungo" : " · Short")).font(.caption).foregroundStyle(.secondary)
                        if let a = schede.lavoro[project.id] { HStack(spacing: 6) { ProgressView().controlSize(.mini); Text(a).font(.caption).foregroundStyle(.secondary) } }
                    }
                }
            }
            if !sceglie { AvvisoCorto(project: project) }
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        // appena le figure ci sono la prima prende il posto dell'icona
        .task(id: schede.giro) {
            guard project.giro == true, !project.fatto, let c = store.cartellaGiro(project.id), let m = c.lavoro?.scena?.immagini.first(where: { c.c_e($0.id + ".jpg") }) else { figura = nil; return }
            figura = FotoScheda.piccola(c.file(m.id + ".jpg"))
        }
        .sheet(isPresented: $guarda) { AnteprimaVideoView(projectId: project.id).environmentObject(store) }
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

/// Un link in chat: una riga leggera, con la miniatura solo per i video YouTube. Prima ogni link teneva viva una pagina web sua: memoria e calore.
/// La pagina si apre nell'unico browser dell'app, quello in cima alla chat.
private struct LinkPreview: View {
    let url: URL
    let open: () -> Void

    private var youTubeId: String? {
        guard LinkReader.isYouTube(url) else { return nil }
        if url.host?.contains("youtu.be") == true { return url.pathComponents.dropFirst().first }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                if let id = youTubeId, let thumb = URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg") {
                    AsyncImage(url: thumb) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.06) }
                        .frame(width: 96, height: 54).clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "globe").foregroundStyle(.secondary).frame(width: 36, height: 36)
                }
                Text(url.host ?? url.absoluteString).font(.footnote).lineLimit(1)
                Spacer(minLength: 0)
                Text("Apri").font(.footnote.bold())
            }
            .padding(10)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Apri \(url.host ?? "la pagina")")
    }
}
