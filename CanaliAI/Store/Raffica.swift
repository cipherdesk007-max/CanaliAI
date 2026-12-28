import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Tanti video di fila: non c'e' un numero massimo, si aspetta solo per calore e batteria e ci si ferma se manca lo spazio.
enum Freno: Equatable {
    case aspetta(String), basta(String)

    /// `batteria`: 0-1, nil = non si sa. `liberi`: byte liberi, nil = non si sa.
    static func di(caldo: Bool, batteria: Double?, inCarica: Bool, liberi: Int64?) -> Freno? {
        if let l = liberi, l < 1_500_000_000 { return .basta("Mi fermo: restano solo \(l / 1_000_000) MB liberi. Fai posto in Impostazioni > Spazio e poi riparto da qui.") }
        if caldo { return .aspetta("il telefono e' caldo") }
        if let b = batteria, b < 0.2, !inCarica { return .aspetta("batteria sotto il 20%: collega il caricatore") }
        return nil
    }
    @MainActor static var prova: (() -> Freno?)?      // solo per le prove
    @MainActor static func adesso() -> Freno? {
        if let prova { return prova() }
        let v = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        var b: Double?, carica = true
        #if canImport(UIKit)
        let d = UIDevice.current
        d.isBatteryMonitoringEnabled = true
        b = d.batteryLevel >= 0 ? Double(d.batteryLevel) : nil
        carica = d.batteryState == .charging || d.batteryState == .full
        #endif
        #if os(iOS)
        let t = ProcessInfo.processInfo.thermalState, caldo = t == .serious || t == .critical
        #else
        let caldo = false
        #endif
        return di(caldo: caldo, batteria: b, inCarica: carica, liberi: (v?[.systemFreeSize] as? NSNumber)?.int64Value)
    }
}

/// "fai 10 video", "prepara cinque short": quantita' senza argomento.
enum Raffica {
    /// "fanne tre per domani": anche senza la parola video. "Al giorno" no, e' un'impostazione.
    static func leggi(_ s: String) -> (quanti: Int, lunghi: Bool)? {
        let t = ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        let m = #"^(?:(?:ok|dai|allora)[ ,]+)?(?:(?:fai|fammi|facciamo|crea|creami|prepara|preparami|genera) (?=\w+(?: nuovi)? (?:video|short))|(?:fanne|fammene|facciamone|preparane|preparamene|creane) )(\d{1,3}|due|tre|quattro|cinque|sei|sette|otto|nove|dieci|quindici|venti|trenta|cinquanta|cento)(?: nuovi)?(?: (?:video|shorts?))?( lunghi)?(?: a raffica| di fila| nuovi| adesso| subito| per oggi| per domani)*$"#
        guard let r = try? NSRegularExpression(pattern: m).firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), let g = Range(r.range(at: 1), in: t) else { return nil }
        let n = ["due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "quindici": 15, "venti": 20, "trenta": 30, "cinquanta": 50, "cento": 100]
        return (Int(t[g]) ?? n[String(t[g])]).flatMap { $0 >= 2 ? ($0, r.range(at: 2).location != NSNotFound) : nil }
    }
}

@MainActor
extension AppStore {
    /// Prima di un altro video della fila. `chiedeva`: il canale dove l'hai ordinato tu, li' si dice perche' non parte. false = fermarsi (spazio finito o fermato da te).
    func siPuoContinuare(_ chiedeva: UUID? = nil) async -> Bool {
        var detto = false
        func di(_ s: String) { if let chiedeva { ContestoChat.nelCanale(chiedeva) { ChatStore.shared.post(s) } } }
        while !Task.isCancelled {
            switch Freno.adesso() {
            case nil: return true
            case .basta(let s)?: log("Coda", s); di(s); errorMessage = s; return false
            case .aspetta(let s)?:
                if !detto { log("Coda", "aspetto: \(s). Riparto da solo"); detto = true; di("Aspetto a cominciare il prossimo video: \(s). Riparto da sola.") }
                try? await Task.sleep(nanoseconds: Freno.prova == nil ? 30_000_000_000 : 5_000_000)
            }
        }
        return false
    }

    /// Col pilota due video troppo simili non escono: si cambia il secondo, con un altro argomento. Le idee dettate da te non si cambiano: decidi tu.
    func diverso(_ p: VideoProject, canale: Channel, slot: Int) async -> VideoProject? {
        var q = p
        for _ in 0..<2 {
            guard let perche = Originalita.doppione(q, tutti: projects + (channel(canale.id)?.soloTitoli ?? [])) else { return q }
            guard !(channel(canale.id)?.piano ?? []).contains(where: { $0.video == q.id }), !Task.isCancelled else { return q }
            log("Originalita'", "\"\(q.youtubeTitle)\" somiglia troppo a un altro: ne scrivo uno diverso. \(perche)")
            let via = q.id
            projects.removeAll { $0.id == via }
            togliGiro(via)      // se no il copione scartato verrebbe ripreso come lavoro a meta'
            guard let nuovo = await createProject(channel: canale, topic: nil, slot: slot) else { return nil }
            q = nuovo
        }
        return q        // se somiglia ancora, la decisione unica lo ferma e chiede a te
    }

    /// "fai 10 video": sceglie argomenti diversi (con i fatti trovati) e li mette tutti in lavorazione.
    func raffica(_ id: UUID, _ n: Int, lunghi: Bool) async -> String {
        guard let c = channel(id) else { return "Non trovo il canale." }
        guard engine != nil else { return "Per scegliere \(n) argomenti serve il modello AI (Impostazioni). Oppure dettameli tu, uno per riga." }
        let prima = Set((c.piano ?? []).map(\.id))
        func nuove() -> [IdeaPiano] { (channel(id)?.piano ?? []).filter { !prima.contains($0.id) && $0.stato == .proposta } }
        var ultimo = -1
        while nuove().count < n, nuove().count > ultimo, !Task.isCancelled {        // finche' trova argomenti nuovi
            ultimo = nuove().count
            _ = await proponi(id, quante: min(4, n - ultimo))
        }
        let scelte = Array(nuove().prefix(n))
        guard !scelte.isEmpty, !Task.isCancelled else { return "Non ho trovato argomenti nuovi con abbastanza fatti. Dimmene qualcuno tu." }
        let ids = Set(scelte.map(\.id))
        modificaPiano(id) { c in Piano.salva(&c, (c.piano ?? []).map { var x = $0; if ids.contains(x.id) { x.stato = .approvata; x.tua = true; if lunghi { x.lungo = true } }; return x }) }
        return (scelte.count < n ? "Ho trovato \(scelte.count) argomenti con abbastanza fatti, non \(n).\n" : "") + scelte.enumerated().map { "\($0.offset + 1). \($0.element.testo)" }.joined(separator: "\n")
            + "\n" + faiAdesso(id, scelte.map(\.id)) + " Per la pubblicazione valgono i \(c.videosPerDay) al giorno di questo canale."
    }
}
