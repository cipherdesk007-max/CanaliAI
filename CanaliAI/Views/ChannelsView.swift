import AVFoundation
import SwiftUI

struct ChannelsView: View {
    @EnvironmentObject var store: AppStore
    @State private var newTitle = ""
    @State private var showSetup = false
    @State private var browser: BrowserLink?
    @AppStorage("googleClientId") private var clientId = ""

    var body: some View {
        NavigationStack {
            List {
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
                    .onDelete { idx in idx.map { store.channels[$0] }.forEach(store.removeChannel) }
                }
            }
            .navigationTitle("Canali")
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
    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var openProject: VideoProject?
    @State private var initialLessons: [String] = []
    @State private var browser: BrowserLink?
    @StateObject private var preview = VoicePreview()

    var body: some View {
        Form {
            Section("Regole del canale (le seguono gli agenti)") {
                TextField("Nome", text: $c.title)
                TextField("Nicchia / argomento", text: $c.niche, axis: .vertical)
                TextField("Tono di voce", text: $c.tone)
                Picker("Lingua", selection: $c.language) {
                    ForEach(["it-IT", "en-US", "es-ES", "fr-FR", "de-DE", "pt-BR"], id: \.self) { Text($0) }
                }
            }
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
            Section {
                if c.lessons.isEmpty { Text("Ancora nessuna lezione: si riempie da sola con i video.").foregroundStyle(.secondary) }
                ForEach(c.lessons, id: \.self) { Text($0).font(.caption) }
                    .onDelete { c.lessons.remove(atOffsets: $0) }
            } header: { Text("Memoria del canale (\(c.lessons.count))") } footer: {
                Text("Lezioni imparate dal Critico, dal QA e dalle visualizzazioni: gli agenti le rileggono a ogni video. Scorri per cancellarne una.")
            }
            Section("YouTube (browser interno)") {
                NavigationLink { MonetizzaView(channelId: channelId) } label: { Label("Monetizza: a che punto sei", systemImage: "eurosign.circle") }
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
            Section("Autopilota") {
                Toggle("Attivo", isOn: $c.autopilot)
                Stepper("Video per esecuzione: \(c.videosPerDay)", value: $c.videosPerDay, in: 1...6)
            }
            Section("Nuovo video") {
                TextField("Argomento (vuoto = lo sceglie lo Stratega)", text: $topic)
                Button {
                    saveSettings()
                    Task { openProject = await store.createProject(channel: c, topic: topic, kind: .short) }
                } label: { Label("Crea uno Short", systemImage: "wand.and.stars") }
                .disabled(store.working)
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
            if let ch = store.channel(channelId) { c = ch; initialLessons = ch.lessons }
            reloadVoices()
        }
        .onChange(of: c.language) { reloadVoices() }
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
        guard var latest = store.channel(channelId) else { return }
        latest.title = c.title; latest.niche = c.niche; latest.tone = c.tone; latest.language = c.language
        latest.voiceIdentifier = c.voiceIdentifier; latest.format = c.format; latest.palette = c.palette
        latest.music = c.music; latest.privacy = c.privacy; latest.autopilot = c.autopilot; latest.videosPerDay = c.videosPerDay
        latest.mix = c.mix
        latest.look = c.look; latest.brandPalette = c.brandPalette
        latest.lookLocked = c.look == nil ? nil : (c.lookLocked ?? true)
        let removed = Set(initialLessons).subtracting(c.lessons)
        latest.lessons.removeAll { removed.contains($0) }
        store.update(latest)
    }
}
