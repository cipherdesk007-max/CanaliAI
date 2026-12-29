import Foundation

/// La scheda grafica si puo' usare adesso? Una risposta per il modello (Metal, nel nostro processo) e una per la pagina 3D (WebGL, nel processo di WebKit).
/// Regole: davanti si parte da "si'"; appena usciti con la finestrella si fa UNA prova vera, senza finestrella e' "no" e basta; un "no" preso da dietro vale
/// fino al ritorno, uno preso da davanti (LiveContainer in Multitask: per l'app e' come non essere mai uscita) si riprova da solo, sempre piu' di rado.
/// Solo logica, coi tempi passati da fuori (prove in tools/prove/finestrella).
struct PermessoGPU: Sendable {
    enum Uso: String, CaseIterable, Codable, Sendable { case modello, pagina }
    enum Stato: Equatable, Sendable { case si, daProvare, no }

    private struct Voce: Sendable { var stato = Stato.si; var riprova: Date?; var no = 0; var smentite = 0 }
    private(set) var davanti = true
    /// Cambia a ogni uscita e a ogni rifiuto: se cambia durante un lavoro, l'errore (o l'immagine strana) e' colpa di quello.
    private(set) var uscite = 0
    /// Solo le uscite vere, senza i rifiuti: serve a capire se un lavoro si interrompe da solo.
    private(set) var fuori = 0
    private var voci: [Uso: Voce] = [:]

    /// Secondi tra una prova e l'altra quando l'app crede di essere davanti ma iOS rifiuta.
    static let pause: [Double] = [3, 6, 12, 24, 48, 60]
    /// La prova dice si' e il lavoro no, tante volte di fila senza un solo successo: non si insiste.
    static let massimoSmentite = 5

    func stato(_ u: Uso) -> Stato { voci[u]?.stato ?? .si }
    func puo(_ u: Uso) -> Bool { stato(u) == .si }
    var inDubbio: Bool { Uso.allCases.contains { stato($0) == .daProvare } }
    /// Troppe smentite: chi aspetta adesso riceve un errore chiaro. Passata la pausa si ricomincia a provare, cosi' non resta spenta per sempre.
    func negata(_ u: Uso, _ ora: Date) -> Bool { voci[u].map { $0.smentite >= Self.massimoSmentite && ($0.riprova.map { ora < $0 } ?? false) } ?? false }

    /// `finestra`: la finestrella e' pronta ad aprirsi, quindi l'app forse resta viva e vale la pena provare.
    mutating func esce(finestra: Bool) {
        guard davanti else { return }           // due avvisi di fila sono un'uscita sola
        davanti = false
        uscite += 1
        fuori += 1
        for u in Uso.allCases { voci[u] = Voce(stato: finestra ? .daProvare : .no) }
    }
    /// La finestrella non si e' aperta, o l'hai chiusa: da dietro non si usa niente.
    mutating func senzaFinestra() {
        guard !davanti else { return }
        if Uso.allCases.contains(where: puo) { uscite += 1 }
        for u in Uso.allCases { voci[u] = Voce(stato: .no) }
    }
    mutating func rientra() { davanti = true; voci = [:] }

    /// Che cosa ha detto la prova. `giro`: il valore di `uscite` quando e' cominciata; se intanto sei rientrato non conta piu'.
    mutating func esito(_ u: Uso, _ ok: Bool, giro: Int, _ ora: Date) {
        guard giro == uscite, stato(u) == .daProvare else { return }
        voci[u, default: Voce()].stato = ok ? .si : .no
        if !ok { rimanda(u, ora) }
    }
    /// iOS ha rifiutato un lavoro vero cominciato quando `uscite` valeva `giro`. Se intanto e' cambiato e' un rifiuto vecchio: si sa gia'.
    mutating func rifiutata(_ u: Uso, giro: Int, _ ora: Date) {
        guard giro == uscite, puo(u) else { return }
        uscite += 1
        voci[u, default: Voce()].stato = .no
        voci[u]?.smentite += 1
        rimanda(u, ora)
    }
    private mutating func rimanda(_ u: Uso, _ ora: Date) {
        guard davanti else { return }
        let n = voci[u]?.no ?? 0
        voci[u]?.riprova = ora.addingTimeInterval(Self.pause[min(n, Self.pause.count - 1)])
        voci[u]?.no = n + 1
    }
    /// Un lavoro vero e' riuscito: i conti dei rifiuti ripartono.
    mutating func riuscito(_ u: Uso) { if voci[u] != nil, puo(u) { voci[u] = nil } }
    /// Da davanti, passata la pausa: true = tocca a chi chiama fare la prova (e a nessun altro).
    mutating func iniziaRiprova(_ u: Uso, _ ora: Date) -> Bool {
        guard davanti, let v = voci[u], v.stato == .no, let q = v.riprova, ora >= q else { return false }
        voci[u]?.stato = .daProvare
        if v.smentite >= Self.massimoSmentite { voci[u]?.smentite = 0 }
        return true
    }
}

