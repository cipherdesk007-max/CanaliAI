import SwiftUI

/// Le righe da mettere nelle impostazioni del canale.
struct GestioneSection: View {
    @EnvironmentObject var store: AppStore
    let id: UUID
    var body: some View {
        Section("Chi decide i video") { ChiDecideRows(id: id) }
        Section("Gestione") { GestioneRighe(id: id) }
    }
}

/// Le pagine di un canale, una voce per cosa: le stesse nelle impostazioni del canale e in Oggi.
struct GestioneRighe: View {
    @EnvironmentObject var store: AppStore
    let id: UUID
    var body: some View {
        let c = store.channel(id)
        NavigationLink { PianoView(id: id) } label: { riga("Piano", "calendar", (c?.piano ?? []).filter(Piano.viva).count) }
        NavigationLink { RegoleView(canale: id) } label: { Label("Regole", systemImage: "list.bullet.rectangle") }
        NavigationLink { ProfiloView(id: id) } label: { Label("Profilo YouTube: cosa manca", systemImage: "checklist") }
        NavigationLink { CommentiView(id: id) } label: { Label("Commenti", systemImage: "text.bubble") }
        NavigationLink { MonetizzaView(channelId: id) } label: { Label("Monetizza: a che punto sei", systemImage: "eurosign.circle") }
        NavigationLink { Form { LingueSection(channelId: id) }.navigationTitle("Lingue").navigationBarTitleDisplayMode(.inline) } label: { riga("Lingue", "globe", c?.lingueExtra?.count ?? 0) }
        NavigationLink { MemoriaCanaleView(channelId: id) } label: { riga("Memoria: cosa ha imparato", "book.closed", c?.lessons.count ?? 0) }
    }
    private func riga(_ nome: String, _ icona: String, _ n: Int) -> some View {
        LabeledContent { if n > 0 { Text("\(n)") } } label: { Label(nome, systemImage: icona) }
    }
}

