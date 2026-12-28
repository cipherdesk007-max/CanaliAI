import Foundation

/// Le figure che il catalogo non ha, disegnate dall'AI sul telefono: il modello di testo descrive la cosa in inglese, il Pittore la disegna su fondo bianco,
/// Vision la ritaglia, RitaglioPulito toglie ombra e buchi, e l'occhio dice che cosa ci vede senza sapere che cosa doveva essere. Se non si riconosce si rifa' una volta sola, poi si torna alla foto libera.
/// Quella buona diventa un oggetto 3D vero, che l'occhio guarda da tre lati; se non viene, o adesso non si puo', un rilievo con la profondita'.
/// Qui la regia: modelli, Vision e rete arrivano da fuori, cosi' si prova senza telefono.
struct FiguraGenerata: Sendable {
    let chiedi: Giro.Chiedi
    /// PNG o JPEG, uno per descrizione e nello stesso ordine. Un errore = oggi non si puo' disegnare.
    var disegna: @Sendable (_ descrizioni: [String], _ seme: UInt64) async throws -> [Data]
    /// Ritaglio, occhio e riquadri delle parti: gli stessi delle foto libere.
    var foto: FotoCreata
    /// Una PNG grigia per figura (chiaro = vicino), con la stessa cornice del ritaglio (Render/Profondimetro.swift). Tutte insieme: il modello si apre una volta. nil = qui non si sa: la pagina gonfia la sagoma, come per le foto.
    var profondita: @Sendable (_ figure: [Scontorno]) async -> [Data?] = { $0.map { _ in nil } }
    /// Il disegno ritagliato -> un oggetto 3D visto da ogni lato (Agents/Scultore3D). Tutti insieme; nil di uno = non e' venuto, un errore = adesso non si puo' (modello, memoria, calore). nil = qui non si sa fare: resta il rilievo.
    var scolpisci: (@Sendable (_ figure: [(immagine: Data, maschera: Data)], _ seme: UInt64) async throws -> [Oggetto3D?])? = nil
    /// Tre viste di ogni oggetto, prese dalla pagina che fara' il video: tre quarti, fianco, dietro. [] = la pagina non l'ha disegnato. Senza le viste nessuno puo' guardarlo, e un 3D non guardato non si usa.
    var lati: (@Sendable (_ oggetti: [SoggettoCreato]) async -> [[Data]])? = nil
    /// Quelle gia' fatte: ogni oggetto si fa una volta sola.
    var tenute: CreatiInProva? = nil
    /// Quelle approvate dalla persona (vedi inTondo).
    var libreria: LibreriaCreati? = nil
    /// false = "Rifallo": quella di prima non si riusa, quella nuova si tiene.
    var riusa = true
    /// Il titolo della voce inglese di Wikipedia che parla della cosa. nil = niente rete o nessuna voce: si traduce e basta.
    var inglese: @Sendable (_ cosa: String) async -> String? = { _ in nil }
    /// Le immagini libere della cosa, gia' guardate (Riferimenti.swift): una voce per nome inglese. Servono a scegliere da che parte disegnarla. nil = qui non si puo'.
    var riferimenti: (@Sendable (_ nomi: [String]) async -> [Riferimenti.Esito])? = nil
    /// A telefono caldo non si rifa' un disegno che si riconosce gia'.
    var caldo: @Sendable () -> Bool = { false }
    var log: @Sendable (String) async -> Void = { _ in }

    static let lato = 512

    // MARK: che cosa disegnare

