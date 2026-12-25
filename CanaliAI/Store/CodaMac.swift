import Foundation

/// La coda dei video affidati al Mac. Solo Foundation: si prova con tools/prove/sottofondo.
/// Il Mac lavora anche se l'app e' dietro o il telefono e' bloccato; l'app sospesa non vede niente e i suoi orologi "saltano".
/// Qui si distingue "il Mac e' fermo" da "ero io a dormire" e da "aspetta solo il suo turno".
struct AttesaMac {
    /// Buco tra due giri oltre il quale l'app era sospesa (i giri sono ogni secondo).
    static let salto: TimeInterval = 10
    /// Dopo il ritorno si lascia al Mac il tempo di farsi rivivo; per i video in coda si aspetta di piu': forse li ha gia' finiti.
    static let ritorno: TimeInterval = 45, pazienza: TimeInterval = 600

    let inizio: Date
    /// In coda col telefono bloccato: un cavo staccato non fa buttare il lavoro gia' fatto dal Mac.
    let inCoda: Bool
    private(set) var cambiato: Date
    private var visto: Date
    private var ripresa: Date?
    private var primoNo: Date?
    private var ultimo: MacStato?

    init(inCoda: Bool, adesso: Date = Date()) { inizio = adesso; self.inCoda = inCoda; cambiato = adesso; visto = adesso }

    /// Un giro di attesa. `altroLavoro`: il Mac e' vivo e sta facendo un altro video.
    mutating func giro(_ s: MacStato?, altroLavoro: Bool, adesso: Date = Date()) {
        if adesso.timeIntervalSince(visto) > Self.salto { ripresa = adesso; cambiato = adesso; primoNo = nil }
        visto = adesso
        if s != ultimo { ultimo = s; cambiato = adesso }
        if altroLavoro, s == nil || s?.fase == "in_coda" { cambiato = adesso }     // e' in fila, non e' fermo
    }
    func attesa(_ adesso: Date = Date()) -> TimeInterval { adesso.timeIntervalSince(inizio) }
    func ferma(_ adesso: Date = Date()) -> TimeInterval { adesso.timeIntervalSince(cambiato) }

    /// Prima di riprendersi il video: se il Mac puo' ancora tornare, si aspetta ancora un po'.
    mutating func conferma(_ m: MacCartella.Mossa, adesso: Date = Date()) -> MacCartella.Mossa {
        guard case .faccioIo(let perche) = m, MacCartella.provvisori.contains(perche) else { primoNo = nil; return m }
        let da = primoNo ?? adesso
        primoNo = da
        let quanto = inCoda ? Self.pazienza : ripresa.map { adesso.timeIntervalSince($0) < Self.ritorno * 2 } == true ? Self.ritorno : 0
        return adesso.timeIntervalSince(da) >= quanto ? m : .aspetta
    }
    /// Il cavo manca ma si aspetta ancora: da dire all'utente.
    var inBilico: Bool { primoNo != nil }
}

extension MacCartella {
    static let staccato = "il cavo è staccato", nonRisponde = "il Mac non risponde", bloccato = "il Mac si è bloccato"
    static let provvisori: Set<String> = [staccato, nonRisponde, bloccato]

    /// Il Mac e' vivo e lavora a un video diverso da questo.
    func altroLavoro(_ id: String) -> Bool {
        guard presenza()?.occupato != nil else { return false }
        return stato(id).map { $0.fase == "in_coda" } ?? true
    }
}

enum CodaMac {
    /// Di piu' non serve: sono gia' ore di lavoro, e YouTube non vuole produzioni in serie.
    static let massimo = 8

    /// Tra quanti secondi il Mac dovrebbe aver finito tutto. nil = non si puo' dire.
    /// Il Mac nuovo dice per ogni video quanto manca alla SUA fine, contando la fila; se non lo dice si usano le misure.
    static func fine(_ stati: [(stato: MacStato?, durata: Double)], video v: MacPresenza.Video?) -> Double? {
        guard !stati.isEmpty else { return nil }
        let detti = stati.compactMap(\.stato?.mancano_s)
        if detti.count == stati.count { return detti.max() }
        guard let v else { return nil }
        var tot = 0.0
        for s in stati {
            if let m = s.stato?.mancano_s, s.stato?.fase != "in_coda" { tot += m; continue }
            guard let t = MacScelta.totale(v, durata: s.durata) else { return nil }
            tot += t * (1 - min(1, max(0, s.stato?.progresso ?? 0)))
        }
        return tot
    }

    /// Si puo' mandare in coda: scritto, non ancora girato, senza le vecchie frasi fisse e senza immagini tue (restano sul telefono).
    static func adatto(_ p: VideoProject) -> Bool {
        (p.status == .draft || p.status == .failed) && p.videoFile == nil && p.shots.allSatisfy { $0.media == nil }
            && p.shots.contains { !$0.narration.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } && !ScriptParser.isTemplateScript(p.shots.map(\.narration))
    }
    static func tempo(_ s: Double) -> String {
        let m = Int((s / 60).rounded(.up))
        return m <= 1 ? "circa un minuto" : m < 90 ? "circa \(m) minuti" : "circa \(m / 60) ore" + (m % 60 >= 10 ? " e \(m % 60) minuti" : "")
    }
}
