import SwiftUI

/// Editor, quando il video e' fatto: che cosa c'e' e che cosa manca per pubblicarlo, in una riga. Aperto, l'elenco e un tasto solo che completa.
/// Qui non si carica niente: quello resta a "Pubblica", con la sua conferma.
struct PubblicareSection: View {
    @EnvironmentObject var store: AppStore
    let project: VideoProject
    /// Salva quello che stai scrivendo nell'Editor, e poi lo rilegge.
    let prima: () -> Void
    let dopo: () -> Void
    @State private var righe: [ProntoPubblicare.Voce] = []
    @State private var aperto = false
    @State private var lavoro = false
    @State private var esito: String?
    @State private var suono = false

    private struct Chiave: Hashable { var video: VideoProject, canale: Channel? }

    var body: some View {
        Section {
            Button { withAnimation { aperto.toggle() } } label: {
                HStack {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Per pubblicare")
                            Text(ProntoPubblicare.riassunto(righe)).font(.caption).foregroundStyle(.secondary).lineLimit(aperto ? nil : 2)
                        }
                    } icon: { Image(systemName: ProntoPubblicare.completo(righe) ? "checkmark.circle" : "checklist") }
                    Spacer()
                    Image(systemName: aperto ? "chevron.up" : "chevron.down").font(.footnote).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(aperto ? "Aperto" : "Chiuso")
            if aperto { ForEach(righe) { riga($0) } }
            if !ProntoPubblicare.daFare(righe).isEmpty {
                Button {
                    prima(); lavoro = true
                    Task { esito = await store.completa(project.id, video: false); lavoro = false; dopo() }
                } label: { if lavoro { HStack { ProgressView(); Text("Completo quello che manca") } } else { Label("Completa quello che manca", systemImage: "wand.and.stars") } }
                .disabled(lavoro || store.working)
            }
            if let esito { Text(esito).font(.footnote).foregroundStyle(.secondary) }
            if project.format == .vertical { Button { prima(); suono = true } label: { Label("Usa un suono di YouTube", systemImage: "music.note") } }
        }
        // i controlli leggono tutto il testo: si rifanno quando cambia il video salvato, non a ogni lettera
        .task(id: Chiave(video: project, canale: store.channel(project.channelId))) { righe = store.pronto(project.id) }
        .sheet(isPresented: $suono) { SuonoYouTubeView(project: project, dopo: dopo).environmentObject(store) }
    }

    private func riga(_ v: ProntoPubblicare.Voce) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: v.stato == .pronto ? "checkmark.circle.fill" : v.stato == .manca ? "circle" : "eye.circle.fill").foregroundStyle(v.stato == .pronto ? Color.green : Color.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(v.nome).font(.footnote.bold())
                Text(v.dice).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(v.stato == .pronto ? "Pronto" : v.stato == .manca ? "Manca" : "Da guardare")
    }
}

/// Un suono della raccolta di YouTube lo puo' mettere solo la persona, nell'app di YouTube: qui si prepara tutto e si dicono i passi.
struct SuonoYouTubeView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let project: VideoProject
    let dopo: () -> Void
    @State private var soloVoce = true
    @State private var lavoro = false
    @State private var passi: [String] = []
    @State private var errore: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Che suono cercare") { Text(SuonoConsigliato.per(project, canale: store.channel(project.channelId)).testo) }
                if passi.isEmpty {
                    Section { Toggle("Solo la voce, senza la mia musica", isOn: $soloVoce) } footer: {
                        Text("Salvo il video nel rullino e copio titolo e descrizione. Poi lo pubblichi tu da YouTube: l'app non lo carica da sola una seconda volta.")
                    }
                } else {
                    Section("Adesso") { ForEach(Array(passi.enumerated()), id: \.offset) { n, t in Text("\(n + 1). \(t)") } }
                }
                if let errore { Text(errore).font(.footnote).foregroundStyle(.orange) }
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if lavoro { HStack { ProgressView(); Text("Preparo il video").font(.footnote) } }
                    else if passi.isEmpty { grande("Prepara il video") { prepara() }.disabled(store.working) }
                    else { grande("Apri YouTube") { store.apriYouTube() } }
                }
                .frame(maxWidth: .infinity).padding().background(.bar)
            }
            .interactiveDismissDisabled(lavoro)
            .navigationTitle("Suono di YouTube").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { chiudi() }.disabled(lavoro) } }
        }
    }
    private func grande(_ t: String, _ fai: @escaping () -> Void) -> some View {
        Button(action: fai) { Text(t).bold().frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large)
    }
    private func prepara() {
        lavoro = true; errore = nil
        Task {
            do { passi = try await store.preparaPerSuono(project.id, soloVoce: soloVoce); dopo() } catch { if !(error is CancellationError) { errore = error.localizedDescription } }
            lavoro = false
        }
    }
}

/// Nella pagina del canale: che cosa funziona in questi giorni nella sua nicchia. Legge solo quello che c'e' gia' sul telefono.
struct TendenzeSection: View {
    @EnvironmentObject var store: AppStore
    let channelId: UUID
    @State private var righe: [String] = []
    var body: some View {
        Section {
            DisclosureGroup("Cosa va forte adesso") {
                if righe.isEmpty { Text("Ancora niente: lo studio parte da solo quando il canale e' collegato e prepari un video.").font(.footnote).foregroundStyle(.secondary) }
                ForEach(righe, id: \.self) { Text($0).font(.footnote) }
            }
        }
        .task { righe = store.tendenzeLette(channelId)?.studio?.righe ?? [] }
    }
}
