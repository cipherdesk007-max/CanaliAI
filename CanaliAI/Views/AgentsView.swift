import SwiftUI

struct AgentsView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
            List {
                Section {
                    LabeledContent("Motore AI", value: store.engineKind.label)
                    LabeledContent("Canali in autopilota", value: "\(store.channels.filter(\.autopilot).count)")
                    Toggle("Comincia le istruzioni quando colleghi un canale", isOn: $store.fullAuto)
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
                    Text("Analista → Stratega → Ricercatore → Sceneggiatore ⇄ Critico → Regista → QA → Copertinista → Traduttore → Voce → Video 3D → Editore. Carica da sola solo video con i fatti controllati e diversi dagli altri; storie, immagini tue e video bocciati li carichi tu. iOS mette in pausa le app in background: lascia l'iPhone in carica con l'app aperta (di notte usa la Modalità notte, qui sotto).")
                }

                Section {
                    Button { Task { await store.refreshStats() } } label: {
                        Label("Aggiorna statistiche dei video", systemImage: "chart.bar")
                    }
                } header: { Text("Imparare dai risultati") } footer: {
                    Text("Lo Stratega usa le visualizzazioni per proporre argomenti simili ai video migliori. Gli stessi risultati diventano esempi per il modello quando colleghi il Mac.")
                }
                SottofondoSection()

                Section {
                    NavigationLink { StudioView() } label: { Label("Studio: file, libreria e licenze", systemImage: "tray.full") }
                    NavigationLink { SquadraView() } label: { Label("La squadra", systemImage: "person.3") }
                    NavigationLink { RegistroView() } label: {
                        LabeledContent { Text(store.logs.last?.agent ?? "") } label: { Label("Registro", systemImage: "list.bullet.rectangle") }
                    }
                }
            }
            .navigationTitle("Agenti e autopilota")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Chi fa cosa.
