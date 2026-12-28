import Foundation

/// Il modello che disegna gli oggetti dei video: Bonsai Image 4B ternario di Prism ML (Apache 2.0), 3,9 GB dal nostro progetto
/// (Specchio.swift) o, se non risponde, da Hugging Face.
/// Qui c'e' cosa serve, dove sta e cosa manca (si prova senza telefono); chi scarica e' ScaricoPittore, sotto.
/// Revisione fissa e SHA-256 di ogni file, anche dei piccoli. Le sottocartelle sono le stesse del progetto originale.
enum PittoreModello {
    struct Pezzo: Sendable, Equatable { let nome: String; let byte: Int64; let sha: String }

    static let repo = "prism-ml/bonsai-image-ternary-4B-mlx-2bit"
    static let revisione = "2c24c81b934a658ba5590cf39088ba929985b4a8"
    /// Spazio che deve restare libero quando ha finito.
    static let margine: Int64 = 500 * 1_048_576

    /// I file piccoli prima: se manca la rete o lo spazio ce ne si accorge subito. Fuori README, disegni e i vocabolari vecchi (vocab, merges):
    /// c'e' gia' tutto in tokenizer.json.
    static let pezzi: [Pezzo] = [
        Pezzo(nome: "LICENSE", byte: 10_174, sha: "69849221bfb90053de2134ef5e6d540287b4b98062326492f1f96f5da685524b"),
        Pezzo(nome: "NOTICE.md", byte: 623, sha: "bbefa4a26b836efc040c1a0f155a425d1d833eae1b2534ffc414b1eada3cd922"),
        Pezzo(nome: "model_index.json", byte: 81, sha: "ecb4735e37691a8733f62957fd6c548f841af40624905bb24fa639756153c8a1"),
        Pezzo(nome: "scheduler/scheduler_config.json", byte: 486, sha: "067afb012cef64553a763447d1efd93daeffcc0123ca7e25b09f8de20b90762e"),
        Pezzo(nome: "transformer-packed-mflux/config.json", byte: 619, sha: "14c6d8314d28cc027ce636d52dfb98cecc11b65c1455bd51b394a971f4b7b49e"),
        Pezzo(nome: "transformer-packed-mflux/quantization_config.json", byte: 5_054, sha: "6a792a07051e534b177aefaac5222796ec13bbdd1a597a2b08695b4c6c75fec7"),
        Pezzo(nome: "vae/config.json", byte: 821, sha: "0d6dfb69ae95a5e2ac9836284bbb63d8b38ce67b25ba2dff380752b2a10ab948"),
        Pezzo(nome: "text_encoder-mlx-4bit/config.json", byte: 937, sha: "b5efdcf3b0035a3638e7228dad4d85f5c4a23f156eb7cdb0b44c8366a5d34d9b"),
        Pezzo(nome: "text_encoder-mlx-4bit/model.safetensors.index.json", byte: 63_924, sha: "f7825defe5865d179c3b593173d37056be5f202dcb7153985cf74e75ecf1628b"),
        Pezzo(nome: "text_encoder-mlx-4bit/added_tokens.json", byte: 707, sha: "c0284b582e14987fbd3d5a2cb2bd139084371ed9acbae488829a1c900833c680"),
        Pezzo(nome: "text_encoder-mlx-4bit/special_tokens_map.json", byte: 613, sha: "76862e765266b85aa9459767e33cbaf13970f327a0e88d1c65846c2ddd3a1ecd"),
        Pezzo(nome: "text_encoder-mlx-4bit/tokenizer_config.json", byte: 9_706, sha: "253153d0738ceb4c668d2eff957714dd2bea0b56de772a9fdccd96cbf517e6a0"),
        Pezzo(nome: "text_encoder-mlx-4bit/tokenizer.json", byte: 11_422_654, sha: "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
        Pezzo(nome: "tokenizer/added_tokens.json", byte: 707, sha: "c0284b582e14987fbd3d5a2cb2bd139084371ed9acbae488829a1c900833c680"),
        Pezzo(nome: "tokenizer/special_tokens_map.json", byte: 613, sha: "76862e765266b85aa9459767e33cbaf13970f327a0e88d1c65846c2ddd3a1ecd"),
        Pezzo(nome: "tokenizer/tokenizer_config.json", byte: 5_404, sha: "443bfa629eb16387a12edbf92a76f6a6f10b2af3b53d87ba1550adfcf45f7fa0"),
        Pezzo(nome: "tokenizer/chat_template.jinja", byte: 4_168, sha: "a55ee1b1660128b7098723e0abcd92caa0788061051c62d51cbe87d9cf1974d8"),
        Pezzo(nome: "tokenizer/tokenizer.json", byte: 11_422_654, sha: "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
        Pezzo(nome: "vae/diffusion_pytorch_model.safetensors", byte: 168_120_878, sha: "ca70d2202afe6415bdbcb8793ba8cd99fd159cfe6192381504d6c4d3036e0f04"),
        Pezzo(nome: "transformer-packed-mflux/diffusion_pytorch_model.safetensors", byte: 1_425_271_472, sha: "b21737bdf02690b7d662907781c4dc8b8bf22a2c98b823b1ca3336f48371a84f"),
        Pezzo(nome: "text_encoder-mlx-4bit/model.safetensors", byte: 2_263_022_529, sha: "e240c0bdc0ebb0681bf0da0f98d9719fd6ebe269a3633f81542c13e81345651d"),
    ]
    static let byteTotali: Int64 = pezzi.reduce(0) { $0 + $1.byte }

    /// Accanto agli altri modelli: fuori da Documents e, quando si scarica, fuori dal backup di iCloud. La pulizia la conosce per nome.
    static let nomeCartella = "bonsai-image-ternary-4B-mlx-2bit"
    static var cartella: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ModelloBase", isDirectory: true).appendingPathComponent(nomeCartella, isDirectory: true)
    }
    /// Tutti i file ci sono. Un file prende il suo nome vero solo dopo il controllo dell'impronta: se c'e' ed e' lungo giusto, e' buono.
    static var installato: Bool { installato(in: cartella) }
    static func installato(in c: URL) -> Bool { pezzi.allSatisfy { presente($0, in: c) } }

    static func presente(_ p: Pezzo, in c: URL = cartella) -> Bool { misura(c.appendingPathComponent(p.nome)) == p.byte }
    static func misura(_ u: URL) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1 }
    /// Dove si scrive finche' non e' controllato: "vae/.config.json.parte".
    static func provvisorio(_ p: Pezzo, in c: URL = cartella) -> URL {
        let u = c.appendingPathComponent(p.nome)
        return u.deletingLastPathComponent().appendingPathComponent("." + u.lastPathComponent + ".parte")
    }
    /// Quanto c'e' gia', contando anche i file a meta'.
    static func gia(in c: URL = cartella) -> Int64 {
        pezzi.reduce(0) { $0 + (presente($1, in: c) ? $1.byte : max(0, min($1.byte, misura(provvisorio($1, in: c))))) }
    }
    /// L'originale: vale quando il nostro progetto non risponde o quel file non ce l'ha.
    static func indirizzo(_ p: Pezzo) -> URL? { URL(string: "https://huggingface.co/\(repo)/resolve/\(revisione)/\(p.nome)") }

