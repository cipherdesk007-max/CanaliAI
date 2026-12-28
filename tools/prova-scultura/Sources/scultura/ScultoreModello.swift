import Foundation

/// I modelli che scolpiscono: da un'immagine ritagliata a un oggetto 3D. Circa 3 GB, dal nostro progetto (Specchio.swift) o, se non risponde, da Hugging Face.
/// Le due reti sono intercambiabili (stessi nomi, stesse misure: contati sulle intestazioni): TripoSplat, 20 calcoli a oggetto, o Idol Turbo, 5.
/// Qui c'e' cosa serve, dove sta e cosa manca (si prova senza telefono); chi scarica e' ScaricoScultore, sotto. Revisione fissa e SHA-256 di ogni file.
/// Licenze (testi interi in Resources/Licenze-disegno): DINOv3 e' di Meta con la sua licenza, uso commerciale permesso; Idol Apache 2.0; TripoSplat MIT; il VAE di FLUX.2 klein Apache 2.0.
enum ScultoreModello {
    struct Pezzo: Sendable, Equatable { let nome: String, repo: String, revisione: String, byte: Int64, sha: String }
    enum Scelta: String, CaseIterable, Sendable { case idolTurbo, tripoSplat }
    enum Ruolo: CaseIterable, Sendable { case occhi, lente, rete, correzioni, forma }

    static let chiaveScelta = "sculturaRete"
    static var scelta: Scelta { UserDefaults.standard.string(forKey: chiaveScelta).flatMap(Scelta.init) ?? .tripoSplat }   // e' quello visto girare: motore, cuore e ape belli da ogni lato. Idol Turbo si prova prima di metterlo qui
    /// Spazio che deve restare libero quando ha finito.
    static let margine: Int64 = 500 * 1_048_576

    private static let idol = ("Comfy-Org/Idol", "e907d8dca6c465735eaf4ce9b3a3c2c6401d5705"), turbo = ("speridlabs/idol-turbo", "45cdd41f1f4d6d70496daa7d619f57ad79307a37"), tripo = ("VAST-AI/TripoSplat", "56a96e603204ec410c4da60c13ea4fa09a2169a9")
    private static func pezzo(_ r: (String, String), _ nome: String, _ byte: Int64, _ sha: String) -> Pezzo { Pezzo(nome: nome, repo: r.0, revisione: r.1, byte: byte, sha: sha) }

    /// Il VAE e' lo stesso file del Pittore, che ne usa l'altra meta': se c'e' gia' non si scarica.
    static let lente = Pezzo(nome: "vae/diffusion_pytorch_model.safetensors", repo: PittoreModello.repo, revisione: PittoreModello.revisione, byte: 168_120_878, sha: "ca70d2202afe6415bdbcb8793ba8cd99fd159cfe6192381504d6c4d3036e0f04")

    static func pezzo(_ r: Ruolo, _ s: Scelta = scelta) -> Pezzo? {
        switch (r, s) {
        case (.lente, _): lente
        case (.occhi, .idolTurbo): pezzo(idol, "clip_vision/dino_v3_vit_h_bf16.safetensors", 1_681_247_696, "a29ef35101a16966972a0d50732a6f3a608ff7cfffb2afa9bbe9007cb842cc53")
        case (.occhi, .tripoSplat): pezzo(tripo, "clip_vision/dino_v3_vit_h.safetensors", 1_681_247_696, "a29ef35101a16966972a0d50732a6f3a608ff7cfffb2afa9bbe9007cb842cc53")
        case (.rete, .idolTurbo): pezzo(idol, "diffusion_models/idol_fp16.safetensors", 741_106_994, "9abf6a99fc6bdad701901b12de8fe1b256f02cae4948f7489d25d86b11b52a93")
        case (.rete, .tripoSplat): pezzo(tripo, "diffusion_models/triposplat_fp16.safetensors", 741_106_994, "c870b97ac1d6bc9177608a5ec625e19ef9f3c5019aa68f64b0fb7803abcd6d20")
        case (.correzioni, .idolTurbo): pezzo(turbo, "idol_turbo_lora.safetensors", 117_484_528, "2e4b089211c5d79354f8b67d512f9b436248ac072cea171f56d393a248f7bf66")
        case (.correzioni, .tripoSplat): nil
        case (.forma, .idolTurbo): pezzo(idol, "vae/idol_decoder_fp16.safetensors", 576_148_442, "6a146a1e6b2653f74422f7ea835eb8715c547c7de8fc4545051f15c247ae54a9")
        case (.forma, .tripoSplat): pezzo(tripo, "vae/triposplat_vae_decoder_fp16.safetensors", 576_148_442, "ed0d0c3d43b599e326845d0ec70f3cf77be9a55e2d97627ac3b34d2830763cc8")
        }
    }
    /// Quello che deve stare nella nostra cartella: i piccoli prima, cosi' se manca la rete o lo spazio ce ne si accorge subito.
    static var pezzi: [Pezzo] { elenco(scelta, conLente: !lenteDelPittore) }
    static func elenco(_ s: Scelta, conLente: Bool) -> [Pezzo] { Ruolo.allCases.filter { conLente || $0 != .lente }.compactMap { pezzo($0, s) }.sorted { $0.byte < $1.byte } }
    private static var lenteDelPittore: Bool { misura(PittoreModello.cartella.appendingPathComponent(lente.nome)) == lente.byte }
    static var byteTotali: Int64 { pezzi.reduce(0) { $0 + $1.byte } }

