import SwiftUI

/// Impostazioni > Regole, e Canali > canale > Regole. Righe da accendere, spostare, cambiare e cancellare, testo libero, regole dell'app e protezioni.
struct RegoleView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var fase
    @ObservedObject private var s = RulesStore.shared
    /// nil = tutti i canali.
    @State private var canale: UUID?
    @State private var nuova = ""
    @State private var libero = ""
    @State private var cambio: Cambio?
    @State private var testo = ""
    @State private var annullata: String?
    @FocusState private var scrivo: Bool

    init(canale: UUID? = nil) { _canale = State(initialValue: canale) }

    private enum Cambio { case riga(String), serie(RegolaDiSerie) }
    private var k: String? { canale?.uuidString }
    private var nome: String? { canale.flatMap { store.channel($0)?.title } }

    var body: some View {
        let v = RegoleVive.di(canale)
        List {
            Section {
                Picker("Valgono per", selection: $canale) {
                    Text("Tutti i canali").tag(UUID?.none)
                    ForEach(store.channels) { Text($0.title).tag(UUID?.some($0.id)) }
                }
            } footer: { Text(PaginaRegole.ordine) }
            mie(v)
            Section { NavigationLink { AiutoView(scheda: nil) } label: { Label("Incolla la risposta del programmatore", systemImage: "doc.on.clipboard") } }
            istruzioni
            contrasti(v)
            serie(v)
            Section {
                ForEach(RegolaFissa.tutte) { r in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(r.testo, systemImage: "lock")
                        Text(r.perche).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Protezioni, sempre accese") } footer: { Text("Nessuna regola le spegne, e nessuna regola accende il pilota automatico.") }
        }
        .navigationTitle("Regole")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { salvaLibero(); annullata = s.cambia { $0.annulla() }; libero = s.libro.testo(k) } label: { Label("Annulla ultima modifica", systemImage: "arrow.uturn.backward") }
                    .disabled(s.libro.passi.isEmpty)
            }
        }
        .onAppear { s.unisciColMac(); libero = s.libro.testo(k) }
        .onDisappear(perform: salvaLibero)
        .onChange(of: fase) { _, f in if f != .active { salvaLibero() } }     // l'app chiusa mentre scrivi non perde il testo
        .onChange(of: canale) { prima, _ in salvaLibero(prima); libero = s.libro.testo(k) }
        .onChange(of: scrivo) { _, si in if !si { salvaLibero() } }
        .onChange(of: s.libro) { vecchio, l in if !scrivo, libero == vecchio.testo(k) { libero = l.testo(k) } }     // cambiato dal Mac o dalla chat
        .alert("Cambia la regola", isPresented: Binding(get: { cambio != nil }, set: { if !$0 { cambio = nil } }), presenting: cambio) { c in
            TextField("Regola", text: $testo)
            Button("Salva") {
                let t = testo
                switch c {
                case .riga(let id): s.cambia { $0.cambia(id, in: t) }
                case .serie(let r): s.cambia { $0.cambiaSerie(r, canale: k, nome: nome, testo: t, attiva: true) }
                }
            }
            Button("Lascia com'è", role: .cancel) {}
        }
        .alert("Annullato", isPresented: Binding(get: { annullata != nil }, set: { if !$0 { annullata = nil } }), presenting: annullata) { _ in Button("Va bene") {} } message: { Text($0) }
    }

    private func salvaLibero() { salvaLibero(canale) }
    private func salvaLibero(_ c: UUID?) {
        let t = libero, n = c.flatMap { store.channel($0)?.title }
        if t != s.libro.testo(c?.uuidString) { s.cambia { $0.scriviTesto(t, canale: c?.uuidString, nome: n) } }
    }

    private func mie(_ v: RegoleVive) -> some View {
        let righe = s.libro.righe(k)
        return Section {
            TextField("Scrivi una regola: es. \"chiudi sempre con una domanda\"", text: $nuova, axis: .vertical)
            Button("Aggiungi") { let t = nuova; nuova = ""; s.cambia { $0.aggiungiTutte(t, canale: k, nome: nome) } }
                .disabled(LibroRegole.chiave(nuova).isEmpty)
            ForEach(righe) { r in
                Toggle(isOn: Binding(get: { r.attiva }, set: { si in s.cambia { $0.accendi(r.id, si) } })) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.testo)
                        nota(PaginaRegole.nota(r, in: v))
                        if r.attiva, let n = PaginaRegole.oreSue(r.testo, store.channels.filter { canale == nil || $0.id == canale }) { nota(n) }
                        if r.delProgrammatore { Label("Dal programmatore", systemImage: "wrench.and.screwdriver").font(.caption).foregroundStyle(.secondary) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { testo = r.testo; cambio = .riga(r.id) }
                }
            }
            .onDelete { i in let ids = i.map { righe[$0].id }; s.cambia { $0.togli(ids) } }
            .onMove { da, a in var ids = righe.map(\.id); ids.move(fromOffsets: da, toOffset: a); s.cambia { $0.ordina(ids) } }
        } header: { Text(nome.map { "Le tue, per \($0)" } ?? "Le tue, per tutti i canali") } footer: {
            let n = PaginaRegole.diTroppo(v)
            Text("Tocca per cambiare, scorri per cancellare, \"Modifica\" per spostare. Anche dalla chat: \"da adesso…\", \"togli la regola su…\", \"che regole hai?\"."
                + (n > 0 ? "\n\nSono tante: \(n) non entrano nelle istruzioni di tutti gli agenti, l'AI potrebbe non seguirle." : ""))
        }
    }

    private var istruzioni: some View {
        Section {
            TextField("Come vuoi i video, a parole tue", text: $libero, axis: .vertical).lineLimit(4...14).focused($scrivo)
            if scrivo { Button("Fatto") { scrivo = false } }
            ForEach(PaginaRegole.ferme(libero), id: \.self) { Label($0, systemImage: "nosign").font(.caption).foregroundStyle(.orange) }
        } header: { Text("Testo libero") } footer: { Text("Una frase o una riga per ogni cosa. Se una riga accesa qui sopra dice altro, vince la riga.") }
    }

    @ViewBuilder private func contrasti(_ v: RegoleVive) -> some View {
        let c = v.contrasti()
        if !c.isEmpty { Section("Non vanno d'accordo") { ForEach(c, id: \.self) { Label($0.testo, systemImage: "exclamationmark.triangle").font(.callout) } } }
    }

    private func serie(_ v: RegoleVive) -> some View {
        ForEach(["Testo", "Titolo e descrizione", "Scene"], id: \.self) { d in
            Section {
                ForEach(RegolaDiSerie.tutte.filter { $0.dove == d }) { r in
                    let mia = s.libro.serie(r.id, k)
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(isOn: Binding(get: { mia?.attiva ?? true }, set: { si in s.cambia { $0.cambiaSerie(r, canale: k, nome: nome, attiva: si) } })) {
                            Text(mia?.testo ?? r.testo).contentShape(Rectangle()).onTapGesture { testo = mia?.testo ?? r.testo; cambio = .serie(r) }
                        }
                        if let n = PaginaRegole.nota(r, s.libro, k, in: v) { nota(n) }
                        if PaginaRegole.cambiata(r, s.libro, k) { Button("Torna come prima") { s.cambia { $0.comePrima(r, canale: k) } }.font(.caption).buttonStyle(.borderless) }
                    }
                }
            } header: { Text("Dell'app: \(d.lowercased())") }
        }
    }
    private func nota(_ n: PaginaRegole.Nota) -> some View {
        Label(n.testo, systemImage: n.icona).font(.caption).foregroundStyle(n.segno == .ferma || n.segno == .attenzione ? Color.orange : Color.secondary)
    }
}

/// Nella scheda del video: com'e' andata, regola per regola.
struct RegoleVideoSection: View {
    let project: VideoProject
    var body: some View {
        let e = RegoleVive.ricontrolla(project)
        if !e.isEmpty {
            Section {
                ForEach(e, id: \.self) { r in
                    let stato = PaginaRegole.stato(r)
                    let (icona, colore): (String, Color) = r.saltata == true ? ("arrow.uturn.right", .secondary) : r.ok == true ? ("checkmark.shield", .green) : r.ok == false ? ("xmark.octagon", .orange)
                        : stato == "Non seguita" ? ("minus.circle", .secondary) : ("sparkles", .secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Label(r.testo, systemImage: icona).foregroundStyle(colore == .secondary ? Color.primary : colore)
                        Text(stato + (r.nota.map { ": " + $0 } ?? "")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Le tue regole") }
        }
    }
}
