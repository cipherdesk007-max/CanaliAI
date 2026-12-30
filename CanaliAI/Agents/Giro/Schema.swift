import Foundation

/// Quello che non ha una forma (un messaggio che viaggia, una password controllata, i prezzi che salgono) si fa vedere come schema: blocchi col nome che fanno quello che dice la frase.
/// Un passo per frase. Azioni da un elenco chiuso, nomi copiati dalla frase: il codice legge la frase e propone, il modello sceglie un numero. Quello che la frase non dice non si disegna. Disegno: lib/cs-schema.js.
struct SchemaVideo: Codable, Hashable, Sendable {
    enum Esito: String, Codable, Sendable { case pari, primo, secondo, contrario, insieme, strada, su
        /// Due o tre cose vere nella stessa scena (azione .fa): che cosa passa fra loro, o come stanno.
        case onde, passa, rimbalza, sopra, esce, stati
        /// Quello che si lavora (`a`, se ha un corpo) e gli attrezzi con cui lo si fa (`voci`).
        case attrezzi
        /// Le azioni che si vedono (AzioneVisibile.swift): `a` cambia, `da` agisce o e' il posto, `cosa` non ha una forma sua.
        case solleva, abbassa, spinge, tira, respinge, entra, fuori, comprime, allarga, scoppia, divide, scalda, raffredda, attacca, stacca, urta, preme, gira, ferma, apre, chiude, riempie, svuota, bagna, trasferisce, percorre, appeso }
    enum Verso: String, Codable, Sendable { case su, giu, alterna }
    struct Passo: Codable, Hashable, Sendable {
        var id: String, azione: Azione
        var cosa: String? = nil, da: String? = nil, a: String? = nil, porta: String? = nil, voci: [String]? = nil, esito: Esito? = nil
        /// "diviso in due parti": quanti pezzi, se la frase lo dice. Da 2 a 6.
        var quante: Int? = nil
        /// Da che parte va chi agisce: "risale e comprime".
        var verso: Verso? = nil
        /// Tutte le parole scritte sui blocchi.
        /// In un confronto `porta` e' la misura ("velocita'"): un titolo, non una cosa.
        var nomi: [String] { [cosa, da, a, azione == .confronta ? nil : porta].compactMap { $0 } + (voci ?? []) }
        /// Gli stessi blocchi con altri nomi.
        mutating func chiama(_ nuovi: [String: String]) {
            func n(_ x: String?) -> String? { x.map { nuovi[$0] ?? $0 } }
            cosa = n(cosa); da = n(da); a = n(a); porta = n(porta); voci = voci?.map { nuovi[$0] ?? $0 }
        }
    }
    var passi: [Passo]
    /// Quello che la AI ha trovato per le parole senza oggetto (Attrezzista.swift).
    var oggetti: [OggettoCreato]? = nil
    /// Solo le cose, senza scritte: per farle guardare alla cieca.
    var provino: Bool? = nil
    static let massimo = 24, lettere = 24

