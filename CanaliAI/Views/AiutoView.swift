import SwiftUI
import UIKit

/// Sotto il messaggio di un lavoro fermo: apre la pagina con la domanda pronta.
struct AiutoRiga: View {
    @EnvironmentObject var store: AppStore
    let scheda: SchedaAiuto
    @State private var apre = false

    var body: some View {
        Button { apre = true } label: {
            Label("Chiedi aiuto", systemImage: "questionmark.bubble").font(.footnote.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(Color.accentColor.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("chiedi-aiuto")
        .sheet(isPresented: $apre) {
            NavigationStack { AiutoView(scheda: scheda).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { apre = false } } } }.environmentObject(store)
        }
    }
}

/// Uno: copi la domanda. Due: incolli la risposta e scegli se tenerla. `scheda` nil = solo la risposta (da Regole).
struct AiutoView: View {
    @EnvironmentObject var store: AppStore
    let scheda: SchedaAiuto?
    @State private var conArgomento = false
    @State private var copiata = false
    @State private var risposta = ""
    @State private var letta: RispostaAiuto?
    @State private var esito: String?

    private var domanda: String {
        scheda?.domanda(versione: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", modello: Livelli.caricato?.rawValue ?? Livelli.aMano?.rawValue ?? "",
                        conArgomento: conArgomento, canali: store.channels.map(\.title)) ?? ""
    }

    var body: some View {
        Form {
            if let scheda {
                Section {
                    Text(domanda).font(.footnote).textSelection(.enabled)
                    if scheda.argomento != nil { Toggle("Aggiungi l'argomento del video", isOn: $conArgomento) }
                    Button { UIPasteboard.general.string = domanda; copiata = true } label: { Label(copiata ? "Copiata" : "Copia la domanda", systemImage: copiata ? "checkmark" : "doc.on.doc") }
                        .accessibilityIdentifier("copia-domanda")
                } header: { Text("1. La domanda") } footer: { Text("Leggila, copiala e mandala a chi programma l'app. Non ci sono i tuoi canali, le tue chat o i tuoi dati.") }
            }
            Section {
                TextField("Incolla qui la risposta", text: $risposta, axis: .vertical).lineLimit(3...8)
                PasteButton(payloadType: String.self) { pezzi in
                    guard let t = pezzi.first else { return }
                    Task { @MainActor in risposta = t; esito = nil; letta = RispostaAiuto.leggi(t) }
                }
                Button("Leggi la risposta") { esito = nil; letta = RispostaAiuto.leggi(risposta) }.disabled(risposta.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if case .no(let m)? = letta { Label(m, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
            } header: { Text(scheda == nil ? "La risposta" : "2. La risposta") } footer: { Text("Prendo solo la riga REGOLA. Tutto il resto lo ignoro.") }
            if case .regola(let r)? = letta {
                Section {
                    Text(r).font(.headline)
                    Button("Tienila") { chiudi(RulesStore.shared.tieni(delProgrammatore: r) ? "Tenuta. La trovi in Regole, con scritto \"dal programmatore\": la spegni o la cancelli quando vuoi." : "Questa regola non la posso usare.") }
                    Button("Solo stavolta") { RulesStore.shared.stavolta = r; chiudi("Va bene: vale per il prossimo video che chiedi in chat, poi sparisce.") }
                    Button("No", role: .cancel) { chiudi("Va bene, non la uso.") }
                } header: { Text("Vuoi questa regola?") } footer: { Text("Vale per tutti i canali.") }
            }
            if let esito { Section { Label(esito, systemImage: "checkmark.circle") } }
        }
        .onChange(of: conArgomento) { copiata = false }
        .onChange(of: risposta) { _, t in if case .regola? = letta, RispostaAiuto.leggi(t) != letta { letta = nil } }
        .navigationTitle(scheda == nil ? "Risposta" : "Chiedi aiuto").navigationBarTitleDisplayMode(.inline)
    }
    private func chiudi(_ t: String) { letta = nil; risposta = ""; esito = t }
}
