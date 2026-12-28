import CryptoKit
import Foundation
import Network
import SwiftUI
import UIKit

/// Il modello base (Qwen3.5 2B a 4 bit, testo e immagini, licenza Apache 2.0): si scarica una volta sola dal nostro progetto
/// se c'e' la copia (Specchio.swift), se no da Hugging Face: 1,7 GB, poi funziona tutto senza rete. Se il download si ferma (rete, app chiusa, telefono spento) riparte da dove era.
/// Ogni file viene controllato con la sua impronta SHA-256; la revisione e' fissa, quindi i file non cambiano mai.
@MainActor
final class BaseModel: ObservableObject {
    static let shared = BaseModel()

    struct Pezzo: Sendable { let nome: String; let byte: Int64; let sha: String }

    nonisolated static let indirizzo = "https://huggingface.co/mlx-community/Qwen3.5-2B-4bit/resolve/674aaa7240b91e8012fcad5d791b7dfe5ba90207/"
    /// I file piccoli prima: se manca la rete o lo spazio ce ne si accorge subito.
    nonisolated static let pezzi: [Pezzo] = [
        Pezzo(nome: "config.json", byte: 3_113, sha: "beb7fc5a6e0405fe332821cf1a8ef7b69bb390a8c8933171647de5579debf949"),
        Pezzo(nome: "preprocessor_config.json", byte: 390, sha: "27225450ac9c6529872ee1924fcb0962ff5634834f817040f444118116f4e516"),
        Pezzo(nome: "processor_config.json", byte: 1_300, sha: "14932921ca485d458a04dafd8069fbb0a4505622a48208d19ed247115801385b"),
        Pezzo(nome: "video_preprocessor_config.json", byte: 385, sha: "7768af27c1fafa9cc9011c1dc20067e03f8915e03b63504550e11d5066986d13"),
        Pezzo(nome: "chat_template.jinja", byte: 7_755, sha: "273d8e0e683b885071fb17e08d71e5f2a5ddfb5309756181681de4f5a1822d80"),
        Pezzo(nome: "tokenizer_config.json", byte: 1_139, sha: "e98f1901ac6f0adff67b1d540bfa0c36ac1a0cf59eb72ed78146ef89aafa1182"),
        Pezzo(nome: "model.safetensors.index.json", byte: 81_722, sha: "8294c05cca7d53a6c33e3db2b379539bd296d054e0b689711b16b6ac93c7e49d"),
        Pezzo(nome: "vocab.json", byte: 6_722_759, sha: "ce99b4cb2983d118806ce0a8b777a35b093e2000a503ebde25853284c9dfa003"),
        Pezzo(nome: "tokenizer.json", byte: 19_989_343, sha: "87a7830d63fcf43bf241c3c5242e96e62dd3fdc29224ca26fed8ea333db72de4"),
        Pezzo(nome: "model.safetensors", byte: 1_722_271_785, sha: "713fe7e5d3c3965f7106b0d0ee17615f7869c23c8d327996df8c1196fbcf07d5"),
    ]
    nonisolated static let totale: Int64 = pezzi.reduce(0) { $0 + $1.byte }

