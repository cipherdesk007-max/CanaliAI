import AVFoundation
import SwiftUI

struct ChannelsView: View {
    @EnvironmentObject var store: AppStore
    @State private var newTitle = ""
    @State private var showSetup = false
    @State private var browser: BrowserLink?
    @State private var daTogliere: Channel?
    @AppStorage("googleClientId") private var clientId = ""

    var body: some View {
        NavigationStack {
            List {
                OggiSection()
                Section {
                    Button {
                        if clientId.isEmpty { showSetup = true } else { Task { await store.connectChannel() } }
                    } label: {
                        Label("Collega un canale YouTube", systemImage: "person.crop.circle.badge.plus")
                    }
                    HStack {
                        TextField("Canale locale (senza YouTube)", text: $newTitle)
                        Button("Aggiungi") {
                            store.update(Channel(title: newTitle))
                            newTitle = ""
                        }.disabled(newTitle.isEmpty)
                    }
                    Button {
                        store.update(Channel.aiPreset())
                    } label: {
                        Label("Canale pronto: AI Spiegata (Shorts + video lunghi, in italiano)", systemImage: "brain.head.profile")
                    }
                } footer: {
                    Text("Ogni accesso collega un canale: Google ti chiede quale account e quale canale usare. Ripeti per collegarne altri. Il canale pronto sceglie da solo gli argomenti sull'intelligenza artificiale: poi collegalo a YouTube dalle sue impostazioni.")
                }

                Section {
                    Button { browser = BrowserLink(url: URL(string: "https://studio.youtube.com")!) } label: {
                        Label("YouTube Studio (accedi con i tuoi account)", systemImage: "safari")
                    }
                    Button { browser = BrowserLink(url: URL(string: "https://m.youtube.com")!) } label: {
                        Label("YouTube", systemImage: "play.rectangle")
                    }
                    Button { showSetup = true } label: {
                        Label(clientId.isEmpty ? "Configura YouTube (una volta sola)" : "Configurazione Google", systemImage: "key")
                    }
                } header: { Text("Browser") }

                Section("I tuoi canali") {
                    if store.channels.isEmpty { Text("Nessun canale").foregroundStyle(.secondary) }
                    ForEach(store.channels) { c in
                        NavigationLink(value: c.id) {
                            HStack(spacing: 12) {
                                AsyncImage(url: URL(string: c.thumbnailURL)) { $0.resizable() } placeholder: {
                                    Image(systemName: "sparkles.tv").resizable().scaledToFit().padding(8)
                                }
                                .frame(width: 44, height: 44).clipShape(Circle())
                                VStack(alignment: .leading) {
                                    Text(c.title).font(.headline)
                                    Text(c.isConnected ? c.accountEmail : "non collegato a YouTube")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if c.autopilot { Image(systemName: "bolt.fill").foregroundStyle(.yellow) }
                            }
                        }
                    }
                    .onDelete { idx in daTogliere = idx.first.map { store.channels[$0] } }
                }
            }
            .navigationTitle("Canali")
            // si perde tutto quello che c'e' dentro: lo dice coi numeri e lo fa solo col tuo si'
            .confirmationDialog("Togliere questo canale dall'app?", isPresented: Binding(get: { daTogliere != nil }, set: { if !$0 { daTogliere = nil } }), titleVisibility: .visible, presenting: daTogliere) { c in
                Button("Togli \"\(c.title)\"", role: .destructive) { store.removeChannel(c) }
                Button("Annulla", role: .cancel) {}
            } message: { c in Text(store.cosaSiPerde(canale: c)) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Ingranaggio() } }
            .sheet(isPresented: $showSetup) { GoogleSetupView() }
            .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
            .navigationDestination(for: UUID.self) { id in ChannelSettingsView(channelId: id) }
        }
    }
}

struct ChannelSettingsView: View {
    @EnvironmentObject var store: AppStore
    let channelId: UUID
    @State private var c = Channel(title: "")
    @State private var topic = ""
    @State private var testoMio = ""
    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var openProject: VideoProject?
    @State private var browser: BrowserLink?
    @StateObject private var preview = VoicePreview()

