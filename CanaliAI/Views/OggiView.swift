import SwiftUI
import UIKit

/// "Oggi": cosa sta facendo, cosa aspetta la tua risposta, cosa esce e quando. Tutti i canali insieme.
struct OggiView: View {
    @EnvironmentObject var store: AppStore
    @State private var aspetta: [AppStore.VoceOggi] = []
    @State private var uscite: [AppStore.Uscita] = []

    var body: some View {
        List {
            Section("Sta facendo") {
                if !store.libero {
                    HStack { ProgressView(); Text(store.busy ?? "Autopilota in corso") }
                    if store.autopilotRunning { Button("Ferma", role: .destructive) { store.stopAutopilot() } }
                } else { Text(store.autopilotRiposa ? "Niente: il prossimo giro dell'autopilota parte da solo." : "Niente, è libera.").foregroundStyle(.secondary) }
            }
            InsiemeRiquadro()
            Section(aspetta.isEmpty ? "Aspetta te" : "Aspetta te (\(aspetta.count))") {
                if aspetta.isEmpty { Text("Niente da decidere.").foregroundStyle(.secondary) }
                ForEach(aspetta) { VoceOggiRow(v: $0) }
            }
            Section {
                if uscite.isEmpty { Text("Nessuna uscita nei prossimi 7 giorni.").foregroundStyle(.secondary) }
                ForEach(uscite) { u in
                    HStack(alignment: .top) {
                        Image(systemName: u.certa ? "checkmark.circle.fill" : "clock").foregroundStyle(u.certa ? Color.green : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(u.titolo).lineLimit(2)
                            Text("\(ChannelFolder.dateFormat.string(from: u.quando)) · \(u.canale) · \(u.certa ? "programmato" : "previsto")").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text("Esce") } footer: { Text("Programmato = è già su YouTube con l'orario. Previsto = idea approvata, il video è ancora da fare.") }
            if !store.channels.isEmpty {
                Section("I tuoi canali") { ForEach(store.channels) { c in DisclosureGroup(c.title) { GestioneRighe(id: c.id) } } }
            }
            Section { Text(Quota.spiega).font(.caption).foregroundStyle(.secondary) } header: { Text("Quota di YouTube") }
        }
        .navigationTitle("Oggi")
        .modifier(QuandoCambia { store.allineaPiani(); aspetta = store.aspettaTe(); uscite = store.uscite() })
    }
}

/// Rifa' i conti solo quando cambia qualcosa di utile, non a ogni passo della barra del rendering.
private struct QuandoCambia: ViewModifier {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var g = Gestione.shared
    let fai: () -> Void
    init(_ f: @escaping () -> Void) { fai = f }
    func body(content: Content) -> some View {
        content.onAppear { fai() }.onChange(of: store.busy) { fai() }.onChange(of: g.modifiche.count) { fai() }.onChange(of: g.daPubblicare == nil) { fai() }
            .onChange(of: store.channels.map(\.decide)) { fai() }
    }
}

private struct VoceOggiRow: View {
    @EnvironmentObject var store: AppStore
    let v: AppStore.VoceOggi
    @State private var scelta: UUID?
    @State private var modifica: ModificaPubblica?

    var body: some View {
        Group {
            switch v.cosa {
            case .proposte(let c), .ferma(let c): NavigationLink { PianoView(id: c) } label: { testo("lightbulb") }
            case .scelta(let c): Button { scelta = c } label: { testo("person.2") }
            case .video(let p): Button { Gestione.shared.daPubblicare = .init(id: p) } label: { testo("play.rectangle") }
            case .riprova(let p): Button { riprova(p) } label: { testo("arrow.clockwise.icloud") }
            case .rifai(let p): Button { let t = store.rifaiVideo(p); scrivi(t, p) } label: { testo("arrow.counterclockwise") }
            case .modifica(let m): Button { modifica = Gestione.shared.modifiche.first { $0.id == m } } label: { testo("pencil.line") }
            }
        }
        .foregroundStyle(.primary)
        .sheet(item: Binding(get: { scelta.map { Gestione.DaVedere(id: $0) } }, set: { scelta = $0?.id })) { ChiDecideFoglio(id: $0.id) }
        .sheet(item: $modifica) { ModificaFoglio(m: $0) }
    }
    private func riprova(_ id: UUID) {
        guard let p = store.projects.first(where: { $0.id == id }) else { return }
        let ok = store.daRiprovare(p)
        if let q = store.quotaBlockedUntil, q > Date() {
            store.errorMessage = "La quota di YouTube di oggi è finita: " + (ok ? "lo carico appena si azzera, con l'app aperta." : "si azzera alle \(AppStore.hourFormatter.string(from: q)), riprova dopo."); return
        }
        // senza un tuo ok gia' dato si passa da `carica`, che richiede a Regia: qui non si approva niente
        Task {
            if ok { let t = await store.pubblicaApprovato(id); scrivi(t, id) }
            else { await ContestoChat.$conversazione.withValue(p.channelId) { await ChatStore.shared.carica(p, store: store) } }
        }
    }
    private func scrivi(_ t: String, _ p: UUID) { ContestoChat.nelCanale(store.projects.first { $0.id == p }?.channelId ?? Conversazione.generale) { ChatStore.shared.post(t, projectId: p) } }
    private func testo(_ icona: String) -> some View {
        Label { VStack(alignment: .leading, spacing: 2) { Text(v.titolo).lineLimit(2); Text(v.dice).font(.caption).foregroundStyle(.secondary).lineLimit(2) } } icon: { Image(systemName: icona) }
    }
}

/// La riga in cima a Canali.
struct OggiSection: View {
    @EnvironmentObject var store: AppStore
    @State private var n = 0
    @State private var prossima: AppStore.Uscita?
    var body: some View {
        Section {
            NavigationLink { OggiView() } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Oggi").font(.headline)
                        Text(n == 0 ? "Niente aspetta te" : n == 1 ? "1 cosa aspetta te" : "\(n) cose aspettano te").font(.caption).foregroundStyle(n == 0 ? Color.secondary : Color.orange)
                        if let prossima { Text("Prossimo: \(ChannelFolder.dateFormat.string(from: prossima.quando)) · \(prossima.titolo)").font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                } icon: { Image(systemName: "sun.max") }
            }
            .modifier(QuandoCambia { n = store.aspettaTe().count; prossima = store.uscite().first })
        }
    }
}

// MARK: - Chi decide

struct ChiDecideRows: View {
    @EnvironmentObject var store: AppStore
    let id: UUID
    @State private var conferma = false
    var body: some View {
        ForEach(ChiDecide.allCases) { d in
            Button {
                if d == .lui { conferma = true } else { store.scegliChiDecide(id, d) }
            } label: {
                HStack(alignment: .top) {
                    Image(systemName: store.channel(id)?.decide == d ? "largecircle.fill.circle" : "circle").foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 2) { Text(d.label); Text(d.spiega).font(.caption).foregroundStyle(.secondary) }
                }
            }
            .foregroundStyle(.primary)
            .confirmationDialog("Fa tutto lui?", isPresented: Binding(get: { conferma && d == .lui }, set: { conferma = $0 }), titleVisibility: .visible) {
            Button("Sì, pubblica anche senza chiedermi") { store.scegliChiDecide(id, .lui) }
            Button("Annulla", role: .cancel) {}
        } message: { Text(ChiDecide.lui.spiega) }
        }
    }
}
private struct ChiDecideFoglio: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let id: UUID
    var body: some View {
        NavigationStack {
            Form {
                Section { ChiDecideRows(id: id) } header: { Text(store.channel(id)?.title ?? "") } footer: { Text("Si cambia quando vuoi dalle impostazioni del canale, o in chat: \"decido io\", \"decidiamo insieme\", \"fai tutto tu\".") }
            }
            .navigationTitle("Chi decide i video?")
            .toolbar { Button("Fatto") { chiudi() } }
        }
    }
}
/// Una volta sola, per i canali che c'erano gia': finche' non scegli resta tutto come prima.
private struct PrimaScelta: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    var body: some View {
        NavigationStack {
            Form {
                Section { Text("Novità: per ogni canale scegli chi decide i video. Se non scegli, resta tutto come prima.") }
                ForEach(store.channels) { c in Section(c.title) { ChiDecideRows(id: c.id) } }
            }
            .navigationTitle("Chi decide?")
            .toolbar { Button("Fatto") { chiudi() } }
        }
    }
}

