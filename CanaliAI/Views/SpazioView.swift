import SwiftUI

/// Impostazioni > Spazio e pulizia: quanto occupa ogni cosa e cosa si puo' togliere. Niente parte senza conferma.
struct SpazioView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var pulizia = Pulizia.shared
    @State private var scelte: Set<String> = []
    @State private var conferma = false
    @State private var chiedo = false
    @State private var tutto: String?
    @State private var persi: (problema: String?, rimedio: Migrazione.Rimedio?) = (nil, nil)

    private var toglibili: [VoceSpazio] { pulizia.voci.filter { $0.classe != .necessario } }
    private var scelti: [VoceSpazio] { toglibili.filter { scelte.contains($0.percorso) } }
    private var notaPersi: String {
        guard let p = persi.problema else { return "Dopo l'ultima pulizia qualcosa e' cambiato. Rimettendo la copia, quello che c'e' adesso resta anche in \(Cartella.inFile)." }
        let copia = persi.rimedio == nil ? "Non ho una copia da rimettere." : "Rimettendo la copia, quello che c'e' adesso resta anche in \(Cartella.inFile)."
        return "Problema trovato: \(p). \(copia)"
    }
    private func peso(_ v: [VoceSpazio]) -> String { Pulizia.leggibile(v.reduce(0) { $0 + $1.byte }) }

    var body: some View {
        Form {
            if persi.problema != nil || persi.rimedio != nil {
                Section {
                    if let r = persi.rimedio { Button("Rimetti \(r.cose) del \(r.data)") { chiedo = true } }
                    if persi.problema != nil { Button("Vai avanti con i dati di adesso") { pulizia.scegli(rimetti: false); persi = Aggiornamento.persi } }
                } header: { Text("Dati da controllare") } footer: {
                    Text(notaPersi)
                }
            }
            Section {
                if pulizia.voci.isEmpty && pulizia.conto { ProgressView("Conto lo spazio…") } else {
                    LabeledContent("YT Manager AI occupa", value: peso(pulizia.voci))
                    LabeledContent("Si puo' togliere", value: peso(toglibili))
                }
                if let e = pulizia.esito { Text(e).font(.caption).foregroundStyle(.secondary) }
            }
            Section {
                if pulizia.vecchi != nil { VecchiView(nelModulo: true) }
                Button(role: .destructive) { Task { tutto = await pulizia.anteprima() } } label: {
                    if pulizia.pulendo { ProgressView("Pulisco…") } else { Text("Pulisci tutto, tieni solo Google e canali") }
                }
                .disabled(pulizia.pulendo || persi.problema != nil)
            } footer: { Text("Toglie chat vecchie, video gia' pubblicati, copie, cache e modelli che non si usano piu'.") }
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
                Text("Qui non si tolgono canali, accessi, regole ed esempi per l'addestramento. I modelli scaricati dall'app si tolgono in Chip e prestazioni o in Avanzate.")
            }
        }
        .navigationTitle("Spazio e pulizia")
        .navigationBarTitleDisplayMode(.inline)
        .task { pulizia.esito = nil; persi = Aggiornamento.persi; await pulizia.aggiorna() }
        .refreshable { await pulizia.aggiorna() }
        .safeAreaInset(edge: .bottom) {
            if !scelti.isEmpty {
                Button(role: .destructive) { conferma = true } label: {
                    Text("Togli \(scelti.count) (\(peso(scelti)))").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).padding()
            }
        }
        .confirmationDialog("Pulire tutto?", isPresented: Binding(get: { tutto != nil }, set: { if !$0 { tutto = nil } }), titleVisibility: .visible, presenting: tutto) { _ in
            Button("Pulisci tutto", role: .destructive) { pulizia.pulisciTutto(store) }
            Button("Annulla", role: .cancel) {}
        } message: { Text($0 + " Non si puo' tornare indietro.") }
        .confirmationDialog("Rimettere la copia di riserva?", isPresented: $chiedo, titleVisibility: .visible) {
            Button("Rimetti") { pulizia.scegli(rimetti: true); persi = Aggiornamento.persi }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Torna quello che manca, com'era il \(persi.rimedio?.data ?? "")") }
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

/// Dopo la pulizia grande: i video mai pubblicati che c'erano gia'. Finche' non rispondi restano.
struct VecchiView: View {
    var nelModulo = false
    @ObservedObject private var pulizia = Pulizia.shared
    var body: some View {
        if let v = pulizia.vecchi {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(v.quanti == 1 ? "1 video mai pubblicato" : "\(v.quanti) video mai pubblicati"), \(Pulizia.leggibile(v.byte)). Li cancello?").font(.subheadline)
                HStack {
                    Button("Cancella", role: .destructive) { pulizia.decidi(cancella: true) }.buttonStyle(.borderedProminent).tint(.red)
                    Button("Tienili") { pulizia.decidi(cancella: false) }.buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(nelModulo ? 0 : 12)
            .background(nelModulo ? AnyShapeStyle(.clear) : AnyShapeStyle(.regularMaterial))
        }
    }
}
