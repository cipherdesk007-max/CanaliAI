import SwiftUI

extension AppStore {
    /// Accesso Google con in piu' il permesso di leggere le statistiche (YouTube Analytics). Deve essere lo stesso canale.
    func collegaOre(_ c: Channel) async -> String? {
        do {
            let t = try await GoogleAuth.shared.signIn(inPiu: [PartnerDati.permesso] + GoogleAuth.facoltativi([c]))
            let info = try await YouTubeAPI.myChannel(token: t.accessToken)
            guard info.id == c.youtubeChannelId else { return "Hai scelto un altro canale (\(info.title)): riprova e scegli \(c.title)." }
            guard t.conOre else { return "Google non ha dato il permesso delle statistiche: riprova e lascia la spunta su \"YouTube Analytics\"." }
            return Keychain.save(t, for: c.id) ? nil : "Non riesco a salvare l'accesso sul telefono."
        } catch { return error.localizedDescription }
    }
}

/// La pagina "Monetizza" di un canale: a che punto e', cosa manca, cosa sistemare. Nessuna promessa: decide YouTube.
struct MonetizzaView: View {
    @EnvironmentObject var store: AppStore
    let channelId: UUID
    @State private var dati: Partner.Dati?
    @State private var problema: String?
    @State private var leggo = false
    @State private var simili: [Originalita.Simile] = []
    @State private var controllati = 0
    @State private var confronto = true
    @State private var pagina: BrowserLink?
    private var chiave: String { "monetizza-\(channelId.uuidString)" }

    var body: some View {
        List {
            if let c = store.channel(channelId) {
                if !c.isConnected {
                    Section { Text("Collega il canale a YouTube per vedere a che punto sei. Le regole qui sotto valgono lo stesso.") }
                }
                ForEach(Partner.livelli(dati ?? Partner.Dati()), id: \.nome) { livello($0) }
                Section { stato(c) } footer: {
                    Text("Google arrotonda gli iscritti sopra i 1.000. Ore e visualizzazioni sono una stima: contano solo i video pubblici e il numero che vale è in YouTube Studio, alla voce Guadagna.")
                }
                Section {
                    if confronto { HStack { ProgressView(); Text("Confronto i video…") } }
                    else if controllati == 0 { Text("Ancora nessun video caricato da controllare.").foregroundStyle(.secondary) }
                    else if simili.isEmpty { Label("Ultimi \(controllati) video: diversi tra loro", systemImage: "checkmark.seal").foregroundStyle(.green) }
                    ForEach(simili) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(s.video.youtubeTitle, systemImage: s.giudizio.daSolo ? "exclamationmark.triangle" : "hand.raised.fill").foregroundStyle(s.giudizio.daSolo ? Color.yellow : Color.orange)
                            Text(s.giudizio.testo).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Originalità") } footer: {
                    Text("Titolo, copione, descrizione, aspetto e ritmo a confronto con gli altri video del canale fatti con l'app. Se un video è troppo simile, l'autopilota non lo carica. Le soglie sono nostre: YouTube non le pubblica.")
                }
                Section("Cosa fare adesso") {
                    ForEach(Partner.consigli(dati, canale: c, miei: store.projects.filter { $0.channelId == channelId }, simili: simili.count), id: \.self) { Text($0).font(.callout) }
                }
                Section {
                    link("Regole del Programma partner", Partner.regole)
                    link("Cosa cambia dal 1 febbraio 2027", Partner.cambiamenti)
                    link("Contenuti non autentici e contenuti di altri", Partner.autentici)
                    link("Etichetta dei contenuti fatti con l'AI", Partner.sintetici)
                } header: { Text("Regole ufficiali") } footer: {
                    Text("\(Partner.avvisoCambio()) Usare l'AI non è vietato e l'etichetta, che l'app mette sempre, da sola non toglie i guadagni. Soglie lette il \(Partner.lette): controlla sempre la pagina ufficiale. Superarle permette di fare domanda, poi decide YouTube. L'app non aiuta a gonfiare visualizzazioni o iscritti: fa chiudere il canale.")
                }
            }
        }
        .navigationTitle("Monetizza")
        .refreshable { await aggiorna() }
        .task {
            dati = UserDefaults.standard.data(forKey: chiave).flatMap { try? JSONDecoder().decode(Partner.Dati.self, from: $0) }
            // con tanti video lunghi il confronto dura anche secondi: mai sul filo che disegna lo schermo
            let id = channelId, tutti = store.projects
            let conto = Task.detached(priority: .userInitiated) { Originalita.canale(id, tutti: tutti) }
            let r = await conto.value
            guard !Task.isCancelled else { return }
            simili = r.simili; controllati = r.controllati; confronto = false
            if dati.map({ Date().timeIntervalSince($0.quando) > 3_600 }) ?? true { await aggiorna() }
        }
        .sheet(item: $pagina) { WebBrowser(url: $0.url).ignoresSafeArea() }
    }

