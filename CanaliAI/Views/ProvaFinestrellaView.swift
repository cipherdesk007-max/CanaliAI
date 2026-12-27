import SwiftUI
import UIKit

/// Impostazioni > Prova la finestrella: accesa o spenta, la prova, e il risultato in una schermata da mandare.
struct ProvaFinestrellaView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var prova = ProvaFinestrella.shared
    @ObservedObject private var finestra = Finestrella.shared
    @State private var copiato = false

    var body: some View {
        List {
            Section {
                Toggle("Finestrella quando esci", isOn: Binding(get: { finestra.accesa }, set: { finestra.accendi($0) }))
            } footer: { Text("Se esci mentre lavora, resta una finestrella col punto a cui è. Toccala per tornare.") }
            Section {
                if prova.inCorso {
                    HStack(spacing: 10) { ProgressView(); Text(prova.fase).font(.callout.bold()) }
                    Button("Ferma la prova", role: .destructive) { prova.ferma() }
                } else {
                    Button { copiato = false; prova.comincia(store) } label: { Label(prova.esito == nil ? "Comincia la prova" : "Rifai la prova", systemImage: "play.fill") }
                    if !prova.fase.isEmpty { Text(prova.fase).font(.caption).foregroundStyle(.secondary) }
                }
            } footer: { if prova.esito == nil || prova.inCorso { Text("Tocca Comincia, esci dall'app per 30 secondi, poi torna.") } }
            if let e = prova.esito, !prova.inCorso {
                Section {
                    ForEach(e.righe, id: \.nome) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: r.voto == .si ? "checkmark.circle.fill" : r.voto == .no ? "xmark.circle.fill" : "questionmark.circle")
                                .foregroundStyle(r.voto == .si ? .green : r.voto == .no ? .red : .secondary)
                            Text(r.nome).font(.callout.bold())
                            Spacer(minLength: 8)
                            Text(r.testo).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(e.insomma).font(.callout)
                    Button(copiato ? "Copiato" : "Copia il risultato") { UIPasteboard.general.string = e.rapporto; copiato = true }
                } header: { Text("Risultato") } footer: {
                    Text("\(e.telefono), iOS \(e.sistema), app \(e.versione). Il modello è provato con un comando piccolo: con un lavoro lungo iOS può essere più severo.")
                }
            }
        }
        .navigationTitle("Prova la finestrella")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// La riga nelle Impostazioni.
struct ProvaFinestrellaLink: View {
    var body: some View {
        Section { NavigationLink { ProvaFinestrellaView() } label: { Label("Prova la finestrella", systemImage: "pip") } } footer: { Text("Cosa continua se esci dall'app.") }
    }
}