// MARK: - Fogli sopra a tutta l'app

struct GestioneFogli: ViewModifier {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var g = Gestione.shared
    @AppStorage("chiDecideChiesto") private var chiesto = false
    @State private var scelta = false
    @Environment(\.scenePhase) private var fase
    func body(content: Content) -> some View {
        content
            .onAppear {
                store.allineaPiani(avvio: true)
                if !chiesto { chiesto = true; scelta = store.channels.contains { $0.decide == nil } }
            }
            .onChange(of: store.busy) { if store.busy == nil { store.allineaPiani() } }
            .onChange(of: fase, initial: true) { if fase == .active { Task { await store.riprovaApprovati() } } }      // approvati e non ancora caricati
            .sheet(isPresented: $scelta) { PrimaScelta() }
            .background(Color.clear.sheet(item: $g.daPubblicare) { AnteprimaPubblica(id: $0.id) })
    }
}

/// Titolo, copertina e testo come li vedra' il pubblico: si cambiano qui, poi si pubblica o no.
struct AnteprimaPubblica: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let id: UUID
    @State private var p: VideoProject?
    @State private var tag = ""
    @State private var titoli: [String] = []
    @State private var cerco = false
    @State private var esito: String?

    var body: some View {
        NavigationStack {
            Form {
                if let v = p {
                    Section("Copertina") {
                        if let f = v.thumbnailFile, let i = UIImage(contentsOfFile: store.videosDir.appendingPathComponent(f).path) {
                            Image(uiImage: i).resizable().scaledToFit().frame(maxHeight: 260).clipShape(RoundedRectangle(cornerRadius: 10)).frame(maxWidth: .infinity)
                        } else { Text("Nessuna copertina: YouTube ne prenderà una dal video.").foregroundStyle(.secondary) }
                    }
                    Section {
                        TextField("Titolo", text: campo(\.youtubeTitle), axis: .vertical)
                        Text("\(v.youtubeTitle.utf16.count) su 100").font(.caption).foregroundStyle(v.youtubeTitle.utf16.count > 100 ? Color.red : Color.secondary)
                        ForEach(titoli, id: \.self) { t in Button(t) { p?.youtubeTitle = t } }
                        Button(cerco ? "Cerco…" : "Altri titoli") { cerco = true; Task { titoli = await store.altriTitoli(v); cerco = false; if titoli.isEmpty { esito = "Non ho trovato titoli migliori di questo." } } }.disabled(cerco || !store.libero)
                    } header: { Text("Titolo") }
                    Section("Descrizione") { TextField("Descrizione", text: campo(\.description), axis: .vertical).lineLimit(4...14) }
                    Section("Tag (con le virgole)") { TextField("Tag", text: $tag, axis: .vertical) }
                    let altri = store.altriTesti(v)
                    if !altri.isEmpty { Section("Nelle altre lingue") { ForEach(altri, id: \.self) { Text($0).font(.callout) } } }
                    let guai = problemi(v)
                    if !guai.isEmpty { Section("Da guardare") { ForEach(guai, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.callout) } } }
                    Section {
                        Button { Task { await pubblica() } } label: { Label(tasto(v), systemImage: "checkmark.circle.fill") }
                            .disabled(esito == Self.carico)
                        Button("Non ancora", role: .cancel) { salva(); chiudi() }
                    } footer: { Text(esito ?? "Vale per questa versione: se cambi titolo, testo o copertina te lo richiedo.") }
                } else { Text("Video non trovato.") }
            }
            .navigationTitle("Prima di pubblicare").navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { p = store.projects.first { $0.id == id }; tag = p?.tags.joined(separator: ", ") ?? "" }
    }
    private static let carico = "Carico…"
    private func campo(_ k: WritableKeyPath<VideoProject, String>) -> Binding<String> { Binding(get: { p?[keyPath: k] ?? "" }, set: { p?[keyPath: k] = $0 }) }
    private func tasto(_ v: VideoProject) -> String {
        if let q = v.publishAt, q > Date() { return "Approva: esce \(ChannelFolder.dateFormat.string(from: q))" }
        return "Approva e carica (\(store.channel(v.channelId)?.privacy.label ?? ""))"
    }
    private var tagVeri: [String] { tag.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    private func problemi(_ v: VideoProject) -> [String] {
        TestiYouTube.problemi(titolo: v.youtubeTitle, descrizione: v.description, tag: tagVeri, copione: ([v.topic] + v.shots.map(\.narration)).joined(separator: " "))
            + store.dubbi(v).map { $0.prefix(1).uppercased() + $0.dropFirst() }
    }
    /// Solo i tre testi: il resto del video puo' essere cambiato nel frattempo.
    private func salva() {
        guard let v = p, var ora = store.projects.first(where: { $0.id == id }) else { return }
        ora.youtubeTitle = v.youtubeTitle; ora.description = v.description; ora.tags = tagVeri
        store.update(ora)
    }
    private func pubblica() async {
        salva()
        esito = Self.carico
        esito = await store.pubblicaApprovato(id)
        if store.projects.first(where: { $0.id == id })?.status == .uploaded { ContestoChat.nelCanale(p?.channelId ?? Conversazione.generale) { ChatStore.shared.post(esito ?? "", projectId: id) }; chiudi() }
    }
}

