import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// iOS vieta di usare la GPU quando l'app non e' davanti (schermo bloccato, altra app): il comando fallisce con
/// "Insufficient Permission (to submit GPU work from background)". Qui si sa se l'app e' davanti e si puo' aspettare che torni.
enum PrimoPiano {
    /// La risposta si e' fermata perche' l'app non e' piu' davanti: si rifa' quando torna.
    struct AppDietro: LocalizedError {
        var errorDescription: String? { "l'app non era in primo piano: tienila aperta e con lo schermo acceso" }
    }

    /// La prova dice si' e i lavori no: si smette di insistere.
    struct Negata: LocalizedError {
        var errorDescription: String? { "iOS non lascia usare la scheda grafica a YT Manager AI. Chiudi e riapri l'app, poi riprova." }
    }

    private struct Tutto { var permesso = PermessoGPU(); var finestraPronta = false; var viva = false; var aspettano = 0 }
    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var tutto = Tutto()
    private static func con<T>(_ f: (inout Tutto) -> T) -> T { lucchetto.withLock { f(&tutto) } }
    /// La prova vera della scheda grafica (Render/SondaGPU.swift). nil = non c'e': da dietro vale sempre no.
    nonisolated(unsafe) static var sonda: (@Sendable (PermessoGPU.Uso) async -> Bool)?

    static var davanti: Bool { con { $0.permesso.davanti } }
    /// Quante volte l'app e' uscita dal primo piano (o iOS ha rifiutato la GPU): se cambia durante un lavoro, un errore e' colpa di quello.
    static var uscite: Int { con { $0.permesso.uscite } }
    static var fuori: Int { con { $0.permesso.fuori } }
    /// La scheda grafica si puo' usare adesso?
    static func puo(_ u: PermessoGPU.Uso) -> Bool { con { $0.permesso.puo(u) } }
    static func stato(_ u: PermessoGPU.Uso) -> PermessoGPU.Stato { con { $0.permesso.stato(u) } }
    static var inDubbio: Bool { con { $0.permesso.inDubbio } }
    /// L'app e' dietro ma continua a girare, perche' la finestrella e' aperta.
    static var vivaDietro: Bool { con { !$0.permesso.davanti && $0.viva } }
    /// Qualcuno e' fermo in attesa della scheda grafica.
    static var aspettano: Bool { con { $0.aspettano > 0 } }

    static func segna(davanti si: Bool) {
        con { t in
            if si { t.permesso.rientra(); t.viva = false } else { t.permesso.esce(finestra: t.finestraPronta && sonda != nil) }
        }
    }
    /// La finestrella e' pronta ad aprirsi da sola: se esci adesso si prova la scheda grafica invece di dare per perso.
    static func finestra(pronta si: Bool) { con { $0.finestraPronta = si } }
    /// Dopo un'uscita: la finestrella si e' aperta davvero (e resta aperta)?
    static func finestra(aperta si: Bool) { con { t in guard !t.permesso.davanti else { return }; t.viva = si; if !si { t.permesso.senzaFinestra() } } }

    /// Una prova per ciascun uso, una volta sola per uscita.
    static func provaUscita() async {
        for u in PermessoGPU.Uso.allCases {
            let giro = uscite
            guard !davanti, stato(u) == .daProvare else { continue }
            let ok = await sonda?(u) ?? false
            con { $0.permesso.esito(u, ok, giro: giro, Date()) }
        }
    }
    static func rifiutata(_ u: PermessoGPU.Uso, giro: Int) { con { $0.permesso.rifiutata(u, giro: giro, Date()) } }
    static func riuscito(_ u: PermessoGPU.Uso) { con { $0.permesso.riuscito(u) } }
    /// Un lavoro e' andato male senza dire perche' (immagini nere, pagina muta): e' la scheda grafica? Lo dice una prova. true = no, il guasto e' un altro.
    static func verifica(_ u: PermessoGPU.Uso, giro: Int) async -> Bool {
        guard uscite == giro, puo(u) else { return false }
        guard let sonda else { return true }
        if await sonda(u) { return uscite == giro }
        rifiutata(u, giro: giro)
        return false
    }

