import AVKit
import SwiftUI
import WebKit

struct ProjectsView: View {
    @EnvironmentObject var store: AppStore
    @State private var daTogliere: VideoProject?
    /// Anche i video rimasti di un canale tolto: se non si vedono non si possono nemmeno cancellare.
    private var gruppi: [(id: UUID, titolo: String, video: [VideoProject])] {
        let c = store.channels.map { ch in (id: ch.id, titolo: ch.title, video: store.projects.filter { $0.channelId == ch.id }) }, noti = Set(store.channels.map(\.id)), soli = store.projects.filter { !noti.contains($0.channelId) }
        return soli.isEmpty ? c : c + [(id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!, titolo: "Senza canale", video: soli)]
    }
    var body: some View {
        NavigationStack {
            List {
                if store.projects.isEmpty {
                    Text("Nessun video. Scrivi una domanda in Chat, per esempio \"perche' il cielo e' blu\".").foregroundStyle(.secondary)
                }
                ForEach(gruppi, id: \.id) { g in
                    let items = g.video
                    if !items.isEmpty {
                        Section(g.titolo) {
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
                                .swipeActions { Button { daTogliere = p } label: { Label("Cancella", systemImage: "trash") }.tint(.red) }
                                .contextMenu { Button(role: .destructive) { daTogliere = p } label: { Label("Cancella video", systemImage: "trash") } }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Video")
            .alert("Cancellare questo video?", isPresented: Binding(get: { daTogliere != nil }, set: { if !$0 { daTogliere = nil } }), presenting: daTogliere) { p in
                Button("Cancella", role: .destructive) { store.cancellaVideo(p.id) }
                Button("Annulla", role: .cancel) {}
            } message: { p in Text(store.cosaSiPerde(video: p)) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Ingranaggio() } }
            .navigationDestination(for: UUID.self) { EditorView(projectId: $0) }
        }
    }
}

/// Editor di un video. Si apre sul video: in alto si guarda e si cambia una scena per volta, in fondo c'e' il tasto che serve adesso.
/// Copertina e tutto il resto stanno in gruppi chiusi, e ricordano se c'e' qualcosa da guardare.
struct EditorView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var gestione = Gestione.shared
    @ObservedObject private var schede = SchedeGiro.shared
    let projectId: UUID
    @State private var p = VideoProject(channelId: UUID(), topic: "")
    @State private var base = VideoProject(channelId: UUID(), topic: "")      // com'era quando l'ho letto: vedi UnisciVideo
    @State private var showPreview = false
    @State private var browser: BrowserLink?
    @State private var aperti: Set<Gruppo> = []
    @State private var chiedoPubblica = false
    @State private var cancello = false
    @Environment(\.dismiss) private var chiudi
    @State private var haScheda = true

    enum Gruppo: String { case copertina, altro, youtube, avvisi, rifai, aspetto, lingue, prima }

    /// Quello salvato adesso: stato, avvisi e file possono cambiare mentre l'Editor e' aperto.
    private var vivo: VideoProject { store.projects.first { $0.id == projectId } ?? p }
    private var file: URL? { store.videoURL(vivo).flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil } }
    private var collegato: Bool { store.channel(p.channelId)?.isConnected ?? false }
    private var carica: Bool { store.inCaricamento.contains(projectId) }

    var body: some View {
        ScrollViewReader { r in
            Form {
                if p.giro == true { Section { MontaggioView(projectId: projectId, dopo: reload) } } else { vecchio }
                if let e = vivo.lastError { Section { Text(e).font(.footnote).foregroundStyle(vivo.status == .failed ? .red : .orange) } }
                if vivo.fatto, let file { Section { ShareLink(item: file) { Label("Condividi / Salva nel rullino", systemImage: "square.and.arrow.up") } } }
                if vivo.fatto, file != nil, vivo.youtubeVideoId == nil { PubblicareSection(project: vivo, prima: save, dopo: reload) }
                testata(.copertina, "Copertina", "photo.artframe")
                if aperti.contains(.copertina) { CopertineSection(projectId: projectId) }
                testata(.altro, "Altro", "ellipsis.circle", nota: "Titolo e uscita, avvisi e fonti, rifallo meglio")
                if aperti.contains(.altro) { altro }
            }
            .safeAreaInset(edge: .bottom) { fondo { apriAvvisi(r) } }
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

    // MARK: il tasto in fondo

    private func fondo(_ avvisi: @escaping () -> Void) -> some View {
        let v = vivo, t = TastoVideo.adesso(lavora: store.working || carica, pronto: v.fatto, file: file != nil, suYouTube: v.youtubeVideoId != nil, collegato: collegato)
        return VStack(spacing: 8) {
            if AvvisoCorto.testo(v) != nil { Button(action: avvisi) { AvvisoCorto(project: v) }.buttonStyle(.plain).accessibilityHint("Apre avvisi e fonti") }
            switch t {
            case .aspetta:
                HStack(spacing: 10) { ProgressView(); Text(schede.lavoro[projectId] ?? (carica ? "Carico il video su YouTube" : store.busy ?? "Sto lavorando")).font(.footnote).lineLimit(2) }.frame(maxWidth: .infinity, minHeight: 44)
            case .fallo: grande("Fallo", fallo).disabled(p.giro == true ? !haScheda : p.shots.isEmpty)
            case .pubblica: grande("Pubblica") { save(); chiedoPubblica = true }
            case .condividi: if let file { ShareLink(item: file) { Text("Condividi").bold().frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large) }
            case .apri: grande("Apri su YouTube") { if let id = v.youtubeVideoId { browser = BrowserLink(url: YouTubeLinks.video(id)) } }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
        // prima di mandarlo fuori si chiede sempre, con gli avvisi sotto gli occhi
        .confirmationDialog("Lo carico su YouTube?", isPresented: $chiedoPubblica, titleVisibility: .visible) {
            Button("Si', caricalo", action: pubblica)
            Button("Annulla", role: .cancel) {}
        } message: {
            Text([Pubblicazione.consiglio(vivo), vivo.tenuto == true ? "L'avevi tenuto da parte: se l'hai gia' pubblicato tu, uscirebbe due volte." : nil, vivo.publishAt.map { "Esce il \($0.formatted(date: .abbreviated, time: .shortened))." }, "Canale: \(store.channel(p.channelId)?.title ?? "")."].compactMap { $0 }.joined(separator: "\n"))
        }
    }
    private func grande(_ t: String, _ fai: @escaping () -> Void) -> some View {
        Button(action: fai) { Text(t).bold().frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large)
    }
    private func fallo() {
        save()
        let q = p
        Task { await store.render(store.projects.first { $0.id == projectId } ?? q); reload() }
    }
    private func pubblica() {
        save()
        if let d = p.publishAt, d < Date() { store.errorMessage = "L'ora di uscita e' gia' passata: scegline un'altra, oppure togli la programmazione."; return }
        let q = p
        Task { await store.upload(q, dallUtente: true); reload() }
    }
    private func apriAvvisi(_ r: ScrollViewProxy) {
        aperti.formUnion([.altro, .avvisi])
        Task { try? await Task.sleep(nanoseconds: 150_000_000); withAnimation { r.scrollTo(Gruppo.avvisi, anchor: .top) } }      // prima la riga deve esserci
    }

    // MARK: gruppi chiusi

    private func testata(_ g: Gruppo, _ titolo: String, _ icona: String, nota: String? = nil, avviso: Bool = false) -> some View {
        let su = aperti.contains(g)
        return Section {
            Button { withAnimation { if su { aperti.remove(g) } else { aperti.insert(g) } } } label: {
                HStack {
                    Label { VStack(alignment: .leading, spacing: 2) { Text(titolo); if let nota, !su { Text(nota).font(.caption).foregroundStyle(.secondary) } } } icon: { Image(systemName: icona) }
                    Spacer()
                    if avviso { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
                    Image(systemName: su ? "chevron.up" : "chevron.down").font(.footnote).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(su ? "Aperto" : "Chiuso")
            .id(g)
        }
    }

    @ViewBuilder private var altro: some View {
        testata(.youtube, "Titolo e uscita", "text.badge.checkmark", nota: vivo.publishAt.map { "Esce il \($0.formatted(date: .abbreviated, time: .shortened))" })
        if aperti.contains(.youtube) { youtube }
        testata(.avvisi, "Avvisi e fonti", "checkmark.shield", avviso: AvvisoCorto.testo(vivo) != nil)
        if aperti.contains(.avvisi) { avvisi }
        testata(.rifai, "Rifallo", "wand.and.stars")
        if aperti.contains(.rifai) { rifai }
        if p.giro != true {
            testata(.aspetto, "Aspetto", "paintpalette")
            if aperti.contains(.aspetto) { aspetto }
        }
        if haLingue {
            testata(.lingue, "Altre lingue", "character.bubble")
            if aperti.contains(.lingue) { LingueVideoSection(projectId: projectId) }
        }
        if !vivo.fatto, let file {
            testata(.prima, "Il video di prima", "clock.arrow.circlepath")
            if aperti.contains(.prima) {
                Section {
                    VideoFinito(url: file, altezza: p.format == .vertical ? 380 : 200)
                    ShareLink(item: file) { Label("Condividi / Salva nel rullino", systemImage: "square.and.arrow.up") }
                    if vivo.youtubeVideoId == nil { Button { save(); chiedoPubblica = true } label: { Label("Carica questo su YouTube", systemImage: "icloud.and.arrow.up") }.disabled(store.working || carica || !collegato) }
                } footer: { Text("E' la versione fatta prima delle ultime modifiche.") }
            }
        }
        Section { Button("Cancella questo video", role: .destructive) { cancello = true } }
            .alert("Cancellare questo video?", isPresented: $cancello) {
                Button("Cancella", role: .destructive) { store.cancellaVideo(projectId); chiudi() }
                Button("Annulla", role: .cancel) {}
            } message: { Text(store.cosaSiPerde(video: vivo)) }
    }
    private var haLingue: Bool { store.channel(p.channelId).map { !Traduttore.richieste($0).isEmpty } == true && !p.shots.isEmpty }

    private var youtube: some View {
        Section {
            TextField("Titolo", text: $p.youtubeTitle, axis: .vertical)
            TextField("Descrizione", text: $p.description, axis: .vertical).lineLimit(3...8)
            TextField("Tag (separati da virgola)", text: Binding(
                get: { p.tags.joined(separator: ", ") },
                set: { p.tags = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
            Toggle("Programma la pubblicazione", isOn: Binding(get: { p.publishAt != nil }, set: { p.publishAt = $0 ? Date().addingTimeInterval(86400) : nil }))
            if p.publishAt != nil {
                DatePicker("Pubblica il", selection: Binding(get: { p.publishAt ?? Date() }, set: { p.publishAt = $0 }), in: Date()...)
            }
            if let id = vivo.youtubeVideoId {
                Button { browser = BrowserLink(url: URL(string: "https://studio.youtube.com/video/\(id)/edit")!) } label: { Label("Modifica in YouTube Studio", systemImage: "slider.horizontal.3") }
                if let v = vivo.views { LabeledContent("Visualizzazioni", value: "\(v) · \(vivo.likes ?? 0) like") }
            }
        } footer: { Text("Su YouTube il video viene segnato come contenuto sintetico (voce AI), come richiesto dalle regole della piattaforma.") }
    }

    @ViewBuilder private var avvisi: some View {
        Section {
            if vivo.youtubeVideoId == nil, let c = Pubblicazione.consiglio(vivo) { Label(c, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
            if let f = p.fuoriCatalogo { Label(f, systemImage: "cube.transparent").font(.footnote) }
            if vivo.youtubeVideoId == nil { OriginalitaRow(project: p, store: store) }
            if p.giro == true { ControlliGiro(projectId: projectId) }
        }
        RegoleVideoSection(project: p)
    }

    @ViewBuilder private var rifai: some View {
        if p.giro == true { MiglioraSection(projectId: projectId, prima: save) { reload() }.disabled(store.working || !haScheda) }
        Section {
            if vivo.fatto { Button(action: fallo) { Label("Rifai il video", systemImage: "film") }.disabled(store.working || p.shots.isEmpty) }
            if p.giro != true { MacFalloButton(project: p, store: store, prima: save, dopo: reload).disabled(store.working || p.shots.isEmpty) }
            if !vivo.fatto, p.giro != true { Text("Cambia le scene qui sopra, poi tocca Fallo.").font(.footnote).foregroundStyle(.secondary) }
        }
        if p.giro == true { TieniEsempio(projectId: projectId) }
    }

    private var aspetto: some View {
        Section {
            Picker("Formato", selection: $p.format) { ForEach(VideoFormat.allCases) { Text($0.label).tag($0) } }
            ProjectLookRows(p: $p)
            Stepper("Variante casuale: \(p.seed)", value: $p.seed, in: 1...9999)
        }
    }

    // MARK: i video con le scene di prima

    @ViewBuilder private var vecchio: some View {
        Section {
            if vivo.fatto, let file { VideoFinito(url: file, altezza: p.format == .vertical ? 380 : 200) }
            Button { save(); showPreview = true } label: { Label("Anteprima", systemImage: "eye").bold() }.disabled(store.working || p.shots.isEmpty)
        }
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
            Text("La durata di ogni scena si adatta alla voce mentre faccio il video.")
        }
    }

    private func reload() {
        if let x = store.projects.first(where: { $0.id == projectId }) { base = x; p = store.withLook(x) }
        if p.giro == true { haScheda = store.cartellaGiro(projectId)?.lavoro?.scena != nil }
    }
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
