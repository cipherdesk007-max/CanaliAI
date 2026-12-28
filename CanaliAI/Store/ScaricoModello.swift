import Foundation

/// Un file di un modello che si scarica: revisione fissa e impronta SHA-256, anche dei piccoli. Se non dice da dove viene e' del modello che disegna.
struct PezzoModello: Sendable, Equatable { let nome: String; var repo = PittoreModello.repo, revisione = PittoreModello.revisione; let byte: Int64, sha: String }

/// Un modello che si scarica solo se lo chiedi: quello che disegna (PittoreModello) e quelli che scolpiscono (ScultoreModello). Loro dicono cosa serve;
/// qui c'e' cosa manca, quanto posto ci vuole (si prova senza telefono) e chi scarica, sotto.
protocol ModelloDaScaricare {
    static var pezzi: [PezzoModello] { get }
    static var cartella: URL { get }
    /// Il file buono. nil = non c'e'.
    static func dove(_ p: PezzoModello, in c: URL) -> URL?
    /// Dove si scrive finche' non e' controllato.
    static func provvisorio(_ p: PezzoModello, in c: URL) -> URL
    /// Un file identico gia' controllato, da copiare invece di riscaricare.
    static func gemello(_ p: PezzoModello, in c: URL) -> URL?
    /// Quanto occupa tutta la cartella e quanto, di quello, non serve piu'. 0 = non c'e' niente oltre ai pezzi.
    static func suDisco(in c: URL) -> Int64
    static func byteAvanzi(in c: URL) -> Int64
}

extension ModelloDaScaricare {
    typealias Pezzo = PezzoModello
    /// Spazio che deve restare libero quando ha finito.
    static var margine: Int64 { 500 * 1_048_576 }
    static var byteTotali: Int64 { pezzi.reduce(0) { $0 + $1.byte } }

    /// Tutti i file ci sono. Un file prende il suo nome vero solo dopo il controllo dell'impronta: se c'e' ed e' lungo giusto, e' buono.
    static var installato: Bool { installato(in: cartella) }
    static func installato(in c: URL) -> Bool { pezzi.allSatisfy { presente($0, in: c) } }
    static func presente(_ p: Pezzo, in c: URL = cartella) -> Bool { dove(p, in: c) != nil }
    static func misura(_ u: URL) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1 }

    static func dove(_ p: Pezzo, in c: URL) -> URL? { let u = c.appendingPathComponent(p.nome); return misura(u) == p.byte ? u : nil }
    static func provvisorio(_ p: Pezzo, in c: URL) -> URL { aMeta(p.nome, in: c) }
    static func gemello(_ p: Pezzo, in c: URL) -> URL? { nil }
    static func suDisco(in c: URL) -> Int64 { 0 }
    static func byteAvanzi(in c: URL) -> Int64 { 0 }
    /// "vae/config.json" -> "vae/.config.json.parte".
    static func aMeta(_ nome: String, in c: URL) -> URL {
        let u = c.appendingPathComponent(nome)
        return u.deletingLastPathComponent().appendingPathComponent("." + u.lastPathComponent + ".parte")
    }
    /// Quanto c'e' gia', contando anche i file a meta'.
    static func gia(in c: URL = cartella) -> Int64 {
        pezzi.reduce(0) { $0 + (presente($1, in: c) ? $1.byte : max(0, min($1.byte, misura(provvisorio($1, in: c))))) }
    }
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
    static func gb(_ b: Int64) -> String { String(format: "%.1f", Double(b) / 1e9).replacingOccurrences(of: ".", with: ",") + " GB" }
}

#if canImport(UIKit)
import Network
import SwiftUI

/// Scarica uno di quei modelli, solo se tocchi il tasto (ScaricoPittore.shared, ScaricoScultore.shared). Stesse garanzie di BaseModel: riprende da dove si era
/// fermato, guarda lo spazio prima, controlla ogni impronta, niente rete cellulare senza permesso. Se manca i video si fanno lo stesso, piu' semplici.
@MainActor
final class ScaricoModello: ObservableObject {
    let M: any ModelloDaScaricare.Type
    /// Come si chiama nel diario e in Impostazioni.
    let nome: String
    private let chiaveVoluto: String, chiaveCellulare: String

    init(_ m: any ModelloDaScaricare.Type, nome: String, chiave: String) {
        M = m; self.nome = nome; chiaveVoluto = chiave + "Voluto"; chiaveCellulare = chiave + "Cellulare"
        fase = m.installato ? .pronto : .manca
        fatti = m.gia()
    }

