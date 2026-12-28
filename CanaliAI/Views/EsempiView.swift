import SwiftUI

/// Impostazioni > Esempi fatti bene: si guardano, si copiano nello stile ("Fanne uno cosi'"), e i tuoi si tolgono.
struct EsempiView: View {
    @ObservedObject private var esempi = EsempiStore.shared
    var body: some View {
        List {
            if !esempi.raccolta.miei.isEmpty || esempi.rovinato {
                Section("I tuoi") {
                    if esempi.rovinato { Label("L'elenco dei tuoi esempi non si legge. Non l'ho toccato.", systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
                    ForEach(esempi.raccolta.miei.map(\.esempio)) { riga($0) }.onDelete { x in x.map { esempi.raccolta.miei[$0].esempio.id }.forEach { _ = esempi.togli($0) } }
                }
            }
            Section {
                ForEach(esempi.raccolta.restano.map(\.esempio)) { riga($0) }.onDelete { x in x.map { esempi.raccolta.restano[$0].esempio.id }.forEach { _ = esempi.togli($0) } }
                if !esempi.raccolta.tolti.isEmpty { Button("Rimetti quelli tolti") { _ = esempi.nascondi(nil) } }
            } header: { Text("Dentro l'app") } footer: {
                Text("L'AI prende da qui inquadrature, ritmo e colori. Mai le parole e i fatti. Per aggiungere un tuo video: aprilo, poi Altro, Rifallo, \"Tienilo come esempio\".")
            }
        }
        .navigationTitle("Esempi fatti bene").navigationBarTitleDisplayMode(.inline)
    }
    private func riga(_ e: EsempioVideo) -> some View {
        NavigationLink { EsempioView(e: e) } label: {
            HStack(alignment: .top, spacing: 12) {
                EsempioFoto(e: e).frame(width: 63, height: 112).clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 4) { Text(e.titolo).font(.headline); Text(e.perche).font(.footnote).foregroundStyle(.secondary) }
            }
        }
    }
}

private struct EsempioFoto: View {
    let e: EsempioVideo
    var body: some View {
        if let d = EsempiStore.shared.foto(e), let i = UIImage(data: d) { Image(uiImage: i).resizable().scaledToFill() }
        else { ZStack { Color.gray.opacity(0.2); Image(systemName: "film").foregroundStyle(.secondary) } }
    }
}

private struct EsempioView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let e: EsempioVideo
    @State private var tema = ""
    @State private var detto: String?
    @State private var togli = false

    var body: some View {
        Form {
            Section { EsempioFoto(e: e).frame(width: 180, height: 320).clipShape(RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity) } footer: { Text("Perche' funziona: " + e.perche) }
            Section {
                TextField("Su che cosa? Per esempio: perche' il mare e' salato", text: $tema, axis: .vertical)
                Button { fanne() } label: { Label("Fanne uno cosi'", systemImage: "wand.and.stars").bold() }.disabled(tema.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
                if let detto { Text(detto).font(.footnote).foregroundStyle(.secondary) }
            } footer: { Text("Stesso modo di far vedere le cose, parole e fatti nuovi.") }
            Section("Che cosa dice") { ForEach(Array(EsempiStore.shared.copione(e).enumerated()), id: \.offset) { Text($0.element) } }
            if !e.fonti.isEmpty { Section("Fonti") { ForEach(e.fonti, id: \.self) { f in if let u = URL(string: f) { Link(u.host ?? f, destination: u) } } } }
            Section { Button("Togli dagli esempi", role: .destructive) { togli = true } } footer: { Text(e.mio == true ? "Il video resta: si toglie solo da qui." : "L'AI non lo usa piu'. Si puo' rimettere dall'elenco.") }
        }
        .navigationTitle(e.titolo).navigationBarTitleDisplayMode(.inline)
        .alert("Tolgo questo esempio?", isPresented: $togli) {
            Button("Annulla", role: .cancel) {}
            Button("Togli", role: .destructive) { if let no = EsempiStore.shared.togli(e.id) { detto = no } else { chiudi() } }
        }
    }
    private func fanne() {
        let t = tema.trimmingCharacters(in: .whitespacesAndNewlines)
        ChatStore.shared.invia("Fanne uno come \"\(e.titolo.replacingOccurrences(of: "\"", with: "'"))\": \(t)", store: store)
        tema = ""; detto = "Ci penso io: segui il lavoro in chat."
    }
}

/// Sulla scheda di un video finito.
struct TieniEsempio: View {
    @EnvironmentObject private var store: AppStore
    @ObservedObject private var esempi = EsempiStore.shared
    let projectId: UUID
    @State private var avviso: String?
    var body: some View {
        if let p = store.projects.first(where: { $0.id == projectId }), [.rendered, .uploading, .uploaded].contains(p.status) || esempi.tenuto(projectId) {
            Section {
                if esempi.tenuto(projectId) { Label("E' tra i tuoi esempi", systemImage: "star.fill").foregroundStyle(.secondary) }
                else { Button { avviso = store.tieniEsempio(p) } label: { Label("Tienilo come esempio", systemImage: "star") } }
                if let avviso { Text(avviso).font(.footnote).foregroundStyle(.orange) }
            } footer: { Text("L'AI imparera' da qui come far vedere le cose. Lo trovi in Impostazioni, Esempi fatti bene.") }
        }
    }
}

extension AppStore {
    /// nil = fatto.
    func tieniEsempio(_ p: VideoProject) -> String? {
        guard let c = cartellaGiro(p.id), let l = c.lavoro, let s = l.scena else { return "La scheda di questo video non c'e' piu'." }
        let foto = UIImage(contentsOfFile: c.file("I1.jpg").path).flatMap { i -> Data? in
            let r = CGSize(width: 270, height: 480), f = UIGraphicsImageRendererFormat(); f.scale = 1
            return UIGraphicsImageRenderer(size: r, format: f).image { _ in i.draw(in: CGRect(origin: .zero, size: r)) }.jpegData(compressionQuality: 0.6)
        }
        return EsempiStore.shared.tieni(s, tempi: c.leggi(TempiScena.self, "tempi.json"), titolo: p.youtubeTitle.isEmpty ? l.domanda : p.youtubeTitle, fonti: (p.fonti ?? []).map(\.url), foto: foto, video: p.id)
    }
}
