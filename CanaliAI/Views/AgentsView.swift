import SwiftUI

struct AgentsView: View {
    @EnvironmentObject var store: AppStore
    @State private var exported: URL?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Motore AI", value: store.engineKind.label)
                    LabeledContent("Canali in autopilota", value: "\(store.channels.filter(\.autopilot).count)")
                    Toggle("Parti da solo quando colleghi un canale", isOn: $store.fullAuto)
                    Toggle("Carica automaticamente su YouTube", isOn: $store.autoUpload)
                    Toggle("Modalita' continua", isOn: $store.continuous)
                    if store.continuous {
                        Stepper("Un giro ogni \(store.everyHours) ore", value: $store.everyHours, in: 1...24)
                    }
                    if store.autopilotRunning {
                        Button(role: .destructive) { store.stopAutopilot() } label: {
                            Label("Ferma l'autopilota", systemImage: "stop.fill")
                        }
                    } else {
                        Button { store.runAutopilot() } label: {
                            Label("Avvia l'autopilota ora", systemImage: "bolt.fill")
                        }
                        .disabled(store.channels.allSatisfy { !$0.autopilot })
                    }
                } footer: {
                    Text("Analista → Stratega → Sceneggiatore ⇄ Critico → Regista → QA → Voce → Rendering 3D → Editore. iOS mette in pausa le app in background: lascia l'iPhone in carica con l'app aperta (anche di notte).")
                }

                Section {
                    Button { Task { await store.refreshStats() } } label: {
                        Label("Aggiorna statistiche dei video", systemImage: "chart.bar")
                    }
                    Button {
                        do { exported = try store.exportTrainingData() } catch { store.errorMessage = error.localizedDescription }
                    } label: { Label("Esporta dati di addestramento", systemImage: "square.and.arrow.up.on.square") }
                    if let exported { ShareLink(item: exported) { Label("Invia al Mac (AirDrop)", systemImage: "airplayaudio") } }
                } header: { Text("Imparare dai risultati") } footer: {
                    Text("Lo Stratega usa le visualizzazioni per proporre argomenti simili ai video migliori. I dati esportati servono a specializzare il modello sul Mac (cartella training).")
                }

                Section("La squadra") {
                    agent("Analista", "magnifyingglass", "Studia il canale appena collegato e ne ricava nicchia, tono, lingua e stile; legge le statistiche.")
                    agent("Stratega", "lightbulb", "Sceglie argomenti nuovi, simili ai video andati meglio, senza ripetere quelli gia' fatti.")
                    agent("Sceneggiatore", "text.quote", "Scrive la narrazione, il titolo, la descrizione e i tag.")
                    agent("Critico", "star.leadinghalf.filled", "Dà un voto al copione; sotto 7/10 lo fa riscrivere.")
                    agent("Regista", "video", "Sceglie scene 3D, forme e testi a schermo con le regole di cinematic-3d-video.")
                    agent("QA", "checkmark.seal", "Controlla le regole (max 6 parole, scene >= 2 s, stili vari, area sicura).")
                    agent("Editore", "calendar", "Programma l'uscita e carica il video sul canale giusto.")
                }

                Section("Registro") {
                    if store.logs.isEmpty { Text("Ancora niente").foregroundStyle(.secondary) }
                    ForEach(store.logs.reversed()) { l in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(l.agent) · \(l.date.formatted(date: .omitted, time: .standard))").font(.caption.bold())
                            Text(l.message).font(.caption)
                        }
                    }
                }
            }
            .navigationTitle("Agenti")
        }
    }

    private func agent(_ name: String, _ icon: String, _ text: String) -> some View {
        Label { VStack(alignment: .leading) { Text(name).bold(); Text(text).font(.caption).foregroundStyle(.secondary) } } icon: {
            Image(systemName: icon)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @AppStorage("googleClientId") private var clientId = ""
    @AppStorage("mlxModel") private var mlxModel = MLXEngine.presets[0].id

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Motore", selection: $store.engineKind) {
                        ForEach(EngineKind.available) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                } header: { Text("Motore AI degli agenti") } footer: {
                    Text("Apple Intelligence: nessun download, richiede iOS 26 e Apple Intelligence attiva. MLX: scarica una volta Qwen3-4B (~2,3 GB) e poi lavora offline. Server di casa: un Mac con colibri (`coli serve`), Ollama o LM Studio sulla stessa Wi-Fi.")
                }
                PCSection()
                if store.engineKind == .mlx {
                    Section {
                        Picker("Modello", selection: $mlxModel) {
                            ForEach(MLXEngine.localModels(), id: \.self) { Text("Sul telefono: " + $0.dropFirst(6)).tag($0) }
                            ForEach(MLXEngine.presets, id: \.id) { Text($0.label).tag($0.id) }
                            if !MLXEngine.presets.contains(where: { $0.id == mlxModel }) && !MLXEngine.localModels().contains(mlxModel) {
                                Text(mlxModel).tag(mlxModel)
                            }
                        }
                        TextField("Oppure ID Hugging Face (es. tuonome/canaliai-qwen3-4b)", text: $mlxModel)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button {
                            Task {
                                store.busy = "Scarico il modello \(mlxModel)"
                                do { try await MLXEngine.shared.preload(); store.log("Modello", "pronto: \(mlxModel)") }
                                catch { store.errorMessage = error.localizedDescription }
                                store.busy = nil
                            }
                        } label: { Label("Scarica ora (Wi-Fi)", systemImage: "arrow.down.circle") }
                        .disabled(store.busy != nil)
                    } header: { Text("Modello MLX") } footer: {
                        Text("Il modello si scarica la prima volta (serve Wi-Fi), poi funziona offline. Il tuo modello specializzato con training/train.sh si mette qui.")
                    }
                }
                if store.engineKind == .lan {
                    Section("Server sulla rete di casa") {
                        TextField("URL base", text: $store.lanURL).keyboardType(.URL).textInputAutocapitalization(.never)
                        TextField("Modello", text: $store.lanModel).textInputAutocapitalization(.never)
                        SecureField("Chiave API (facoltativa)", text: $store.lanKey)
                        Text("colibri: http://IP-DEL-MAC:8000/v1 · Ollama: :11434/v1 · LM Studio: :1234/v1").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section {
                    TextField("Client ID iOS", text: $clientId).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("Google / YouTube") } footer: {
                    Text("Google Cloud Console → nuovo progetto → abilita \"YouTube Data API v3\" → Schermata consenso OAuth (aggiungi i tuoi account come tester) → Credenziali → ID client OAuth di tipo iOS con il bundle ID qui sotto.")
                }
                Section("Informazioni") {
                    LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "")
                        .textSelection(.enabled)
                    LabeledContent("Motore 3D", value: "cinematic-3d-video (MIT) + Three.js r170")
                    LabeledContent("Video salvati in", value: "File > CanaliAI")
                }
            }
            .navigationTitle("Impostazioni")
        }
    }
}