    @Published private(set) var fase: BaseModel.Fase
    @Published private(set) var fatti: Int64
    /// Quello che si libera eliminando: anche i file della rete 3D non scelta.
    var suDisco: Int64 { attivo ? fatti : max(fatti, M.suDisco(in: M.cartella)) }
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
        m.pathUpdateHandler = { [weak self] p in
            let ce = p.status == .satisfied, libera = ce && !p.isExpensive && !p.isConstrained
            Task { @MainActor in self?.reteCambiata(ce, libera) }
        }
        m.start(queue: .main)
        monitor = m
    }
    private func reteCambiata(_ ce: Bool, _ libera: Bool) {
        let cellulare = UserDefaults.standard.bool(forKey: chiaveCellulare)
        guard aspettaRete, !attivo, cellulare ? ce : libera, UserDefaults.standard.bool(forKey: chiaveVoluto) else { return }
        avvia(ancheCellulare: cellulare)
    }

    // MARK: comandi

    /// Quando l'app torna davanti: riprende uno scaricamento gia' chiesto. Non comincia mai da solo.
    func riprendi() {
        if M.installato { fase = .pronto; return }
        if fase == .pronto { fatti = M.gia(); fase = .manca }     // qualcuno ha tolto i file
        guard UserDefaults.standard.bool(forKey: chiaveVoluto), !attivo else { return }
        avvia(ancheCellulare: UserDefaults.standard.bool(forKey: chiaveCellulare))
    }

    /// Il tasto "Scarica".
    func avvia(ancheCellulare: Bool) {
        guard !M.installato else { fatti = M.byteTotali; fase = .pronto; return }
        UserDefaults.standard.set(true, forKey: chiaveVoluto)
        UserDefaults.standard.set(ancheCellulare, forKey: chiaveCellulare)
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
        UserDefaults.standard.set(false, forKey: chiaveVoluto)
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
            AppStore.diary(nome + ": eliminato")
        }
    }

    // MARK: lavoro

    private func passa(_ mio: Int, _ f: BaseModel.Fase) { if mio == giro { fase = f } }
    /// Fermo per un motivo che solo tu puoi risolvere: non riprova da solo a ogni apertura.
    private func fermo(_ mio: Int, _ perche: String) {
        guard mio == giro else { return }
        UserDefaults.standard.set(false, forKey: chiaveVoluto)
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
        AppStore.diary(String(format: "\(nome): scarico (%.0f%% gia' fatto)", progresso * 100))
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
                    AppStore.diary("\(nome): \(p.nome): \(BaseModel.nota(error))")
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
        // finito: se un giorno i file sparissero non si riscaricano 3 o 4 GB da soli, tanto meno con la rete cellulare
        UserDefaults.standard.set(false, forKey: chiaveVoluto)
        UserDefaults.standard.set(false, forKey: chiaveCellulare)
        fatti = M.byteTotali
        fase = M.installato ? .pronto : .manca
        AppStore.diary(nome + ": pronto")
    }

    private func scaricaPezzo(_ p: PezzoModello, _ mio: Int, _ cellulare: Bool, copia: Bool, nostra: Bool, _ pezzi: [Specchio.Pezzo]?) async throws {
        let parte = M.provvisorio(p, in: M.cartella), dest = M.cartella.appendingPathComponent(p.nome)
        if copia, let g = M.gemello(p, in: M.cartella) {
            try? FileManager.default.removeItem(at: parte)
            try? FileManager.default.copyItem(at: g, to: parte)
        }
        let gia = max(0, M.misura(parte)), altri = M.gia() - min(gia, p.byte)
        if gia != p.byte { passa(mio, .scarico) }
        try await BaseModel.scarico(parte, p.byte, p.sha, pezzi, M.indirizzo(p), cellulare).esegui(nostra: nostra, avanza: { [weak self] n in
            Task { @MainActor in self?.segna(mio, altri + n) }
        }, controllo: { [weak self] in await self?.passa(mio, .controllo) })
        guard mio == giro, !Task.isCancelled else { throw CancellationError() }
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.moveItem(at: parte, to: dest) } catch { throw Trasferimento.Errore.disco(error.localizedDescription) }
    }

    private func segna(_ mio: Int, _ n: Int64) { if mio == giro, attivo { fatti = n } }
}
#endif
