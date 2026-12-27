import SwiftUI
import UIKit

/// Tre tocchi: copia la domanda e apri Claude, inviala tu, torna e incolla la risposta.
struct ScrittoFuoriView: View {
    let canale: Channel
    let fatto: (VideoProject) -> Void
    @EnvironmentObject private var store: AppStore
    @Environment(\.openURL) private var apri
    @Environment(\.dismiss) private var chiudi
    @State var argomento: String
    @State private var testo = ""
    @State private var fonti: [String] = []
    @State private var avviso: String?

    private var pronto: String { argomento.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                TextField("Come si formano i diamanti?", text: $argomento, axis: .vertical)
                Button {
                    UIPasteboard.general.string = ScrittoFuori.domanda(pronto, canale: canale.niche.isEmpty ? canale.title : canale.niche, lingua: canale.language,
                                                                       gancio: ControlloScena.paroleGancio, frase: ControlloScena.paroleFrase)
                    apri(ScrittoFuori.pagina)
                } label: { Label("Copia la domanda e apri Claude", systemImage: "doc.on.doc") }
                .disabled(pronto.isEmpty)
            } header: { Text("1. L'argomento") } footer: {
                Text("In Claude tieni premuto, tocca Incolla e invia. Usi il tuo account: l'app non ci entra e non scrive al posto tuo.")
            }
            Section {
                PasteButton(payloadType: String.self) { pezzi in
                    guard let t = pezzi.first else { return }
                    Task { @MainActor in ricevi(t) }
                }
                if let avviso { Text(avviso).font(.caption).foregroundStyle(.orange) }
                if !testo.isEmpty {
                    TextField("Testo", text: $testo, axis: .vertical).lineLimit(6...20)
                    ForEach(fonti, id: \.self) { f in if let u = URL(string: f) { Link(f, destination: u).font(.caption).lineLimit(1) } }
                }
            } header: { Text("2. La risposta") } footer: { Text("Copia tutta la risposta di Claude, torna qui e tocca Incolla.") }
            Section {
                Button {
                    Task {
                        if let p = await store.creaDalTesto(channel: canale, testo: testo) {
                            chiudi()
                            try? await Task.sleep(nanoseconds: 600_000_000)   // prima si chiude questa pagina, poi si apre il video
                            fatto(p)
                        } else { avviso = store.createFailure }
                    }
                } label: { Label("Fai lo Short con questo testo", systemImage: "wand.and.stars") }
                .disabled(store.working || testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } header: { Text("3. Il video") } footer: { Text("Leggilo prima: queste parole vanno nel video cosi' come sono e l'app non ne controlla i fatti.") }
        }
        .navigationTitle("Fallo scrivere a Claude")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func ricevi(_ t: String) {
        guard let r = ScrittoFuori.leggi(t) else { avviso = "Qui non trovo un testo da leggere. Copia tutta la risposta e riprova."; return }
        testo = r.testo; fonti = r.fonti
        avviso = CopioneMio.avviso(store.misuraTesto(r.testo))
    }
}