/// Controllo del profilo e modifiche pronte da confermare.
struct ProfiloView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var g = Gestione.shared
    let id: UUID
    @State private var lavoro = false
    @State private var esito: String?
    @State private var browser: BrowserLink?
    @State private var video: DatiCanale.Video?

    var body: some View {
        let c = store.channel(id) ?? Channel(title: ""), d = g.profili[id]
        List {
            if !c.isConnected { Text("Collega prima il canale a YouTube.").foregroundStyle(.secondary) }
            if let d {
                let voci = Profilo.controlla(d, copioni: store.copioni(id))
                Section {
                    ForEach(voci) { v in
                        HStack(alignment: .top) {
                            Image(systemName: v.ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(v.ok ? Color.green : Color.orange)
                            VStack(alignment: .leading, spacing: 2) { Text(v.nome); Text(v.dice).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    if voci.contains(where: { !$0.ok }) {
                        Button { fai { let t = await store.preparaRimedi(id, voci); esito = t.isEmpty ? nil : t } } label: { Label(lavoro ? "Preparo…" : "Prepara le correzioni", systemImage: "wand.and.stars") }.disabled(lavoro || !store.libero)
                    }
                } header: { Text("Controllo") } footer: { Text(esito ?? "Prepara soltanto: niente cambia su YouTube finche' non confermi. Letto \(ChannelFolder.dateFormat.string(from: d.letto)).") }
            }
            ForEach(g.modifiche.filter { $0.canale == id && !$0.risposta }) { ModificaRows(m: $0) }
            if let d, !d.video.isEmpty {
                Section("Video pubblicati") {
                    ForEach(d.video.prefix(20)) { v in Button { video = v } label: { VStack(alignment: .leading) { Text(v.titolo).lineLimit(2); Text(v.visibilita == "public" ? "pubblico" : v.visibilita == "private" ? "privato" : "non in elenco").font(.caption).foregroundStyle(.secondary) } }.foregroundStyle(.primary) }
                }
            }
            Section {
                Button { browser = BrowserLink(url: Self.personalizza(c)) } label: { Label("Foto profilo e nome in YouTube Studio", systemImage: "person.crop.circle") }
            } footer: { Text("L'API di YouTube non permette di cambiare foto e nome: si apre la pagina e lo fai tu.") }
        }
        .navigationTitle("Profilo YouTube").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button { leggi(true) } label: { Image(systemName: "arrow.clockwise") }.disabled(lavoro || !c.isConnected) }
        .overlay { if lavoro && d == nil { ProgressView() } }
        .onAppear { if c.isConnected { leggi(false) } }
        .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
        .sheet(item: $video) { VideoFoglio(canale: id, video: $0) }
    }
    static func personalizza(_ c: Channel) -> URL { c.youtubeChannelId.isEmpty ? YouTubeLinks.studio("") : YouTubeLinks.studio(c.youtubeChannelId).appendingPathComponent("editing") }
    private func leggi(_ forza: Bool) { fai { do { _ = try await store.leggiProfilo(id, forza: forza) } catch { esito = error.localizedDescription; store.errorMessage = error.localizedDescription } } }
    private func fai(_ f: @escaping () async -> Void) { guard !lavoro else { return }; lavoro = true; Task { await f(); lavoro = false } }
}
extension ModificaPubblica { var risposta: Bool { if case .risposta = cosa { true } else { false } } }

/// Cambia titolo, descrizione e tag di un video gia' online: prima prepara, poi si conferma con prima e dopo.
private struct VideoFoglio: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let canale: UUID
    let video: DatiCanale.Video
    @State private var titolo = ""
    @State private var testo = ""
    @State private var tag = ""
    @State private var pronta: ModificaPubblica?
    var body: some View {
        NavigationStack {
            Form {
                if let pronta { ModificaRows(m: pronta, fatto: { chiudi() }) } else {
                    let n = nuovi, guai = TestiYouTube.problemi(titolo: n.titolo, descrizione: n.descrizione, tag: n.tag, copione: store.copioni(canale)[video.id])
                    Section("Titolo") { TextField("Titolo", text: $titolo, axis: .vertical) }
                    Section("Descrizione") { TextField("Descrizione", text: $testo, axis: .vertical).lineLimit(4...16) }
                    Section("Tag (con le virgole)") { TextField("Tag", text: $tag, axis: .vertical) }
                    if !guai.isEmpty { Section("Da guardare") { ForEach(guai, id: \.self) { Text($0).font(.callout) } } }
                    if let c = store.channel(canale), let t = store.testiMigliori(video, c) { Button("Usa i testi sistemati dall'app") { riempi(t) } }
                    Button("Fammi vedere prima e dopo") {
                        guard let c = store.channel(canale), let m = store.preparaVideo(c, video, nuovi) else { return }
                        Gestione.shared.metti(m); pronta = m
                    }.disabled(nuovi == video.testi)
                }
            }
            .navigationTitle("Testi del video").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Chiudi") { chiudi() } }
        }
        .onAppear { riempi(video.testi) }
    }
    private var nuovi: TestiVideo { TestiVideo(titolo: titolo, descrizione: testo, tag: tag.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }) }
    private func riempi(_ t: TestiVideo) { titolo = t.titolo; testo = t.descrizione; tag = t.tag.joined(separator: ", ") }
}

