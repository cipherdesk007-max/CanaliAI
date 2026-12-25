import SwiftUI

/// Editor: le tre copertine del video. Un tocco sceglie, il testo si puo' riscrivere a mano.
struct CopertineSection: View {
    @EnvironmentObject var store: AppStore
    let projectId: UUID
    @State private var testo = ""

    private var p: VideoProject? { store.projects.first { $0.id == projectId } }

    var body: some View {
        if let p, !p.shots.isEmpty {
            Section {
                if let k = p.copertina, !k.proposte.isEmpty { proposte(p, k) }
                TextField("Testo della copertina (2-4 parole)", text: $testo)
                    .onAppear { if testo.isEmpty { testo = scelta(p)?.testo.parole ?? p.copertina?.testi.first?.parole ?? "" } }
                if let a = avviso(p) { Label(a, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                Button {
                    // testo cambiato = parole tue; testo uguale = tre proposte nuove dal copione
                    let mio = testo != (scelta(p)?.testo.parole ?? "") || p.copertina?.testi.first?.aMano == true
                    Task { await store.rifaiCopertine(projectId, testo: mio ? testo : nil) }
                } label: { Label(p.copertina?.proposte.isEmpty ?? true ? "Crea le copertine" : "Rifai le copertine", systemImage: "photo.on.rectangle.angled") }
                .disabled(store.working)
                if let x = scelta(p) {
                    ShareLink(items: [x.file, x.verticale].compactMap { $0 }.map { store.docs.appendingPathComponent($0) }) {
                        Label("Salva in Foto o File", systemImage: "square.and.arrow.up")
                    }
                }
                if p.youtubeVideoId != nil, p.thumbnailFile != nil {
                    Button { store.aggiornaSuYouTube(projectId, soloCopertina: true) } label: { Label("Metti questa copertina su YouTube", systemImage: "icloud.and.arrow.up") }
                        .disabled(p.daFinire?.contains("copertina") == true)
                }
            } header: { Text("Copertina") } footer: {
                Text("Il voto misura quanto si legge in piccolo. Le trovi anche in \(Cartella.inFile) > Canali, cartella copertine.")
            }
        }
    }

    private func scelta(_ p: VideoProject) -> Copertina.Proposta? { p.copertina?.proposte.first { $0.stile == p.copertina?.scelta } }

    private func avviso(_ p: VideoProject) -> String? {
        let t = TestoCopertina.pulisci(testo)
        guard !t.isEmpty, let perche = TestoCopertina.problema(t, righe: p.shots.map(\.narration), titolo: p.youtubeTitle) else { return nil }
        return "Attenzione: \(perche). Si puo' usare lo stesso, ma YouTube toglie le copertine che ingannano."
    }

    private func proposte(_ p: VideoProject, _ k: Copertina) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(k.proposte) { x in
                    Button { store.scegliCopertina(projectId, x.stile); testo = x.testo.parole } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            FotoCopertina(url: store.docs.appendingPathComponent(p.format == .vertical ? x.verticale ?? x.file : x.file))
                                .frame(width: p.format == .vertical ? 118 : 224, height: p.format == .vertical ? 210 : 126)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay { RoundedRectangle(cornerRadius: 8).stroke(x.stile == k.scelta ? Color.accentColor : Color.clear, lineWidth: 4) }
                            HStack(spacing: 4) {
                                if x.stile == k.scelta { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                                Text("\(CopertinaMaker.nomi[x.stile] ?? x.stile) · \(Int(x.punti))/100")
                            }.font(.caption)
                            if let d = x.difetti.first { Text(d).font(.caption2).foregroundStyle(.orange) }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Immagine piccola letta una volta sola: tre copertine a piena grandezza peserebbero inutilmente in memoria.
private struct FotoCopertina: View {
    let url: URL
    @State private var foto: UIImage?
    var body: some View {
        ZStack {
            Color.gray.opacity(0.2)
            if let foto { Image(uiImage: foto).resizable().scaledToFill() }
        }
        .task(id: versione) { foto = await UIImage(contentsOfFile: url.path)?.byPreparingThumbnail(ofSize: CGSize(width: 480, height: 480 * proporzione)) }
    }
    private var proporzione: CGFloat { url.lastPathComponent.contains("verticale") ? 16.0 / 9.0 : 9.0 / 16.0 }
    /// Stesso nome ma file rifatto: l'immagine va riletta.
    private var versione: String {
        let d = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        return url.path + "\(d?.timeIntervalSince1970 ?? 0)"
    }
}
