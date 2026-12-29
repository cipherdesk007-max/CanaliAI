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
        /// Riposo dopo un pezzo pesante (un disegno, un passo del 3D): piu' lungo di quello fra due risposte, perche' scalda molto di piu'.
        func fiato(dopo secondi: Double) -> Double { min(90, max(0, secondi) * [0, 0.15, 0.4, 0.8, 1][rawValue]) }
        /// Il passo di un lavoro pesante: da tiepido si va gia' lenti, cosi' a caldo non ci si arriva. "Massima" resta com'e'.
        func pesante(_ c: Calore, _ m: ModoPrestazioni) -> Passo { c >= .tiepido && m != .massima ? max(self, .lento) : self }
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

/// Prima di un lavoro pesante (un disegno, il 3D, il giro del video) si aspetta che il telefono non sia caldo. Qui solo il conto; chi legge calore e orologio e' RitmoVivo.
/// A calore critico si sta fermi sempre. A caldo si aspetta a lungo, non per sempre: poi si va piano e si fa solo quello che conta di piu'.
struct AttesaFresco: Sendable, Equatable {
    /// Perche' si lavora anche se e' caldo: l'ha chiesto la persona, oppure si e' aspettato troppo.
    enum Insiste: Sendable { case no, persona, tempo }
    enum Fermo: Sendable { case no, critico, caldo, scende }
    /// Secondi di attesa a caldo per tutto il video, anche se in mezzo si e' raffreddato: poi si va avanti piano. Scelta di progetto, non una misura.
    static let massimo = 1800.0
    /// Appena sceso a tiepido si riposa ancora un po': ripartendo subito tornerebbe caldo dopo un minuto.
    static let assesta = 60.0

    /// "Vai avanti adesso" vale per tutto il video, "si e' aspettato troppo" solo finche' resta caldo.
    private(set) var insiste = Insiste.no
    /// `attesi`: questa volta; `totale`: da quando e' cominciato il lavoro, senza il tempo a critico.
    private(set) var attesi = 0.0, totale = 0.0
    private var aspetta = false, sceso = 0.0

    /// `secondi`: quanti ne sono passati ad aspettare dall'ultima volta (0 = si chiede e basta).
    mutating func guarda(_ c: Calore, _ secondi: Double, massima: Bool = false) -> Fermo {
        // a critico quello che si era deciso prima non vale piu'
        if c == .critico { (insiste, aspetta, attesi, sceso) = (.no, true, 0, 0); return .critico }
        if insiste == .tempo, c < .caldo { insiste = .no }
        if c == .caldo {
            sceso = 0
            if insiste == .no, totale >= Self.massimo { insiste = .tempo }
            if !massima, insiste == .no { aspetta = true } else { aspetta = false }
        }
        guard aspetta, c != .normale else { (aspetta, attesi, sceso) = (false, 0, 0); return .no }
        attesi += secondi; totale += secondi
        if c == .tiepido { sceso += secondi }
        guard totale >= Self.massimo || c == .tiepido && sceso >= Self.assesta else { return c == .caldo ? .caldo : .scende }
        if c == .caldo { insiste = .tempo }
        (aspetta, attesi, sceso) = (false, 0, 0)
        return .no
    }
    /// "Vai avanti adesso". A critico non vale.
    mutating func vaiAvanti(_ c: Calore) {
        guard c != .critico else { return }
        (insiste, aspetta, attesi, sceso) = (.persona, false, 0, 0)
    }
    /// Troppo caldo per un lavoro pesante, senza contare niente.
    func scotta(_ c: Calore, massima: Bool = false) -> Bool { c == .critico || c == .caldo && !massima && insiste == .no && totale < Self.massimo }
    /// Si e' aspettato tanto ed e' ancora caldo: solo le cose che contano di piu'. Se l'ha chiesto la persona si fa tutto.
    func soloIlMeglio(_ c: Calore) -> Bool { c >= .caldo && (insiste == .tempo || insiste == .no && totale >= Self.massimo) }

    static func frase(_ f: Fermo, attesi: Double, dove: String?) -> String? {
        let punto = dove.map { " Sono qui: \($0)." } ?? ""
        switch f {
        case .no: return nil
        case .critico: return "Telefono molto caldo: aspetto che si raffreddi e riprendo da sola.\(punto)"
        case .caldo: return "Telefono caldo: lo lascio riposare e riprendo da sola.\(punto)" + (attesi >= 60 ? " Aspetto da \(Int(attesi / 60)) min." : "")
        case .scende: return "Il telefono si sta raffreddando: ancora poco e riprendo.\(punto)"
        }
    }
}

/// Sotto il 20% senza caricatore i lavori lunghi aspettano. La chat risponde sempre.
enum Riserva {
    static let soglia = 0.20
    /// nil = la batteria non si legge: si va avanti (il calore si controlla comunque).
    static func bassa(_ livello: Double?, inCarica: Bool) -> Bool { !inCarica && (livello.map { $0 < soglia } ?? false) }
    /// Da qui in su, in carica, il cavo non serve a finire il video e scalda.
    static let piena = 0.80
    /// Un avviso breve quando si comincia. nil = niente da dire. Mai col Mac (quel cavo serve a lui), ne' quando nessuno guarda (pilota automatico, notte).
    static func consiglio(_ livello: Double?, inCarica: Bool, colMac: Bool, daSolo: Bool) -> String? {
        guard let l = livello, inCarica, l >= piena, !colMac, !daSolo else { return nil }
        return "Batteria al \(Int((l * 100).rounded()))% e in carica: se stacchi il cavo il telefono scalda meno"
    }
    static func frase(_ livello: Double?) -> String { "Batteria al \(Int(((livello ?? 0) * 100).rounded()))%: collega il caricatore e riprendo da sola" }
}
