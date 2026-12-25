import SwiftUI
import UIKit

/// Riga in Impostazioni.
struct PerformanceLink: View {
    @ObservedObject private var centro = PerformanceCenter.shared
    var body: some View {
        if EngineKind.available.contains(.mlx) {
            Section {
                NavigationLink { PerformanceView() } label: {
                    LabeledContent { Text(centro.decisione?.livello.nome ?? "") } label: { Label("Chip e prestazioni", systemImage: "gauge.with.dots.needle.67percent") }
                }
            }
        }
    }
}

struct PerformanceView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var centro = PerformanceCenter.shared
    @ObservedObject private var grande = BigModel.shared
    @ObservedObject private var piccolo = BaseModel.shared
    @AppStorage(Livelli.chiaveScelta) private var scelta = ""
    @AppStorage(Livelli.chiaveModo) private var modo = ModoPrestazioni.automatico
    @State private var chiediCellulare = false
    @State private var chiediElimina = false
    @State private var copiato = false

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
                Text("iOS non lascia a un'app tutta la memoria. Quanta ne concede dipende anche da come e' firmata: qui vedi quella misurata adesso.")
            }

            Section {
                LabeledContent("In uso", value: centro.decisione?.livello.nome ?? "nessuno")
                Text(centro.decisione?.motivo ?? "Nessun modello entra nella memoria concessa, o non e' ancora scaricato.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Scelta", selection: $scelta) {
                    Text("Automatica (consigliata)").tag("")
                    Text("4B: scrive meglio").tag(ModelTier.q4b.rawValue)
                    Text("2B: piu' veloce").tag(ModelTier.q2b.rawValue)
                }
                if Livelli.presente(.q4b), let b = Guardia.stato.bloccato {
                    Label("Il 4B e' in pausa: \(b).", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    Button("Riprova il 4B") { Livelli.riprova4B() }
                }
            } header: { Text("Modello") } footer: {
                Text("Il 4B ha circa il doppio dei parametri: capisce e scrive meglio, ma e' piu' lento, scalda di piu' e vuole circa 3 GB di memoria. Se l'app si chiude mentre lo usa, alla riapertura torna da sola al 2B. Quello che hai insegnato al 2B vale solo per il 2B.")
            }

            Section { scaricamento } header: { Text("Modello grande (4B)") } footer: {
                Text("3 GB, una volta sola, poi funziona senza rete. Il 2B resta: serve per le foto e come riserva.")
            }

            Section {
                Picker("Modo", selection: $modo) { ForEach(ModoPrestazioni.allCases, id: \.self) { Text($0.nome).tag($0) } }
                Text(modo.spiegazione).font(.caption).foregroundStyle(.secondary)
            } header: { Text("Come usare il chip") }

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
                Text("Dura circa un minuto. Un token e' un pezzo di parola: in italiano una parola ne vale in media quasi due. Il rapporto contiene solo questi numeri, niente di personale.")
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
        .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
            Button("Scarica con la rete cellulare") { grande.avvia(ancheCellulare: true) }
            Button("Aspetto il Wi-Fi", role: .cancel) {}
        } message: { Text("Il modello grande consuma fino a 3 GB del tuo traffico dati.") }
        .confirmationDialog("Eliminare il modello grande?", isPresented: $chiediElimina, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { grande.elimina() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Libera 3 GB. L'app continua col 2B.") }
    }

    @ViewBuilder private var scaricamento: some View {
        switch grande.fase {
        case .pronto:
            LabeledContent("Stato", value: "pronto")
            Button("Elimina (libera 3 GB)", role: .destructive) { chiediElimina = true }.disabled(store.working || centro.inProva)
        case .manca, .pausa:
            if grande.fatti > 0 { Text("Download in pausa: \(quanto).").font(.caption).foregroundStyle(.secondary) }
            if piccolo.fase != .pronto {
                Text("Prima finisce il download del 2B, che serve sempre.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(consiglio).font(.caption).foregroundStyle(.secondary)
                Button { grande.avvia(ancheCellulare: false) } label: { Label(grande.fatti > 0 ? "Riprendi il download" : "Scarica il 4B (3 GB)", systemImage: "arrow.down.circle") }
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

    private var quanto: String { String(format: "%.2f di %.2f GB", Double(grande.fatti) / 1e9, Double(BigModel.totale) / 1e9) }

    /// Conviene scaricarlo su questo telefono? Si guarda la memoria misurata, come se il modello caricato non ci fosse.
    private var consiglio: String {
        let liberi = Livelli.liberiOra + (Livelli.caricato?.pesiTesto ?? 0)
        let serve = BudgetMemoria.calcola(.q4b, regime: Livelli.regime, adattatore: 0)
        guard Livelli.liberiOra > 0 else { return "Non riesco a misurare la memoria concessa: per sicurezza l'app userebbe comunque il 2B." }
        let numeri = "(ne vuole circa \(PerformanceCenter.gb(serve.comodo)), iOS ne concede \(PerformanceCenter.gb(liberi)))"
        if liberi >= serve.comodo { return "Su questo telefono la memoria basta \(numeri)." }
        if liberi >= serve.minimo { return "Ci sta appena \(numeri): l'app lo usa solo se scegli tu \"4B\"." }
        return "Adesso non ci sta \(numeri): scaricarlo ora non serve. Prova a chiudere le altre app e torna qui."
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

/// L'anteprima 3D dell'editor si ferma mentre l'AI scrive: i due insieme non stanno nel chip e nella memoria.
struct Anteprima3D: View {
    let spec: SceneSpec
    let format: VideoFormat
    @ObservedObject private var centro = PerformanceCenter.shared
    var body: some View {
        if centro.aiAlLavoro {
            ContentUnavailableView("Il chip e' occupato", systemImage: "cpu", description: Text("L'anteprima 3D torna appena finisce il lavoro in corso."))
        } else {
            ScenePreview(spec: spec, format: format)
        }
    }
}
