import Foundation
import SwiftUI

extension VideoProject {
    /// Copertine e audio in altre lingue: percorsi dentro Documents.
    var fileNelleCartelle: [String] {
        (copertina?.proposte ?? []).flatMap { [$0.file, $0.verticale].compactMap { $0 } } + (traduzioni ?? []).compactMap(\.audio)
    }
    /// Su YouTube da almeno 3 giorni e ancora sul telefono: si puo' proporre di toglierlo.
    var daTogliere: Bool {
        status == .uploaded && youtubeVideoId != nil && videoFile != nil && (publishAt ?? createdAt) < Date().addingTimeInterval(-3 * 86_400)
    }
}

extension AppStore {
    /// Toglie i file video, tiene tutto il resto: copione, statistiche, miniatura, link a YouTube.
    /// Solo quelli ancora da togliere adesso (il file potrebbe essere stato rifatto).
    func togliPubblicati(_ file: Set<String>) {
        var byte: Int64 = 0
        for i in projects.indices where projects[i].daTogliere {
            guard let n = projects[i].videoFile, file.contains(n) else { continue }
            let u = videosDir.appendingPathComponent(n)
            let peso = ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? 0
            do { try FileManager.default.removeItem(at: u) } catch { if FileManager.default.fileExists(atPath: u.path) { continue } }
            byte += peso
            projects[i].videoFile = nil
        }
        guard byte > 0 else { return }
        save()
        log("Spazio", "liberati \(Pulizia.leggibile(byte)) (video gia' su YouTube)")
    }
}

/// Collega StorageCleaner all'app: sa cosa e' in uso, non lavora mai insieme a un'altra cosa e toglie gli avanzi una volta per versione.
@MainActor
final class Pulizia: ObservableObject {
    static let shared = Pulizia()
    @Published private(set) var voci: [VoceSpazio] = []
    @Published private(set) var conto = false
    @Published var esito: String?
    private weak var store: AppStore?

    static func leggibile(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }

    /// Perche' adesso non si puo' cancellare niente; nil = via libera.
    var impegno: String? {
        guard let store else { return "l'app si sta aprendo" }
        if store.working || ChatStore.shared.thinking { return "sto lavorando (\(store.busy ?? "autopilota"))" }
        if BaseModel.shared.attivo || BigModel.attivo { return "sto scaricando un modello" }
        if case .downloading = VoiceModelStore.shared.state { return "sto scaricando la voce" }
        if VoiceModelStore.shared.state == .verifying { return "sto controllando la voce" }
        if !(UserDefaults.standard.dictionary(forKey: "macStudio.aperti") ?? [:]).isEmpty { return "il Mac sta facendo un video" }
        if !ChatStore.shared.caricamenti.isEmpty || store.projects.contains(where: { $0.status == .uploading }) { return "sto caricando su YouTube" }
        return nil
    }

