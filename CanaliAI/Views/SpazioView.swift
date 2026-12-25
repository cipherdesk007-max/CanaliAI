import SwiftUI

/// Impostazioni > Spazio e pulizia: quanto occupa ogni cosa e cosa si puo' togliere. Niente parte senza conferma.
struct SpazioView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var pulizia = Pulizia.shared
    @State private var scelte: Set<String> = []
    @State private var conferma = false

    private var toglibili: [VoceSpazio] { pulizia.voci.filter { $0.classe != .necessario } }
    private var scelti: [VoceSpazio] { toglibili.filter { scelte.contains($0.percorso) } }
    private func peso(_ v: [VoceSpazio]) -> String { Pulizia.leggibile(v.reduce(0) { $0 + $1.byte }) }

    var body: some View {
        Form {
            Section {
                if pulizia.voci.isEmpty && pulizia.conto { ProgressView("Conto lo spazio…") } else {
                    LabeledContent("YT Manager AI occupa", value: peso(pulizia.voci))
                    LabeledContent("Si puo' togliere", value: peso(toglibili))
                }
                if let e = pulizia.esito { Text(e).font(.caption).foregroundStyle(.secondary) }
            }
            ForEach(VoceSpazio.Gruppo.allCases, id: \.self) { g in
                let v = toglibili.filter { $0.gruppo == g }
                if !v.isEmpty { Section { ForEach(v) { riga($0) } } header: { Text("Da scegliere: \(Self.nome(g))") } }
            }
            Section {
                Toggle("Togli da soli i video pubblicati", isOn: $store.keepOnlyNeeded)
                    .onChange(of: store.keepOnlyNeeded) { Task { await pulizia.aggiorna() } }
            } footer: {
                Text("Dopo 3 giorni dalla pubblicazione. Restano su YouTube; copione, miniatura e statistiche restano nell'app.")
            }
            Section {
                ForEach(VoceSpazio.Gruppo.allCases, id: \.self) { g in
                    let v = pulizia.voci.filter { $0.gruppo == g && $0.classe == .necessario }
                    if !v.isEmpty {
                        DisclosureGroup {
                            ForEach(v) { x in
                                LabeledContent {
                                    Text(Pulizia.leggibile(x.byte))
                                } label: { Text(x.nome); if !x.nota.isEmpty { Text(x.nota) } }
                                    .font(.caption)
                            }
                        } label: { LabeledContent(Self.nome(g).prefix(1).uppercased() + Self.nome(g).dropFirst(), value: peso(v)) }
                    }
                }
            } header: { Text("Serve all'app") } footer: {
                Text("Qui non si tolgono canali, chat, accessi, regole ed esempi per l'addestramento. I modelli scaricati dall'app si tolgono in Chip e prestazioni o in Avanzate.")
            }
        }
        .navigationTitle("Spazio e pulizia")
        .navigationBarTitleDisplayMode(.inline)
        .task { pulizia.esito = nil; await pulizia.aggiorna() }
        .refreshable { await pulizia.aggiorna() }
        .safeAreaInset(edge: .bottom) {
            if !scelti.isEmpty {
                Button(role: .destructive) { conferma = true } label: {
                    Text("Togli \(scelti.count) (\(peso(scelti)))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).padding()
            }
        }
        .confirmationDialog("Togliere \(peso(scelti)) dal telefono?", isPresented: $conferma, titleVisibility: .visible) {
            Button("Togli per sempre", role: .destructive) {
                let p = Set(scelti.map(\.percorso))
                scelte = []
                Task { await pulizia.togli(p) }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(scelti.prefix(6).map(\.nome).joined(separator: ", ") + (scelti.count > 6 ? " e altre \(scelti.count - 6) cose" : "") + ". Non si puo' tornare indietro.")
        }
    }

    private func riga(_ v: VoceSpazio) -> some View {
        Button { if !scelte.insert(v.percorso).inserted { scelte.remove(v.percorso) } } label: {
            HStack {
                Image(systemName: scelte.contains(v.percorso) ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.nome).lineLimit(2).foregroundStyle(Color.primary)
                    if !v.nota.isEmpty { Text(v.nota).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Text(Pulizia.leggibile(v.byte)).font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityAddTraits(scelte.contains(v.percorso) ? .isSelected : [])
    }

    private static func nome(_ g: VoceSpazio.Gruppo) -> String {
        switch g {
        case .modelli: "modelli AI"
        case .voce: "voce"
        case .video: "video"
        case .foto: "foto"
        case .canali: "cartelle dei canali"
        case .mac: "lavori col Mac"
        case .dati: "dati dell'app"
        case .avanzi: "avanzi"
        case .altro: "altro"
        }
    }
}
