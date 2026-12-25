import SwiftUI

/// Canali > canale > Memoria: cosa ha imparato, da dove viene e com'e' andata. Tocca per correggere, scorri per cancellare.
struct MemoriaCanaleView: View {
    @EnvironmentObject private var store: AppStore
    let channelId: UUID
    @State private var nuova = ""
    @State private var correggo: String?
    @State private var testo = ""

    var body: some View {
        List {
            if let c = store.channel(channelId) {
                Section {
                    TextField("Insegna qualcosa: es. \"frasi piu' brevi\"", text: $nuova, axis: .vertical)
                    Button("Aggiungi") {
                        let t = nuova
                        nuova = ""
                        store.modificaMemoria(channelId) { $0.learn(t) }
                    }
                    .disabled(Curatore.pulisci(nuova).count <= 8)
                } footer: { Text("Quello che dici tu vince sempre sui consigli degli agenti. Se cambi idea, vale l'ultima.") }

                Section {
                    if c.lessons.isEmpty { Text("Ancora nessuna lezione: si riempie da sola con i video.").foregroundStyle(.secondary) }
                    ForEach(c.lessons.reversed(), id: \.self) { l in
                        Button { testo = l; correggo = l } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(l).foregroundStyle(Color.primary)
                                Text(MemoriaTesti.nota(l, c) ?? MemoriaTesti.origine(nil)).font(.caption).foregroundStyle(.secondary)
                                Text(MemoriaTesti.ruoli(l)).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("Cancella", role: .destructive) { store.modificaMemoria(channelId) { Curatore.togli(l, lezioni: &$0.lessons, quaderno: &$0.quaderno) } }
                        }
                    }
                } header: { Text("Imparate (\(c.lessons.count))") } footer: {
                    Text("In ogni video entrano solo quelle utili per l'argomento e per chi lavora, al massimo \(Curatore.massimoPrompt). Tocca per correggere, scorri per cancellare: quello che cancelli gli agenti non lo rimettono.")
                }

                if let tolte = c.quaderno?.tolte, !tolte.isEmpty {
                    Section {
                        DisclosureGroup("Messe da parte (\(tolte.count))") {
                            ForEach(tolte.reversed()) { t in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(t.testo).font(.callout)
                                    Text(t.motivo).font(.caption).foregroundStyle(.secondary)
                                    Button("Rimetti") { store.modificaMemoria(channelId) { $0.learn(t.testo) } }.font(.caption).buttonStyle(.borderless)
                                }
                            }
                        }
                    } footer: { Text("Doppioni, contraddette, vecchie o seguite da video andati male.") }
                }
            }
        }
        .navigationTitle("Memoria")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Correggi", isPresented: Binding(get: { correggo != nil }, set: { if !$0 { correggo = nil } }), presenting: correggo) { vecchia in
            TextField("Lezione", text: $testo)
            Button("Salva") { let t = testo; store.modificaMemoria(channelId) { Curatore.correggi(vecchia, in: t, lezioni: &$0.lessons, quaderno: &$0.quaderno) } }
            Button("Annulla", role: .cancel) {}
        }
    }
}
