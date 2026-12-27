import SwiftUI

/// "Rifallo meglio" sulla scheda: un tasto, che cosa e' cambiato in poche righe, e "Torna a quella di prima".
struct MiglioraSection: View {
    @EnvironmentObject var store: AppStore
    let projectId: UUID
    let prima: () -> Void
    let dopo: () -> Void
    @State private var esito: EsitoMigliora?
    @State private var cosa = ""

    var body: some View {
        Section {
            Button { rifai() } label: { Label("Rifallo meglio", systemImage: "wand.and.stars") }
            if let e = esito {
                Text(e.testo + (e.cambiato ? (e.video == projectId ? "\nGuarda le figure, poi tocca Fallo." : "\nLa copia e' nell'elenco dei video.") : "")).font(.footnote)
                if e.chiede {
                    TextField("Che cosa non ti piace?", text: $cosa, axis: .vertical).lineLimit(1...4)
                    Button("Rifallo cosi'") { rifai() }.disabled(cosa.trimmingCharacters(in: .whitespacesAndNewlines).count < 4)
                }
            }
            if store.haPrima(projectId) {
                Button { prima(); let t = store.tornaPrima(projectId); esito = EsitoMigliora(video: projectId, testo: t); dopo() } label: { Label("Torna a quella di prima", systemImage: "arrow.uturn.backward") }
            }
        } footer: { Text("Riparte da questo video: cambia solo le parti deboli e lascia stare il resto. Le parole che hai scritto tu non le tocca.") }
    }
    private func rifai() {
        let t = cosa.trimmingCharacters(in: .whitespacesAndNewlines)
        cosa = ""; esito = nil
        prima()
        Task { esito = await store.migliora(projectId, richiesta: t); dopo() }
    }
}
