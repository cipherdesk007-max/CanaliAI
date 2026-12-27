import SwiftUI

/// Impostazioni > Cosa puo' fare la tua AI: decide l'utente. La logica sta in Agents/Permessi.swift.
struct CosaPuoFareView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var mac = MacStudio.shared
    @State private var p = Permessi.ora
    @AppStorage("immaginiVere") private var immaginiVere = true
    @AppStorage(Siti.chiave) private var sitiFidati = ""

    private func voce(_ v: Permessi.Voce) -> some View {
        let acceso = p[keyPath: v.tasto]
        return Toggle(isOn: Binding(get: { p[keyPath: v.tasto] }, set: { si in
            p[keyPath: v.tasto] = si
            Permessi.ora = p
            if v == .autopilota, !si, store.autopilotRunning { store.stopAutopilot() }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(v.nome)
                Text(v.spiega(acceso)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        Form {
            Section {
                voce(.parolacce); voce(.temiDuri); voce(.opinioni); voce(.finzione)
            } header: { Text("Nei video e in chat") } footer: {
                Text("Quello che chiedi lo fa. Se ha un dubbio te lo dice una volta, in una riga, e va avanti.")
            }
            Section {
                Picker("Quanto chiede", selection: $p.chiede) { ForEach(Permessi.Chiede.allCases) { Text($0.nome).tag($0) } }
                    .onChange(of: p.chiede) { Permessi.ora = p }
                voce(.autopilota)
            } header: { Text("Prima di agire") } footer: {
                Text("Pagare e cancellare chiedono sempre il tuo si'. Pubblicare anche, a meno che tu abbia acceso l'automatico.")
            }
            Section("Internet") {
                voce(.internet)
                voce(.fontiScelte).disabled(!p.internet)
                voce(.browser).disabled(!p.internet)
                VStack(alignment: .leading, spacing: 2) {
                    TextField("Siti di cui ti fidi, per esempio museo.it", text: $sitiFidati).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .onSubmit { sitiFidati = Siti.leggi(sitiFidati).joined(separator: " ") }
                    Text("Separati da uno spazio, al massimo \(Siti.massimo). Per gli Short guarda li' insieme a Wikipedia, se il sito lo permette. Gli altri siti solo se Wikipedia non basta.").font(.caption).foregroundStyle(.secondary)
                }.disabled(!p.internet)
                Toggle(isOn: $immaginiVere) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Foto e filmati veri")
                        Text("Solo da archivi liberi e con licenza chiara; autore e licenza finiscono nella descrizione.").font(.caption).foregroundStyle(.secondary)
                    }
                }.disabled(!p.internet)
            }
            Section {
                Picker("Chi lavora", selection: $mac.modo) { ForEach(MacStudio.Modo.allCases) { Text($0.label).tag($0) } }
            } header: { Text("Mac") } footer: { Text("Facoltativo, solo col cavo.") }
            Section {
                ForEach(NoVero.allCases) { n in
                    DisclosureGroup(n.nome) { Text(n.vicino).font(.caption).foregroundStyle(.secondary) }
                }
            } header: { Text("Quello che non fa mai") } footer: {
                Text("L'elenco e' tutto qui. Se scrive \"non ci riesco\" non e' un divieto: le manca uno strumento, o il modello non ce la fa.")
            }
        }
        .navigationTitle("Cosa puo' fare la tua AI")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { p = Permessi.ora }   // si cambia anche dalla chat
    }
}
