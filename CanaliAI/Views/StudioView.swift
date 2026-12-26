import SwiftUI
import UniformTypeIdentifiers

/// La stanza di lavoro dell'AI: cosa c'e', da dove viene, con che licenza. Si guarda e si pulisce.
struct StudioView: View {
    @EnvironmentObject var store: AppStore
    @State private var studio = Studio.vivo
    @State private var orfane: [String] = []
    @State private var importa = false
    @State private var file: URL?
    @State private var tuo = false
    @State private var esito: String?

    var body: some View {
        List {
            Section {
                Text(studio.indice()).font(.caption)
            } header: { Text("Quello che sa l'AI") } footer: { Text("Queste righe le legge a ogni messaggio. Prima cerca qui, poi nelle fonti libere su internet, poi crea.") }
            if studio.rotto { Label("L'elenco della libreria non si legge: non lo riscrivo.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }

            ForEach(Studio.Tipo.allCases) { t in
                let voci = studio.voci.filter { $0.tipo == t }
                if !voci.isEmpty || t == .modello3D {
                    Section(t.nome) {
                        if t == .modello3D { LabeledContent("Oggetti gia' dentro l'app", value: "\(Studio.modelliDiSerie)") }
                        ForEach(voci) { v in
                            HStack(spacing: 10) {
                                if t == .foto, let p = v.altrove ?? v.file.map({ "Studio/Libreria/\($0)" }) { Miniatura(percorso: p, larga: 44, alta: 44) }
                                VStack(alignment: .leading, spacing: 2) { Text(v.nome); Text(v.credito).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .onDelete { i in for v in i.map({ voci[$0] }) { studio.togli(v.id) } }
                    }
                }
            }
            Section {
                Button { importa = true } label: { Label("Aggiungi un file mio", systemImage: "plus") }
            } footer: { Text(esito ?? "Foto, suoni e modelli 3D (.glb) fatti da te o con il permesso di chi li ha fatti.") }

            Section {
                if studio.cartelleVideo.isEmpty { Text("Ancora nessun video").foregroundStyle(.secondary) }
                ForEach(studio.cartelleVideo.filter { !orfane.contains($0) }, id: \.self) { n in
                    NavigationLink { CartellaVideoView(cartella: studio.video.appendingPathComponent(n)) } label: { Label(String(n.dropLast(9)), systemImage: "folder") }
                }
                if !orfane.isEmpty {
                    Button(role: .destructive) {
                        for n in orfane { try? FileManager.default.removeItem(at: studio.video.appendingPathComponent(n)) }
                        ricarica()
                    } label: { Label("Togli \(orfane.count) cartelle di video che non ci sono piu'", systemImage: "trash") }
                }
            } header: { Text("Una cartella per video") } footer: { Text("Si vede anche in \(Cartella.inFile) > Studio. I fotogrammi si tolgono da soli quando il video e' su YouTube.") }
        }
        .navigationTitle("Studio").navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: ricarica)
        .fileImporter(isPresented: $importa, allowedContentTypes: [.image, .audio, UTType(filenameExtension: "glb") ?? .data]) { r in
            if case .success(let u) = r { file = u; tuo = true }
        }
        .confirmationDialog("L'hai fatto tu, o hai il permesso di chi l'ha fatto?", isPresented: $tuo, titleVisibility: .visible) {
            Button("Si', ho i diritti") { if let file { aggiungi(file) } }
            Button("No", role: .cancel) { esito = "Non aggiunto." }
        }
    }

    private func ricarica() { studio = Studio.vivo; orfane = studio.orfane(Set(store.projects.map(\.id))) }
    private func aggiungi(_ u: URL) {
        var est = u.pathExtension.lowercased()
        guard let t = [Studio.Tipo.foto, .suono, .modello3D].first(where: { $0.estensioni.contains(est) }) else { esito = "Questo tipo di file non lo so usare."; return }
        let aperto = u.startAccessingSecurityScopedResource()
        defer { if aperto { u.stopAccessingSecurityScopedResource() } }
        guard let n = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, n < 60_000_000, var d = try? Data(contentsOf: u) else { esito = "Il file e' troppo grande (massimo 60 MB) o non si legge."; return }
        if t == .foto {
            guard let j = MediaFiles.perStudio(d) else { esito = "Non riesco ad aprire questa immagine."; return }
            d = j; est = "jpg"
        }
        let nome = u.deletingPathExtension().lastPathComponent
        esito = studio.aggiungi(d, .init(tipo: t, nome: nome, file: "x.\(est)", origine: "utente", licenza: "tua")).map { "Non aggiunto: \($0)." } ?? (t == .foto ? "Aggiunta: \(nome). In chat scrivi per esempio \"fammi uno Short sui gatti e usa la foto \(nome)\"." : "Aggiunto: \(nome).")
    }
}

struct CartellaVideoView: View {
    let cartella: URL
    var body: some View {
        let foto = ((try? FileManager.default.contentsOfDirectory(atPath: cartella.appendingPathComponent("fotogrammi").path)) ?? []).sorted()
        List {
            ForEach(["dove.txt", "testo.txt", "fatti.txt"], id: \.self) { n in
                if let t = try? String(contentsOf: cartella.appendingPathComponent(n), encoding: .utf8) {
                    Section(n == "dove.txt" ? "Dove sono i file" : n == "testo.txt" ? "Testo" : "Fatti e fonti") { Text(t).font(.caption).textSelection(.enabled) }
                }
            }
            if !foto.isEmpty {
                Section("Fotogrammi guardati") {
                    ScrollView(.horizontal) { HStack { ForEach(foto, id: \.self) { Miniatura(percorso: "Studio/Video/\(cartella.lastPathComponent)/fotogrammi/\($0)", larga: 72, alta: 104) } } }
                }
            }
        }
        .navigationTitle(String(cartella.lastPathComponent.dropLast(9))).navigationBarTitleDisplayMode(.inline)
    }
}