    static func controlla(_ u: PermessoGPU.Uso = .modello) throws { if !puo(u) { throw AppDietro() } }
    /// Come `controlla`, ma se la prova dell'uscita e' in corso la aspetta un attimo: se iOS dice si' la risposta va avanti senza rifarla.
    /// Tiene fermo il thread: solo dal motore, mai dal principale.
    static func controllaAspettando() throws {
        for _ in 0..<120 where stato(.modello) == .daProvare { Thread.sleep(forTimeInterval: 0.05) }
        try controlla()
    }

    /// Aspetta che la scheda grafica si possa usare. Se il lavoro viene fermato lancia CancellationError.
    static func aspetta(_ u: PermessoGPU.Uso = .modello) async throws {
        try Task.checkCancellation()
        while !puo(u) { try await passo(u) }
    }
    /// Un passo dell'attesa: riprova la scheda grafica se e' ora, se no aspetta `pausa` secondi.
    static func passo(_ u: PermessoGPU.Uso, pausa: Double = 0.3) async throws {
        if con({ $0.permesso.negata(u, Date()) }) { throw Negata() }
        let giro = uscite
        if let sonda, con({ $0.permesso.iniziaRiprova(u, Date()) }) {
            let ok = await contando(true) { await sonda(u) }
            con { $0.permesso.esito(u, ok, giro: giro, Date()) }
        } else { await contando(true) { try? await Task.sleep(nanoseconds: UInt64(pausa * 1_000_000_000)) } }
        try Task.checkCancellation()
    }
    /// Segna che qualcuno aspetta la scheda grafica finche' dura `f` (lo dice la finestrella).
    static func contando<T>(_ si: Bool, isolation: isolated (any Actor)? = #isolation, _ f: () async -> T) async -> T {
        guard si else { return await f() }
        con { $0.aspettano += 1 }
        defer { con { $0.aspettano -= 1 } }
        return await f()
    }

    /// L'errore e' quello di iOS per la GPU usata in secondo piano?
    static func colpa(_ e: Error) -> Bool {
        if e is AppDietro { return true }
        let t = "\(e) \(e.localizedDescription)".lowercased()
        return t.contains("insufficient permission") || t.contains("work from background") || t.contains("callbackerrorbackground")
    }

    #if canImport(UIKit)
    /// Una volta, all'avvio.
    @MainActor static func avvia() {
        let n = NotificationCenter.default
        // nil = subito, sul thread di chi avvisa: il segno serve prima del prossimo comando alla GPU
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in segna(davanti: false) }
        n.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in segna(davanti: true) }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in segna(davanti: true) }
    }
    #endif
}

/// Tiene acceso lo schermo finche' qualcuno lavora. Se si spegne da solo, iOS ferma l'app e il video non si finisce.
/// Un conto unico: chi finisce prima non lo lascia spegnere agli altri.
@MainActor
enum SchermoAcceso {
    private static var conti: [String: Int] = [:]
    static var acceso: Bool { !conti.isEmpty }

    static func tieni(_ chi: String) { conti[chi, default: 0] += 1; applica() }
    static func lascia(_ chi: String) {
        guard let n = conti[chi] else { return }
        conti[chi] = n > 1 ? n - 1 : nil
        applica()
    }
    /// Per chi ha solo acceso/spento.
    static func imposta(_ chi: String, _ si: Bool) {
        guard (conti[chi] != nil) != si else { return }
        conti[chi] = si ? 1 : nil
        applica()
    }
    private static func applica() {
        #if canImport(UIKit)
        UIApplication.shared.isIdleTimerDisabled = acceso
        #endif
    }
}
