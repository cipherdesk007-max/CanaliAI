import Foundation

// Chi guida il browser: l'AI o l'utente. Appena l'utente tocca la pagina o la barra l'AI si ferma; quando non tocca
// piu' niente per un po' parte un conto alla rovescia e l'AI riprende. Qui c'e' solo la decisione, senza orologio ne'
// schermo: l'ora e lo stato della pagina arrivano da fuori, cosi' si prova tutto su Linux (tools/prove/pausa).

struct PausaAI {
    /// Perche' l'AI non riparte da sola. In tutti questi casi resta il pulsante "Riprendi".
    enum Motivo: Equatable {
        case conferma, dietro, detto, video, coperto, tastiera, riservata, scritto, tetto, spento, carica, illeggibile

        var testo: String {
            switch self {
            case .conferma: return "Prima rispondi alla domanda qui sopra."
            case .dietro: return "Aspetto che torni nell'app."
            case .detto: return "Aspetto te: quando vuoi tocca Riprendi."
            case .video: return "C'e' un video a schermo intero: non riparto finche' non lo chiudi."
            case .coperto: return "La pagina non si vede: aspetto che torni qui."
            case .tastiera: return "Stai scrivendo: non riparto finche' la tastiera e' aperta."
            case .riservata: return "Questa pagina riguarda accesso, password o pagamento: la fai tu. Poi tocca Riprendi."
            case .scritto: return "Hai scritto qualcosa e non l'hai inviato: non riparto da sola. Invialo o tocca Riprendi."
            case .tetto: return "Sono gia' ripartita da sola \(PausaAI.tetto) volte: adesso aspetto che tocchi Riprendi."
            case .spento: return "Non riparto da sola: tocca Riprendi quando hai finito."
            case .carica: return "Aspetto che la pagina finisca di aprirsi."
            case .illeggibile: return "Non riesco a leggere questa pagina: non riparto da sola."
            }
        }
    }

    enum Fase: Equatable {
        case guidaAI
        case utente          // guida l'utente, i secondi di silenzio stanno correndo
        case conto(Int)      // "Riparto tra 3..."
        case ferma(Motivo)
    }

    enum Esito: Equatable { case resta, riparti, scaduta }

    /// Com'e' la situazione adesso.
    struct Mondo {
        var dito = false          // un dito e' appoggiato allo schermo
        var davanti = true        // l'app e' in primo piano
        var conferma = false      // c'e' una domanda aperta
        var tastiera = false      // tastiera aperta, o barra dell'indirizzo in uso
        var scritto = false       // un campo scritto dall'utente e non inviato
        var riquadro = false      // il cursore e' dentro un riquadro (iframe), dove non si vede cosa scrive
        var riservata = false     // accesso, password, pagamento, Studio
        var video = false         // video a schermo intero
        var coperto = false       // un'altra scheda o finestra sopra la pagina
        var carica = false
        var leggibile = true
    }

    static let serie = 6, minimo = 3, massimo = 30   // secondi senza tocchi
    static let conto = 3.0                           // "Riparto tra 3, 2, 1"
    static let tetto = 6                             // ripartenze da sola nello stesso compito, senza che l'utente dica niente
    static let pazienza = 600.0                      // dopo 10 minuti senza un tocco il compito si chiude

    /// Secondi di silenzio prima del conto; nil = non ripartire da sola.
    var attesa: Double? = Double(serie)
    private(set) var fase = Fase.guidaAI
    private(set) var ripartenze = 0
    private var aspetta = false       // "aspetta" scritto in chat, o conto annullato
    private var da = 0.0              // da quando non si tocca (o da quando l'ultimo ostacolo e' sparito)
    private var solo = 0.0            // secondi passati ad aspettare senza un tocco, con l'app davanti
    private var ultimo: Double?       // ora dell'ultimo passo
    private var caricaDa: Double?
    private var nelRiquadro = false   // ha usato la tastiera dentro un riquadro: vale come "scritto e non inviato"

    /// Il numero salvato nelle impostazioni: 0 = mai da sola, altrimenti fra 3 e 30.
    static func attesa(salvata n: Int) -> Double? { n <= 0 ? nil : Double(min(massimo, max(minimo, n))) }

    var inPausa: Bool { fase != .guidaAI }

    /// Un compito nuovo: il conto delle ripartenze ricomincia.
    mutating func nuovoCompito() { self = PausaAI(attesa: attesa) }

    /// L'utente ha preso la guida.
    mutating func prendi(_ ora: Double) {
        aspetta = false
        solo = 0
        ultimo = nil
        caricaDa = nil
        nelRiquadro = false
        da = ora
        fase = .utente
    }

    /// Un tocco vero, un tasto, uno scorrimento: il silenzio ricomincia da capo.
    mutating func tocco(_ ora: Double) {
        guard inPausa else { return }
        da = ora
        solo = 0
        if case .conto = fase { fase = .utente }
    }