    /// Un file identico gia' controllato (il vocabolario c'e' due volte): si copia invece di riscaricarlo.
    static func gemello(_ p: Pezzo, in c: URL = cartella) -> URL? {
        pezzi.first { $0.nome != p.nome && $0.sha == p.sha && presente($0, in: c) }.map { c.appendingPathComponent($0.nome) }
    }

    /// Spazio libero che serve per finire, margine compreso.
    static func serve(gia: Int64) -> Int64 { max(0, byteTotali - gia) + margine }
    /// nil = c'e' posto, o il telefono non lo dice: allora si prova, e se si riempie ci si ferma li'.
    static func postoCheManca(gia: Int64, libero: Int64?) -> String? {
        guard let libero, libero < serve(gia: gia) else { return nil }
        return "Spazio insufficiente: servono \(gb(serve(gia: gia))) liberi e ce ne sono \(gb(libero)). Libera spazio e riprova."
    }
    /// Quello che si dice prima di scaricare.
    static func avviso(gia: Int64, libero: Int64?) -> String {
        "Da scaricare: \(gb(max(0, byteTotali - gia))), una volta sola e col Wi-Fi. Servono \(gb(serve(gia: gia))) liberi" + (libero.map { ", ne hai \(gb($0))." } ?? ".")
    }
    static func gb(_ b: Int64) -> String { String(format: "%.1f", Double(b) / 1e9).replacingOccurrences(of: ".", with: ",") + " GB" }
}

#if canImport(UIKit)
import Network
import SwiftUI

