import SwiftUI

/// Impostazioni > Cosa ha imparato > Strumenti e schede: i siti gratis che usa, quello che ha studiato, le strade che hanno funzionato.
struct SapereView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var sapere = SapereStore.shared
    @State private var studiati: [(tema: String, schede: Int, daSole: Int, vecchio: Bool, quando: Date)] = []
    @State private var indirizzo = ""
    @State private var uso = StrumentoWeb.Uso.trascrivere
    @State private var avviso: String?

    var body: some View {
        List {
            Section {
                if studiati.isEmpty { Text("Ancora niente.").foregroundStyle(.secondary) }
                ForEach(studiati, id: \.tema) { x in
                    NavigationLink { SchedeView(tema: x.tema) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(x.tema)
                            Text("\(x.schede) schede\(x.daSole > 0 ? ", \(x.daSole) di una fonte sola" : "")\(x.vecchio ? " · da ricontrollare" : "")").font(.caption).foregroundStyle(x.vecchio ? Color.orange : Color.secondary)
                        }
                    }
                }
                .onDelete { q in q.map { studiati[$0].tema }.forEach { Libreria.shared.dimentica(tema: $0) }; ricarica() }
            } header: { Text("Studiato") } footer: { Text("Scrivi in chat \"studia i vulcani\".") }

            ForEach(StrumentoWeb.Uso.allCases, id: \.self) { u in
                let l = sapere.strumenti.filter { $0.uso == u }
                if !l.isEmpty {
                    Section(u.nome) {
                        if let s = u.daSola { Text("Prima da sola: \(s).").font(.caption).foregroundStyle(.secondary) }
                        ForEach(l) { s in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.nome)
                                Text(s.sito).font(.caption).foregroundStyle(.secondary)
                                Text(s.stato).font(.caption).foregroundStyle(s.fallite >= 2 ? Color.orange : Color.secondary)
                            }
                        }
                        .onDelete { q in q.map { l[$0].nome }.forEach(sapere.togli) }
                    }
                }
            }
            Section {
                TextField("https://…", text: $indirizzo).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Picker("Serve per", selection: $uso) { ForEach(StrumentoWeb.Uso.allCases, id: \.self) { Text($0.nome).tag($0) } }
                Button("Aggiungi") {
                    guard let u = URL(string: indirizzo.trimmingCharacters(in: .whitespaces)) else { avviso = "L'indirizzo non va bene."; return }
                    avviso = sapere.aggiungi(u, uso, uso.nome)
                    if avviso == nil { indirizzo = "" }
                }.disabled(indirizzo.isEmpty)
                if let avviso { Text(avviso).font(.caption).foregroundStyle(.orange) }
            } header: { Text("Aggiungi un sito") } footer: { Text("Solo siti gratis e senza registrazione. Se due volte non va, lo mette da parte.") }

            if !sapere.soluzioni.isEmpty {
                Section {
                    ForEach(sapere.soluzioni) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.cosa).lineLimit(2)
                            Text("\(s.testo) · riuscita \(s.riuscite == 1 ? "una volta" : "\(s.riuscite) volte")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { q in q.map { sapere.soluzioni[$0].id }.forEach(sapere.togliSoluzione) }
                } header: { Text("Problemi risolti") } footer: { Text("La prossima volta prova prima queste strade.") }
            }
        }
        .navigationTitle("Strumenti e schede")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: ricarica)
    }
    private func ricarica() { studiati = Libreria.shared.studiati() }
}

private struct SchedeView: View {
    let tema: String
    @State private var schede: [Libreria.Voce] = []
    var body: some View {
        List {
            ForEach(schede, id: \.self) { v in
                VStack(alignment: .leading, spacing: 4) {
                    Text(v.testo)
                    Text("\(v.da.sito) · \(StrumentoWeb.giorno(v.da.data ?? v.salvato))\(v.daSola ? " · solo questa fonte" : " · confermata")").font(.caption).foregroundStyle(v.daSola ? Color.orange : Color.secondary)
                    if let u = URL(string: v.url) { Link("Apri la fonte", destination: u).font(.caption) }
                }
            }
            .onDelete { q in q.map { schede[$0] }.forEach(Libreria.shared.dimentica(_:)); schede = Libreria.shared.schede(tema) }
        }
        .navigationTitle(tema)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { schede = Libreria.shared.schede(tema) }
    }
}
