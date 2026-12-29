import Foundation

/// Le figure che il catalogo non ha, disegnate dall'AI sul telefono: il modello di testo descrive la cosa in inglese, il Pittore la disegna su fondo bianco,
/// Vision la ritaglia, RitaglioPulito toglie ombra e buchi, e l'occhio dice che cosa ci vede senza sapere che cosa doveva essere. Se non si riconosce si rifa' una volta sola, poi si torna alla foto libera.
/// Quella buona diventa un oggetto 3D vero, che l'occhio guarda da tre lati; se non viene, o adesso non si puo', un rilievo con la profondita'.
/// Qui la regia: modelli, Vision e rete arrivano da fuori, cosi' si prova senza telefono.
struct FiguraGenerata: Sendable {
    let chiedi: Giro.Chiedi
    /// PNG o JPEG, uno per descrizione e nello stesso ordine: prima le cose che contano di piu'. Un errore = oggi non si puo' disegnare. Di meno solo se `caldo`: le ultime restano fuori.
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
    /// Come la persona ha chiesto di vedere le cose ("intero, poi tagliato a meta'").
    var vedere: [String] = []
    /// Il soggetto del video puo' avere due figure, com'e' di fuori e com'e' dentro. Le cose piccole delle altre frasi no.
    var coppie = false
    /// Com'e' finito ogni disegno: nil = c'e', se no il motivo per cui manca. Per la scheda e per il rapporto.
    var esito: @Sendable (_ cosa: String, _ genere: DisegnoSaltato.Genere, _ manca: DisegnoSaltato.Perche?) async -> Void = { _, _, _ in }
    /// Quante se ne disegnano in ogni caso, piano, se dopo una lunga attesa il telefono e' ancora caldo: il protagonista e quella dopo.
    static let aCaldo = 2
    /// Ancora caldo dopo una lunga attesa: solo le cose che contano di piu', e non si rifa' un disegno che si riconosce gia'.
    var caldo: @Sendable () -> Bool = { false }
    var log: @Sendable (String) async -> Void = { _ in }

    static let lato = 512

    // MARK: che cosa disegnare