/// Quante volte di fila un pezzo si e' interrotto senza che l'app sia mai uscita: qualche volta passa da solo, sempre no.
struct Interruzioni: Sendable {
    private(set) var persi = 0
    /// `fuori`: il valore di PrimoPiano.fuori quando il pezzo e' cominciato. Le tue uscite non contano.
    mutating func una(fuori: Int) throws {
        persi = PrimoPiano.fuori == fuori ? persi + 1 : 0
        if persi > PermessoGPU.massimoSmentite { throw PrimoPiano.Negata() }
    }
    mutating func riuscito() { persi = 0 }
}

/// I lavori che usano la scheda grafica passano di qui: aspettano il permesso, e se iOS lo toglie a meta' rifanno SOLO il pezzo interrotto.
enum LavoroGPU {
    struct Ceduto: Error {}
    struct Scaduto: LocalizedError { var errorDescription: String? { "la scheda grafica non ha risposto in tempo" } }

    /// Una risposta del modello, o una pagina intera: se si interrompe si rifa' quella. Non conta le uscite: sono tue, puoi uscire quanto vuoi.
    /// `aspettaPrima` = false per i lavori che forse non hanno nemmeno bisogno della scheda grafica (e se serve la aspettano da soli).
    static func rifai<T>(_ u: PermessoGPU.Uso, aspettaPrima: Bool = true, dopo: Double = 0.7, isolation: isolated (any Actor)? = #isolation, avvisa: () -> Void = {}, _ lavoro: () async throws -> T) async throws -> T {
        var primo = !aspettaPrima, aVuoto = 0
        while true {
            let fuori = PrimoPiano.fuori
            if primo { primo = false } else { try await PrimoPiano.aspetta(u) }
            let giro = PrimoPiano.uscite
            do { let r = try await lavoro(); PrimoPiano.riuscito(u); return r } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                // dopo un'uscita iOS puo' rispondere con altri errori ("comandi ignorati"): la colpa e' sempre quella
                guard PrimoPiano.colpa(error) || PrimoPiano.uscite != giro else { throw error }
                PrimoPiano.rifiutata(u, giro: giro)
                avvisa()
                // interrotto tante volte senza che l'app sia mai uscita: il guasto non passa aspettando
                if PrimoPiano.fuori == fuori { aVuoto += 1 } else { aVuoto = 0 }
                if aVuoto > PermessoGPU.massimoSmentite { throw PrimoPiano.Negata() }
                if PrimoPiano.davanti { try await Task.sleep(nanoseconds: UInt64(dopo * 1_000_000_000)) }   // al ritorno iOS impiega un attimo a ridare la GPU
            }
        }
    }

    /// Un lavoro corto il cui risultato non vale se intanto l'app e' uscita (le foto guardate da Vision). nil = fermato, o niente.
    static func intero<T>(_ u: PermessoGPU.Uso, _ lavoro: () async -> T?) async -> T? {
        while (try? await PrimoPiano.aspetta(u)) != nil {
            let giro = PrimoPiano.uscite, r = await lavoro()
            if PrimoPiano.uscite == giro { return r }
        }
        return nil
    }

    /// true = invece di aspettare qui si lascia il pezzo a qualcun altro (il Mac): si esce subito con AppDietro.
    @TaskLocal static var cedi: @MainActor @Sendable () -> Bool = { false }
    /// Il telefono e' caldo a meta' atto: true = lo finisce il Mac, invece di aspettare qui.
    @TaskLocal static var cediCaldo: @MainActor @Sendable () -> Bool = { false }
    struct CaldoColMac: Error {}

    /// Un fotogramma (o una domanda) alla pagina 3D aperta. Se l'app esce a meta' ci si ferma li' e al ritorno si rifa' quel fotogramma, non quelli prima.
    /// `viva`: dopo un'interruzione, la pagina ha ancora la sua scheda grafica? Se no si rifa' l'atto con una pagina nuova (AppDietro).
    /// `disegna` = false: una domanda che non usa la scheda grafica. Se risponde non vuol dire che la scheda grafica va.
    @MainActor static func fotogramma<T>(limite: Double = 90, disegna: Bool = true, viva: @escaping @MainActor () async -> Bool = { true }, _ lavoro: @escaping @MainActor () async throws -> T) async throws -> T {
        var interrotto = false
        while true {
            while !PrimoPiano.puo(.pagina) {
                if PrimoPiano.stato(.pagina) == .no, cedi() { throw PrimoPiano.AppDietro() }
                try await PrimoPiano.passo(.pagina)
            }
            let giro = PrimoPiano.uscite
            if interrotto {
                guard (try? await conLimite(10, { await viva() })) == true else {
                    try Task.checkCancellation()
                    if PrimoPiano.uscite != giro { continue }
                    throw PrimoPiano.AppDietro()
                }
            }
            do {
                let r = try await conLimite(limite, lavoro)
                if PrimoPiano.uscite == giro { if disegna { PrimoPiano.riuscito(.pagina) }; return r }     // se no puo' essere nero o a meta': si rifa'
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                if error is Ceduto { throw PrimoPiano.AppDietro() }
                if PrimoPiano.uscite == giro {
                    guard error is Scaduto || PrimoPiano.colpa(error) else { throw error }
                    PrimoPiano.rifiutata(.pagina, giro: giro)
                }
            }
            interrotto = true
        }
    }

    /// Aspetta `lavoro` al massimo `secondi`, contando solo quelli in cui la pagina puo' disegnare: da dietro WebKit si ferma e non risponde, ed e' normale.
    /// Il fermo dell'utente vale subito, anche se la pagina non risponde. `sempre`: conta anche da dietro (per chiudere la pagina).
    @MainActor static func conLimite<T>(_ secondi: Double, sempre: Bool = false, _ lavoro: @escaping @MainActor () async throws -> T) async throws -> T {
        let busta = Busta<T>()
        let t = Task { @MainActor in do { busta.metti(.success(try await lavoro())) } catch { busta.metti(.failure(error)) } }
        let guardia = Task { @MainActor in
            var passati = 0.0
            while !Task.isCancelled {
                let fermo = !sempre && !PrimoPiano.puo(.pagina)
                if fermo, PrimoPiano.stato(.pagina) == .no, cedi() { busta.metti(.failure(Ceduto())); return }
                await PrimoPiano.contando(fermo) { try? await Task.sleep(nanoseconds: 250_000_000) }
                if !fermo { passati += 0.25 }
                if passati >= secondi { busta.metti(.failure(Scaduto())); return }
            }
        }
        defer { guardia.cancel() }
        return try await withTaskCancellationHandler { try await busta.apri() } onCancel: { t.cancel(); busta.metti(.failure(CancellationError())) }
    }

    /// Il primo esito vale, gli altri si buttano.
    private final class Busta<T>: @unchecked Sendable {
        private let lucchetto = NSLock()
        private var esito: Result<T, Error>?, chi: CheckedContinuation<T, Error>?
        func metti(_ r: Result<T, Error>) {
            lucchetto.lock()
            guard esito == nil else { lucchetto.unlock(); return }
            esito = r
            let c = chi; chi = nil
            lucchetto.unlock()
            c?.resume(with: r)
        }
        func apri() async throws -> T {
            try await withCheckedThrowingContinuation { c in
                lucchetto.lock()
                if let r = esito { lucchetto.unlock(); c.resume(with: r) } else { chi = c; lucchetto.unlock() }
            }
        }
    }
}