    /// Accanto agli altri modelli: fuori da Documents e, quando si scarica, fuori dal backup di iCloud. La pulizia la conosce per nome.
    static let nomeCartella = "scultore-3d"
    static var cartella: URL { PittoreModello.cartella.deletingLastPathComponent().appendingPathComponent(nomeCartella, isDirectory: true) }

    /// Tutti i file ci sono. Un file prende il suo nome vero solo dopo il controllo dell'impronta: se c'e' ed e' lungo giusto, e' buono.
    static var installato: Bool { installato(in: cartella) }
    static func installato(in c: URL) -> Bool { pezzi.allSatisfy { presente($0, in: c) } }
    /// Da dove si legge: chiamare solo se `installato`.
    static func file(_ r: Ruolo) -> URL { r == .lente && lenteDelPittore ? PittoreModello.cartella.appendingPathComponent(lente.nome) : pezzo(r).map { p in dove(p) ?? cartella.appendingPathComponent(p.nome) } ?? cartella }

    /// Tutti i pezzi delle due reti, ognuno col suo nome.
    static var tutti: [Pezzo] { Scelta.allCases.flatMap { elenco($0, conLente: true) }.reduce(into: []) { a, p in if !a.contains(where: { $0.nome == p.nome }) { a.append(p) } } }
    /// I nomi sotto cui puo' stare questo pezzo, il suo per primo: gli occhi sono lo stesso file per le due reti, con due nomi. Si usa quello che c'e', senza riscaricarlo ne' copiarlo.
    private static func nomi(_ p: Pezzo) -> [String] { [p.nome] + tutti.filter { $0.sha == p.sha && $0.nome != p.nome }.map(\.nome) }
    /// nil = non c'e'.
    static func dove(_ p: Pezzo, in c: URL = cartella) -> URL? { nomi(p).lazy.map { c.appendingPathComponent($0) }.first { misura($0) == p.byte } }
    static func presente(_ p: Pezzo, in c: URL = cartella) -> Bool { dove(p, in: c) != nil }
    /// Quello che resta della rete non scelta, anche a meta': fino a 1,4 GB (coi doppioni 3). La pulizia lo toglie. I percorsi partono da questa cartella.
    static func avanzi(in c: URL = cartella) -> [String] {
        let servono = Set(pezzi.flatMap { p in [(dove(p, in: c) ?? c.appendingPathComponent(p.nome)).path, provvisorio(p, in: c).path] })
        return tutti.filter { $0 != lente }.flatMap { p -> [(String, URL)] in
            let u = c.appendingPathComponent(p.nome), m = aMeta(p.nome, in: c)
            return [(p.nome, u), ((p.nome as NSString).deletingLastPathComponent + "/" + m.lastPathComponent, m)]
        }.filter { misura($0.1) >= 0 && !servono.contains($0.1.path) }.map { $0.0.hasPrefix("/") ? String($0.0.dropFirst()) : $0.0 }
    }
    /// Quanto occupano gli avanzi, e quanto tutta la cartella: e' quello che si libera eliminando.
    static func byteAvanzi(in c: URL = cartella) -> Int64 { avanzi(in: c).reduce(0) { $0 + max(0, misura(c.appendingPathComponent($1))) } }
    static func suDisco(in c: URL = cartella) -> Int64 { tutti.flatMap { [c.appendingPathComponent($0.nome), aMeta($0.nome, in: c)] }.reduce(0) { $0 + max(0, misura($1)) } }
    static func misura(_ u: URL) -> Int64 { PittoreModello.misura(u) }
    /// Dove si scrive finche' non e' controllato: "vae/.nome.parte".
    static func provvisorio(_ p: Pezzo, in c: URL = cartella) -> URL {
        // cominciato sotto l'altro nome: si continua quello
        nomi(p).lazy.map { aMeta($0, in: c) }.first { misura($0) > 0 } ?? aMeta(p.nome, in: c)
    }
    private static func aMeta(_ nome: String, in c: URL) -> URL {
        let u = c.appendingPathComponent(nome)
        return u.deletingLastPathComponent().appendingPathComponent("." + u.lastPathComponent + ".parte")
    }
    /// Quanto c'e' gia', contando anche i file a meta'.
    static func gia(in c: URL = cartella) -> Int64 { pezzi.reduce(0) { $0 + (presente($1, in: c) ? $1.byte : max(0, min($1.byte, misura(provvisorio($1, in: c))))) } }
    /// L'originale: vale quando il nostro progetto non risponde o quel file non ce l'ha.
    static func indirizzo(_ p: Pezzo) -> URL? { URL(string: "https://huggingface.co/\(p.repo)/resolve/\(p.revisione)/\(p.nome)") }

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
    static func gb(_ b: Int64) -> String { PittoreModello.gb(b) }
}

