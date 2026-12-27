import Foundation
#if os(iOS)
import os
#endif

/// Lo stato della scelta del modello, leggibile da ogni parte dell'app (motore, adattatori, schermate).
/// La logica sta in ModelTier.swift; qui ci sono le preferenze, i file e le misure del telefono.
enum Livelli {
    /// "" = automatico, oppure "2B", "4B", "9B"
    static let chiaveScelta = "livelloModello"
    static let chiaveModo = "modoPrestazioni"

    static var aMano: ModelTier? { ModelTier(rawValue: UserDefaults.standard.string(forKey: chiaveScelta) ?? "") }
    static var modo: ModoPrestazioni {
        ModoPrestazioni(rawValue: UserDefaults.standard.string(forKey: chiaveModo) ?? "") ?? .automatico
    }

    // MARK: file

    /// Quello dentro l'app viene prima di quello scaricato.
    static func dir(_ t: ModelTier) -> URL { ModelloIncluso.attivo(t) != nil ? ModelloIncluso.cartella : dirScaricato(t) }
    static func dirScaricato(_ t: ModelTier) -> URL { t == .q2b ? BaseModel.dir : BigModel.dir(t) }
    static func pesi(_ t: ModelTier) -> URL { dir(t).appendingPathComponent("model.safetensors") }
    static func scaricato(_ t: ModelTier) -> Bool { t == .q2b ? BaseModel.scaricato : BigModel.scaricato(t) }
    static func presente(_ t: ModelTier) -> Bool { ModelloIncluso.attivo(t) != nil || scaricato(t) }
    static func nome(_ t: ModelTier) -> String { ModelloIncluso.attivo(t)?.nome ?? t.nome }
    static func pesiTesto(_ t: ModelTier) -> Int64 { ModelloIncluso.attivo(t)?.pesiTesto ?? t.pesiTesto }
    /// A quel livello scrive un modello nostro: usa solo gli addestramenti fatti per lui.
    static func nostro(_ t: ModelTier) -> Bool { ModelloIncluso.attivo(t)?.tipo == .specializzato }
    /// I pesi per cui e' fatto un addestramento, se ci sono: servono a controllarne le misure.
    static func pesi(per a: Adapter) -> URL? {
        guard let l = a.livello else { return nil }
        if a.nostro == nostro(l) { return presente(l) ? pesi(l) : nil }
        return !a.nostro && scaricato(l) ? dirScaricato(l).appendingPathComponent("model.safetensors") : nil
    }
    /// Il modello che guarda foto e video.
    static var dirImmagini: URL? {
        if ModelloIncluso.attivo(.q2b)?.immagini == true { return ModelloIncluso.cartella }
        return BaseModel.scaricato ? BaseModel.dir : nil
    }
    static var sulTelefono: Set<ModelTier> { Set(ModelTier.allCases.filter(presente)) }

    // MARK: misure

