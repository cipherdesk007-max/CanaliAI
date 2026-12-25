import SwiftUI

/// Il piano di un canale: idee da approvare, approvate, ferme, fatte. Le stesse cose si fanno in chat.
struct PianoView: View {
    @EnvironmentObject var store: AppStore
    let id: UUID
    @State private var nuova = ""
    @State private var lungo = false
    @State private var cerco = false
    @State private var esito: String?
    @State private var aperta: IdeaPiano?

    var body: some View {
        let c = store.channel(id) ?? Channel(title: ""), date = Piano.date(c, tutti: store.projects), tutte = c.piano ?? []
        func di(_ s: StatoIdea) -> [IdeaPiano] { tutte.filter { $0.stato == s }.sorted { (date[$0.id] ?? .distantFuture) < (date[$1.id] ?? .distantFuture) } }
        return List {
            Section {
                TextField("Un video su…", text: $nuova, axis: .vertical)
                if c.contentMix != .shorts { Toggle("Video lungo", isOn: $lungo) }
                Button("Aggiungi al piano") { aggiungi() }.disabled(ScriptParser.content(nuova).isEmpty)
                Button { cerca() } label: { Label(cerco ? "Cerco idee…" : "Proponimi 3 idee", systemImage: "lightbulb") }.disabled(cerco || !store.libero)
            } footer: { Text(esito ?? "Puoi scrivere anche durata, tono e frasi: \"i polpi, 30 secondi, tono ironico, di' \u{201C}tre cuori\u{201D}, evita la politica\".") }

            let p = di(.proposta)
            if !p.isEmpty {
                Section("Da approvare") {
                    ForEach(p) { i in
                        riga(i, date[i.id])
                        HStack {
                            Button { scegli(i, true) } label: { Label("Si'", systemImage: "checkmark") }.tint(.green)
                            Button { scegli(i, false) } label: { Label("No", systemImage: "xmark") }.tint(.red)
                            Button { aperta = i } label: { Label("Cambia", systemImage: "pencil") }
                        }.buttonStyle(.bordered).font(.footnote)
                    }
                }
            }
            if !di(.inCorso).isEmpty { Section("In lavorazione") { ForEach(di(.inCorso)) { riga($0, date[$0.id]) } } }
            Section {
                let a = di(.approvata)
                if a.isEmpty { Text("Nessuna idea approvata.").foregroundStyle(.secondary) }
                ForEach(a) { i in Button { aperta = i } label: { riga(i, date[i.id]) }.foregroundStyle(.primary) }
                    .onDelete { x in x.map { a[$0] }.forEach { scegli($0, false) } }
                    .onMove { da, a2 in sposta(a, da, a2) }
                if !a.isEmpty { Button { esito = store.faiAdesso(id, Piano.prossima(c).map { [$0.id] } ?? []) } label: { Label("Fai il prossimo adesso", systemImage: "play.fill") }.disabled(!store.libero) }
            } header: { HStack { Text("Approvate"); Spacer(); EditButton().font(.caption) } } footer: { Text("Date dagli orari studiati per il canale. Tocca per cambiare testo o giorno, Modifica per riordinare.") }
            if !di(.ferma).isEmpty { Section("Ferme") { ForEach(di(.ferma)) { i in Button { aperta = i } label: { riga(i, nil) }.foregroundStyle(.primary) } } }
            if let r = c.rubriche, !r.isEmpty {
                Section("Serie e appuntamenti") {
                    ForEach(r) { x in VStack(alignment: .leading) { Text(x.nome); Text((x.giorno.map { "ogni \(Quando.settimana[$0 - 1])" } ?? "serie") + (x.puntate.map { ", \($0) puntate" } ?? "")).font(.caption).foregroundStyle(.secondary) } }
                        .onDelete { k in store.modificaPiano(id) { $0.rubriche?.remove(atOffsets: k) } }
                }
            }
            if !di(.fatta).isEmpty { Section("Fatte") { ForEach(di(.fatta).suffix(10).reversed()) { riga($0, nil) } } }
        }
        .navigationTitle("Piano").navigationBarTitleDisplayMode(.inline)
        .onAppear { store.allineaPiani() }
        .sheet(item: $aperta) { IdeaFoglio(canale: id, idea: $0, quando: date[$0.id]) }
    }