/// Scarica il modello di disegno, solo se tocchi il tasto. Stesse garanzie di BaseModel: riprende da dove si era fermato, guarda lo spazio
/// prima, controlla ogni impronta, niente rete cellulare senza permesso. Se manca il modello i video si fanno lo stesso, come prima.
@MainActor
final class ScaricoPittore: ObservableObject {
    static let shared = ScaricoPittore()
    typealias M = PittoreModello
    private static let chiaveVoluto = "modelloDisegnoVoluto", chiaveCellulare = "modelloDisegnoCellulare"

    @Published private(set) var fase: BaseModel.Fase = PittoreModello.installato ? .pronto : .manca
    @Published private(set) var fatti: Int64 = PittoreModello.gia()
    var attivo: Bool { [.cerco, .scarico, .controllo].contains(fase) }
    var progresso: Double { min(1, Double(fatti) / Double(M.byteTotali)) }

    private var lavoro: Task<Void, Never>?
    private var giro = 0

    // MARK: rete

    private var monitor: NWPathMonitor?
    private var aspettaRete = false
    /// Solo dopo il tasto: se si ferma per la rete riparte appena torna quella giusta, anche con l'app aperta.
    private func guardaRete() {
        guard monitor == nil else { return }
        let m = NWPathMonitor()
        m.pathUpdateHandler = { p in
            let ce = p.status == .satisfied, libera = ce && !p.isExpensive && !p.isConstrained
            Task { @MainActor in ScaricoPittore.shared.reteCambiata(ce, libera) }
        }
        m.start(queue: .main)
        monitor = m
    }
    private func reteCambiata(_ ce: Bool, _ libera: Bool) {
        let cellulare = UserDefaults.standard.bool(forKey: Self.chiaveCellulare)
        guard aspettaRete, !attivo, cellulare ? ce : libera, UserDefaults.standard.bool(forKey: Self.chiaveVoluto) else { return }
        avvia(ancheCellulare: cellulare)
    }

    // MARK: comandi

    /// Quando l'app torna davanti: riprende uno scaricamento gia' chiesto. Non comincia mai da solo.
    func riprendi() {
        if M.installato { fase = .pronto; return }
        if fase == .pronto { fatti = M.gia(); fase = .manca }     // qualcuno ha tolto i file
        guard UserDefaults.standard.bool(forKey: Self.chiaveVoluto), !attivo else { return }
        avvia(ancheCellulare: UserDefaults.standard.bool(forKey: Self.chiaveCellulare))
    }

    /// Il tasto "Scarica".
    func avvia(ancheCellulare: Bool) {
        guard !M.installato else { fatti = M.byteTotali; fase = .pronto; return }
        UserDefaults.standard.set(true, forKey: Self.chiaveVoluto)
        UserDefaults.standard.set(ancheCellulare, forKey: Self.chiaveCellulare)
        aspettaRete = false
        giro += 1
        let mio = giro, prima = lavoro
        prima?.cancel()
        fase = .cerco
        guardaRete()
        lavoro = Task { [weak self] in
            await prima?.value    // mai due che scrivono lo stesso file
            await self?.scarica(mio, ancheCellulare)
        }
    }

    func pausa() {
        UserDefaults.standard.set(false, forKey: Self.chiaveVoluto)
        aspettaRete = false
        giro += 1
        lavoro?.cancel()
        fase = M.installato ? .pronto : .pausa
    }

    /// Libera tutto, anche uno scaricamento a meta'. I video gia' fatti restano.
    func elimina() {
        pausa()
        let mio = giro, prima = lavoro
        lavoro = Task {
            await prima?.value
            guard mio == giro else { return }
            do { try FileManager.default.removeItem(at: M.cartella) } catch {
                if FileManager.default.fileExists(atPath: M.cartella.path) {
                    fatti = M.gia()
                    fase = .errore("Non riesco a eliminarlo: \(error.localizedDescription)")
                    return
                }
            }
            fatti = 0
            fase = .manca
            AppStore.diary("Modello di disegno: eliminato")
        }
    }

    // MARK: lavoro

    private func passa(_ mio: Int, _ f: BaseModel.Fase) { if mio == giro { fase = f } }
    /// Fermo per un motivo che solo tu puoi risolvere: non riprova da solo a ogni apertura.
    private func fermo(_ mio: Int, _ perche: String) {
        guard mio == giro else { return }
        UserDefaults.standard.set(false, forKey: Self.chiaveVoluto)
        fase = .errore(perche)
    }

