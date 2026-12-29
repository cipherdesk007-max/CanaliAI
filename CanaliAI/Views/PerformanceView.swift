import SwiftUI
import UIKit

/// Riga in Impostazioni.
struct PerformanceLink: View {
    @ObservedObject private var centro = PerformanceCenter.shared
    private var visibile: Bool {
        #if PROVA_TELEFONO
        return true   // telefono simulato: MLX non c'e', ma la pagina va guardata
        #else
        return EngineKind.available.contains(.mlx)
        #endif
    }
    var body: some View {
        if visibile {
            Section {
                NavigationLink { PerformanceView() } label: {
                    LabeledContent { Text(centro.decisione.map { Livelli.nome($0.livello) } ?? "") } label: { Label("Chip e prestazioni", systemImage: "gauge.with.dots.needle.67percent") }
                }
            }
        }
    }
}

struct PerformanceView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var centro = PerformanceCenter.shared
    @AppStorage(Livelli.chiaveScelta) private var scelta = ""
    @AppStorage(Livelli.chiaveModo) private var modo = ModoPrestazioni.automatico
    @State private var copiato = false
    @State private var copiatoDiario = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Telefono", value: PerformanceCenter.telefono)
                LabeledContent("Chip", value: PerformanceCenter.chip)
                LabeledContent("Memoria del telefono", value: PerformanceCenter.gb(Int64(ProcessInfo.processInfo.physicalMemory)))
                LabeledContent("Concessa da iOS all'app", value: centro.concessi > 0 ? PerformanceCenter.gb(centro.concessi) : "non misurabile")
                LabeledContent("Temperatura", value: centro.calore.nome)
                if centro.risparmio { LabeledContent("Risparmio energetico", value: "attivo") }
            } header: { Text("Il tuo telefono") } footer: {
                Text("iOS non lascia a un'app tutta la memoria. Quanta ne concede dipende anche da come è firmata: qui vedi quella misurata adesso.")
            }

            Section {
                LabeledContent("In uso", value: centro.decisione.map { Livelli.nome($0.livello) } ?? "nessuno")
                Text(centro.decisione?.motivo ?? "Nessun modello entra nella memoria concessa, o non è ancora scaricato.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Scelta", selection: $scelta) {
                    Text("Automatica (consigliata)").tag("")
                    Text("9B: più grande, meno provato").tag(ModelTier.q9b.rawValue)
                    Text("4B: consigliato per i video").tag(ModelTier.q4b.rawValue)
                    Text("2B: più veloce").tag(ModelTier.q2b.rawValue)
                }
                if scelta == ModelTier.q9b.rawValue || !BigModel.scaricato(.q4b) {
                    Label(BigModel.scaricato(.q4b) ? "Per i video è consigliato il 4B: scegli Automatica." : "Per i video è consigliato il 4B: scaricalo qui sotto, poi scegli Automatica.", systemImage: "lightbulb").font(.caption).foregroundStyle(.orange)
                }
                if Livelli.sulTelefono.contains(where: { $0 != .q2b }), let b = Livelli.inPausa {
                    Label("I modelli grandi sono in pausa: \(b).", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    Button("Riprova i modelli grandi") { Livelli.riprovaGrandi() }
                }
            } header: { Text("Modello") } footer: {
                Text("In automatico uso il 4B: i video sono provati con lui. Se non c'è uso il 9B, se la memoria non basta il 2B. Se c'è molto da tradurre, quella parte la fa il 2B. I modelli grandi capiscono e scrivono meglio, ma sono più lenti e scaldano di più. Se l'app si chiude mentre ne usa uno, alla riapertura torna da sola al 2B.\n\nIl Mac sa addestrare solo il 2B: con un altro modello non addestra, e lo dice. Se vuoi che l'AI impari dai tuoi video, scegli 2B qui sopra.")
            }

            AggiornaAISection()
            ScaricaGrande(.q4b, nota: "La nostra AI, basata su Qwen3.5 4B: quella con cui sono provati i video. Il 2B resta comunque sul telefono, per le foto e come riserva.")
            ScaricaGrande(.q9b, nota: "Ternary Bonsai 2 di Prism ML: Qwen3.5 9B compresso. Facoltativo: i controlli dei video non sono provati con lui. Quando il 4B è pronto puoi eliminarlo.")

            Section {
                Picker("Modo", selection: $modo) { ForEach(ModoPrestazioni.allCases, id: \.self) { Text($0.nome).tag($0) } }
                Text(modo.spiegazione).font(.caption).foregroundStyle(.secondary)
            } header: { Text("Come usare il chip") } footer: {
                Text("Il modo e il calore cambiano solo il ritmo, mai il modello." + (RitmoVivo.frase.map { " Ritmo adesso: \($0)." } ?? ""))
            }

            Section {
                ForEach(centro.diario.video.reversed().prefix(3), id: \.id) { v in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v.inizio.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        Text(DiarioCalore.riga(v)).font(.footnote)
                    }
                }
                DisclosureGroup("Confronto fra modelli") { Text(centro.confronto).font(.footnote).textSelection(.enabled) }
                Button {
                    UIPasteboard.general.string = centro.rapporto
                    copiatoDiario = true
                } label: { Label(copiatoDiario ? "Copiato: incollalo dove vuoi" : "Copia il riassunto", systemImage: copiatoDiario ? "checkmark" : "doc.on.doc") }
            } header: { Text("Quanto scalda davvero") } footer: {
                Text(centro.diario.video.isEmpty ? "Fai un video: qui trovi tempo, parole, calore e batteria misurati su questo telefono."
                     : "Misurato su questo telefono, video per video. La batteria si conta solo senza caricatore. Nel riassunto non ci sono titoli né argomenti.")
            }

            Section {
                Button { Task { await centro.prova() } } label: {
                    if centro.inProva { HStack { ProgressView(); Text("Misuro… tieni l'app aperta") } } else { Label("Prova la velocità", systemImage: "stopwatch") }
                }
                .disabled(centro.inProva || store.working || centro.decisione == nil)
                if let e = centro.errore { Text(e).font(.caption).foregroundStyle(.red) }
                if let p = centro.ultima { risultati(p) }
                Button {
                    UIPasteboard.general.string = centro.rapporto
                    copiato = true
                } label: { Label(copiato ? "Copiato: incollalo dove vuoi" : "Copia il rapporto", systemImage: copiato ? "checkmark" : "doc.on.doc") }
            } header: { Text("Prova di velocità") } footer: {
                Text("Dura circa un minuto. Un token è un pezzo di parola: in italiano una parola ne vale in media quasi due. Il rapporto contiene solo questi numeri, niente di personale.")
            }
        }
        .navigationTitle("Chip e prestazioni")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                centro.aggiorna()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        .onChange(of: scelta) { centro.aggiorna() }
        .onChange(of: modo) { centro.aggiorna() }
    }

    @ViewBuilder private func risultati(_ p: ProvaVelocita) -> some View {
        LabeledContent("Modello provato", value: p.modello)
        LabeledContent("Caricamento", value: String(format: "%.1f s", p.secondiCaricamento))
        LabeledContent("Lettura", value: String(format: "%.0f token al secondo", p.fredda.letturaAlSecondo))
        LabeledContent("Scrittura", value: String(format: "%.1f token al secondo", p.fredda.scritturaAlSecondo))
        LabeledContent("Prima parola", value: String(format: "%.1f s, poi %.1f s", p.fredda.secondiLettura, p.ripartenza.secondiLettura))
        LabeledContent("Picco di memoria dell'AI", value: PerformanceCenter.gb(p.fredda.piccoMLX))
        LabeledContent("Temperatura", value: "da \(p.calorePrima.nome) a \(p.caloreDopo.nome)")
        Text("Provato il \(p.quando.formatted(date: .abbreviated, time: .shortened)), modo \(p.modo).").font(.caption).foregroundStyle(.secondary)
    }
}