    /// Fuori da Documents (non serve vederlo nell'app File) e fuori dal backup di iCloud.
    nonisolated static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ModelloBase", isDirectory: true).appendingPathComponent("Qwen3.5-2B-4bit", isDirectory: true)
    }
    nonisolated static var pesi: URL { dir.appendingPathComponent("model.safetensors") }

    /// Un file prende il suo nome vero solo dopo il controllo: se c'e' ed e' lungo giusto, e' buono.
    nonisolated static func presente(_ p: Pezzo) -> Bool { misura(dir.appendingPathComponent(p.nome)) == p.byte }
    nonisolated static var scaricato: Bool { pezzi.allSatisfy { presente($0) } }
    /// Scaricato, o gia' dentro l'app.
    nonisolated static var pronto: Bool { ModelloIncluso.base(.q2b) || scaricato }

    nonisolated private static func misura(_ u: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1
    }
    nonisolated private static func provvisorio(_ p: Pezzo) -> URL { dir.appendingPathComponent("." + p.nome + ".parte") }

    enum Fase: Equatable { case manca, cerco, scarico, controllo, pausa, pronto, attesa(String), errore(String) }
    @Published private(set) var fase: Fase = BaseModel.pronto ? .pronto : .manca
    @Published private(set) var fatti: Int64 = 0
    /// byte al secondo, media degli ultimi secondi
    @Published private(set) var velocita: Double = 0

    private var lavoro: Task<Void, Never>?
    private var giro = 0
    private var campioni: [(Date, Int64)] = []

    /// L'utente vuole il modello (anche dopo aver chiuso l'app). La pausa lo spegne.
    private var voluto: Bool {
        get { UserDefaults.standard.object(forKey: "modelloBaseVoluto") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "modelloBaseVoluto") }
    }

    var attivo: Bool { [.cerco, .scarico, .controllo].contains(fase) }
    var progresso: Double { min(1, Double(fatti) / Double(Self.totale)) }

    private init() {
        fatti = Self.gia()
        monitor.pathUpdateHandler = { p in
            let ce = p.status == .satisfied, libera = ce && !p.isExpensive && !p.isConstrained
            Task { @MainActor in BaseModel.shared.reteCambiata(ce, libera) }
        }
        monitor.start(queue: .main)
    }

    // MARK: rete

    private let monitor = NWPathMonitor()
    /// C'e' rete, e non e' cellulare ne' in risparmio dati.
    private var rete = (ce: false, libera: false)
    /// Il download si e' fermato per la rete: riparte da solo appena torna quella giusta, anche con l'app aperta.
    private var aspettaRete = false

    private func reteCambiata(_ ce: Bool, _ libera: Bool) {
        rete = (ce, libera)
        riprovaSeAspetta()
        if libera { BigModel.riprendiTutti() }      // solo quelli gia' chiesti e fermi
    }

    /// Anche ogni qualche minuto (USBLink.giro): la rete c'era ma il sito non rispondeva.
    func riprovaSeAspetta() {
        let cellulare = UserDefaults.standard.bool(forKey: "modelloBaseCellulare")
        guard aspettaRete, voluto, !attivo, cellulare ? rete.ce : rete.libera else { return }
        avvia(ancheCellulare: cellulare)
    }

    /// Il modello importato scelto a mano dall'utente in Impostazioni; nil = automatico.
    static var importatoAMano: String? {
        guard UserDefaults.standard.string(forKey: MLXEngine.chiaveScelta)?.hasPrefix("local:") == true,
              case .importato(let n)? = MLXEngine.scelta(),
              UserDefaults.standard.string(forKey: MLXEngine.chiaveScelta) == "local:" + n else { return nil }
        return n
    }

    /// Il modello base serve davvero: l'utente usa l'AI di CanaliAI, non ha scelto a mano un modello importato e dentro l'app non ce n'e' gia' uno.
    var serve: Bool {
        ModelloIncluso.attivo == nil && EngineKind.available.contains(.mlx) && (AppStore.sharedForUSB?.engineKind ?? .defaultKind) == .mlx && Self.importatoAMano == nil
    }

    nonisolated private static func gia() -> Int64 {
        pezzi.reduce(0) { $0 + (presente($1) ? $1.byte : max(0, min($1.byte, misura(provvisorio($1))))) }
    }

    /// All'avvio e ogni volta che l'app torna davanti: comincia o riprende da solo, ma mai con la rete cellulare.
    func riprendi() {
        if Self.pronto { fase = .pronto; return }
        guard voluto, !attivo, serve else { return }
        avvia(ancheCellulare: UserDefaults.standard.bool(forKey: "modelloBaseCellulare"))
    }

    /// Pulsante "Scarica".
    func avvia(ancheCellulare: Bool) {
        guard !Self.pronto else { fase = .pronto; return }
        voluto = true
        aspettaRete = false
        UserDefaults.standard.set(ancheCellulare, forKey: "modelloBaseCellulare")
        giro += 1
        let mio = giro
        let prima = lavoro
        prima?.cancel()
        fase = .cerco
        lavoro = Task { [weak self] in
            await prima?.value    // mai due che scrivono lo stesso file
            await self?.scarica(mio, ancheCellulare)
        }
    }

    func pausa() {
        voluto = false
        aspettaRete = false
        giro += 1
        lavoro?.cancel()
        fase = Self.pronto ? .pronto : .pausa
        velocita = 0
    }

    /// Libera 1,7 GB. Si puo' riscaricare quando si vuole.
    func elimina() {
        pausa()
        let prima = lavoro
        Task {
            await prima?.value
            await MLXEngine.shared.unload()
            try? FileManager.default.removeItem(at: Self.dir)
            fatti = 0
            fase = Self.pronto ? .pronto : .manca
            AppStore.diary("Modello base: eliminato")
        }
    }

    private func passa(_ mio: Int, _ f: Fase) { if mio == giro { fase = f } }

    private func scarica(_ mio: Int, _ cellulare: Bool) async {
        guard mio == giro else { return }
        var cartella = Self.dir
        do {
            try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
            var v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? cartella.setResourceValues(v)
        } catch { passa(mio, .errore("Non riesco a scrivere sul telefono: controlla lo spazio libero.")); return }

        // le versioni prima dell'app lo tenevano nella cache di Hugging Face: se c'e' si riusa
        await Task.detached(priority: .utility) { Self.recupera() }.value
        guard mio == giro else { return }
        fatti = Self.gia()

        let serve = Self.totale - fatti + 300 * 1_048_576
        if let libero = Self.spazioLibero(), libero < serve {
            passa(mio, .errore(String(format: "Spazio insufficiente: servono %.1f GB liberi e ce ne sono %.1f. Libera spazio e riprova.",
                                      Double(serve) / 1e9, Double(libero) / 1e9)))
            return
        }
        AppStore.diary(String(format: "Modello base: scarico (%.0f%% gia' fatto)", progresso * 100))
        campioni = []
        let elenco = await Specchio.scarica(Self.richiesta(cellulare))
        guard mio == giro else { return }
        SchermoAcceso.tieni("scarico")
        defer { SchermoAcceso.lascia("scarico"); velocita = 0 }

        for p in Self.pezzi where !Self.presente(p) {
            var falliti = 0, rovinati = 0
            let pezzi = Specchio.pezzi(elenco, byte: p.byte, sha: p.sha)
            var strade = Strade(nostra: pezzi != nil)
            while !Self.presente(p) {
                guard mio == giro, !Task.isCancelled else { return }
                let prima = fatti
                do { try await scaricaPezzo(p, mio, cellulare, nostra: strade.nostra, pezzi) } catch {
                    guard mio == giro, !Task.isCancelled else { return }
                    fatti = Self.gia()
                    AppStore.diary("Modello base: \(p.nome): \(Self.nota(error))")
                    if let motivo = (error as? URLError)?.networkUnavailableReason, motivo == .expensive || motivo == .cellular || motivo == .constrained {
                        passa(mio, .attesa("Il telefono usa la rete cellulare (o il risparmio dati): aspetto il Wi-Fi per non consumare 1,7 GB."))
                        aspettaRete = true
                        return   // riprende da solo appena c'e' il Wi-Fi, o col pulsante
                    }
                    if strade.cambia(error, avanzato: fatti > prima + 1_000_000) { continue }
                    if let e = error as? Trasferimento.Errore, e.definitivo { passa(mio, .errore(e.localizedDescription)); return }
                    if case .rovinato? = error as? Trasferimento.Errore { rovinati += 1; if rovinati >= 2 { passa(mio, .errore(BaseModel.rovinatoDueVolte)); return } }
                    falliti = fatti > prima + 1_000_000 ? 1 : falliti + 1
                    if falliti >= 6 {
                        passa(mio, .errore("La rete non funziona. Quello gia' scaricato resta: riprendo da solo appena torna, o quando tocchi Riprova."))
                        aspettaRete = true
                        return
                    }
                    passa(mio, .attesa("Rete interrotta: riprovo tra poco…"))
                    try? await Task.sleep(nanoseconds: UInt64(min(30, 2 << falliti)) * 1_000_000_000)
                }
            }
        }
        guard mio == giro else { return }
        fatti = Self.totale
        fase = .pronto
        AppStore.diary("Modello base: pronto")
        USBLink.shared.scriviStato()
    }

    private func scaricaPezzo(_ p: Pezzo, _ mio: Int, _ cellulare: Bool, nostra: Bool, _ pezzi: [Specchio.Pezzo]?) async throws {
        let parte = Self.provvisorio(p), altri = Self.pezzi.reduce(Int64(0)) { $0 + ($1.nome != p.nome && Self.presente($1) ? $1.byte : 0) }
        if Self.misura(parte) != p.byte { passa(mio, .scarico) }
        try await Self.scarico(parte, p.byte, p.sha, pezzi, URL(string: Self.indirizzo + p.nome), cellulare).esegui(nostra: nostra, avanza: { n in
            Task { @MainActor in BaseModel.shared.segna(mio, altri + n) }
        }, controllo: { await BaseModel.shared.passa(mio, .controllo) })
        guard mio == giro, !Task.isCancelled else { throw CancellationError() }
        let dest = Self.dir.appendingPathComponent(p.nome)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: parte, to: dest)
    }

    /// Uguale per tutti i modelli: vedi Specchio.swift.
    nonisolated static func scarico(_ parte: URL, _ byte: Int64, _ sha: String, _ pezzi: [Specchio.Pezzo]?, _ originale: URL?, _ cellulare: Bool) -> ScaricoFile {
        ScaricoFile(parte: parte, byte: byte, sha: sha, pezzi: pezzi, originale: originale, richiesta: richiesta(cellulare), impronta: { try? impronta($0, da: $1, a: $2) })
    }
    /// Le regole di ogni richiesta: niente compressione (se no la ripresa non torna) e niente rete cellulare senza permesso.
    nonisolated static func richiesta(_ cellulare: Bool) -> @Sendable (URL) -> URLRequest {
        { u in
            var r = URLRequest(url: u)
            r.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            r.allowsExpensiveNetworkAccess = cellulare
            r.allowsConstrainedNetworkAccess = cellulare
            return r
        }
    }
    nonisolated static let rovinatoDueVolte = "Un file e' arrivato rovinato due volte. Il resto e' salvo: tocca Riprova con un'altra rete."
    nonisolated static func nota(_ e: Error) -> String { (e as? Trasferimento.Errore)?.tecnico ?? Diario.errore(e) }

    private func segna(_ mio: Int, _ n: Int64) {
        guard mio == giro, attivo else { return }
        fatti = n
        let ora = Date()
        campioni.append((ora, n))
        campioni.removeAll { ora.timeIntervalSince($0.0) > 8 }
        if let p = campioni.first, ora.timeIntervalSince(p.0) > 1 { velocita = Double(n - p.1) / ora.timeIntervalSince(p.0) }
    }

    nonisolated static func spazioLibero() -> Int64? {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let v = try? u.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage, v > 0 { return v }
        return ((try? FileManager.default.attributesOfFileSystem(forPath: u.path))?[.systemFreeSize] as? NSNumber)?.int64Value
    }

    /// Impronta del file, o solo dei byte da...a.
    nonisolated static func impronta(_ u: URL, da: Int64 = 0, a: Int64 = .max) throws -> String {
        let h = try FileHandle(forReadingFrom: u)
        defer { try? h.close() }
        if da > 0 { try h.seek(toOffset: UInt64(da)) }
        var s = SHA256(), resta = a - da
        while try autoreleasepool(invoking: { () throws -> Bool in
            guard resta > 0, let d = try h.read(upToCount: Int(min(4 << 20, resta))), !d.isEmpty else { return false }
            s.update(data: d)
            resta -= Int64(d.count)
            return true
        }) {}
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Riusa i file scaricati dalle versioni prima dell'app (Library/Caches/huggingface/hub), poi toglie quella copia.
    nonisolated private static func recupera() {
        let fm = FileManager.default
        let vecchia = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("huggingface/hub/models--mlx-community--Qwen3.5-2B-4bit", isDirectory: true)
        let foto = vecchia.appendingPathComponent("snapshots", isDirectory: true)
        guard let rev = try? fm.contentsOfDirectory(at: foto, includingPropertiesForKeys: nil), !rev.isEmpty else { return }
        for r in rev {
            for p in pezzi where !presente(p) {
                let src = r.appendingPathComponent(p.nome).resolvingSymlinksInPath()
                guard misura(src) == p.byte, (try? impronta(src)) == p.sha else { continue }
                try? fm.moveItem(at: src, to: dir.appendingPathComponent(p.nome))
            }
        }
        if presente(pezzi[pezzi.count - 1]) { try? fm.removeItem(at: vecchia) }
    }
}