    /// Una cosa sola, descritta. `aspetto` in inglese; `parti` in italiano: diventano le parti che le frasi possono indicare.
    struct Descrizione: Hashable, Sendable { var cosa: String, inglese: String, dentro = false, aspetto = "", parti: [String] = []
        /// Di che colore e' di fuori. Serve solo a scegliere il fondo: a chi disegna non si dice.
        var colore = ""
        /// Di che materiale e', se il video lo dice (Materie.swift). In inglese; vuoto = non lo dice.
        var materia = ""
        /// Vista da dietro (la serpentina del frigorifero): lo dice solo un'immagine libera, mai il modello di testo.
        var dietro = false
        /// Tutti i pezzi, anche quelli che da fuori non si nominano, e la voce inglese dove cercare le immagini.
        var pezzi: [Pezzo] = [], voce = ""
        /// I pezzi che stanno dentro, in italiano: la figura intera li racconta lo stesso (si riempie, si svuota), anche quando lo spaccato non c'e' o non viene bene.
        var interni: [String] { interniSuoi.isEmpty ? pezzi.filter(\.nascosto).map(\.italiano).filter { !$0.isEmpty } : interniSuoi }
        var interniSuoi: [String] = []
        var vista: Riferimenti.Vista { dentro ? .dentro : dietro ? .dietro : .fuori }
        /// Lo spaccato che fa coppia con la figura intera: sta accanto a lei, con un nome suo.
        var coppia = false
        /// Il taglio l'ha chiesto la persona: se non viene si riprova tagliata.
        var chiesta = false
        var id: String { coppia ? cosa + SoggettoCreato.nomeDentro : cosa }
        /// Una cosa bianca su fondo bianco non si ritaglia: il frigorifero aveva perso meta' della porta.
        var chiara: Bool { (colore + " " + aspetto + " " + materia).range(of: #"\b(?:white|ivory|snowy|milky|porcelain|cream|pearl|off-white|silver|chrome|pale gr[ae]y|light gr[ae]y)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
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
        let nome = Self.una((n["name"] ?? titolo ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " .\"'")).lowercased(), cosa: r.cosa)
        // "martelli di rame", "martelli da cava" non sono pezzi di un martello: sono altri martelli
        var P = Self.pezzi(v, nome: nome).filter { p in let q = Self.una(p.inglese.lowercased()); return q == nome || !q.hasSuffix(" " + nome) }
        if !P.isEmpty { P = Self.colPosto(P, try await chi(Self.systemInglese, Self.promptPosti(nome, domanda: domanda, pezzi: P.map(\.inglese)), 130)) }
        for i in P.indices {
            if Self.c(P[i].posto, Self.interno) { P[i].nascosto = true } else { P[i].nascosto = try await chi(Self.systemParola, Self.promptDentro(nome, P[i]), 4).uppercased().contains("INSIDE") }
        }
        var d = Self.leggi(Self.descritta(nome, P, frasi: r.frasi), cosa: r.cosa, frasi: r.frasi)
        d?.colore = n["colour"] ?? n["color"] ?? ""
        d?.pezzi = P; d?.voce = titolo ?? nome
        // il nome lo dice gia': "wooden sled", "ice crystal"
        if let m = r.materia, !m.split(separator: " ").contains(where: { nome.contains($0) }) { d?.materia = m }
        return d
    }
    /// Se ne disegna una: "hammers" -> "hammer". Una s in fondo non basta a fare un plurale (Mars, canvas), e dal plurale non sempre si torna indietro togliendola: nel dubbio il nome resta com'e'.
    /// `cosa`: il nome italiano. "La tela" e' gia' una sola.
    static func una(_ nome: String, cosa: String? = nil) -> String {
        if let c = cosa.flatMap({ ScriptParser.content($0).first }).map({ ScriptParser.fold($0) }), c.range(of: "[aou]$", options: .regularExpression) != nil, c.range(of: "^(?:uova|dita|braccia|ossa|labbra|ciglia|ginocchia|lenzuola|mura|corna|auto|moto|foto|video|radio)$", options: .regularExpression) == nil { return nome }
        func c(_ re: String) -> Range<String.Index>? { nome.range(of: "(?:" + re + ")$", options: .regularExpression) }
        let T: [(String, String)] = [
            // restano: una cosa sola che finisce in s, o che si dice solo al plurale
            (#"ss|us|is|ics|\b(?:mars|canvas|atlas|pancreas|christmas|alps|andes|himalayas|gas|lens|cosmos|chaos|thermos|asbestos|rhinoceros|biceps|triceps|forceps|news|series|species|scissors|shears|pliers|tongs|tweezers|binoculars|goggles|\w*glasses|spectacles|trousers|pants|jeans|shorts|tights|pajamas|clothes|\w*phones|earbuds|stairs|bellows|gallows|barracks|crossroads|headquarters)"#, "="),
            (#"\bteeth"#, "tooth"), (#"\bfeet"#, "foot"), (#"\bgeese"#, "goose"), (#"\bmice"#, "mouse"), (#"\blarvae"#, "larva"), (#"\bfungi"#, "fungus"), (#"\bbacteria"#, "bacterium"),
            // il plurale in -ves che viene da una f e' di poche parole: le altre (hives, olives, gloves, valves) hanno gia' la loro e
            (#"(?<=kni|\bli|\bwi|housewi|midwi)ves"#, "fe"), (#"(?<=\bwol|werewol|shel|\bcal|\bhal|\bel|\bsel|\blea|loa|shea|thie|scar|\bhoo|whar)ves"#, "f"),
            (#"(?<=\b(?:mov|cook|calor|zomb|brown|smooth|hood|self|gen|prair|bird|rook|magp|neckt|p|t|d|l))ies"#, "ie"), (#"(?<=[^aeiou])ies"#, "y"),
            (#"(?<=\b(?:sh|snowsh|horsesh|t|can|h|ob|al|fl|d|r))oes"#, "oe"), (#"(?<=[^aeiou])oes"#, "o"),
            (#"(?<=\b(?:a|heada|tootha|mousta|musta|ca|avalan|bro))ches"#, "che"), (#"(?<=\bax)es"#, "e"), (#"(?<=bus|virus|cactus|octopus|walrus|platypus|lens|gas|canvas|atlas|ch|sh|x|ss|zz)es"#, ""), (#"(?<=[a-z])s"#, "")]
        for (re, con) in T { if let r = c(re) { return con == "=" ? nome : nome.replacingCharacters(in: r, with: con) } }
        return nome
    }
    /// La stessa cosa dalla parte che le immagini libere fanno vedere. Da dietro si nominano solo i pezzi visti li'.
    static func girata(_ d: Descrizione, _ s: Riferimenti.Scelta, frasi: [String]) -> Descrizione {
        guard s.vista != d.vista, s.vista != .fuori else { return d }
        // chi parla dice "all'interno": da dietro non si vedrebbe
        if s.vista == .dietro, d.dentro, frasi.contains(where: { " \(Scultura.piatto($0)) ".contains(" all interno ") }) { return d }
        let P = s.vista == .dentro ? d.pezzi : d.pezzi.filter { s.pezzi.contains($0.inglese) }.map { var p = $0; p.nascosto = false; return p }
        guard var n = leggi(descritta(d.inglese, P, frasi: [], apri: s.vista == .dentro), cosa: d.cosa) else { return d }
        n.inglese = d.inglese; n.dietro = s.vista == .dietro; n.colore = d.colore; n.pezzi = P; n.voce = d.voce; n.materia = d.materia
        return n
    }

    /// Lo stile e' uno per tutto il video, e per tutti i video: figure diverse devono sembrare dello stesso autore. Si dice quello che si vuole: scrivere "niente scritte" a questi modelli le fa comparire.
    static let stile = "Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, isolated on a pure white seamless background"
    static let intera = "the entire object centered and fully visible with empty margin on every side"
    /// `grigio`: per le cose chiare, e quando la sagoma non si e' staccata dal bianco.
    static func testo(_ d: Descrizione, piu: String? = nil, grigio: Bool? = nil, capo mio: String? = nil) -> String {
        let stile = grigio ?? d.chiara ? Self.stile.replacingOccurrences(of: "pure white", with: "plain medium gray") : Self.stile
        let capo = mio ?? Riferimenti.capo(d.vista, d.inglese) ?? (d.dentro ? "Detailed textbook cutaway illustration of a single \(d.inglese), side view, half of it removed so the whole inside is exposed, \(intera)" : "A single \(d.inglese), \(intera), slight three-quarter view")
        // di uno spaccato si vede il dentro, che e' d'altro
        return [capo, piu, d.aspetto.isEmpty ? nil : d.aspetto, d.materia.isEmpty || d.dentro ? nil : "Made of \(d.materia)", stile]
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
    struct Richiesta: Hashable, Sendable { var cosa: String, frasi: [String] = []
        /// Vedi Materie.trova.
        var materia: String? = nil }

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

    /// "Rifallo" chiesto per lo spaccato di una coppia: e' lei, tagliata.
    private func daSola(_ r: Richiesta, domanda: String) async throws -> Descrizione? {
        guard r.cosa.hasSuffix(SoggettoCreato.nomeDentro) else { return try await descrivi(r, domanda: domanda) }
        guard let d = try await descrivi(.init(cosa: String(r.cosa.dropLast(SoggettoCreato.nomeDentro.count)), frasi: r.frasi, materia: r.materia), domanda: domanda) else { return nil }
        var n = Self.vista(d, dentro: true); n.coppia = true
        return n
    }
    /// La stessa cosa intera, o tagliata a meta'. Di fuori i pezzi nascosti non si nominano.
    static func vista(_ d: Descrizione, dentro: Bool) -> Descrizione {
        let P = dentro ? d.pezzi : d.pezzi.filter { !$0.nascosto }
        var n = leggi(descritta(d.inglese, P, frasi: [], apri: dentro), cosa: d.cosa) ?? d
        n.inglese = d.inglese; n.colore = d.colore; n.pezzi = P; n.voce = d.voce; n.materia = d.materia; n.dentro = dentro; n.dietro = false; n.interniSuoi = d.interni
        return n
    }
    private static let taglio = #"\b(?:tagliat[oaie]|spaccat[oaie]|a meta|sezione|sezionat[oaie]|apert[oaie]|intern[oaie]|dentro)\b"#
    /// Di fuori e di dentro: se la persona chiede il taglio, o se il video spiega come funziona una cosa e i pezzi che contano sono nascosti. A telefono caldo solo se l'ha chiesto. nil = una basta.
    func coppia(_ d: Descrizione, domanda: String, quante: Int) -> (fuori: Descrizione, dentro: Descrizione)? {
        guard coppie, !d.dietro, !d.coppia, quante < SoggettoCreato.maxFigure, SoggettoCreato.chiaveDentro(d.cosa) != nil else { return nil }
        let chiesto = vedere.contains { Self.c(ScriptParser.fold($0), Self.taglio) }
        let spiega = Self.c(ScriptParser.fold(domanda), #"^come (?:funziona|funzionano|fa|fanno|lavora|lavorano|e fatt[oaie]|sono fatt[oaie]|si muov)"#) && (d.dentro || d.pezzi.contains(where: \.nascosto)) && !caldo()
        guard chiesto || spiega else { return nil }
        var b = d.dentro ? d : Self.vista(d, dentro: true)
        b.coppia = true; b.chiesta = chiesto
        return (Self.vista(d, dentro: false), b)
    }
    /// Il nome con cui sta nel video: lo spaccato della coppia ne ha uno suo, e le frasi non lo chiamano da sole.
    static func nominato(_ s: SoggettoCreato, _ d: Descrizione) -> SoggettoCreato {
        var x = s
        x.nome = d.id; x.dice = SoggettoCreato.conArticolo(d.cosa) + (d.coppia ? ", tagliato a meta'" : "")
        x.parole = d.coppia ? ["spaccato di " + Scultura.piatto(d.cosa)] : SoggettoCreato.parole(d.cosa)
        return x
    }

    /// cosa -> soggetto pronto. Quelle che mancano non sono venute bene: per loro si va avanti come prima. Tutti i disegni insieme, e poi tutti i 3D: ogni caricamento di un modello costa.
    func crea(_ R: [Richiesta], domanda: String, seme: UInt64) async throws -> [String: SoggettoCreato] {
        var D: [Descrizione] = [], pronte: [Descrizione] = [], out: [String: SoggettoCreato] = [:], buone: [Buona] = []
        for r in R.prefix(SoggettoCreato.maxFigure) {
            guard let d = try await daSola(r, domanda: domanda) else { await log("\(r.cosa): non la disegno, dalla descrizione non si capisce che cosa fare o e' una persona o un marchio"); continue }
            guard riusa, let g = tenute?.gia(d) else { D.append(d); continue }
            out[d.id] = Self.nominato(g.s, d); pronte.append(d)
            await log("\(d.cosa): l'avevo gia' \(g.s.via == .macchie ? "in 3D" : "disegnata"), riuso quella")
            if !g.finita, let f = g.s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) { buone.append(.init(d: d, x: g.s, immagine: i, maschera: m, s: nil)) }
        }
        // la vista di prima resta da parte: se girata non si riconosce, il secondo tentativo torna li'
        let viste0 = Dictionary(D.map { ($0.id, $0) }) { a, _ in a }
        var foto0: [String: Data] = [:], disegni: [Descrizione] = [], riserva: [String: Buona] = [:]
        for x in await guardaPrima(D, frasi: Dictionary(R.map { ($0.cosa, $0.frasi) }) { a, _ in a }) {
            if let f = x.foto { foto0[x.d.id] = f }
            // con la vista nuova potrei averla gia'
            if x.d.vista != .fuori, let v = viste0[x.d.id]?.vista, v != x.d.vista, riusa, let g = tenute?.gia(x.d) {
                out[x.d.id] = Self.nominato(g.s, x.d); pronte.append(x.d)
                await log("\(x.d.cosa): l'avevo gia' disegnata \(x.d.dentro ? "aperta" : "da dietro"), riuso quella")
                if !g.finita, let f = g.s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) { buone.append(.init(d: x.d, x: g.s, immagine: i, maschera: m, s: nil)) }
            } else { disegni.append(x.d) }
        }
        // il soggetto del video, di fuori e di dentro: due figure al posto di una
        if let r = R.first, let d = (disegni + pronte).first(where: { $0.cosa == r.cosa }), let (fuori, dentro) = coppia(d, domanda: domanda, quante: R.count) {
            await log("\(d.cosa): ne faccio due, prima intera e poi tagliata" + (dentro.chiesta ? ", come hai chiesto" : ""))
            foto0[dentro.id] = d.dentro ? foto0[d.id] : nil; foto0[fuori.id] = nil
            disegni.removeAll { $0.cosa == d.cosa }; buone.removeAll { $0.d.cosa == d.cosa }; out[d.id] = nil
            var due: [Descrizione] = []
            for x in [fuori, dentro] {
                guard riusa, let g = tenute?.gia(x) else { due.append(x); continue }
                out[x.id] = Self.nominato(g.s, x)
                await log("\(x.cosa): \(x.vista.dice) l'avevo gia', riuso quella")
                if !g.finita, let f = g.s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) { buone.append(.init(d: x, x: Self.nominato(g.s, x), immagine: i, maschera: m, s: nil)) }
            }
            disegni = due + disegni
        }
        var giro: [(d: Descrizione, testo: String)] = disegni.map { ($0, Self.testo($0)) }, mancano = Dictionary(disegni.map { ($0.id, DisegnoSaltato.Perche.riuscita) }) { a, _ in a }
        disegni: for prova in 0..<2 where !giro.isEmpty {
            try Task.checkCancellation()
            await log((prova == 0 ? "disegno " : "ridisegno ") + giro.map(\.d.cosa).joined(separator: ", "))
            var rifare: [(d: Descrizione, testo: String)] = []
            do {
                var I: [Data], caldi = false
                do { I = try await disegna(giro.map(\.testo), seme &+ UInt64(prova) &* 7919) } catch let c as FermatoDalCaldo { (I, caldi) = (c.foto, true) }
                // dopo una lunga attesa il telefono era ancora caldo: le ultime dell'elenco restano fuori, e si dice. Lo dice chi disegna: chiederlo adesso no, intanto puo' essersi raffreddato
                if caldi, I.count < giro.count {
                    let fuori = giro[I.count...].map(\.d)
                    await log("il telefono e' ancora caldo: non disegno \(fuori.map(\.cosa).joined(separator: ", ")). Si rifanno dalla scheda, a telefono fresco")
                    for d in fuori { mancano[d.id] = .caldo }
                    giro.removeLast(giro.count - I.count)
                    if giro.isEmpty { break }
                }
                guard I.count == giro.count else { throw ErroreGiro.nonRiuscito("il disegnatore ha dato \(I.count) figure invece di \(giro.count)") }
                var viste: [(d: Descrizione, s: Scontorno?)] = []
                for (g, i) in zip(giro, I) { try Task.checkCancellation(); viste.append((g.d, await foto.scontorna(i))) }
                let (esiti, fermata) = try await giudica(viste, riferimenti: viste.map { foto0[$0.d.id] })
                for (v, e) in zip(viste, esiti) {
                    if let no = e.no {
                        if riserva[v.d.id] != nil { await log("\(v.d.cosa): la seconda non va (\(no.dice)), tengo la prima"); continue }
                        await log("\(v.d.cosa): \(no.dice)" + (prova == 0 && fermata == nil ? ", la rifaccio" : ", la lascio perdere"))
                        var d = v.d
                        if case .altro = no, !d.chiesta, !d.coppia, let p = viste0[d.id], p.vista != d.vista {
                            if prova == 0, fermata == nil { await log("\(d.cosa): \(d.vista.dice) non si riconosce, torno a disegnarla \(p.vista.dice)") }
                            d = p; foto0[d.id] = nil
                        }
                        rifare.append((d, Self.corretta(d, no)))
                    } else if e.passata, let s = v.s {
                        await log("\(v.d.cosa): disegnata dall'AI, si riconosce" + (e.parti.candidate.isEmpty ? "" : " (\(e.parti.dice))"))
                        let x = Self.soggetto(v.d, s, e.parti.buone).conInterni(v.d.dentro ? [] : v.d.interni), b = Buona(d: v.d, x: x, immagine: s.immagine, maschera: s.maschera, s: s)
                        let chiesti = v.d.pezzi.map(\.inglese), visti = Riferimenti.visti(e.visto, chiesti), ciHaVisto = !e.visto.isEmpty && Riferimenti.haRisposto(e.visto)
                        if ciHaVisto { await log("\(v.d.cosa): nel disegno, \(v.d.vista.dice), ci vedo: \(e.visto.prefix(140)). " + (visti.isEmpty ? "Nessuno dei pezzi chiesti (\(chiesti.joined(separator: ", ")))" : "Dei pezzi chiesti c'e': \(visti.joined(separator: ", "))") + (e.confronto.map { ". Confronto con l'immagine libera, solo per saperlo: \($0)" } ?? "")) }
                        if riserva[v.d.id] != nil {
                            if visti.isEmpty { await log("\(v.d.cosa): rifatta, ma i pezzi non si vedono nemmeno qui: tengo la prima"); continue }
                            riserva[v.d.id] = nil
                            await log("\(v.d.cosa): rifatta, adesso i pezzi si vedono: tengo questa")
                        } else if ciHaVisto, visti.isEmpty, prova == 0, fermata == nil {
                            if caldo() { await log("\(v.d.cosa): la rifarei, ma il telefono e' caldo: tengo questa") }
                            else {
                                await log("\(v.d.cosa): la rifaccio una volta sola, chiedendo meglio i pezzi, e tengo la migliore")
                                riserva[v.d.id] = b
                                let nomi = chiesti.map(Self.pulito).filter { !$0.isEmpty }
                                rifare.append((v.d, Self.testo({ var n = v.d; n.aspetto = ""; return n }(), capo: Riferimenti.capoRifatto(v.d.vista, v.d.inglese, nomi))))
                            }
                        }
                        out[v.d.id] = x; tenute?.conserva(v.d, x); tenute?.segna(v.d, 0)       // da qui non si perde piu', anche se l'app si chiude; disegno nuovo, tentativi di 3D da capo
                        if riserva[v.d.id] == nil { buone.append(b) }
                    }
                }
                // chi guarda si e' fermato (caldo, memoria, un guasto): ridisegnare non serve, nessuno guarderebbe quelle nuove
                if let f = fermata { for g in giro where out[g.d.id] == nil { mancano[g.d.id] = f.contains("caldo") ? .caldo : f.contains("memoria") ? .memoria : .guasto }; await log("non ho finito di guardare le figure: \(f)"); break disegni }
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                for g in giro { mancano[g.d.id] = .di(error) }
                await log("non riesco a disegnare: \(error.localizedDescription)")
                break
            }
            giro = rifare
        }
        for d in disegni { await esito(d.id, .figura, out[d.id] == nil ? mancano[d.id] : nil) }
        // quelle tenute da parte: la seconda non era meglio, o non si e' potuta fare
        buone += riserva.sorted { $0.key < $1.key }.map(\.value)
        try await terzaDimensione(buone, seme: seme, &out)
        // com'e' di fuori non e' venuta: lo spaccato da solo vale come prima
        for (k, x) in out where k.hasSuffix(SoggettoCreato.nomeDentro) && R.contains(where: { $0.cosa + SoggettoCreato.nomeDentro == k }) {
            let cosa = String(k.dropLast(SoggettoCreato.nomeDentro.count))
            if out[cosa] == nil { out[k] = nil; out[cosa] = Self.nominato(x, .init(cosa: cosa, inglese: "")) }
        }
        return out
    }

    /// Le figure piatte gia' approvate, magari prima di avere lo Scultore: la prima volta che servono in un video nuovo si prova a farne il 3D dallo stesso disegno, con lo stesso giudizio.
    /// Quello che viene aspetta l'approvazione come ogni altro 3D, e in libreria intanto resta il disegno; quello che non viene resta com'e'. Le chiavi sono quelle che arrivano.
    func inTondo(_ S: [String: SoggettoCreato], seme: UInt64) async throws -> [String: SoggettoCreato] {
        guard scolpisci != nil, lati != nil, let libreria else { return S }
        var out = S, buone: [Buona] = [], fatte: [String: SoggettoCreato] = [:]
        for (k, s) in S.sorted(by: { $0.key < $1.key }) where s.via == .foto && s.generata && libreria.ha(s) {
            guard let en = s.inglese, let f = s.foto, let i = LatiImmagine.byte(f.immagine), let m = LatiImmagine.byte(f.maschera) else { continue }
            let meta = s.nome.hasSuffix(SoggettoCreato.nomeDentro)
            var d = Descrizione(cosa: meta ? String(s.nome.dropLast(SoggettoCreato.nomeDentro.count)) : s.nome, inglese: en, dentro: meta, parti: s.parti.map(\.dice)); d.coppia = meta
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

    struct Caldo: LocalizedError { var errorDescription: String? { "il telefono e' ancora caldo dopo una lunga attesa" } }
    /// Prima il 3D vero; chi non ci arriva prende il rilievo con la profondita'; senza nemmeno quella la pagina gonfia la sagoma.
    private func terzaDimensione(_ B: [Buona], seme: UInt64, _ out: inout [String: SoggettoCreato]) async throws {
        guard !B.isEmpty else { return }
        if let scolpisci, let lati {
            do {
                guard !caldo() else { throw Caldo() }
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
                        else if e.passata { out[t.b.d.id] = t.x; tenute?.conserva(t.b.d, t.x); await log("\(t.b.d.cosa): fatto in 3D, si riconosce da ogni lato") }
                        else { await log("\(t.b.d.cosa): nessuno ha potuto guardare il 3D, tengo la figura") }
                    }
                    if let f = fermata { await log("non ho finito di guardare gli oggetti 3D: \(f)") }
                }
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                await log("niente 3D: \(error.localizedDescription). Uso le figure")
                for b in B where out[b.d.id]?.via != .macchie { await esito(b.d.id, .tondo, error is Caldo ? .caldo : .di(error)) }
            }
        }
        let piatte = B.filter { out[$0.d.id]?.via != .macchie }, nuove = piatte.filter { $0.s != nil }
        let mappe = nuove.isEmpty ? [] : await profondita(nuove.compactMap(\.s))
        try Task.checkCancellation()
        for (k, b) in nuove.enumerated() where mappe.indices.contains(k) {
            var x = b.x
            x.foto?.profondita = mappe[k].map { "data:image/png;base64," + $0.base64EncodedString() }
            // una mappa che non passerebbe il controllo non fa perdere la figura
            if SoggettoCreato.guasti([x.chiave: x]).isEmpty { out[b.d.id] = x }
        }
        for b in piatte { if let x = out[b.d.id] { tenute?.conserva(b.d, x) } }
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
        return d.coppia ? nominato(x, d) : x
    }
}

// MARK: - Le frasi che la figura non sa mostrare

extension Giro {
    /// Una cosa nominata da una o piu' frasi che oggi non fanno vedere niente di loro.
    struct FiguraChiesta: Hashable, Sendable { var cosa: String, frasi: [String] }

    /// Solo dove manca davvero: se il video nell'insieme si spiega gia', restano le frasi senza nessuna figura.
    func frasiDaDisegnare(_ l: Lavoro) -> [(id: String, testo: String)] {
        guard let s = l.scena else { return [] }
        let povere = Set(l.senzaImmagine ?? []).union((l.immaginiSemplici ?? [:]).keys), gia = giaDette(l)
        return s.frasi.filter { f in
            if l.schema == true { return cartello(l, f) }
            guard !f.testo.hasSuffix("?"), !f.immagini.contains(where: { DisegnoVideo.suo($0.parte) || SchemaVideo.suo($0.parte) }) else { return false }
            if povere.contains(f.id) && frasiDaRiempire(l).contains(where: { $0.id == f.id }) { return true }
            // si vede gia' un pezzo che la frase nomina, o quello che gli succede: "ha quattro stanze: due atri in alto..."
            let detti = LettoreSchema(f.testo).nomi.filter { $0.prep.isEmpty }.map { ScriptParser.fold($0.testa) }
            if f.immagini.contains(where: { m in
                let n = String(m.parte.prefix { $0 != "." }), r = String(m.parte.dropFirst(n.count + 1))
                guard r != "insieme", let v = s.soggetti[n], catalogo.con(l.creati).creati?[v.costruttore] == nil, let q = catalogo.parte(v, r) else { return false }
                return catalogo.spiega(evento: m.evento) && catalogo.detto(m.evento, in: f.testo, di: q) || r.split(whereSeparator: { "._".contains($0) }).contains { x in detti.contains { Catalogo.nomina(String(x), $0) } }
            }) { return false }
            // si muove solo la camera su tutta la figura, o la frase parla proprio di un'altra cosa
            return !f.immagini.contains { catalogo.spiega(evento: $0.evento) || !$0.parte.hasSuffix(".insieme") } || Self.protagonista(f.testo).map { p in !Self.senzaForma(p) && Self.eNome(p, [f.testo]) && !gia.contains { Catalogo.nomina($0, p) } } == true
        }.map { ($0.id, $0.testo) }
    }
    /// Un passo di schema con almeno un nome senza una forma sua: sarebbe una lastra con una parola.
    func cartello(_ l: Lavoro, _ f: Scena.Frase) -> Bool {
        let P = l.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi ?? []
        return f.immagini.contains { m in P.first { SchemaVideo.nome + "." + $0.id == m.parte }.map { !conForma($0) } == true }
    }
    /// Il nome che fa l'azione: il primo senza una preposizione davanti ("La slitta scivola meglio", "In basso il compressore schiaccia").
    static func protagonista(_ t: String) -> String? { LettoreSchema(t).nomi.first { $0.prep.isEmpty }.map { ScriptParser.fold($0.testa) } }
    /// Un'onda, un segnale, il calore, "quelle", "le direzioni": non si disegnano e non si scrivono su una lastra. Quello che fanno lo fa vedere un effetto (`onde` in cs-flussi.js).
    /// "diventa freddissimo", "si scalda": quello che si vede succedere e' il caldo o il freddo.
    static func termica(_ t: String) -> String? {
        let f = ScriptParser.fold(t)
        func c(_ r: String) -> Bool { f.range(of: "\\b(?:" + r + ")\\b", options: .regularExpression) != nil }
        if c("non|senza") { return nil }
        return c("(?:divent|torn)\\w+ (?:molto |piu )?(?:fredd|gelid)\\w+|si raffredda(?:no)?") ? "raffredda" : c("(?:divent|torn)\\w+ (?:molto |piu )?(?:cald|bollent|roven)\\w+|si scalda(?:no)?|(?:cede|cedono|perde|perdono|butta|buttano) (?:fuori )?(?:il |del |tutto il )?calore") ? "scalda" : nil
    }
    /// Il caldo o il freddo e' proprio di questa figura. "Quando l'aria si raffredda, la mongolfiera scende": e' dell'aria. "I barbari attraversano il Reno ghiacciato": e' solo un aggettivo, e del fiume.
    /// Una figura che la frase non nomina (un suo pezzo) non si puo' controllare: passa.
    static func suoCaldo(_ t: String, _ figura: [String]) -> Bool {
        let L = LettoreSchema(t), f = L.f
        func e(_ w: String) -> Bool { figura.contains { Catalogo.nomina(ScriptParser.fold($0), w) } }
        guard f.contains(where: e) else { return true }
        func pausa(_ i: Int) -> Bool { L.grezze[i].last.map { ".,;:!?".contains($0) } == true || L.congiunge(i) }
        for v in f.indices where f[v].range(of: "^(?:(?:ri)?scald(?:a|ano|ando)|raffredd(?:a|ano|ando)|(?:con)?gela(?:no)?|ghiacci(?:a|ano)|bruci(?:a|ano)|arroventa(?:no)?|cuoc(?:e|ono)|ced(?:e|ono)|perd(?:e|ono)|butta(?:no)?|divent\\w+|torna(?:no)?)$", options: .regularExpression) != nil && !(v > 0 && L.nomi.contains { $0.h == v }) {
            var a = v, z = v; while a > 0, !pausa(a - 1) { a -= 1 }; while z + 1 < f.count, !pausa(z) || z == v && L.congiunge(z) { z += 1 }
            // chi lo fa ("la stufa scalda") o chi lo riceve ("scalda la stanza")
            if let s = L.nomi.last(where: { $0.da >= a && $0.a < v && $0.prep.isEmpty }), (s.h...s.a).contains(where: { e(f[$0]) }) { return true }
            if let o = L.nomi.first(where: { $0.da > v && $0.a <= z && $0.prep.isEmpty }), e(f[o.h]) { return true }
            // "si scalda e diventa rosso": chi lo dice sta prima della "e"
            if !L.nomi.contains(where: { $0.da >= a && $0.a < v && $0.prep.isEmpty }), a > 0, L.congiunge(a - 1), let s = L.nomi.last(where: { $0.a < a && $0.prep.isEmpty }), e(f[s.h]) { return true }
        }
        return false
    }
    /// "Dal tubo esce il vapore", "la pianta libera ossigeno": qualcosa esce da lui. "I panni escono asciutti": esce lui, da lui non esce niente.
    static func esceDaLui(_ t: String) -> Bool {
        let f = ScriptParser.fold(t)
        return f.range(of: #"\b(?:esc(?:e|ono)|usc\w+)\b"#, options: .regularExpression) == nil || f.range(of: #"\b(?:da|dal|dallo|dalla|dall|dai|dagli|dalle|ne|fuori)\b"#, options: .regularExpression) != nil
    }
    /// Una cosa che non si puo' spostare davvero: il tempo, una bugia, la fiducia, il prezzo. Dopo "vola" e "corre" e' un modo di dire.
    static func astratta(_ w: String) -> Bool {
        let f = ScriptParser.fold(w)
        return f.range(of: #"^(?:temp[oi]|ann[oi]|or[ae]|giorn[oi]|mes[ei]|vit[ae]|bugi[ae]|menzogn[ae]|verita|fiduci[ae]|notizi[ae]|voc[ei]|pensier[oi]|mente|menti|memori[ae]|ricord[oi]|ide[ae]|sogn[oi]|fantasi[ae]|immaginazion[ei]|emozion[ei]|paur[ae]|rabbi[ae]|amor[ei]|odio|noia|felicita|storia|storie|fam[ae]|mod[ae]|prezz[oi]|cost[oi]|tass[ae]|debit[oi]|credit[oi]|risparmi[o]?|inflazion[ei]|economi[ae]|mercat[oi]|valor[ei]|interess[ei]|legg[ei]|problem[ai]|successo|fortun[ae]|progress[oi]|scienz[ae]|abitudin[ei])$"#, options: .regularExpression) != nil
            || f.count > 6 && f.range(of: #"(?:zion[ei]|ita|ezza|ezze|tudin[ei]|ismo)$"#, options: .regularExpression) != nil && !["citta", "stazione", "stazioni"].contains(f)
    }
    /// Una cosa e' un nome: da qualche parte ha davanti un articolo o una preposizione. "Diventa gialla", "piu' alte", "in alto", "la grande nave", "per salire": aggettivi, avverbi e verbi non si disegnano mai.
    static func eNome(_ parola: String, _ frasi: [String]) -> Bool {
        let p = ScriptParser.fold(parola)
        if p.range(of: #"^(?:\w{3,}(?:issim[oaie]|mente)|(?:alt|bass|cald|fredd|lent|velo[cz]|pesant|legger|dur|morbid|liquid|solid|pien|vuot|apert|chius|nuov|vecchi|bianc|ner|ross|verd|blu|giall|grigi|azzurr|bell|brutt|lisci|ruvid|umid|asciutt|tond|larg|strett|profond|vicin|lontan|destr|sinistr)h?[oaie]|intern[oaie]|estern[oaie]|dentro|fuori|sopra|sotto|davanti|dietro|indietro|avanti|retro|fondo|lato|lati|centro|meta|meglio|peggio|quasi|sempre|subito|insieme)$"#, options: .regularExpression) != nil { return false }
        // un verbo all'infinito: "per salire", "di galleggiare". Il mare, il bicchiere e il cratere no
        if p.count > 5, p.range(of: "(?:[aei]re|[aei]rsi)$", options: .regularExpression) != nil, p.range(of: "(?:iere|cratere|altare|alveare|collare|cellulare|mare)$", options: .regularExpression) == nil { return false }
        let davanti: Set<String> = ["il", "lo", "la", "l", "i", "gli", "le", "un", "uno", "una", "ogni", "questo", "questa", "questi", "queste", "quel", "quella", "quei", "quelle", "due", "tre", "quattro", "molti", "molte", "tanti", "tante", "alcuni", "alcune", "suo", "sua", "suoi", "sue"]
        let prep = "^(?:d|di|a|ad|da|in|con|su|per|tra|fra|senza|come|(?:d|dall|a|n|su|co)(?:el|ello|ella|ell|ei|egli|elle)|(?:a|da|su|co)(?:l|llo|lla|ll|i|gli|lle)|verso|lungo|contro|attraverso|sotto|sopra|dentro|dietro|attorno)$"
        for t in frasi {
            let L = LettoreSchema(t), w = L.f
            func dopoUnNome(_ i: Int) -> Bool {
                // "meno denso", "molto grande": un paragone lo fanno gli aggettivi
                if i > 0, ["piu", "meno", "molto", "troppo", "tanto", "cosi", "poco", "assai"].contains(w[i - 1]) { return false }
                guard i > 0 else { return true }
                if L.grezze[i - 1].last.map({ ",.;:".contains($0) }) == true { return L.nomi.contains { $0.h == i } }
                if davanti.contains(w[i - 1]) || w[i - 1].range(of: prep, options: .regularExpression) != nil { return true }
                // "il ghiaccio e la grandine", "di terra e mattoni": vale quello che vale per il primo
                if ["e", "ed", "o"].contains(w[i - 1]), i > 1 { return dopoUnNome(i - 2) && (L.nomi.contains { $0.h == i } || i > 2 && !davanti.contains(w[i - 3]) && L.nomi.contains { $0.da <= i - 2 && i - 2 <= $0.a }) }
                // "piccoli cristalli": un aggettivo in mezzo
                return i > 1 && L.nomi.contains { $0.h == i && $0.da < i }
            }
            for i in w.indices where Catalogo.nomina(p, w[i]) && dopoUnNome(i) && !L.nomi.contains(where: { $0.da <= i && i < $0.h }) { return true }
        }
        return false
    }
    /// "come un fiume", "Giovanni d'Esta", "la densita'": la parola c'e', ma in questa frase non e' una cosa che si vede.
    static func siVedeQui(_ cosa: String, in frase: String) -> Bool {
        let grezza = ScriptParser.content(cosa).first ?? cosa, capo = ScriptParser.fold(grezza), v = frase.replacingOccurrences(of: "\u{2019}", with: "'"), t = ScriptParser.fold(v), c = NSRegularExpression.escapedPattern(for: capo)
        // qualita' e misure: si vedono in una cosa, non da sole
        if capo.range(of: "^(?:volum[ei]|mass[ae]|struttur[ae]|form[ae]|superfici[e]?|\\w{3,}ezz[ae])$", options: .regularExpression) != nil, !capo.hasPrefix("carezz"), !capo.hasPrefix("cavezz") { return false }
        if capo.hasSuffix("ita"), capo.range(of: "^(?:univers|cav|estrem|local)ita$", options: .regularExpression) == nil, v.lowercased().contains(capo.dropLast() + "à") { return false }
        // un paragone parla di un'altra cosa, se la frase non la nomina anche per conto suo
        if t.components(separatedBy: capo).count == 2, t.range(of: "\\b(?:come|simil[ei] a[a-z]*|sembra(?:no)?|pare) (?:(?:un|uno|una|il|lo|la|i|gli|le|l)[ '] ?)?" + c + "\\b", options: .regularExpression) != nil { return false }
        // nome e cognome: il cognome non e' una cosa
        return v.range(of: "\\b(?!(?:Il|Lo|La|I|Gli|Le|Un|Uno|Una|Nel|Nella|Dal|Dalla|Quando|Se|In|Di|Per|Con) )\\p{Lu}\\p{L}+ (?:[Dd]'|[Dd]i |[Dd]a |[Dd]e |[Dd]el |[Dd]ella )?\\p{Lu}\\p{L}*", options: .regularExpression).map { r in ScriptParser.words(String(v[r])).last.map { ScriptParser.fold($0) } != capo } ?? true
    }
    static func senzaForma(_ cosa: String) -> Bool {
        ScriptParser.fold(cosa).range(of: #"^(?:muscol[oi]|galla|fatt[oi]|esempi[o]?|caus[ae]|motiv[oi]|part[ei]|pezz[oi]|cos[ae]|caric(?:a|he)|scaric(?:a|he)|zon[ae]|punt[oi]|mod[oi]|tip[oi]|volt[ae]|temp[oi]|moment[oi]|colp[oi]|grad[oi]|livell[oi]|quantita|pollin[ei]|pel[oi]|ond[ae]|segnal[ei]|energi[ae]|calor[ei]|forz[ae]|luc[ei]|suon[oi]|rumor[ei]|radiazion[ei]|pression[ei]|velocita|temperatur[ae]|direzion[ei]|gas|aria|vapor[ei]|ossigeno|fumo|vento|acqua|elettricita|corrent[ei]|spazi[o]?|vuot[oi]|pes[oi]|potenz[ae]|quest[oaie]|quell[oaie]|quei|quegli|molt[oaie]|tutt[oaie]|altr[oaie]|lung[oa]|lungh[ie]|cort[oaie]|debol[ei]|fort[ei]|grand[ei]|piccol[oaie]|parol[ae]|nom[ei]|numer[oi]|ann[oi]|mes[ei]|secol[oi]|settiman[ae]|autunno|inverno|estate|primavera|stagion[ei]|mattin[aeo]|ser[ae]|nott[ei]|giorn[oi]|metr[oi])(?:$| )"#, options: .regularExpression) != nil
            || soloParole(.init(id: "", azione: .mostra, cosa: cosa))
    }
    /// La frase parla di onde, luce, suono o calore che partono, arrivano, passano o rimbalzano.
    static func onde(_ t: String) -> Bool {
        let f = ScriptParser.fold(t)
        return f.range(of: #"\b(?:ond[ae]|segnal[ei]|wi-?fi|radio|luce|raggi\w*|suon[oi]|rumor[ei]|energia|calore|radiazion[ei]|vibrazion[ei]|impuls[oi])\b"#, options: .regularExpression) != nil
            && f.range(of: #"\b(?:rifle\w+|rimbalz\w+|respin\w+|attravers\w+|pass\w+|penetr\w+|ricev\w+|arriv\w+|cattur\w+|raccogli\w+|assorb\w+|indebol\w+|debol\w+|mand\w+|emett\w+|trasmett\w+|propag\w+|diffond\w+|irradi\w+|spedi\w+|ced(?:e|ono)|port\w+ fuori|butt\w+ fuori)\b"#, options: .regularExpression) != nil
    }
    /// Il soggetto principale: quello che si vede di piu'.
    func principale(_ s: Scena) -> String? {
        var n: [String: Int] = [:]
        for m in s.immagini { n[String(m.parte.prefix { $0 != "." }), default: 0] += 1 }
        let primo = n.sorted { a, b in a.value == b.value ? a.key < b.key : a.value > b.value }.first
        return primo.flatMap { s.soggetti[$0.key]?.costruttore }
    }
    /// Quello che il video fa gia' vedere, coi nomi delle sue parti.
    func giaDette(_ l: Lavoro) -> [String] {
        var gia: [String] = []
        for v in l.scena?.soggetti.values.map({ $0 }) ?? [] where v.costruttore != SoggettoCreato.chiaveSchema && v.costruttore != SoggettoCreato.chiaveDisegno {
            gia += [v.costruttore.replacingOccurrences(of: "_", with: " ")]
            guard let c = catalogo.con(l.creati).costruttori[v.costruttore] else { continue }
            gia += c.parole
            // una parte che dalla figura non si vede (il tubo dentro il frigorifero) si puo' disegnare da sola
            let foto = l.creati?[v.costruttore]?.foto
            for (id, p) in c.parti where foto == nil || foto?.zone?[id] != nil || (l.scena?.immagini ?? []).contains(where: { $0.parte.hasSuffix("." + id) && catalogo.spiega(evento: $0.evento) && $0.evento != "accende" }) { gia += (p.parole ?? []) + (id == "insieme" ? [] : [id.replacingOccurrences(of: "_", with: " ")]) }
        }
        return gia.map { ScriptParser.fold($0) }
    }
    /// Le ali dell'ape non sono l'ala dell'aereo: un pezzo pronto che entra nel video solo per una parola che e' una parte del soggetto della domanda resta fuori.
    func rubate(_ l: Lavoro) -> [String] {
        let d = ScriptParser.content(l.domanda).map { ScriptParser.fold($0) }
        func detto(_ P: [String]) -> Bool { P.contains { p in d.contains { Catalogo.nomina(ScriptParser.fold(p), $0) } } }
        let suoi = (l.creati ?? [:]).values.filter { $0.ritagliata && detto($0.parole) }.flatMap { $0.parti.filter { $0.id != "insieme" }.flatMap { ScriptParser.content($0.dice) } }.map { ScriptParser.fold($0) }
        guard !suoi.isEmpty else { return [] }
        return catalogo.costruttori.filter { k, c in l.creati?[k] == nil && !detto(c.parole) && c.parole.contains { p in suoi.contains { Catalogo.nomina(ScriptParser.fold(p), $0) } } }.map(\.key).sorted()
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
        let gia = giaDette(l)
        func nomina(_ t: String, _ cosa: String) -> Bool {
            let w = ScriptParser.words(t).map { ScriptParser.fold($0) }, c = ScriptParser.content(cosa).map { ScriptParser.fold($0) }
            return !c.isEmpty && c.allSatisfy { x in w.contains { Catalogo.nomina(x, $0) } }
        }
        var out: [FiguraChiesta] = []
        for r in raw.split(separator: "\n") where out.count < posti {
            let p = r.split(separator: "|").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .*\"'-")) }
            guard p.count >= 2, let k = p[0].split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }), frasi.indices.contains(k - 1), let cosa = Creatore.leggiSoggetti(p[1], domanda: l.domanda).first else { continue }
            // "valvola mitrale": per sapere se si vede gia' conta il primo nome, l'altro e' un aggettivo
            guard nomina(frasi[k - 1].testo, cosa), !FiguraGenerata.vietata(cosa), !Self.senzaForma(cosa), let capo = ScriptParser.content(cosa).first.map({ ScriptParser.fold($0) }), Self.eNome(capo, frasi.map(\.testo)) else { continue }
            if gia.contains(where: { Catalogo.nomina($0, capo) }) || !Self.siVedeQui(cosa, in: frasi[k - 1].testo) { continue }
            // "i muri" e "il muro" sono la stessa figura, in tutte e due le frasi
            if let k = out.firstIndex(where: { Creatore.stessa($0.cosa, cosa) }) { out[k].frasi += frasi.filter { nomina($0.testo, cosa) }.map(\.id).filter { !out[k].frasi.contains($0) }; continue }
            out.append(.init(cosa: cosa, frasi: frasi.filter { nomina($0.testo, cosa) }.map(\.id)))
        }
        return out
    }

    /// Una frase che non nomina nessuna figura ma ci sta: "il gas si allarga" si vede nel tubo in cui un'altra frase dice che gira; "spianano la roccia" sul blocco di pietra.
    static func alPosto(_ t: String, _ altre: [String], _ figure: [String]) -> String? {
        func figura(_ n: LettoreSchema.Nome) -> String? { figure.first { ScriptParser.content($0).first.map { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(n.testa)) } == true } }
        if let p = protagonista(t), p.range(of: "^(?:gas|aria|acqua|vapor[ei]|sangue|liquid[oi]|fluid[oi]|corrente|olio)$", options: .regularExpression) != nil {
            for a in altre where a != t && !a.hasSuffix("?") {
                let N = LettoreSchema(a).nomi
                guard let g = N.first(where: { ScriptParser.fold($0.testa) == p }) else { continue }
                if let c = N.first(where: { $0.h > g.h && ["in", "nel", "nello", "nella", "nell", "nei", "negli", "nelle", "dentro"].contains($0.prep) }).flatMap(figura) { return c }
            }
        }
        let pietra = "^(?:pietr[ae]|rocci[ae]|granito|calcare|sass[oi]|marmo|blocc[oh]i?)$"
        guard ScriptParser.words(t).contains(where: { ScriptParser.fold($0).range(of: pietra, options: .regularExpression) != nil }) else { return nil }
        return figure.first { ScriptParser.words($0).contains { ScriptParser.fold($0).range(of: pietra, options: .regularExpression) != nil } }
    }
    /// Dopo le immagini: le cose che le frasi nominano e la figura del video non sa far vedere si disegnano e si mettono al loro posto. Se una non viene, quella frase resta com'era.
    func conFigure(_ l: Lavoro, _ F: FiguraGenerata, libreria: LibreriaCreati? = nil, riservati: Int = 0) async throws -> Lavoro {
        guard let scena = l.scena, !(daSolo && l.schema != true && (l.immaginiSemplici ?? [:]).isEmpty && l.creatiUsati.isEmpty) else { return l }
        let frasi = frasiDaDisegnare(l), posti = max(0, min(5, SoggettoCreato.maxFigure - l.creatiUsati.count - riservati, ControlloScena.soggetti - scena.soggetti.count))
        guard !frasi.isEmpty else { return await insiemi(l, []) }
        let ho = Set(scena.soggetti.values.map(\.costruttore)).sorted().compactMap { catalogo.con(l.creati).costruttori[$0]?.dice }
        let mio = con(catalogo.con(l.creati))
        // le azioni che le frasi dicono, con le loro due cose: chi ne fa parte passa avanti
        let azioni = scena.frasi.compactMap { f in AzioneVisibile.passo(f.testo) { !Self.senzaForma($0.testa) && !AzioneVisibile.sciolta($0) }.map { (f: f, nomi: [$0.passo.da, $0.passo.a].compactMap { $0 } + ($0.passo.voci ?? [])) } }
        func agisce(_ cosa: String) -> Int { azioni.filter { $0.nomi.contains { Creatore.stessa($0, cosa) } }.count }
        /// Quanto conta: le frasi che la nominano, e il doppio quelle in cui fa lei l'azione.
        func peso(_ c: FiguraChiesta) -> Int { let capo = ScriptParser.content(c.cosa).first.map { ScriptParser.fold($0) } ?? ""; return c.frasi.count + frasi.filter { f in c.frasi.contains(f.id) && Self.protagonista(f.testo).map { Catalogo.nomina($0, capo) } == true }.count + agisce(c.cosa) }
        var chieste: [FiguraChiesta] = []
        if posti > 0 {
            var tutte = mio.leggiFigure(try await chiedi("Immagini", Self.figureSystem, Self.figurePrompt(l.domanda, frasi.map(\.testo), ho: ho, posti: posti + 1), .init(tetto: 80, temperatura: 0.1)), frasi, l, posti: posti + 1)
            // una cosa vera nominata in tre frasi o piu' (il blocco di pietra) conta piu' di quello che il modello ha detto una volta sola
            do {
                var viste = Set<String>()
                let nomi = scena.frasi.filter { !$0.testo.hasSuffix("?") }.flatMap { LettoreSchema($0.testo).nomi.map { ScriptParser.fold($0.testa) } }
                for n in nomi where viste.insert(n).inserted && tutte.count < 8 {
                    let quante = Set(scena.frasi.filter { f in LettoreSchema(f.testo).nomi.contains { Catalogo.nomina(ScriptParser.fold($0.testa), n) } }.map(\.id))
                    guard quante.count >= 3, !tutte.contains(where: { Creatore.stessa($0.cosa, n) }), let primo = scena.frasi.firstIndex(where: { quante.contains($0.id) }), let c = mio.leggiFigure("\(primo + 1) | \(n)", scena.frasi.map { ($0.id, $0.testo) }, l, posti: 1).first else { continue }
                    if try await !Creatore.idea(c.cosa, chiedi) { tutte.append(.init(cosa: c.cosa, frasi: Array(Set(c.frasi).union(quante)).sorted())) }
                }
            }
            chieste = Array(tutte.enumerated().sorted { let a = peso($0.element), b = peso($1.element); return a == b ? $0.offset < $1.offset : a > b }.map(\.element).prefix(posti))
            // il modello ne dice poche, ma le frasi nominano cose vere: prima quelle nominate di piu'. Meglio la cosa giusta che la stessa figura un'altra volta
            if chieste.count < min(4, posti) {
                var viste = Set<String>()
                let righe = frasi.enumerated().flatMap { k, f in LettoreSchema(f.testo).nomi.map { "\(k + 1) | \($0.testa)" } }.filter { viste.insert(String($0.split(separator: "|")[1])).inserted }
                let altre = righe.compactMap { mio.leggiFigure($0, frasi, l, posti: 1).first }.enumerated().sorted { let a = peso($0.element), b = peso($1.element); return a == b ? $0.offset < $1.offset : a > b }.map(\.element)
                for c in altre.prefix(8) where chieste.count < min(4, posti) && !chieste.contains(where: { Creatore.stessa($0.cosa, c.cosa) }) {
                    if try await !Creatore.idea(c.cosa, chiedi) { chieste.append(c) }
                }
            }
        }
        // "con scalpelli e martelli": gli attrezzi che la frase nomina si vedono sempre. Il primo di ogni frase passa davanti a una cosa detta una volta sola; un altro puo' aggiungersi, perche' non prende un posto suo nella scena
        if posti > 0 {
            var ferri: [String] = [], inPiu = 1
            for f in frasi {
                for (k, n) in Self.attrezzi(f.testo).prefix(2).enumerated() {
                    guard let c = mio.leggiFigure("1 | \(n.testa)", [f], l, posti: 1).first else { continue }
                    if let j = chieste.firstIndex(where: { Creatore.stessa($0.cosa, c.cosa) }) { ferri.append(chieste[j].cosa); continue }
                    if chieste.count >= posti, k > 0, inPiu == 0 { continue }
                    if try await Creatore.idea(c.cosa, chiedi) { continue }
                    if chieste.count >= posti { if k == 0, let j = chieste.lastIndex(where: { peso($0) <= 1 && !ferri.contains($0.cosa) }) { chieste.remove(at: j) } else if inPiu > 0 { inPiu -= 1 } else { continue } }
                    chieste.append(.init(cosa: c.cosa, frasi: [f.id])); ferri.append(c.cosa)
                }
            }
        }
        // "il ragno cammina sui fili": c'e' il ragno e mancano i fili. Una sola cosa in piu', e solo se c'e' posto o se ne prende il posto a una che non fa niente
        if posti > 0 {
            func ce(_ n: String) -> Bool { chieste.contains { Creatore.stessa($0.cosa, n) } || (l.creati ?? [:]).values.contains { $0.foto != nil && Creatore.stessa($0.nome, n) } }
            let mancano = azioni.filter { $0.nomi.count == 2 }.compactMap { x -> (String, Scena.Frase)? in let via = x.nomi.filter { !ce($0) }; return via.count == 1 ? (via[0], x.f) : nil }
            for (n, f) in mancano.sorted(by: { agisce($0.0) > agisce($1.0) }).prefix(3) {
                guard let c = mio.leggiFigure("1 | \(n)", [(f.id, f.testo)], l, posti: 1).first, !chieste.contains(where: { Creatore.stessa($0.cosa, c.cosa) }) else { continue }
                let via = chieste.count < posti ? nil : chieste.lastIndex { agisce($0.cosa) == 0 && peso($0) <= 1 }
                guard chieste.count < posti || via != nil else { break }
                if try await Creatore.idea(c.cosa, chiedi) { continue }
                if let via { chieste.remove(at: via) }
                chieste.append(c); await log("Immagini", "\(c.cosa): serve per far vedere l'azione in \(f.id)"); break
            }
        }
        var pronte: [String: SoggettoCreato] = [:]
        for c in chieste {
            // una scultura tenuta non si puo' mettere in una frase sola (mettiFoto vuole una figura ritagliata): allora si disegna
            if let s = libreria?.cerca(c.cosa), s.ritagliata { pronte[c.cosa] = s; continue }
            if let no = try await Creatore.nonSiCrea(c.cosa, chiedi) { await log("Scultore", no); chieste.removeAll { $0 == c } }
        }
        // il Sole, la Terra, una foglia: nel catalogo ci sono gia', fatti bene. Ridisegnarli darebbe due versioni della stessa cosa
        let nostre = Dictionary(chieste.compactMap { c in pronte[c.cosa] == nil ? delCatalogo(c.cosa, l).map { (c.cosa, $0) } : nil }) { a, _ in a }
        chieste.removeAll { nostre[$0.cosa] != nil }
        let R = chieste.filter { pronte[$0.cosa] == nil }.map { c in FiguraGenerata.Richiesta(cosa: c.cosa, frasi: frasi.filter { c.frasi.contains($0.id) }.map(\.testo), materia: Materie.trova(c.cosa, frasi: scena.frasi.map(\.testo), fonti: l.fonti.filter { $0.lingua != "en" }.map(\.testo))) }
        if !R.isEmpty { pronte.merge(try await F.crea(R, domanda: l.domanda, seme: UInt64(max(0, l.seme)))) { a, _ in a } }
        let piatte = pronte
        // il rilievo costa memoria: con il soggetto, al massimo due figure tonde
        if l.creatiUsati.count + pronte.count <= 3 { pronte = try await F.inTondo(pronte, seme: UInt64(max(0, l.seme))) }
        // ogni frase mostra la cosa che nomina; se ne nomina due, quella che non si e' appena vista. Contano anche le figure gia' fatte per la domanda, oltre al soggetto principale
        let capo = principale(scena)
        var figure = chieste.compactMap { c in pronte[c.cosa].map { (cosa: c.cosa, s: $0) } }
        for (k, c) in (l.creati ?? [:]).sorted(by: { $0.key < $1.key }) where l.schema != true && c.ritagliata && k != capo && k != SoggettoCreato.chiaveDentro(catalogo.con(l.creati).creati?[capo ?? ""]?.nome ?? "") && !k.hasSuffix("_dentro") { figure.append((c.nome, c)) }
        var x = l, ultima = ""
        for f in scena.frasi {
            let w = ScriptParser.words(f.testo).map { ScriptParser.fold($0) }, primo = Self.protagonista(f.testo)
            func nomina(_ c: String) -> Bool { let q = ScriptParser.content(c).map { ScriptParser.fold($0) }; return !q.isEmpty && q.allSatisfy { a in w.contains { Catalogo.nomina(a, $0) } } }
            func primaria(_ c: String) -> Bool { primo.map { p in ScriptParser.content(c).first.map { Catalogo.nomina(p, ScriptParser.fold($0)) } == true } == true }
            var adatte = figure.filter { q in nomina(q.cosa) || chieste.contains { $0.cosa == q.cosa && $0.frasi.contains(f.id) } }.sorted { a, b in (a.s.chiave == ultima ? 1 : 0, primaria(a.cosa) ? 0 : 1) < (b.s.chiave == ultima ? 1 : 0, primaria(b.cosa) ? 0 : 1) }
            // l'ultima frase chiude sul protagonista, se lo nomina: e' lui che risponde alla domanda
            if f.id == scena.frasi.last?.id, let k = capo, let s = l.creati?[k], s.ritagliata, nomina(s.nome), let n = con(catalogo.con(x.creati)).mettiFigura(x, frase: f.id, s) { x = n; ultima = k; continue }
            var ospite = false
            if adatte.isEmpty, !f.testo.hasSuffix("?"), !f.immagini.contains(where: { catalogo.spiega(evento: $0.evento) && !["accende", "spinge"].contains($0.evento) }) || Self.termica(f.testo) != nil || Self.onde(f.testo), let q = Self.alPosto(f.testo, scena.frasi.map(\.testo), figure.map(\.cosa)) { adatte = figure.filter { $0.cosa == q }; ospite = true }
            let libera = ospite || frasi.contains { $0.id == f.id } || l.schema == true && cartello(l, f)
            if let c = adatte.first(where: { libera || primaria($0.cosa) }), !f.immagini.contains(where: { m in x.scena?.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore == c.s.chiave }) {
                if let n = con(catalogo.con(x.creati)).mettiFigura(x, frase: f.id, c.s) { x = n; ultima = c.s.chiave; continue }
                await log("Immagini", "\(c.cosa): in quella frase la figura non entra, resta quella di prima")
            }
            ultima = f.immagini.last.flatMap { m in scena.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore } ?? ultima
        }
        for (cosa, n) in nostre.sorted(by: { $0.key < $1.key }) {
            for f in scena.frasi where frasi.contains(where: { $0.id == f.id }) && Self.protagonista(f.testo).map({ p in ScriptParser.content(cosa).contains { Catalogo.nomina(ScriptParser.fold($0), p) } }) == true && Self.siVedeQui(cosa, in: f.testo) {
                if let y = con(catalogo.con(x.creati)).mettiSoggetto(x, frase: f.id, n) { x = y }
            }
        }
        // uno schema: dove resta solo una lastra con parole si rivede una figura gia' disegnata, se la frase parla di lei o e' il seguito di quella che la mostra. La stessa cenere in otto frasi su dieci non spiega niente
        if l.schema == true, let s = x.scena {
            func sua(_ f: Scena.Frase) -> SoggettoCreato? { f.immagini.first.flatMap { m in figure.first { $0.s.chiave == s.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore }?.s } }
            for f in s.frasi where cartello(x, f) {
                // un oggetto pronto che la frase nomina: da solo, senza le lastre attorno
                let nomi = LettoreSchema(f.testo).nomi.map(\.testa)
                guard let n = nomi.first(where: { catalogo.oggetti?.quale($0, fra: nomi) != nil && !Self.senzaForma($0) }), let parola = ControlloScena.taglia(f.testo).first(where: { ScriptParser.fold($0).contains(ScriptParser.fold(n)) }) else { continue }
                if let y = con(catalogo.con(x.creati)).mettiPasso(x, f.id, .init(passo: .init(id: "", azione: .mostra, voci: [n]), parola: parola, punti: 0, dove: 0)) { x = y }
            }
            for (i, f) in s.frasi.enumerated() where cartello(x, f) {
                func ostacolo(_ t: String) -> Bool { t.range(of: "(?i)attravers|assorb|penetr", options: .regularExpression) != nil }
                let passa = ostacolo(f.testo)
                func parla(_ c: SoggettoCreato) -> Bool { let w = LettoreSchema(f.testo).nomi.map(\.testa); return (c.parole + c.parti.flatMap(\.parole)).contains { p in w.contains { Catalogo.nomina(ScriptParser.fold(p), ScriptParser.fold($0)) } } }
                func qui(_ k: Int) -> String? { x.scena?.frasi[k].immagini.first.flatMap { m in x.scena?.soggetti[String(m.parte.prefix { $0 != "." })]?.costruttore } }
                guard let v = s.frasi.indices.sorted(by: { (passa && !ostacolo(s.frasi[$0].testo) ? 1 : 0, abs($0 - i)) < (passa && !ostacolo(s.frasi[$1].testo) ? 1 : 0, abs($1 - i)) }).lazy.compactMap({ j in sua(s.frasi[j]).flatMap { c in passa || parla(c) || (abs(j - i) == 1 && s.frasi.indices.filter { k in qui(k) == c.chiave }.count < 3) ? c : nil } }).first, let n = con(catalogo.con(x.creati)).mettiFigura(x, frase: f.id, v) else { continue }
                x = n
            }
        }
        // due o tre cose nella stessa frase: tutte nella stessa scena
        x = await insiemi(x, chieste.compactMap { c in piatte[c.cosa].map { (c.cosa, $0) } })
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
        guard !daSolo, let scena = l.scena, l.schema != true, l.creatiUsati.count < SoggettoCreato.maxFigure else { return l }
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

    /// La cosa ha gia' il suo soggetto 3D: conta il nome del soggetto, non una sua parola larga ("mondo", "vista"), e non uno che porta via il nome a un pezzo del protagonista.
    func delCatalogo(_ cosa: String, _ l: Lavoro) -> String? {
        guard let capo = ScriptParser.content(cosa).first.map({ ScriptParser.fold($0) }), ScriptParser.content(cosa).count == 1 else { return nil }
        let no = Set(rubate(l) + (l.esclusi ?? []))
        return catalogo.costruttori.filter { k, c in c.pronto && c.soloSeChiesto != true && catalogo.creati?[k] == nil && !no.contains(k) && Catalogo.nomina(k, capo) }.map(\.key).sorted().first
    }
    /// Un soggetto del catalogo in una frase: la parte e l'evento che la frase dice, o lui intero. nil = la scena non passerebbe i controlli.
    func mettiSoggetto(_ l: Lavoro, frase id: String, _ n: String) -> Lavoro? {
        guard var s = l.scena, let f = s.frasi.first(where: { $0.id == id }) else { return nil }
        let comp = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true), nome = s.soggetti.first { $0.value.costruttore == n }?.key ?? n
        guard s.soggetti[nome] != nil || s.soggetti.count < ControlloScena.soggetti, let v = s.soggetti[nome] ?? comp.predefiniti([n], testo: f.testo).first?.sog else { return nil }
        let o = opzioni(f.testo, [(n, v)], domanda: [n]).first, r = o?.parte ?? "insieme"
        guard let q = catalogo.parte(v, r), let parola = o?.parola ?? ControlloScena.taglia(f.testo).first(where: { w in ScriptParser.words(w).contains { Catalogo.nomina(n, ScriptParser.fold($0)) } }) else { return nil }
        let e = comp.sicuri(q, frase: f.testo, di: v).first { catalogo.spiega(evento: $0) && comp.argomenti(q, $0, frase: f.testo, di: v) != nil } ?? "avvicina"
        s.soggetti[nome] = v
        for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == id {
            s.atti[a].frasi[i].immagini = [.init(id: "I0", parola: parola.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), parte: nome + "." + r, evento: e, argomenti: comp.argomenti(q, e, frase: f.testo, di: v)?.mapValues { .testo($0) } ?? [:], prima: String("prima: \(comp.chiama(q, r))".prefix(80)), dopo: String("\(comp.chiama(q, r)): \(Self.nome(evento: e))".prefix(80)), taglio: "frase",
                                                      vista: .init(piano: "intero", ambiente: "vuoto", lato: "tre_quarti", mossa: "entra"))]
            s.atti[a].frasi[i].sottotitoli = []; s.atti[a].frasi[i].sottotitoli = RigheSchermo.fai(s.atti[a].frasi[i])
        } }
        s.rinumera()
        guard case .success(let y) = comp.verificata(s) else { return nil }
        var x = l; x.scena = y; x.senzaImmagine?.removeAll { $0 == id }; x.immaginiSemplici = immaginiSemplici(y, senza: x.senzaImmagine ?? [])
        return x
    }

    /// La figura al posto di quella della frase, quando la voce la nomina. Se la frase dice anche che cosa le succede, si vede succedere. nil = la scena non passerebbe i controlli.
    func mettiFigura(_ l: Lavoro, frase id: String, _ c: SoggettoCreato) -> Lavoro? {
        guard var s = l.scena, let testo = s.frasi.first(where: { $0.id == id })?.testo else { return nil }
        let nomi = c.parole.map { ScriptParser.fold($0) }, parola = ControlloScena.taglia(testo).first { w in ScriptParser.words(w).contains { x in nomi.contains { Catalogo.nomina($0, ScriptParser.fold(x)) } } }
        // l'aggancio e' la parola che la nomina: mettiFoto tiene quello che trova nella frase
        if let parola { for a in s.atti.indices { for i in s.atti[a].frasi.indices where s.atti[a].frasi[i].id == id && !s.atti[a].frasi[i].immagini.isEmpty { s.atti[a].frasi[i].immagini[0].parola = parola } } }
        let vecchie = s.frasi.first { $0.id == id }?.immagini ?? []
        var prima = l; prima.scena = s
        guard var x = mettiFoto(prima, frase: id, c), let y = x.scena else { return nil }
        let k = catalogo.con(x.creati), comp = Compilatore(k, controllo: con(k).controllo, comeScritto: l.tuo == true)
        var z = y
        for a in z.atti.indices { for i in z.atti[a].frasi.indices where z.atti[a].frasi[i].id == id { for j in z.atti[a].frasi[i].immagini.indices {
            let m = z.atti[a].frasi[i].immagini[j], sog = z.soggetti[String(m.parte.prefix { $0 != "." })]
            z.atti[a].frasi[i].immagini[j].prima = String("prima: \(c.dice), da lontano".prefix(80))
            guard let sog, let q = k.parte(sog, "insieme"), case let suo = Self.suoCaldo(testo, c.parole), let e = Self.termica(testo).flatMap({ suo && q.eventi[$0] != nil ? $0 : nil }) ?? (Self.onde(testo) && q.eventi["propaga"] != nil ? "propaga" : nil) ?? LettorePunta(testo).momenti([], figura: c.parole.map { ScriptParser.fold($0) }).lazy.compactMap(\.evento).first(where: { q.eventi[$0] != nil }) ?? comp.sicuri(q, frase: testo, di: sog).first(where: { k.spiega(evento: $0) && $0 != "trasforma" && (suo || !["scalda", "raffredda"].contains($0)) && ($0 != "libera" || Self.esceDaLui(testo)) }) else { continue }
            z.atti[a].frasi[i].immagini[j].evento = e
            z.atti[a].frasi[i].immagini[j].argomenti = comp.argomenti(q, e, frase: testo, di: sog)?.mapValues { .testo($0) } ?? [:]
            z.atti[a].frasi[i].immagini[j].dopo = String("\(c.dice): \(Self.nome(evento: e))".prefix(80))
        } } }
        // una frase lunga non resta ferma su una cosa sola: se nomina anche il soggetto di prima, lontano da questa, si vedono tutti e due
        let T = ControlloScena.taglia(testo).map(ControlloScena.norma)
        if TempiScena.stima([testo]) - 1.1 > Compilatore.fermaAlMassimo, let p = parola, let i = T.firstIndex(of: ControlloScena.norma(p)),
           let v = vecchie.first(where: { m in !SchemaVideo.suo(m.parte) && z.soggetti[String(m.parte.prefix { $0 != "." })] != nil }), let q = z.soggetti[String(v.parte.prefix { $0 != "." })], let P = k.costruttori[q.costruttore]?.parole,
           let j = T.indices.first(where: { j in abs(j - i) >= 5 && T.filter { $0 == T[j] }.count == 1 && P.contains { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(T[j])) } }) {
            var u = z, m = v; m.parola = ControlloScena.taglia(testo)[j]; m.etichette = []; m.misura = nil; m.insieme = []
            // "l'elica spinge l'acqua indietro, e cosi' il sottomarino avanza": avanza anche lui, non resta fermo davanti alla camera
            if m.parte.hasSuffix(".insieme"), !k.spiega(evento: m.evento), let Q = k.parte(q, "insieme"), let e = LettorePunta(testo).momenti([], figura: P.map { ScriptParser.fold($0) }).lazy.compactMap(\.evento).first(where: { Q.eventi[$0] != nil }) { m.evento = e; m.argomenti = [:]; m.vista.piano = "intero"; m.vista.mossa = e == "scorre" ? "scorre" : "ferma"; m.dopo = String("\(k.costruttori[q.costruttore]?.dice ?? ""): \(Self.nome(evento: e))".prefix(80)) }
            for a in u.atti.indices { for n in u.atti[a].frasi.indices where u.atti[a].frasi[n].id == id { if j < i { u.atti[a].frasi[n].immagini.insert(m, at: 0) } else { u.atti[a].frasi[n].immagini.append(m) } } }
            u.rinumera()
            if case .success(let b) = comp.verificata(u) { x.scena = b; x.immaginiSemplici = con(k).immaginiSemplici(b, senza: x.senzaImmagine ?? []); return x }
        }
        if case .success(let v) = comp.verificata(z) { x.scena = v; x.immaginiSemplici = con(k).immaginiSemplici(v, senza: x.senzaImmagine ?? []) }
        return x
    }
}