    /// Una cosa sola, descritta. `aspetto` in inglese; `parti` in italiano: diventano le parti che le frasi possono indicare.
    struct Descrizione: Hashable, Sendable { var cosa: String, inglese: String, dentro = false, aspetto = "", parti: [String] = []
        /// Di che colore e' di fuori. Serve solo a scegliere il fondo: a chi disegna non si dice.
        var colore = ""
        /// Vista da dietro (la serpentina del frigorifero): lo dice solo un'immagine libera, mai il modello di testo.
        var dietro = false
        /// Tutti i pezzi, anche quelli che da fuori non si nominano, e la voce inglese dove cercare le immagini.
        var pezzi: [Pezzo] = [], voce = ""
        var vista: Riferimenti.Vista { dentro ? .dentro : dietro ? .dietro : .fuori }
        /// Una cosa bianca su fondo bianco non si ritaglia: il frigorifero aveva perso meta' della porta.
        var chiara: Bool { (colore + " " + aspetto).range(of: #"\b(?:white|ivory|snowy|milky|porcelain)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    /// Un pezzo che la figura deve far vedere: in inglese per chi disegna, in italiano per le frasi.
    struct Pezzo: Hashable, Sendable { var inglese: String, italiano = "", posto = "", nascosto = false }
    // Una domanda corta per volta. Chiesto tutto insieme (nome, vista, aspetto, parti) il 4B sceglieva la vista a caso, inventava accessori e attaccava alla cosa mare, terra e luce;
    // chiesto di ogni pezzo se sta fuori o dentro, risponde giusto quasi sempre.
    static let system = "Prepari le figure di un video che spiega. Rispondi solo con le righe chieste."
    static let systemInglese = "You describe real objects to an illustrator. You know their true colours. Answer only with the requested lines."
    static let systemParola = "Answer with one word."
    static func promptPezzi(_ cosa: String, domanda: String, frasi: [String]) -> String {
        let voce = frasi.isEmpty ? "" : "\nMentre si vede la figura, la voce dice: " + frasi.prefix(3).map { "\"\($0)\"" }.joined(separator: " ")
        return "Un video spiega: \"\(domanda)\"\(voce)\nLa figura e' una cosa sola: \(cosa)." + """

        Scrivi tre righe:
        CAPIRE: che cosa deve capire chi guarda, in una frase corta
        PARTI: due o tre pezzi veri di \(cosa) che bisogna vedere per capirlo, prima quelli di cui parla la voce, separati da virgole
        PARTI IN INGLESE: gli stessi pezzi in inglese, separati da virgole
        """
    }
    /// `titolo`: la voce inglese di Wikipedia. Senza, "ape" e' diventata "chimpanzee" (in inglese ape e' una scimmia).
    static func promptNome(_ cosa: String, domanda: String, frasi: [String], titolo: String?) -> String {
        let voce = frasi.isEmpty ? "" : "\nThe narrator says: " + frasi.prefix(3).map { "\"\($0)\"" }.joined(separator: " "), pagina = titolo.map { " (its encyclopedia page: \($0))" } ?? ""
        return "A video explains: \"\(domanda)\"\(voce)\nThe picture shows one thing, in Italian: \"\(cosa)\"\(pagina)." + """

        Write two lines in English:
        NAME: the common English name of this thing, one to three words
        COLOUR: the main real colour and material of its outside, 2 to 5 words
        """
    }
    static func promptPosti(_ nome: String, domanda: String, pezzi: [String]) -> String {
        let elenco = pezzi.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: "\n")
        return "A video explains: \"\(domanda)\"\nThe picture shows one \(nome)." + """

        For each part write one line in English: number. name of the part | its real colour and material, at most 4 words | where it is in the \(nome), at most 6 words
        Example for a wine bottle: 1. cork | light brown bark | at the top of the neck
        Parts hidden inside still have a colour. Only for an invisible gas, a force, an electric charge or something too tiny for the naked eye write TINY as its colour.
        Parts of the \(nome):
        \(elenco)
        """
    }
    static func promptDentro(_ nome: String, _ p: Pezzo) -> String { "The \(p.inglese) of a \(nome) (\(p.posto)): is it on the outside, or hidden inside? Answer OUTSIDE or INSIDE." }

    /// "CHIAVE: valore" riga per riga; un elenco sotto la chiave vale come le virgole.
    static func righe(_ raw: String) -> [String: String] {
        var v: [String: String] = [:], ultima: String?
        for r in raw.replacingOccurrences(of: "*", with: "").split(separator: "\n") {
            let t = r.replacingOccurrences(of: #"^[\s\d.)#-]+"#, with: "", options: .regularExpression)
            if let k = t.firstIndex(of: ":"), case let nome = Scultura.piatto(String(t[..<k])), ["capire", "parti", "parti in inglese", "name", "colour", "color"].contains(nome) {
                ultima = v[nome] == nil ? nome : nil
                if ultima != nil { v[nome] = t[t.index(after: k)...].trimmingCharacters(in: .whitespaces) }
            } else if let u = ultima, !t.isEmpty { v[u] = v[u]!.isEmpty ? t : v[u]! + ", " + t }
        }
        return v
    }
    /// Quello che a occhio nudo non si vede non si disegna: verrebbe un simbolo, o una scritta.
    private static let invisibile = #"\btiny$|\b(?:invisible|colou?rless gas|microscopic|electrons?|protons?|particles?|energy|molecules?|not visible|none|n/a|varies|various|varied)\b"#
    private static let interno = #"\b(?:inside|within|beneath|underneath|inner|deep|in the (?:center|centre|middle|core))\b"#
    private static func c(_ s: String, _ re: String) -> Bool { s.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }
    /// Le parti scelte dal modello, con lo stesso posto nei due elenchi.
    static func pezzi(_ v: [String: String], nome: String) -> [Pezzo] {
        func lista(_ s: String?) -> [String] { (s ?? "").split(whereSeparator: { ",;".contains($0) }).map { $0.replacingOccurrences(of: #"\s*\(.*$"#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .\"")).lowercased() } }
        let it = lista(v["parti"]); var P: [Pezzo] = []
        for (i, p) in lista(v["parti in inglese"]).enumerated() where p.count > 2 && p != nome && P.count < 3 && !P.contains(where: { $0.inglese == p }) { P.append(.init(inglese: p, italiano: i < it.count ? it[i] : "")) }
        return P
    }
    /// "1. piston | silver steel | inside the cylinder": dove sta ogni pezzo. Chi non ha la sua riga o non si vede a occhio nudo si toglie.
    static func colPosto(_ P: [Pezzo], _ raw: String) -> [Pezzo] {
        var u: [Int: [String]] = [:]
        for r in raw.split(separator: "\n") {
            let t = r.drop { !$0.isNumber }
            guard let n = Int(t.prefix { $0.isNumber }), u[n] == nil else { continue }
            u[n] = t.drop { $0.isNumber }.split(separator: "|").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .*)")).lowercased() }
        }
        return P.enumerated().compactMap { i, p in
            guard let x = u[i + 1], x.count >= 3, !c(p.inglese + " " + x[1], invisibile) else { return nil }
            var q = p; q.posto = x[2]; return q
        }
    }
    /// La descrizione come la vuole `leggi`. Da dove si guarda lo decidono i pezzi, non un parere sull'insieme; fuori non si nominano quelli nascosti, chi disegna li metterebbe in vista.
    /// Si dicono solo i nomi. MISURATO, stessi pezzi e stesso seme: coi colori e i posti l'ape perdeva le ali, il Colosseo era di due colori e il camaleonte aveva cinque zampe; coi soli nomi erano giusti. Anche la forma detta a parole rovina (camaleonte: una rana).
    static func descritta(_ nome: String, _ P: [Pezzo], frasi: [String], apri: Bool = false) -> String {
        let dentro = P.filter(\.nascosto).count, taglia = apri || dentro * 2 > P.count || dentro >= 2 || frasi.contains { " \(Scultura.piatto($0)) ".contains(" all interno ") }
        let fuori = P.filter { !$0.nascosto }, V = taglia || fuori.isEmpty ? P : fuori, nomi = V.map { pulito($0.inglese) }.filter { !$0.isEmpty }.joined(separator: ", ")
        return "NOME: \(nome)\nVISTA: \(taglia ? "DENTRO" : "FUORI")\nASPETTO: \(nomi.isEmpty ? "" : (taglia ? "Inside: " : "Clearly visible: ") + nomi)\nPARTI: \(V.map(\.italiano).filter { !$0.isEmpty }.joined(separator: ", "))"
    }
    /// Dalla cosa alla descrizione: che cosa si deve capire, quali pezzi, se stanno fuori o dentro. nil = non si capisce che cosa disegnare, o non si disegna.
    func descrivi(_ r: Richiesta, domanda: String) async throws -> Descrizione? {
        guard !Self.vietata(r.cosa) else { return nil }
        func chi(_ s: String, _ p: String, _ tetto: Int) async throws -> String { try await chiedi("Scultore", s, p, .init(tetto: tetto, temperatura: 0)) }
        let titolo = await inglese(r.cosa), v = Self.righe(try await chi(Self.system, Self.promptPezzi(r.cosa, domanda: domanda, frasi: r.frasi), 130))
        let n = Self.righe(try await chi(Self.systemInglese, Self.promptNome(r.cosa, domanda: domanda, frasi: r.frasi, titolo: titolo), 50))
        let nome = (n["name"] ?? titolo ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .\"'")).lowercased()
        var P = Self.pezzi(v, nome: nome)
        if !P.isEmpty { P = Self.colPosto(P, try await chi(Self.systemInglese, Self.promptPosti(nome, domanda: domanda, pezzi: P.map(\.inglese)), 130)) }
        for i in P.indices {
            if Self.c(P[i].posto, Self.interno) { P[i].nascosto = true } else { P[i].nascosto = try await chi(Self.systemParola, Self.promptDentro(nome, P[i]), 4).uppercased().contains("INSIDE") }
        }
        var d = Self.leggi(Self.descritta(nome, P, frasi: r.frasi), cosa: r.cosa, frasi: r.frasi)
        d?.colore = n["colour"] ?? n["color"] ?? ""
        d?.pezzi = P; d?.voce = titolo ?? nome
        return d
    }
    /// La stessa cosa dalla parte che le immagini libere fanno vedere. Da dietro si nominano solo i pezzi visti li'.
    static func girata(_ d: Descrizione, _ s: Riferimenti.Scelta, frasi: [String]) -> Descrizione {
        guard s.vista != d.vista, s.vista != .fuori else { return d }
        // chi parla dice "all'interno": da dietro non si vedrebbe
        if s.vista == .dietro, d.dentro, frasi.contains(where: { " \(Scultura.piatto($0)) ".contains(" all interno ") }) { return d }
        let P = s.vista == .dentro ? d.pezzi : d.pezzi.filter { s.pezzi.contains($0.inglese) }.map { var p = $0; p.nascosto = false; return p }
        guard var n = leggi(descritta(d.inglese, P, frasi: [], apri: s.vista == .dentro), cosa: d.cosa) else { return d }
        n.inglese = d.inglese; n.dietro = s.vista == .dietro; n.colore = d.colore; n.pezzi = P; n.voce = d.voce
        return n
    }

    /// Lo stile e' uno per tutto il video, e per tutti i video: figure diverse devono sembrare dello stesso autore. Si dice quello che si vuole: scrivere "niente scritte" a questi modelli le fa comparire.
    static let stile = "Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, isolated on a pure white seamless background"
    static let intera = "the entire object centered and fully visible with empty margin on every side"
    /// `grigio`: per le cose chiare, e quando la sagoma non si e' staccata dal bianco.
    static func testo(_ d: Descrizione, piu: String? = nil, grigio: Bool? = nil, capo mio: String? = nil) -> String {
        let stile = grigio ?? d.chiara ? Self.stile.replacingOccurrences(of: "pure white", with: "plain medium gray") : Self.stile
        let capo = mio ?? Riferimenti.capo(d.vista, d.inglese) ?? (d.dentro ? "Detailed textbook cutaway illustration of a single \(d.inglese), side view, half of it removed so the whole inside is exposed, \(intera)" : "A single \(d.inglese), \(intera), slight three-quarter view")
        return [capo, piu, d.aspetto.isEmpty ? nil : d.aspetto, stile]
            .compactMap { $0.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) } }.joined(separator: ". ") + "."
    }

    /// Persone, marchi, personaggi: la prima rete e' la domanda di Creatore.vietato, questa e' la seconda e non dipende da un modello.
    static let marchi = #"\b(?:iphone|ipad|macbook|playstation|xbox|nintendo|lego|barbie|ferrari|lamborghini|porsche|coca[ -]?cola|pepsi|nike|adidas|disney|pok[eé]mon|pikachu|mickey|topolino|super ?mario|spider-?man|batman|superman|harry potter|hello kitty|star wars|mc ?donald'?s?|ikea|google|facebook|instagram|tiktok|youtube|whatsapp|netflix|rolex|gucci|logo|logos|marchio|brand|trademark|mascot|mascotte|superhero|supereroe|cartoon character|movie character)\b"#
    static let gente = #"\b(?:man|woman|men|women|boy|boys|girl|girls|child|children|kid|kids|baby|person|people|celebrity|president|singer|actor|actress|politician|athlete|portrait|selfie|uomo|donna|uomini|donne|bambin[oaie]|ragazz[oaie]|persona|persone|gente|presidente|cantante|attore|attrice)\b"#
    static func vietata(_ s: String) -> Bool { [marchi, gente].contains { s.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil } }
    /// Scritte e cose attorno: nella descrizione farebbero comparire proprio quelle.
    private static let attorno = #"\b(?:text|letters?|labels?|labell?ed|words?|captions?|writing|inscriptions?|numbers|numerals|arrows?|diagram|background|shadows?|table|pedestal|scene|landscape|surrounded|holding|held|sea|ocean|underwater|water|waves?|splash\w*|foam|ground|floor|grass|soil|sand|sky|platform|plinth|podium|floating|rushing|moving|swimming|flying|(?:resting|standing|sitting|placed|mounted) (?:on|in|upon)|sunlight|sunlit|rendered)\b"#
    private static let nomiPropri: Set = ["Earth", "Moon", "Sun", "Mercury", "Venus", "Mars", "Jupiter", "Saturn", "Uranus", "Neptune", "Pluto", "Milky", "Way", "DNA", "RNA", "LED", "I", "V", "L", "Roman", "Egyptian", "Greek"]
    /// Un pezzo di descrizione che nomina una persona, una marca o una scritta si toglie; il resto vale. Una maiuscola in mezzo alla frase e' quasi sempre un nome proprio.
    static func pulito(_ s: String) -> String {
        var fuori: [String] = [], lungo = 0
        for frase in s.replacingOccurrences(of: #"[*"_`]"#, with: "", options: .regularExpression).split(whereSeparator: { ".;\n".contains($0) }) {
            let pezzi = frase.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.enumerated().filter { k, p in
                let w = p.split(separator: " ")
                return !p.isEmpty && !vietata(p) && p.range(of: attorno, options: [.regularExpression, .caseInsensitive]) == nil
                    && !w.enumerated().contains { i, x in i + k > 0 && x.first?.isUppercase == true && !nomiPropri.contains(x.trimmingCharacters(in: .punctuationCharacters)) }
            }.map(\.element)
            let t = pezzi.joined(separator: ", ")
            if !t.isEmpty, lungo + t.count <= 300 { fuori.append(t); lungo += t.count }
        }
        return fuori.joined(separator: ". ")
    }
    /// nil = non si capisce che cosa disegnare, o e' una cosa che non si disegna.
    static func leggi(_ raw: String, cosa: String, frasi: [String] = []) -> Descrizione? {
        var v: [String: String] = [:]
        for r in raw.split(separator: "\n") {
            let t = r.replacingOccurrences(of: #"^[\s\d.)*#-]+"#, with: "", options: .regularExpression)
            guard let k = t.firstIndex(of: ":"), case let nome = Scultura.piatto(String(t[..<k])), ["nome", "vista", "aspetto", "parti"].contains(nome), v[nome] == nil else { continue }
            v[nome] = t[t.index(after: k)...].trimmingCharacters(in: CharacterSet(charactersIn: " *"))
        }
        var n = (v["nome"] ?? "").replacingOccurrences(of: #"^(?:an?|the)\s+|\s*\(.*$|[."'].*$"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        n = n.split(separator: " ").map { nomiPropri.contains(String($0)) ? String($0) : $0.lowercased() }.joined(separator: " ")
        guard n.range(of: #"^[A-Za-z][A-Za-z -]{1,38}[A-Za-z]$"#, options: .regularExpression) != nil, n.split(separator: " ").count <= 4, !vietata(n), !vietata(cosa) else { return nil }
        let id = Scultura.id(cosa), parti = (v["parti"] ?? "").split(whereSeparator: { ",;".contains($0) }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .*")).lowercased() }.filter { (3...30).contains($0.count) && Scultura.id($0) != id && !vietata($0) }
        let dentro = Scultura.piatto(v["vista"] ?? "").hasPrefix("dentro") || frasi.contains { " \(Scultura.piatto($0)) ".contains(" all interno ") }
        return .init(cosa: cosa, inglese: n, dentro: dentro, aspetto: pulito(v["aspetto"] ?? ""), parti: Array(parti.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(4)))
    }

    // MARK: il giudizio

    enum Difetto: Hashable, Sendable {
        case sagoma, bucata, tagliata, piccola, aPezzi, persona, scritte, attorno(String), altro(String)
        var dice: String {
            switch self {
            case .sagoma: "non si stacca dal fondo"
            case .bucata: "la sagoma ha un buco dove dovrebbe essere piena"
            case .attorno(let x): "attorno o sotto c'e' dell'altro (\(x))"
            case .tagliata: "e' tagliata dal bordo"
            case .piccola: "e' troppo piccola"
            case .aPezzi: "e' fatta di pezzi staccati"
            case .persona: "c'e' una persona"
            case .scritte: "c'e' una scritta o un marchio"
            case .altro(let x): x.isEmpty ? "non si riconosce" : "alla cieca ci vede \"\(x)\""
            }
        }
    }
    /// Quello che dice Vision, prima di accendere l'occhio. Su fondo bianco una cosa intera non tocca mai il bordo.
    static func difetto(_ s: Scontorno) -> Difetto? {
        if s.volti > 0 || s.persone > 0 { return .persona }
        if s.area > 0.92 { return .sagoma }
        if s.bordi > 0 { return .tagliata }
        if s.area < 0.04 || s.lato < 180 { return .piccola }
        if s.unico < 0.72 { return .aPezzi }
        if let g = s.guasto { return g == .buchi ? .bucata : .sagoma }
        return s.testo > 0.02 ? .scritte : nil
    }
    /// La descrizione per il secondo e ultimo tentativo. Se non si riconosceva si toglie quello che aveva aggiunto il modello: il nome da solo da' la forma che tutti hanno in mente.
    static func corretta(_ d: Descrizione, _ x: Difetto) -> String {
        var n = d
        func testo(_ e: Descrizione, piu: String, grigio: Bool = d.chiara) -> String { Self.testo(e, piu: piu, grigio: grigio) }
        switch x {
        case .sagoma: return testo(d, piu: "Strong clear outline, well separated from the empty background", grigio: true)
        case .bucata: return testo(d, piu: "One solid object, every surface closed and continuous", grigio: true)
        // il sottomarino col suo pezzo di mare: si chiede di vederlo da sotto, senza nominare quello che non si vuole
        case .attorno: return testo(d, piu: "Only the \(d.inglese) itself, suspended in empty space, its full underside visible")
        case .tagliata: return testo(d, piu: "Seen from further away, small enough to leave wide empty space all around it")
        case .piccola: return testo(d, piu: "Seen close, filling most of the frame")
        case .aPezzi: return testo(d, piu: "One solid connected object")
        case .persona: n.aspetto = ""; return testo(n, piu: "Only the object, alone")
        case .scritte: n.aspetto = ""; return testo(n, piu: "Every surface completely smooth and blank")
        case .altro: n.aspetto = ""; return testo(n, piu: "The classic, most typical \(d.inglese), instantly recognizable, its characteristic shape clearly visible")
        }
    }

    /// Quello che la rete 3D scolpirebbe insieme all'oggetto.
    static func domandaAttorno(_ cosa: String) -> String { "Oltre a \(SoggettoCreato.conArticolo(cosa)), sotto o attorno si vede altro: acqua, terreno, un piedistallo, un'ombra? Rispondi NO, oppure SI e che cosa." }
    private static let estranei = ["acqua", "mare", "onde", "onda", "schiuma", "terreno", "terra", "suolo", "erba", "sabbia", "prato", "neve", "pavimento", "piedistallo", "basamento", "piattaforma", "supporto", "tavolo", "ombra", "roccia", "rocce"]
    /// Vale solo se dice che cosa, e se non e' un pezzo della cosa: il supporto di un microscopio e' suo.
    static func attorno(_ r: String, _ d: Descrizione) -> Difetto? {
        let t = Scultura.piatto(String(r.prefix(200))).split(separator: " ").map(String.init)
        guard t.first == "si" else { return nil }
        let sue = ([d.cosa] + d.parti).flatMap { Scultura.piatto($0).split(separator: " ").map(String.init) }
        return estranei.first { e in t.contains(e) && !sue.contains { Catalogo.nomina($0, e) } }.map { .attorno($0) }
    }

    /// Come e' andata con una figura. `passata`: tutte le domande fatte, e nessuna la boccia.
    final class Giudizio: @unchecked Sendable {      // lo tocca una risposta alla volta
        var no: Difetto?, passata = false
        /// Che cosa ci vede alla cieca, e se somiglia al riferimento: solo per uno spaccato o una vista da dietro.
        var visto = "", confronto: String?
        let parti = FotoCreata.PartiTrovate()
        init(_ x: Difetto?) { no = x }
    }
    /// Prima Vision, poi l'occhio alla cieca: una figura che non si riconosce da sola non si mostra. Tutte le domande di tutte le figure in un giro solo: aprire il modello che guarda costa piu' che rispondere.
    /// Chi non e' ne' passata ne' bocciata non e' stata guardata fino in fondo: senza nessuno che la guardi una figura inventata non si usa. `fermata` dice perche'.
    /// `riferimenti`: per ogni figura l'immagine libera che ne ha deciso la vista, se c'e'.
    func giudica(_ F: [(d: Descrizione, s: Scontorno?)], riferimenti: [Data?] = []) async throws -> (esiti: [Giudizio], fermata: String?) {
        enum Chiede { case cieca, intera, attorno, marchio, parti, pezzi, confronto }
        let G = F.map { x in Giudizio(x.s.map(Self.difetto) ?? .sagoma) }
        var lavori: [(f: Int, che: Chiede, s: Scontorno)] = [], viste: [FotoCreata.Vista] = []
        for (i, x) in F.enumerated() where G[i].no == nil {
            guard let s = x.s else { continue }
            func metti(_ c: Chiede, _ v: FotoCreata.Vista) { lavori.append((i, c, s)); viste.append(v) }
            metti(.cieca, .init(jpeg: [s.daGuardare], domanda: FotoCreata.domandaCiecaInglese, tetto: 12))
            // di uno spaccato manca per forza meta': quella domanda vale solo per una cosa intera
            if x.d.vista == .fuori { metti(.intera, .init(jpeg: [s.daGuardare], domanda: FotoCreata.domanda(x.d.cosa), tetto: 32)) }
            metti(.attorno, .init(jpeg: [s.daGuardare], domanda: Self.domandaAttorno(x.d.cosa), tetto: 20))
            metti(.marchio, .init(jpeg: [s.daGuardare], domanda: FotoCreata.domandaMarchio, tetto: 20))
            metti(.parti, foto.chiedeParti(x.d.cosa, s, x.d.parti))
            // per ultime: se chi guarda si ferma prima, la figura vale lo stesso
            if x.d.vista != .fuori, !x.d.pezzi.isEmpty {
                metti(.pezzi, .init(jpeg: [s.daGuardare], domanda: Riferimenti.domandaCieca, tetto: 40))
                if riferimenti.indices.contains(i), let r = riferimenti[i] { metti(.confronto, .init(jpeg: [r, s.daGuardare], domanda: Riferimenti.domandaConfronto, tetto: 4)) }
            }
        }
        guard !viste.isEmpty else { return (G, nil) }
        let L = lavori, O = foto, D = F.map(\.d)
        do {
            let fermata = try await foto.guardaInsieme(viste, serve: { G[L[$0].f].no == nil }) { n, seconda, r in
                let g = G[L[n].f], d = D[L[n].f], s = L[n].s
                switch L[n].che {
                case .cieca:
                    if seconda {
                        let i = FotoCreata.riconosciuto(r, parole: SoggettoCreato.parole(d.cosa))
                        if !i.ok || FotoCreata.pezzo(i.nome, di: [d.cosa]) { g.no = .altro(String(i.nome.lowercased().prefix(40))) }
                    } else if !FotoCreata.inglese(FotoCreata.riconosciuto(r, parole: []).nome, d.inglese) {
                        // un sinonimo in inglese non e' un errore: si chiede anche in italiano
                        return .init(jpeg: [s.daGuardare], domanda: FotoCreata.domandaCieca, tetto: 12)
                    }
                case .intera:
                    let e = FotoCreata.risposta(r, cosa: d.cosa, altri: [d.inglese])
                    if !e.ok {
                        let l = r.split(separator: "\n").map { Scultura.piatto(String($0).replacingOccurrences(of: #"^\s*[1234][.):]\s*"#, with: "", options: .regularExpression)) }.filter { !$0.isEmpty }
                        g.no = l.count > 3 && l[3].hasPrefix("si") ? .persona : l.count > 2 && l[1].hasPrefix("si") && l[2].hasPrefix("no") ? .tagliata : .altro(String(e.nome.lowercased().prefix(40)))
                    }
                case .attorno: g.no = Self.attorno(r, d)
                case .marchio: if FotoCreata.haMarchio(r) { g.no = .scritte } else { g.passata = true }
                case .parti: return seconda ? g.parti.conferma(r) : O.pezzi(r, d.cosa, s, g.parti)
                case .pezzi: g.visto = r.trimmingCharacters(in: .whitespacesAndNewlines)
                case .confronto: g.confronto = Riferimenti.confronto(r)
                }
                return nil
            }
            return (G, fermata)
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            return (G, error.localizedDescription)
        }
    }

    // MARK: la catena

    /// Una cosa da disegnare e le frasi che la nominano.
    struct Richiesta: Hashable, Sendable { var cosa: String, frasi: [String] = [] }

    /// Una figura che si riconosce, prima di darle la terza dimensione. `s` = il ritaglio appena fatto; nil = era gia' in casa. `approvata` = sta nella libreria.
    private struct Buona { var d: Descrizione, x: SoggettoCreato, immagine: Data, maschera: Data, s: Scontorno?, approvata = false }

    /// Prima di disegnare guarda come la cosa e' fatta davvero, e se serve la gira: aperta o da dietro. La ragione va nel diario. Senza rete, col telefono caldo o senza immagini adatte resta la vista scelta dai pezzi.
    private func guardaPrima(_ D: [Descrizione], frasi: [String: [String]]) async -> [(d: Descrizione, foto: Data?)] {
        let quali = D.indices.filter { !D[$0].pezzi.isEmpty && !D[$0].voce.isEmpty }
        guard let riferimenti, !quali.isEmpty else { return D.map { ($0, nil) } }
        var out: [(d: Descrizione, foto: Data?)] = D.map { ($0, nil) }
        for (i, e) in zip(quali, await riferimenti(quali.map { D[$0].voce })) {
            let d = D[i]
            guard !e.guardate.isEmpty else { await log("\(d.cosa): nessuna immagine libera guardata prima di disegnare (\(e.perche ?? "non ne ho trovate")). Scelgo io: \(d.vista.dice)"); continue }
            for g in e.guardate { await log("\(d.cosa): ho guardato \"\(g.t.titolo)\" (\(g.t.licenza), solo per capire com'e' fatta) e ci ho visto: \(g.visto.prefix(140))") }
            guard let s = Riferimenti.scegli(e.guardate, pezzi: d.pezzi.map { ($0.inglese, $0.nascosto) }) else { await log("\(d.cosa): in nessuna si vedono i pezzi che servono (\(d.pezzi.map(\.inglese).joined(separator: ", "))), aperta o da dietro. Resta \(d.vista.dice)"); continue }
            let n = Self.girata(d, s, frasi: frasi[d.cosa] ?? []), nomi = d.pezzi.filter { s.pezzi.contains($0.inglese) }.map { $0.italiano.isEmpty ? $0.inglese : $0.italiano }.joined(separator: ", ")
            await log("\(d.cosa): in \"\(s.quale.t.titolo)\" si vede \(nomi), quindi \(n.vista == d.vista ? "resta" : "cambio e la disegno") \(n.vista.dice)")
            out[i] = (n, n.vista == s.vista ? s.quale.immagine : nil)
        }
        return out
    }

    /// cosa -> soggetto pronto. Quelle che mancano non sono venute bene: per loro si va avanti come prima. Tutti i disegni insieme, e poi tutti i 3D: ogni caricamento di un modello costa.
    func crea(_ R: [Richiesta], domanda: String, seme: UInt64) async throws -> [String: SoggettoCreato] {
        var D: [Descrizione] = [], out: [String: SoggettoCreato] = [:], buone: [Buona] = []
        for r in R.prefix(SoggettoCreato.maxCreati) {
            guard let d = try await descrivi(r, domanda: domanda) else { await log("\(r.cosa): non la disegno, dalla descrizione non si capisce che cosa fare o e' una persona o un marchio"); continue }
            guard riusa, let g = tenute?.gia(d) else { D.append(d); continue }
            out[d.cosa] = g.s
            await log("\(d.cosa): l'avevo gia' \(g.s.via == .macchie ? "in 3D" : "disegnata"), riuso quella")
            if !g.finita, let f = g.s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) { buone.append(.init(d: d, x: g.s, immagine: i, maschera: m, s: nil)) }
        }
        // la vista di prima resta da parte: se girata non si riconosce, il secondo tentativo torna li'
        let viste0 = Dictionary(D.map { ($0.cosa, $0) }) { a, _ in a }
        var foto0: [String: Data] = [:], disegni: [Descrizione] = [], riserva: [String: Buona] = [:]
        for x in await guardaPrima(D, frasi: Dictionary(R.map { ($0.cosa, $0.frasi) }) { a, _ in a }) {
            if let f = x.foto { foto0[x.d.cosa] = f }
            // con la vista nuova potrei averla gia'
            if x.d.vista != .fuori, let v = viste0[x.d.cosa]?.vista, v != x.d.vista, riusa, let g = tenute?.gia(x.d) {
                out[x.d.cosa] = g.s
                await log("\(x.d.cosa): l'avevo gia' disegnata \(x.d.dentro ? "aperta" : "da dietro"), riuso quella")
                if !g.finita, let f = g.s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) { buone.append(.init(d: x.d, x: g.s, immagine: i, maschera: m, s: nil)) }
            } else { disegni.append(x.d) }
        }
        var giro: [(d: Descrizione, testo: String)] = disegni.map { ($0, Self.testo($0)) }
        disegni: for prova in 0..<2 where !giro.isEmpty {
            try Task.checkCancellation()
            await log((prova == 0 ? "disegno " : "ridisegno ") + giro.map(\.d.cosa).joined(separator: ", "))
            var rifare: [(d: Descrizione, testo: String)] = []
            do {
                let I = try await disegna(giro.map(\.testo), seme &+ UInt64(prova) &* 7919)
                guard I.count == giro.count else { throw ErroreGiro.nonRiuscito("il disegnatore ha dato \(I.count) figure invece di \(giro.count)") }
                var viste: [(d: Descrizione, s: Scontorno?)] = []
                for (g, i) in zip(giro, I) { try Task.checkCancellation(); viste.append((g.d, await foto.scontorna(i))) }
                let (esiti, fermata) = try await giudica(viste, riferimenti: viste.map { foto0[$0.d.cosa] })
                for (v, e) in zip(viste, esiti) {
                    if let no = e.no {
                        if riserva[v.d.cosa] != nil { await log("\(v.d.cosa): la seconda non va (\(no.dice)), tengo la prima"); continue }
                        await log("\(v.d.cosa): \(no.dice)" + (prova == 0 && fermata == nil ? ", la rifaccio" : ", la lascio perdere"))
                        var d = v.d
                        if case .altro = no, let p = viste0[d.cosa], p.vista != d.vista {
                            if prova == 0, fermata == nil { await log("\(d.cosa): \(d.vista.dice) non si riconosce, torno a disegnarla \(p.vista.dice)") }
                            d = p; foto0[d.cosa] = nil
                        }
                        rifare.append((d, Self.corretta(d, no)))
                    } else if e.passata, let s = v.s {
                        await log("\(v.d.cosa): disegnata dall'AI, si riconosce" + (e.parti.candidate.isEmpty ? "" : " (\(e.parti.dice))"))
                        let x = Self.soggetto(v.d, s, e.parti.buone), b = Buona(d: v.d, x: x, immagine: s.immagine, maschera: s.maschera, s: s)
                        let chiesti = v.d.pezzi.map(\.inglese), visti = Riferimenti.visti(e.visto, chiesti), ciHaVisto = !e.visto.isEmpty && Riferimenti.haRisposto(e.visto)
                        if ciHaVisto { await log("\(v.d.cosa): nel disegno, \(v.d.vista.dice), ci vedo: \(e.visto.prefix(140)). " + (visti.isEmpty ? "Nessuno dei pezzi chiesti (\(chiesti.joined(separator: ", ")))" : "Dei pezzi chiesti c'e': \(visti.joined(separator: ", "))") + (e.confronto.map { ". Confronto con l'immagine libera, solo per saperlo: \($0)" } ?? "")) }
                        if riserva[v.d.cosa] != nil {
                            if visti.isEmpty { await log("\(v.d.cosa): rifatta, ma i pezzi non si vedono nemmeno qui: tengo la prima"); continue }
                            riserva[v.d.cosa] = nil
                            await log("\(v.d.cosa): rifatta, adesso i pezzi si vedono: tengo questa")
                        } else if ciHaVisto, visti.isEmpty, prova == 0, fermata == nil {
                            if caldo() { await log("\(v.d.cosa): la rifarei, ma il telefono e' caldo: tengo questa") }
                            else {
                                await log("\(v.d.cosa): la rifaccio una volta sola, chiedendo meglio i pezzi, e tengo la migliore")
                                riserva[v.d.cosa] = b
                                let nomi = chiesti.map(Self.pulito).filter { !$0.isEmpty }
                                rifare.append((v.d, Self.testo({ var n = v.d; n.aspetto = ""; return n }(), capo: Riferimenti.capoRifatto(v.d.vista, v.d.inglese, nomi))))
                            }
                        }
                        out[v.d.cosa] = x; tenute?.conserva(v.d, x); tenute?.segna(v.d, 0)       // da qui non si perde piu', anche se l'app si chiude; disegno nuovo, tentativi di 3D da capo
                        if riserva[v.d.cosa] == nil { buone.append(b) }
                    }
                }
                // chi guarda si e' fermato (caldo, memoria, un guasto): ridisegnare non serve, nessuno guarderebbe quelle nuove
                if let f = fermata { await log("non ho finito di guardare le figure: \(f)"); break disegni }
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                await log("non riesco a disegnare: \(error.localizedDescription)")
                break
            }
            giro = rifare
        }
        // quelle tenute da parte: la seconda non era meglio, o non si e' potuta fare
        buone += riserva.sorted { $0.key < $1.key }.map(\.value)
        try await terzaDimensione(buone, seme: seme, &out)
        return out
    }

    /// Le figure piatte gia' approvate, magari prima di avere lo Scultore: la prima volta che servono in un video nuovo si prova a farne il 3D dallo stesso disegno, con lo stesso giudizio.
    /// Quello che viene aspetta l'approvazione come ogni altro 3D, e in libreria intanto resta il disegno; quello che non viene resta com'e'. Le chiavi sono quelle che arrivano.
    func inTondo(_ S: [String: SoggettoCreato], seme: UInt64) async throws -> [String: SoggettoCreato] {
        guard scolpisci != nil, lati != nil, let libreria else { return S }
        var out = S, buone: [Buona] = [], fatte: [String: SoggettoCreato] = [:]
        for (k, s) in S.sorted(by: { $0.key < $1.key }) where s.via == .foto && s.generata && libreria.ha(s) {
            guard let en = s.inglese, let f = s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) else { continue }
            let d = Descrizione(cosa: s.nome, inglese: en, parti: s.parti.map(\.dice))
            if let g = tenute?.gia(d), g.s.via == .macchie { out[k] = g.s; await log("\(s.nome): l'avevo gia' in 3D, uso quello"); continue }
            if libreria.tentativi(s.chiave) < LibreriaCreati.tentativi3D { buone.append(.init(d: d, x: s, immagine: i, maschera: m, s: nil, approvata: true)) }
        }
        try await terzaDimensione(buone, seme: seme, &fatte)
        for (k, s) in S { if let t = fatte[s.nome], t.chiave == s.chiave { out[k] = t } }
        return out
    }

    /// Un tentativo di 3D non riuscito, scritto accanto al disegno da cui veniva.
    private func segna(_ b: Buona, basta: Bool = false) {
        let prima = b.approvata ? libreria?.tentativi(b.x.chiave) : tenute?.tentativi(b.d), n = basta ? LibreriaCreati.tentativi3D : (prima ?? 0) + 1
        if b.approvata { libreria?.segna(b.x.chiave, n) } else { tenute?.segna(b.d, n) }
    }

    /// Prima il 3D vero; chi non ci arriva prende il rilievo con la profondita'; senza nemmeno quella la pagina gonfia la sagoma.
    private func terzaDimensione(_ B: [Buona], seme: UInt64, _ out: inout [String: SoggettoCreato]) async throws {
        guard !B.isEmpty else { return }
        if let scolpisci, let lati {
            do {
                await log("faccio in 3D " + B.map(\.d.cosa).joined(separator: ", "))
                let O = try await scolpisci(B.map { ($0.immagine, $0.maschera) }, seme)
                guard O.count == B.count else { throw ErroreGiro.nonRiuscito("ho avuto \(O.count) oggetti invece di \(B.count)") }
                B.forEach { segna($0) }      // la fatica e' fatta: se il 3D non arriva in fondo (non valido, la pagina non lo mostra, nessuno lo guarda) conta come un tentativo
                let T = zip(B, O).compactMap { b, o in o.flatMap { SoggettoCreato.tondo(b.x, $0) }.map { (b: b, x: $0) } }
                for b in B where !T.contains(where: { $0.b.d == b.d }) { await log("\(b.d.cosa): il 3D non e' venuto, tengo la figura") }
                if !T.isEmpty {
                    try Task.checkCancellation()
                    let V = await lati(T.map(\.x)), (esiti, fermata) = try await giudicaTondi(T.map(\.b.d), V)
                    for (t, e) in zip(T, esiti) {
                        if let no = e.no { segna(t.b, basta: true); await log("\(t.b.d.cosa): il 3D non va bene, \(no.dice): tengo la figura") }
                        else if e.passata { out[t.b.d.cosa] = t.x; tenute?.conserva(t.b.d, t.x); await log("\(t.b.d.cosa): fatto in 3D, si riconosce da ogni lato") }
                        else { await log("\(t.b.d.cosa): nessuno ha potuto guardare il 3D, tengo la figura") }
                    }
                    if let f = fermata { await log("non ho finito di guardare gli oggetti 3D: \(f)") }
                }
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                await log("niente 3D: \(error.localizedDescription). Uso le figure")
            }
        }
        let piatte = B.filter { out[$0.d.cosa]?.via != .macchie }, nuove = piatte.filter { $0.s != nil }
        let mappe = nuove.isEmpty ? [] : await profondita(nuove.compactMap(\.s))
        try Task.checkCancellation()
        for (k, b) in nuove.enumerated() where mappe.indices.contains(k) {
            var x = b.x
            x.foto?.profondita = mappe[k].map { "data:image/png;base64," + $0.base64EncodedString() }
            // una mappa che non passerebbe il controllo non fa perdere la figura
            if SoggettoCreato.guasti([x.chiave: x]).isEmpty { out[b.d.cosa] = x }
        }
        for b in piatte { if let x = out[b.d.cosa] { tenute?.conserva(b.d, x) } }
    }

    static func domandaLati(_ d: Descrizione) -> String {
        "Sono tre viste dello stesso oggetto 3D: di tre quarti, di fianco, da dietro.\(d.dentro ? " E' tagliato apposta per far vedere l'interno." : "")\nScrivi due righe.\n1. SI se da ogni lato puo' essere \(SoggettoCreato.conArticolo(d.cosa)), altrimenti NO\n2. SI se in tutte e tre e' una cosa piena e in un pezzo solo, NO se e' piatta come un foglio, strappata, doppia o sciolta"
    }
    /// Due SI. Una risposta a meta' non promuove niente.
    static func leggiLati(_ r: String) -> Bool {
        let l = r.split(separator: "\n").map { Scultura.piatto(String($0).replacingOccurrences(of: #"^\s*[12][.):]\s*"#, with: "", options: .regularExpression)) }.filter { !$0.isEmpty }
        return l.count >= 2 && l.prefix(2).allSatisfy { $0 == "si" || $0.hasPrefix("si ") }
    }
    /// L'occhio gira attorno all'oggetto: prima alla cieca di tre quarti, come lo vedra' chi guarda il video, poi le tre viste insieme.
    func giudicaTondi(_ D: [Descrizione], _ V: [[Data]]) async throws -> (esiti: [Giudizio], fermata: String?) {
        let G = D.map { _ in Giudizio(nil) }
        var viste: [FotoCreata.Vista] = [], di: [Int] = []
        for i in D.indices where V.indices.contains(i) && V[i].count == 3 {
            viste += [.init(jpeg: [V[i][0]], domanda: FotoCreata.domandaCiecaInglese, tetto: 12), .init(jpeg: V[i], domanda: Self.domandaLati(D[i]), tetto: 16)]; di += [i, i]
        }
        guard !viste.isEmpty else { return (G, nil) }
        let I = di
        do {
            let fermata = try await foto.guardaInsieme(viste, serve: { G[I[$0]].no == nil }) { n, seconda, r in
                let g = G[I[n]], d = D[I[n]]
                if n % 2 == 1 { if Self.leggiLati(r) { g.passata = true } else { g.no = .altro("") }; return nil }
                if seconda { let i = FotoCreata.riconosciuto(r, parole: SoggettoCreato.parole(d.cosa)); if !i.ok || FotoCreata.pezzo(i.nome, di: [d.cosa]) { g.no = .altro(String(i.nome.lowercased().prefix(40))) }; return nil }
                return FotoCreata.inglese(FotoCreata.riconosciuto(r, parole: []).nome, d.inglese) ? nil : .init(jpeg: [V[I[n]][0]], domanda: FotoCreata.domandaCieca, tetto: 12)
            }
            return (G, fermata)
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            return (G, error.localizedDescription)
        }
    }

    private static func soggetto(_ d: Descrizione, _ s: Scontorno, _ parti: [(nome: String, box: [Double])]) -> SoggettoCreato {
        var x = FotoCreata.soggetto(d.cosa, s, parti: parti, credito: nil, altre: [])
        // non e' una foto di nessuno: niente autore e niente "foto tua"
        x.foto?.propria = nil; x.foto?.generata = true; x.foto?.inglese = d.inglese
        return x
    }
}

// MARK: - Le frasi che la figura non sa mostrare

extension Giro {
    /// Una cosa nominata da una o piu' frasi che oggi non fanno vedere niente di loro.
    struct FiguraChiesta: Hashable, Sendable { var cosa: String, frasi: [String] }

    /// Solo dove manca davvero: se il video nell'insieme si spiega gia', restano le frasi senza nessuna figura.
    func frasiDaDisegnare(_ l: Lavoro) -> [(id: String, testo: String)] {
        let povere = Set(l.senzaImmagine ?? []).union((l.immaginiSemplici ?? [:]).keys)
        guard let s = l.scena else { return [] }
        // un passo di schema dice gia' l'azione della frase, con le sue parole
        return frasiDaRiempire(l).filter { x in povere.contains(x.id) && s.frasi.first { $0.id == x.id }?.immagini.contains { SchemaVideo.suo($0.parte) } != true }
    }
    static let figureSystem = "Scegli le cose da disegnare per un video. Rispondi solo con le righe chieste, oppure NESSUNA."
    static func figurePrompt(_ domanda: String, _ frasi: [String], ho: [String], posti: Int) -> String {
        "Un video spiega: \"\(domanda)\"\nSullo schermo c'e' gia': \(ho.isEmpty ? "niente" : ho.joined(separator: "; ")).\nIn queste frasi si vede solo quello, o niente:\n" + frasi.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: "\n") + """

        Quali cose nominate in queste frasi bisogna vedere per capire? Solo cose concrete, con una forma che tutti riconoscono: oggetti, animali, piante, cibi, organi, pezzi di qualcosa. Mai persone, marche, scritte, idee, numeri, e mai quello che c'e' gia'.
        Al massimo \(posti), la piu' utile per prima. Una riga per ognuna: numero della frase | nome della cosa, copiato dalla frase
        """
    }
    /// Vale solo una cosa che la frase dice davvero, e che il video non fa gia' vedere.
    func leggiFigure(_ raw: String, _ frasi: [(id: String, testo: String)], _ l: Lavoro, posti: Int) -> [FiguraChiesta] {
        guard posti > 0 else { return [] }
        var gia: [String] = []
        for v in l.scena?.soggetti.values.map({ $0 }) ?? [] where v.costruttore != SoggettoCreato.chiaveSchema && v.costruttore != SoggettoCreato.chiaveDisegno {
            gia += [v.costruttore.replacingOccurrences(of: "_", with: " ")]
            guard let c = catalogo.costruttori[v.costruttore] else { continue }
            gia += c.parole
            for p in c.parti.values { gia += p.parole ?? [] }
        }
        gia = gia.map { ScriptParser.fold($0) }
        func nomina(_ t: String, _ cosa: String) -> Bool {
            let w = ScriptParser.words(t).map { ScriptParser.fold($0) }, c = ScriptParser.content(cosa).map { ScriptParser.fold($0) }
            return !c.isEmpty && c.allSatisfy { x in w.contains { Catalogo.nomina(x, $0) } }
        }
        var out: [FiguraChiesta] = []
        for r in raw.split(separator: "\n") where out.count < posti {
            let p = r.split(separator: "|").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .*\"'-")) }
            guard p.count >= 2, let k = p[0].split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }), frasi.indices.contains(k - 1), let cosa = Creatore.leggiSoggetti(p[1], domanda: l.domanda).first else { continue }
            // "valvola mitrale": per sapere se si vede gia' conta il primo nome, l'altro e' un aggettivo
            guard nomina(frasi[k - 1].testo, cosa), !FiguraGenerata.vietata(cosa), let capo = ScriptParser.content(cosa).first.map({ ScriptParser.fold($0) }) else { continue }
            if gia.contains(where: { Catalogo.nomina($0, capo) }) || out.contains(where: { Scultura.id($0.cosa) == Scultura.id(cosa) }) { continue }
            out.append(.init(cosa: cosa, frasi: frasi.filter { nomina($0.testo, cosa) }.map(\.id)))
        }
        return out
    }

    /// Dopo le immagini: le cose che le frasi nominano e la figura del video non sa far vedere si disegnano e si mettono al loro posto. Se una non viene, quella frase resta com'era.
    func conFigure(_ l: Lavoro, _ F: FiguraGenerata, libreria: LibreriaCreati? = nil, riservati: Int = 0) async throws -> Lavoro {
        guard l.scena != nil, l.schema != true, !(daSolo && (l.immaginiSemplici ?? [:]).isEmpty && l.creatiUsati.isEmpty) else { return l }
        let frasi = frasiDaDisegnare(l), posti = SoggettoCreato.maxCreati - l.creatiUsati.count - riservati
        guard !frasi.isEmpty, posti > 0 else { return l }
        let ho = Set(l.scena!.soggetti.values.map(\.costruttore)).sorted().compactMap { catalogo.con(l.creati).costruttori[$0]?.dice }
        let mio = con(catalogo.con(l.creati))
        var chieste = mio.leggiFigure(try await chiedi("Immagini", Self.figureSystem, Self.figurePrompt(l.domanda, frasi.map(\.testo), ho: ho, posti: posti), .init(tetto: 60, temperatura: 0.1)), frasi, l, posti: posti)
        var pronte: [String: SoggettoCreato] = [:]
        for c in chieste {
            // una scultura tenuta non si puo' mettere in una frase sola (mettiFoto vuole una figura ritagliata): allora si disegna
            if let s = libreria?.cerca(c.cosa), s.ritagliata { pronte[c.cosa] = s; continue }
            if let no = try await Creatore.nonSiCrea(c.cosa, chiedi) { await log("Scultore", no); chieste.removeAll { $0 == c } }
        }
        let R = chieste.filter { pronte[$0.cosa] == nil }.map { c in FiguraGenerata.Richiesta(cosa: c.cosa, frasi: frasi.filter { c.frasi.contains($0.id) }.map(\.testo)) }
        if !R.isEmpty { pronte.merge(try await F.crea(R, domanda: l.domanda, seme: UInt64(max(0, l.seme)))) { a, _ in a } }
        pronte = try await F.inTondo(pronte, seme: UInt64(max(0, l.seme)))
        var x = l
        for c in chieste { if let s = pronte[c.cosa] { for f in c.frasi { if let n = mio.mettiFigura(x, frase: f, s) { x = n } else { await log("Immagini", "\(c.cosa): in quella frase la figura non entra, resta quella di prima") } } } }
        let nuove = (x.scena?.immagini ?? []).filter { m in m.parte.hasPrefix("creato_") && l.creati?[String(m.parte.prefix { $0 != "." })] == nil }
        if !nuove.isEmpty { await log("Immagini", "figure disegnate dall'AI: " + nuove.map { "\($0.id) \($0.dopo)" }.joined(separator: "; ")) }
        return x
    }

    /// Un pezzo si cerca col nome intero: "piani" da solo e' un pianoforte o il piano di una casa, "piani del sottomarino" no. MISURATO col 4B su 16 coppie: giuste 12 (chiedendo "e' un pezzo o una cosa a parte?" diceva sempre pezzo).
    static func pezzoPrompt(_ cosa: String, di soggetto: String) -> String { "Se smonto o apro questa cosa: \(soggetto). Dentro o attaccato ci trovo: \(cosa)?" }
    /// "un sottomarino" nella domanda -> "del sottomarino": l'articolo lo dice gia' lei.
    static func delSoggetto(_ cosa: String, _ soggetto: String, domanda: String) -> String {
        let d = ScriptParser.fold(domanda.replacingOccurrences(of: "\u{2019}", with: "'")), s = NSRegularExpression.escapedPattern(for: ScriptParser.fold(soggetto))
        let art = d.range(of: #"\b(?:[a-z]+ |[a-z]*l'|un')(?="# + s + #"\b)"#, options: .regularExpression).map { d[$0].trimmingCharacters(in: .whitespaces) } ?? ""
        let di = ["il": "del ", "un": "del ", "lo": "dello ", "uno": "dello ", "la": "della ", "una": "della ", "i": "dei ", "gli": "degli ", "le": "delle "][art] ?? (art.hasSuffix("'") ? "dell'" : "di ")
        return "\(cosa) \(di)\(soggetto.lowercased())"
    }
    /// Le frasi rimaste senza figura, quando il disegnatore non c'e' o non ci e' riuscito: la cosa concreta che la frase nomina si cerca fra le foto libere. Quale sia lo dice il modello, copiandola dalla frase,
    /// e un'idea ("direzione", "sistema") non passa: allora resta la figura del soggetto. Non si chiede mai niente alla persona: il video si fa lo stesso.
    func conFoto(_ l: Lavoro, libreria: LibreriaCreati? = nil, foto: @Sendable (_ cosa: String) async -> SoggettoCreato?) async throws -> Lavoro {
        guard !daSolo, let scena = l.scena, l.schema != true, l.creatiUsati.count < SoggettoCreato.maxCreati else { return l }
        let senza = Set(l.senzaImmagine ?? []), frasi = frasiDaRiempire(l).filter { senza.contains($0.id) }
        guard !frasi.isEmpty else { return l }
        let ho = Set(scena.soggetti.values.map(\.costruttore)).sorted().compactMap { catalogo.con(l.creati).costruttori[$0]?.dice }, mio = con(catalogo.con(l.creati))
        guard let c = mio.leggiFigure(try await chiedi("Immagini", Self.figureSystem, Self.figurePrompt(l.domanda, frasi.map(\.testo), ho: ho, posti: 1), .init(tetto: 60, temperatura: 0.1)), frasi, l, posti: 1).first else { return l }
        if let no = try await Creatore.nonSiCrea(c.cosa, chiedi) { await log("Immagini", no + ": resta la figura del soggetto"); return l }
        // "attrazione" e "campo" alla prima domanda passavano per cose
        if try await Creatore.idea(c.cosa, chiedi) { await log("Immagini", "\(c.cosa) non e' una cosa che si puo' vedere: resta la figura del soggetto"); return l }
        var s = libreria?.cerca(c.cosa).flatMap { $0.ritagliata ? $0 : nil }
        if s == nil {
            var nome = c.cosa
            if let n = Creatore.nominata(l.domanda), !Creatore.stessa(n, c.cosa), Scultura.piatto(try await chiedi("Immagini", "Rispondi solo SI o NO.", Self.pezzoPrompt(c.cosa, di: n), .init(tetto: 3, temperatura: 0))).hasPrefix("si") { nome = Self.delSoggetto(c.cosa, n, domanda: l.domanda) }
            s = await foto(nome)
        }
        guard let s else { await log("Immagini", "\(c.cosa): nessuna foto libera adatta, resta la figura del soggetto"); return l }
        var x = l
        for f in c.frasi where senza.contains(f) { if let n = mio.mettiFigura(x, frase: f, s) { x = n } }
        return x
    }

    /// Lo stesso soggetto rifatto: la scena resta uguale, cambia solo la figura. nil = una parte che si vede nel nuovo non c'e', o la scena non passerebbe: allora le immagini si riscelgono.
    func sostituisci(_ l: Lavoro, _ chiave: String, _ nuovo: SoggettoCreato) -> Lavoro? {
        guard var s = l.scena, nuovo.chiave == chiave, l.creati?[chiave] != nil else { return nil }
        let nomi = s.soggetti.filter { $0.value.costruttore == chiave }.map(\.key), usate = s.immagini.flatMap { [$0.parte] + $0.insieme.map(\.parte) + $0.etichette.map(\.ancora) }
        guard !nomi.isEmpty, usate.allSatisfy({ p in !nomi.contains(String(p.prefix { $0 != "." })) || nuovo.parti.contains { p.hasSuffix("." + $0.id) } || p.hasSuffix(".insieme") }) else { return nil }
        var x = l
        x.creati?[chiave] = nuovo; s.creati?[chiave] = nuovo; x.creatiVisti = nil; x.creatiGuardati?[chiave] = nil
        let k = catalogo.con(x.creati)
        guard case .success(let y) = Compilatore(k, controllo: con(k).controllo, comeScritto: l.tuo == true).verificata(s) else { return nil }
        x.scena = y
        return x
    }

    /// La figura al posto di quella della frase, quando la voce la nomina. Se la frase dice anche che cosa le succede, si vede succedere. nil = la scena non passerebbe i controlli.
    func mettiFigura(_ l: Lavoro, frase id: String, _ c: SoggettoCreato) -> Lavoro? {
        guard var s = l.scena, let testo = s.frasi.first(where: { $0.id == id })?.testo else { return nil }
        let nomi = c.parole.map { ScriptParser.fold($0) }, parola = ControlloScena.taglia(testo).first { w in ScriptParser.words(w).contains { x in nomi.contains { Catalogo.nomina($0, ScriptParser.fold(x)) } } }
        // l'aggancio e' la parola che la nomina: mettiFoto tiene quello che trova nella frase
        if let parola { for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == id && !s.atti[a].frasi[i].immagini.isEmpty { s.atti[a].frasi[i].immagini[0].parola = parola } } }
        var prima = l; prima.scena = s
        guard var x = mettiFoto(prima, frase: id, c), let y = x.scena else { return nil }
        let k = catalogo.con(x.creati), comp = Compilatore(k, controllo: con(k).controllo, comeScritto: l.tuo == true)
        var z = y
        for a in z.atti.indices { for i in z.atti[a].frasi.indices where z.atti[a].frasi[i].id == id { for j in z.atti[a].frasi[i].immagini.indices {
            let m = z.atti[a].frasi[i].immagini[j], sog = z.soggetti[String(m.parte.prefix { $0 != "." })]
            z.atti[a].frasi[i].immagini[j].prima = String("prima: \(c.dice), da lontano".prefix(80))
            guard let sog, let q = k.parte(sog, "insieme"), let e = comp.sicuri(q, frase: testo, di: sog).first(where: { k.spiega(evento: $0) && $0 != "trasforma" }) else { continue }
            z.atti[a].frasi[i].immagini[j].evento = e
            z.atti[a].frasi[i].immagini[j].argomenti = comp.argomenti(q, e, frase: testo, di: sog)?.mapValues { .testo($0) } ?? [:]
            z.atti[a].frasi[i].immagini[j].dopo = String("\(c.dice): \(Self.nome(evento: e))".prefix(80))
        } } }
        if case .success(let v) = comp.verificata(z) { x.scena = v; x.immaginiSemplici = con(k).immaginiSemplici(v, senza: x.senzaImmagine ?? []) }
        return x
    }
}