    enum Azione: String, Codable, Sendable, CaseIterable {
        case viaggia, passaggi, trasforma, nasconde, svela, elenca, divide, collega, rompe, moltiplica, riempie, svuota, ordina, cerca, confronta, cresce, cala, apre, blocca, decide, ripete, aspetta, fa, mostra
        // i processi della natura e di tutti i giorni
        case spinge, colpisce, attira, attacca, stacca, copre, allarga, stringe, scalda, raffredda, vibra, gira, svanisce, nasce
        /// L'evento del catalogo che lo muove. Stesso elenco di AZIONI in cs-schema.js: una prova li confronta.
        var evento: String {
            switch self {
            case .viaggia: "attraversa"; case .passaggi, .elenca: "forma"; case .trasforma, .nasconde, .svela: "trasforma"; case .divide, .decide: "separa"; case .collega: "unisce"; case .rompe: "cede"
            case .moltiplica: "moltiplica"; case .riempie: "riempie"; case .svuota: "svuota"; case .ordina: "allinea"; case .cerca, .apre: "apre"; case .confronta: "confronta"; case .cresce: "gonfia"; case .cala: "stringe"
            case .blocca: "blocca"; case .ripete: "orbita"; case .aspetta: "scorre"; case .fa: "propaga"; case .mostra: "accende"
            case .spinge: "spinge"; case .colpisce: "colpisce"; case .attira: "attira"; case .attacca: "attacca"; case .stacca: "cade"; case .copre: "ricopre"; case .allarga: "gonfia"; case .stringe: "stringe"
            case .scalda: "scalda"; case .raffredda: "raffredda"; case .vibra: "batte"; case .gira: "orbita"; case .svanisce: "evapora"; case .nasce: "forma"
            }
        }
    }
    /// Senza questi dati un passo non si puo' disegnare.
    static func completo(_ p: Passo) -> Bool {
        let n = p.voci?.count ?? 0
        guard (p.nomi + [p.porta].compactMap { $0 }).allSatisfy({ !$0.isEmpty && $0.count <= lettere && $0.rangeOfCharacter(from: CharacterSet(charactersIn: "<>{}")) == nil }), n <= 6, (2...6).contains(p.quante ?? 2) else { return false }
        switch p.azione {
        case .viaggia: return p.cosa != nil && (p.da != nil || p.a != nil) || p.da != nil && p.a != nil
        case .trasforma: return p.da != nil && p.a != nil
        case .confronta, .attacca: return n == 2
        case .passaggi, .elenca, .collega, .rompe, .cresce, .cala, .ripete, .mostra: return n >= 1
        case .fa where p.esito == .attrezzi: return n >= (p.a == nil ? 2 : 1)
        case .fa where p.esito.map(Esito.visibili.contains) == true: return (p.a != nil || p.cosa != nil && (p.da != nil || p.esito == .scoppia)) && (p.da != nil || !Esito.inDue.contains(p.esito!)) && n <= 1
        case .fa: return p.porta != nil && (p.da != nil || p.a != nil) || p.da != nil && p.a != nil
        case .riempie: return p.cosa != nil || p.a != nil
        case .svuota: return p.cosa != nil || p.da != nil
        case .apre, .blocca: return p.cosa != nil || p.porta != nil
        case .spinge, .colpisce, .attira, .copre: return p.a != nil
        case .nasconde, .svela, .divide, .moltiplica, .ordina, .cerca, .decide, .aspetta, .stacca, .allarga, .stringe, .scalda, .raffredda, .vibra, .gira, .svanisce, .nasce: return p.cosa != nil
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
    /// Dove la frase dice che succede qualcosa.
    var fatti: [Int] { verbi.map(\.i) }

    // MARK: parole

    private static func insieme(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
    private static let articoli = insieme("il lo la i gli le l un uno una ogni questo questa questi queste quest quello quella quelli quelle quel quei quegli quell")
    static let base: [String: String] = {
        var m: [String: String] = [:]
        for (p, v) in [("di", "del dello della dell dei degli delle d di"), ("a", "al allo alla all ai agli alle a ad verso"), ("da", "dal dallo dalla dall dai dagli dalle da"), ("in", "nel nello nella nell nei negli nelle in dentro"), ("su", "sul sullo sulla sull sui sugli sulle su sopra sotto"),
                       ("con", "con col coi"), ("per", "per"), ("tra", "tra fra"), ("no", "senza attraverso contro come durante dopo prima")] { for x in insieme(v) { m[x] = p } }
        return m
    }()
    private static let nude = insieme("di d a ad da in su con per tra fra verso senza attraverso contro come durante dentro sopra sotto dopo prima")
    /// Davanti al nome, e non fanno parte del nome.
    private static let davanti = insieme("solo sola primo prima primi prime secondo seconda terzo terza ultimo ultima ultimi ultime nuovo nuova nuovi nuove stesso stessa stessi stesse altro altra altri altre altr grande grandi piccolo piccola piccoli piccole vecchio vecchia proprio propria propri proprie suo sua suoi sue mio mia nostro nostra tuo tua tuoi tue loro intero intera vero vera veri vere due tre quattro cinque sei sette otto nove dieci undici dodici venti trenta cento mille mila milioni miliardi molti molte tanti tante pochi poche tutti tutte tutto tutta alcuni alcune vari varie diversi diverse semplice semplici singolo singola singoli singole certo certa certi certe piu meno troppi troppe qualche poco poca molta molto tanta tanto")
    /// "una rapida vibrazione", "piccoli rilievi": aggettivi che l'italiano mette spesso davanti al nome.
    private static let primaDelNome = insieme("piccolo piccola piccoli piccole grande grandi enorme enormi forte forti debole deboli rapido rapida rapidi rapide lento lenta lenti lente violento violenta violenti violente improvviso improvvisa improvvisi improvvise repentino repentina antico antica antichi antiche lungo lunga lunghi lunghe breve brevi alto alta alti alte basso bassa bassi basse intenso intensa intensi intense sottile sottili semplice semplici continuo continua continui continue potente potenti minuscolo minuscola minuscoli minuscole leggero leggera leggeri leggere nuovo nuova nuovi nuove certo certa certi certe vecchio vecchia vecchi vecchie numerosi numerose innumerevoli")
    /// Cominciano un nome anche senza articolo: "alcune istruzioni", "piu' soldi".
    private static let quanti = insieme("alcuni alcune molti molte tanti tante pochi poche tutti tutte vari varie diversi diverse due tre quattro cinque sei sette otto nove dieci undici dodici venti trenta cento mille piu meno troppi troppe qualche altri altre milioni miliardi migliaia centinaia decine")
    private static let pochi = ["due": 2, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6]
    /// Nomi che non sono una cosa da disegnare.
    private static let vaghi = insieme("cosa cose modo modi volta volte esempio caso casi tipo tipi parte parti fine inizio punto momento momenti tempo giorno giorni anno anni mese mesi settimana ora ore minuto minuti secondo secondi attimo motivo fatto serie base mezzo posto poco resto qualcosa niente nulla ordine giro via conto uno una altro altra altri altre meno piu tutto tutti tutte quanto mondo giusto direzione maggior capo breve genere milioni miliardi migliaia centinaia mila cui chi se")
    private static let fermi: Set<String> = ScriptParser.stopWords.union(ParolaForte.servizio).union(insieme("migliore migliori peggiore peggiori maggiore maggiori minore minori ed od poi infine quindi allora cosi ancora gia sempre mai subito solo anche pure invece altrimenti oppure appena finche mentre dove quando perche ma pero dunque insieme fu furono fosse fossero venne vennero veniva venivano sia siano uguale uguali vicino lontano davanti dietro dentro fuori sopra sotto troppo presto tardi bene male adesso oggi ieri domani avanti indietro intorno attorno fino sott oltre circa sta stanno rimane rimangono resta restano chiamato chiamata chiamati chiamate detto detta detti dette denominato denominata denominati denominate lascia lasciano permette permettono vengono viene no si"))
    private static let aggettivo = #"(?:al[ei]|cil[ei]|omun[ei]|ic[oa]|iche|ici|iv[oaie]|os[oaie]|ar[ie]|ari[oa]|es[ei]|bil[ei]|[aiu]t[oaie]|ent[ei]|ant[ei]|ern[oaie]|egret[oaie]|fint[oaie]|fals[oaie]|cald[oaie]|fredd[oaie]|umid[oaie]|secc[oaie]|fort[ei]|legger[oaie]|pesant[ei]|dur[oaie]|patogen[oaie]|sanguign[oaie]|aere[oaie]|terrestr[ei]|marin[oaie]|uman[oaie]|superior[ei]|inferior[ei]|profond[oaie]|solid[oaie]|liquid[oaie]|sottil[ei]|sonor[oaie]|nociv[oaie]|spaziale|spaziali|ibero|ibera|iberi|ibere)$"#
    /// Radici dei verbi che sappiamo far vedere. Ogni riga: azione, sottotipo, come comincia il verbo.
    private static let radici: [(A, String, String)] = [
        (.viaggia, "manda", #"(?:mand|invi|sped|trasmett|trasmess|consegn|recapit|inoltr|distribu|restitu|condivid)\w+|(?:prest|vers|caric|pubblic|vend)(?:a|ano|are|at\w|ava|avano|e|ono|ere|ut\w)"#), (.viaggia, "riceve", #"(?:ricev|scaric|incass|guadagn)\w+"#), (.viaggia, "esce", #"(?:riflett(?:e|ono|ere)|erutt(?:a|ano|are|at[oaie])|liber(?:a|ano|are|arsi|at[oaie]|ando)|rilasci(?:a|ano|are|at[oaie]|ando)|emett\w+|emess[oaie]|emana(?:no)?|espell\w+|espuls[oaie]|sprigion\w+|spruzz(?:a|ano|are)|irradi(?:a|ano|are))"#), (.viaggia, "entra", #"(?:assorb\w+|mangi(?:a|ano|are|amo|ando)|respir(?:a|ano|are)|inspir(?:a|ano|are)|bev(?:e|ono)|ingoi\w+|inghiott\w+|ingeri\w+)"#), (.viaggia, "porta", #"(?:guid(?:a|ano|are)|convogli(?:a|ano|are)|incanal(?:a|ano|are)|port(?:a|ano|are|at[oaie]|ando)|conduc\w+|fornisc\w+|fornir\w+)"#),
        (.viaggia, "attraversa", #"(?:attravers(?:a|ano|are|ando|at[oaie])|incontr(?:a|ano|are))"#), (.viaggia, "scorre", #"(?:rimbalz(?:a|ano|are)|scorr(?:e|ono|ere)|propag(?:a|ano|are|arsi)|circol(?:a|ano|are)|fluisc\w+|migra(?:no)?|dirig(?:e|ono|ersi)|muov(?:e|ono|ersi))"#), (.viaggia, "va", #"(?:arriv|entr|raggiung|raggiunt|torn|ritorn|giung)\w+"#), (.viaggia, "gira", #"(?:viaggi\w*|part[eio]\w*|passa|passano|passare|esce|escono|uscire|uscit[oaie]|va|vanno|spost\w+|trasport\w+)"#),
        (.passaggi, "segue", #"(?:esegu|segu[eoi])\w*"#), (.trasforma, "in", #"(?:trasform|convert|tradu[cr]|tradott|tramut)\w+"#), (.trasforma, "diventa", #"divent\w+"#),
        (.nasconde, "", #"(?:cifr(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|codific\w+|crittograf(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|nascond\w+|nascost\w+|mascher(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|rimescol\w+)"#), (.svela, "", #"(?:decifr|decodific|decritt|svel|rivel)\w+"#),
        (.divide, "", #"(?:separ|divid|divis|spezzett|suddivi|frazion|scompon|scompost|smist|spart)\w+"#), (.collega, "", #"(?:mescol(?:a|ano|are|at[oaie])|mischi(?:a|ano|are|at[oaie])|combin(?:a|ano|are|at[oaie])|colleg(?:a|ano|are|at\w|hi\w*)|connett(?:e|ono|ere|ersi|endo)|conness[oaie]|unisc\w+|uniscono|unit[oaie]|lega|legano|legat\w|aggancia\w*|comunica\w*)"#),
        (.stacca, "", #"(?:stacc(?:a|ano|are|arsi|at[oaie])|distacc(?:a|ano)|cade|cadono|cadere|caduti|cadut[oi]|perd(?:e|ono|ere)|sfald\w+)"#),
        (.rompe, "", #"(?:romp\w+|ruppe\w*|rott[oaie]|interromp\w+|interrott\w|interrupp\w+|cadd\w+|sgretol\w+|sbriciol\w+|framment(?:a|ano|are|at[oaie])|screpol\w+|esplod\w+|esplos[oaie]|scoppi(?:a|ano|are|at[oaie])|croll(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|guast(?:a|ano|arsi|at\w|ava|avano|o|arono)|spezza|spezzano|spezzat\w|sfasc\w+|distrugg\w+|distrutt[oaie])"#),
        (.moltiplica, "", #"(?:moltiplic\w+|duplic\w+|replic\w+|copia|copiano|copiare|copiat\w|riprodu\w+|riprodott\w|ricopi\w+|diffond\w+|diffus[oaie])"#),
        (.attira, "", #"(?:attir(?:a|ano|are|at[oaie]|ando)|attrae|attraggono|attrarre|attratt[oaie]|tira|tirano|tirare|tirat[oaie]|risucchi\w*|cattur(?:a|ano|are|at[oaie]))"#), (.attacca, "", #"(?:attacc(?:a|ano|are|arsi|at[oaie]|hi\w*)|aderi(?:sce|scono|re|t[oaie])|incoll(?:a|ano|are|at[oaie])|aggrapp\w+|appiccic\w+|incastr\w+)"#),
        (.riempie, "", #"(?:salv(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|conserv\w+|memorizz\w+|archivi(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|registr(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|riemp\w+|accumul\w+|deposit(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|raccogli\w+|raccolt[oaie]|contien\w+|contengono|scriv\w+|scritt[oaie]|mett(?:e|ono)|custodi\w+)"#),
        (.svuota, "", #"(?:svuot\w+|cancell(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|elimin\w+|consum(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|preleva\w*|spend\w+|spes[oaie]|esaur\w+|sottra\w+|tolgono|toglie)"#),
        (.ordina, "", #"(?:ordin(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|riordin\w+|classific\w+)"#), (.cerca, "", #"(?:cerca|cercano|cercare|cercat\w|trov(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|recuper(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|legge|leggono|leggere|lett[oaie]|pesca|pescano|sceglie|scelgono)"#),
        (.confronta, "", #"(?:confront(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|paragon\w+|corrispond\w+|coincid\w+|super(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|somigli\w+|assomigli\w+)"#),
        (.cresce, "", #"(?:innalz\w+|sollev(?:a|ano|are|at[oaie])|raffor\w+|potenzi(?:a|ano|are|at[oaie])|intensific\w+|cresc\w+|cresciut\w|aument(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|rincar\w+|sale|salgono|salire|salit[oaie]|saliva|salivano|sali|salirono|alza|alzano|alzat\w)"#), (.cala, "", #"(?:indebol\w+|cal(?:a|ano|are|at\w|ava|avano|o|arono)|scend\w+|sces[oaie]|diminui\w+|ridu[cr]\w+|ridott\w|abbass\w+|svalut\w+)"#),
        (.apre, "apre", #"(?:apre|aprono|aprire|apert[oaie]|sblocc\w+)"#), (.apre, "accetta", #"(?:accett\w+|approv(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|autorizz\w+|ammett\w+|ammess[oaie]|convalid\w+)"#),
        (.blocca, "", #"(?:trattien\w*|trattengono|intrappol\w+|ostacol(?:a|ano|are|at[oaie])|blocc\w+|impedi\w+|ferma|fermano|fermare|fermat\w|rifiut(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando)|respin\w+|boccia|bocciano|bocciat\w|viet\w+|scart(?:a|ano|are|at\w|ava|avano|o|arono|era|eranno|ando))"#),
        (.spinge, "", #"(?:sping\w+|spint[oi]|premono|premere|premut\w+|preme|pomp(?:a|ano|are|at[oaie]))"#), (.colpisce, "", #"(?:sbatt(?:e|ono|ere)|colpisc\w+|colpi(?:re|t[oaie])|urt(?:a|ano|are|at[oaie])|scontr(?:a|ano|arsi|at[oaie])|picchi(?:a|ano))"#),
        (.copre, "", #"(?:copr(?:e|ono|ire)|copert[oaie]|ricopr\w+|ricopert[oaie]|avvolg\w+|avvolt[oaie]|rivest\w+|protegg\w+|protett[oaie]|ripar(?:a|ano)|soffoc\w+|sigill\w+|isol(?:a|ano|are|ando\w*))"#), (.allarga, "", #"(?:gonfi(?:a|ano|are|arsi|at[oaie])|dilat(?:a|ano|are|arsi|at[oaie])|espand\w+|allarg(?:a|ano|are|arsi|at[oaie]))"#),
        (.stringe, "", #"(?:string\w+|contra(?:e|ggono|rre|rsi|tt[oaie])|restring\w+|comprim\w+|compress[oaie]|schiacci\w+|accorci(?:a|ano|are|at[oaie])|strizz\w+)"#), (.scalda, "", #"(?:ri)?scald(?:a|ano|are|arsi|at[oaie]|ando)|bruci(?:a|ano|are|at[oaie])|ard(?:e|ono|ere)|arrovent\w+"#),
        (.raffredda, "", #"(?:raffredd(?:a|ano|are|arsi|at[oaie])|congel\w+|gel(?:a|ano|are)|ghiacci(?:a|ano|are)|solidific\w+)"#), (.vibra, "", #"(?:vibr(?:a|ano|are|at[oaie])|oscill(?:a|ano|are)|trem(?:a|ano|are)|puls(?:a|ano|are)|batt(?:e|ono|ere)|scuot\w+|agit(?:a|ano|are|arsi))"#),
        (.gira, "", #"(?:gir(?:a|ano|are)|ruot(?:a|ano|are)|orbit(?:a|ano|are))"#), (.svanisce, "", #"(?:fond(?:e|ono|ersi)|evapor(?:a|ano|are|at[oaie])|sciogli\w+|sciolgono|sciolt[oaie]|scioglier\w+|dissolv\w+|dissolt[oaie]|scompa(?:re|iono|rire|rs[oaie])|spari(?:sce|scono|re|t[oaie])|svani\w+|spegn\w+|spengono|spent[oaie]|estingu\w+|estint[oaie]|autodistrugg\w+|muore|muoiono)"#),
        (.nasce, "", #"(?:produc\w+|produrre|prodott[oaie]|crea|creano|creare|creat[oaie]|creando|gener(?:a|ano|are|at[oaie]|ando)|form(?:a|ano|are|arsi|at[oaie]|ando)|nasc(?:e|ono|ere)|provoc(?:a|ano|are|at[oaie]|ando)|caus(?:a|ano|are|at[oaie]|ando)|fabbric(?:a|ano|are|at[oaie]))"#),
        (.ripete, "", #"(?:ripet\w+|ricominci\w+|riparte|ripartono)"#), (.aspetta, "", #"(?:aspett(?:a|ano|are)|attend\w+)"#),
    ]
    /// Dopo "la" e "le" sono quasi sempre nomi, non verbi col pronome davanti.
    private static let nomiVerbo = insieme("porta parte copia cifra legge spesa vendita ordine cerca scritta scelta raccolta salita consegna manda? entrata uscita lettera lettere letture ricevuta divisione unita lega apertura copie parti porte leggi forma forme spinta spinte stretta caduta cattura pressa scossa scoperta perdita tira goccia fusione rottura crescita produzione formazione batteria ruota ruote pompa pompe")

    // MARK: lettura

    init(_ frase: String) {
        grezze = ControlloScena.taglia(frase); f = grezze.map { ScriptParser.fold(ControlloScena.norma($0)) }
        var i = 0
        while i < f.count { if let n = nome(da: i) { nomi.append(n); i = n.a + 1 } else { i += 1 } }
        for i in f.indices where !occupata(i) && !Self.fermiVerbo(f[i]) {
            guard let r = Self.radici.first(where: { f[i].range(of: "^(?:" + $0.2 + ")$", options: .regularExpression) != nil }) else { continue }
            // "nella parte", "a causa", "in forma": dopo un articolo o una preposizione c'e' un nome
            if i > 0, !chiude(i - 1), !pronome.contains(i), f[i].range(of: #"(?:re|rsi|r[lgnmtcv][aeio])$"#, options: .regularExpression) == nil, Self.articoli.contains(f[i - 1]) || Self.base[f[i - 1]].map({ $0 != "no" }) == true, !["ogni", "questo", "questa", "questi", "queste", "quello", "quella"].contains(f[i - 1]) { continue }
            // "la rete collegata": un participio attaccato al suo nome, senza ausiliare, non racconta un fatto
            verbi.append((i, r.0, r.1))
        }
        // nomi senza articolo: accanto a un verbo ("arrivano pacchetti"), o con la maiuscola
        for i in f.indices where !occupata(i) && !verbi.contains(where: { $0.i == i }) && buono(i) && !f[i].hasSuffix("mente") {
            let maiuscola = i > 0 && !chiude(i - 1, ".?!:") && grezze[i].first?.isUppercase == true
            let dopoNome = i > 0 && !chiude(i - 1) && nomi.contains { $0.a == i - 1 && $0.prep.isEmpty }     // "il bug resta nascosto": un verbo, non un nome
            // "nella fase REM gli occhi si muovono": REM dice quale fase, non e' chi si muove
            if maiuscola, let k = nomi.firstIndex(where: { $0.a == i - 1 && !$0.prep.isEmpty }), nomi[k].h == i - 1, grezze[i - 1].first?.isUppercase == false, testo(nomi[k].h, i).count <= SchemaVideo.lettere { nomi[k].a = i; nomi[k].testo = testo(nomi[k].h, i); continue }
            if maiuscola || !dopoNome && verbi.contains(where: { $0.i == i - 1 && !chiude(i - 1) || $0.i == i + 1 && !chiude(i) }) || !dopoNome && i > 0 && ["ha", "hanno"].contains(f[i - 1]) && f[i].range(of: #"[ts][oaie]$"#, options: .regularExpression) == nil || i == 0 && f.count > 1 && f[1] == "e" && buono(2) {
                let z = maiuscola ? maiuscole(i) { z in !occupata(z) && testo(i, z).count <= SchemaVideo.lettere } : !chiude(i) && buono(i + 1) && !occupata(i + 1) && f[i + 1].range(of: Self.aggettivo, options: .regularExpression) != nil && !verbale(f[i + 1]) && concorda(f[i], f[i + 1]) && testo(i, i + 1).count <= SchemaVideo.lettere ? i + 1 : i
                nomi.append(.init(da: i, a: z, prep: "", testo: testo(i, z), testa: f[i], h: i))
            }
        }
        nomi.sort { $0.da < $1.da }
    }
    private static func fermiVerbo(_ w: String) -> Bool { ["prima", "parte", "parti", "uno", "sala"].contains(w) && w != "parte" }
    private func occupata(_ i: Int) -> Bool { nomi.contains { $0.da <= i && i <= $0.a } }
    private func chiude(_ i: Int, _ s: String = ",;:.?!") -> Bool { grezze.indices.contains(i) && (grezze[i].last.map { s.contains($0) } ?? false) }
    private func buono(_ i: Int) -> Bool { f.indices.contains(i) && f[i].count >= 2 && f[i].contains(where: \.isLetter) && !(f[i].count > 5 && f[i].hasSuffix("mente")) && !(f[i].range(of: "(?:ando|endo)$", options: .regularExpression) != nil && verbale(f[i])) && !Self.fermi.contains(f[i]) && (!Self.vaghi.contains(f[i]) || f[i] == "conto" && i > 0 && ["il", "un", "sul", "nel", "al", "dal", "del", "suo", "tuo", "mio"].contains(f[i - 1])) && !Self.articoli.contains(f[i]) && Self.base[f[i]] == nil && !Self.davanti.contains(f[i]) }
    private func verbale(_ w: String) -> Bool { Self.radici.contains { w.range(of: "^(?:" + $0.2 + ")$", options: .regularExpression) != nil } }

    /// Le parole da i a j com'erano scritte, senza la punteggiatura intorno.
    private func testo(_ i: Int, _ j: Int) -> String {
        var t = ""
        for k in i...j { t += grezze[k]; if k < j, !grezze[k].hasSuffix("'"), !grezze[k].hasSuffix("\u{2019}") { t += " " } }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " .,:;?!\"«»()"))
        // "faglia di Sant'": tagliato a meta', resta "faglia"
        if j > i, t.range(of: "['\u{2019}]$", options: .regularExpression) != nil, grezze[j].range(of: "^(?i:sant|all|dell|dall|nell|sull|un|l|d)['\u{2019}]", options: .regularExpression) != nil { t = t.replacingOccurrences(of: "(?: (?:di|del|della|a|da|in))? [^ ]+$", with: "", options: .regularExpression) }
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
        } else if Self.articoli.contains(f[i]) { j += 1 } else if ["piu", "meno"].contains(f[i]), qualita(i + 1) { return nil } else if Self.quanti.contains(f[i]) { j += 1 } else if Self.primaDelNome.contains(f[i]), !chiude(i), buono(i + 1), !verbale(f[i + 1]), davantiA(f[i], f[i + 1]) { j += 1 } else { return nil }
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
        while f.indices.contains(j), !chiude(j), Self.davanti.contains(f[j]) || Self.primaDelNome.contains(f[j]) && buono(j + 1) && !verbale(f[j + 1]) && davantiA(f[j], f[j + 1]) || f[j].allSatisfy(\.isNumber) || j > i && Self.davanti.contains(f[j - 1]) && Self.articoli.contains(f[j]) { j += 1 }
        // "la maggior parte dei lobi"
        if f.indices.contains(j + 3), ["maggior", "gran"].contains(f[j]), f[j + 1] == "parte", Self.base[f[j + 2]] == "di", buono(j + 3) { j += 3 }
        // "una grande quantita' di ossigeno", "un gruppo speciale di cellule": conta la cosa
        if f.indices.contains(j), ["quantita", "gruppo", "insieme", "serie", "miscela", "specie", "tipo", "tipi", "pezzo", "pezzi", "strato"].contains(f[j]), !chiude(j) {
            let z = f.indices.contains(j + 1) && ["di", "d"].contains(f[j + 1]) ? j + 2 : f.indices.contains(j + 2) && !chiude(j + 1) && ["di", "d"].contains(f[j + 2]) ? j + 3 : -1
            if f.indices.contains(z), buono(z), !chiude(z - 1) { j = z }
        }
        // "con quello salvato": il nome e' tutto li'
        if j > i, ["quello", "quella", "quelli", "quelle"].contains(f[j - 1]), buono(j), f[j - 1] != "quella" || f[j].range(of: Self.aggettivo, options: .regularExpression) != nil || f[j].hasSuffix("tta"), testo(j - 1, j).count <= SchemaVideo.lettere { return .init(da: i, a: j, prep: prep, testo: testo(j - 1, j), testa: f[j], h: j) }
        guard buono(j) || f.indices.contains(j) && f[j] == "stato" && Self.articoli.contains(f[j - 1]), !(Self.nude.contains(f[i]) && j == i + 1 && f[j].range(of: #"(?:are|ere|ire|arsi|ersi|irsi|(?:ar|er|ir)(?:lo|la|li|le|ti|mi|ci|vi|ne|gli))$"#, options: .regularExpression) != nil && !["potere", "mare", "cuore"].contains(f[j])) else { return nil }
        // "tutti mandano": un verbo, non un nome
        if Self.quanti.contains(f[j - 1]), f[j].range(of: #"(?:ano|ono)$"#, options: .regularExpression) != nil, verbale(f[j]) { return nil }
        // "a mano a mano", "in fila", "in ordine": modi di dire, non posti
        if Self.nude.contains(f[i]), j == i + 1, ["mano", "pezzi", "passo", "fila", "coda", "ordine", "forza", "pratica", "realta", "genere", "automatico", "fretta", "circolo", "totale", "media", "vigore"].contains(f[j]) { return nil }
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
    /// "brevi distanze", "forte adesione".
    private func davantiA(_ a: String, _ n: String) -> Bool { guard let x = a.last, let y = n.last else { return false }; return x == y || "ie".contains(x) && "ie".contains(y) || x == "e" && "oa".contains(y) || y == "e" && "oa".contains(x) }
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
        // "fibre muscolari", "sistema nervoso"
        if x == "e", y == "i", a.range(of: #"(?:ar|al|il|or|ent|ant)i$"#, options: .regularExpression) != nil { return true }
        if n.hasSuffix("ma"), y == "o", a.range(of: #"(?:os|iv|ic|ern)o$"#, options: .regularExpression) != nil { return true }
        // "sito vive", "motore scrive": un aggettivo in -o/-a va d'accordo per intero, se no e' un verbo
        if "oai".contains(x), a.range(of: #"(?:iv|ic|ich|os|ern|[aiu]t)[oaie]$"#, options: .regularExpression) != nil { return false }
        return ("oe".contains(x) && "oe".contains(y)) || ("ae".contains(x) && "ae".contains(y)) || x == "a" && y == "o" && false || !"aeio".contains(x) || "oaie".contains(x) && a.hasSuffix("nte") && "aoe".contains(x)
    }

    // MARK: chi fa che cosa

    /// "emesso", "ricoperte": non "porta", "causa", "agita".
    private static func participio(_ w: String) -> Bool {
        w.range(of: #"(?:[aiu]t|int|[eo]rs|[euio]s|ess|[aeio]tt)[oaie]$|pert[oaie]$"#, options: .regularExpression) != nil && w.range(of: #"^(?:caus|us|pes|bas|pos|ripos|spos|accus|aspett|accett|scatt|gett|sospett|vers|attravers|pens|aiut|sput|nuot|ruot|mut|trit|imit|limit|evit|abit|visit|agit|salut|rifiut|tratt|(?:tras|e|per|com|pro|am)?mette$|(?:com|ab)?batte$|smette$)"#, options: .regularExpression) == nil
    }
    /// "lo", "la", "li", "le": puo' essere questo nome? Senza articolo non si sa, e passa.
    private func rimanda(_ p: String, a x: Nome) -> Bool {
        let g: [String: Set<String>] = ["lo": ["il", "lo", "l", "un", "uno", "questo", "quel", "quello", "del", "dello", "dell", "al", "allo", "all", "dal", "dall", "nel", "nell", "sul", "sull"], "la": ["la", "l", "una", "un", "questa", "quella", "della", "dell", "alla", "all", "dalla", "nella", "sulla"], "li": ["i", "gli", "questi", "quei", "quegli", "alcuni", "dei", "degli"], "le": ["le", "queste", "quelle", "alcune", "delle"]]
        let a = f[x.da]
        return p == "l" || g[p]?.contains(a) == true || !g.values.contains { $0.contains(a) }
    }
    /// Il nome e il verbo vanno d'accordo nel numero? Quello che non si capisce passa.
    private func accorda(_ x: Nome, _ v: Int) -> Bool {
        let a = f[x.da], tanti: Bool? = ["i", "gli", "le", "questi", "queste", "quei", "quegli", "alcuni", "alcune", "due", "tre", "quattro", "molti", "molte"].contains(a) ? true : ["il", "lo", "la", "l", "un", "uno", "una", "questo", "questa", "ogni", "quel", "quello", "quella"].contains(a) ? false : nil
        guard let tanti else { return true }
        if f[v].range(of: "(?:ano|ono)$", options: .regularExpression) != nil { return tanti || x.da > 1 && ["e", "ed"].contains(f[x.da - 1]) }
        if f[v].range(of: "(?:re|rsi|ando|endo|[ts][oaie])$", options: .regularExpression) == nil, f[v].range(of: "[ae]$", options: .regularExpression) != nil { return !tanti }
        return true
    }

    private struct Ruoli { var S: Nome?, O: Nome?, da: Nome?, a: Nome?, dentro: Nome?, con: Nome?, di: Nome?, via: Nome?, poi: Nome?, giro: Nome?, tra: [Nome] = [], nega = false, subito = false, ignoto = false, nonFinito = false, faFare = false, relativa = false, altri: [Nome] = [] }
    private func ruoli(_ n: Int) -> Ruoli {
        let v = verbi[n].i, prima = n > 0 ? verbi[n - 1].i : -1
        var r = Ruoli()
        // indietro dal verbo: "non", "si", ausiliari, pronomi
        var i = v - 1, si = false, aus = false
        while i >= 0, i >= v - 3, !chiude(i), !occupata(i) {
            if f[i] == "non" || f[i] == "mai" {} else if f[i] == "si" { si = true } else if ["viene", "vengono", "venne", "vennero", "veniva", "venivano", "fu", "furono", "e", "sono", "stato", "stata", "stati", "state", "essere", "venire", "era", "erano", "fosse", "fossero", "sia", "siano", "ha", "hanno", "puo", "possono", "fa", "fanno", "deve", "devono", "sta", "stanno", "lascia", "lasciano", "rimane", "rimangono", "resta", "restano"].contains(f[i]) {
                if f[i] == "e", ControlloScena.norma(grezze[i]) == "e", !grezze[i].hasSuffix("'") { break }     // la congiunzione, non il verbo
                if ["viene", "vengono", "venne", "vennero", "veniva", "venivano", "fu", "furono", "e", "sono", "stato", "stata", "stati", "state", "essere", "venire", "era", "erano", "fosse", "fossero", "sia", "siano", "rimane", "rimangono", "resta", "restano"].contains(f[i]) { aus = true }
                if ["fa", "fanno", "lascia", "lasciano"].contains(f[i]) { r.faFare = true; if i > 0, ["lo", "la", "li", "le", "l"].contains(f[i - 1]) { r.ignoto = true } }
            } else if !["lo", "la", "li", "le", "gli", "ne", "ci", "l", "mi", "ti", "vi", "piu", "sempre", "anche", "poi", "subito", "solo", "piu'", "quindi", "cosi", "proprio", "tutto", "tutti", "tutte", "completamente"].contains(f[i]) && !f[i].hasSuffix("mente") { break }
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
        func suo(_ x: Nome) -> Bool { !(v + 1..<max(v + 1, x.da)).contains { !occupata($0) && (["e", "ed", "ma", "che", "perche", "quando", "mentre", "se", "cosi", "finche", "dove", "come"].contains(f[$0]) || f[$0].range(of: "(?:ando|endo)$", options: .regularExpression) != nil) && !(f[$0] == "e" && ControlloScena.norma(grezze[$0]) != "e") } }
        let inizioDuro = f.indices.last { $0 < v && chiude($0, ";:.?!") } ?? -1
        // "chi ruba il server": il server e' di quell'altro verbo, non fa niente lui
        let avanti = nomi.filter { x in x.a < v && x.a > max(prima, inizioDuro) && !(x.da >= 2 && ["chi", "che"].contains(f[x.da - 2]) && !occupata(x.da - 1)) }
        // soggetto: il nome senza preposizione piu' vicino; dopo "e" vale quello del verbo di prima
        // "produrre", "creando": chi lo fa e' il soggetto della frase, non il nome piu' vicino
        r.nonFinito = !r.subito && !r.faFare && f[v].range(of: #"(?:[aeiu]re|rre|[aei]rsi|ando|endo)$"#, options: .regularExpression) != nil
        let lega = i >= 0 && !occupata(i) && ["e", "ed", "poi", "o"].contains(f[i]) || i >= 0 && chiude(i, ","), relativa = i >= 0 && f[i] == "che", p = n > 0 ? ruoli(n - 1) : nil
        r.S = lega && !relativa && n > 0 && prima > inizioDuro ? nil : avanti.last { x in x.prep.isEmpty && (relativa || x != p?.O) }
        r.relativa = relativa
        // la frase comincia dopo "perche'", "quando", "dove": un nome di prima non e' il soggetto di questo verbo
        let porte: Set<String> = ["perche", "quando", "dove", "mentre", "se", "poiche", "finche", "siccome"], soglia = max(inizioDuro, f.indices.last { $0 < v && !occupata($0) && porte.contains(f[$0]) } ?? -1)
        if !relativa, let s = r.S, s.da < soglia { r.S = nil }
        if r.nonFinito { r.S = nomi.last { $0.da > soglia && $0.da > 0 && $0.a < v && $0.prep.isEmpty && chiude($0.da - 1, ",") && accorda($0, v) } ?? nomi.first { $0.da > soglia && $0.a < v && $0.prep.isEmpty && accorda($0, v) } }
        else if let s = r.S, !accorda(s, v) { r.S = relativa ? nil : avanti.last { $0.prep.isEmpty && $0.da > soglia && accorda($0, v) } }
        let S0 = r.S
        if r.S == nil, !relativa, n > 0, prima > inizioDuro { let p = p!; if !pronome.contains(v) { r.S = p.S } else { r.S = nil; r.O = p.O ?? p.S } }
        
        // "gli anticorpi riconoscono il virus e lo distruggono": "lo" e' il virus, e chi distrugge e' il soggetto di prima
        if pronome.contains(v), v > 0, ["lo", "la", "li", "le", "l"].contains(f[v - 1]) {
            let prima = nomi.filter { $0.a < v }, mio = p?.O.flatMap { rimanda(f[v - 1], a: $0) ? $0 : nil } ?? prima.last { $0.prep.isEmpty && rimanda(f[v - 1], a: $0) && !(i + 1 < v && $0.a == i) }
            if let mio { r.O = mio; r.S = [S0, p?.S].compactMap { $0 }.first { $0 != mio && accorda($0, v) } ?? prima.first { $0.prep.isEmpty && $0 != mio && accorda($0, v) } } else { r.ignoto = true }
        } else if pronome.contains(v), r.O == nil { r.O = nomi.last { $0.a < v && $0.prep.isEmpty && $0 != r.S } }
        if r.nonFinito { r.S = S0 }
        // "mangiamo", "devi": lo fai tu, non il nome li' vicino
        if f[v].range(of: "iamo$", options: .regularExpression) != nil { r.S = nil }
        // "i gas emessi dai vulcani": il participio attaccato al suo nome dice che cosa ha subito, e da chi
        if !aus, !si, let s = r.S, s.a == v - 1, Self.participio(f[v]) { r.subito = true }
        // oggetto: subito dopo il verbo, prima di una virgola che apre altro
        if r.O == nil { r.O = dopo.first { x in x.prep.isEmpty && suo(x) && !(v..<x.da).contains { chiude($0) } } }
        // "i messaggi che mandi": quelli mandati, non chi manda
        if relativa, !r.subito, r.O == nil, f[v].range(of: #"(?:i|iamo|ate|ete)$"#, options: .regularExpression) != nil { r.O = r.S; r.S = nil }
        r.altri = dopo.filter { $0.prep.isEmpty && $0 != r.O }
        // dopo una virgola comincia un'altra cosa: "arriva intero, anche se..."
        let vicini = dopo.filter { x in suo(x) && !(v..<x.da).contains { chiude($0) } }
        // "opposta all'acqua", "intorno al Sole", "vicino alla fiamma": non e' dove si arriva
        func arrivo(_ x: Nome) -> Bool { if x.prep == "da", x.da > 0, f[x.da - 1].range(of: "^(?:lontan|divers|distant|liber[oaie]$|indipendent|protett|diffic|facil)", options: .regularExpression) != nil { return false }
            return x.prep != "a" || x.da == 0 || f[x.da - 1].range(of: #"^(?:oppost|contrari|simil|ugual|vicin|intorno|attorno|parallel|grazie|insieme|davanti|dentro|sopra|sotto|dietro|rispetto|oltre|identic)\w*$"#, options: .regularExpression) == nil }
        func con(_ p: String) -> Nome? { vicini.first { $0.prep == p && arrivo($0) } }
        r.giro = f.indices.contains(v + 1) ? daQui.first { $0.prep == "a" && ["intorno", "attorno"].contains(f[$0.da - 1]) } : nil
        // "si collega al sito e carica la pagina": il sito e' del verbo di prima, non ci arriva la pagina
        let liberi = lega && !relativa && r.O != nil && n > 0 && prima > inizioDuro ? [] : avanti.filter { x in !((x.a + 1)..<v).contains { !occupata($0) && ["e", "ed", "ma"].contains(f[$0]) && ControlloScena.norma(grezze[$0]) != "e'" } }
        r.da = con("da") ?? liberi.last { $0.prep == "da" && arrivo($0) }; r.a = con("a") ?? liberi.last { $0.prep == "a" && arrivo($0) }; r.dentro = vicini.first { $0.prep == "in" || $0.prep == "su" } ?? liberi.last { $0.prep == "in" || $0.prep == "su" }; r.con = con("con"); r.di = con("di"); r.via = vicini.first { f[$0.da] == "attraverso" }; r.poi = dopo.first { $0.prep == "in" }
        // "fa passare l'acqua": chi passa e' l'acqua
        if r.faFare, r.O == nil, r.S == nil { r.ignoto = true }
        if let t = dopo.first(where: { $0.prep == "tra" }) ?? avanti.last(where: { $0.prep == "tra" }) { r.tra = [t] + (nomi.first { $0.da > t.a && $0.prep.isEmpty && $0.da <= t.a + 3 }.map { [$0] } ?? []) }
        return r
    }

    // MARK: legami

    private static let giunti = insieme("e ed ma che se quando dove mentre perche poiche siccome cosi come anche o oppure eppure cioe quindi dunque finche appena chi cui")
    private static let avvio = insieme("poi infine pero cosi quindi allora intanto invece e ed ma noi voi loro tu io lui lei subito spesso oggi ora adesso alla fine all inizio se quando mentre perche")
    private static let reggenti = insieme("permette permettono rende rendono deriva derivano serve servono aiuta aiutano consente consentono impedisce impediscono dipende dipendono contiene contengono riesce riescono rimane rimangono resta restano")
    static let ausiliari = insieme("ha hanno e sono era erano fu furono puo possono deve devono fa fanno sta stanno va vanno viene vengono da danno avra sara")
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
            // "prende fuoco facilmente": resta "prende fuoco"; "viene solitamente" da solo non dice che cosa
            var porta = porta
            if a == nil, let w = porta?.split(separator: " ").map(String.init), w.last?.hasSuffix("mente") == true { if w.count < 2 || w.count == 2 && Self.ausiliari.contains(ControlloScena.norma(w[0])) { return }; porta = w.dropLast().joined(separator: " ") }
            // "i terremoti sono": da solo non dice niente. "Lo stipendio resta uguale", "e' considerata normale": non succede niente, e la frase intera su una lastra non spiega
            if a == nil, let w = porta, ScriptParser.fold(w).range(of: #"^(?:(?:e'?|sono|era|erano) (?:\w{2,}mente |molto |quasi |sempre |piu |meno )*\w+|(?:resta(?:no)?|rimane|rimangono) (?:sempre |quasi )*(?:ugual|stess|invariat|costant|normal)\w*)$"#, options: .regularExpression) != nil, w.range(of: #"(?i)^(?:e|è|e'|era|erano|sono) \w*(?:at|ut|it)[oaie]$"#, options: .regularExpression) == nil || ["considerat", "chiamat", "dett", "ritenut"].contains(where: { ScriptParser.fold(w).contains($0) }) { return }
            // "un'inflazione bassa, circa il 2 per cento": com'e' la cosa, non che cosa fa
            if a == nil, let w = porta, ScriptParser.fold(w).range(of: "^(?:alt|bass|grand|piccol|lung|cort|fort|debol|cald|fredd|lent|veloc|nuov|vecchi|pien|vuot|ver|fals|normal|rar)[oaie]$", options: .regularExpression) != nil { return }
            // "puoi comprare meno cose": lo fai tu, sullo schermo non c'e' nessuno
            if da == nil, let w = porta, w.range(of: #"(?i)^(?:puoi|devi|vuoi|potresti|dovresti) "#, options: .regularExpression) != nil { return }
            if let w = porta, a == nil || ["e", "sono", "era", "erano"].contains(ScriptParser.fold(ControlloScena.norma(w))), Self.ausiliari.contains(ScriptParser.fold(ControlloScena.norma(w))) { return }
            if da == nil, let w = porta, !w.contains(" "), w.hasSuffix("iamo"), let k = grezze.firstIndex(where: { ControlloScena.norma($0) == ControlloScena.norma(w) }), k > 0, ["quando", "mentre", "se"].contains(f[k - 1]) { return }      // "quando dormiamo il cervello": non gli facciamo niente
            if a == nil, porta?.range(of: "^(?:lo|la|li|le|gli) ", options: .regularExpression) != nil { return }      // "la fa evaporare": che cosa, qui non si sa
            // "il risultato della rottura improvvisa delle placche": e' l'aggettivo del nome, non quello che fa
            if a != nil, da?.range(of: " d(?:i|ella) [a-zà-ù]+a$", options: .regularExpression) != nil, porta?.range(of: "^[a-zà-ù]+a d(?:i|el|ell[oae]|ei|egli)$", options: .regularExpression) != nil { return }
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
                // "la pelle fresca permette", "il vestibolo interno rileva": prima del verbo c'e' l'aggettivo
                let tetto = min(resto.first?.da ?? z.upperBound, z.upperBound)
                if i < tetto, !Self.ausiliari.contains(f[i]), let k = (i..<min(tetto, i + 3)).first(where: { Self.reggenti.contains(f[$0]) }) { i = k }
                else if i + 1 < tetto, regge(i), regge(i + 1), !Self.ausiliari.contains(f[i]), "oi".contains(grezze[i].last ?? "x"), f[i].range(of: "[ao]no$", options: .regularExpression) == nil { i += 1 }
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

    // MARK: confronti e tappe

    private static let diChi: Set<String> = ["di", "d", "del", "dello", "della", "dell", "dei", "degli", "delle"], aChi: Set<String> = ["a", "al", "allo", "alla", "all", "ai", "agli", "alle"]
    /// Che cosa si misura: il nome della misura, le parole che dicono "di piu'", quelle che dicono "di meno". Il peso e' l'unico che sta su una bilancia: vedi `misuraDi`.
    private static let misure: [(String, String, String)] = [
        ("peso", "pesant", "legger"), ("grandezza", "grand|enorm|gross", "piccol|minuscol"), ("altezza", "alt[oaie]", "bass[oaie]"), ("lunghezza", "lung", "cort"), ("larghezza", "larg", "strett"), ("spessore", "spess", "sottil"),
        ("profondità", "profond", "^$"), ("velocità", "veloc|rapid|svelt", "lent"), ("temperatura", "cald|bollent|roven", "fredd|gelid"), ("forza", "fort[ei]|potent", "debol"), ("durezza", "dur[oaie]$", "morbid|tener[oaie]"),
        ("età", "vecchi|antic|anzian", "giovan|recent"), ("prezzo", "car[oaie]$|costos", "economic"), ("distanza", "lontan|distant", "vicin[oaie]$"), ("luminosità", "luminos|chiar[oaie]$", "scur[oaie]$|bui[oae]?$"), ("numero", "numeros|frequent", "rar[oaie]|scars"),
    ]
    private static func e(_ w: String, _ re: String) -> Bool { w.range(of: "^(?:" + re + ")", options: .regularExpression) != nil }
    private static func misura(_ w: String) -> (nome: String, giu: Bool)? { for (n, su, giu) in misure { if e(w, su) { return (n, false) }; if e(w, giu) { return (n, true) } }; return nil }
    private static let essere: Set<String> = ["e", "sono", "era", "erano", "fu", "furono", "sara", "saranno", "sia", "siano", "diventa", "diventano", "diventato", "diventata", "sembra", "sembrano", "resta", "restano"], moltissimo: Set<String> = ["molto", "ancora", "assai", "ben", "anche", "poco", "di", "tanto"]
    /// "Piu' veloce", "e' piu' fragile": dopo "piu'" c'e' una qualita', non una cosa.
    private func qualita(_ i: Int) -> Bool {
        guard f.indices.contains(i), i > 0, !chiude(i - 1) else { return false }
        if Self.misura(f[i]) != nil { return true }
        var k = i - 2; while k >= 0, Self.moltissimo.contains(f[k]) { k -= 1 }
        return k >= 0 && Self.essere.contains(f[k]) && f.indices.contains(i + 1) && !chiude(i) && Self.diChi.contains(f[i + 1])
    }
    /// "è" non e' la congiunzione "e".
    func congiunge(_ i: Int) -> Bool { ["e", "ed", "ma", "o", "che", "perche", "quando", "mentre", "se", "cosi", "quindi"].contains(f[i]) && !(f[i] == "e" && ControlloScena.norma(grezze[i]) != "e") }
    struct Confronto { var a: String, b: String, esito: SchemaVideo.Esito?, dove: Int
        /// Che cosa si misura. nil = il peso, o niente di detto: i due piatti di una bilancia.
        var misura: String? }
    /// La misura fra "piu'" (i) e "di" (d), e se la parola la gira: "piu' lento" = meno velocita'. nil fuori = non si capisce che cosa si misura.
    private func misuraDi(_ i: Int, _ d: Int) -> (nome: String?, giu: Bool)? {
        func breve(_ t: String) -> (nome: String?, giu: Bool)? { t.count <= SchemaVideo.lettere ? (t, false) : nil }
        if d > i + 1 {
            if f[(i + 1)..<d].contains("lungo"), f[i + 1] == "a" { return ("durata", false) }
            if let m = (i + 1..<d).lazy.compactMap({ Self.misura(self.f[$0]) }).first { return (m.nome == "peso" ? nil : m.nome, m.giu) }
            let da = (i + 1..<d).first { Self.base[f[$0]] == nil && !Self.articoli.contains(f[$0]) }
            return da.flatMap { breve(testo($0, d - 1)) }.map { $0.nome == "peso" ? (nil, false) : $0 }
        }
        // "pesa piu' di", "costa di piu' di": la misura e' il verbo
        var k = i - 1; while k >= 0, Self.moltissimo.contains(f[k]) { k -= 1 }
        guard k >= 0, !occupata(k), !chiude(k) else { return nil }
        for (re, n) in [("pes(?:a|ano|ava|avano)$", nil), ("cost", "prezzo"), ("val(?:e|gono|eva)", "valore"), ("dur(?:a|ano|ava)$", "durata")] as [(String, String?)] where Self.e(f[k], re) { return (n, false) }
        return Self.essere.contains(f[k]) ? ("numero", false) : breve(testo(k, k))
    }
    /// Due cose vere e quale delle due ne ha di piu' (nil = la frase non lo dice). "Piu' di mille chilometri", "il piu' grande dei pianeti", "sempre piu'" non sono confronti.
    func confronto() -> Confronto? {
        guard !f.contains("non"), !f.contains(where: { Self.e($0, "nessun|niente$|nulla$|mai$") }), !f.contains("quanto") || f.contains("tanto") || f.contains(where: { Self.misura($0) != nil }) else { return senzaCon() }
        let quella: Set<String> = ["quello", "quella", "quelli", "quelle"]
        /// Il secondo nome: da un articolo in poi. "quella rossa", "una gonfia" = la cosa di prima, con l'altro aggettivo; "quelle del gabbiano" = la cosa di prima, di un altro.
        func secondo(_ d: Int, _ primo: Nome, qualita: Bool = true) -> String? {
            var j = d + 1
            while f.indices.contains(j), !chiude(j - 1), Self.articoli.contains(f[j]), !quella.contains(f[j]) { j += 1 }
            guard f.indices.contains(j), !chiude(j - 1), f[j].contains(where: \.isLetter) else { return nil }
            func breve(_ t: String) -> String? { t.count <= SchemaVideo.lettere ? t : nil }
            // "piu' lungo di due campi da calcio": quanti, se la cosa non e' un'unita' di misura
            let unita = "^(?:ore?|minut[oi]|second[oi]|secol[oi]|grad[oi]|\\w*metr[oi]|\\w*gramm[oi]|chil[oi]|euro|dollar[oi]|litr[oi]|tonnellat[ae]|volt[ae]|person[ae])$"
            if qualita, j == d + 1, Self.pochi[f[j]] != nil, buono(j + 1), !chiude(j), f[j + 1].range(of: unita, options: .regularExpression) == nil { return breve(testo(j, j + 1)) }
            // "piu' velocemente di notte": senza articolo vale solo un nome proprio
            if j == d + 1, f[d] == "di", grezze[j].first?.isUppercase != true, !quella.contains(f[j]) { return nil }
            if quella.contains(f[j]) {
                guard f.indices.contains(j + 1), !chiude(j) else { return nil }
                if Self.base[f[j + 1]] == "di", let n = nomi.first(where: { $0.da == j + 1 || $0.da == j }) { return breve(testo(primo.h, primo.h) + " " + testo(j + 1, n.a)) }
                return Self.base[f[j + 1]] == nil && regge(j + 1) ? testo(primo.h, primo.h) + " " + testo(j + 1, j + 1) : nil
            }
            // "una gomma sgonfia ... di una gonfia": manca il nome, e' lo stesso
            let suo = primo.a > primo.h ? primo.h + 1 : primo.h + 1 < f.count && !chiude(primo.h) && !occupata(primo.h + 1) && !Self.ausiliari.contains(f[primo.h + 1]) ? primo.h + 1 : nil
            if j > d, let k = suo, chiude(j) || j + 1 == f.count, f[j].last == f[k].last, f[j] != f[k], contrari(f[k], f[j]) { return breve(testo(primo.h, primo.h) + " " + testo(j, j)) }
            // "della parte visibile"
            if f[j] == "parte", !chiude(j), f.indices.contains(j + 1), f[j + 1].range(of: Self.aggettivo, options: .regularExpression) != nil { return breve(testo(j, j + 1)) }
            guard buono(j), !Self.quanti.contains(f[j]), !Self.vaghi.contains(f[j]), f[j].range(of: "^(?:mille|cento|\\w+(?:mila|cento|anta|enti)|meta|met|terz[oi]|quart[oi]|doppio|tripl\\w*|solit[oa]|normale|previsto)$", options: .regularExpression) == nil, f[j].range(of: unita, options: .regularExpression) == nil else { return nil }
            let n = nomi.first { $0.da <= j && j <= $0.a }
            var fine = n.map { $0.h == j ? $0.a : j } ?? j
            // "dell'aria fredda", "di una tazza grande": senza l'aggettivo le due cose avrebbero lo stesso nome
            if fine == j, !chiude(j), f.indices.contains(j + 1), chiude(j + 1) || j + 2 == f.count, concorda(f[j], f[j + 1]), Self.misura(f[j + 1]) != nil || f[j + 1].range(of: Self.aggettivo, options: .regularExpression) != nil, testo(j, j + 1).count <= SchemaVideo.lettere { fine = j + 1 }
            return testo(j, fine)
        }
        func contrari(_ x: String, _ y: String) -> Bool {
            let (l, c) = x.count > y.count ? (x, y) : (y, x)
            if c.count >= 4, (1...3).contains(l.count - c.count), l.hasSuffix(c) { return true }      // sgonfia/gonfia, inutile/utile
            if let p = Self.misura(x), let q = Self.misura(y) { return p.nome == q.nome }
            let coppie = [["nuov", "vecchi", "usat"], ["pien", "vuot"], ["apert", "chius"], ["asciutt", "bagnat"], ["bianc", "ner", "ross", "verd", "blu", "giall", "grigi", "azzurr"], ["liqui", "solid"], ["ruvid", "lisci"], ["cott", "crud"]]
            return coppie.contains { g in g.contains { x.hasPrefix($0) } && g.contains { y.hasPrefix($0) } }
        }
        /// Chi si confronta: il soggetto. Se fra lui e "piu'" c'e' un'altra cosa ("il cane insegue il gatto piu' del topo") la frase si puo' leggere in due modi: niente confronto.
        func primo(_ i: Int) -> Nome? {
            guard let n = nomi.last(where: { $0.a < i && $0.prep.isEmpty && !(($0.a + 1)..<i).contains { chiude($0, ";:.") } }) else {
                // "Marte ha meno gravita'": un nome proprio che apre la frase
                return i > 1 && buono(0) && !occupata(0) && !chiude(0) && (Self.ausiliari.contains(f[1]) || Self.essere.contains(f[1]) || f[1].range(of: "(?:[aeo]|ano|ono)$", options: .regularExpression) != nil && !occupata(1)) && !verbale(f[0]) ? Nome(da: 0, a: 0, prep: "", testo: grezze[0], testa: f[0], h: 0) : nil
            }
            var c = n.da; while c > 0, !chiude(c - 1), !congiunge(c - 1) { c -= 1 }
            if let p = nomi.last(where: { $0.da >= c && $0.a < n.da && $0.prep.isEmpty }) {
                // "il cuore e' un muscolo grande come un pugno": sono la stessa cosa, e si parla del cuore
                let mezzo = (p.a + 1)..<n.da
                return mezzo.contains { Self.essere.contains(f[$0]) } && mezzo.allSatisfy { Self.essere.contains(f[$0]) || Self.articoli.contains(f[$0]) || Self.moltissimo.contains(f[$0]) } ? p : nil
            }
            // un nome proprio in testa, o un verbo subito prima: il nome trovato e' l'oggetto
            if n.da > c, !occupata(n.da - 1), !Self.fermi.contains(f[n.da - 1]), Self.base[f[n.da - 1]] == nil, !Self.davanti.contains(f[n.da - 1]), !f[n.da - 1].hasSuffix("mente") { return nil }
            return n
        }
        // "la luce blu" e "quella rossa": serve anche il primo aggettivo
        func intero(_ n: Nome, _ i: Int, _ b: String) -> String { ScriptParser.fold(b).hasPrefix(f[n.h] + " ") && n.a == n.h && n.a + 1 < i && !verbale(f[n.a + 1]) && buono(n.a + 1) && !Self.ausiliari.contains(f[n.a + 1]) && f[n.a + 1].range(of: "(?:ano|ono)$", options: .regularExpression) == nil && !(b.contains(" del")) ? testo(n.h, n.a + 1) : n.testo }
        for i in f.indices {
            if ["piu", "meno"].contains(f[i]), !(i > 0 && ["il", "lo", "la", "l", "i", "gli", "le", "sempre", "un"].contains(f[i - 1])), let d = (i + 1..<min(f.count, i + 4)).first(where: { Self.diChi.contains(f[$0]) || f[$0] == "rispetto" }), !(i..<d).contains(where: { chiude($0) || ["e", "o", "che"].contains(f[$0]) }) {
                let q = f[d] == "rispetto" ? d + 1 : d
                guard let a = primo(i), f.indices.contains(q), let b = secondo(q, a, qualita: d > i + 1), let m = misuraDi(i, d) else { continue }
                let A = intero(a, i, b)
                guard ScriptParser.fold(b) != ScriptParser.fold(A), A.count <= SchemaVideo.lettere else { continue }
                // "pesa meno dell'acqua che sposta": il verbo e' suo; "il giorno piu' bello del mondo" no: l'aggettivo sta attaccato al nome
                guard d == i + 1 || ((a.a + 1)..<i).contains(where: { !occupata($0) }) else { continue }
                return .init(a: A, b: b, esito: (f[i] == "meno") != m.giu ? .secondo : .primo, dove: a.h, misura: m.nome)
            }
            // "la densita' del ghiaccio e' inferiore all'acqua": si misura la densita'
            if f[i].range(of: "^(?:superior|inferior|maggior|minor)[ei]$", options: .regularExpression) != nil, i + 1 < f.count, !chiude(i), Self.aChi.contains(f[i + 1]) || Self.diChi.contains(f[i + 1]) && f[i].range(of: "^m", options: .regularExpression) != nil, let a = primo(i), a.a < i - 1, let b = secondo(i + 1, a) { return .init(a: a.testo, b: b, esito: f[i].hasPrefix("inf") || f[i].hasPrefix("min") ? .secondo : .primo, dove: a.h, misura: a.testa == "peso" ? nil : testo(a.h, a.h)) }
            // "grande come un pugno", "alto quanto una casa"
            if let m = Self.misura(f[i]), i > 0, i + 2 < f.count, !chiude(i), !["piu", "meno"].contains(f[i - 1]), ["come", "quanto"].contains(f[i + 1]), Self.articoli.contains(f[i + 2]), let a = primo(i), let b = secondo(i + 1, a), ScriptParser.fold(b) != ScriptParser.fold(a.testo) { return .init(a: a.testo, b: b, esito: .pari, dove: a.h, misura: m.nome == "peso" ? nil : m.nome) }
        }
        return senzaCon()
    }
    /// "Senza vaccino servono molti giorni, con il vaccino poche ore": la stessa cosa, con e senza, e quanto di che cosa. Se non si capisce di che cosa, nessuno dei due ne ha di piu'.
    private func senzaCon() -> Confronto? {
        guard f.first == "senza" || f.first == "con", let a = nomi.first(where: { $0.da <= 1 && $0.h <= 3 }), let v = f.indices.first(where: { $0 > a.a && chiude($0) }) else { return nil }
        let altro = f[0] == "senza" ? "con" : "senza"
        guard let j = f.indices.first(where: { $0 > v && f[$0] == altro }), j <= v + 2, let b = nomi.first(where: { $0.h > j && $0.h <= j + 2 && Catalogo.nomina($0.testa, a.testa) }) else { return nil }
        /// Quanto, e di che cosa: il nome dopo ("molti giorni", "poco di gusto") o il verbo prima ("ricordi molto").
        func tanto(_ z: Range<Int>) -> (su: Bool, che: String)? {
            for i in z {
                let su = Self.e(f[i], "(?:molt[oaie]|tant[oaie]|piu)$"); guard su || Self.e(f[i], "(?:poc[oa]|poch[ie]|meno|subito)$") else { continue }
                if f[i] == "subito" { return (false, "tempo") }
                if !chiude(i), i + 1 < z.upperBound {
                    if let m = Self.misura(f[i + 1]) { return (su != m.giu, m.nome) }
                    if buono(i + 1) || Self.vaghi.contains(f[i + 1]) { return (su, f[i + 1].range(of: "^(?:second|minut|or[ae]$|giorn|settiman|mes[ei]$|ann[oi]$|temp)", options: .regularExpression) != nil ? "tempo" : testo(i + 1, i + 1)) }
                }
                if i > z.lowerBound, !occupata(i - 1) || nomi.contains(where: { $0.da == i - 1 && $0.a == i - 1 }), !Self.articoli.contains(f[i - 1]), !Self.ausiliari.contains(f[i - 1]) { return (su, testo(i - 1, i - 1)) }
            }
            return nil
        }
        let x = tanto((a.a + 1)..<(v + 1)), y = tanto((b.a + 1)..<f.count), nomeA = f[0] + " " + testo(a.h, a.h), nomeB = altro + " " + testo(b.h, b.h)
        func fatto(_ e: SchemaVideo.Esito?, _ m: String?) -> Confronto { .init(a: nomeA, b: nomeB, esito: m == "peso" || (m?.count ?? 0) <= SchemaVideo.lettere ? e : nil, dove: a.h, misura: e == nil || m == "peso" ? nil : m) }
        switch (x, y) {
        case let (x?, y?): return x.su != y.su && (x.che == y.che || ScriptParser.fold(x.che) == ScriptParser.fold(y.che)) ? fatto(x.su ? .primo : .secondo, x.che) : fatto(nil, nil)
        case let (x?, nil): return fatto(x.su ? .primo : .secondo, x.che)
        case let (nil, y?): return fatto(y.su ? .secondo : .primo, y.che)
        default: return fatto(nil, nil)
        }
    }
    /// "da A a B, e poi a C": tre tappe diverse, in fila. "Dal piano terra al terzo piano, e poi al quinto": lo stesso nome, e a distinguerle e' quello che gli sta accanto.
    private func tappe() -> [String]? {
        guard let k = f.indices.first(where: { ["poi", "infine"].contains(f[$0]) }), let a = nomi.first(where: { $0.prep == "da" && $0.a < k }), let b = nomi.first(where: { $0.prep == "a" && $0.da > a.a && $0.a < k }) else { return nil }
        func diverse(_ v: [String]) -> [String]? { Set(v.map { ScriptParser.fold($0) }).count == 3 && v.allSatisfy { (2...SchemaVideo.lettere).contains($0.count) } ? v : nil }
        let numero = "^(?:prim|second|terz|quart|quint|sest|settim|ottav|non|decim|ultim)[oa]$|^\\d+$"
        func ordinale(_ i: Int) -> Bool { f.indices.contains(i) && f[i].range(of: numero, options: .regularExpression) != nil }
        let c = nomi.first { $0.prep == "a" && $0.da > k && $0.da <= k + 2 }
        if let c, !ordinale(c.h), let v = diverse([a, b, c].map(\.testo)) { return v }
        // il terzo puo' essere solo "al quinto": il nome e' quello di prima
        guard let q = f.indices.first(where: { $0 > k && $0 <= k + 2 && Self.base[f[$0]] == "a" }), f.indices.contains(q + 1) else { return nil }
        func detto(_ n: Nome) -> String { if ordinale(n.h - 1) { return testo(n.h - 1, n.a) }; let z = n.a + 1; return n.a == n.h && !chiude(n.a) && z < k && !occupata(z) && Self.base[f[z]] == nil && !congiunge(z) ? testo(n.h, z) : n.testo }
        return diverse([detto(a), detto(b), ordinale(q + 1) && (chiude(q + 1) || q + 2 == f.count) ? testo(q + 1, q + 1) + " " + testo(b.h, b.h) : c.map(detto) ?? ""])
    }

    // MARK: proposte

    /// I passi che questa frase permette, il piu' ricco per primo. L'ultimo e' sempre "solo i nomi", se ce ne sono.
    func proposte() -> [Proposta] {
        var out: [Proposta] = []
        let frase = " " + f.joined(separator: " ") + " "
        func dice(_ re: String) -> Bool { frase.range(of: re, options: .regularExpression) != nil }
        func metti(_ a: A, _ i: Int, cosa: Nome? = nil, da: Nome? = nil, a verso: Nome? = nil, porta: Nome? = nil, voci: [String]? = nil, esito: SchemaVideo.Esito? = nil, quante: Int? = nil, misura: String? = nil, piu: Int = 0) {
            var p = SchemaVideo.Passo(id: "p1", azione: a, cosa: cosa?.testo, da: da?.testo, a: verso?.testo, porta: porta?.testo ?? misura, voci: voci, esito: esito, quante: quante)
            // "erutta in superficie", "vola in cielo": va in alto, se il verbo non dice che cade
            if a == .viaggia, p.esito == nil, let x = verso, x.prep == "in" && x.testa.hasPrefix("superfic") || ["in", "a"].contains(x.prep) && ["cielo", "alto", "cima"].contains(x.testa), f[i].range(of: "^(?:cad|scend|sces|affond|precip|piov)", options: .regularExpression) == nil { p.esito = .su }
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
            let v = verbi[n], i = v.i, r = ruoli(n)
            if r.ignoto || i > 0 && f[i - 1].range(of: "^(?:sembr|parev|pare$|paiono$)", options: .regularExpression) != nil { continue }      // "sembrano spariti": non lo sono
            let tema = r.subito ? r.S ?? r.O : r.O ?? (r.a == nil && r.dentro == nil ? nil : nil), chi = r.subito ? r.da : r.S
            /// Chi subisce, anche quando il verbo non ha un oggetto ("i prezzi salgono").
            let soggetto = r.faFare ? r.O ?? r.S : r.S ?? r.O
            if r.nega {
                // "non passa", "non entra": si ferma alla porta. Le altre azioni negate non si mostrano, farebbero vedere il contrario
                if v.azione == .apre || v.azione == .viaggia && !dice(" senza ") && f[i].range(of: #"^(?:pass|entr|esc|usc)"#, options: .regularExpression) != nil { if v.azione == .apre { metti(.blocca, i, porta: tema ?? r.S) } else { metti(.blocca, i, cosa: soggetto) } }
                continue
            }
            switch v.azione {
            case .viaggia:
                let dentro = v.r == "gira" ? r.dentro.flatMap { $0.prep == "in" && $0.da > i && f[i].hasPrefix("pass") ? $0 : nil } : r.dentro
                switch v.r {
                case "manda" where (f[i].hasPrefix("caric") || f[i].hasPrefix("condivid")) && r.a == nil && dentro == nil: break     // "carica la pagina": non dice dove va
                case "manda": metti(.viaggia, i, cosa: tema, da: r.subito ? r.da : r.da ?? r.S, a: r.a ?? dentro)
                case "riceve", "entra": metti(.viaggia, i, cosa: r.subito ? soggetto : r.O, da: r.da, a: r.subito ? r.dentro : r.S)
                case "esce": metti(.viaggia, i, cosa: tema, da: r.subito ? r.da : r.da.flatMap { $0.da > i ? $0 : nil } ?? (f[i].hasSuffix("ndo") && f[i].hasPrefix("liber") ? nil : r.S), a: r.a ?? dentro)
                case "attraversa": metti(.viaggia, i, cosa: r.S, a: r.O)
                case "scorre" where r.giro != nil: metti(.gira, i, cosa: soggetto, a: r.giro)
                case "scorre" where f[i].hasPrefix("muov"): metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? r.via)
                case "porta" where f[i].hasPrefix("guid"): metti(.viaggia, i, cosa: tema, da: r.da, a: r.a ?? dentro)
                case "scorre": metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? r.via ?? r.dentro)
                case "porta": metti(.viaggia, i, cosa: tema, da: r.subito ? r.da : r.da ?? (f[i].hasPrefix("forn") && r.a ?? dentro == nil ? r.S : nil), a: r.a ?? dentro)
                default:
                    if f[i].hasPrefix("raggiun") { metti(.viaggia, i, cosa: r.S, da: r.da, a: r.O) }
                    else if f[i].hasPrefix("trasport") { metti(.viaggia, i, cosa: tema, da: r.da, a: r.a ?? r.dentro) }
                    else if f[i].hasPrefix("pass"), let di = r.da, r.a == nil { metti(.viaggia, i, cosa: soggetto, a: di) }       // "passa dalle branchie": ci entra
                    else { metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? r.via ?? dentro) }
                }
            // "segue il percorso": una cosa sola non e' una fila di passaggi
            case .passaggi where f[i].hasPrefix("segu") && r.O.map { "oa".contains($0.testa.last ?? "x") } == true: break
            case .passaggi: if let o = r.O ?? (i > 0 && f[i - 1] == "da" ? nomi.last { $0.a < i && $0.prep.isEmpty } : nil) { metti(.passaggi, i, voci: [o.testo]) }
            case .trasforma:
                if v.r == "diventa" { if f.indices.contains(i + 1), ["piu", "meno"].contains(f[i + 1]) { break }; if let s = r.S, let b = r.O ?? r.altri.first ?? (f.indices.contains(i + 1) && !chiude(i) && !Self.fermi.contains(f[i + 1]) ? Nome(da: i + 1, a: i + 1, prep: "", testo: testo(i + 1, i + 1), testa: f[i + 1], h: i + 1) : nil) { metti(.trasforma, i, da: s, a: b) } }
                else { metti(.trasforma, i, da: tema ?? r.di ?? (r.subito ? r.S : nil), a: r.dentro.flatMap { $0.prep == "in" && $0.da > i ? $0 : nil } ?? r.poi, porta: tema == nil ? nil : r.subito ? r.da : chi) }
            case .nasconde where f[i].hasPrefix("nascond") && r.subito && r.S != nil && r.da == nil:
                metti(.viaggia, i, cosa: r.S, a: r.dentro)     // "si nasconde in un allegato": ci entra, non diventa illeggibile
            case .nasconde where f[i].hasPrefix("nascos") || f[i].hasPrefix("nascond") || f[i].hasPrefix("mascher"): break     // nascondere una cosa non la rende illeggibile: resta "chi nasconde che cosa"
            case .nasconde, .svela: metti(v.azione, i, cosa: tema ?? r.S)
            case .divide: metti(.divide, i, cosa: tema ?? r.S, voci: r.dentro.flatMap { $0.prep == "in" && $0.da > i && f[$0.da] != "dentro" ? [$0.testo] : nil } ?? (r.tra.isEmpty ? nil : r.tra.map(\.testo)), quante: f.indices.first { $0 > i && ($0 == i + 1 || f[$0 - 1] == "in") && Self.pochi[f[$0]] != nil }.flatMap { Self.pochi[f[$0]] })
            case .collega where f[i].hasPrefix("comunic") && r.a == nil && r.con == nil && r.tra.isEmpty: break
            case .collega:
                if !r.tra.isEmpty { metti(.collega, i, voci: r.tra.map(\.testo)) }
                else if r.subito { metti(.collega, i, voci: [r.S ?? r.O, r.a ?? r.con ?? r.dentro].compactMap { $0?.testo }) }
                // "il calore lega le proteine": si legano fra loro, non al calore
                else if f[i].hasPrefix("leg"), let o = r.O, r.a ?? r.con == nil, r.altri.isEmpty, ["le", "i", "gli"].contains(f[o.da]) { metti(.collega, i, voci: [o.testo]) }
                else { metti(.collega, i, voci: [r.relativa || r.nonFinito ? nil : r.S, r.O, r.a ?? r.con].compactMap { $0?.testo } + r.altri.filter { x in r.O.map { x.da <= $0.a + 3 } == true }.map(\.testo)) }
            case .rompe:
                let strada: SchemaVideo.Esito? = dice(#" (?:altr[ao]?|nuov[ao]|divers[ao]) (?:strad|percors|vi[ae] )"#) || dice(#" (?:strad\w|percors\w) (?:divers|alternativ|nuov)\w"#) ? .strada : nil
                if r.tra.count == 2 { metti(.rompe, i, voci: r.tra.map(\.testo), esito: strada, piu: 1) } else if let s = r.subito || r.O == nil ? soggetto : r.O { metti(.rompe, i, voci: [s.testo], esito: strada) }
            case .moltiplica where f[i].hasPrefix("diffond") && (r.a ?? r.dentro) != nil: metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? r.dentro)
            case .moltiplica: metti(.moltiplica, i, cosa: r.subito ? soggetto : r.O ?? r.S)
            case .riempie:
                let contiene = f[i].hasPrefix("cont"), pieno = f[i].hasPrefix("riemp")
                if f[i].range(of: "^(?:mett|scri)", options: .regularExpression) != nil, r.dentro == nil { break }
                if contiene || pieno && !r.subito && r.S != nil { if pieno { metti(.riempie, i, cosa: r.S, a: r.O) } else { metti(.riempie, i, cosa: r.O, a: r.S) } }
                else if pieno { metti(.riempie, i, cosa: r.di, a: soggetto) }
                else { metti(.riempie, i, cosa: tema ?? (r.O == nil && r.dentro != nil ? r.S : nil), a: r.dentro ?? (r.subito ? nil : r.O == nil ? nil : r.S)) }
            case .svuota:
                if f[i].hasPrefix("svuot") || f[i].hasPrefix("esaur") { metti(.svuota, i, da: r.subito ? soggetto : r.O ?? r.S) } else { metti(.svuota, i, cosa: r.subito ? soggetto : r.O, da: r.da ?? r.dentro) }
            case .ordina: metti(.ordina, i, cosa: r.subito ? soggetto : r.O)
            case .cerca where r.subito && f[i].hasPrefix("trov"): break     // "si trova a Roma": sta li', nessuno cerca
            case .cerca: metti(.cerca, i, cosa: r.subito ? soggetto : r.O, a: r.dentro ?? r.da)
            case .confronta:
                let esito: SchemaVideo.Esito? = uguale ? .pari : f[i].hasPrefix("super") && !r.subito ? .primo : nil, verbo = esito == .primo ? testo(i, i) : nil
                if !r.tra.isEmpty { metti(.confronta, i, voci: r.tra.map(\.testo), esito: esito) }
                else if f[i].hasPrefix("confront") || f[i].hasPrefix("paragon") { metti(.confronta, i, voci: [tema ?? r.S, r.con ?? r.a ?? r.altri.first].compactMap { $0?.testo }, esito: esito) }
                else { metti(.confronta, i, voci: [r.S, r.a ?? r.con ?? r.O].compactMap { $0?.testo }, esito: esito, misura: verbo) }
            // "sale nello stoppino", "scende verso il suolo": si sposta. "I prezzi salgono" no
            case .cresce where f[i].range(of: "^(?:sal|sol)", options: .regularExpression) != nil && r.O == nil && soggetto != nil && (r.a ?? r.dentro ?? r.da) != nil: metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? r.dentro, esito: .su)
            case .cala where f[i].range(of: "^sce", options: .regularExpression) != nil && r.O == nil && soggetto != nil && (r.a ?? r.dentro ?? r.da) != nil: metti(.viaggia, i, cosa: soggetto, da: r.da, a: r.a ?? r.dentro)
            // "il sale abbassa il punto di...": che cosa, non si e' letto
            case _ where [.cresce, .cala].contains(v.azione) && r.O == nil && !r.subito && f[i].range(of: #"^(?:abbass|alz|innalz|sollev|ridu)"#, options: .regularExpression) != nil: break
            case .cresce, .cala:
                guard let s = r.subito ? soggetto : r.S != nil && r.O != nil && f[i].range(of: #"^(?:aument|alz|ridu|abbass|dimin|innalz|sollev|acceler|raffor|potenzi|intensific|rallent|indebol)"#, options: .regularExpression) != nil ? r.O : soggetto else { break }
                var voci = [s.testo], esito: SchemaVideo.Esito?
                // "i prezzi salgono e il valore scende": due cose, e ognuna va dove dice il suo verbo
                if n + 1 < verbi.count, [.cresce, .cala].contains(verbi[n + 1].azione), case let q = ruoli(n + 1), !q.nega, let b = q.O ?? q.S, b.testo != s.testo { voci.append(b.testo); esito = verbi[n + 1].azione == v.azione ? .insieme : .contrario }
                metti(v.azione, i, voci: voci, esito: esito)
            case .apre:
                if v.r == "apre" { if r.subito || r.O == nil { metti(.apre, i, porta: soggetto) } else { metti(.apre, i, cosa: r.a, porta: r.O) } }      // chi apre non e' chi passa
                else { metti(.apre, i, cosa: r.subito ? soggetto : r.O ?? r.S, porta: r.subito ? r.da : r.O == nil ? nil : r.S) }
            case .blocca: metti(.blocca, i, cosa: r.subito ? soggetto : r.O, porta: r.subito ? r.da ?? r.dentro : r.O == nil ? nil : r.S)
            case .ripete: if let s = r.subito ? soggetto : r.O ?? r.S { metti(.ripete, i, voci: [s.testo]) }
            case .aspetta: metti(.aspetta, i, cosa: r.S ?? r.O, a: r.S == nil ? nil : r.O)
            case .spinge, .colpisce, .attira, .copre:
                // chi lo fa e chi lo subisce: "la gravita' attira la mela", "la mela e' attirata dalla gravita'"
                let chi = r.subito ? r.da ?? r.di ?? (v.azione == .copre ? r.con : nil) : r.S, preso = r.subito ? soggetto : r.O ?? (v.azione == .colpisce || v.azione == .spinge ? [r.a, r.dentro].compactMap { $0 }.first { !["alto", "basso", "esterno", "interno"].contains($0.testa) } : nil)
                if r.subito && v.azione == .colpisce && r.da == nil { metti(.colpisce, i, da: r.S, a: r.con ?? r.a) } else { metti(v.azione, i, da: chi, a: preso) }
            case .attacca:
                let verso: Nome? = r.a ?? r.dentro ?? r.con, due: [Nome?]
                if r.O != nil, !r.subito { due = verso == nil ? [r.S, r.O] : [r.O, verso] } else { due = [r.S ?? r.O, verso] }
                metti(.attacca, i, voci: due.compactMap { $0?.testo })
            case .stacca:
                if f[i].hasPrefix("cad"), let s = soggetto, r.a ?? r.dentro != nil { metti(.viaggia, i, cosa: s, da: r.da, a: r.a ?? r.dentro) }
                else if f[i].hasPrefix("perd") { metti(.stacca, i, cosa: r.O, da: r.S) }
                else { metti(.stacca, i, cosa: r.subito || r.O == nil ? soggetto : r.O, da: r.da) }
            // "la candela si spegne": sparisce la fiamma, non la candela
            case .svanisce where f[i].range(of: "^sp(?:egn|eng|ent)", options: .regularExpression) != nil && (r.subito || r.O == nil ? soggetto : r.O).map { $0.testa.range(of: "^(?:fuoc|fiamm|incend|luc|brac|stell|sol|rogo|vulcan)", options: .regularExpression) == nil } == true: break
            case .allarga, .stringe, .scalda, .raffredda, .vibra, .svanisce:
                if r.subito || r.O == nil { metti(v.azione, i, cosa: soggetto, da: r.subito ? r.da : nil) } else { metti(v.azione, i, cosa: r.O, da: r.S) }
            case .gira: metti(.gira, i, cosa: soggetto, a: r.giro)
            case .nasce:
                // "nasce una spinta": nasce la spinta; "crea al suolo": che cosa, non lo dice
                if f[i].hasPrefix("nasc") { metti(.nasce, i, cosa: r.O ?? r.S, da: r.da) }
                else if r.subito { metti(.nasce, i, cosa: soggetto, da: r.da) } else if r.O == nil { break } else { metti(.nasce, i, cosa: r.O, da: r.S) }
            case .decide, .elenca, .fa, .mostra: break
            }
        }

        // "parte dal telefono e arriva al router": un viaggio solo
        for i in out.indices.dropLast() {
            let x = out[i], y = out[i + 1]
            if x.passo.azione == .viaggia, y.passo.azione == .viaggia, x.passo.cosa != nil, x.passo.da != nil, x.passo.a == nil, y.passo.da == nil, let a = y.passo.a, a != x.passo.da, y.passo.cosa == x.passo.cosa {
                var p = x.passo; p.a = a
                out[i] = .init(passo: p, parola: x.parola, punti: x.punti + 2, dove: x.dove); out.remove(at: i + 1)
                break
            }
        }

        // modi di dire che valgono un'azione, anche senza uno dei verbi qui sopra
        func indice(_ re: String) -> Int? { f.indices.first { f[$0].range(of: re, options: .regularExpression) != nil } }
        func vicino(_ i: Int) -> Nome? { nomi.last { $0.a < i && $0.prep.isEmpty } ?? nomi.first { $0.da > i && $0.prep.isEmpty } }
        if dice(" lascia(?:no)? (?:passare|entrare) "), let i = indice("^lascia"), !(i > 0 && f[i - 1] == "non") { metti(.apre, i, cosa: nomi.first { $0.da > i && $0.prep.isEmpty }, porta: nomi.last { $0.a < i && $0.prep.isEmpty }, piu: 2) }
        if dice(" in (?:fila|coda) "), let i = indice("^(?:fila|coda)$") { metti(.aspetta, i, cosa: vicino(i), a: nomi.first { $0.da > i && $0.da <= i + 2 && $0.prep == "a" }, piu: 1) }
        // "la Luna esercita un'attrazione sulla Terra"
        if let i = indice("^attrazion"), dice(#" esercit\w+ "#), let a = nomi.last(where: { $0.a < i && $0.h != i && $0.prep.isEmpty }), let b = nomi.first(where: { $0.da > i && $0.prep == "su" }) { metti(.attira, i, da: a, a: b) }
        if dice(" in ordine "), let i = indice("^ordine$") { metti(.ordina, i, cosa: nomi.first { $0.da == i + 1 && $0.prep.isEmpty && !chiude(i) } ?? nomi.last { $0.a < i && $0.prep.isEmpty } ?? nomi.first { $0.da > i && $0.prep.isEmpty }, piu: 1) }     // "mettere in ordine i ricordi": quello che segue
        if dice(" ci (?:sono|e|era|erano) "), !dice(" non ci "), let i = indice("^ci$"), i + 1 < f.count, let o = nomi.first(where: { $0.da == i + 2 && $0.prep.isEmpty }), let d = nomi.last(where: { $0.a < i && $0.prep == "in" }) ?? nomi.first(where: { $0.da > o.a && $0.prep == "in" }) { metti(.riempie, i, cosa: o, a: d) }     // "nella rata ci sono gli interessi"
        if dice(" da capo "), let i = indice("^capo$"), let s = vicino(i) { metti(.ripete, i, voci: [s.testo]) }
        if let i = indice("^val(?:e|gono)$"), let a = nomi.last(where: { $0.a < i && $0.prep.isEmpty }), i + 1 < f.count, ["piu", "meno"].contains(f[i + 1]), !(i > 0 && f[i - 1] == "non") {
            // "vale piu' di": un confronto; "vale meno" e basta: cala
            if let b = nomi.first(where: { $0.da == i + 2 && $0.prep == "di" }) { metti(.confronta, i, voci: [a.testo, b.testo], esito: f[i + 1] == "piu" ? .primo : .secondo, misura: "valore", piu: 1) } else { metti(f[i + 1] == "piu" ? .cresce : .cala, i, voci: [a.testo]) }
        }
        // "l'energia costa di piu'": sale. "Costa di piu' del gas" e' un confronto
        func costa(_ k: Int) -> Bool {
            guard k + 2 < f.count, f[k + 1] == "di", f[k + 2] == "piu" || f[k + 2] == "meno", f[k].range(of: "^(?:cost|val|dur)(?:a|ano|e|gono)$", options: .regularExpression) != nil else { return false }
            if k > 0, f[k - 1] == "non" || f[k - 1] == "ne" { return false }
            return chiude(k + 2) || k + 3 >= f.count || Self.base[f[k + 3]] == nil
        }
        if let i = f.indices.first(where: costa), let a = nomi.last(where: { $0.a < i && $0.prep.isEmpty }) { metti(f[i + 2] == "piu" ? .cresce : .cala, i, voci: [a.testo], piu: 2) }
        // chi e' di piu' e chi di meno
        let messo = confronto()
        if let c = messo { out.removeAll { $0.passo.azione == .confronta }; metti(.confronta, c.dove, voci: [c.a, c.b], esito: c.esito, misura: c.misura, piu: 2) }
        // "da un sonno leggero a un sonno profondo, e poi alla fase REM": tre tappe. "Da Roma a Milano" resta un viaggio
        if let t = tappe() { metti(.passaggi, 0, voci: t, piu: 3) }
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
        let c = p.cosa ?? "qualcosa", v = p.voci ?? [], e = v.joined(separator: ", "), fatto = p.da.map { ", per: \($0)" } ?? ""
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
        case .confronta: return "\(v[0])\(v[1].hasPrefix("con ") || v[1].hasPrefix("senza ") ? ", e invece " : " a confronto con ")\(v[1])" + (p.esito == .pari ? (p.porta.map { ", \($0): uguali" } ?? ": uguali") : p.esito == .primo ? (p.porta.map { ", \($0): di piu' il primo" } ?? ": pesa di piu' il primo") : p.esito == .secondo ? (p.porta.map { ", \($0): di piu' il secondo" } ?? ": pesa di piu' il secondo") : "")
        case .cresce, .cala: return "\(v[0]): \(p.azione == .cresce ? "su" : "giu'")" + (v.count > 1 ? "; \(v[1]): \((p.azione == .cresce) == (p.esito != .contrario) ? "su" : "giu'")" : "")
        case .apre: return p.cosa.map { "\(p.porta ?? "la porta"): via libera a \($0)" } ?? "\(p.porta ?? "la porta") si apre"
        case .blocca: return "\(p.cosa ?? "qualcosa") viene fermato" + (p.porta.map { " da: \($0)" } ?? "")
        case .decide: return "un bivio: \(c)" + (v.count == 2 ? " Si': \(v[0]). No: \(v[1])" : " si' o no")
        case .ripete: return "\(e): si ricomincia ogni volta da capo"
        case .aspetta: return "\(c) in fila" + (p.a.map { ", davanti a: \($0)" } ?? "")
        case .fa where p.esito == .passa: return c + (p.da.map { " da: \($0)" } ?? "") + " attraversa \(p.porta ?? "")" + (p.a.map { " fino a: \($0)" } ?? "") + ", dopo e' piu' debole"
        case .fa where p.esito == .rimbalza: return "\(c) torna indietro da: \(p.porta ?? "")"
        case .fa where p.esito == .onde: return "\(c) va da \(p.da ?? "") a \(p.a ?? "")"
        case .fa where p.esito == .attrezzi: return (p.a.map { "\($0), con: " } ?? "gli attrezzi: ") + v.joined(separator: ", ")
        case .fa where p.esito == .stati: return "\(p.da ?? ""): \(p.cosa ?? "") a confronto con \(p.porta ?? "")"
        case .fa where p.esito == .sopra: return "\(p.da ?? "") sopra \(p.a ?? ""), insieme"
        case .fa where p.esito == .esce: return "\(p.a ?? "") dentro \(p.da ?? "")" + (p.cosa.map { ", \($0) esce" } ?? "")
        case .fa where p.esito.map(SchemaVideo.Esito.visibili.contains) == true: return AzioneVisibile.dice(p)
        case .fa: return [p.da, p.porta, p.a].compactMap { $0 }.joined(separator: " > ")
        case .mostra: return "solo i nomi: \(e)"
        case .spinge: return p.da.map { "\($0) spinge: \(p.a ?? "")" } ?? "\(p.a ?? "") viene spinto"
        case .colpisce: return p.da.map { "\($0) colpisce: \(p.a ?? "")" } ?? "\(p.a ?? "") viene colpito"
        case .attira: return p.da.map { "\($0) tira a se': \(p.a ?? "")" } ?? "\(p.a ?? "") viene tirato"
        case .copre: return p.da.map { "\($0) copre: \(p.a ?? "")" } ?? "\(p.a ?? "") viene coperto"
        case .attacca: return "\(v[0]) resta attaccato a: \(v.last ?? "")"
        case .stacca: return "\(c) si stacca" + (p.da.map { " da: \($0)" } ?? "")
        case .allarga: return "\(c) si allarga" + fatto
        case .stringe: return "\(c) si stringe" + fatto
        case .scalda: return "\(c) si scalda" + fatto
        case .raffredda: return "\(c) si raffredda" + fatto
        case .vibra: return "\(c) vibra" + fatto
        case .svanisce: return "\(c) sparisce" + fatto
        case .gira: return "\(c) gira" + (p.a.map { " intorno a: \($0)" } ?? "")
        case .nasce: return "nasce: \(c)" + (p.da.map { ", da: \($0)" } ?? "")
        }
    }
}