/// Prima e dopo di una modifica pubblica, e i due tasti.
struct ModificaFoglio: View {
    @Environment(\.dismiss) private var chiudi
    let m: ModificaPubblica
    var body: some View {
        NavigationStack { Form { ModificaRows(m: m, fatto: { chiudi() }) }.navigationTitle("Prima e dopo").navigationBarTitleDisplayMode(.inline) }
    }
}
struct ModificaRows: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var g = Gestione.shared
    let m: ModificaPubblica
    var fatto: () -> Void = {}
    @State private var esito: String?
    var body: some View {
        Section {
            if case .copertina(let f) = m.cosa, let i = UIImage(contentsOfFile: store.docs.appendingPathComponent(f).path) { Image(uiImage: i).resizable().scaledToFit() }
            ForEach(m.righe, id: \.self) { r in
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.nome).font(.caption.bold()).foregroundStyle(.secondary)
                    if !r.prima.isEmpty { Text("Prima: \(r.prima)").font(.callout).foregroundStyle(.secondary) }
                    Text(r.prima.isEmpty ? r.dopo : "Dopo: \(r.dopo)").font(.callout)
                }
            }
            Button { Task { let e = await store.applica(m); esito = e; if !g.modifiche.contains(where: { $0.id == m.id }) { ContestoChat.nelCanale(m.canale) { ChatStore.shared.post(e) }; fatto() } } } label: {
                Label(g.lavoro == m.titolo ? "Un attimo…" : "Conferma", systemImage: "checkmark.circle.fill")
            }.disabled(g.lavoro != nil)
            Button("Lascia perdere", role: .destructive) { g.togli(m.id); fatto() }
        } header: { Text(m.titolo) } footer: { Text(esito ?? "Si vede in pubblico solo dopo la conferma. Costa \(m.costo) punti dei \(Quota.massimo) al giorno che YouTube concede.") }
    }
}
