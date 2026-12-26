import AVKit
import SwiftUI

struct SchedaAperta: Identifiable { let id: UUID }

extension Attivita {
    var icona: String {
        switch tipo {
        case .ricerca: "magnifyingglass"
        case .browser: "globe"
        case .copione: "text.quote"
        case .voce: "waveform"
        case .rendering: "cube.transparent"
        case .copertina: "photo.artframe"
        case .caricamento: "arrow.up.to.line"
        case .altro: "gearshape"
        }
    }
    var colore: Color {
        switch stato {
        case .inCorso: .accentColor
        case .fatta: .green
        case .fallita: .orange
        case .fermata: .secondary
        }
    }
    var statoInParole: String {
        switch stato {
        case .inCorso: "in corso"
        case .fatta: "fatto"
        case .fallita: "non riuscito"
        case .fermata: "fermato"
        }
    }
}

/// Un lavoro dell'AI dentro la conversazione. Si tocca per l'anteprima viva.
struct SchedaAttivita: View {
    @EnvironmentObject var store: AppStore
    let attivita: Attivita
    let tocca: () -> Void

    private var viva: Bool { attivita.stato == .inCorso }

    var body: some View {
        Button(action: tocca) {
            HStack(spacing: 12) {
                anteprima
                VStack(alignment: .leading, spacing: 4) {
                    Text(attivita.titolo).font(.footnote.bold()).lineLimit(2).multilineTextAlignment(.leading)
                    if let p = attivita.passi.last { Text(p.testo).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading) }
                    if let v = attivita.visti, !v.isEmpty { StrisciaVisti(visti: v) }
                    if viva, attivita.tipo == .rendering, store.progress > 0 { ProgressView(value: min(1, store.progress)) }
                }
                Spacer(minLength: 0)
                if viva { ProgressView().controlSize(.small) }
                else { Image(systemName: attivita.stato == .fatta ? "checkmark.circle.fill" : (attivita.stato == .fermata ? "stop.circle" : "exclamationmark.triangle.fill")).foregroundStyle(attivita.colore) }
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(viva ? Color.accentColor.opacity(0.5) : Color.clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(attivita.titolo), \(attivita.statoInParole)")
    }

    @ViewBuilder private var anteprima: some View {
        if viva, attivita.tipo == .rendering, let img = store.previewFrame {
            Image(uiImage: img).resizable().scaledToFill().frame(width: 44, height: 60).clipShape(RoundedRectangle(cornerRadius: 8))
        } else if let f = attivita.passi.last(where: { $0.immagine != nil })?.immagine {
            Miniatura(percorso: f, larga: 44, alta: 60)
        } else {
            Image(systemName: attivita.icona).font(.system(size: 18)).foregroundStyle(attivita.colore)
                .frame(width: 40, height: 40).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

/// La riga in fondo mentre l'AI lavora a questo messaggio.
struct StaPensando: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let attivita: Attivita?

    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(chat.fermando ? "Mi fermo…" : (store.busy ?? attivita?.titolo ?? "Sto pensando…")).font(.caption.bold()).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// L'anteprima viva di un lavoro: quello che si vede adesso, i passi, e Ferma.
struct AnteprimaAttivita: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    @Environment(\.dismiss) private var chiudi
    let id: UUID
    @State private var player: AVPlayer?
    @State private var pagina: BrowserLink?

    private var attivita: Attivita? { chat.messages.last { $0.id == id }?.attivita }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let a = attivita {
                    VStack(alignment: .leading, spacing: 16) {
                        vista(a)
                        if a.stato == .inCorso {
                            if a.tipo == .rendering { ProgressView(value: min(1, max(0, store.progress))) { Text("\(Int(store.progress * 100))%").font(.caption) } }
                            if a.tipo != .caricamento { ferma(a) }
                        }
                        if let v = a.visti, !v.isEmpty { visti(v) }
                        passi(a)
                    }
                    .padding(16)
                }
            }
            .navigationTitle(attivita?.titolo ?? "Lavoro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { chiudi() } } }
            .sheet(item: $pagina) { WebBrowser(url: $0.url).ignoresSafeArea() }
        }
        .preferredColorScheme(.dark)
        .onDisappear { player?.pause() }
    }

    @ViewBuilder private func vista(_ a: Attivita) -> some View {
        let p = a.progetto.flatMap { id in store.projects.first { $0.id == id } }
        if a.stato == .inCorso, a.tipo == .rendering, let img = store.previewFrame {
            Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 460).clipShape(RoundedRectangle(cornerRadius: 14))
        } else if let path = a.immagine, let img = UIImage(contentsOfFile: store.docs.appendingPathComponent(path).path) {
            Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14))
        } else if a.tipo == .copione, let p {
            VStack(alignment: .leading, spacing: 10) {
                Text(p.youtubeTitle).font(.headline)
                ForEach(p.shots) { s in Text(s.narration).font(.subheadline).textSelection(.enabled) }
            }
        } else if let p, let u = store.videoURL(p), FileManager.default.fileExists(atPath: u.path) {
            VideoPlayer(player: player)
                .frame(height: p.format == .vertical ? 460 : 210).clipShape(RoundedRectangle(cornerRadius: 14))
                .onAppear { if player == nil { player = AVPlayer(url: u) } }
        }
        if let l = a.link, let u = URL(string: l) {
            Button { pagina = BrowserLink(url: u) } label: { Label(u.host ?? l, systemImage: "safari") }.font(.footnote)
        }
    }

    private func ferma(_ a: Attivita) -> some View {
        Button(role: .destructive) { chat.fermaScheda(id, store: store) } label: {
            Label("Ferma", systemImage: "stop.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered).disabled(chat.fermando)
    }

    private func visti(_ v: [FotogrammaVisto]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Fotogrammi guardati").font(.caption.bold()).foregroundStyle(.secondary)
            ForEach(v, id: \.self) { f in
                HStack(alignment: .top, spacing: 10) {
                    Miniatura(percorso: f.file, larga: 72, alta: 104)
                    VStack(alignment: .leading, spacing: 4) {
                        if !f.dove.isEmpty { Text(f.dove).font(.caption.bold()) }
                        Label(f.didascalia, systemImage: f.corretto != nil ? "wand.and.stars" : f.trovato != nil ? "exclamationmark.triangle" : "eye").font(.caption)
                            .foregroundStyle(f.trovato != nil && f.corretto == nil ? Color.orange : Color.primary)
                    }
                }
            }
        }
    }

    private func passi(_ a: Attivita) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Passi").font(.caption.bold()).foregroundStyle(.secondary)
            if a.passi.isEmpty { Text(a.stato == .inCorso ? "Inizio adesso…" : "Nessun dettaglio").font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(a.passi.enumerated()), id: \.offset) { _, p in
                HStack(alignment: .top, spacing: 8) {
                    Text(p.data.formatted(date: .omitted, time: .standard)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    Text(p.testo).font(.caption).textSelection(.enabled)
                    if let f = p.immagine { Spacer(minLength: 0); Miniatura(percorso: f, larga: 48, alta: 66) }
                }
            }
        }
    }
}

