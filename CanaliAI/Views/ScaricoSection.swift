import SwiftUI

/// Impostazioni > Intelligenza artificiale: il modello che disegna gli oggetti e quelli che li scolpiscono in 3D. Si scaricano solo col tasto, e prima si dice quanto pesano.
struct ScaricoSection: View {
    let titolo: String, piede: String, domanda: LocalizedStringKey, senza: String
    @ObservedObject var scarico: ScaricoModello
    @EnvironmentObject private var store: AppStore
    @State private var libero: Int64?
    @State private var altra: Int64 = 0
    @State private var chiediCellulare = false
    @State private var chiediElimina = false

    static var disegno: ScaricoSection {
        ScaricoSection(titolo: "Disegni", piede: "Disegna da sola gli oggetti dei video. Gira sull'iPhone, senza rete. Creato con Bonsai Image di Prism ML (licenza Apache 2.0).",
                       domanda: "Eliminare il modello che disegna?", senza: "senza oggetti disegnati", scarico: ScaricoPittore.shared)
    }
    static var scultura: ScaricoSection {
        ScaricoSection(titolo: "Oggetti 3D", piede: "Trasforma i disegni in oggetti 3D veri, visti da ogni lato. Gira sull'iPhone, senza rete, e vuole anche il modello che disegna. Creato con Idol di Speri Labs (Apache 2.0), TripoSplat di VAST (MIT) e DINOv3 di Meta.",
                       domanda: "Eliminare il modello che scolpisce?", senza: "coi disegni al posto degli oggetti 3D", scarico: ScaricoScultore.shared)
    }

    private var M: any ModelloDaScaricare.Type { scarico.M }
    private var quanto: String { "\(M.gb(scarico.fatti)) di \(M.gb(M.byteTotali))" }

    var body: some View {
        // senza MLX non c'e' chi lo usa
        if EngineKind.available.contains(.mlx) {
            Section {
                stato
                if altra > 0 { LabeledContent("Rete 3D che non usi", value: "\(M.gb(altra)), la toglie la pulizia").font(.caption) }
                if scarico.fase == .pronto || scarico.suDisco > 0 && !scarico.attivo {
                    Button("Elimina (libera \(M.gb(scarico.suDisco)))", role: .destructive) { chiediElimina = true }
                        .disabled(store.working)
                        .confirmationDialog(domanda, isPresented: $chiediElimina, titleVisibility: .visible) {
                            Button("Elimina", role: .destructive) { scarico.elimina() }
                            Button("Annulla", role: .cancel) {}
                        } message: { Text("I video gia' fatti restano. Quelli nuovi si fanno \(senza), e puoi riscaricarlo quando vuoi.") }
                }
            } header: { Text(titolo) } footer: { Text(piede) }
            .onAppear { libero = BaseModel.spazioLibero(); altra = M.byteAvanzi(in: M.cartella) }
            .onChange(of: scarico.fase) { libero = BaseModel.spazioLibero(); altra = M.byteAvanzi(in: M.cartella) }
        }
    }

    @ViewBuilder private var stato: some View {
        switch scarico.fase {
        case .pronto:
            LabeledContent(scarico.nome, value: "pronto, funziona senza rete")
        case .manca, .pausa:
            LabeledContent(scarico.nome, value: scarico.fatti > 0 ? "in pausa, \(quanto)" : "non scaricato")
            scarica(scarico.fatti > 0 ? "Riprendi" : "Scarica (\(M.gb(M.byteTotali)))")
        case .cerco:
            HStack { ProgressView(); Text("Controllo spazio e rete…").font(.caption) }
        case .scarico:
            ProgressView(value: scarico.progresso)
            HStack {
                Text(quanto).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Pausa") { scarico.pausa() }.font(.caption).buttonStyle(.borderless)
            }
        case .controllo:
            HStack { ProgressView(); Text("Controllo che i file siano arrivati bene…").font(.caption) }
        case .attesa(let m):
            ProgressView(value: scarico.progresso)
            Text(m).font(.caption).foregroundStyle(.orange)
            scarica("Riprova adesso")
            Button("Scarica anche con la rete cellulare") { chiediCellulare = true }.font(.caption).buttonStyle(.borderless)
                .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
                    Button("Scarica con la rete cellulare") { scarico.avvia(ancheCellulare: true) }
                    Button("Aspetto il Wi-Fi", role: .cancel) {}
                } message: { Text("Consuma fino a \(M.gb(M.byteTotali - scarico.fatti)) del tuo traffico dati.") }
        case .errore(let m):
            Text(m).font(.caption).foregroundStyle(.red)
            scarica("Riprova")
        }
    }

    @ViewBuilder private func scarica(_ t: String) -> some View {
        Text(M.avviso(gia: scarico.fatti, libero: libero)).font(.caption).foregroundStyle(.secondary)
        Button { scarico.avvia(ancheCellulare: false) } label: { Label(t, systemImage: "arrow.down.circle") }.buttonStyle(.borderless)
    }
}
