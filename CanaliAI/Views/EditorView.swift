import AVKit
import SwiftUI
import WebKit

struct ProjectsView: View {
    @EnvironmentObject var store: AppStore
    @State private var daTogliere: VideoProject?
    var body: some View {
        NavigationStack {
            List {
                if store.projects.isEmpty {
                    Text("Nessun video. Scrivi una domanda in Chat, per esempio \"perche' il cielo e' blu\".").foregroundStyle(.secondary)
                }
                ForEach(store.channels) { ch in
                    let items = store.projects.filter { $0.channelId == ch.id }
                    if !items.isEmpty {
                        Section(ch.title) {
                            ForEach(items) { p in
                                NavigationLink(value: p.id) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(p.youtubeTitle.isEmpty ? p.topic : p.youtubeTitle).font(.headline).lineLimit(2)
                                        HStack {
                                            Text(p.status.label)
                                            Text("·")
                                            Text(String(format: "%.0f s", p.totalDuration))
                                            Text("·")
                                            Text("\(p.shots.count) scene")
                                        }.font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .onDelete { idx in
                                daTogliere = idx.first.map { items[$0] }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Video")
            .confirmationDialog("Cancellare questo video?", isPresented: Binding(get: { daTogliere != nil }, set: { if !$0 { daTogliere = nil } }), titleVisibility: .visible, presenting: daTogliere) { p in
                Button("Cancella", role: .destructive) { store.cancellaVideo(p.id) }
                Button("Annulla", role: .cancel) {}
            } message: { p in Text(store.cosaSiPerde(video: p)) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Ingranaggio() } }
            .navigationDestination(for: UUID.self) { EditorView(projectId: $0) }
        }
    }
}

/// Editor di un video: metadati, scene (stile 3D, forma, narrazione, testo), anteprima, rendering, caricamento.
struct EditorView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var gestione = Gestione.shared
    let projectId: UUID
    @State private var p = VideoProject(channelId: UUID(), topic: "")
    @State private var base = VideoProject(channelId: UUID(), topic: "")      // com'era quando l'ho letto: vedi UnisciVideo
    @State private var showPreview = false
    @State private var browser: BrowserLink?
    @State private var player: AVPlayer?

    var body: some View {
        Form {
            Section("YouTube") {
                TextField("Titolo", text: $p.youtubeTitle, axis: .vertical)
                TextField("Descrizione", text: $p.description, axis: .vertical).lineLimit(3...8)
                TextField("Tag (separati da virgola)", text: Binding(
                    get: { p.tags.joined(separator: ", ") },
                    set: { p.tags = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
                Toggle("Programma la pubblicazione", isOn: Binding(get: { p.publishAt != nil }, set: { p.publishAt = $0 ? Date().addingTimeInterval(86400) : nil }))
                if p.publishAt != nil {
                    DatePicker("Pubblica il", selection: Binding(get: { p.publishAt ?? Date() }, set: { p.publishAt = $0 }), in: Date()...)
                }
            }

            if p.giro == true { SchedaGiroSection(projectId: projectId, prima: save, dopo: reload) } else {
            if let f = p.fuoriCatalogo { Label(f, systemImage: "cube.transparent").font(.footnote) }
            Section {
                ForEach($p.shots) { $shot in
                    ShotEditor(shot: $shot, index: p.shots.firstIndex(where: { $0.id == shot.id }) ?? 0)
                }
                .onDelete { p.shots.remove(atOffsets: $0) }
                .onMove { p.shots.move(fromOffsets: $0, toOffset: $1) }
                Button { p.shots.append(Shot(style: .flythrough)) } label: {
                    Label("Aggiungi scena", systemImage: "plus")
                }
            } header: {
                HStack { Text("Scene (\(p.shots.count))"); Spacer(); EditButton() }
            } footer: {
                Text("La durata di ogni scena si adatta alla voce durante il rendering.")
            }

            Section("Aspetto") {
                Picker("Formato", selection: $p.format) { ForEach(VideoFormat.allCases) { Text($0.label).tag($0) } }
                ProjectLookRows(p: $p)
                Stepper("Variante casuale: \(p.seed)", value: $p.seed, in: 1...9999)
                Button { save(); showPreview = true } label: { Label("Anteprima 3D dal vivo", systemImage: "eye") }
                    .disabled(store.working)
            }
            }

            Section("Produzione") {
                if p.giro != true {      // con la scheda c'e' "Fallo"
                    Button {
                        save()
                        Task { await store.render(p); reload() }
                    } label: { Label("Renderizza video (voce + 3D)", systemImage: "film") }
                    .disabled(store.working || p.shots.isEmpty)
                    MacFalloButton(project: p, store: store, prima: save, dopo: reload)
                        .disabled(store.working || p.shots.isEmpty)
                }

                if let url = store.videoURL(p), FileManager.default.fileExists(atPath: url.path) {
                    VideoPlayer(player: player).frame(height: p.format == .vertical ? 420 : 220)
                        .onAppear { player = AVPlayer(url: url) }
                    if p.youtubeVideoId == nil, let c = Pubblicazione.consiglio(p) {
                        Label(c, systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    if p.youtubeVideoId == nil { OriginalitaRow(project: p, store: store) }
                    ShareLink(item: url) { Label("Condividi / Salva nel rullino", systemImage: "square.and.arrow.up") }
                    Button {
                        save()
                        if let d = p.publishAt, d < Date() { store.errorMessage = "L'ora di uscita e' gia' passata: scegline un'altra, oppure togli la programmazione."; return }
                        Task { await store.upload(p, dallUtente: true); reload() }
                    } label: { Label("Carica su YouTube", systemImage: "icloud.and.arrow.up") }
                    .disabled(store.working || p.youtubeVideoId != nil || store.inCaricamento.contains(p.id) || !(store.channel(p.channelId)?.isConnected ?? false))
                }
                if let id = p.youtubeVideoId {
                    Button { browser = BrowserLink(url: YouTubeLinks.video(id)) } label: {
                        Label("Apri su YouTube", systemImage: "play.rectangle")
                    }
                    Button { browser = BrowserLink(url: URL(string: "https://studio.youtube.com/video/\(id)/edit")!) } label: {
                        Label("Modifica in YouTube Studio", systemImage: "slider.horizontal.3")
                    }
                    if let v = p.views { LabeledContent("Visualizzazioni", value: "\(v) · \(p.likes ?? 0) like") }
                }
                if let e = p.lastError { Text(e).font(.caption).foregroundStyle(.red) }
            }

            RegoleVideoSection(project: p)
            CopertineSection(projectId: projectId)
            LingueVideoSection(projectId: projectId)

            Section {
                Text("Su YouTube il video viene segnato come contenuto sintetico (voce AI), come richiesto dalle regole della piattaforma.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(p.topic)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .onDisappear(perform: save)
        .onChange(of: gestione.daPubblicare == nil) { if gestione.daPubblicare == nil { save(); reload() } }   // titolo e testo cambiati nell'anteprima
        .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
        .sheet(isPresented: $showPreview) {
            Anteprima3D(spec: SceneSpec(project: p), format: p.format)
                .ignoresSafeArea()
                .presentationDragIndicator(.visible)
        }
    }

    private func reload() { if let x = store.projects.first(where: { $0.id == projectId }) { base = x; p = store.withLook(x) } }
    private func save() {
        guard let latest = store.projects.first(where: { $0.id == projectId }), let ch = store.channel(p.channelId) else { return }
        // parte dalla versione salvata (l'autopilota puo' averla caricata o renderizzata nel frattempo)
        // e applica solo i campi cambiati qui
        var copy = latest
        copy.unisci(p, base: base)
        if copy.giro != true { RuleBook.enforce(&copy, channel: ch) }     // li' le scene vengono dalla scheda
        copy.status = copy.status == .uploaded ? .uploaded : (copy.videoFile == nil ? .draft : copy.status)
        p = copy; base = copy
        store.update(copy)
    }
}

struct ShotEditor: View {
    @Binding var shot: Shot
    let index: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Scena \(index + 1)").font(.subheadline.bold())
                Spacer()
                Text(String(format: "%.1f s", shot.duration)).font(.caption).foregroundStyle(.secondary)
            }
            Picker("Stile 3D", selection: $shot.style) { ForEach(shot.style == .orbs ? ShotStyle.allCases : ShotStyle.nuovi) { Text($0.label).tag($0) } }
            Picker("Oggetto", selection: $shot.object) {
                Text("Automatico (dalla frase)").tag(String?.none)
                ForEach(SceneObject.all) { o in Text(o.label).tag(String?.some(o.id)) }
            }
            Toggle("Mostra i numeri in grande", isOn: Binding(get: { shot.data != SceneData.none }, set: { shot.data = $0 ? nil : SceneData.none }))
            TextField("Narrazione (letta dalla voce)", text: $shot.narration, axis: .vertical)
            TextField("Titolo a schermo (max 6 parole)", text: $shot.title)
            TextField("Sottotitolo", text: $shot.subtitle).font(.caption)
        }
        .padding(.vertical, 4)
    }
}

/// Anteprima in tempo reale della scena (modalita' ?live del motore).
struct ScenePreview: UIViewRepresentable {
    let spec: SceneSpec
    let format: VideoFormat
    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black
        if let wv = try? SceneRenderer().previewWebView(spec: spec, format: format) {
            wv.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(wv)
            let aspect = format.points.width / format.points.height
            NSLayoutConstraint.activate([
                wv.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                wv.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                wv.widthAnchor.constraint(equalTo: wv.heightAnchor, multiplier: aspect),
                wv.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor),
                wv.heightAnchor.constraint(lessThanOrEqualTo: container.heightAnchor),
            ])
            let w = wv.widthAnchor.constraint(equalTo: container.widthAnchor); w.priority = .defaultHigh; w.isActive = true
        }
        return container
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
