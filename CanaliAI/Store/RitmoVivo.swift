import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Il ritmo e il diario del telefono vero: qui si leggono calore, batteria e orologio, la logica sta in Ritmo.swift e DiarioCalore.swift.
/// Si usa da qualsiasi thread (motore, rendering, schermate).
enum RitmoVivo {
    private struct Stato {
        var ritmo = Ritmo()
        var diario = DiarioCalore()
        var batteria: Double?
        var inCarica = false
        var ultimaRisposta = 0.0
        /// perche' un lavoro lungo e' fermo; nil = nessuno aspetta
        var attesa: String?
        /// l'attesa prima dei lavori pesanti, e quello che ha deciso la persona
        var fresco = AttesaFresco()
        /// "Vai avanti adesso" con la batteria bassa: vale finche' non si ricarica
        var senzaCarica = false
        /// "Ferma" premuto mentre si aspettava
        var fermataAlle: Date?
        /// quando e' cominciato un video nuovo, per il consiglio sul caricatore
        var cominciato: (quando: Date, daSolo: Bool)?
    }
    private static let lucchetto = NSLock()
    private static var file: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("diario-calore.json") }
    nonisolated(unsafe) private static var stato: Stato = {
        var s = Stato()
        if let d = try? Data(contentsOf: file), let v = try? JSONDecoder().decode(DiarioCalore.self, from: d) { s.diario = v; s.diario.riapre() }
        return s
    }()
    private static func con<T>(_ f: (inout Stato) -> T) -> T { lucchetto.lock(); defer { lucchetto.unlock() }; return f(&stato) }
    private static func salva() {
        let d = con { $0.diario }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(d).write(to: file, options: .atomic)
    }

    /// Batteria: la legge solo il thread principale (PerformanceCenter la aggiorna).
    @MainActor static func leggiBatteria() {
        #if os(iOS)
        let d = UIDevice.current
        if !d.isBatteryMonitoringEnabled { d.isBatteryMonitoringEnabled = true }
        let l = d.batteryLevel >= 0 ? Double(d.batteryLevel) : nil, c = d.batteryState == .charging || d.batteryState == .full
        con { $0.batteria = l; $0.inCarica = c }
        #endif
    }

    private static func passo(_ s: inout Stato, lungo: Bool) -> Ritmo.Passo {
        s.ritmo.aggiorna(.init(ora: Date(), calore: Livelli.calore, modo: Livelli.modo, inCarica: s.inCarica,
                               risparmio: ProcessInfo.processInfo.isLowPowerModeEnabled, lungo: lungo))
    }
    /// Come andare adesso, per chi sta chiedendo (un video o la chat).
    static var passo: Ritmo.Passo { con { passo(&$0, lungo: PassoAI.lungo) } }
    /// Frase per le schermate; nil = si va liberi.
    static var frase: String? { let p = con { $0.ritmo.passo }; return p == .libero ? nil : p.nome }

    // MARK: AI

    /// Prima di una domanda di un lavoro lungo, e prima di prendere il turno: cosi' la chat passa davanti.
    static func riposa() async throws {
        guard PassoAI.lungo else { return }
        try await pronto()
        let s = con { x -> Double in let r = passo(&x, lungo: true).riposo(dopo: x.ultimaRisposta); x.ultimaRisposta = 0; return r }
        guard s >= 0.1 else { return }
        try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
        con { $0.diario.riposato(s) }
    }
    static func risposta(_ m: MisuraRisposta, modello: String) {
        let lavoro = max(0, m.secondiLettura + m.secondiScrittura - (m.secondiRiposo ?? 0))
        con {
            $0.ritmo.lavorato(lavoro, Date())
            $0.ultimaRisposta = lavoro
            if PassoAI.lungo { $0.diario.risposta(m, modello: modello, semplice: PassoAI.semplice) }
        }
        segna()
        salva()
    }
    /// Lavoro del chip senza il dettaglio dei token (modelli importati, foto, prove). `modello`: ha risposto a una domanda, e nel diario va contata.
    static func lavorato(da inizio: Date, modello: String? = nil) {
        let s = max(0, Date().timeIntervalSince(inizio))
        con {
            $0.ritmo.lavorato(s, Date())
            $0.ultimaRisposta = s
            if PassoAI.lungo, let modello { $0.diario.risposta(secondi: s, modello: modello) }
        }
        if modello != nil { segna(); salva() }
    }
    // MARK: i disegni, per il rapporto
    static func disegnato(_ quanti: Int = 1) { con { $0.diario.disegnato(quanti) }; salva() }
    static func saltato(_ perche: String) { con { $0.diario.saltato(perche) }; salva() }
    static func disegno(secondi s: Double) { con { $0.diario.disegno(secondi: s) } }
    static func montato(_ id: UUID, telefono: Int, mac: Int) { con { $0.diario.montato(id, telefono: telefono, mac: mac) }; salva() }

    /// Quanto e' costato mettere i posti dietro alle figure.
    static func posti(da inizio: Date, disegnati: Int) { let s = Date().timeIntervalSince(inizio); con { $0.diario.posti(s, disegnati: disegnati) }; segna(); salva() }
    static func caricato() { con { $0.diario.caricato() } }

    /// Perche' un lavoro lungo e' fermo adesso, da mostrare; nil = nessuna attesa.
    static var attesa: String? { con { $0.attesa } }
    /// Il telefono non ce la fa adesso? La batteria e' quella letta per ultima.
    static var impedimento: String? {
        if Livelli.calore == .critico { return "Telefono molto caldo: aspetto che si raffreddi e riprendo da sola" }
        return con { s in
            guard Riserva.bassa(s.batteria, inCarica: s.inCarica) else { s.senzaCarica = false; return nil }
            return s.senzaCarica ? nil : Riserva.frase(s.batteria)
        }
    }
    /// Prima di ogni pezzo di lavoro lungo: a calore critico, o sotto il 20% senza carica, si aspetta; appena si puo' si riprende da soli.
    static func pronto() async throws {
        try await aspetta { _ in impedimento }
    }

    /// Prima di ogni pezzo pesante (un disegno, il 3D, il giro del video): come `pronto`, e se e' caldo si aspetta che scenda. `dove`: a che punto e', da mostrare.
    /// Non aspetta per sempre (AttesaFresco.massimo), si puo' fermare, e "Vai avanti adesso" la chiude.
    static func fresco(_ dove: String? = nil) async throws {
        try await aspetta { s in
            // prima di `con`: il lucchetto e' uno solo
            let no = impedimento, c = Livelli.calore, massima = Livelli.modo == .massima
            return con { x in
                let f = x.fresco.guarda(c, s, massima: massima)
                return c != .critico && no != nil ? no : AttesaFresco.frase(f, attesi: x.fresco.attesi, dove: dove)
            }
        }
    }
    /// Lo stesso, senza aspettare: c'e' da fermarsi prima del prossimo pezzo pesante?
    static var daFermare: Bool { impedimento != nil || scotta }
    static var scotta: Bool { let c = Livelli.calore, m = Livelli.modo == .massima; return con { $0.fresco.scotta(c, massima: m) } }
    /// Ancora caldo dopo un'attesa lunga: solo il protagonista e le figure piu' usate, il resto si salta e si dice.
    static var soloIlMeglio: Bool { let c = Livelli.calore; return con { $0.fresco.soloIlMeglio(c) } }

    /// `perche`: riceve i secondi appena aspettati; nil = si riparte.
    private static func aspetta(_ perche: (Double) -> String?) async throws {
        await leggiBatteria()
        guard var ora = perche(0) else { return }
        let inizio = Date()
        AppStore.diary(ora)
        con { $0.attesa = ora }
        defer { con { $0.attesa = nil }; salva() }
        var aspetto = true
        _ = try await Raffreddamento.aspetta(ogni: 2, critico: { aspetto }) { s in
            try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
            if fermata(da: inizio) { throw CancellationError() }
            await leggiBatteria()
            segna()
            let p = perche(s)
            con { $0.diario.riposato(s); if !ora.hasPrefix("Batteria") { $0.diario.atteso(s) } }
            aspetto = p != nil
            ora = p ?? ora
            con { $0.attesa = p }
        }
        AppStore.diary(soloIlMeglio ? "Telefono ancora caldo dopo una lunga attesa: vado piano e faccio solo le cose piu' importanti" : "Riprendo")
    }
    /// "Vai avanti adesso": mai a calore critico.
    static func vaiAvanti() {
        let c = Livelli.calore
        guard c != .critico else { return }
        con { $0.fresco.vaiAvanti(c); if Riserva.bassa($0.batteria, inCarica: $0.inCarica) { $0.senzaCarica = true } }
        AppStore.diary("Vai avanti adesso: riprendo anche se il telefono e' \(c.nome)")
    }
    static var puoAndareAvanti: Bool { attesa != nil && Livelli.calore != .critico }
    /// Un lavoro nuovo chiesto a mano ("Rifallo"): quello che si era deciso prima non vale piu'.
    static func ricomincia() { con { $0.fresco = AttesaFresco() } }
    static func fermata(da t: Date) -> Bool { con { $0.fermataAlle }.map { $0 >= t } == true }
    /// "Ferma" mentre si aspetta: chi aspetta smette come se il lavoro fosse stato annullato.
    static func fermaAttesa() { con { $0.fermataAlle = Date() } }
    /// Un respiro fra due pezzi pesanti, in proporzione a quanto e' durato quello appena fatto. Torna i secondi riposati.
    @discardableResult static func fiato(dopo secondi: Double) async throws -> Double {
        let c = Livelli.calore, m = Livelli.modo
        let r = con { passo(&$0, lungo: true).pesante(c, m).fiato(dopo: secondi) }
        guard r >= 0.1 else { return 0 }
        try await Task.sleep(nanoseconds: UInt64(r * 1_000_000_000))
        segna()
        con { $0.diario.riposato(r) }
        return r
    }
    /// Il consiglio sul caricatore, solo nei primi secondi di un video nuovo.
    static func consiglio(colMac: Bool) -> String? {
        con { s in s.cominciato.flatMap { Date().timeIntervalSince($0.quando) < 45 ? Riserva.consiglio(s.batteria, inCarica: s.inCarica, colMac: colMac, daSolo: $0.daSolo) : nil } }
    }

    // MARK: rendering

    /// Dopo ogni fotogramma: quanto riposare (secondi), dato quanto e' durato.
    static func fotogramma(_ secondi: Double) -> Double {
        con {
            $0.ritmo.lavorato(secondi, Date())
            let r = passo(&$0, lungo: true).pesante(Livelli.calore, Livelli.modo).respiro(fotogramma: secondi)
            $0.diario.rendering(secondi)
            $0.diario.riposato(r)
            return r
        }
    }

    // MARK: diario

    static func segna() { let c = Livelli.calore; con { $0.diario.segna(calore: c, batteria: $0.batteria, inCarica: $0.inCarica, ora: Date()) } }
    /// `daSolo`: nessuno sta guardando (pilota automatico).
    @MainActor static func apri(_ id: UUID, lungo: Bool = false, daSolo: Bool = false) {
        leggiBatteria()
        con { s in
            // quello che si era deciso per il video di prima non vale per questo
            s.fresco = AttesaFresco(); s.senzaCarica = false
            if !s.diario.video.contains(where: { $0.id == id }) { s.cominciato = (Date(), daSolo) }
        }
        let c = Livelli.calore
        con { $0.diario.apri(id, lungo: lungo, calore: c, batteria: $0.batteria, inCarica: $0.inCarica, ora: Date()) }
        salva()
    }
    @MainActor static func chiudi(riuscito: Bool, nuovo: UUID? = nil, scritto: Bool = false, girato: Bool = false, perche: String? = nil) {
        leggiBatteria()
        segna()
        con { $0.diario.chiudi(ora: Date(), riuscito: riuscito, nuovo: nuovo, scritto: scritto, girato: girato, perche: perche) }
        salva()
    }
    static var diario: DiarioCalore { con { $0.diario } }
}
