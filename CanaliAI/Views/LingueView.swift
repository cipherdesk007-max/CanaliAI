import SwiftUI

/// Impostazioni del canale: in quali altre lingue preparare titolo, descrizione, sottotitoli e audio.
/// Scrive subito nel canale salvato, senza passare dalla copia della schermata.
struct LingueSection: View {
    @EnvironmentObject var store: AppStore
    let channelId: UUID
    @State private var lavoro = false

    private var c: Channel? { store.channel(channelId) }
    private func cambia(_ f: (inout Channel) -> Void) { if var x = c { f(&x); store.update(x) } }

    var body: some View {
        if let c {
            Section {
                DisclosureGroup(scelte(c)) {
                    ForEach(Traduttore.lingue.filter { $0.id != String(c.language.prefix(2)).lowercased() }) { l in
                        Toggle(l.nome, isOn: Binding(
                            get: { c.lingueExtra?.contains(l.id) ?? false },
                            set: { si in cambia { x in x.lingueExtra = (x.lingueExtra ?? []).filter { $0 != l.id } + (si ? [l.id] : []) } }))
                    }
                }
                Toggle("Carica i sottotitoli su YouTube", isOn: Binding(
                    get: { c.sottotitoliSuYouTube ?? false },
                    set: { si in
                        if si { lavoro = true; Task { await store.accendiSottotitoli(channelId); lavoro = false } } else { cambia { $0.sottotitoliSuYouTube = false } }
                    }))
                    .disabled(lavoro)
                if c.sottotitoliSuYouTube == true, c.isConnected, !GoogleAuth.puoSottotitoli(c) {
                    Button { lavoro = true; Task { await store.accendiSottotitoli(channelId); lavoro = false } } label: {
                        Label("Manca il permesso: ricollega l'account", systemImage: "exclamationmark.triangle")
                    }.disabled(lavoro)
                }
                Toggle("Prepara anche l'audio doppiato", isOn: Binding(get: { c.audioDoppiato ?? false }, set: { si in cambia { $0.audioDoppiato = si } }))
                    .disabled(Traduttore.richieste(c).isEmpty)
            } header: { Text("Altre lingue") } footer: { Text(nota(c)) }
        }
    }

    private func scelte(_ c: Channel) -> String {
        let l = Traduttore.richieste(c)
        return l.isEmpty ? "Nessuna lingua in piu'" : l.map(\.nome).joined(separator: ", ")
    }
    private func nota(_ c: Channel) -> String {
        var s = "Traduce l'AI sul telefono e l'app controlla numeri, nomi e lingua: se qualcosa non torna, quella lingua non va online. Titolo e descrizione non chiedono altri permessi; per i sottotitoli Google chiede un permesso in piu'."
        let n = Traduttore.richieste(c).count + 1
        if c.sottotitoliSuYouTube == true { s += " Quota di YouTube: circa \(n * 400) unita' a video per \(n) sottotitoli, su 10.000 al giorno." }
        if c.audioDoppiato == true { s += " L'audio doppiato lo trovi in \(Cartella.inFile) > Canali > \(ChannelFolder.name(c)) > lingue, con le istruzioni: YouTube lo accetta solo a mano, da YouTube Studio sul computer." }
        return s
    }
}

/// Editor: come sono andate le traduzioni di questo video.
struct LingueVideoSection: View {
    @EnvironmentObject var store: AppStore
    let projectId: UUID

    var body: some View {
        if let p = store.projects.first(where: { $0.id == projectId }), let c = store.channel(p.channelId), !Traduttore.richieste(c).isEmpty, !p.shots.isEmpty {
            let buone = Set(Traduttore.buone(p, c).map(\.lingua))
            Section("Altre lingue") {
                ForEach(Traduttore.richieste(c)) { l in
                    VStack(alignment: .leading, spacing: 2) {
                        LabeledContent(l.nome, value: buone.contains(l.id) ? "pronta" : stato(p, l.id))
                        if let g = p.traduzioni?.first(where: { $0.lingua == l.id })?.problemi.first, !buone.contains(l.id) { Text(g).font(.caption).foregroundStyle(.orange) }
                    }
                }
                Button { Task { await store.rifaiTraduzioni(projectId) } } label: { Label("Traduci adesso", systemImage: "character.bubble") }
                    .disabled(store.working || buone.count == Traduttore.richieste(c).count)
                if p.youtubeVideoId != nil, !buone.isEmpty {
                    Button { store.aggiornaSuYouTube(projectId, soloCopertina: false) } label: { Label("Manda le lingue su YouTube", systemImage: "icloud.and.arrow.up") }
                        .disabled(p.daFinire != nil)
                }
            }
        }
    }
    private func stato(_ p: VideoProject, _ l: String) -> String {
        guard let t = p.traduzioni?.first(where: { $0.lingua == l }) else { return "da fare" }
        return t.problemi.isEmpty ? "testo cambiato, da rifare" : "non passa i controlli"
    }
}