/// Download di un modello grande, con il consiglio basato sulla memoria misurata.
private struct ScaricaGrande: View {
    let livello: ModelTier
    let nota: String
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var centro = PerformanceCenter.shared
    @ObservedObject private var piccolo = BaseModel.shared
    @ObservedObject private var grande: BigModel
    @State private var chiediCellulare = false
    @State private var chiediElimina = false

    init(_ t: ModelTier, nota: String) {
        livello = t
        self.nota = nota
        grande = BigModel.tutti[t]!   // tutti contiene ogni ModelTier.grandi
    }

    private var peso: String { String(format: "%.1f GB", Double(BigModel.totale(livello)) / 1e9) }
    private var quanto: String { String(format: "%.2f di %@", Double(grande.fatti) / 1e9, peso) }

    var body: some View {
        Section {
            stato
        } header: { Text("Modello \(livello.rawValue) (\(peso))") } footer: { Text(nota) }
        .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
            Button("Scarica con la rete cellulare") { grande.avvia(ancheCellulare: true) }
            Button("Aspetto il Wi-Fi", role: .cancel) {}
        } message: { Text("Il modello consuma fino a \(peso) del tuo traffico dati.") }
        .confirmationDialog("Eliminare il modello \(livello.rawValue)?", isPresented: $chiediElimina, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { grande.elimina() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Libera \(peso). L'app continua con gli altri modelli.") }
    }

    @ViewBuilder private var stato: some View {
        switch grande.fase {
        case .pronto:
            LabeledContent("Stato", value: ModelloIncluso.base(livello) ? "dentro l'app" : "pronto")
            if BigModel.scaricato(livello) { Button("Elimina (libera \(peso))", role: .destructive) { chiediElimina = true }.disabled(store.working || centro.inProva) }
        case .manca, .pausa:
            if grande.fatti > 0 { Text("Download in pausa: \(quanto).").font(.caption).foregroundStyle(.secondary) }
            Text(consiglio).font(.caption).foregroundStyle(.secondary)
            Button { grande.avvia(ancheCellulare: false) } label: {
                Label(grande.fatti > 0 ? "Riprendi il download" : "Scarica il \(livello.rawValue)", systemImage: "arrow.down.circle")
            }
        case .cerco:
            HStack { ProgressView(); Text("Controllo spazio e rete…").font(.caption) }
        case .scarico:
            ProgressView(value: grande.progresso)
            HStack {
                Text(quanto).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Pausa") { grande.pausa() }.font(.caption).buttonStyle(.borderless)
            }
        case .controllo:
            HStack { ProgressView(); Text("Controllo che i file siano arrivati bene…").font(.caption) }
        case .attesa(let m):
            ProgressView(value: grande.progresso)
            Text(m).font(.caption).foregroundStyle(.orange)
            Button("Riprova adesso") { grande.avvia(ancheCellulare: false) }
            Button("Scarica anche con la rete cellulare") { chiediCellulare = true }.font(.caption)
        case .errore(let m):
            Text(m).font(.caption).foregroundStyle(.red)
            Button("Riprova") { grande.avvia(ancheCellulare: false) }
        }
    }

    /// Conviene scaricarlo su questo telefono? Si guarda la memoria misurata, come se il modello caricato non ci fosse.
    private var consiglio: String {
        guard Livelli.liberiOra > 0 else { return "Non riesco a misurare la memoria concessa: per sicurezza l'app userebbe comunque il 2B." }
        let liberi = Livelli.liberiOra + (Livelli.caricato.map(Livelli.pesiTesto) ?? 0)
        let serve = BudgetMemoria.calcola(livello, regime: Livelli.regime, adattatore: 0)
        let numeri = "(ne vuole circa \(PerformanceCenter.gb(serve.comodo)), iOS ne concede \(PerformanceCenter.gb(liberi)))"
        if liberi >= serve.comodo { return "Su questo telefono la memoria basta \(numeri)." }
        if liberi >= serve.minimo { return "Ci sta appena \(numeri): l'app lo usa solo se lo scegli tu qui sopra." }
        return "Adesso non ci sta \(numeri): scaricarlo ora non serve. Prova a chiudere le altre app e torna qui."
    }
}

/// L'anteprima 3D dell'editor si ferma mentre l'AI scrive: i due insieme non stanno nel chip e nella memoria.
struct Anteprima3D: View {
    let spec: SceneSpec
    let format: VideoFormat
    @ObservedObject private var centro = PerformanceCenter.shared
    var body: some View {
        if centro.aiAlLavoro {
            ContentUnavailableView("Il chip è occupato", systemImage: "cpu", description: Text("L'anteprima 3D torna appena finisce il lavoro in corso."))
        } else {
            ScenePreview(spec: spec, format: format)
        }
    }
}

/// Un lavoro lungo e' fermo per il bene del telefono: si dice perche' e a che punto e'. Riparte da solo; si puo' fermare, o andare avanti lo stesso.
struct AttesaTelefono: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var centro = PerformanceCenter.shared
    var body: some View {
        if let a = centro.attesa {
            VStack(alignment: .leading, spacing: 8) {
                Label(a, systemImage: a.hasPrefix("Batteria") ? "battery.25" : "thermometer.high").font(.footnote.bold()).foregroundStyle(.orange)
                HStack {
                    if centro.avantiOra { Button("Vai avanti adesso") { centro.vaiAvanti() } }
                    Button("Ferma", role: .destructive) { centro.fermaAttesa(store) }
                }
                .font(.footnote).buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal).padding(.top, 6)
        } else if let c = centro.consiglio {
            Label(c, systemImage: "bolt.slash").font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal).padding(.top, 6)
        }
    }
}
