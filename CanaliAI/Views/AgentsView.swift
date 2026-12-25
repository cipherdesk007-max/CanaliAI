import SwiftUI

struct AgentsView: View {
    @EnvironmentObject var store: AppStore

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
                } header: { Text("Imparare dai risultati") } footer: {
                    Text("Lo Stratega usa le visualizzazioni per proporre argomenti simili ai video migliori. Gli stessi risultati diventano esempi per il modello quando colleghi il Mac.")
                }
                USBSection()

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
    @State private var eliminaBase = false

    var body: some View {
        NavigationStack {
            Form {
                ModelSection()
                PerformanceLink()
                Section {
                    Toggle("Ricerche sul web prima di scrivere", isOn: $webResearch)
                } footer: {
                    Text("Il Ricercatore legge su Wikipedia i fatti dell'argomento (gratis, senza chiavi) e li passa agli autori: ogni numero e ogni nome del copione viene ricontrollato li'. Se non trova abbastanza fatti il video non si fa. Se spegni le ricerche il video si fa, ma l'autopilota non lo carica da solo.")
                }
                MacStudioSection()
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
                        Button("Elimina il modello base (libera 1,7 GB)", role: .destructive) { eliminaBase = true }
                            .disabled(store.working)
                    }
                }
                Section {
                    TextField("Client ID iOS", text: $clientId).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("Google / YouTube") } footer: {
                    Text("Google Cloud Console → nuovo progetto → abilita \"YouTube Data API v3\" → Schermata consenso OAuth (aggiungi i tuoi account come tester) → Credenziali → ID client OAuth di tipo iOS con il bundle ID qui sotto.")
                }
                Section("Informazioni") {
                    LabeledContent("Versione", value: AppVersione.testo)
                    LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "")
                        .textSelection(.enabled)
                    LabeledContent("Motore 3D", value: "cinematic-3d-video (MIT) + Three.js r170")
                    LabeledContent("Video salvati in", value: "File > CanaliAI")
                }
            }
            .navigationTitle("Impostazioni")
            .confirmationDialog("Eliminare il modello base?", isPresented: $eliminaBase, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) { BaseModel.shared.elimina() }
                Button("Annulla", role: .cancel) {}
            } message: { Text("Senza modello gli agenti non possono scrivere. Quello che ha imparato resta, e il modello si puo' riscaricare.") }
        }
    }
}

/// Quella scritta nell'app da GitHub: serve a capire subito se e' installata l'ultima.
enum AppVersione {
    static var testo: String {
        let i = Bundle.main.infoDictionary ?? [:]
        return "\(i["CFBundleShortVersionString"] as? String ?? "?") (\(i["CFBundleVersion"] as? String ?? "?"))"
    }
}
