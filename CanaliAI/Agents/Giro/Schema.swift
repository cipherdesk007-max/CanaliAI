import Foundation

/// Quello che non ha una forma (un messaggio che viaggia, una password controllata, i prezzi che salgono) si fa vedere come schema: blocchi col nome che fanno quello che dice la frase.
/// Un passo per frase. Azioni da un elenco chiuso, nomi copiati dalla frase: il codice legge la frase e propone, il modello sceglie un numero. Quello che la frase non dice non si disegna. Disegno: lib/cs-schema.js.
struct SchemaVideo: Codable, Hashable, Sendable {
    enum Esito: String, Codable, Sendable { case pari, primo, secondo, contrario, insieme, strada }
    struct Passo: Codable, Hashable, Sendable {
        var id: String, azione: Azione
        var cosa: String? = nil, da: String? = nil, a: String? = nil, porta: String? = nil, voci: [String]? = nil, esito: Esito? = nil
        /// "diviso in due parti": quanti pezzi, se la frase lo dice. Da 2 a 6.
        var quante: Int? = nil
        /// Tutte le parole scritte sui blocchi.
        var nomi: [String] { [cosa, da, a, porta].compactMap { $0 } + (voci ?? []) }
    }
    var passi: [Passo]
    /// Quello che la AI ha trovato o fatto per le parole senza oggetto (Attrezzista.swift).
    var oggetti: [OggettoCreato]? = nil
    /// Solo le cose, senza scritte: per farle guardare alla cieca.
    var provino: Bool? = nil
    static let massimo = 24, lettere = 24

