import SwiftUI

/// Impostazioni > Cosa ha imparato: le abilita' da vedere, cambiare, provare e cancellare, e quello che non e' riuscita a imparare.
struct CosaHaImparatoView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var archivio = ImparaStore.shared

    var body: some View {
        List {
            Section { NavigationLink("Strumenti e schede") { SapereView() } }
            Section {
                if archivio.abilita.isEmpty { Text("Ancora niente.").foregroundStyle(.secondary) }
                ForEach(archivio.abilita) { a in
                    NavigationLink { AbilitaView(id: a.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.nome)
                            Text(Self.stato(a)).font(.caption).foregroundStyle(a.stato == .attiva ? Color.secondary : Color.orange)
                        }
                    }
                }
                .onDelete { quali in quali.map { archivio.abilita[$0].id }.forEach { archivio.cancella($0, engine: store.engine) } }
            } footer: {
                Text("Scrivi in chat \"impara a fare le miniature con meno testo\": cerca su piu' siti, prova, controlla, e lo tiene solo se funziona.")
            }
            if !archivio.mancanze.isEmpty {
                Section {
                    ForEach(archivio.mancanze) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.richiesta)
                            Text("Manca \(m.manca). Posso: \(m.vicino).").font(.caption).foregroundStyle(.secondary)
                            Button("Riprova in chat") { ChatStore.shared.invia(m.richiesta, store: store) }.font(.caption).buttonStyle(.borderless)
                        }
                    }
                    .onDelete { quali in quali.map { archivio.mancanze[$0].id }.forEach { archivio.togliMancanza($0) } }
                } header: { Text("Non ci e' riuscita") }
            }
        }
        .navigationTitle("Cosa ha imparato")
        .navigationBarTitleDisplayMode(.inline)
    }
    static func stato(_ a: Abilita) -> String {
        switch a.stato {
        case .attiva: "\(a.campo.nome) · la usa \(a.quandoDetto)"
        case .daProvare: "\(a.campo.nome) · da provare"
        case .spenta: a.spentaDaSola == true ? "Spenta da sola: due volte non ha funzionato" : "Spenta"
        }
    }
}

struct AbilitaView: View {
    let id: UUID
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var chiudi
    @ObservedObject private var archivio = ImparaStore.shared
    @State private var nome = ""
    @State private var quando = ""
    @State private var elimina = false
    @State private var inviata = false

    private var a: Abilita? { archivio.abilita.first { $0.id == id } }

    var body: some View {
        Form {
            if let a {
                Section {
                    Toggle("Usala", isOn: Binding(get: { a.stato != .spenta }, set: { archivio.accendi(id, $0) }))
                    TextField("Nome", text: $nome).onSubmit(salva)
                    if a.campo != .sito, a.campo != .strumento {
                        TextField("Tutti i video", text: $quando).onSubmit(salva).textInputAutocapitalization(.never)
                    }
                } footer: {
                    if a.campo != .sito, a.campo != .strumento { Text("Nella seconda riga gli argomenti, separati da virgole. Vuota = tutti i video.") }
                }
                Section(a.campo == .sito ? "I passi" : "Cosa fa") {
                    ForEach(a.leve) { l in
                        if let limiti = Leva.limiti(l.tipo) {
                            Stepper(l.testo, value: Binding(get: { l.n ?? limiti.1 }, set: { n in
                                archivio.cambia(id) { x in if let i = x.leve.firstIndex(where: { $0.id == l.id }) { x.leve[i].n = n } }
                            }), in: limiti.0)
                        } else { Text(l.testo) }
                    }
                    .onDelete { q in if a.leve.count + a.consigli.count > q.count { archivio.cambia(id) { $0.leve.remove(atOffsets: q) } } }
                    ForEach(a.consigli, id: \.self) { Text($0) }
                        .onDelete { q in if a.leve.count + a.consigli.count > q.count { archivio.cambia(id) { $0.consigli.remove(atOffsets: q) } } }
                }
                if let p = a.programma { ProgramminoView(id: p) }
                Section("Come va") {
                    LabeledContent("Imparata", value: a.nata.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent("Riuscita", value: a.riuscite == 1 ? "1 volta" : "\(a.riuscite) volte")
                    LabeledContent("Non riuscita", value: a.fallite == 1 ? "1 volta" : "\(a.fallite) volte")
                    if let p = a.problema { Text(p).font(.caption).foregroundStyle(.orange) }
                    if !a.prova.isEmpty { DisclosureGroup("La prova") { Text(a.prova).font(.caption).textSelection(.enabled) } }
                }
                if !a.fonti.isEmpty {
                    Section("Letto su") { ForEach(a.fonti, id: \.self) { f in if let u = URL(string: f.url) { Link(f.sito, destination: u) } } }
                }
                Section {
                    // passa dalla coda della chat: un lavoro per volta
                    Button(inviata ? "La risposta arriva in Chat" : "Prova adesso") { salva(); inviata = true; ChatStore.shared.invia("prova l'abilita' \(a.nome)", store: store) }.disabled(inviata)
                    Button("Dimentica", role: .destructive) { elimina = true }
                }
            } else { Text("Non c'e' piu'.").foregroundStyle(.secondary) }
        }
        .navigationTitle(a?.nome ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { nome = a?.nome ?? ""; quando = a?.quando.joined(separator: ", ") ?? "" }
        .onDisappear(perform: salva)
        .confirmationDialog("Dimenticare questa abilita'?", isPresented: $elimina, titleVisibility: .visible) {
            Button("Dimentica", role: .destructive) { archivio.cancella(id, engine: store.engine); chiudi() }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Non la usera' piu'. I video gia' fatti restano come sono.") }
    }
    private func salva() {
        guard let a else { return }
        let n = nome.trimmingCharacters(in: .whitespacesAndNewlines), q = Abilita.argomenti(quando)
        if (!n.isEmpty && n != a.nome) || q != a.quando { archivio.cambia(id) { if !n.isEmpty { $0.nome = n }; $0.quando = q } }
    }
}