#if canImport(UIKit)
import Network
import SwiftUI

/// Scarica i modelli che scolpiscono, solo se tocchi il tasto. Fa come ScaricoPittore: riprende da dove si era fermato, guarda lo spazio prima,
/// controlla ogni impronta, niente rete cellulare senza permesso. Se mancano i video si fanno lo stesso, coi disegni.
@MainActor
final class ScaricoScultore: ObservableObject {
    static let shared = ScaricoScultore()
    typealias M = ScultoreModello
    private static let chiaveVoluto = "modelloSculturaVoluto", chiaveCellulare = "modelloSculturaCellulare"

    @Published private(set) var fase: BaseModel.Fase = ScultoreModello.installato ? .pronto : .manca
    @Published private(set) var fatti: Int64 = ScultoreModello.gia()
    /// Tutto quello che c'e' nella cartella, anche della rete non scelta.
    var suDisco: Int64 { attivo ? fatti : max(fatti, M.suDisco()) }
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
            Task { @MainActor in ScaricoScultore.shared.reteCambiata(ce, libera) }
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
            AppStore.diary("Modello che scolpisce: eliminato")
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
        AppStore.diary(String(format: "Modello che scolpisce: scarico (%.0f%% gia' fatto)", progresso * 100))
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
                do { try await scaricaPezzo(p, mio, cellulare, nostra: strade.nostra, pezzi) } catch {
                    guard mio == giro, !Task.isCancelled else { return }
                    fatti = M.gia()
                    AppStore.diary("Modello che scolpisce: \(p.nome): \(BaseModel.nota(error))")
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
        // finito: se un giorno i file sparissero non si riscaricano 3 GB da soli, tanto meno con la rete cellulare
        UserDefaults.standard.set(false, forKey: Self.chiaveVoluto)
        UserDefaults.standard.set(false, forKey: Self.chiaveCellulare)
        fatti = M.byteTotali
        fase = M.installato ? .pronto : .manca
        AppStore.diary("Modello che scolpisce: pronto")
    }

    private func scaricaPezzo(_ p: M.Pezzo, _ mio: Int, _ cellulare: Bool, nostra: Bool, _ pezzi: [Specchio.Pezzo]?) async throws {
        let parte = M.provvisorio(p), dest = M.cartella.appendingPathComponent(p.nome)
        let gia = max(0, M.misura(parte)), altri = M.gia() - min(gia, p.byte)
        if gia != p.byte { passa(mio, .scarico) }
        try await BaseModel.scarico(parte, p.byte, p.sha, pezzi, M.indirizzo(p), cellulare).esegui(nostra: nostra, avanza: { n in
            Task { @MainActor in ScaricoScultore.shared.segna(mio, altri + n) }
        }, controllo: { await ScaricoScultore.shared.passa(mio, .controllo) })
        guard mio == giro, !Task.isCancelled else { throw CancellationError() }
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.moveItem(at: parte, to: dest) } catch { throw Trasferimento.Errore.disco(error.localizedDescription) }
    }

    private func segna(_ mio: Int, _ n: Int64) { if mio == giro, attivo { fatti = n } }
}
#endif