    static var calore: Calore {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .normale
        case .fair: return .tiepido
        case .serious: return .caldo
        case .critical: return .critico
        @unknown default: return .caldo
        }
    }
    static var regime: Regime { .adesso(modo, calore, risparmio: ProcessInfo.processInfo.isLowPowerModeEnabled) }

    /// Byte che iOS concede ancora all'app in questo momento. 0 = non si sa.
    static var liberiOra: Int64 {
        #if os(iOS)
        return Int64(os_proc_available_memory())
        #else
        return 0
        #endif
    }

    /// Memoria che l'app occupa adesso, contata come la conta iOS.
    static var occupati: Int64 {
        var info = task_vm_info_data_t()
        var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let esito = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) }
        }
        return esito == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
    }

    // MARK: cosa c'e' in memoria (lo scrive il motore, lo leggono tutti)

    private struct Vivo {
        var caricato: ModelTier?
        var occupata = false
        var declassato: String?
        var avvisi = 0
        var gruppiSemplici = 0
    }
    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var vivo = Vivo()
    private static func conVivo<T>(_ f: (inout Vivo) -> T) -> T {
        lucchetto.lock()
        defer { lucchetto.unlock() }
        return f(&vivo)
    }

    static var caricato: ModelTier? {
        get { conVivo { $0.caricato } }
        set { conVivo { $0.caricato = newValue }; avvisaSchermate() }
    }
    static var occupata: Bool {
        get { conVivo { $0.occupata } }
        set { conVivo { $0.occupata = newValue }; avvisaSchermate() }
    }
    private static func avvisaSchermate() { Task { @MainActor in PerformanceCenter.shared.aggiorna() } }

    /// I modelli grandi non si usano piu' fino alla prossima apertura dell'app (la memoria e' finita davvero).
    static func declassa(_ motivo: String) {
        conVivo { $0.declassato = motivo }
        AppStore.diary("AI: torno al 2B, \(motivo)")
        avvisaSchermate()
    }
    /// Perche' i modelli grandi sono in pausa; nil = si possono usare.
    static var inPausa: String? { Guardia.stato.bloccato ?? conVivo { $0.declassato } }
    static var avvisiMemoria: Int { conVivo { $0.avvisi } }
    static func contaAvviso() { conVivo { $0.avvisi += 1 } }

    /// Mentre le traduzioni girano col 2B, anche la chat resta sul 2B; il modello grande torna alla fine del gruppo.
    static func gruppoSemplice(inizia: Bool) { conVivo { $0.gruppiSemplici += inizia ? 1 : -1 } }

    // MARK: decisione

    /// `modelloInMemoria`: byte che si libererebbero togliendo il modello caricato adesso.
    static func decidi(modelloInMemoria: Int64, semplice: Bool = false) -> DecisioneModello? {
        let l = liberiOra
        return SceltaModello.decidi(.init(
            liberi: l > 0 ? l + modelloInMemoria : 0, sulTelefono: sulTelefono, aMano: aMano, regime: regime,
            adattatori: Dictionary(uniqueKeysWithValues: ModelTier.allCases.map { ($0, AdapterStore.byte(per: $0)) }),
            nostro: ModelTier.allCases.first(where: nostro), pesi: Dictionary(uniqueKeysWithValues: ModelTier.allCases.map { ($0, pesiTesto($0)) }),
            bloccato: inPausa, caricato: caricato, semplice: semplice, gruppoSemplice: conVivo { $0.gruppiSemplici > 0 }))
    }

    /// Il modello in uso, o quello che si userebbe adesso (per le schermate e per gli adattatori).
    static var previsto: DecisioneModello? {
        let c = caricato
        return decidi(modelloInMemoria: c.map(pesiTesto) ?? 0)
    }
    static var attuale: ModelTier { caricato ?? previsto?.livello ?? .q2b }

    /// Il modello che scrive di solito (repo): un addestramento serve solo se e' fatto per lui.
    static var daAddestrare: String {
        let t = SceltaModello.abituale(sulTelefono: sulTelefono, aMano: aMano, nostro: ModelTier.allCases.first(where: nostro), bloccato: Guardia.stato.bloccato != nil)
        return ModelloIncluso.attivo(t).flatMap { $0.tipo == .specializzato ? $0.repo : nil } ?? (t == .q4b ? AINostra.inUso.map { AINostra.progetto + "/" + $0.cartella } : nil) ?? t.repo
    }

    /// "Riprova i modelli grandi": toglie il blocco messo dopo una chiusura improvvisa.
    static func riprovaGrandi() {
        Guardia.sblocca()
        conVivo { $0.declassato = nil }
        avvisaSchermate()
    }
}

/// Il segno lasciato su file mentre si lavora con un modello grande (vedi SegnoLavoro). Un file, non le preferenze: resta anche se iOS
/// chiude l'app senza preavviso.
enum Guardia {
    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var davanti = true
    nonisolated(unsafe) private static var aperto: SegnoLavoro?

    private static var cartella: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
    private static var file: URL { cartella.appendingPathComponent("ai-al-lavoro.json") }
    private static let chiave = "caduteAI"

    /// Si calcola una volta sola, prima di qualsiasi lavoro: il segno trovato qui e' della volta scorsa.
    private static let avvio: Void = {
        let segno = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(SegnoLavoro.self, from: $0) }
        try? FileManager.default.removeItem(at: file)
        guard let segno else { return }
        let nuovo = letto().dopoAvvio(segno)
        scritto(nuovo)
        AppStore.diary("AI: l'app si era chiusa mentre il \(segno.livello.rawValue) \(segno.fase)\(segno.sfondo ? " (non era davanti)" : "")"
                       + (nuovo.bloccato == nil ? "" : ": passo al 2B"))
    }()

    private static func letto() -> StatoCadute {
        UserDefaults.standard.data(forKey: chiave).flatMap { try? JSONDecoder().decode(StatoCadute.self, from: $0) } ?? StatoCadute()
    }
    private static func scritto(_ s: StatoCadute) { UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: chiave) }

    static var stato: StatoCadute { _ = avvio; return letto() }
    static func sblocca() { _ = avvio; scritto(StatoCadute()) }

    /// `fase` completa la frase "mentre il 9B …".
    static func inizia(_ t: ModelTier, _ fase: String) {
        _ = avvio
        guard t != .q2b else { return }
        lucchetto.lock()
        defer { lucchetto.unlock() }
        scrivi(SegnoLavoro(livello: t, fase: fase, quando: Date(), sfondo: !davanti))
    }

    /// Il lavoro e' finito, bene o con un errore gestito: l'app e' ancora viva.
    static func finisce(riuscito: Bool = false) {
        lucchetto.lock()
        let era = aperto != nil
        aperto = nil
        if era { try? FileManager.default.removeItem(at: file) }
        lucchetto.unlock()
        if era, riuscito {
            var s = letto()
            if s.inSfondo > 0 { s.inSfondo = 0; scritto(s) }
        }
    }

    static func appDavanti(_ si: Bool) {
        lucchetto.lock()
        defer { lucchetto.unlock() }
        davanti = si
        if var s = aperto { s.sfondo = !si; scrivi(s) }
    }

    /// Col lucchetto gia' preso.
    private static func scrivi(_ s: SegnoLavoro) {
        aperto = s
        try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        try? JSONEncoder().encode(s).write(to: file, options: .atomic)
    }
}
