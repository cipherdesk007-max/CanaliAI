import SwiftUI

/// Canali > canale > Istruzioni: le stesse domande della chat, con le risposte pronte da toccare; prova, correzioni e "va bene cosi'".
struct IstruzioniView: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var gestione = Gestione.shared
    let id: UUID
    @State private var testi: [String: String] = [:]
    @State private var note: [String: String] = [:]
    @State private var cancello = false
    @State private var correzione = ""
    @State private var argomento = ""
    @State private var avviso: String?
    @State private var copio = false

    var body: some View {
        List {
            if let c = store.channel(id) {
                Section {
                    Text("Rispondi una volta. Poi l'app fa un video di prova, tu dici cosa cambiare, e dopo il tuo \"va bene cosi'\" puoi accendere il pilota automatico.").font(.callout)
                    if store.channels.count > 1 { Button("Copia da un altro canale…") { copio = true } }
                }
                ForEach(IstruzioniCanale.domande, id: \.self) { p in domanda(p, c) }
                prova(c)
                if let e = c.esperimento, let l = LevaCanale(rawValue: e.leva) {
                    Section("Modifica in prova") {
                        Text("Sto provando \(l.nome), una modifica per volta.")
                        Button("Ferma questa prova", role: .destructive) { store.cambiaIstruzioni(id) { $0.esperimento = nil } }
                    }
                }
                Section {
                    Button("Domanda per l'AI di YouTube Studio") { ChatStore.shared.chiediAStudio(c, store: store); avviso = "La domanda pronta e' nella conversazione di \(c.title)." }
                } footer: { Text("La incolli tu in Studio: l'app non clicca e non scrive li'. La risposta incollata in chat viene confrontata con i numeri veri.") }
            }
        }
        .navigationTitle("Istruzioni")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            store.cambiaIstruzioni(id) { if $0.istruzioni == nil { $0.istruzioni = IstruzioniCanale() } }
            if store.channel(id)?.isConnected == true { _ = try? await store.leggiProfilo(id) }
        }
        .sheet(isPresented: $copio) { CopiaIstruzioniView(id: id) }
        .alert("Istruzioni", isPresented: Binding(get: { avviso != nil }, set: { if !$0 { avviso = nil } })) { Button("Ok") {} } message: { Text(avviso ?? "") }
    }

    private func domanda(_ p: IstruzioniCanale.Passo, _ c: Channel) -> some View {
        let data = c.istruzioni?.risposte[p.rawValue]
        return Section {
            Text(IstruzioniCanale.chiede(p)).font(.callout)
            if let data { Label(data.isEmpty ? "Nessuna preferenza" : data, systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(IstruzioniCanale.pronte(p, canale: c, letti: gestione.profili[id]), id: \.self) { r in
                        Button(r) { rispondi(p, r) }.buttonStyle(.bordered).font(.footnote).lineLimit(1)
                    }
                }
            }
            HStack {
                TextField("Con parole tue", text: Binding(get: { testi[p.rawValue] ?? "" }, set: { testi[p.rawValue] = $0 }), axis: .vertical)
                Button("Salva") { rispondi(p, testi[p.rawValue] ?? "") }.buttonStyle(.borderless).disabled((testi[p.rawValue] ?? "").isEmpty)
            }
            if let n = note[p.rawValue], !n.isEmpty { Text(n).font(.caption).foregroundStyle(.secondary) }
        } header: { Text(IstruzioniCanale.titolo(p)) }
    }
    private func rispondi(_ p: IstruzioniCanale.Passo, _ s: String) {
        switch store.rispondiIstruzioni(id, p, s) {
        case .bene(let n): note[p.rawValue] = n; testi[p.rawValue] = ""
        case .riprova(let n): note[p.rawValue] = n
        }
    }

    @ViewBuilder private func prova(_ c: Channel) -> some View {
        let x = c.istruzioni, risposte = IstruzioniCanale.domande.filter { x?.risposte[$0.rawValue] != nil }.count
        Section {
            if let v = x?.prova.flatMap({ v in store.projects.first { $0.id == v } }) {
                NavigationLink { EditorView(projectId: v.id) } label: { Label(v.youtubeTitle, systemImage: "play.rectangle") }
                TextField("Cosa cambiare", text: $correzione, axis: .vertical)
                Button("Salva come regola") { avviso = store.cambiaIstruzioni(id) { IstruzioniCanale.correggi(correzione, a: &$0) }; correzione = "" }.disabled(correzione.isEmpty)
                Button("Cancella il video di prova", role: .destructive) { cancello = true }
                    .alert("Cancellare il video di prova?", isPresented: $cancello) {
                        Button("Cancella", role: .destructive) { store.cancellaVideo(v.id) }
                        Button("Annulla", role: .cancel) {}
                    } message: { Text("Le istruzioni e le regole del canale restano.") }
            }
            TextField("Argomento della prova (vuoto = lo scelgo io)", text: $argomento)
            Button(x?.prova == nil ? "Fai il video di prova" : "Rifai la prova") {
                let a = argomento.trimmingCharacters(in: .whitespaces)
                Task { await store.faiProvaCanale(id, argomento: a.isEmpty ? nil : a) }
            }.disabled(!store.libero || risposte < IstruzioniCanale.domande.count)
            if x?.prova != nil {
                Button("Va bene cosi'") { avviso = store.approvaIstruzioni(id) ?? "Adesso puoi accendere il pilota automatico: l'interruttore e' nella pagina del canale." }.font(.body.bold())
            }
            if let d = x?.approvate { Label("Approvate il \(d.formatted(date: .abbreviated, time: .omitted))", systemImage: "checkmark.seal") }
        } header: { Text("Video di prova") } footer: {
            Text(risposte < IstruzioniCanale.domande.count ? "Mancano \(IstruzioniCanale.domande.count - risposte) risposte." : "La prova resta sul telefono: su YouTube va solo se la pubblichi tu.")
        }
    }
}