    private func riga(_ i: IdeaPiano, _ d: Date?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(i.testo)
            Text([i.lungo ? "video lungo" : "Short", (d ?? (i.stato == .fatta ? i.quando : nil)).map { ChannelFolder.dateFormat.string(from: $0) }, i.serie, i.tua ? "tua" : nil].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            if i.stato == .proposta { Text("Perche': \(i.motivo)").font(.caption) }
            if let r = i.indicazioni, !r.vuote { Text(r.aParole).font(.caption).foregroundStyle(.tint) }
            if let n = i.nota { Text(n).font(.caption).foregroundStyle(.orange) }
        }
    }
    private func scegli(_ i: IdeaPiano, _ si: Bool) {
        store.modificaPiano(id) { c in Piano.cambia(&c, i.id) { $0.stato = si ? .approvata : .scartata; $0.nota = nil } }
        if si { esito = store.avviaApprovate(id, [i.id]) }
    }
    private func aggiungi() {
        let (ind, resto) = Indicazioni.leggi(nuova)
        let testo = (ind.argomento ?? resto).trimmingCharacters(in: CharacterSet(charactersIn: " .,;:\n"))
        guard !ScriptParser.content(testo).isEmpty else { return }
        var i = IdeaPiano(testo: testo.prefix(1).uppercased() + testo.dropFirst(), lungo: lungo || store.channel(id)?.contentMix == .long, stato: .approvata)
        i.tua = true; i.indicazioni = ind.vuote ? nil : ind
        store.modificaPiano(id) { Piano.salva(&$0, ($0.piano ?? []) + [i]) }
        nuova = ""
        esito = (ind.nonCapite.map { "Non ho capito \($0.joined(separator: ", ")): il resto e' nel piano. " } ?? "Aggiunto. ") + "Parte col prossimo giro, o con \"Fai il prossimo adesso\"."
    }
    private func cerca() {
        cerco = true
        Task { let t = await store.proponi(id); cerco = false; esito = (store.channel(id).map(Piano.proposte) ?? []).isEmpty ? t : "Ecco le idee, con il perche'." }
    }
    private func sposta(_ a: [IdeaPiano], _ da: IndexSet, _ a2: Int) {
        guard let k = da.first else { return }
        let altra = a2 < a.count ? a[a2].id : nil
        if a2 >= a.count {
            // in fondo: davanti a niente, dopo l'ultima
            store.modificaPiano(id) { c in var p = c.piano ?? []; guard let i = p.firstIndex(where: { $0.id == a[k].id }) else { return }; var x = p.remove(at: i); x.quando = nil; p.append(x); Piano.salva(&c, p) }
        } else { store.modificaPiano(id) { Piano.prima(&$0, a[k].id, di: altra) } }
    }
}

private struct IdeaFoglio: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let canale: UUID
    let idea: IdeaPiano
    let quando: Date?
    @State private var testo = ""
    @State private var fissa = false
    @State private var giorno = Date()
    @State private var lungo = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Argomento") { TextField("Argomento", text: $testo, axis: .vertical); Toggle("Video lungo", isOn: $lungo) }
                Section {
                    Toggle("Giorno e ora scelti da me", isOn: $fissa)
                    if fissa { DatePicker("Esce", selection: $giorno, in: Date()...) }
                } footer: { Text(fissa ? "" : "Altrimenti il primo orario buono libero.") }
                if let r = idea.indicazioni, !r.vuote { Section("Richieste") { Text(r.aParole).font(.callout) } }
                Section {
                    Button("Salva e approva") { salva(.approvata) }.disabled(ScriptParser.content(testo).isEmpty)
                    Button("Scarta", role: .destructive) { salva(.scartata) }
                }
            }
            .navigationTitle("Idea").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Chiudi") { chiudi() } }
        }
        .onAppear { testo = idea.testo; fissa = idea.quando != nil; giorno = quando ?? Date().addingTimeInterval(86400); lungo = idea.lungo }
    }
    private func salva(_ s: StatoIdea) {
        store.modificaPiano(canale) { c in
            Piano.cambia(&c, idea.id) { i in
                if i.testo != testo { i.testo = testo; i.perche = nil; i.tua = true; i.video = nil }
                i.lungo = lungo; i.quando = fissa ? giorno : nil; i.stato = s; i.nota = nil
            }
        }
        if s == .approvata { _ = store.avviaApprovate(canale, [idea.id]) }
        chiudi()
    }
}