    private func livello(_ l: Partner.Livello) -> some View {
        Section {
            riga(l.iscritti)
            if let r = l.recenti { riga(r) }
            riga(l.ore)
            Text("oppure").font(.caption).foregroundStyle(.secondary)
            riga(l.short)
            switch l.esito {
            case .raggiunto: Label("Soglie raggiunte: puoi fare domanda in YouTube Studio", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .manca: Text("Mancano: " + l.mancano.joined(separator: "; ") + ".").font(.callout)
            case .nonSo: Text("Da sapere: " + l.mancano.joined(separator: "; ") + ".").font(.callout).foregroundStyle(.secondary)
            }
        } header: { Text(l.nome) } footer: { Text(l.cosa) }
    }

    private func riga(_ v: Partner.Voce) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(v.nome, value: v.testo).font(.callout)
            ProgressView(value: v.frazione).tint(v.fatto ? Color.green : Color.accentColor)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func stato(_ c: Channel) -> some View {
        if let d = dati {
            LabeledContent("Video", value: d.video.map(Partner.cifre) ?? "?")
            LabeledContent("Visualizzazioni in tutto", value: d.viste.map(Partner.cifre) ?? "?")
            LabeledContent("Letto", value: d.quando.formatted(date: .abbreviated, time: .shortened))
        }
        if leggo { HStack { ProgressView(); Text("Leggo da YouTube…") } }
        if let t = problema ?? dati?.perche { Text(t).font(.callout).foregroundStyle(.orange) }
        if c.isConnected {
            if Keychain.load(channelId)?.conOre != true {
                Button { Task { problema = await store.collegaOre(c); if problema == nil { await aggiorna() } } } label: { Label("Leggi anche le ore (nuovo accesso Google)", systemImage: "clock.badge.questionmark") }
            }
            if dati?.perche == PartnerDati.Problema.spenta.errorDescription { link("Accendi YouTube Analytics API", Partner.attivaAnalytics) }
            link("Conto ufficiale: YouTube Studio > Guadagna", Partner.guadagna(c.youtubeChannelId))
        }
    }

    private func link(_ t: String, _ u: URL) -> some View { Button { pagina = BrowserLink(url: u) } label: { Label(t, systemImage: "safari") } }

    private func aggiorna() async {
        guard !leggo, let c = store.channel(channelId), c.isConnected else { return }
        leggo = true
        problema = nil
        defer { leggo = false }
        do {
            let token = try await GoogleAuth.shared.accessToken(for: c)
            let d = try await PartnerDati.scarica(token: token, conOre: Keychain.load(channelId)?.conOre == true)
            dati = d
            UserDefaults.standard.set(try? JSONEncoder().encode(d), forKey: chiave)
        } catch { problema = error.localizedDescription }
    }
}

/// Nell'editor, vicino a "Carica": dice se il video somiglia troppo agli altri. Chi decide sei tu.
struct OriginalitaRow: View {
    let project: VideoProject
    let store: AppStore
    @State private var giudizio: Originalita.Giudizio?
    var body: some View {
        // la riga si vede sempre: se sparisse, il conto non ripartirebbe quando il testo cambia
        riga.font(.footnote).task(id: Originalita.Chiave(project, tutti: store.projects)) {
            if giudizio != nil { try? await Task.sleep(nanoseconds: 500_000_000) }   // mentre scrivi non si conta a ogni lettera
            guard !Task.isCancelled else { return }
            let p = project, tutti = store.projects, scelti = store.channel(project.channelId)?.videosPerDay ?? 1
            let conto = Task.detached(priority: .utility) { Originalita.valuta(p, tutti: tutti, scelti: scelti) }
            let g = await conto.value
            if !Task.isCancelled { giudizio = g }
        }
    }
    @ViewBuilder private var riga: some View {
        if let g = giudizio, g.livello > .bene {
            Label(g.testo + (g.daSolo ? "" : " L'autopilota non lo carica da solo."), systemImage: "square.on.square").foregroundStyle(.orange)
        } else {
            Label(giudizio == nil ? "Confronto con gli altri video…" : "Diverso dagli altri video del canale", systemImage: "checkmark.seal").foregroundStyle(.secondary)
        }
    }
}