struct SquadraView: View {
    var body: some View {
        List {
            agent("Analista", "magnifyingglass", "Studia il canale appena collegato e ne ricava nicchia, tono, lingua e stile; legge le statistiche.")
            agent("Stratega", "lightbulb", "Sceglie argomenti nuovi, simili ai video andati meglio, senza ripetere quelli gia' fatti.")
            agent("Ricercatore", "globe", "Legge più fonti sul web e passa agli autori solo fatti ritrovati, con chi li dice.")
            agent("Sceneggiatore", "text.quote", "Scrive la narrazione, il titolo, la descrizione e i tag.")
            agent("Critico", "star.leadinghalf.filled", "Dà un voto al copione; sotto 7/10 fa riscrivere le frasi deboli.")
            agent("Regista", "video", "Sceglie scene 3D, forme e testi a schermo con le regole di cinematic-3d-video.")
            agent("QA", "checkmark.seal", "Controlla le regole (max 6 parole, scene >= 2 s, stili vari, area sicura).")
            agent("Autore", "theatermasks", "Scrive storie, duelli e confronti quando li chiedi in chat.")
            agent("Copertinista", "photo", "Sceglie le parole della copertina e ne prepara tre.")
            agent("Traduttore", "character.bubble", "Traduce titolo, descrizione e sottotitoli nelle lingue scelte per il canale.")
            agent("Editore", "calendar", "Programma l'uscita e carica il video sul canale giusto.")
        }
        .navigationTitle("La squadra")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func agent(_ name: String, _ icon: String, _ text: String) -> some View {
        Label { VStack(alignment: .leading) { Text(name).bold(); Text(text).font(.caption).foregroundStyle(.secondary) } } icon: {
            Image(systemName: icon)
        }
    }
}

struct RegistroView: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        List {
            if store.logs.isEmpty { Text("Ancora niente").foregroundStyle(.secondary) }
            ForEach(store.logs.reversed()) { l in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(l.agent) · \(l.date.formatted(date: .omitted, time: .standard))").font(.caption.bold())
                    Text(l.message).font(.caption)
                }
            }
        }
        .navigationTitle("Registro")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsView: View {
    @AppStorage("googleClientId") private var clientId = ""
    @Environment(\.dismiss) private var chiudi

    var body: some View {
        NavigationStack {
            Form {
                Section { NavigationLink { RegoleView() } label: { Label("Regole", systemImage: "list.bullet.rectangle") } }
                Section {
                    NavigationLink { IntelligenzaView() } label: { Label("Intelligenza artificiale", systemImage: "brain") }
                    NavigationLink { AgentsView() } label: { Label("Agenti e autopilota", systemImage: "cpu") }
                    NavigationLink { SpazioView() } label: { Label("Spazio e pulizia", systemImage: "internaldrive") }
                }
                Section {
                    NavigationLink { MacView() } label: { Label("Aiuto dal Mac", systemImage: "desktopcomputer") }
                } footer: { Text("Facoltativo, col cavo: video e testi più veloci, coda a telefono bloccato, addestramento.") }
                PerformanceLink()
                ProvaFinestrellaLink()
                Section {
                    NavigationLink { CosaPuoFareView() } label: { Label("Cosa puo' fare la tua AI", systemImage: "hand.raised") }
                    NavigationLink { EsempiView() } label: { Label("Esempi fatti bene", systemImage: "star") }
                    NavigationLink { CosaHaImparatoView() } label: { Label("Cosa ha imparato", systemImage: "graduationcap") }
                } footer: { Text("Parole, temi, internet, quanto chiede prima: decidi tu.") }
                Section {
                    TextField("Client ID iOS", text: $clientId).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("Google / YouTube") } footer: {
                    Text("Google Cloud Console → nuovo progetto → abilita \"YouTube Data API v3\" → Schermata consenso OAuth (aggiungi i tuoi account come tester) → Credenziali → ID client OAuth di tipo iOS con il bundle ID che trovi in Avanzate.")
                }
                Section {
                    NavigationLink { AvanzateView() } label: { Label("Avanzate", systemImage: "slider.horizontal.3") }
                }
            }
            .navigationTitle("Impostazioni")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fine") { chiudi() } } }
        }
    }
}

