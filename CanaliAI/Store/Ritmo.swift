import Foundation

/// Quanto spingere il chip. Risponde solo a questo: il MODELLO lo sceglie SceltaModello, mai il calore.
/// Il telefono si accorge di essere caldo tardi (iOS da' solo quattro livelli): nei lavori lunghi si va regolari dall'inizio, poi contano il lavoro
/// appena fatto, la carica in corso, il calore e se sta salendo. Si rallenta subito, si riaccelera solo dopo qualche minuto tranquillo.
/// Le pause sono scelte di progetto, non misure: quanto aiutano davvero lo dice DiarioCalore sul telefono.
/// Solo logica, col tempo passato da fuori (prove in tools/prove/fresco).
struct Ritmo: Sendable {
    enum Passo: Int, Codable, Comparable, CaseIterable, Sendable {
        case libero, regolare, lento, moltoLento, fermo
        static func < (a: Passo, b: Passo) -> Bool { a.rawValue < b.rawValue }
        var nome: String { ["libero", "regolare", "lento", "molto lento", "fermo"][rawValue] }
        /// Parte del tempo in cui il chip riposa mentre l'AI scrive.
        var pausa: Double { [0, 0.15, 0.3, 0.45, 0.6][rawValue] }
        /// Riposo tra una risposta e l'altra, in proporzione al lavoro appena fatto.
        func riposo(dopo secondi: Double) -> Double { min([0, 4, 8, 15, 20][rawValue], max(0, secondi) * [0, 0.15, 0.3, 0.6, 1][rawValue]) }
        /// Riposo dopo un fotogramma, in proporzione a quanto e' durato (al massimo 1 secondo).
        func respiro(fotogramma secondi: Double) -> Double { min(1, max(0, secondi) * [0, 0.1, 0.25, 0.5, 1][rawValue]) }
    }

    struct Segnale: Sendable {
        var ora: Date
        var calore: Calore
        var modo = ModoPrestazioni.automatico
        var inCarica = false
        var risparmio = false
        /// fa parte di un video (scrittura o rendering); false = una risposta in chat
        var lungo = false
    }

    /// Secondi di lavoro recenti: dimezzano ogni 5 minuti di riposo.
    static let mezzaVita = 300.0
    /// Minuti tranquilli prima di riaccelerare di un passo.
    static let attesa = 180.0

    private(set) var passo = Passo.libero
    private var fatica = 0.0, faticaDa: Date?
    private var calore = Calore.normale, salitoAlle: Date?
    /// da quando basterebbe un passo piu' svelto
    private var tranquilloDa: Date?
    private var ultimo: Date?

    func fatica(_ ora: Date) -> Double {
        guard let d = faticaDa else { return 0 }
        return fatica * pow(0.5, max(0, ora.timeIntervalSince(d)) / Self.mezzaVita)
    }
    /// Il chip ha appena lavorato per questi secondi (senza le pause).
    mutating func lavorato(_ secondi: Double, _ ora: Date) {
        fatica = fatica(ora) + max(0, min(secondi, 3600))
        faticaDa = ora
    }

    /// Il passo che servirebbe adesso, senza memoria di quello di prima.
    func voluto(_ s: Segnale) -> Passo {
        // "massima" toglie le pause di cortesia, non la protezione: quando iOS dice "serio" si rallenta molto lo stesso
        if s.modo == .massima { return s.calore == .critico ? .fermo : s.calore == .caldo ? (s.lungo ? .moltoLento : .lento) : .libero }
        if s.calore == .critico { return .fermo }
        let f = fatica(s.ora)
        var n = 0
        if s.lungo || f > 90 { n = 1 }                                             // regolare dall'inizio
        if f > 240 { n = 2 }
        if s.calore == .tiepido, s.lungo || f > 30 { n = max(n, 1) }
        if s.calore == .caldo { n = max(n, s.lungo ? 3 : 2) }                       // iOS lo chiama "serio": un lavoro lungo rallenta molto
        if n > 0 || s.risparmio || s.modo == .fresco {
            if s.risparmio { n += 1 }
            if s.modo == .fresco { n += 1 }
            if s.inCarica, f > 90 { n += 1 }                                       // la carica scalda gia' da sola
            if let q = salitoAlle, s.ora.timeIntervalSince(q) < 300 { n += 1 }     // sta salendo: meglio fermarlo adesso
        }
        return Passo(rawValue: min(n, Passo.moltoLento.rawValue)) ?? .moltoLento
    }

    /// Aggiorna e restituisce il passo da tenere. Il passo tenuto a mente e' quello di un lavoro lungo: una risposta in chat in mezzo non lo cambia,
    /// e la chat non va mai piu' piano di "regolare" ("lento" se scotta, e a calore critico risponde lo stesso, pianissimo).
    @discardableResult
    mutating func aggiorna(_ s: Segnale) -> Passo {
        if s.calore > calore { salitoAlle = s.ora }
        if s.calore < calore { salitoAlle = nil }
        calore = s.calore
        var l = s
        l.lungo = true
        let v = voluto(l), pausaPrima = ultimo.map { s.ora.timeIntervalSince($0) } ?? 0
        if s.modo == .massima || v >= passo { passo = v; tranquilloDa = nil } else {
            // se non si e' chiesto niente per un po', quel tempo era riposo
            let da = tranquilloDa ?? (pausaPrima >= Self.attesa ? s.ora.addingTimeInterval(-pausaPrima) : s.ora)
            let scatti = Int(s.ora.timeIntervalSince(da) / Self.attesa)
            tranquilloDa = scatti > 0 ? s.ora : da
            // "fermo" vale solo finche' il calore e' critico: poi si riparte pianissimo
            passo = Passo(rawValue: max(v.rawValue, min(passo.rawValue, Passo.moltoLento.rawValue) - scatti)) ?? v
        }
        ultimo = s.ora
        if s.lungo { return passo }
        if s.calore == .critico { return .moltoLento }
        return voluto(s) == .libero ? .libero : min(passo, s.calore == .caldo ? .lento : .regolare)
    }
}

/// Aspettare che si raffreddi (o che arrivi la carica): controlla ogni `ogni` secondi e riprende da solo. Si puo' sempre fermare; senza `massimo` non si riparte
/// finche' il telefono non sta bene.
enum Raffreddamento {
    static func aspetta(massimo: Double = .infinity, ogni: Double = 5, critico: () -> Bool, dorme: (Double) async throws -> Void) async throws -> Double {
        var passati = 0.0
        while critico(), passati < massimo {
            try Task.checkCancellation()
            try await dorme(ogni)
            passati += ogni
        }
        return passati
    }
}

/// Sotto il 20% senza caricatore i lavori lunghi aspettano. La chat risponde sempre.
enum Riserva {
    static let soglia = 0.20
    /// nil = la batteria non si legge: si va avanti (il calore si controlla comunque).
    static func bassa(_ livello: Double?, inCarica: Bool) -> Bool { !inCarica && (livello.map { $0 < soglia } ?? false) }
    static func frase(_ livello: Double?) -> String { "Batteria al \(Int(((livello ?? 0) * 100).rounded()))%: collega il caricatore e riprendo da sola" }
}
