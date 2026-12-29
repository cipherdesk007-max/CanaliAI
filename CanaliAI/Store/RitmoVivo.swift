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
    /// Quanto e' costato mettere i posti dietro alle figure.
    static func posti(da inizio: Date, disegnati: Int) { let s = Date().timeIntervalSince(inizio); con { $0.diario.posti(s, disegnati: disegnati) }; segna(); salva() }
    static func caricato() { con { $0.diario.caricato() } }

    /// Perche' un lavoro lungo e' fermo adesso, da mostrare; nil = nessuna attesa.
    static var attesa: String? { con { $0.attesa } }
    /// Il telefono non ce la fa adesso? La batteria e' quella letta per ultima.
    static var impedimento: String? {
        if Livelli.calore == .critico { return "Telefono molto caldo: aspetto che si raffreddi e riprendo da sola" }
        let (b, c) = con { ($0.batteria, $0.inCarica) }
        return Riserva.bassa(b, inCarica: c) ? Riserva.frase(b) : nil
    }
    /// Prima di ogni pezzo di lavoro lungo: a calore critico, o sotto il 20% senza carica, si aspetta; appena si puo' si riprende da soli.
    static func pronto() async throws {
        await leggiBatteria()
        guard let perche = impedimento else { return }
        AppStore.diary(perche)
        con { $0.attesa = perche }
        defer { con { $0.attesa = nil } }
        let s = try await Raffreddamento.aspetta(critico: { impedimento != nil }) { s in
            try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
            await leggiBatteria()
            segna()
            con { $0.attesa = impedimento }
        }
        con { $0.diario.riposato(s) }
        AppStore.diary("Telefono a posto: riprendo")
    }

    // MARK: rendering

    /// Dopo ogni fotogramma: quanto riposare (secondi), dato quanto e' durato.
    static func fotogramma(_ secondi: Double) -> Double {
        con {
            $0.ritmo.lavorato(secondi, Date())
            let r = passo(&$0, lungo: true).respiro(fotogramma: secondi)
            $0.diario.rendering(secondi)
            $0.diario.riposato(r)
            return r
        }
    }

    // MARK: diario

    static func segna() { let c = Livelli.calore; con { $0.diario.segna(calore: c, batteria: $0.batteria, inCarica: $0.inCarica, ora: Date()) } }
    @MainActor static func apri(_ id: UUID, lungo: Bool = false) {
        leggiBatteria()
        let c = Livelli.calore
        con { $0.diario.apri(id, lungo: lungo, calore: c, batteria: $0.batteria, inCarica: $0.inCarica, ora: Date()) }
        salva()
    }
    @MainActor static func chiudi(riuscito: Bool, nuovo: UUID? = nil, scritto: Bool = false, girato: Bool = false) {
        leggiBatteria()
        segna()
        con { $0.diario.chiudi(ora: Date(), riuscito: riuscito, nuovo: nuovo, scritto: scritto, girato: girato) }
        salva()
    }
    static var diario: DiarioCalore { con { $0.diario } }
}