    private func scarica(_ mio: Int, _ cellulare: Bool) async {
        guard mio == giro else { return }
        var cartella = M.cartella
        do {
            for d in Set(M.pezzi.map { cartella.appendingPathComponent($0.nome).deletingLastPathComponent() }) { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
            var v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? cartella.setResourceValues(v)
        } catch { fermo(mio, "Non riesco a scrivere sul telefono: controlla lo spazio libero."); return }
        fatti = M.gia()
        if let no = M.postoCheManca(gia: fatti, libero: BaseModel.spazioLibero()) { fermo(mio, no); return }
        AppStore.diary(String(format: "Modello di disegno: scarico (%.0f%% gia' fatto)", progresso * 100))
        let elenco = await Specchio.scarica(BaseModel.richiesta(cellulare))
        guard mio == giro else { return }
        SchermoAcceso.tieni("scarico")
        defer { SchermoAcceso.lascia("scarico") }

        for p in M.pezzi where !M.presente(p) {
            var falliti = 0, rovinati = 0
            let pezzi = Specchio.pezzi(elenco, byte: p.byte, sha: p.sha)
            var strade = Strade(nostra: pezzi != nil)
            while !M.presente(p) {
                guard mio == giro, !Task.isCancelled else { return }
                let prima = fatti
                do { try await scaricaPezzo(p, mio, cellulare, copia: rovinati == 0, nostra: strade.nostra, pezzi) } catch {
                    guard mio == giro, !Task.isCancelled else { return }
                    fatti = M.gia()
                    AppStore.diary("Modello di disegno: \(p.nome): \(BaseModel.nota(error))")
                    if let m = (error as? URLError)?.networkUnavailableReason, m == .expensive || m == .cellular || m == .constrained {
                        passa(mio, .attesa("Il telefono usa la rete cellulare (o il risparmio dati): aspetto il Wi-Fi per non consumare \(M.gb(M.byteTotali - fatti))."))
                        aspettaRete = true
                        return
                    }
                    if strade.cambia(error, avanzato: fatti > prima + 1_000_000) { continue }
                    if let e = error as? Trasferimento.Errore {
                        if e.definitivo { fermo(mio, e.localizedDescription); return }
                        if case .rovinato = e {
                            rovinati += 1
                            // sono GB: non si riscarica lo stesso file all'infinito
                            if rovinati >= 2 { fermo(mio, BaseModel.rovinatoDueVolte); return }
                        }
                    }
                    falliti = fatti > prima + 1_000_000 ? 1 : falliti + 1
                    if falliti >= 6 {
                        passa(mio, .errore("La rete non funziona. Quello gia' scaricato resta: riprendo appena torna, o quando tocchi Riprova."))
                        aspettaRete = true
                        return
                    }
                    passa(mio, .attesa("Rete interrotta: riprovo tra poco…"))
                    try? await Task.sleep(nanoseconds: UInt64(min(30, 2 << falliti)) * 1_000_000_000)
                }
            }
        }
        guard mio == giro else { return }
        // finito: se un giorno i file sparissero non si riscaricano 3,9 GB da soli, tanto meno con la rete cellulare
        UserDefaults.standard.set(false, forKey: Self.chiaveVoluto)
        UserDefaults.standard.set(false, forKey: Self.chiaveCellulare)
        fatti = M.byteTotali
        fase = .pronto
        AppStore.diary("Modello di disegno: pronto")
    }

    private func scaricaPezzo(_ p: M.Pezzo, _ mio: Int, _ cellulare: Bool, copia: Bool, nostra: Bool, _ pezzi: [Specchio.Pezzo]?) async throws {
        let parte = M.provvisorio(p), dest = M.cartella.appendingPathComponent(p.nome)
        if copia, let g = M.gemello(p) {
            try? FileManager.default.removeItem(at: parte)
            try? FileManager.default.copyItem(at: g, to: parte)
        }
        let gia = max(0, M.misura(parte)), altri = M.gia() - min(gia, p.byte)
        if gia != p.byte { passa(mio, .scarico) }
        try await BaseModel.scarico(parte, p.byte, p.sha, pezzi, M.indirizzo(p), cellulare).esegui(nostra: nostra, avanza: { n in
            Task { @MainActor in ScaricoPittore.shared.segna(mio, altri + n) }
        }, controllo: { await ScaricoPittore.shared.passa(mio, .controllo) })
        guard mio == giro, !Task.isCancelled else { throw CancellationError() }
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.moveItem(at: parte, to: dest) } catch { throw Trasferimento.Errore.disco(error.localizedDescription) }
    }

    private func segna(_ mio: Int, _ n: Int64) { if mio == giro, attivo { fatti = n } }
}
#endif