/// Commenti: riassunto contato dall'app, bozze scritte dal modello, risposte mandate una per una solo da te.
struct CommentiView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var g = Gestione.shared
    let id: UUID
    @State private var lavoro = false
    @State private var esito: String?
    @State private var scrivo: String?
    @State private var browser: BrowserLink?
    @State private var tipo: Commenti.Tipo?

    var body: some View {
        let c = store.channel(id) ?? Channel(title: ""), tutti = g.commenti[id] ?? []
        List {
            if !GoogleAuth.puoCommenti(c) {
                Section {
                    Button("Dai il permesso per i commenti") { fai { esito = await store.daiPermessoCommenti(id); if esito == nil { esito = await store.leggiCommenti(id) } } }.disabled(lavoro || !c.isConnected)
                    Button("Apri i commenti in YouTube Studio") { browser = BrowserLink(url: c.youtubeChannelId.isEmpty ? YouTubeLinks.studio("") : YouTubeLinks.studio(c.youtubeChannelId).appendingPathComponent("comments")) }
                } footer: { Text("Google chiede un permesso a parte per i commenti (la sua pagina lo descrive come \"gestire\" il canale). Lo uso solo per leggerli e mandare le risposte che approvi.") }
            } else {
                Section {
                    Text(tutti.isEmpty ? "Tocca Leggi per vedere gli ultimi 50." : Commenti.riassunto(tutti)).font(.callout)
                    Button(lavoro ? "Leggo…" : "Leggi i commenti") { fai { esito = await store.leggiCommenti(id) } }.disabled(lavoro)
                    if !tutti.isEmpty { Picker("Mostra", selection: $tipo) { Text("Tutti").tag(Commenti.Tipo?.none); ForEach(Commenti.Tipo.allCases, id: \.self) { Text($0.label).tag(Commenti.Tipo?.some($0)) } } }
                }
            }
            if let esito { Text(esito).font(.callout).foregroundStyle(.orange) }
            ForEach(tutti.filter { tipo == nil || Commenti.tipo($0.testo) == tipo }) { riga($0, c) }
        }
        .navigationTitle("Commenti").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
    }

    @ViewBuilder private func riga(_ k: Commento, _ c: Channel) -> some View {
        Section {
            Text(verbatim: k.testo).font(.callout)
            if k.risposto { Label("Hai risposto", systemImage: "checkmark").font(.caption).foregroundStyle(.secondary) }
            else if k.puoRispondere {
                if g.bozze[k.id] != nil {
                    TextField("Risposta", text: Binding(get: { g.bozze[k.id] ?? "" }, set: { g.bozze[k.id] = $0 }), axis: .vertical)
                    Button("Manda questa risposta") { manda(k, c) }.disabled(g.lavoro != nil || (g.bozze[k.id] ?? "").isEmpty)
                    Button("Butta la bozza", role: .destructive) { g.bozze[k.id] = nil }
                } else {
                    Button(scrivo == k.id ? "Scrivo…" : "Prepara una bozza") {
                        scrivo = k.id
                        Task { let b = await store.bozza(k, canale: c); g.bozze[k.id] = b ?? ""; if b == nil { esito = "Non ho una bozza abbastanza buona: scrivila tu." }; scrivo = nil }
                    }.disabled(scrivo != nil || !store.libero)
                }
                if let a = Commenti.argomento(k.testo) {
                    Button("Metti nel piano: \(a)") { store.modificaPiano(id) { x in
                        guard !(x.piano ?? []).contains(where: { ScriptParser.similar($0.testo, a) }) else { return }
                        Piano.salva(&x, (x.piano ?? []) + [IdeaPiano(testo: a, perche: Piano.motivi(a, lungo: false, canale: x, miei: [], tendenze: [], richieste: Commenti.quanti(a, g.commenti[id] ?? [])))]); Piano.numera(&x)
                    } }
                }
            }
        } header: { Text(verbatim: "\(k.autore) · \(Commenti.tipo(k.testo).label)") }
    }
    /// Il commento e la risposta sono qui davanti: questo tocco e' la conferma, per questa risposta soltanto.
    private func manda(_ k: Commento, _ c: Channel) {
        let t = (g.bozze[k.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let m = ModificaPubblica(canale: id, titolo: "Risposta a \(k.autore)", cosa: .risposta(commento: k.id, testo: t), righe: [.init(nome: "Risposta", prima: "", dopo: t)])
        g.metti(m)
        Task { esito = await store.applica(m); if g.modifiche.contains(where: { $0.id == m.id }) { g.togli(m.id) } }
    }
    private func fai(_ f: @escaping () async -> Void) { guard !lavoro else { return }; lavoro = true; Task { await f(); lavoro = false } }
}
