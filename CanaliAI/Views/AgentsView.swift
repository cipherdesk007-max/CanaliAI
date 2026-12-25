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
    @AppStorage("webResearch") private var webResearch = true
    @AppStorage("mlxModel") private var mlxModel = MLXEngine.presets[0].id

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("AI degli agenti", value: "sull'iPhone, offline")
                    LabeledContent("Modello", value: MLXEngine.modelId.hasPrefix("local:")
                                   ? "Il tuo (addestrato sul PC): " + MLXEngine.modelId.dropFirst(6)
                                   : "Qwen3.5 2B base")
                    if !MLXEngine.modelId.hasPrefix("local:") {
                        Button {
                            Task {
                                store.busy = "Scarico Qwen3.5 2B (~1.6 GB)"
                                do { try await MLXEngine.shared.preload(); store.log("Modello", "pronto") }
                                catch { store.errorMessage = error.localizedDescription }
                                store.busy = nil
                            }
                        } label: { Label("Scarica il modello base ora (Wi-Fi)", systemImage: "arrow.down.circle") }
                        .disabled(store.working)
                    }
                } header: { Text("Intelligenza artificiale") } footer: {
                    Text("Addestri il modello sul PC (sezione qui sotto) e lo scarichi sul telefono: da quel momento gli agenti usano il TUO modello.")
                }
                Section {
                    Toggle("Ricerche sul web prima di scrivere", isOn: $webResearch)
                } footer: {
                    Text("Il Ricercatore legge su Wikipedia i fatti dell'argomento (gratis, senza chiavi) e li passa agli autori: il modello sbaglia molto meno. Senza rete il video si fa lo stesso.")
                }
                PCSection()
                USBSection()
                ModelImportSection()
                Section {
                    Toggle("Tieni sul telefono solo cio' che serve", isOn: $store.keepOnlyNeeded)
                } footer: {
                    Text("Il modello AI si carica solo mentre gli agenti scrivono e si libera subito dopo e prima del 3D. I file temporanei si cancellano da soli. I video pubblicati su YouTube da piu' di 3 giorni escono dal telefono: restano su YouTube.")
                }
                Section {
                    DisclosureGroup("Avanzate") {
                        Picker("Motore", selection: $store.engineKind) {
                            ForEach(EngineKind.available) { Text($0.label).tag($0) }
                        }
                        if store.engineKind == .mlx {
                            Picker("Modello", selection: $mlxModel) {
                                ForEach(MLXEngine.localModels(), id: \.self) { Text("Sul telefono: " + $0.dropFirst(6)).tag($0) }
                                ForEach(MLXEngine.presets, id: \.id) { Text($0.label).tag($0.id) }
                            }
                        }
                        if store.engineKind == .lan {
                            TextField("URL base", text: $store.lanURL).keyboardType(.URL).textInputAutocapitalization(.never)
                            TextField("Modello", text: $store.lanModel).textInputAutocapitalization(.never)
                            SecureField("Chiave API (facoltativa)", text: $store.lanKey)
                        }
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