    var body: some View {
        Form {
            Section("Di cosa parla") {
                TextField("Nome", text: $c.title)
                TextField("Nicchia / argomento", text: $c.niche, axis: .vertical)
                TextField("Tono di voce", text: $c.tone)
                Picker("Lingua", selection: $c.language) {
                    ForEach(["it-IT", "en-US", "es-ES", "fr-FR", "de-DE", "pt-BR"], id: \.self) { Text($0) }
                }
            }
            Section("Istruzioni") { NavigationLink { IstruzioniView(id: channelId) } label: { IstruzioniRiga(id: channelId) } }
            TendenzeSection(channelId: channelId)
            Section("Chi decide i video") {
                ChiDecideRows(id: channelId)
                PilotaToggle(id: channelId, acceso: $c.autopilot)
            }
            Section("Quanti video") {
                QuantiVideoRows(c: $c)
            }
            OrariSection(c: $c)
            Section("Voce") {
                Picker("Voce", selection: $c.voiceIdentifier) {
                    Text("Naturale (consigliata)").tag("")
                    ForEach(SupertonicEngine.voices.filter { $0.id != SupertonicEngine.defaultVoice }) { Text("Naturale · \($0.label)").tag("supertonic:" + $0.id) }
                    ForEach(voices, id: \.identifier) { v in
                        Text("Apple · \(v.name) · \(v.quality == .premium ? "Premium" : v.quality == .enhanced ? "Migliorata" : "Base")").tag(v.identifier)
                    }
                }
                if VoiceEngine.isNatural(c.voiceIdentifier) { NaturalVoiceRow() }
                Button(preview.running ? "Preparo la voce…" : "Prova la voce") {
                    preview.play("Ogni notte, mentre la città dorme, milioni di messaggi attraversano l'oceano. E quasi nessuno lo sa!",
                                 voiceId: c.voiceIdentifier, language: c.language)
                }
                .disabled(preview.running || store.working)
                if let e = preview.problem { Text(e).font(.caption).foregroundStyle(.orange) }
                Button("Usa la mia Voce personale") { Task { await VoiceEngine.requestPersonalVoice(); reloadVoices() } }
                if !VoiceEngine.isNatural(c.voiceIdentifier), let warn = VoiceEngine.notice(voiceId: c.voiceIdentifier, language: c.language) {
                    Label(warn, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                } else if !VoiceEngine.isNatural(c.voiceIdentifier) {
                    Text("Altre voci: Impostazioni > Accessibilità > Contenuti letti e pronunciati > Voci.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Picker("Che video fa", selection: Binding(get: { c.contentMix }, set: { c.mix = $0 })) {
                    ForEach(ContentMix.allCases) { Text($0.label).tag($0) }
                }
                if c.contentMix == .shorts {
                    Picker("Formato", selection: $c.format) { ForEach(VideoFormat.allCases) { Text($0.label).tag($0) } }
                }
                ChannelLookRows(c: $c)
                Toggle("Musica di sottofondo generata", isOn: $c.music)
                Picker("Visibilita'", selection: $c.privacy) { ForEach(Privacy.allCases) { Text($0.label).tag($0) } }
            } header: { Text("Stile video") } footer: {
                Text("Aspetto automatico: lo decide l'argomento e non si ripete negli ultimi video. Lo puoi cambiare anche nel singolo video, nell'editor. Video lunghi: 4-6 minuti in 16:9, spiegati a capitoli (con i capitoli di YouTube nella descrizione). Gli Shorts sono sempre 9:16 quando il canale fa entrambi.")
            }
            RegoleCanaleSection(id: channelId)
            Section("Piano, memoria e canale") { GestioneRighe(id: channelId, regole: false) }
            Section("YouTube (browser interno)") {
                Button { browser = BrowserLink(url: YouTubeLinks.studio(c.youtubeChannelId)) } label: {
                    Label("Apri YouTube Studio", systemImage: "slider.horizontal.3")
                }
                Button { browser = BrowserLink(url: YouTubeLinks.analytics(c.youtubeChannelId)) } label: {
                    Label("Statistiche in Studio", systemImage: "chart.bar")
                }
                Button { browser = BrowserLink(url: YouTubeLinks.channel(c.youtubeChannelId)) } label: {
                    Label("Guarda il canale", systemImage: "play.rectangle")
                }
            }
            Section("Nuovo video") {
                TextField("Argomento (vuoto = lo sceglie lo Stratega)", text: $topic)
                Button {
                    saveSettings()
                    Task { openProject = await store.createProject(channel: c, topic: topic, kind: .short) }
                } label: { Label("Crea uno Short", systemImage: "wand.and.stars") }
                .disabled(store.working)
                NavigationLink {
                    ScrittoFuoriView(canale: c, fatto: { openProject = $0 }, argomento: topic)
                } label: { Label("Fallo scrivere a Claude (col tuo account)", systemImage: "text.bubble") }
                DisclosureGroup("Ho gia' il mio testo") {
                    TextField("Incolla qui il testo: lo leggo parola per parola", text: $testoMio, axis: .vertical).lineLimit(3...10)
                    Button {
                        saveSettings()
                        Task { if let p = await store.creaDalTesto(channel: c, testo: testoMio) { testoMio = ""; openProject = p } }
                    } label: { Label("Fai lo Short con questo testo", systemImage: "text.quote") }
                    .disabled(store.working || testoMio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Button {
                    saveSettings()
                    Task { openProject = await store.createProject(channel: c, topic: topic, kind: .long) }
                } label: { Label("Crea un video lungo (4-6 min, a capitoli)", systemImage: "film.stack") }
                .disabled(store.working)
            }
        }
        .navigationTitle(c.title)
        .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
        .onAppear {
            if let ch = store.channel(channelId) { c = ch }
            reloadVoices()
        }
        .onChange(of: c.language) { reloadVoices() }
        // si salva mentre cambi (un attimo dopo l'ultima modifica): se l'app si chiude non perdi niente
        .task(id: c) {
            guard c.id == channelId, (try? await Task.sleep(nanoseconds: 700_000_000)) != nil else { return }
            saveSettings()
        }
        .onDisappear { saveSettings() }
        .navigationDestination(item: $openProject) { p in EditorView(projectId: p.id) }
    }

    private func reloadVoices() { voices = VoiceEngine.voices(language: c.language) }
}

/// Fa sentire la stessa voce che userebbe il video.
@MainActor final class VoicePreview: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var problem: String?
    private var player: AVAudioPlayer?

    func play(_ text: String, voiceId: String, language: String) {
        guard !running else { return }
        running = true
        problem = nil
        Task {
            defer { running = false }
            await MLXEngine.shared.unload()   // il modello dei testi e quello della voce non stanno in memoria insieme
            let o = SpeechOptions(voiceId: voiceId, language: language)
            // da sola la voce si rifinisce da se': qui non c'e' il montaggio
            let engine: SpeechEngine = VoiceEngine.isNatural(voiceId) ? SupertonicEngine() : AVSpeechEngine()
            defer { engine.finish() }
            do {
                try await engine.prepare(options: o)
                let a = try await engine.synthesize(text, options: o)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("prova-voce.caf")
                try VoiceEngine.write(a, to: url)
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                player = try AVAudioPlayer(contentsOf: url)
                player?.play()
                problem = engine.notice(options: o)
            } catch { problem = error.localizedDescription }
        }
    }
}

/// Stato della voce naturale: da scaricare, in arrivo, pronta.
struct NaturalVoiceRow: View {
    @ObservedObject private var voice = VoiceModelStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(voice.state.message).font(.caption).foregroundStyle(.secondary)
            if case .downloading(let f, _, _) = voice.state {
                ProgressView(value: f)
                Button("Ferma") { voice.cancel() }.buttonStyle(.borderless)
            } else if voice.state != .ready, voice.state != .verifying {
                Button("Scarica la voce naturale") { voice.download() }.buttonStyle(.borderless)
            }
        }
    }
}


extension ChannelSettingsView {
    /// Salva solo le impostazioni toccate qui: le lezioni imparate dagli agenti nel frattempo restano.
    func saveSettings() {
        guard c.id == channelId, var latest = store.channel(channelId) else { return }
        let prima = latest
        latest.title = c.title; latest.niche = c.niche; latest.tone = c.tone; latest.language = c.language
        latest.voiceIdentifier = c.voiceIdentifier; latest.format = c.format; latest.palette = c.palette
        latest.music = c.music; latest.privacy = c.privacy; latest.autopilot = c.autopilot; latest.videosPerDay = c.videosPerDay; latest.produzione = c.produzione
        latest.mix = c.mix
        latest.orariUscita = c.orariUscita
        latest.look = c.look; latest.brandPalette = c.brandPalette
        latest.lookLocked = c.look == nil ? nil : (c.lookLocked ?? true)
        if latest != prima { store.update(latest) }
    }
}

/// A che ora escono i video: decide l'app, o le ore che scegli. Un orario coi minuti detto in chat ("13:30") resta quello.
struct OrariSection: View {
    @EnvironmentObject var store: AppStore
    @Binding var c: Channel
    var body: some View {
        let miei = store.projects.filter { $0.channelId == c.id }
        Section {
            Toggle("Scelgo io le ore", isOn: Binding(get: { c.orariUscita != nil }, set: { on in
                c.orariUscita = on ? ScheduleStudy.ranking(miei, long: c.contentMix == .long).prefix(2).map { $0.hour * 60 }.sorted() : nil
            }))
            if let ore = c.orariUscita {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                    ForEach(0..<24, id: \.self) { h in OraTasto(h: h, scelta: ore.contains { $0 / 60 == h }) { tocca(h) } }
                }
                if let s = ScheduleStudy.scelte(c) { Text(s).font(.caption).foregroundStyle(.secondary) }
            }
        } header: { Text("Orari di uscita") } footer: {
            Text((c.orariUscita?.isEmpty == true ? "Nessuna ora scelta: uso le migliori.\n" : "") + ScheduleStudy.report(miei) + "\nVale per i video nuovi, non per quelli gia' programmati.")
        }
    }
    private func tocca(_ h: Int) {
        let ore = c.orariUscita ?? []
        c.orariUscita = ore.contains { $0 / 60 == h } ? ore.filter { $0 / 60 != h } : (ore + [h * 60]).sorted()
    }
}
private struct OraTasto: View {
    let h: Int, scelta: Bool, tocco: () -> Void
    var body: some View {
        Button(action: tocco) {
            Text("\(h)").font(.footnote.monospacedDigit()).frame(maxWidth: .infinity, minHeight: 34)
                .background(scelta ? Color.accentColor : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain).accessibilityLabel("Ore \(h)").accessibilityAddTraits(scelta ? .isSelected : [])
    }
}

/// Le regole che gli agenti seguono su questo canale: si leggono qui e si scrivono nella loro pagina (Views/RegoleView.swift).
struct RegoleCanaleSection: View {
    let id: UUID
    @ObservedObject private var libro = RulesStore.shared
    var body: some View {
        let regole = RegoleVive.di(id).voci.map(\.testo)
        Section {
            ForEach(Array(regole.prefix(5).enumerated()), id: \.offset) { _, r in Label(r, systemImage: "checkmark.shield").font(.footnote) }
            NavigationLink { RegoleView(canale: id) } label: { Label(regole.isEmpty ? "Scrivi la prima regola" : "Tutte le regole", systemImage: "list.bullet.rectangle") }
        } header: { Text("Regole") } footer: { Text("Prima quelle di questo canale, poi quelle per tutti i canali.") }
    }
}