/// Un'immagine piccola letta dal disco quando si vede; se e' stata pulita resta solo il testo.
struct Miniatura: View {
    let percorso: String
    let larga: CGFloat
    let alta: CGFloat
    @State private var img: UIImage?
    init(percorso: String, larga: CGFloat, alta: CGFloat) { self.percorso = percorso; self.larga = larga; self.alta = alta }
    var body: some View {
        ZStack {
            if let img { Image(uiImage: img).resizable().scaledToFill() }
        }
        .frame(width: img == nil ? 0 : larga, height: img == nil ? 0 : alta).clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel("Anteprima")
        .onAppear {
            guard img == nil, let u = Immagini.url(percorso), let i = UIImage(contentsOfFile: u.path) else { return }
            // le foto dell'utente sono piu' grandi: in memoria se ne tiene una piccola
            img = i.size.width > 260 ? i.preparingThumbnail(of: CGSize(width: 240, height: 240 * i.size.height / i.size.width)) : i
        }
    }
}

/// Gli ultimi fotogrammi nella scheda in chat: prima quelli con un difetto o una correzione.
struct StrisciaVisti: View {
    let visti: [FotogrammaVisto]
    var body: some View {
        let v = Array((visti.filter { $0.trovato != nil || $0.corretto != nil } + visti.filter { $0.trovato == nil && $0.corretto == nil }).prefix(4))
        HStack(spacing: 6) {
            ForEach(v, id: \.self) { f in
                Miniatura(percorso: f.file, larga: 38, alta: 54)
                    .overlay(alignment: .bottomTrailing) {
                        if f.trovato != nil || f.corretto != nil {
                            Image(systemName: f.corretto != nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(f.corretto != nil ? Color.green : Color.orange).padding(2)
                        }
                    }
            }
        }
        if let f = v.first, f.trovato != nil || f.corretto != nil { Text("\(f.dove): \(f.didascalia)").font(.caption2).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading) }
    }
}
