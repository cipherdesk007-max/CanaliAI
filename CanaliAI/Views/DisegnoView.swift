import SwiftUI

/// Impostazioni > Intelligenza artificiale: il modello che disegna gli oggetti. Si scarica solo col tasto, e prima si dice quanto pesa.
struct DisegnoSection: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var disegno = ScaricoPittore.shared
    @State private var libero: Int64?
    @State private var chiediCellulare = false
    @State private var chiediElimina = false

    private var quanto: String { "\(PittoreModello.gb(disegno.fatti)) di \(PittoreModello.gb(PittoreModello.byteTotali))" }

    var body: some View {
        // senza MLX non c'e' chi lo usa
        if EngineKind.available.contains(.mlx) {
            Section {
                stato
                if disegno.fase == .pronto || disegno.fatti > 0 && !disegno.attivo {
                    Button("Elimina (libera \(PittoreModello.gb(disegno.fatti)))", role: .destructive) { chiediElimina = true }
                        .disabled(store.working)
                        .confirmationDialog("Eliminare il modello che disegna?", isPresented: $chiediElimina, titleVisibility: .visible) {
                            Button("Elimina", role: .destructive) { disegno.elimina() }
                            Button("Annulla", role: .cancel) {}
                        } message: { Text("I video gia' fatti restano. Quelli nuovi si fanno senza oggetti disegnati, e puoi riscaricarlo quando vuoi.") }
                }
            } header: { Text("Disegni") } footer: {
                Text("Disegna da sola gli oggetti dei video. Gira sull'iPhone, senza rete. Creato con Bonsai Image di Prism ML (licenza Apache 2.0).")
            }
            .onAppear { libero = BaseModel.spazioLibero() }
            .onChange(of: disegno.fase) { libero = BaseModel.spazioLibero() }
        }
    }

    @ViewBuilder private var stato: some View {
        switch disegno.fase {
        case .pronto:
            LabeledContent("Modello di disegno", value: "pronto, funziona senza rete")
        case .manca, .pausa:
            LabeledContent("Modello di disegno", value: disegno.fatti > 0 ? "in pausa, \(quanto)" : "non scaricato")
            scarica(disegno.fatti > 0 ? "Riprendi" : "Scarica (\(PittoreModello.gb(PittoreModello.byteTotali)))")
        case .cerco:
            HStack { ProgressView(); Text("Controllo spazio e rete…").font(.caption) }
        case .scarico:
            ProgressView(value: disegno.progresso)
            HStack {
                Text(quanto).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Pausa") { disegno.pausa() }.font(.caption).buttonStyle(.borderless)
            }
        case .controllo:
            HStack { ProgressView(); Text("Controllo che i file siano arrivati bene…").font(.caption) }
        case .attesa(let m):
            ProgressView(value: disegno.progresso)
            Text(m).font(.caption).foregroundStyle(.orange)
            scarica("Riprova adesso")
            Button("Scarica anche con la rete cellulare") { chiediCellulare = true }.font(.caption).buttonStyle(.borderless)
                .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
                    Button("Scarica con la rete cellulare") { disegno.avvia(ancheCellulare: true) }
                    Button("Aspetto il Wi-Fi", role: .cancel) {}
                } message: { Text("Consuma fino a \(PittoreModello.gb(PittoreModello.byteTotali - disegno.fatti)) del tuo traffico dati.") }
        case .errore(let m):
            Text(m).font(.caption).foregroundStyle(.red)
            scarica("Riprova")
        }
    }

    @ViewBuilder private func scarica(_ t: String) -> some View {
        Text(PittoreModello.avviso(gia: disegno.fatti, libero: libero)).font(.caption).foregroundStyle(.secondary)
        Button { disegno.avvia(ancheCellulare: false) } label: { Label(t, systemImage: "arrow.down.circle") }.buttonStyle(.borderless)
    }
}