    /// "Aspetta": niente ripartenza da sola finche' l'utente non tocca Riprendi o non scrive in chat.
    mutating func ferma() {
        guard inPausa else { return }
        aspetta = true
        fase = .ferma(.detto)
    }

    /// L'AI riprende. Se l'ha voluto l'utente, anche il tetto riparte da zero.
    mutating func riprendi(daSola: Bool) {
        guard inPausa else { return }
        ripartenze = daSola ? ripartenze + 1 : 0
        aspetta = false
        nelRiquadro = false
        fase = .guidaAI
    }

    /// E' arrivata un'altra pagina: quello che era scritto nel riquadro non c'e' piu'.
    mutating func paginaNuova() { nelRiquadro = false }
    /// L'utente ha scritto dentro un riquadro di questa pagina.
    var scrittoNelRiquadro: Bool { nelRiquadro }

    /// Da chiamare qualche volta al secondo. `riparti` = si puo' riprendere adesso; `scaduta` = passati i 10 minuti.
    mutating func passo(_ ora: Double, _ m: Mondo) -> Esito {
        guard inPausa else { return .resta }
        let dt = max(0, ora - (ultimo ?? ora))
        ultimo = ora
        if ora < da { da = ora }
        // telefono bloccato o app sospesa: quel tempo non e' "non tocca lo schermo"
        if dt > 2.5 { da = ora }
        if m.dito { tocco(ora) }
        if m.tastiera, m.riquadro { nelRiquadro = true }
        solo = m.davanti && !m.conferma ? solo + min(dt, 2.5) : 0
        caricaDa = m.carica ? (caricaDa ?? ora) : nil
        if solo >= Self.pazienza { return .scaduta }

        if let motivo = motivo(m, ora) {
            da = ora                 // quando l'ostacolo sparisce si ricomincia a contare da zero
            fase = .ferma(motivo)
            return .resta
        }
        let resto = (attesa ?? 0) + Self.conto - (ora - da)
        if resto <= 0 { return .riparti }
        fase = resto <= Self.conto ? .conto(Int(resto.rounded(.up))) : .utente
        return .resta
    }

    private func motivo(_ m: Mondo, _ ora: Double) -> Motivo? {
        if m.conferma { return .conferma }
        if !m.davanti { return .dietro }
        if aspetta { return .detto }
        if attesa == nil { return .spento }
        if m.video { return .video }
        if m.coperto { return .coperto }
        if m.tastiera { return .tastiera }
        if m.riservata { return .riservata }
        if ripartenze >= Self.tetto { return .tetto }
        // certe pagine "caricano" per sempre: dopo un po' conta quello che si vede
        if let c = caricaDa, ora - c < 15 { return .carica }
        if !m.leggibile { return .illeggibile }
        if m.scritto || nelRiquadro { return .scritto }
        return nil
    }

    /// Accesso, registrazione, password, pagamenti: si capisce anche dall'indirizzo, prima di guardare i campi.
    static func riservata(_ u: URL) -> Bool {
        if NavPolicy.blocked(u) { return true }
        if NavPolicy.matches(u.host ?? "", #"^(login|signin|auth|sso|idp|account|accounts|secure|pay|checkout|studio|appleid|idmsa)\."#) { return true }
        return NavPolicy.matches(u.path, #"(^|[/_.-])(log-?in|sign-?in|sign-?up|accedi|accesso|registrati|register|auth|oauth2?|sso|2fa|mfa|otp|password|passwd|checkout|cassa|pagamento|pagamenti|payment|payments|billing)([/_.-]|$)"#)
    }
}

/// Un clic dell'AI puo' far partire un invio o un'altra pagina con un po' di ritardo, quando la guida l'ha gia' presa
/// l'utente (o dopo Stop). Finche' lui non sceglie qualcosa nella pagina, quello che parte e' ancora roba dell'AI: non passa.
struct CodaAI {
    static let salto = 5.0      // secondi dall'ultima azione dell'AI per un cambio pagina
    static let invio = 15.0     // e per un invio: qui sbagliare costa di piu' (lo stesso numero sta in browser-agent.js)
    private var clic: Double?
    private var fermata = false

    /// L'AI sta per cliccare o scrivere.
    mutating func azione(_ ora: Double) { clic = ora; fermata = false }
    /// La pagina ha risposto: il clic parte adesso. Se intanto l'utente ha gia' scelto lui, non conta piu'.
    mutating func partita(_ ora: Double) { if clic != nil { clic = ora } }
    /// L'utente ha toccato, o Stop.
    mutating func ferma() { fermata = true }
    /// Un clic o un Invio vero dell'utente nella pagina, o una pagina nuova: da qui e' roba sua.
    mutating func chiudi() { clic = nil; fermata = false }

    /// `principale`: tutta la pagina e non un riquadro. Nei riquadri la scelta dell'utente non si vede: vale il tempo corto.
    func blocca(invio: Bool, principale: Bool, _ ora: Double) -> Bool {
        guard let clic else { return false }
        if invio { return ora - clic < (principale ? Self.invio : Self.salto) }
        return principale && fermata && ora - clic < Self.salto
    }
}
