import SwiftUI

/// Impostazioni > Intelligenza artificiale: il modello che scolpisce gli oggetti in 3D. Si scarica solo col tasto, e prima si dice quanto pesa.
struct SculturaSection: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var scultura = ScaricoScultore.shared
    @State private var libero: Int64?
    @State private var altra: Int64 = 0
    @State private var chiediCellulare = false
    @State private var chiediElimina = false

    private var quanto: String { "\(ScultoreModello.gb(scultura.fatti)) di \(ScultoreModello.gb(ScultoreModello.byteTotali))" }

    var body: some View {
        // senza MLX non c'e' chi lo usa
        if EngineKind.available.contains(.mlx) {
            Section {
                stato
                if altra > 0 { LabeledContent("Rete 3D che non usi", value: "\(ScultoreModello.gb(altra)), la toglie la pulizia").font(.caption) }
                if scultura.fase == .pronto || scultura.suDisco > 0 && !scultura.attivo {
                    Button("Elimina (libera \(ScultoreModello.gb(scultura.suDisco)))", role: .destructive) { chiediElimina = true }
                        .disabled(store.working)
                        .confirmationDialog("Eliminare il modello che scolpisce?", isPresented: $chiediElimina, titleVisibility: .visible) {
                            Button("Elimina", role: .destructive) { scultura.elimina() }
                            Button("Annulla", role: .cancel) {}
                        } message: { Text("I video gia' fatti restano. Quelli nuovi si fanno coi disegni al posto degli oggetti 3D, e puoi riscaricarlo quando vuoi.") }
                }
            } header: { Text("Oggetti 3D") } footer: {
                Text("Trasforma i disegni in oggetti 3D veri, visti da ogni lato. Gira sull'iPhone, senza rete, e vuole anche il modello che disegna. Creato con Idol di Speri Labs (Apache 2.0), TripoSplat di VAST (MIT) e DINOv3 di Meta.")
            }
            .onAppear { libero = BaseModel.spazioLibero(); altra = ScultoreModello.byteAvanzi() }
            .onChange(of: scultura.fase) { libero = BaseModel.spazioLibero(); altra = ScultoreModello.byteAvanzi() }
        }
    }

    @ViewBuilder private var stato: some View {
        switch scultura.fase {
        case .pronto:
            LabeledContent("Modello che scolpisce", value: "pronto, funziona senza rete")
        case .manca, .pausa:
            LabeledContent("Modello che scolpisce", value: scultura.fatti > 0 ? "in pausa, \(quanto)" : "non scaricato")
            scarica(scultura.fatti > 0 ? "Riprendi" : "Scarica (\(ScultoreModello.gb(ScultoreModello.byteTotali)))")
        case .cerco:
            HStack { ProgressView(); Text("Controllo spazio e rete…").font(.caption) }
        case .scarico:
            ProgressView(value: scultura.progresso)
            HStack {
                Text(quanto).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Pausa") { scultura.pausa() }.font(.caption).buttonStyle(.borderless)
            }
        case .controllo:
            HStack { ProgressView(); Text("Controllo che i file siano arrivati bene…").font(.caption) }
        case .attesa(let m):
            ProgressView(value: scultura.progresso)
            Text(m).font(.caption).foregroundStyle(.orange)
            scarica("Riprova adesso")
            Button("Scarica anche con la rete cellulare") { chiediCellulare = true }.font(.caption).buttonStyle(.borderless)
                .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
                    Button("Scarica con la rete cellulare") { scultura.avvia(ancheCellulare: true) }
                    Button("Aspetto il Wi-Fi", role: .cancel) {}
                } message: { Text("Consuma fino a \(ScultoreModello.gb(ScultoreModello.byteTotali - scultura.fatti)) del tuo traffico dati.") }
        case .errore(let m):
            Text(m).font(.caption).foregroundStyle(.red)
            scarica("Riprova")
        }
    }

    @ViewBuilder private func scarica(_ t: String) -> some View {
        Text(ScultoreModello.avviso(gia: scultura.fatti, libero: libero)).font(.caption).foregroundStyle(.secondary)
        Button { scultura.avvia(ancheCellulare: false) } label: { Label(t, systemImage: "arrow.down.circle") }.buttonStyle(.borderless)
    }
}