/// Il modello, quello che ha imparato e l'importazione a mano.
struct IntelligenzaView: View {
    var body: some View {
        Form {
            ScaricaTuttoSection()
            ModelSection()
            ScaricoSection.disegno
            ScaricoSection.scultura
            ModelImportSection()
        }
        .navigationTitle("Intelligenza artificiale")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Tutto quello che riguarda il Mac: chi fa i video, la coda e l'addestramento col cavo.
struct MacView: View {
    var body: some View {
        Form {
            MacStudioSection()
            USBSection()
        }
        .navigationTitle("Aiuto dal Mac")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LaboratorioProvaSection: View {
    @EnvironmentObject var store: AppStore
    @State private var esito: [String] = []
    @State private var gira = false
    var body: some View {
        Section {
            Button(gira ? "Provo..." : "Prova il laboratorio") { gira = true; Task { esito = await LaboratorioBanco.shared.provino(); gira = false } }.disabled(gira || store.working)
            ForEach(esito, id: \.self) { Text($0).font(.caption).textSelection(.enabled) }
        } footer: { Text("Controlla su questo telefono che i programmini dell'AI restino chiusi: niente rete, niente cicli infiniti.") }
    }
}

struct AvanzateView: View {
    @EnvironmentObject var store: AppStore
    @State private var eliminaBase = false

    var body: some View {
        Form {
            Section {
                Picker("Motore", selection: $store.engineKind) {
                    ForEach(EngineKind.available) { Text($0.label).tag($0) }
                }
                Button("Elimina il modello base (libera 1,7 GB)", role: .destructive) { eliminaBase = true }
                    .disabled(store.working || !BaseModel.scaricato)
            }
            LaboratorioProvaSection()
            Section("Informazioni") {
                LabeledContent("Versione", value: AppVersione.testo)
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "")
                    .textSelection(.enabled)
                LabeledContent("Motore 3D", value: "cinematic-3d-video (MIT) + Three.js r170")
                LabeledContent("Video salvati in", value: Cartella.inFile)
                NavigationLink("Crediti e licenze") { LicenzeView() }
            }
        }
        .navigationTitle("Avanzate")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Eliminare il modello base?", isPresented: $eliminaBase, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { BaseModel.shared.elimina() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Senza modello gli agenti non possono scrivere. Quello che ha imparato resta, e il modello si puo' riscaricare.") }
    }
}

struct LicenzeView: View {
    /// Il motore che disegna le figure, il suo modello, e quello che ne misura la profondita'. I testi interi sono in Resources/Licenze-disegno.
    private struct Testo { let nome: String, file: String }
    private static let disegno = [Testo(nome: "Bonsai Image di Prism ML (Apache 2.0) e NOTICE", file: "Licenza-Bonsai-Image-Apache-2.0-e-NOTICE"),
                                  Testo(nome: "Depth Anything V2 Small (Apache 2.0)", file: "Licenza-Depth-Anything-V2-Small-Apache-2.0"),
                                  Testo(nome: "flux-2-swift-mlx (MIT)", file: "Licenza-flux-2-swift-mlx-MIT"),
                                  Testo(nome: "Idol e Idol Turbo di Speri Labs (Apache 2.0)", file: "Licenza-Idol-Apache-2.0"),
                                  Testo(nome: "TripoSplat di VAST (MIT)", file: "Licenza-TripoSplat-MIT"),
                                  Testo(nome: "DINOv3 di Meta (DINOv3 License)", file: "Licenza-DINOv3-Meta")]
    private func testo(_ nome: String, _ t: String) -> some View {
        NavigationLink(nome) { ScrollView { Text(t).font(.caption.monospaced()).frame(maxWidth: .infinity, alignment: .leading).padding() } }
    }
    var body: some View {
        List {
            Text(VoiceDisclosure.credits).font(.footnote)
            ForEach(AppStore.catalogoGiro?.tuttiICrediti ?? [], id: \.id) { c in
                Text("Modello 3D (ridotto e ricompresso): " + Attribuzioni.riga(c).dropFirst(2)).font(.footnote)
            }
            ForEach(VoiceDisclosure.licenseFiles, id: \.self) { f in
                if let t = VoiceDisclosure.license(f) { testo(f.replacingOccurrences(of: "-", with: " "), t) }
            }
            Section("Figure disegnate dall'AI") {
                Text("Disegnate con Bonsai Image di Prism ML, costruito su FLUX.2 [klein] 4B di Black Forest Labs e Qwen3-4B di Alibaba Cloud. Il motore deriva da flux-2-swift-mlx di Vincent Gourbin. La profondita' la misura Depth Anything V2 Small, convertito da Apple.").font(.footnote)
                ForEach(Self.disegno, id: \.file) { f in
                    if let t = VoiceDisclosure.license(f.file) { testo(f.nome, t) }
                }
            }
            if let m = ModelloIncluso.presente, let t = try? String(contentsOf: ModelloIncluso.cartella.appendingPathComponent("LICENSE"), encoding: .utf8) {
                testo("Modello AI \(m.nome)" + (m.licenza.map { " (\($0))" } ?? ""), t)
            }
        }
        .navigationTitle("Crediti e licenze")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Quella scritta nell'app da GitHub: serve a capire subito se e' installata l'ultima.
enum AppVersione {
    static var testo: String {
        let i = Bundle.main.infoDictionary ?? [:]
        return "\(i["CFBundleShortVersionString"] as? String ?? "?") (\(i["CFBundleVersion"] as? String ?? "?"))"
    }
}
