import Foundation

/// I tasti dentro un messaggio che fa una domanda. Restano li', e si toccano, finche' la domanda e' aperta: anche con altri messaggi dopo,
/// e dopo aver chiuso l'app. Un tasto vale come scrivere la sua `frase` a quella domanda, e a nessun'altra.
struct TastiChat: Codable, Hashable {
    struct Voce: Codable, Hashable {
        var testo: String
        var frase: String
        /// Non e' una risposta: si puo' toccare quante volte si vuole ("Senti la voce").
        var resta: Bool? = nil
        init(_ testo: String, _ frase: String, resta: Bool? = nil) { self.testo = testo; self.frase = frase; self.resta = resta }
        init(_ testo: String) { self.init(testo, testo) }
    }
    /// Chi legge la risposta.
    enum Tipo: String, Codable { case domanda, istruzioni, lavoro, regole, studio, media, testo, impara, immagine, pagina, scheda, uscita, comando }
    var tipo: Tipo
    var voci: [Voce]
    /// Solo per `domanda`: che cosa si decide (Domande.swift).
    var cosa: Domande.Aperta.Cosa? = nil
    /// Solo per `pagina`: quella di cui si parlava.
    var rif: String? = nil
    /// Quello che hai scelto, scritto nel momento del tocco: un secondo tocco non trova piu' niente. "" = chiusa senza una scelta.
    var scelta: String? = nil

    init(_ tipo: Tipo, _ voci: [Voce], cosa: Domande.Aperta.Cosa? = nil, rif: String? = nil) { self.tipo = tipo; self.voci = voci; self.cosa = cosa; self.rif = rif }
    /// Quello che questa versione non conosce diventa una domanda chiusa: il messaggio si legge lo stesso.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let t = try? c.decode(Tipo.self, forKey: .tipo)
        tipo = t ?? .comando
        voci = t == nil ? [] : (try? c.decode([Voce].self, forKey: .voci)) ?? []
        cosa = try? c.decodeIfPresent(Domande.Aperta.Cosa.self, forKey: .cosa)
        rif = try? c.decodeIfPresent(String.self, forKey: .rif)
        scelta = try? c.decodeIfPresent(String.self, forKey: .scelta)
        if tipo == .domanda, cosa == nil { voci = [] }
    }
    func hash(into h: inout Hasher) { h.combine(tipo); h.combine(voci); h.combine(scelta) }

    static let si = "si'", no = "no", senti = "senti", fallo = "fallo", apri = "apri"
    static func siNo(_ tipo: Tipo, _ s: String = "Sì", _ n: String = "No") -> TastiChat { .init(tipo, [.init(s, si), .init(n, no)]) }
    static func comando(_ voci: Voce...) -> TastiChat { .init(.comando, voci) }

    /// I tasti di una domanda della chat. `canali`: per "su quale canale?"; `numeri`: le idee da scegliere.
    static func per(_ c: Domande.Aperta.Cosa, canali: [String] = [], numeri: [Int] = []) -> TastiChat {
        let v: [Voce]
        switch c {
        case .pubblica: v = [.init("Sì, pubblica", si), .init("Non pubblicarlo", no)]
        case .modifica: v = [.init("Sì, mettilo su YouTube", si), .init("Lascia stare", no)]
        case .pulisciTutto: v = [.init("Sì, pulisci tutto", si), .init("No", no)]
        case .componente: v = [.init("Sì, tienilo", si), .init("Solo in questo video", "solo qui"), .init("No, toglilo", no)]
        case .serve: v = [.init("Ti mando una foto", si), .init("Fai senza", "fai senza")]
        case .tuttoLui, .idea, .dettato: v = [.init("Sì", si), .init("No", no)]
        case .proposte where numeri.count == 1: v = [.init("Sì, fallo", "ok la \(numeri[0])"), .init("No", "no la \(numeri[0])"), .init("Decido dopo", "lascia stare")]
        case .proposte: v = numeri.prefix(6).map { .init("Sì alla \($0)", "ok la \($0)") } + [.init("Tutte", "tutte"), .init("Nessuna", "nessuna"), .init("Decido dopo", "lascia stare")]
        case .qualeCanale: v = canali.map { .init($0) }
        case .crea(let a, _) where a.name == "autopilota": v = a.value == "off" ? [.init("Sì, spegnilo", si), .init("No", no)] : [.init("Sì, accendilo", si), .init("No", no)]
        case .crea(let a, _) where a.value == PortaUtente.valore || a.field == PortaUtente.valore: v = [.init("Vai avanti lo stesso", si), .init("Lascia stare", no)]
        case .crea: v = [.init("Sì, fallo", si), .init("No", no)]
        }
        return .init(.domanda, v, cosa: c)
    }
}

/// I testi dell'app sono scritti con l'apostrofo ("perche'"): a schermo si vedono con l'accento. Solo queste parole intere; il testo salvato,
/// quello che confronta il codice e quello che scrivi tu restano com'erano.
enum Accenti {
    private static let parole: [String: String] = Dictionary(uniqueKeysWithValues: """
        perche perché, poiche poiché, finche finché, affinche affinché, benche benché, anziche anziché, dopodiche dopodiché, purche purché, ne né, piu più, puo può, gia già, giu giù, cio ciò, cosi così, e è, cioe cioè, pero però, percio perciò, si sì, la là, li lì, lunedi lunedì, martedi martedì, mercoledi mercoledì, giovedi giovedì, venerdi venerdì, meta metà, eta età, citta città, unita unità, novita novità, verita verità, realta realtà, qualita qualità, quantita quantità\
        , velocita velocità, modalita modalità, visibilita visibilità, possibilita possibilità, probabilita probabilità, pubblicita pubblicità, curiosita curiosità, originalita originalità, funzionalita funzionalità, profondita profondità, abilita abilità, capacita capacità, universita università, societa società, tonalita tonalità, difficolta difficoltà\
        , attivita attività, priorita priorità, identita identità, caffe caffè, menu menù, tribu tribù, virtu virtù, sara sarà, avra avrà, andra andrà, fara farà, potra potrà, dovra dovrà, verra verrà, dara darà, usera userà, prendera prenderà, chiedera chiederà, imparera imparerà, capira capirà, uscira uscirà, potro potrò, faro farò, saro sarò
        """.replacingOccurrences(of: "\n", with: "").split(separator: ",").map { x in let p = x.split(separator: " "); return (String(p[0]), String(p[1])) })
    private static let segno = try! NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}])([A-Za-z]+)['\u{2019}](?![\\p{L}\\p{N}'\u{2019}])")
    static func mostra(_ s: String) -> String {
        guard s.contains(where: { $0 == "'" || $0 == "\u{2019}" }) else { return s }
        let n = s as NSString, out = NSMutableString(string: s)
        for m in segno.matches(in: s, range: NSRange(location: 0, length: n.length)).reversed() {
            let w = n.substring(with: m.range(at: 1))
            guard let a = parole[w.lowercased()] else { continue }
            out.replaceCharacters(in: m.range, with: w.count > 1 && w == w.uppercased() ? a.uppercased() : w.first!.isUppercase ? a.prefix(1).uppercased() + a.dropFirst() : a)
        }
        return out as String
    }
}

/// Il tocco su un tasto, mentre si esegue: per chi legge la risposta quella domanda e' l'ultima cosa detta, finche' l'app non dice altro.
struct Tocco: Sendable { var messaggio: UUID, conversazione: UUID, ultimo: UUID? }