private struct CopiaIstruzioniView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let id: UUID
    @State private var da: UUID?
    @State private var parti: Set<IstruzioniCanale.Parte> = []

    var body: some View {
        NavigationStack {
            Form {
                Picker("Da", selection: $da) {
                    Text("Scegli").tag(UUID?.none)
                    ForEach(store.channels.filter { $0.id != id }) { Text($0.title).tag(UUID?.some($0.id)) }
                }
                Section {
                    ForEach(IstruzioniCanale.Parte.allCases) { p in
                        Toggle(p.nome.prefix(1).uppercased() + p.nome.dropFirst(), isOn: Binding(get: { parti.contains(p) }, set: { if $0 { parti.insert(p) } else { parti.remove(p) } }))
                    }
                } header: { Text("Cosa copio") } footer: { Text("Argomento, memoria, video di prova e pilota restano di ogni canale.") }
            }
            .navigationTitle("Copia")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Copia") {
                        if let a = da.flatMap(store.channel) { store.cambiaIstruzioni(id) { IstruzioniCanale.copia(parti, da: a, a: &$0) } }
                        chiudi()
                    }.disabled(da == nil || parti.isEmpty)
                }
            }
        }
    }
}

struct IstruzioniRiga: View {
    @EnvironmentObject private var store: AppStore
    let id: UUID
    var body: some View {
        let x = store.channel(id)?.istruzioni
        LabeledContent { Text(x?.approvate != nil ? "Fatte" : x == nil ? "Da fare" : "A meta'") } label: { Label("Istruisci il canale", systemImage: "graduationcap") }
    }
}

/// Compare solo dopo "va bene cosi'" (o se il pilota c'era gia'); altrimenti dice cosa manca.
struct PilotaToggle: View {
    @EnvironmentObject private var store: AppStore
    let id: UUID
    @Binding var acceso: Bool
    var body: some View {
        if let c = store.channel(id), c.pilotaPermesso || c.autopilot { Toggle("Pilota automatico", isOn: $acceso) }
        else { Text("Il pilota automatico compare qui dopo le istruzioni, il video di prova e il tuo \"va bene cosi'\".").font(.footnote).foregroundStyle(.secondary) }
    }
}

struct QuantiVideoRows: View {
    @Binding var c: Channel
    var body: some View {
        Stepper("Da pubblicare: \(c.videosPerDay) al giorno", value: $c.videosPerDay, in: 1...QuantiVideo.massimo)
        if let a = QuantiVideo.avviso(c.videosPerDay) { Text(a).font(.caption).foregroundStyle(.orange) }
        Stepper("Da preparare a ogni giro: \(c.daPreparare)", value: Binding(get: { c.daPreparare }, set: { c.produzione = $0 == c.videosPerDay ? nil : $0 }), in: 1...500)
        Text("Prepararne tanti non ha un limite: aspetto solo se il telefono e' caldo o scarico, e mi fermo se manca spazio.").font(.caption).foregroundStyle(.secondary)
    }
}