    /// Una volta per versione, appena l'app e' libera (vedi Aggiornamento.swift).
    func avvia(_ s: AppStore) {
        store = s
        guard Aggiornamento.daFare else { return }
        Task { [weak self] in
            var provati: Aggiornamento.Doppioni?
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)   // prima si finisce di aprire l'app
                guard let self else { return }
                guard self.impegno == nil else { continue }
                if provati == nil { provati = await Aggiornamento.prova() }
                // mentre si provava puo' essere cominciato un lavoro
                guard self.impegno == nil, let provati, let store = self.store else { continue }
                Aggiornamento.finisci(self.pulitore(doppioni: provati.sicuri), provati, store)
                return
            }
        }
    }

    func aggiorna() async {
        conto = true
        let p = pulitore()
        voci = await Task.detached(priority: .userInitiated) { p.inventario() }.value
        conto = false
    }

    /// Dati persi: rimette quelli della copia di riserva o va avanti cosi'.
    func scegli(rimetti: Bool) {
        if let perche = impegno { esito = "Adesso no: \(perche). Riprova appena finisco."; return }
        guard let store else { return }
        esito = Aggiornamento.scegli(rimetti: rimetti, store)
        avvia(store)
    }

    /// Toglie quello che l'utente ha scelto e confermato.
    func togli(_ percorsi: Set<String>) async {
        if let perche = impegno { esito = "Adesso no: \(perche). Riprova appena finisco."; return }
        guard let store else { return }
        // i video pubblicati li toglie lo store, che aggiorna anche il progetto
        let prefisso = StorageCleaner.documenti + "/Videos/"
        let pubblicati = Set(store.projects.filter(\.daTogliere).compactMap(\.videoFile)), prima = pulitore()
        let video = Set(percorsi.filter { $0.hasPrefix(prefisso) && pubblicati.contains(String($0.dropFirst(prefisso.count))) && prima.percorsoVero($0) != nil })
        let byteVideo = voci.filter { video.contains($0.percorso) }.reduce(Int64(0)) { $0 + $1.byte }
        store.togliPubblicati(Set(video.map { String($0.dropFirst(prefisso.count)) }))
        let e = pulitore().togli(percorsi.subtracting(video), confermate: true)
        esito = "Liberati \(Self.leggibile(byteVideo + e.byte))." + (e.saltate.isEmpty ? "" : " \(e.saltate.count) cose sono rimaste: nel frattempo servono, o iOS non le lascia togliere.")
        if !e.tolte.isEmpty { store.log("Spazio", "tolte \(e.tolte.count) cose scelte da te (\(Self.leggibile(e.byte)))") }
        ChatStore.shared.objectWillChange.send()
        USBLink.shared.cambiato()
        await aggiorna()
    }

    // MARK: cosa e' in uso

    /// Il file dei canali c'e' e contiene proprio quello che l'app ha in memoria: se non si e' letto, ogni video sembrerebbe senza padrone.
    private func databaseLetto(_ s: AppStore) -> Bool {
        guard let d = try? Data(contentsOf: s.docs.appendingPathComponent("canaliai.json")),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let p = j["projects"] as? [Any], let c = j["channels"] as? [Any] else { return false }
        return p.count == s.projects.count && c.count == s.channels.count
    }

    /// Le foto nominate in una chat, nella coda o in un video. nil = c'e' un file che non si legge: allora non si giudica.
    private static func fotoCitate(_ docs: URL) -> Set<String>? {
        let fm = FileManager.default
        let foto = (try? fm.contentsOfDirectory(atPath: docs.appendingPathComponent("Esempi").path)) ?? []
        guard !foto.isEmpty else { return [] }
        var testo = ""
        // anche i messaggi in attesa e i video che usano le foto dentro le scene
        for n in (try? fm.contentsOfDirectory(atPath: docs.path)) ?? [] where n.hasPrefix("canaliai-chat") || n.hasPrefix("canaliai.") || n == "canaliai-conversazioni.json" {
            guard let t = try? String(contentsOf: docs.appendingPathComponent(n), encoding: .utf8) else { return nil }
            testo += t
        }
        // le foto confermate stanno anche nella libreria dello Studio: finche' sono li' non sono avanzi
        let lib = docs.appendingPathComponent("Studio/Libreria/libreria.json")
        if fm.fileExists(atPath: lib.path) { guard let t = try? String(contentsOf: lib, encoding: .utf8) else { return nil }; testo += t }
        return Set(foto.filter(testo.contains).map { "Esempi/" + $0 })
    }

    private func pulitore(doppioni: [String: String] = [:]) -> StorageCleaner {
        let fm = FileManager.default
        func u(_ d: FileManager.SearchPathDirectory) -> URL { fm.urls(for: d, in: .userDomainMask)[0] }
        var s = StatoPulizia()
        if let store {
            s.databaseLetto = databaseLetto(store)
            s.video = Set(store.projects.flatMap { [$0.videoFile, $0.thumbnailFile].compactMap { $0 } })
            s.pubblicati = Dictionary(store.projects.filter(\.daTogliere).map { ($0.videoFile!, $0.youtubeTitle.isEmpty ? $0.topic : $0.youtubeTitle) }, uniquingKeysWith: { a, _ in a })
            s.canali = Set(store.channels.map(ChannelFolder.name)).union(store.projects.flatMap(\.fileNelleCartelle).compactMap { f in
                let x = f.split(separator: "/"); return x.count > 2 && x[0] == "Canali" ? String(x[1]) : nil })
            s.progetti = Set(store.projects.map(\.id.uuidString))
            s.foto = Self.fotoCitate(u(.documentDirectory))
        }
        if case .importato(let n)? = MLXEngine.scelta() { s.modelloInUso = n }
        s.adattatoriInUso = Set(ModelTier.allCases.flatMap { [AdapterStore.daUsare(per: $0, nostro: false), AdapterStore.daUsare(per: $0, nostro: true)] }.compactMap { $0 }.filter { !$0.incluso }.map(\.cartella.lastPathComponent))
        for t in [ModelTier.q2b] + ModelTier.grandi { s.modelliApp[BigModel.dir(t).lastPathComponent] = "Modello AI \(t.rawValue)" }
        s.modelliApp[BaseModel.dir.lastPathComponent] = "Modello AI 2B"
        s.basePronto = BaseModel.pronto
        s.doppioni = doppioni
        s.bundle = Bundle.main.bundleIdentifier ?? s.bundle
        return StorageCleaner(documenti: u(.documentDirectory), supporto: u(.applicationSupportDirectory), cache: u(.cachesDirectory), stato: s)
    }
}