    enum Azione: String, Codable, Sendable, CaseIterable {
        case viaggia, passaggi, trasforma, nasconde, svela, elenca, divide, collega, rompe, moltiplica, riempie, svuota, ordina, cerca, confronta, cresce, cala, apre, blocca, decide, ripete, aspetta, fa, mostra
        /// L'evento del catalogo che lo muove. Stesso elenco di AZIONI in cs-schema.js: una prova li confronta.
        var evento: String {
            switch self {
            case .viaggia: "attraversa"; case .passaggi, .elenca: "forma"; case .trasforma, .nasconde, .svela: "trasforma"; case .divide, .decide: "separa"; case .collega: "unisce"; case .rompe: "cede"
            case .moltiplica: "moltiplica"; case .riempie: "riempie"; case .svuota: "svuota"; case .ordina: "allinea"; case .cerca, .apre: "apre"; case .confronta: "confronta"; case .cresce: "gonfia"; case .cala: "stringe"
            case .blocca: "blocca"; case .ripete: "orbita"; case .aspetta: "scorre"; case .fa: "propaga"; case .mostra: "accende"
            }
        }
    }
    /// Senza questi dati un passo non si puo' disegnare.
    static func completo(_ p: Passo) -> Bool {
        let n = p.voci?.count ?? 0
        guard p.nomi.allSatisfy({ !$0.isEmpty && $0.count <= lettere && $0.rangeOfCharacter(from: CharacterSet(charactersIn: "<>{}")) == nil }), n <= 6, (2...6).contains(p.quante ?? 2) else { return false }
        switch p.azione {
        case .viaggia: return p.cosa != nil && (p.da != nil || p.a != nil) || p.da != nil && p.a != nil
        case .trasforma: return p.da != nil && p.a != nil
        case .confronta: return n == 2
        case .passaggi, .elenca, .collega, .rompe, .cresce, .cala, .ripete, .mostra: return n >= 1
        case .fa: return p.porta != nil && (p.da != nil || p.a != nil) || p.da != nil && p.a != nil
        case .riempie: return p.cosa != nil || p.a != nil
        case .svuota: return p.cosa != nil || p.da != nil
        case .apre, .blocca: return p.cosa != nil || p.porta != nil
        case .nasconde, .svela, .divide, .moltiplica, .ordina, .cerca, .decide, .aspetta: return p.cosa != nil
        }
    }
    static func guasti(_ s: SchemaVideo?, parti: [String]) -> [String] {
        guard let P = s?.passi, (1...massimo).contains(P.count) else { return ["numero di passi"] }
        var e = P.filter { !completo($0) || $0.id.range(of: #"^p[0-9]{1,2}$"#, options: .regularExpression) == nil }.map { "passo \($0.id)" }
        if Set(P.map(\.id)).count != P.count || P.map(\.id) != parti { e.append("parti e passi diversi") }
        return e + OggettoCreato.guasti(s?.oggetti)
    }
}

extension SoggettoCreato {
    static let chiaveSchema = "creato_schema"
    static func schema(_ passi: [SchemaVideo.Passo]) -> SoggettoCreato {
        .init(nome: "schema", dice: "uno schema a blocchi", parole: ["schema"], via: .schema, parti: passi.map { .init(id: $0.id, dice: String(LettoreSchema.dice($0).prefix(60)), parole: []) }, schema: .init(passi: passi))
    }
}

/// Legge una frase italiana quanto basta per disegnarla: i nomi (con la preposizione davanti), i verbi che sappiamo far vedere, chi fa che cosa. Regole generali, nessuna parola di un argomento.
struct LettoreSchema {
    struct Nome: Hashable { var da: Int, a: Int, prep: String, testo: String, testa: String, h: Int }
    struct Proposta: Hashable { var passo: SchemaVideo.Passo, parola: String, punti: Int, dove: Int }
    typealias A = SchemaVideo.Azione

    let grezze: [String], f: [String]
    private(set) var nomi: [Nome] = []
    private var verbi: [(i: Int, azione: A, r: String)] = []
    private var pronome: Set<Int> = []

    // MARK: parole

    private static func insieme(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
    private static let articoli = insieme("il lo la i gli le l un uno una ogni questo questa questi queste quest quello quella quelli quelle quel quei quegli quell")
    private static let base: [String: String] = {
        var m: [String: String] = [:]
        for (p, v) in [("di", "del dello della dell dei degli delle d di"), ("a", "al allo alla all ai agli alle a ad verso"), ("da", "dal dallo dalla dall dai dagli dalle da"), ("in", "nel nello nella nell nei negli nelle in dentro"), ("su", "sul sullo sulla sull sui sugli sulle su sopra sotto"),
                       ("con", "con col coi"), ("per", "per"), ("tra", "tra fra"), ("no", "senza attraverso contro come durante dopo prima")] { for x in insieme(v) { m[x] = p } }
        return m
    }()
    private static let nude = insieme("di d a ad da in su con per tra fra verso senza attraverso contro come durante dentro sopra sotto dopo prima")
    /// Davanti al nome, e non fanno parte del nome.
    private static let davanti = insieme("solo sola primo prima primi prime secondo seconda terzo terza ultimo ultima ultimi ultime nuovo nuova nuovi nuove stesso stessa stessi stesse altro altra altri altre altr grande grandi piccolo piccola piccoli piccole vecchio vecchia proprio propria propri proprie suo sua suoi sue mio mia nostro nostra tuo tua tuoi tue loro intero intera vero vera veri vere due tre quattro cinque sei sette otto nove dieci cento mille mila milioni miliardi molti molte tanti tante pochi poche tutti tutte tutto tutta alcuni alcune vari varie diversi diverse semplice semplici singolo singola singoli singole certo certa certi certe piu meno troppi troppe qualche poco poca molta molto tanta tanto")
    /// Cominciano un nome anche senza articolo: "alcune istruzioni", "piu' soldi".
    private static let quanti = insieme("alcuni alcune molti molte tanti tante pochi poche tutti tutte vari varie diversi diverse due tre quattro cinque sei sette otto nove dieci cento mille piu meno troppi troppe qualche altri altre milioni miliardi migliaia centinaia decine")
    private static let pochi = ["due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6]
    /// Nomi che non sono una cosa da disegnare.
    private static let vaghi = insieme("cosa cose modo modi volta volte esempio caso casi tipo tipi parte parti fine inizio punto momento momenti tempo giorno giorni anno anni mese mesi settimana ora ore minuto minuti secondo secondi attimo motivo fatto serie base mezzo posto poco resto qualcosa niente nulla ordine giro via conto uno una altro altra altri altre meno piu tutto tutti tutte quanto mondo giusto forza capo breve genere milioni miliardi migliaia centinaia mila cui chi se")
    private static let fermi: Set<String> = ScriptParser.stopWords.union(ParolaForte.servizio).union(insieme("migliore migliori peggiore peggiori maggiore maggiori minore minori ed od poi infine quindi allora cosi ancora gia sempre mai subito solo anche pure invece altrimenti oppure appena finche mentre dove quando perche ma pero dunque insieme fu furono fosse fossero venne vennero veniva venivano sia siano uguale uguali vicino lontano davanti dietro dentro fuori sopra sotto troppo presto tardi bene male adesso oggi ieri domani lascia lasciano permette permettono vengono viene no si"))
    private static let aggettivo = #"(?:al[ei]|cil[ei]|omun[ei]|ic[oa]|iche|ici|iv[oaie]|os[oaie]|ar[ie]|ari[oa]|es[ei]|bil[ei]|[aiu]t[oaie]|ent[ei]|ant[ei]|ern[oaie]|egret[oaie]|fint[oaie]|fals[oaie]|ibero|ibera|iberi|ibere)$"#
    /// Radici dei verbi che sappiamo far vedere. Ogni riga: azione, sottotipo, come comincia il verbo.
    private static let radici: [(A, String, String)] = [
        (.viaggia, "manda", #"(?:mand|invi|sped|trasmett|trasmess|consegn|recapit|inoltr|distribu|restitu|condivid)\w+|(?:prest|vers|caric|pubblic|vend)(?:a|ano|are|at\w|ava|avano|e|ono|ere|ut\w)"#), (.viaggia, "riceve", #"(?:ricev|scaric|incass|guadagn)\w+"#), (.viaggia, "va", #"(?:arriv|entr|raggiung|raggiunt|torn|ritorn|giung)\w+"#), (.viaggia, "gira", #"(?:viaggi|part[eio]\w*|passa|passano|passare|esce|escono|va|vanno|spost\w+|trasport\w+)\w*"#),
        (.passaggi, "segue", #"(?:esegu|segu[eoi])\w*"#), (.trasforma, "in", #"(?:trasform|convert|tradu[cr]|tradott|tramut)\w+"#), (.trasforma, "diventa", #"divent\w+"#),
        (.nasconde, "", #"(?:cifr(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|codific\w+|crittograf(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|nascond\w+|nascost\w+|mascher(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|rimescol\w+)"#), (.svela, "", #"(?:decifr|decodific|decritt|svel|rivel)\w+"#),
        (.divide, "", #"(?:divid|divis|spezzett|suddivi|frazion|scompon|scompost|smist|spart)\w+"#), (.collega, "", #"(?:colleg(?:a|ano|are|at\w|hi\w*)|connett\w+|conness[oaie]|unisc\w+|uniscono|unit[oaie]|lega|legano|legat\w|aggancia\w*|comunica\w*)"#),
        (.rompe, "", #"(?:romp\w+|ruppe\w*|rott[oaie]|interromp\w+|interrott\w|interrupp\w+|cad\w+|croll(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|guast(?:a|ano|arsi|at\w|ava|avano|o|arono)|spezza|spezzano|spezzat\w|sfasc\w+)"#),
        (.moltiplica, "", #"(?:moltiplic\w+|duplic\w+|replic\w+|copia|copiano|copiare|copiat\w|riprodu\w+|riprodott\w|ricopi\w+|diffond\w+|diffus[oaie])"#),
        (.riempie, "", #"(?:salv(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|conserv\w+|memorizz\w+|archivi(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|registr(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|riemp\w+|accumul\w+|deposit(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|raccogli\w+|raccolt[oaie]|contien\w+|contengono|scriv\w+|scritt[oaie]|mett(?:e|ono)|custodi\w+)"#),
        (.svuota, "", #"(?:svuot\w+|cancell(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|elimin\w+|consum(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|preleva\w*|spend\w+|spes[oaie]|esaur\w+|sottra\w+|tolgono|toglie)"#),
        (.ordina, "", #"(?:ordin(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|riordin\w+|classific\w+)"#), (.cerca, "", #"(?:cerca|cercano|cercare|cercat\w|trov(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|recuper(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|legge|leggono|leggere|lett[oaie]|pesca|pescano|sceglie|scelgono)"#),
        (.confronta, "", #"(?:confront(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|paragon\w+|corrispond\w+|coincid\w+|super(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|somigli\w+|assomigli\w+)"#),
        (.cresce, "", #"(?:cresc\w+|cresciut\w|aument(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|rincar\w+|sale|salgono|salire|salit[oaie]|saliva|salivano|sali|salirono|alza|alzano|alzat\w)"#), (.cala, "", #"(?:cal(?:a|ano|are|at\w|ava|avano|o|arono)|scend\w+|sces[oaie]|diminui\w+|ridu[cr]\w+|ridott\w|abbass\w+|svalut\w+)"#),
        (.apre, "apre", #"(?:apre|aprono|aprire|apert[oaie]|sblocc\w+)"#), (.apre, "accetta", #"(?:accett\w+|approv(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|autorizz\w+|ammett\w+|ammess[oaie]|convalid\w+)"#),
        (.blocca, "", #"(?:blocc\w+|impedi\w+|ferma|fermano|fermare|fermat\w|rifiut(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|respin\w+|boccia|bocciano|bocciat\w|viet\w+|scart(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando))"#),
        (.ripete, "", #"(?:ripet\w+|ricominci\w+|riparte|ripartono)"#), (.aspetta, "", #"(?:aspett(?:a|ano|are)|attend\w+)"#),
    ]
    /// Dopo "la" e "le" sono quasi sempre nomi, non verbi col pronome davanti.
    private static let nomiVerbo = insieme("porta parte copia cifra legge spesa vendita ordine cerca scritta scelta raccolta salita consegna manda? entrata uscita lettera lettere letture ricevuta divisione unita lega apertura copie parti porte leggi")

    // MARK: lettura

    init(_ frase: String) {
        grezze = ControlloScena.taglia(frase); f = grezze.map { ScriptParser.fold(ControlloScena.norma($0)) }
        var i = 0
        while i < f.count { if let n = nome(da: i) { nomi.append(n); i = n.a + 1 } else { i += 1 } }
        for i in f.indices where !occupata(i) && !Self.fermiVerbo(f[i]) {
            guard let r = Self.radici.first(where: { f[i].range(of: "^(?:" + $0.2 + ")$", options: .regularExpression) != nil }) else { continue }
            // "la rete collegata": un participio attaccato al suo nome, senza ausiliare, non racconta un fatto
            verbi.append((i, r.0, r.1))
        }
        // nomi senza articolo: accanto a un verbo ("arrivano pacchetti"), o con la maiuscola
        for i in f.indices where !occupata(i) && !verbi.contains(where: { $0.i == i }) && buono(i) && !f[i].hasSuffix("mente") {
            let maiuscola = i > 0 && !chiude(i - 1, ".?!:") && grezze[i].first?.isUppercase == true
            let dopoNome = i > 0 && !chiude(i - 1) && nomi.contains { $0.a == i - 1 && $0.prep.isEmpty }     // "il bug resta nascosto": un verbo, non un nome
            if maiuscola || !dopoNome && verbi.contains(where: { $0.i == i - 1 && !chiude(i - 1) || $0.i == i + 1 && !chiude(i) }) || i == 0 && f.count > 1 && f[1] == "e" && buono(2) {
                let z = maiuscole(i) { z in !occupata(z) && testo(i, z).count <= SchemaVideo.lettere }
                nomi.append(.init(da: i, a: z, prep: "", testo: testo(i, z), testa: f[i], h: i))
            }
        }
        nomi.sort { $0.da < $1.da }
    }
    private static func fermiVerbo(_ w: String) -> Bool { ["prima", "parte", "parti", "uno", "sala"].contains(w) && w != "parte" }
    private func occupata(_ i: Int) -> Bool { nomi.contains { $0.da <= i && i <= $0.a } }
    private func chiude(_ i: Int, _ s: String = ",;:.?!") -> Bool { grezze.indices.contains(i) && (grezze[i].last.map { s.contains($0) } ?? false) }
    private func buono(_ i: Int) -> Bool { f.indices.contains(i) && f[i].count >= 2 && f[i].contains(where: \.isLetter) && !Self.fermi.contains(f[i]) && (!Self.vaghi.contains(f[i]) || f[i] == "conto" && i > 0 && ["il", "un", "sul", "nel", "al", "dal", "del", "suo", "tuo", "mio"].contains(f[i - 1])) && !Self.articoli.contains(f[i]) && Self.base[f[i]] == nil && !Self.davanti.contains(f[i]) }
    private func verbale(_ w: String) -> Bool { Self.radici.contains { w.range(of: "^(?:" + $0.2 + ")$", options: .regularExpression) != nil } }

    /// Le parole da i a j com'erano scritte, senza la punteggiatura intorno.
    private func testo(_ i: Int, _ j: Int) -> String {
        var t = ""
        for k in i...j { t += grezze[k]; if k < j, !grezze[k].hasSuffix("'"), !grezze[k].hasSuffix("\u{2019}") { t += " " } }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " .,:;?!\"«»()"))
        // a inizio frase la maiuscola e' della frase, non del nome
        if i == 0 || chiude(i - 1, ".?!:"), let c = t.first, c.isUppercase, !t.dropFirst().contains(where: \.isUppercase), t.count > 1 { t = c.lowercased() + t.dropFirst() }
        return t
    }

    /// Un nome che comincia qui: articolo o preposizione, aggettivi saltati, il nome, e quello che gli sta attaccato ("di telefono", "segreta").
    private mutating func nome(da i: Int) -> Nome? {
        var prep = "", j = i
        if let p = Self.base[f[i]] {
            prep = p; j += 1
            if Self.nude.contains(f[i]) { if f.indices.contains(j), !chiude(i), Self.articoli.contains(f[j]) { j += 1 } }
        } else if Self.articoli.contains(f[i]) { j += 1 } else if Self.quanti.contains(f[i]) { j += 1 } else { return nil }
        // "come", "dopo", "prima": davanti a un nome solo se c'e' l'articolo
        if ["come", "durante", "dopo", "prima"].contains(f[i]), j == i + 1 { return nil }
        guard f.indices.contains(j), !chiude(j - 1) else { return nil }
        if ["lo", "la", "le", "gli", "l"].contains(f[i]), prep.isEmpty {
            // "lo controlla", "la confronta": e' un pronome, non un articolo
            if i > 0, ["qualcuno", "chi", "non", "si", "ognuno"].contains(f[i - 1]) { pronome.insert(j); return nil }
            let w = f[j], loArticolo = f[i] != "lo" || w.range(of: #"^(?:s[^aeiou]|z|gn|ps|x|y|pn)"#, options: .regularExpression) != nil
            if !loArticolo || verbale(w) && !Self.nomiVerbo.contains(w) && w.range(of: #"(?:a|ano|ono|e|isce|iscono)$"#, options: .regularExpression) != nil && w.range(of: #"(?:at|it|ut)[ae]$"#, options: .regularExpression) == nil { pronome.insert(j); return nil }
        }
        // "milioni di istruzioni", "una serie di regole": conta la cosa, non il numero
        if f.indices.contains(j + 1), ["di", "d"].contains(f[j + 1]) { if ["milioni", "miliardi", "migliaia", "centinaia", "decine", "serie", "gruppo"].contains(f[j]) { j += 2 } else if ["milioni", "miliardi", "migliaia", "centinaia", "decine"].contains(f[j - 1]) && j > i { j += 1 } }
        else if j > i, f.indices.contains(j), ["di", "d"].contains(f[j]), ["milioni", "miliardi", "migliaia", "centinaia", "decine"].contains(f[j - 1]) { j += 1 }
        // "a tutti i tuoi contatti"
        while f.indices.contains(j), !chiude(j), Self.davanti.contains(f[j]) || f[j].allSatisfy(\.isNumber) || j > i && Self.davanti.contains(f[j - 1]) && Self.articoli.contains(f[j]) { j += 1 }
        // "con quello salvato": il nome e' tutto li'
        if j > i, ["quello", "quella", "quelli", "quelle"].contains(f[j - 1]), buono(j), f[j - 1] != "quella" || f[j].range(of: Self.aggettivo, options: .regularExpression) != nil || f[j].hasSuffix("tta"), testo(j - 1, j).count <= SchemaVideo.lettere { return .init(da: i, a: j, prep: prep, testo: testo(j - 1, j), testa: f[j], h: j) }
        guard buono(j) || f.indices.contains(j) && f[j] == "stato" && Self.articoli.contains(f[j - 1]), !(Self.nude.contains(f[i]) && j == i + 1 && f[j].range(of: #"(?:are|ere|ire|arsi|ersi|irsi|(?:ar|er|ir)(?:lo|la|li|le|ti|mi|ci|vi|ne|gli))$"#, options: .regularExpression) != nil && !["potere", "mare", "cuore"].contains(f[j])) else { return nil }
        // "tutti mandano": un verbo, non un nome
        if Self.quanti.contains(f[j - 1]), f[j].range(of: #"(?:ano|ono)$"#, options: .regularExpression) != nil, verbale(f[j]) { return nil }
        // "a mano a mano", "in fila", "in ordine": modi di dire, non posti
        if Self.nude.contains(f[i]), j == i + 1, ["mano", "pezzi", "passo", "fila", "coda", "ordine", "pratica", "realta", "genere", "automatico", "fretta", "circolo", "totale", "media", "vigore"].contains(f[j]) { return nil }
        var k = j
        func sta(_ z: Int) -> Bool { testo(j, z).count <= SchemaVideo.lettere }
        // "Domain Name System": le maiuscole di fila sono un nome solo
        k = maiuscole(j, sta)
        if k > j { return .init(da: i, a: k, prep: prep, testo: testo(j, k), testa: f[j], h: j) }
        if !chiude(j), f.indices.contains(j + 1) {
            if Self.base[f[j + 1]] == "di", case var z = j + 2, f.indices.contains(z), !chiude(j + 1) {
                if Self.articoli.contains(f[z]) && f[j + 1] == "di" { z += 1 }
                if f.indices.contains(z), buono(z), sta(z) { k = z }
                else if f.indices.contains(z), buono(z) { return .init(da: i, a: z, prep: prep, testo: testo(j, j), testa: f[j], h: j) }
            } else if buono(j + 1), f[j + 1].range(of: Self.aggettivo, options: .regularExpression) != nil, !verbale(f[j + 1]) || f[j + 1].range(of: #"[ts][oaie]$"#, options: .regularExpression) != nil, sta(j + 1), concorda(f[j], f[j + 1]), !chiude(j + 1, ":"), !(f.indices.contains(j + 2) && !chiude(j + 1) && (Self.articoli.contains(f[j + 2]) || Self.quanti.contains(f[j + 2]))) { k = j + 1 }     // "scarica le immagini": e' un verbo
        }
        guard sta(k) else { return nil }
        return .init(da: i, a: k, prep: prep, testo: testo(j, k), testa: f[j], h: j)
    }
    private func maiuscole(_ j: Int, _ sta: (Int) -> Bool) -> Int {
        func alta(_ i: Int) -> Bool { grezze[i].first?.isUppercase == true }
        var k = j
        if alta(j) { while f.indices.contains(k + 1), !chiude(k), alta(k + 1), sta(k + 1) { k += 1 } }
        return k
    }
    /// "messaggio segreto" si', "messaggio arrivano" no.
    private func concorda(_ n: String, _ a: String) -> Bool {
        guard let x = n.last, let y = a.last else { return false }
        if x == y { return true }
        // "sito vive", "motore scrive": un aggettivo in -o/-a va d'accordo per intero, se no e' un verbo
        if "oai".contains(x), a.range(of: #"(?:iv|ic|ich|os|ern|[aiu]t)[oaie]$"#, options: .regularExpression) != nil { return false }
        return ("oe".contains(x) && "oe".contains(y)) || ("ae".contains(x) && "ae".contains(y)) || x == "a" && y == "o" && false || !"aeio".contains(x) || "oaie".contains(x) && a.hasSuffix("nte") && "aoe".contains(x)
    }

    // MARK: chi fa che cosa

    private struct Ruoli { var S: Nome?, O: Nome?, da: Nome?, a: Nome?, dentro: Nome?, con: Nome?, tra: [Nome] = [], nega = false, subito = false, relativa = false, altri: [Nome] = [] }
    private func ruoli(_ n: Int) -> Ruoli {
        let v = verbi[n].i, prima = n > 0 ? verbi[n - 1].i : -1
        var r = Ruoli()
        // indietro dal verbo: "non", "si", ausiliari, pronomi
        var i = v - 1, si = false, aus = false
        while i >= 0, i >= v - 3, !chiude(i), !occupata(i) {
            if f[i] == "non" || f[i] == "mai" {} else if f[i] == "si" { si = true } else if ["viene", "vengono", "venne", "vennero", "veniva", "venivano", "fu", "furono", "e", "sono", "stato", "stata", "stati", "state", "essere", "venire", "era", "erano", "ha", "hanno", "puo", "possono", "fa", "fanno", "deve", "devono", "sta", "stanno", "lascia", "lasciano"].contains(f[i]) {
                if f[i] == "e", ControlloScena.norma(grezze[i]) == "e", !grezze[i].hasSuffix("'") { break }     // la congiunzione, non il verbo
                if ["viene", "vengono", "venne", "vennero", "veniva", "venivano", "fu", "furono", "e", "sono", "stato", "stata", "stati", "state", "essere", "venire", "era", "erano"].contains(f[i]) { aus = true }
            } else if !["lo", "la", "li", "le", "gli", "ne", "ci", "l", "mi", "ti", "vi", "piu", "sempre", "anche", "poi", "subito", "solo", "piu'"].contains(f[i]) { break }
            i -= 1
        }
        // una parola negata ("non riusciva a fermare") non si mostra: farebbe vedere il contrario
        let w = ScriptParser.words(grezze.joined(separator: " "))
        r.nega = w.count == f.count ? Catalogo.affermate(grezze.joined(separator: " ").replacingOccurrences(of: "' ", with: "'"), [v]).isEmpty : f[max(0, v - 4)..<v].contains("non")
        let capo = (f.indices.last { $0 < v && chiude($0) } ?? -1) + 1
        r.nega = r.nega || f[capo..<v].contains { ["neanche", "nemmeno", "neppure", "nessuno", "nessuna", "nessun"].contains($0) }
        r.subito = si || aus && f[v].range(of: #"(?:t[oaie]|s[oaie])$"#, options: .regularExpression) != nil
        let daQui = nomi.filter { $0.da > v }, dura = f.indices.first { $0 >= v && chiude($0, ";:.?!") } ?? f.count
        let prossimo = verbi.dropFirst(n + 1).first?.i ?? f.count
        let dopo = daQui.filter { $0.da < prossimo && $0.da <= dura }
        // dopo "e", "ma", "che" comincia un'altra frase
        func suo(_ x: Nome) -> Bool { !(v + 1..<max(v + 1, x.da)).contains { !occupata($0) && ["e", "ed", "ma", "che", "perche", "quando", "mentre", "se", "cosi", "finche", "dove", "come"].contains(f[$0]) && !(f[$0] == "e" && ControlloScena.norma(grezze[$0]) != "e") } }
        let inizioDuro = f.indices.last { $0 < v && chiude($0, ";:.?!") } ?? -1
        // "chi ruba il server": il server e' di quell'altro verbo, non fa niente lui
        let avanti = nomi.filter { x in x.a < v && x.a > max(prima, inizioDuro) && !(x.da >= 2 && ["chi", "che"].contains(f[x.da - 2]) && !occupata(x.da - 1)) }
        // soggetto: il nome senza preposizione piu' vicino; dopo "e" vale quello del verbo di prima
        let lega = i >= 0 && !occupata(i) && ["e", "ed", "poi", "o"].contains(f[i]) || i >= 0 && chiude(i, ","), relativa = i >= 0 && f[i] == "che", p = n > 0 ? ruoli(n - 1) : nil
        r.S = lega && !relativa && n > 0 && prima > inizioDuro ? nil : avanti.last { x in x.prep.isEmpty && (relativa || x != p?.O) }
        r.relativa = relativa
        if r.S == nil, !relativa, n > 0, prima > inizioDuro { let p = p!; if !pronome.contains(v) { r.S = p.S } else { r.S = nil; r.O = p.O ?? p.S } }
        else if pronome.contains(v) { r.O = nomi.last { $0.a < v && $0.prep.isEmpty } }
        // oggetto: subito dopo il verbo, prima di una virgola che apre altro
        if r.O == nil { r.O = dopo.first { x in x.prep.isEmpty && suo(x) && !(v..<x.da).contains { chiude($0) } } }
        // "i messaggi che mandi": quelli mandati, non chi manda
        if relativa, !r.subito, r.O == nil, f[v].range(of: #"(?:i|iamo|ate|ete)$"#, options: .regularExpression) != nil { r.O = r.S; r.S = nil }
        r.altri = dopo.filter { $0.prep.isEmpty && $0 != r.O }
        // dopo una virgola comincia un'altra cosa: "arriva intero, anche se..."
        let vicini = dopo.filter { x in suo(x) && !(v..<x.da).contains { chiude($0) } }
        func con(_ p: String) -> Nome? { vicini.first { $0.prep == p } }
        // "si collega al sito e carica la pagina": il sito e' del verbo di prima, non ci arriva la pagina
        let liberi = lega && !relativa && r.O != nil && n > 0 && prima > inizioDuro ? [] : avanti
        r.da = con("da") ?? liberi.last { $0.prep == "da" }; r.a = con("a") ?? liberi.last { $0.prep == "a" }; r.dentro = vicini.first { $0.prep == "in" || $0.prep == "su" } ?? liberi.last { $0.prep == "in" || $0.prep == "su" }; r.con = con("con")
        if let t = dopo.first(where: { $0.prep == "tra" }) ?? avanti.last(where: { $0.prep == "tra" }) { r.tra = [t] + (nomi.first { $0.da > t.a && $0.prep.isEmpty && $0.da <= t.a + 3 }.map { [$0] } ?? []) }
        return r
    }

    // MARK: legami

    private static let giunti = insieme("e ed ma che se quando dove mentre perche poiche siccome cosi come anche o oppure eppure cioe quindi dunque finche appena chi cui")
    private static let avvio = insieme("poi infine pero cosi quindi allora intanto invece e ed ma noi voi loro tu io lui lei subito spesso oggi ora adesso alla fine all inizio se quando mentre perche")
    private static let ausiliari = insieme("ha hanno e sono era erano fu furono puo possono deve devono fa fanno sta stanno va vanno viene vengono da danno avra sara")
    /// Una parola che puo' reggere la frase: non un articolo, una preposizione, un avverbio.
    private func regge(_ i: Int) -> Bool {
        if Self.ausiliari.contains(f[i]) { return f[i] != "e" || ControlloScena.norma(grezze[i]) != "e" }
        return f[i].count >= 3 && "aeio".contains(f[i].last ?? "x") && !Self.giunti.contains(f[i]) && !Self.articoli.contains(f[i]) && Self.base[f[i]] == nil && !Self.davanti.contains(f[i]) && !Self.quanti.contains(f[i]) && !f[i].hasSuffix("mente") && !["piu", "meno", "sempre", "mai", "gia", "ancora", "non", "solo", "tutto", "volta", "sola", "via"].contains(f[i])
    }
    private func giunto(_ i: Int) -> Bool { !occupata(i) && Self.giunti.contains(f[i]) && !(f[i] == "e" && ControlloScena.norma(grezze[i]) != "e") }

    /// Quando nessuna azione dell'elenco va bene: chi, che cosa fa, a chi. Il verbo resta scritto com'e' nella frase, cosi' nessuna frase e' fatta di soli nomi e non si inventa niente.
    /// Il verbo sta sempre in `porta`, mai al posto di una cosa: "i siti sembrano spariti" = da: siti, porta: sembrano spariti; "butta via i dettagli" = porta: butta via, a: dettagli.
    func legami() -> [Proposta] {
        var out: [(Proposta, Int)] = []
        func aggiungi(_ da: String?, _ porta: String?, _ a: String?, _ indici: [Int], _ punti: Int) {
            let p = SchemaVideo.Passo(id: "p1", azione: .fa, da: da, a: a, porta: porta)
            guard SchemaVideo.completo(p), da != a, !out.contains(where: { $0.0.passo == p }), let d = indici.filter({ ParolaForte.buona(grezze[$0]) }).min() ?? indici.min() else { return }
            out.append((.init(passo: p, parola: grezze[d].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: punti, dove: d), punti))
        }
        // i pezzi della frase: da una virgola o un "che" all'altro
        var pezzi: [Range<Int>] = [], da = 0
        for i in f.indices { if giunto(i), i > da { pezzi.append(da..<i); da = i } ; if chiude(i) { pezzi.append(da..<(i + 1)); da = i + 1 } }
        if da < f.count { pezzi.append(da..<f.count) }
        for (n, z) in pezzi.enumerated() {
            // "nessuno le ha spiegato": disegnarlo direbbe il contrario
            if z.contains(where: { ["nessuno", "nessuna", "nessun", "neanche", "nemmeno", "neppure"].contains(f[$0]) }) || z.lowerBound > 0 && f[z.lowerBound] == "che" { continue }
            // "senza prove sicure l'imputato viene assolto": quello che manca non e' il verbo
            let inizio = f[z.lowerBound] == "senza" ? nomi.first { z.contains($0.da) && $0.prep.isEmpty }?.da ?? z.lowerBound : z.lowerBound
            let N = nomi.filter { z.contains($0.da) && z.contains($0.a) }, meno = ["se", "quando", "mentre", "chi", "come", "dove", "perche"].contains(f[z.lowerBound]) ? 3 : 0
            if let s = N.first(where: { $0.prep.isEmpty }), !z.contains(where: { $0 >= inizio && $0 < s.da && regge($0) && !Self.avvio.contains(f[$0]) && !Self.vaghi.contains(f[$0]) && !occupata($0) && !(Self.ausiliari.contains(f[$0]) && ["come", "perche"].contains(f[z.lowerBound])) }) {
                var i = s.a + 1, resto = N.filter { $0.da > s.a }
                while let c = resto.first, c.da == i { i = c.a + 1; resto.removeFirst() }     // "l'erede al trono"
                // "una casa da duecentomila euro costa": il prezzo sta col nome
                if let u = (i..<min(z.upperBound, i + 4)).first(where: { ["euro", "dollari", "lire", "metri", "chili", "litri", "gradi"].contains(f[$0]) }), u == i || Self.base[f[i]] != nil { i = u + 1 }
                // "i visitatori veri restano", "il file sospetto viene chiuso": l'aggettivo non e' il verbo
                while i < z.upperBound, Self.davanti.contains(f[i]) || Self.avvio.contains(f[i]) && f[i] != "e" || i + 1 < z.upperBound && Self.ausiliari.contains(f[i + 1]) && !Self.ausiliari.contains(f[i]) && regge(i) { i += 1 }
                if let o = resto.first, i < o.da, !["piu", "meno"].contains(f[o.da]), let l = etichetta(i, o), (i..<o.da).contains(where: regge), Self.base[f[i]] == nil { aggiungi(s.testo, l, o.testo, [s.h] + Array(i..<o.da), 6 - meno - n / 2) }
                else if i < z.upperBound, Self.base[f[i]] == nil, !Self.articoli.contains(f[i]) || ["lo", "la", "li", "le"].contains(f[i]), let e = coda(i, z.upperBound), (i...e).contains(where: regge) { aggiungi(s.testo, testo(i, e), nil, [s.h] + Array(i...e), 5 - meno - n / 2) }
            } else if let o = N.first(where: { x in (max(z.lowerBound, (N.last { $0.a < x.da }?.a ?? -1) + 1)..<x.da).contains { regge($0) } }) {
                // il verbo per primo: "butta via i dettagli", "riceve esempi"
                var i = max(z.lowerBound, (N.last { $0.a < o.da }?.a ?? -1) + 1); let chiede = f[i] == "come" || f[i] == "dove"; if f[i] == "dove", i > 0, f[i - 1] == "da" { i -= 1 }
                if i + 3 < f.count, f[i] == "come", f[i + 1] == "si", f[i + 2] == "fa", f[i + 3] == "a" { i += 4 } else if !chiede { while i < o.da, Self.avvio.contains(f[i]) || Self.giunti.contains(f[i]) && f[i] != "chi" || Self.davanti.contains(f[i]) { i += 1 } }
                if i < o.da, Self.base[f[i]] == nil || chiede, (i..<o.da).contains(where: regge), !(i..<o.da).contains { f[$0].hasPrefix("cos'") || f[$0] == "cos" }, !(o.da == i + 1 && f[i].range(of: "[ts][oaie]$", options: .regularExpression) != nil), let l = etichetta(i, o) { aggiungi(nil, l, o.testo, Array(i..<o.da) + [o.h], 4 - (chiede ? 0 : meno) - n / 2) }
            }
        }
        return out.enumerated().sorted { $0.element.1 != $1.element.1 ? $0.element.1 > $1.element.1 : $0.offset < $1.offset }.map(\.element.0)
    }
    /// Le parole fra due nomi, com'erano scritte, con la preposizione del secondo: "dichiaro' guerra alla".
    private func etichetta(_ i: Int, _ o: Nome) -> String? {
        let fine = o.prep.isEmpty ? o.da - 1 : o.da
        guard i <= fine else { return nil }
        for e in Array(Set([fine, o.da - 1])).sorted(by: >) where e >= i { let t = testo(i, e); if t.count <= SchemaVideo.lettere { return t } }
        return nil
    }
    /// Fin dove arriva quello che si dice del soggetto, senza fermarsi su un articolo o una preposizione.
    private func coda(_ i: Int, _ fine: Int) -> Int? {
        var e = fine - 1
        while e >= i, testo(i, e).count > SchemaVideo.lettere || Self.articoli.contains(f[e]) || Self.base[f[e]] != nil || ["piu", "meno", "non", "si", "molto", "ci"].contains(f[e]) && !(e > i && f[e - 1] == "di") || Self.davanti.contains(f[e]) && e < fine - 1 { e -= 1 }
        return e >= i ? e : nil
    }

    // MARK: proposte

    /// I passi che questa frase permette, il piu' ricco per primo. L'ultimo e' sempre "solo i nomi", se ce ne sono.
    func proposte() -> [Proposta] {
        var out: [Proposta] = []
        let frase = " " + f.joined(separator: " ") + " "
        func dice(_ re: String) -> Bool { frase.range(of: re, options: .regularExpression) != nil }
        func metti(_ a: A, _ i: Int, cosa: Nome? = nil, da: Nome? = nil, a verso: Nome? = nil, porta: Nome? = nil, voci: [String]? = nil, esito: SchemaVideo.Esito? = nil, quante: Int? = nil, piu: Int = 0) {
            var p = SchemaVideo.Passo(id: "p1", azione: a, cosa: cosa?.testo, da: da?.testo, a: verso?.testo, porta: porta?.testo, voci: voci, esito: esito, quante: quante)
            // la stessa parola due volte non e' un collegamento
            if p.da != nil, p.da == p.a { p.da = nil }
            if p.porta != nil, p.porta == p.cosa || p.porta == p.a { p.porta = nil }
            if p.cosa != nil, p.cosa == p.da || p.cosa == p.a { if a == .viaggia { p.cosa = nil } else { return } }
            if let v = p.voci { p.voci = Array(v.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(6)) }
            guard SchemaVideo.completo(p), !out.contains(where: { $0.passo == p }) else { return }
            // si comincia dalla prima cosa che il passo nomina, o dal verbo se viene prima
            let primi = [cosa, da, verso, porta].compactMap { $0?.h } + (p.voci ?? []).compactMap { v in nomi.first { $0.testo == v }?.h }
            let dove = ([i] + primi).filter { ParolaForte.buona(grezze[$0]) }.min() ?? i
            out.append(.init(passo: p, parola: grezze[dove].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: p.nomi.count * 2 + (esito == nil ? 0 : 2) + piu, dove: dove))
        }
        let uguale = dice(#" (?:uguali?|identic[oaih]+|la stessa|lo stesso|le stesse|gli stessi|coincid\w+|corrispond\w+) "#) && !dice(#" (?:non|se|diversi?|diverse) "#)

        for n in verbi.indices {
            let v = verbi[n], i = v.i, r = ruoli(n), tema = r.subito ? r.S ?? r.O : r.O ?? (r.a == nil && r.dentro == nil ? nil : nil), chi = r.subito ? r.da : r.S
            /// Chi subisce, anche quando il verbo non ha un oggetto ("i prezzi salgono").
            let soggetto = r.S ?? r.O
            if r.nega {
                // "non passa", "non entra": si ferma alla porta. Le altre azioni negate non si mostrano, farebbero vedere il contrario
                if v.azione == .apre || v.azione == .viaggia && !dice(" senza ") && f[i].range(of: #"^(?:pass|entr)"#, options: .regularExpression) != nil { if v.azione == .apre { metti(.blocca, i, porta: tema ?? r.S) } else { metti(.blocca, i, cosa: soggetto) } }
                continue
            }
            switch v.azione {
            case .viaggia:
                let dentro = v.r == "gira" ? nil : r.dentro
                switch v.r {
                case "manda" where f[i].hasPrefix("caric") && r.a == nil && dentro == nil: break     // "carica la pagina": non dice dove va
                case "manda": metti(.viaggia, i, cosa: tema, da: r.subito ? r.da : r.da ?? r.S, a: r.a ?? dentro)
                case "riceve": metti(.viaggia, i, cosa: r.O, da: r.da, a: r.S)
                default:
                    if f[i].hasPrefix("raggiun") { metti(.viaggia, i, cosa: r.S, da: r.da, a: r.O) }
                    else if f[i].hasPrefix("trasport") { metti(.viaggia, i, cosa: tema, da: r.da, a: r.a ?? r.dentro) }
                    else { metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? dentro) }
                }
            case .passaggi: if let o = r.O ?? (i > 0 && f[i - 1] == "da" ? nomi.last { $0.a < i && $0.prep.isEmpty } : nil) { metti(.passaggi, i, voci: [o.testo]) }
            case .trasforma:
                if v.r == "diventa" { if f.indices.contains(i + 1), ["piu", "meno"].contains(f[i + 1]) { break }; if let s = r.S, let b = r.O ?? r.altri.first ?? (f.indices.contains(i + 1) && !chiude(i) && !Self.fermi.contains(f[i + 1]) ? Nome(da: i + 1, a: i + 1, prep: "", testo: testo(i + 1, i + 1), testa: f[i + 1], h: i + 1) : nil) { metti(.trasforma, i, da: s, a: b) } }
                else { metti(.trasforma, i, da: tema ?? r.S, a: r.dentro.flatMap { $0.prep == "in" ? $0 : nil }, porta: tema == nil ? nil : r.subito ? r.da : chi) }
            case .nasconde where f[i].hasPrefix("nascond") && r.subito && r.S != nil && r.da == nil:
                metti(.viaggia, i, cosa: r.S, a: r.dentro)     // "si nasconde in un allegato": ci entra, non diventa illeggibile
            case .nasconde where f[i].hasPrefix("nascos") || f[i].hasPrefix("nascond") || f[i].hasPrefix("mascher"): break     // nascondere una cosa non la rende illeggibile: resta "chi nasconde che cosa"
            case .nasconde, .svela: metti(v.azione, i, cosa: tema ?? r.S)
            case .divide: metti(.divide, i, cosa: tema ?? r.S, voci: r.dentro.flatMap { $0.prep == "in" ? [$0.testo] : nil } ?? (r.tra.isEmpty ? nil : r.tra.map(\.testo)), quante: f.indices.first { $0 > i && ($0 == i + 1 || f[$0 - 1] == "in") && Self.pochi[f[$0]] != nil }.flatMap { Self.pochi[f[$0]] })
            case .collega:
                if !r.tra.isEmpty { metti(.collega, i, voci: r.tra.map(\.testo)) }
                else if r.subito { metti(.collega, i, voci: [r.S ?? r.O, r.a ?? r.con ?? r.dentro].compactMap { $0?.testo }) }
                else { metti(.collega, i, voci: [r.relativa ? nil : r.S, r.O, r.a ?? r.con].compactMap { $0?.testo } + r.altri.filter { x in r.O.map { x.da <= $0.a + 3 } == true }.map(\.testo)) }
            case .rompe:
                let strada: SchemaVideo.Esito? = dice(#" (?:altr[ao]?|nuov[ao]|divers[ao]) (?:strad|percors|vi[ae] )"#) || dice(#" (?:strad\w|percors\w) (?:divers|alternativ|nuov)\w"#) ? .strada : nil
                if r.tra.count == 2 { metti(.rompe, i, voci: r.tra.map(\.testo), esito: strada, piu: 1) } else if let s = r.subito || r.O == nil ? soggetto : r.O { metti(.rompe, i, voci: [s.testo], esito: strada) }
            case .moltiplica: metti(.moltiplica, i, cosa: r.subito ? soggetto : r.O ?? r.S)
            case .riempie:
                let contiene = f[i].hasPrefix("cont"), pieno = f[i].hasPrefix("riemp")
                if f[i].range(of: "^(?:mett|scri)", options: .regularExpression) != nil, r.dentro == nil { break }
                if contiene || pieno && !r.subito && r.S != nil { if pieno { metti(.riempie, i, cosa: r.S, a: r.O) } else { metti(.riempie, i, cosa: r.O, a: r.S) } }
                else if pieno { metti(.riempie, i, a: soggetto) }
                else { metti(.riempie, i, cosa: tema ?? (r.O == nil && r.dentro != nil ? r.S : nil), a: r.dentro ?? (r.subito ? nil : r.O == nil ? nil : r.S)) }
            case .svuota:
                if f[i].hasPrefix("svuot") || f[i].hasPrefix("esaur") { metti(.svuota, i, da: r.subito ? soggetto : r.O ?? r.S) } else { metti(.svuota, i, cosa: r.subito ? soggetto : r.O, da: r.da ?? r.dentro) }
            case .ordina: metti(.ordina, i, cosa: r.subito ? soggetto : r.O)
            case .cerca where r.subito && f[i].hasPrefix("trov"): break     // "si trova a Roma": sta li', nessuno cerca
            case .cerca: metti(.cerca, i, cosa: r.subito ? soggetto : r.O, a: r.dentro ?? r.da)
            case .confronta:
                let esito: SchemaVideo.Esito? = uguale ? .pari : f[i].hasPrefix("super") && !r.subito ? .primo : nil
                if !r.tra.isEmpty { metti(.confronta, i, voci: r.tra.map(\.testo), esito: esito) }
                else if f[i].hasPrefix("confront") || f[i].hasPrefix("paragon") { metti(.confronta, i, voci: [tema ?? r.S, r.con ?? r.a ?? r.altri.first].compactMap { $0?.testo }, esito: esito) }
                else { metti(.confronta, i, voci: [r.S, r.a ?? r.con ?? r.O].compactMap { $0?.testo }, esito: esito) }
            case .cresce, .cala:
                guard let s = r.subito ? soggetto : r.S != nil && r.O != nil && f[i].range(of: #"^(?:aument|alz|ridu|abbass|dimin)"#, options: .regularExpression) != nil ? r.O : soggetto else { break }
                var voci = [s.testo], esito: SchemaVideo.Esito?
                // "i prezzi salgono e il valore scende": due cose, e ognuna va dove dice il suo verbo
                if n + 1 < verbi.count, [.cresce, .cala].contains(verbi[n + 1].azione), case let q = ruoli(n + 1), !q.nega, let b = q.O ?? q.S, b.testo != s.testo { voci.append(b.testo); esito = verbi[n + 1].azione == v.azione ? .insieme : .contrario }
                metti(v.azione, i, voci: voci, esito: esito)
            case .apre:
                if v.r == "apre" { if r.subito || r.O == nil { metti(.apre, i, porta: soggetto) } else { metti(.apre, i, cosa: r.S, porta: r.O) } }
                else { metti(.apre, i, cosa: r.subito ? soggetto : r.O ?? r.S, porta: r.subito ? r.da : r.O == nil ? nil : r.S) }
            case .blocca: metti(.blocca, i, cosa: r.subito ? soggetto : r.O, porta: r.subito ? r.da : r.O == nil ? nil : r.S)
            case .ripete: if let s = r.subito ? soggetto : r.O ?? r.S { metti(.ripete, i, voci: [s.testo]) }
            case .aspetta: metti(.aspetta, i, cosa: r.S ?? r.O, a: r.S == nil ? nil : r.O)
            case .decide, .elenca, .fa, .mostra: break
            }
        }

        // modi di dire che valgono un'azione, anche senza uno dei verbi qui sopra
        func indice(_ re: String) -> Int? { f.indices.first { f[$0].range(of: re, options: .regularExpression) != nil } }
        func vicino(_ i: Int) -> Nome? { nomi.last { $0.a < i && $0.prep.isEmpty } ?? nomi.first { $0.da > i && $0.prep.isEmpty } }
        if dice(" lascia(?:no)? (?:passare|entrare) "), let i = indice("^lascia"), !(i > 0 && f[i - 1] == "non") { metti(.apre, i, cosa: nomi.first { $0.da > i && $0.prep.isEmpty }, porta: nomi.last { $0.a < i && $0.prep.isEmpty }, piu: 2) }
        if dice(" in (?:fila|coda) "), let i = indice("^(?:fila|coda)$") { metti(.aspetta, i, cosa: vicino(i), a: nomi.first { $0.da > i && $0.da <= i + 2 && $0.prep == "a" }, piu: 1) }
        if dice(" in ordine "), let i = indice("^ordine$") { metti(.ordina, i, cosa: nomi.first { $0.da == i + 1 && $0.prep.isEmpty && !chiude(i) } ?? nomi.last { $0.a < i && $0.prep.isEmpty } ?? nomi.first { $0.da > i && $0.prep.isEmpty }, piu: 1) }     // "mettere in ordine i ricordi": quello che segue
        if dice(" ci (?:sono|e|era|erano) "), !dice(" non ci "), let i = indice("^ci$"), i + 1 < f.count, let o = nomi.first(where: { $0.da == i + 2 && $0.prep.isEmpty }), let d = nomi.last(where: { $0.a < i && $0.prep == "in" }) ?? nomi.first(where: { $0.da > o.a && $0.prep == "in" }) { metti(.riempie, i, cosa: o, a: d) }     // "nella rata ci sono gli interessi"
        if dice(" da capo "), let i = indice("^capo$"), let s = vicino(i) { metti(.ripete, i, voci: [s.testo]) }
        if let i = indice("^val(?:e|gono)$"), let a = nomi.last(where: { $0.a < i && $0.prep.isEmpty }), i + 1 < f.count, ["piu", "meno"].contains(f[i + 1]), !(i > 0 && f[i - 1] == "non") {
            // "vale piu' di": un confronto; "vale meno" e basta: cala
            if let b = nomi.first(where: { $0.da == i + 2 && $0.prep == "di" }) { metti(.confronta, i, voci: [a.testo, b.testo], esito: f[i + 1] == "piu" ? .primo : .secondo, piu: 1) } else { metti(f[i + 1] == "piu" ? .cresce : .cala, i, voci: [a.testo]) }
        }
        if let i = indice("^(?:uguali?|divers[oaie])$"), !dice(" non "), nomi.count >= 2, case let b = nomi.first(where: { $0.da == i + 1 && ["a", "da"].contains($0.prep) }), let b, let a = nomi.last(where: { $0.a < i && $0.prep.isEmpty }) { metti(.confronta, i, voci: [a.testo, b.testo], esito: f[i].hasPrefix("ugual") && !dice(" se ") ? .pari : nil, piu: 1) }
        // "se ... , ...; altrimenti ...": il bivio, con i rami scritti solo se sono corti
        if let i = indice("^(?:se|quando)$"), let alt = indice("^(?:altrimenti|sennò|senno|invece)$") ?? (dice(" se no ") ? f.indices.last { f[$0] == "no" } : nil), alt > i + 1, let v = f.indices.first(where: { $0 > i && $0 < alt && chiude($0, ",") }) {
            func pezzo(_ a: Int, _ b: Int) -> String? { guard a <= b, f.indices.contains(a), f.indices.contains(b) else { return nil }; let t = testo(a, b); return t.count <= SchemaVideo.lettere ? t : nil }
            let fine = f.indices.first { $0 > alt && chiude($0) } ?? f.count - 1
            if let c = pezzo(i + 1, v).map({ $0 + ($0.count < SchemaVideo.lettere ? "?" : "") }) ?? nomi.first(where: { $0.da > i && $0.a <= v })?.testo {
                let rami = [pezzo(v + 1, alt - (f[alt - 1] == "se" ? 2 : 1)), pezzo(alt + 1, fine)].compactMap { $0 }
                let p = SchemaVideo.Passo(id: "p1", azione: .decide, cosa: c, voci: rami.count == 2 ? rami : nil)
                // i verbi dei due rami valgono solo nel loro ramo: da soli direbbero che succede sempre
                if SchemaVideo.completo(p) { out = []; out.append(.init(passo: p, parola: (grezze[(i + 1)...].first { ParolaForte.buona($0) } ?? grezze[i + 1]).trimmingCharacters(in: .punctuationCharacters), punti: 9, dove: i + 1)) }
            }
        } else if let i = indice("^(?:vot(?:a|ano|are)|decid\\w+)$"), dice(" (?:si o (?:un )?no|o no|favorevol\\w|contrari\\w) ") || dice(" (?:decid\\w+) (?:se|tra|fra) "), let s = nomi.first(where: { $0.da > i && ["", "su"].contains($0.prep) }) ?? nomi.last(where: { $0.a < i }) { metti(.decide, i, cosa: s) }
        // tre cose in fila separate da virgole: un elenco; dentro qualcosa se la frase lo dice
        var fila: [Nome] = [], migliore: [Nome] = []
        for n in nomi { if let u = fila.last, n.prep == u.prep, u.a + 1 == n.da && chiude(u.a, ",") || u.a + 2 == n.da && ["e", "o", "ed"].contains(f[u.a + 1]) { fila.append(n); if u.a + 2 == n.da { if fila.count > migliore.count { migliore = fila }; fila = [n] } } else { fila = [n] } }
        if migliore.count >= 3, migliore[0].prep != "da" {
            let c = nomi.last { $0.a < migliore[0].da && $0.prep.isEmpty }, dentro = c != nil && f[(c!.a + 1)..<migliore[0].da].contains { $0.range(of: #"^(?:contien|contengon|ha|hanno|comprend|compost|format|sono|sta|stanno|usa|usano|divid|divis)"#, options: .regularExpression) != nil }
            metti(.elenca, migliore[0].da, cosa: dentro ? c : nil, voci: migliore.map(\.testo))
        }
        // "legge i dati, li confronta e poi risponde": i passaggi sono pezzi della frase, com'e' scritta
        if dice(" (?:poi|infine|dopo di che) ") {
            var pezzi: [String] = [], da = 0
            for k in f.indices {
                let taglio = chiude(k) || k + 1 < f.count && ["e", "ed", "poi", "infine"].contains(f[k + 1]) && k >= da
                guard taglio || k == f.count - 1 else { continue }
                var a = da; while a < k, ["e", "ed", "poi", "infine", "prima", "e'"].contains(f[a]) { a += 1 }
                if a <= k, !["poi", "infine", "prima", "e", "ed"].contains(f[a]) { pezzi.append(testo(a, k)) }
                da = k + 1
            }
            if (2...6).contains(pezzi.count), pezzi.allSatisfy({ (3...SchemaVideo.lettere).contains($0.count) }) { out.append(.init(passo: .init(id: "p1", azione: .passaggi, voci: pezzi), parola: grezze.first { ParolaForte.buona($0) } ?? grezze[0], punti: 8, dove: 0)) }
        }
        var S = out.enumerated().sorted { $0.element.punti != $1.element.punti ? $0.element.punti > $1.element.punti : $0.offset < $1.offset }.map(\.element)
        S = Array(S.prefix(3)) + legami().prefix(2)
        let liberi = nomi.filter { $0.prep.isEmpty }, soli = (liberi.isEmpty ? nomi : liberi).reduce(into: [Nome]()) { r, n in if !r.contains(where: { $0.testa == n.testa }) { r.append(n) } }.prefix(2)
        if let p = soli.first { out = []; metti(.mostra, p.h, voci: soli.map(\.testo)); S += out }
        return S
    }

    /// Che cosa si vede, in parole: per il modello che sceglie, per la scheda, per chi non vede le figure.
    static func dice(_ p: SchemaVideo.Passo) -> String {
        let c = p.cosa ?? "qualcosa", v = p.voci ?? [], e = v.joined(separator: ", ")
        switch p.azione {
        case .viaggia: return c + (p.da.map { " parte da: \($0)" } ?? "") + (p.da != nil && p.a != nil ? "," : "") + (p.a.map { " arriva a: \($0)" } ?? "")
        case .passaggi: return v.count > 1 ? "un passo dopo l'altro: \(e)" : "\(e), una dopo l'altra"
        case .trasforma: return "\(p.da ?? "") diventa \(p.a ?? "")"
        case .nasconde: return "\(c): le lettere diventano segni illeggibili"
        case .svela: return "\(c): i segni tornano lettere"
        case .elenca: return (p.cosa.map { $0 + ": " } ?? "uno sopra l'altro: ") + e
        case .divide: return "\(c) si divide" + (v.isEmpty ? "" : " in \(e)")
        case .collega: return v.count > 1 ? "si collegano: \(e)" : "collegamenti fra: \(e)"
        case .rompe: return (v.count > 1 ? "si rompe il collegamento fra \(e)" : "\(e) si rompe") + (p.esito == .strada ? ", si passa da un'altra strada" : "")
        case .moltiplica: return "\(c) si moltiplica in tante copie"
        case .riempie: return p.a.map { "\($0) si riempie" + (p.cosa.map { " di: \($0)" } ?? "") } ?? "le caselle si riempiono di: \(c)"
        case .svuota: return p.da.map { "\($0) si svuota" + (p.cosa.map { " di: \($0)" } ?? "") } ?? "le caselle si svuotano di: \(c)"
        case .ordina: return "si mette in ordine: \(c)"
        case .cerca: return "si cerca \(c)" + (p.a.map { " in: \($0)" } ?? "")
        case .confronta: return "\(v[0]) a confronto con \(v[1])" + (p.esito == .pari ? ": uguali" : p.esito == .primo ? ": pesa di piu' il primo" : p.esito == .secondo ? ": pesa di piu' il secondo" : "")
        case .cresce, .cala: return "\(v[0]): \(p.azione == .cresce ? "su" : "giu'")" + (v.count > 1 ? "; \(v[1]): \((p.azione == .cresce) == (p.esito != .contrario) ? "su" : "giu'")" : "")
        case .apre: return p.cosa.map { "\(p.porta ?? "la porta"): via libera a \($0)" } ?? "\(p.porta ?? "la porta") si apre"
        case .blocca: return "\(p.cosa ?? "qualcosa") viene fermato" + (p.porta.map { " da: \($0)" } ?? "")
        case .decide: return "un bivio: \(c)" + (v.count == 2 ? " Si': \(v[0]). No: \(v[1])" : " si' o no")
        case .ripete: return "\(e): si ricomincia ogni volta da capo"
        case .aspetta: return "\(c) in fila" + (p.a.map { ", davanti a: \($0)" } ?? "")
        case .fa: return [p.da, p.porta, p.a].compactMap { $0 }.joined(separator: " > ")
        case .mostra: return "solo i nomi: \(e)"
        }
    }
}
