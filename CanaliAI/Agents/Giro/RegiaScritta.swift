import Foundation

/// Le scene scritte dalla persona (CopioneScene) diventano la scena del video cosi' come sono: chi si vede, dove, che cosa cambia, l'etichetta. Nessuna scelta automatica le cambia.
/// Quello che il motore non sa fare diventa la cosa piu' vicina, e `note` lo dice. Il disegnatore, l'occhio che controlla i disegni, il catalogo, le figure insieme e i posti sono quelli di sempre.
struct RegiaScritta: Codable, Hashable, Sendable {
    var copione: CopioneScene, note: [String] = []
}

/// Un cambiamento che si puo' chiedere in una scena: la parola italiana, e l'evento che lo fa vedere sulla cosa intera o su un suo pezzo. L'elenco per chi scrive il prompt nasce da qui.
struct CambioScena: Sendable {
    var intero: String? = nil, parte: String? = nil, azione: SchemaVideo.Azione? = nil
    var dice: String, esempio: String, re: String

    static let tutti: [CambioScena] = [
        .init(intero: "sorvola", parte: "avvicina", dice: "la camera ci gira attorno", esempio: "la camera gli gira attorno", re: #"(?:camera|inquadratura|vista)\s+(?:\w+\s+){0,2}(?:gir\w+|ruot\w+)(?:\s+(?:attorno|intorno))?"#),
        .init(intero: "allontana", parte: "allontana", dice: "la camera si allontana", esempio: "la camera si allontana", re: #"(?:camera|inquadratura)\s+(?:\w+\s+){0,2}allontan\w+|(?:vist[oaie]|visto) da lontano|da lontano|si vede tutt[oa]"#),
        .init(intero: "avvicina", parte: "avvicina", dice: "la camera si avvicina (cosa ferma)", esempio: "la camera si avvicina", re: #"(?:camera|inquadratura)\s+(?:\w+\s+){0,2}(?:avvicin|entra|string)\w*|primo piano|da vicino|zoom\w*|resta ferm[oa]|e' ferm[oa]|sta ferm[oa]|ferm[oa]"#),
        .init(intero: "galleggia", dice: "galleggia", esempio: "galleggia sull'acqua", re: #"galleggi\w+|sta(?:nno)? a galla|a galla|dondol\w+|ondeggi\w+"#),
        .init(intero: "cade", dice: "scende, cade, affonda", esempio: "scende verso il fondo", re: #"scend\w+|cad(?:e|ono|ere|uta|endo)|affond\w+|precipit\w+|s'immerge|si immerg\w+|immerg\w+|va(?:nno)? giu|atterr\w+|si pos(?:a|ano)|si abbass\w+"#),
        .init(intero: "solleva", dice: "sale, risale, si alza", esempio: "risale verso la superficie", re: #"(?:ri)?sal(?:e|gono|ire|endo)|riemerg\w+|emerg\w+|si alz\w+|si sollev\w+|decoll\w+|prend\w+ quota|va(?:nno)? su|vola(?:no)?(?: via)?"#),
        .init(intero: "spinge", parte: "spinge", dice: "viene premuto, schiacciato", esempio: "l'acqua lo preme da ogni lato", re: #"prem(?:e|ono|uto|uta|uti|ute|ere)|schiacci\w+|compress[oaie]|comprim\w+|pression\w+|sping\w+|spint[oaie]?"#),
        .init(intero: "allinea", dice: "si inclina e torna dritto", esempio: "si inclina e si raddrizza", re: #"inclin\w+|raddrizz\w+|(?:in |l')?equilibri\w+|pend\w+ (?:da|di) (?:un )?lato|punta (?:in|verso)"#),
        .init(intero: "scorre", parte: "scorre", dice: "avanza, si muove", esempio: "avanza", re: #"avanz\w+|va(?:nno)? avanti|si muov\w+|si spost\w+|navig\w+|cammin\w+|corr(?:e|ono)|viaggi\w+|scorr\w+|sfrecci\w+|va(?:nno)? via|arriva(?:no)?|torna(?:no)?|scivol\w+|passa(?:no)?"#),
        .init(intero: "orbita", dice: "gira su se stesso", esempio: "gira su se stesso", re: #"gir(?:a|ano|are|ando)|ruot\w+"#),
        .init(intero: "gonfia", dice: "si gonfia, cresce", esempio: "si gonfia", re: #"gonfi\w+|cresc\w+|si allarg\w+|si dilat\w+|si espand\w+|diventa(?:no)? (?:piu )?grand[ei]|lievit\w+"#),
        .init(intero: "stringe", dice: "si restringe", esempio: "si restringe", re: #"si string\w+|restring\w+|rimpicciol\w+|si contra\w+|diventa(?:no)? (?:piu )?piccol\w+|si sgonfi\w+"#),
        .init(intero: "propaga", parte: "propaga", dice: "manda onde (segnale, suono, luce, calore)", esempio: "manda onde sonore", re: #"(?:mand|emett|trasmett|irradi|diffond|lanci|invi)\w*(?:\s+\S+){0,3}\s+(?:ond[ae]|segnal[ei]|suon[oi]|luce|raggi\w*|calore|impuls[oi]|vibrazion[ei])|ond[ae] (?:part|esc|si allarg|si propag)\w+|partono (?:le |delle )?(?:onde|segnali)|propag\w+|fa(?:nno)? luce|suona(?:no)?"#),
        .init(intero: "libera", parte: "libera", dice: "esce qualcosa (aria, bolle, acqua, vapore)", esempio: "escono bolle d'aria", re: #"esc(?:e|ono)|uscend\w+|fuoriesc\w+|sprigion\w+|liber(?:a|ano)|sbuff\w+|sputa(?:no)?|spruzz\w+|perd(?:e|ono)|butta(?:no)? fuori|soffia(?:no)?|espell\w+"#),
        .init(intero: "assorbe", parte: "assorbe", dice: "entra qualcosa, assorbe, riceve", esempio: "entra acqua", re: #"entr(?:a|ano|ando)|assorb\w+|risucchi\w+|aspir\w+|ricev\w+|cattur\w+|raccogli\w+|raccolgono|beve|bevono"#),
        .init(intero: "ricopre", parte: "ricopre", dice: "si copre di qualcosa", esempio: "si copre di ghiaccio", re: #"(?:si )?(?:ri)?copr\w+|(?:ri)?copert[oaie] di|rivest\w+|si deposit\w+|si sporc\w+"#),
        .init(intero: "scalda", parte: "scalda", dice: "si scalda", esempio: "si scalda", re: #"(?:si |ri)?scald\w+|arrovent\w+|bruci\w+|prende fuoco|diventa(?:no)? (?:rovent\w+|cald[oaie]|ross[oaie])"#),
        .init(intero: "raffredda", dice: "si raffredda", esempio: "si raffredda", re: #"raffredd\w+|(?:si )?congel\w+|gel(?:a|ano)|ghiacci(?:a|ano)|diventa(?:no)? (?:gelid\w+|fredd[oaie])"#),
        .init(intero: "forma", dice: "si costruisce, compare un pezzo alla volta", esempio: "si costruisce un pezzo alla volta", re: #"si costru\w+|si form\w+|si compon\w+|si mont\w+|compa(?:re|iono)|appa(?:re|iono)|un pezzo alla volta|prende(?:no)? forma"#),
        .init(parte: "riempie", dice: "si riempie (di acqua, aria, un liquido o un gas detto anche dalla voce)", esempio: "si riempiono d'acqua", re: #"(?:si )?riemp\w+|piena d|si carica(?:no)? d"#),
        .init(parte: "svuota", dice: "si svuota", esempio: "si svuotano", re: #"(?:si )?svuot\w+"#),
        .init(parte: "accende", dice: "si illumina, viene messo in evidenza", esempio: "si illumina", re: #"si illumin\w+|si accend\w+|(?:in|messo in|messa in) evidenza|evidenziat[oaie]|si colora(?:no)?|lampeggi\w+|brill\w+"#),
        .init(azione: .rompe, dice: "si rompe, esplode", esempio: "si rompe", re: #"si romp\w+|si spezz\w+|si spacca(?:no)?|esplod\w+|scoppi\w+|croll\w+|si sbriciol\w+|si frantum\w+"#),
        .init(azione: .divide, dice: "si divide in due", esempio: "si divide in due", re: #"si divid\w+|si separ\w+"#),
        .init(azione: .moltiplica, dice: "si moltiplica", esempio: "si moltiplica", re: #"si moltiplic\w+|si duplic\w+|si riproduc\w+|diventa(?:no)? tant[ie]"#),
        .init(azione: .vibra, dice: "vibra, trema", esempio: "vibra", re: #"vibr\w+|trem(?:a|ano)|si scuot\w+|oscill\w+"#),
        .init(azione: .svanisce, dice: "sparisce, si scioglie", esempio: "sparisce", re: #"spari\w+|scompa\w+|svani\w+|si sciogli\w+|si sciolgono|evapor\w+|si spegn\w+|si spengono"#),
        .init(azione: .blocca, dice: "viene bloccato", esempio: "viene bloccato", re: #"(?:viene|vengono|si|resta) blocca\w*"#),
    ]
    /// Che cosa mettono insieme due o tre cose disegnate nella stessa scena (CoseInsieme.swift).
    static let insieme: [(dice: String, esempio: String)] = [
        ("una sopra l'altra", "la barca porta il blocco"), ("onde da una all'altra", "la barca manda onde al sottomarino"), ("onde che attraversano qualcosa", "le onde partono dalla barca e attraversano il blocco"),
        ("onde che rimbalzano", "le onde partono dalla barca e rimbalzano sul sottomarino"), ("due cose a confronto, una accanto all'altra", "la barca e il sottomarino"),
    ]

    struct Trovato: Hashable { var i: Int, k: Int, parola: String; var cambio: CambioScena { CambioScena.tutti[k] } }
    /// I cambiamenti che un testo dice, nell'ordine in cui li dice. Uno negato non conta: farebbe vedere il contrario.
    static func trova(_ testo: String) -> [Trovato] {
        var t = piega(testo) as NSString, out: [Trovato] = []
        for (k, c) in tutti.enumerated() {
            guard let r = try? NSRegularExpression(pattern: "(?<![\\p{L}])(?:" + c.re + ")(?![\\p{L}])") else { continue }
            for m in r.matches(in: t as String, range: NSRange(location: 0, length: t.length)).reversed() {
                let prima = t.substring(to: m.range.location)
                if prima.range(of: #"\b(?:non|senza|mai)\s+(?:\w+\s+)?$"#, options: .regularExpression) == nil { out.append(.init(i: m.range.location, k: k, parola: t.substring(with: m.range))) }
                // la camera che gira non e' la cosa che gira
                t = t.replacingCharacters(in: m.range, with: String(repeating: "_", count: m.range.length)) as NSString
            }
        }
        return out.sorted { $0.i < $1.i }.reduce(into: []) { a, x in if !a.contains(where: { $0.k == x.k }) { a.append(x) } }
    }
    static func piega(_ s: String) -> String { ScriptParser.fold(s.replacingOccurrences(of: "\u{2019}", with: "'")).lowercased() }

    /// Quando quel pezzo, o la cosa intera, quell'evento non lo sa fare: il piu' vicino, in quest'ordine.
    static let vicini: [String: [String]] = [
        "riempie": ["assorbe", "gonfia", "accende"], "svuota": ["libera", "stringe", "accende"], "scorre": ["propaga", "accende"], "spinge": ["stringe", "accende"], "accende": ["sorvola", "avvicina"], "orbita": ["scorre", "accende"], "cade": ["scorre", "accende"], "solleva": ["scorre", "accende"],
        "gonfia": ["riempie", "accende"], "stringe": ["svuota", "accende"], "raffredda": ["ricopre", "accende"], "scalda": ["accende"], "forma": ["accende"], "galleggia": ["accende"], "allinea": ["accende"], "propaga": ["accende"], "libera": ["propaga", "accende"], "assorbe": ["accende"], "ricopre": ["accende"],
    ]
    static func vicino(_ e: String, fra E: [String]) -> String? { E.contains(e) ? e : vicini[e]?.first { E.contains($0) } }
    static func dice(evento e: String) -> String { ["accende": "si illumina", "avvicina": "la camera si avvicina", "sorvola": "la camera ci gira attorno", "allontana": "la camera si allontana", "cade": "scende", "solleva": "sale", "galleggia": "galleggia", "spinge": "viene premuto", "orbita": "gira su se stesso", "allinea": "si inclina e torna dritto", "scalda": "si scalda", "raffredda": "si raffredda", "forma": "si costruisce", "assorbe": "entra qualcosa", "libera": "esce qualcosa", "propaga": "manda onde", "scorre": "avanza", "ricopre": "si copre", "gonfia": "si gonfia", "stringe": "si restringe", "riempie": "si riempie", "svuota": "si svuota"][e] ?? e }
}

extension Giro.Lavoro {
    /// Le scene le ha scritte la persona: la scelta automatica e l'AI che riguarda le figure non le cambiano.
    var scritta: Bool { regia != nil }
}

extension Giro {
    /// Una cosa da far vedere, e i pezzi che le scene nominano.
    struct Attore: Sendable { var cosa: CopioneScene.Cosa, aperta = false, frasi: [String] = [] }
    /// Chi si vede in una frase: l'attore, il suo pezzo, se e' aperto.
    struct Presenza: Hashable, Sendable { var chi: Int, pezzo: String?, aperta = false }

    static let aperto = #"\b(?:tagliat[oaie]|spaccat[oaie]|a meta|in sezione|sezionat[oaie]|apert[oaie] in due|visto (?:da )?dentro|vista (?:da )?dentro|all'interno|dentro il(?! (?:corpo|mare|cielo|bosco|fiume|lago))|dentro la(?! (?:cellula|vena|stanza|cucina|materia|terra))|dentro lo(?! spazio)|dentro l'(?!acqua|arteria|officina|oceano)|si vede (?:il )?dentro|spaccato)\b"#
    private static let legami = #"\s*(?:,|;|\s(?:e|ed|con|sopra|sotto|accanto a|vicino a|contro|sul|sullo|sulla|sull'|insieme a|davanti a|dentro)\s)\s*(?:(?:il|lo|la|i|gli|le|un|uno|una|ai|al|alla|allo)\s+|l'|un'|all')?"#
    /// Parole di chi riprende, non cose: "Primo piano del motore" fa vedere il motore.
    private static let ripresa = #"^\s*(?:(?:il |un |una |la |l')?(?:prim[oi]ssimo piano|primo piano|piano ravvicinato|inquadratura|ripresa|vista|visione|veduta|panoramica|dettaglio|particolare|immagine|ingrandimento|zoom|close-?up|disegno|animazione)(?: (?:ravvicinat|dall'alt|lent|larg|aere|frontal|lateral|stilizzat|interna|esterna)\w*)*)\s+(?:su |sul|sullo|sulla|sull'|sui|sugli|sulle|di |del|dello|della|dell'|dei|degli|delle|d')\s*"#
    /// Il nome della cosa finisce dove comincia quello che fa: "una ruota gira su se stessa" -> una ruota.
    static func soloNome(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: ripresa, with: "", options: [.regularExpression, .caseInsensitive])
        let p = CambioScena.piega(t)
        // dopo il nome: "ruota" da sola e' una cosa, non un verbo
        if p.count == t.count, let k = capo(t), let n = p.range(of: k), case let da = p.distance(from: p.startIndex, to: n.upperBound), let i = CambioScena.trova(String(t.dropFirst(da))).map(\.i).min() {
            let prima = String(t.prefix(da + i)).replacingOccurrences(of: #"(?i)[\s,]+(?:che|si|ci|lo|la|gli|le|e|viene|vengono|sta|stanno|non|lentamente|piano)?\s*$"#, with: "", options: .regularExpression).replacingOccurrences(of: #"(?i)\s+che$"#, with: "", options: .regularExpression)
            if capo(prima) != nil { t = prima }
        }
        return t
    }
    private static func capo(_ s: String) -> String? { ScriptParser.content(s).first.map { ScriptParser.fold($0) } }
    private static func nomina(_ t: String, _ nome: String) -> Int? {
        guard let c = capo(nome) else { return nil }
        return ScriptParser.words(t).firstIndex { Catalogo.nomina(c, ScriptParser.fold($0)) }
    }

    /// Chi c'e' nelle scene: prima il protagonista, poi le altre cose, nell'ordine in cui compaiono. E, per ogni frase, chi si vede.
    func attori(_ c: CopioneScene) -> (A: [Attore], P: [[Presenza]], note: [String]) {
        var A: [Attore] = ([c.protagonista].compactMap { $0 } + c.altre).map { .init(cosa: $0) }, note: [String] = []
        /// "le casse di zavorra del sottomarino" -> le casse di zavorra, di lui.
        func leggi(_ grezzo: String, nuova: Bool) -> Presenza? {
            var t = CopioneScene.nuda(Self.soloNome(grezzo)), padrone: Int?
            let aperta = CambioScena.piega(t).range(of: Self.aperto, options: .regularExpression) != nil
            for i in A.indices { if let k = Self.capo(A[i].cosa.nome), let r = CambioScena.piega(t).range(of: #"\s+(?:di|del|dello|della|dell'|dei|degli|delle)\s*(?:il |la )?\#(NSRegularExpression.escapedPattern(for: String(k.dropLast())))\w*.*$"#, options: .regularExpression), t.count == CambioScena.piega(t).count { padrone = i; t = String(t.prefix(CambioScena.piega(t).distance(from: CambioScena.piega(t).startIndex, to: r.lowerBound))); break } }
            guard let k = Self.capo(t) else { return nil }
            if padrone == nil, let i = A.indices.first(where: { Self.capo(A[$0].cosa.nome).map { Catalogo.nomina($0, k) } == true }) { return .init(chi: i, pezzo: nil, aperta: aperta) }
            for i in A.indices where padrone == nil || padrone == i { if let p = A[i].cosa.pezzi.first(where: { Self.capo($0).map { Catalogo.nomina($0, k) } == true }) { return .init(chi: i, pezzo: p, aperta: aperta) } }
            let nome = CopioneScene.cosa(t)
            if let i = padrone, let n = nome?.nome { if (3...30).contains(n.count) { A[i].cosa.pezzi.append(n) }; return .init(chi: i, pezzo: n, aperta: aperta) }
            guard nuova, let n = nome, !Self.senzaForma(n.nome), !Self.astratta(k), Self.postoDetto(n.nome) == nil || !["mare", "cielo", "fondale", "spazio", "strada", "prato", "stanza", "cucina", "deserto", "bosco", "foresta", "oceano", "laboratorio"].contains(k), !["camera", "inquadratura", "stesso", "stessa", "protagonista", "scena", "superficie", "fondo"].contains(k) else { return nil }
            if c.protagonista != nil { note.append("\(n.nome): non e' ne' il protagonista ne' fra le altre cose, lo disegno da solo. Se e' un suo pezzo scrivilo nella riga Pezzi") }
            A.append(.init(cosa: n)); return .init(chi: A.count - 1, pezzo: nil, aperta: aperta)
        }
        var P: [[Presenza]] = []
        for f in c.frasi {
            var qui: [Presenza] = []
            func metti(_ p: Presenza?) { if let p, !qui.contains(where: { $0.chi == p.chi && ($0.pezzo == p.pezzo || p.pezzo == nil) }) { if let i = qui.firstIndex(where: { $0.chi == p.chi }) { qui[i].pezzo = qui[i].pezzo ?? p.pezzo; qui[i].aperta = qui[i].aperta || p.aperta } else { qui.append(p) } } }
            // "le onde partono dalla barca e attraversano il blocco": un'azione fra cose che conosco, non un elenco di cose da disegnare
            let azione = CambioScena.piega(f.cosa).range(of: #"\b(?:ond[ae]|segnal[ei]|raggi\w*|port(?:a|ano)|mand(?:a|ano)|part(?:e|ono)|attravers(?:a|ano)|rimbalz(?:a|ano)|trasport(?:a|ano)|tir(?:a|ano)|sping(?:e|ono)|colpisc(?:e|ono)|sta(?:nno)? (?:sopra|sotto|accanto|vicino))\b"#, options: .regularExpression) != nil
            let note1 = azione ? A.enumerated().compactMap { i, a in Self.nomina(f.cosa, a.cosa.nome).map { (i, $0) } }.sorted { $0.1 < $1.1 } : []
            if !note1.isEmpty { for (i, _) in note1.prefix(3) { metti(.init(chi: i, pezzo: nil)) } }
            else if !f.cosa.isEmpty {
                let pezzi = (" " + f.cosa).replacingOccurrences(of: Self.legami, with: "\u{1}", options: [.regularExpression, .caseInsensitive]).split(separator: "\u{1}").map(String.init)
                for (i, p) in pezzi.enumerated() where qui.count < 3 { metti(leggi(p, nuova: i == 0 || f.cosa.range(of: "(?:di|del|della|dell')\\s*\(NSRegularExpression.escapedPattern(for: p))", options: .regularExpression) == nil))
                    if i > 0, qui.count < i + 1, Self.capo(p) != nil, Self.postoScritto(p) == nil { note.append("frase \(P.count + 1): \"\(p.trimmingCharacters(in: .whitespaces))\" non lo so disegnare, si vede il resto") } }
            }
            let testo = [f.libero, f.cambia].filter { !$0.isEmpty }.joined(separator: ", ")
            // le cose gia' conosciute che il resto della scena nomina, nell'ordine in cui le dice
            for (i, _) in A.enumerated().compactMap({ i, a in Self.nomina(testo, a.cosa.nome).map { (i, $0) } }).sorted(by: { $0.1 < $1.1 }) where qui.count < 3 { metti(.init(chi: i, pezzo: nil)) }
            for i in A.indices where qui.isEmpty || qui.contains(where: { $0.chi == i && $0.pezzo == nil }) { if let p = A[i].cosa.pezzi.first(where: { Self.nomina(testo, $0) != nil }) { metti(.init(chi: i, pezzo: p)); break } }
            // senza "cosa:" il primo nome della scena e' quello che si vede
            if qui.isEmpty, !f.libero.isEmpty { metti(leggi(f.libero.components(separatedBy: CharacterSet(charactersIn: ",;.")).first ?? "", nuova: true)) }
            if CambioScena.piega(f.cosa + " " + testo).range(of: Self.aperto, options: .regularExpression) != nil, !qui.isEmpty { qui[0].aperta = true }
            if qui.isEmpty { qui = P.last?.first.map { [.init(chi: $0.chi, pezzo: nil)] } ?? (A.isEmpty ? [] : [.init(chi: 0, pezzo: nil)]) }
            for p in qui { A[p.chi].frasi.append(f.voce); A[p.chi].aperta = A[p.chi].aperta || p.aperta }
            P.append(qui)
        }
        // al massimo sei figure in un video: di troppo sono quelle che si vedono meno
        if A.count > SoggettoCreato.maxFigure {
            let tolte = A.indices.dropFirst(c.protagonista == nil ? 0 : 1).sorted { (A[$0].frasi.count, -$0) < (A[$1].frasi.count, -$1) }.prefix(A.count - SoggettoCreato.maxFigure)
            note.append("troppe cose da disegnare: in un video ne stanno \(SoggettoCreato.maxFigure). Senza figura: \(tolte.sorted().map { A[$0].cosa.nome }.joined(separator: ", "))")
            for j in P.indices { P[j].removeAll { tolte.contains($0.chi) } }
            for i in tolte { A[i].frasi = [] }
        }
        return (A, P, note)
    }

    // MARK: atti e posti

    /// Le frasi nello stesso posto stanno insieme: atti da una a tre frasi, da tre a nove.
    static func attiScritti(_ dove: [String]) -> [Int] {
        var G: [(d: String, n: Int)] = []
        for d in dove { if let u = G.last, u.d == d { G[G.count - 1].n += 1 } else { G.append((d, 1)) } }
        func quanti(_ n: Int) -> Int { (n + 2) / 3 }
        // troppi cambi di posto: i piu' corti si uniscono a quello prima
        while G.reduce(0, { $0 + quanti($1.n) }) > ControlloScena.atti.upperBound, G.count > 1 { let i = G.indices.dropFirst().min { G[$0].n < G[$1].n }!; G[i - 1].n += G[i].n; G.remove(at: i) }
        var out = G.flatMap { g -> [Int] in let q = quanti(g.n); return (0..<q).map { g.n / q + ($0 < g.n % q ? 1 : 0) } }
        while out.count < ControlloScena.atti.lowerBound, let i = out.indices.filter({ out[$0] > 1 }).max(by: { out[$0] < out[$1] }) { let n = out[i]; out[i] = (n + 1) / 2; out.insert(n / 2, at: i + 1) }
        return out
    }
    /// "in fondo al mare", "sul mare", "in cucina": il posto del motore. nil = non lo riconosco.
    static func postoScritto(_ dove: String) -> Posto? {
        let t = CambioScena.piega(dove)
        func c(_ r: String) -> Bool { t.range(of: "\\b(?:" + r + ")\\b", options: .regularExpression) != nil }
        let ora: Posto.Ora = c("notte|notturn[oa]|buio") ? .notte : c("tramonto|sera|alba") ? .tramonto : .giorno
        func p(_ t: Posto.Tipo, _ m: Posto.Materia? = nil) -> Posto { .init(t, ora, m, dice: String(CopioneScene.nuda(dove).prefix(90)), inglese: t == .sottacqua && !c("fond\\w*|abiss[oi]|corall\\w*|scogli\\w*|sabbia|barriera") ? Fondali.acquaAperta : Posto.nomeInglese(t, Posto.materia(t, m))) }
        if c("sott'? ?acqua|sottacqua|sotto (?:il mare|l'acqua|la superficie)|sotto il livello|fondo(?: del mare| al mare| dell'oceano)?|fondale|fondali|abiss[oi]|profondita|immers[oaie]|subacque[oa]") { var q = p(.sottacqua); if q.inglese == Fondali.acquaAperta { q.materia = .nessuna /* in mare aperto non c'e' niente per terra: il motore non mette il fondale */ }; return q }
        if c("(?:sul|in|al|nel) (?:mare|oceano|lago|fiume)|mare|oceano|lago|fiume|superficie|a galla|sull'acqua|porto") { return p(.acqua) }
        if c("officina|garage|fabbrica|capannone|cantiere navale|sala macchine") { return p(.stanza, .asfalto) }
        if c("dentro (?:il|la|lo|l') ?(?:corpo|cuore|cellula|sangue|vena|materia)|corpo umano") { return p(.dentro) }
        if c("spazio|orbita|universo") { return p(.spazio) }
        if c("cielo|in volo|in aria|nuvole|in alto") { return p(.cielo) }
        if c("cucina|bagno|laboratorio|ospedale") { return p(.stanza, .piastrelle) }
        if c("casa|stanza|camera|salotto|soggiorno|ufficio|scuola|interno|studio|museo|negozio|salone|biblioteca") { return p(.stanza, .legno) }
        if let q = Self.postoDetto(dove, ora: ora)?.posto { return p(q.tipo, q.materia) }
        if c("fuori|all'aperto|campagna|campo|parco|collina") { return p(.terra, .erba) }
        return nil
    }
    static let traduciPostiSystem = "You translate short descriptions of places for a landscape painter. Answer only with the numbered lines."
    static func traduciPostiPrompt(_ D: [String]) -> String { "Translate each place from Italian to English as a noun phrase of 2 to 8 words: only the scenery, no \"on\", \"in\", \"at\" at the start (for example \"calm open sea\", \"sandy seabed with rocks\", \"home kitchen\"):\n" + D.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: "\n") }

    // MARK: la scena

    /// Il video intero dalle scene scritte. `figura`: chi disegna e chi guarda i disegni; nil = qui non si disegna, restano i soggetti pronti. Lancia solo se non c'e' niente da far vedere, o se il lavoro e' stato fermato.
    func daScene(_ c: CopioneScene, id: String, seme: Int, figura: FiguraGenerata?, salva: @Sendable (Lavoro) async throws -> Void = { _ in }) async throws -> Lavoro {
        let titolo = c.argomento.isEmpty ? c.frasi.first?.voce ?? "" : c.argomento
        guard var F = figura else { return try await daScene(c, id: id, seme: seme, figure: nil, salva: salva) }
        // cosi' com'e' descritta: niente vista scelta dalle immagini libere
        F.riferimenti = nil
        return try await daScene(c, id: id, seme: seme, figure: { [F] R, aperta, seme in
            var F = F; F.coppie = aperta; F.vedere = aperta ? ["tagliato a meta"] : []
            return try await F.crea(R, domanda: titolo, seme: seme)
        }, salva: salva)
    }
    /// `figure`: le cose da disegnare -> i disegni riusciti. `aperta`: la prima si vuole anche tagliata a meta'.
    func daScene(_ c: CopioneScene, id: String, seme: Int, figure disegna: ((_ cose: [FiguraGenerata.Richiesta], _ aperta: Bool, _ seme: UInt64) async throws -> [String: SoggettoCreato])?, salva: @Sendable (Lavoro) async throws -> Void = { _ in }) async throws -> Lavoro {
        let titolo = c.argomento.isEmpty ? String((c.frasi.first?.voce ?? "").prefix(80)) : c.argomento
        var (A, P, note) = attori(c)
        // la voce divisa in frasi da schermo: i pezzi di una frase lunga tengono la sua scena
        var R: [(testo: String, k: Int, n: Int, di: Int)] = []
        for (k, f) in c.frasi.enumerated() { let S = TestoTuo.spezza(f.voce, R.count); for (n, t) in S.enumerated() { R.append((t, k, n, S.count)) } }
        guard R.count >= 3 else { throw ErroreGiro.nonRiuscito("Le frasi sono troppo poche per un video: ne servono almeno tre.") }
        guard R.count <= ControlloScena.frasi else { throw ErroreGiro.nonRiuscito("Le frasi sono troppe: \(R.count), e in un video ne stanno \(ControlloScena.frasi). Dividilo in due.") }
        var l = TestoTuo.lavoro(id: id, seme: seme, domanda: titolo, frasi: R.map(\.testo))
        l.tuo = true; l.mie = R.indices.map { "F\($0 + 1)" }

        // --- le figure
        let vuoti = Set(catalogo.pronti.filter { n in catalogo.costruttori[n]?.parametri.values.contains { $0.obbligatorio } == false })
        func delMotore(_ a: Attore) -> String? {
            guard !a.cosa.descritta, a.cosa.pezzi.isEmpty, let k = Self.capo(a.cosa.nome) else { return nil }
            return catalogo.adatti(a.cosa.nome).first { n in vuoti.contains(n) && catalogo.costruttori[n]?.parole.contains { Catalogo.nomina(ScriptParser.fold($0), k) } == true }
        }
        var chi: [Int: Scena.Soggetto] = [:], figure: [Int: SoggettoCreato] = [:]
        for (i, a) in A.enumerated() where !a.frasi.isEmpty { if let n = delMotore(a) { chi[i] = .init(costruttore: n, parametri: [:]) } }
        let daFare = A.indices.filter { !A[$0].frasi.isEmpty && chi[$0] == nil }
        if let disegna, !daFare.isEmpty {
            let prima = daFare.first(where: { A[$0].aperta }) ?? daFare[0], ordine = [prima] + daFare.filter { $0 != prima }
            let tutte = try await disegna(ordine.map { .init(cosa: A[$0].cosa.nome, frasi: Array(A[$0].frasi.prefix(3)), scritta: A[$0].cosa) }, A[prima].aperta, UInt64(abs(seme)))
            var creati: [String: SoggettoCreato] = [:]
            for i in ordine {
                guard let fatto = tutte[A[i].cosa.nome] else { continue }
                // un pezzo da riempire o svuotare che nel disegno non si vede sta dentro: la pagina lo mostra in trasparenza
                let versa = c.frasi.indices.filter { k in P[k].contains { $0.chi == i && $0.pezzo != nil } && CambioScena.trova(c.frasi[k].cambia + ", " + c.frasi[k].libero).contains { ["riempie", "svuota"].contains($0.cambio.parte ?? "") } }.compactMap { k in P[k].first { $0.chi == i }?.pezzo }
                let x = fatto.conInterni(A[i].cosa.pezzi.filter { p in (Scala.cavo(Scultura.id(p)) || versa.contains(p)) && !fatto.parti.contains { ($0.parole + [$0.id.replacingOccurrences(of: "_", with: " ")]).contains { w in Self.capo(p).map { k in Self.capo(w).map { Catalogo.nomina($0, k) } == true } == true } } })
                figure[i] = x; chi[i] = .init(costruttore: x.chiave, parametri: [:]); creati[x.chiave] = x
                if let d = tutte[A[i].cosa.nome + SoggettoCreato.nomeDentro] { creati[d.chiave] = d } else if A[i].aperta { note.append("\(A[i].cosa.nome): il disegno aperto non e' venuto, uso quello intero" + (i == prima ? "" : " (in un video se ne apre uno solo)")) }
            }
            l.creati = creati.isEmpty ? nil : creati
            try await salva(l)
        }
        let g = con(catalogo.con(l.creati)), cat = g.catalogo, comp = Compilatore(cat, controllo: g.controllo, comeScritto: true)
        // chi non e' venuto: nelle sue frasi si vede il protagonista, o chi c'e'
        guard let sempre = chi[0] != nil ? 0 : P.flatMap({ $0.map(\.chi) }).first(where: { chi[$0] != nil }) else { throw ErroreGiro.nonSo("Non sono riuscito a disegnare niente di quello che hai scritto: \(A.map(\.cosa.nome).joined(separator: ", ")).") }
        let mancanti = A.indices.filter { !A[$0].frasi.isEmpty && chi[$0] == nil }
        func simile(_ i: Int) -> String? { catalogo.oggetti?.quale(A[i].cosa.nome, fra: A.map(\.cosa.nome)) }
        for i in mancanti { note.append("\(A[i].cosa.nome): il disegno non e' venuto" + (simile(i) != nil ? ", uso un oggetto pronto simile" : ", al suo posto si vede \(SoggettoCreato.conArticolo(A[sempre].cosa.nome))")) }

        var sogg: [String: Scena.Soggetto] = [:], nomi: [Int: String] = [:]
        for (i, s) in chi.sorted(by: { $0.key < $1.key }) { /* il motore riconosce una figura disegnata dal nome "creato_...": senza, niente bolle, niente serbatoi e niente mare */ var n = s.costruttore.hasPrefix("creato_") ? s.costruttore : String(Scultura.id(A[i].cosa.nome).prefix(24)); if n.isEmpty || sogg[n] != nil { n = "cosa\(i)" }; nomi[i] = n; sogg[n] = s }
        func aperto(_ i: Int) -> (String, SoggettoCreato)? { SoggettoCreato.chiaveDentro(A[i].cosa.nome).flatMap { l.creati?[$0] }.map { ($0.chiave, $0) } }
        for i in chi.keys { if let (n, x) = aperto(i) { sogg[n] = .init(costruttore: x.chiave, parametri: [:]) } }

        // --- le immagini di ogni frase
        var tutte: [[RigaCopione.Immagine]] = [], etichette: [Int: String] = [:], ancore: [Int: String] = [:], schemi: [Int: (passi: [LettoreSchema.Proposta], chi: [Int])] = [:], semplici: [String: String] = [:], giro = 0
        func nota(_ j: Int, _ t: String) { let x = "frase \(R[j].k + 1): " + t; if !note.contains(x) { note.append(x) }; semplici["F\(j + 1)"] = semplici["F\(j + 1)"] ?? t }
        func perSchermo(_ s: String, _ n: Int) -> String { let t = s.trimmingCharacters(in: .whitespaces); return t.count <= n ? t : String(t.prefix(n - 1)).trimmingCharacters(in: .whitespaces) + "…" }
        for (j, r) in R.enumerated() {
            let f = c.frasi[r.k], scritto = [f.cambia, f.libero].filter { !$0.isEmpty }.joined(separator: ", "), W = ControlloScena.taglia(r.testo)
            var qui = P[r.k].isEmpty ? [Presenza(chi: sempre, pezzo: nil)] : P[r.k]
            let lunga = TempiScena.stima([r.testo]) - 1.1 > Compilatore.fermaAlMassimo + 0.6
            // la parola della voce su cui parte l'immagine: quella che dice il cambiamento, poi il nome della cosa, poi la piu' forte. Scritta una volta sola nella frase.
            // se il cambiamento e' uno solo comincia subito: a meta' frase si deve gia' vedere, anche quando la voce lo dice in fondo
            func parola(_ x: CambioScena.Trovato?, _ N: [String], _ tutto: Range<Int>) -> String {
                let presto = tutto.lowerBound..<max(tutto.lowerBound + 1, min(tutto.upperBound, tutto.lowerBound + max(3, (tutto.count + 2) / 3)))
                let dove = tutto.count == W.count && presto.contains { i in ParolaForte.buona(W[i]) && W.filter { ControlloScena.norma($0) == ControlloScena.norma(W[i]) }.count == 1 } ? presto : tutto
                let n = W.map(ControlloScena.norma), buone = dove.filter { i in ParolaForte.buona(W[i]) && n.filter { $0 == n[i] }.count == 1 }
                func pulita(_ i: Int) -> String { W[i].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")) }
                if let x, let i = buone.first(where: { i in ScriptParser.words(x.parola).contains { p in p.count > 3 && ScriptParser.sameWord(p, ScriptParser.fold(n[i])) } || CambioScena.trova(W[i]).contains { $0.k == x.k } }) { return pulita(i) }
                if let i = buone.first(where: { i in N.contains { Catalogo.nomina($0, ScriptParser.fold(n[i])) } }) { return pulita(i) }
                return ParolaForte.scegli(buone.map { W[$0] }.joined(separator: " ")) ?? buone.first.map(pulita) ?? ParolaForte.scegli(r.testo) ?? pulita(dove.lowerBound)
            }
            // --- due o tre cose nella stessa scena
            if qui.count > 1, r.n == 0 {
                let scena = f.cosa.isEmpty ? scritto : f.cambia.isEmpty ? f.cosa : A.indices.contains(where: { i in qui.contains { $0.chi == i } && Self.nomina(f.cambia, A[i].cosa.nome) != nil }) ? f.cambia : f.cosa + " " + f.cambia
                let S = scena.prefix(1).uppercased() + scena.dropFirst() + "."
                func corpo(_ n: LettoreSchema.Nome, _ : [String]) -> String? { qui.first { p in Self.capo(A[p.chi].cosa.nome).map { Catalogo.nomina($0, ScriptParser.fold(n.testa)) } == true }.map { A[$0.chi].cosa.nome } }
                func pulito(_ q: LettoreSchema.Proposta) -> LettoreSchema.Proposta? {
                    var q = q; let L = LettoreSchema(S), N = Self.cose(L)
                    q.passo.chiama(Dictionary(N.compactMap { n in corpo(n, []).map { (n.testo, String($0.prefix(SchemaVideo.lettere))) } }) { a, _ in a })
                    q.parola = parola(nil, qui.compactMap { Self.capo(A[$0.chi].cosa.nome) }, W.indices)
                    return Set(q.passo.nomi.filter { q.passo.azione != .fa || $0 != q.passo.cosa }).isSubset(of: Set(qui.map { String(A[$0.chi].cosa.nome.prefix(SchemaVideo.lettere)) })) && SchemaVideo.completo(q.passo) ? q : nil
                }
                let insieme = SchemaVideo.Passo(id: "p1", azione: .mostra, voci: qui.map { String(A[$0.chi].cosa.nome.prefix(SchemaVideo.lettere)) })
                let letto = Self.insieme(S, corpo: corpo).flatMap(pulito)
                schemi[j] = ([letto, .init(passo: insieme, parola: parola(nil, qui.compactMap { Self.capo(A[$0.chi].cosa.nome) }, W.indices), punti: 1, dove: 0)].compactMap { $0 }, qui.map(\.chi))
                if letto == nil || letto?.passo.azione == .mostra, !f.cambia.isEmpty, let x = CambioScena.trova(f.cambia).first, !["avvicina", "allontana", "sorvola"].contains(x.cambio.intero ?? "") { nota(j, "\"\(perSchermo(f.cambia, 50))\" con piu' cose insieme non lo so fare: si vedono tutte, una accanto all'altra") }
            }
            if chi[qui[0].chi] == nil {
                if simile(qui[0].chi) != nil, schemi[j] == nil { let n = String(A[qui[0].chi].cosa.nome.prefix(SchemaVideo.lettere)); schemi[j] = ([.init(passo: .init(id: "p1", azione: .mostra, voci: [n]), parola: parola(nil, [Self.capo(n) ?? n], W.indices), punti: 1, dove: 0)], [qui[0].chi]) } else if schemi[j] == nil { semplici["F\(j + 1)"] = "il disegno di \(A[qui[0].chi].cosa.nome) non e' venuto" }
                qui = [qui.first { chi[$0.chi] != nil } ?? .init(chi: sempre, pezzo: nil)]
            }
            let q = qui[0], att = A[q.chi], nomeAttore = Self.capo(att.cosa.nome) ?? ""
            var sog = nomi[q.chi]!, corpo = cat.creati?[chi[q.chi]!.costruttore]
            // il pezzo chiesto, dove c'e': nel disegno aperto se la scena lo apre, o se sta dentro
            func trovaParte(_ x: SoggettoCreato?, _ p: String) -> String? { let k = Self.capo(p) ?? p; return x?.parti.first { ($0.parole + [$0.id.replacingOccurrences(of: "_", with: " ")]).contains { Self.capo($0).map { Catalogo.nomina($0, k) } == true } }?.id }
            if let (n, d) = aperto(q.chi), q.aperta || q.pezzo.map({ p in trovaParte(d, p) != nil && (trovaParte(corpo, p).map { corpo?.interna($0) == true } ?? true) }) == true { sog = n; corpo = d }
            var parte = "insieme", cartello: String? = nil
            if let p = q.pezzo {
                if let c = corpo, let id = trovaParte(c, p) { parte = id; cartello = Self.cartellino(p).map { c.interna(id) ? "dentro: " + $0 : $0 } }
                else if corpo == nil, let s = sogg[sog], let id = cat.parti(s).first(where: { x in Self.capo(p).map { k in ([x.replacingOccurrences(of: "_", with: " ")] + (cat.parte(s, x)?.parole ?? [])).contains { Self.capo($0).map { Catalogo.nomina($0, k) } == true } } == true }) { parte = id; cartello = Self.cartellino(p) }
                else { nota(j, "\(p): nel disegno non l'ho trovato, si vede tutta la figura e il nome non lo scrivo per non indicare un altro punto") }
            }
            func eventi(_ p: String) -> [String] { sogg[sog].flatMap { cat.parte($0, p) }.map { q in q.eventi.filter { !$0.value.values.contains { $0.obbligatorio } }.keys.sorted() } ?? [] }
            if eventi(parte).isEmpty { parte = eventi("insieme").isEmpty ? cat.parti(sogg[sog]!).sorted().first { !eventi($0).isEmpty } ?? "insieme" : "insieme" }
            // --- che cosa cambia: quello che la scena dice; senza "cambia" quello che la voce dice di lei
            var X = CambioScena.trova(scritto)
            if X.isEmpty, f.cambia.isEmpty, !f.haScena || Self.nomina(r.testo, att.cosa.nome) != nil || q.pezzo.map({ Self.nomina(r.testo, $0) != nil }) == true { X = CambioScena.trova(r.testo).filter { $0.cambio.azione == nil && $0.cambio.intero != "avvicina" && $0.cambio.intero != "allontana" } }
            if r.di > 1 { X = r.n < X.count ? [X[r.n]] : [] }
            var mie: [(p: String, e: String, x: CambioScena.Trovato?)] = []
            for x in X.prefix(lunga && r.di == 1 ? 2 : 1) {
                let k = x.cambio
                if let a = k.azione {
                    guard schemi[j] == nil else { continue }
                    let n = String(att.cosa.nome.prefix(SchemaVideo.lettere)), p = SchemaVideo.Passo(id: "p1", azione: a, cosa: a == .rompe ? nil : n, voci: a == .rompe ? [n] : nil)
                    schemi[j] = ([.init(passo: p, parola: parola(x, [nomeAttore], W.indices), punti: 5, dove: 0)], [q.chi]); continue
                }
                // sul pezzo se il pezzo lo sa fare, se no su tutta la cosa; poi il cambiamento piu' vicino
                let voluto = (parte == "insieme" ? k.intero ?? k.parte : k.parte ?? k.intero)!
                func dentro() -> String? { ["riempie", "svuota"].contains(voluto) ? corpo?.parti.first { corpo?.interna($0.id) == true }?.id : nil }
                // un serbatoio chiuso si vede in trasparenza: basta guardarlo, la luce da sola li' non si nota e il Riparatore la toglieva
                if voluto == "accende", corpo?.interna(parte) == true, Scala.cavo(parte), eventi(parte).contains("avvicina") { mie.append((parte, "avvicina", x)) }
                else if eventi(parte).contains(voluto) { mie.append((parte, voluto, x)) }
                else if parte == "insieme", let p = dentro(), eventi(p).contains(voluto) { mie.append((p, voluto, x)); cartello = cartello ?? corpo?.parti.first { $0.id == p }.flatMap { Self.cartellino($0.dice) }.map { "dentro: " + $0 } }
                else if let e = CambioScena.vicino(voluto, fra: eventi(parte)) ?? (eventi(parte).contains("avvicina") ? "avvicina" : nil) { mie.append((parte, e, x)); nota(j, "\(q.pezzo ?? att.cosa.nome): \"\(perSchermo(x.parola, 40))\" qui non lo so fare, uso \"\(CambioScena.dice(evento: e))\"") }
            }
            if X.isEmpty, !f.cambia.isEmpty, r.n == 0, schemi[j] == nil { nota(j, "\"\(perSchermo(f.cambia, 60))\" non lo so fare: la camera si avvicina") }
            let giraAttorno = eventi(parte).filter { ["avvicina", "sorvola", "allontana"].contains($0) }
            if mie.isEmpty { giro += 1; mie = [(parte, parte != "insieme" && corpo?.interna(parte) != true && eventi(parte).contains("accende") && r.n == 0 ? "accende" : ["avvicina", "sorvola", "avvicina", "allontana"].map { $0 }[giro % 4], nil)]; if !eventi(parte).contains(mie[0].e) { mie[0].e = giraAttorno.first ?? eventi(parte).first ?? "avvicina" } }
            // una frase lunga non resta ferma: la stessa cosa da un'altra distanza, senza dire niente di piu'
            if mie.count == 1, lunga, let e = giraAttorno.first(where: { $0 != mie[0].e }) { mie.append((mie[0].p, e, nil)) }
            let meta = W.count / 2
            tutte.append(mie.enumerated().map { n, m in
                giro += 1
                let s = m.p == "insieme" ? att.cosa.nome : q.pezzo ?? m.p
                let dove = mie.count == 1 ? W.indices : n == 0 ? 0..<max(1, meta - 2) : min(W.count - 1, meta + 2)..<W.count
                let piani = sogg[sog].flatMap { cat.costruttori[$0.costruttore]?.piani } ?? []
                let piano = [m.p == "insieme" ? (m.e == "avvicina" && (giro % 2 == 0 || n > 0) ? "medio" : "intero") : n > 0 || ["scorre", "accende", "avvicina"].contains(m.e) ? "macro" : "medio", "medio", "intero"].first { piani.contains($0) } ?? piani.first ?? "medio"
                let mossa = ["riempie", "svuota", "cade", "solleva", "galleggia"].contains(m.e) ? "ferma" : m.e == "scorre" || m.e == "sorvola" ? "scorre" : m.e == "allontana" ? "esce" : "entra"
                return .init(parola: parola(m.x, [q.pezzo.flatMap(Self.capo), nomeAttore].compactMap { $0 }, dove), parte: sog + "." + m.p, evento: m.e, argomenti: [:], prima: String("prima: \(s)".prefix(80)), dopo: String("\(s): \(m.x?.parola ?? CambioScena.dice(evento: m.e))".prefix(80)), vista: [piano, ["tre_quarti", "davanti", "fianco"][giro % 3], mossa])
            })
            // l'etichetta scritta dalla persona, o il nome del pezzo
            if r.n == 0 {
                // l'etichetta che nomina un pezzo va su quel pezzo, o non va
                if let p = att.cosa.pezzi.first(where: { Self.nomina(f.etichetta, $0) != nil }), !(parte != "insieme" && q.pezzo.map { Self.capo($0) == Self.capo(p) } == true) {
                    if let c = corpo, let id = trovaParte(c, p) { ancore[j] = sog + "." + id; etichette[j] = Self.cartellino(f.etichetta) ?? Self.cartellino(p) }
                    else { nota(j, "l'etichetta \"\(perSchermo(f.etichetta, 30))\" non la metto: nel disegno quel pezzo non l'ho trovato, e indicherebbe un altro punto") }
                } else if !f.etichetta.isEmpty {
                    if let t = Self.cartellino(f.etichetta) { etichette[j] = t } else if f.etichetta.contains(where: \.isNumber) { nota(j, "l'etichetta \"\(perSchermo(f.etichetta, 30))\" ha un numero: i numeri li dice la voce, li scrivo solo nei sottotitoli"); etichette[j] = cartello }
                    else { let t = Self.cartellino(f.etichetta.split(separator: " ").reduce("") { a, w in a.count + w.count + 1 <= 24 ? (a.isEmpty ? "" : a + " ") + w : a }); etichette[j] = t; nota(j, "l'etichetta e' lunga, la accorcio in \"\(t ?? "")\"") }
                } else { etichette[j] = cartello }
            }
        }

        // --- atti, e un posto per atto
        var ultimo = c.dove
        let detti = c.frasi.map { f -> String in if !f.dove.isEmpty { ultimo = f.dove } else if let p = Self.dove(f.libero) { ultimo = p }
            // "al tramonto", detto da solo dentro la scena: lo stesso posto, a quell'ora
            if f.dove.isEmpty, let o = Self.ora(f.libero + ", " + f.cambia), !ultimo.contains(o), !ultimo.isEmpty { return ultimo.replacingOccurrences(of: Self.ore, with: "", options: .regularExpression) + ", " + o }
            return ultimo }
        let primo = detti.first { !$0.isEmpty } ?? "", dove = R.map { detti[$0.k].isEmpty ? primo : detti[$0.k] }
        var posti: [String: (k: String, p: Posto)] = [:], voci: [String: Posto] = [:]
        if !primo.isEmpty {
            for d in dove where posti[d] == nil {
                let chiaro = Self.postoScritto(d)
                if chiaro == nil { note.append("il posto \"\(perSchermo(d, 40))\" non lo riconosco: uso il piu' vicino") }
                let p = chiaro ?? voci["P1"] ?? Self.postoScritto(c.argomento + " " + A.map(\.cosa.nome).joined(separator: " ")) ?? Posto(.stanza)
                if let u = voci.first(where: { $0.value.tipo == p.tipo && $0.value.ora == p.ora && $0.value.materia == p.materia && (voci.count >= Posto.massimo || $0.value.dice == p.dice || chiaro == nil) }) { posti[d] = (u.key, u.value) }
                else if voci.count < Posto.massimo { let k = "P\(voci.count + 1)"; voci[k] = p; posti[d] = (k, p) }
                else { let u = voci.first { $0.value.tipo == p.tipo } ?? voci.min { $0.key < $1.key }!; posti[d] = (u.key, u.value); note.append("piu' di \(Posto.massimo) posti in un video non stanno: per \"\(perSchermo(d, 40))\" uso \"\(u.value.dice)\"") }
            }
            // la traduzione la fa l'AI dell'app; se non torna resta il nome della tabella
            let K = voci.keys.sorted()
            if let raw = try? await chiedi("Scenografo", Self.traduciPostiSystem, Self.traduciPostiPrompt(K.map { voci[$0]!.dice }), .init(tetto: 90, temperatura: 0)) {
                for r in raw.split(separator: "\n") { let t = r.trimmingCharacters(in: .whitespaces); if let n = Int(t.prefix { $0.isNumber }), K.indices.contains(n - 1) { let x = t.drop { $0.isNumber }.trimmingCharacters(in: CharacterSet(charactersIn: " .):\"")).lowercased(); if x.range(of: "^[a-z][a-z ,'-]{5,80}$", options: .regularExpression) != nil, !FiguraGenerata.vietata(x), voci[K[n - 1]]!.inglese != Fondali.acquaAperta { voci[K[n - 1]]!.inglese = x } } }
            }
            try Task.checkCancellation()
        }
        let tagli = Self.attiScritti(dove.map { posti[$0]?.k ?? "" })

        // --- il copione, come lo scriverebbe la scelta automatica
        let veri = sogg.keys.sorted { a, b in (a == nomi[sempre] ? 0 : 1, a) < (b == nomi[sempre] ? 0 : 1, b) }.map { (nome: $0, costruttore: String?.some(sogg[$0]!.costruttore), parametri: [String: String]()) }
        var righe: [RigaCopione] = [], schede = l.schede ?? [], i = 0, attiPosti: [String: String] = [:]
        let F = l.frasi ?? []
        for (a, k) in tagli.enumerated() {
            righe.append(.init(testo: "A", tipo: .atto(.init(causa: String((F[i..<(i + k)].map(\.testo).first { !$0.hasSuffix("?") } ?? F[i].testo).prefix(160)), soggetti: veri))))
            if let p = posti[dove[i]]?.k { attiPosti["A\(a + 1)"] = p }
            var restano = 5
            for j in i..<(i + k) {
                let f = F[j], n = TestoTuo.numeri(f.testo, da: f.citate.first ?? "", schede: schede)
                schede += n
                righe.append(.init(testo: "F\(j + 1)", tipo: .frase(testo: f.testo, fatti: Self.fatti(f, nuove: n, schede))))
                let quante = max(1, min(tutte[j].count, restano - (i + k - 1 - j))); restano -= quante
                for m in tutte[j].prefix(quante) { righe.append(.init(testo: "I", tipo: .immagine(m))) }
            }
            i += k
        }
        let e = comp.compila(righe, soggetti: sogg, .init(id: l.id, seme: l.seme, domanda: l.domanda, risposta: F.last?.testo ?? ""), schede: schede)
        guard var s = e.scena, e.bloccanti.isEmpty else { throw ErroreGiro.nonRiuscito("Non sono riuscito a montare le scene: " + (e.bloccanti.first?.errore.messaggio ?? "scena vuota") + ".") }
        // le etichette: una alla volta, e chi non passa il controllo resta fuori
        for (j, t) in etichette.sorted(by: { $0.key < $1.key }) {
            var y = s
            for a in y.atti.indices { for n in y.atti[a].frasi.indices where y.atti[a].frasi[n].id == "F\(j + 1)" && !y.atti[a].frasi[n].immagini.isEmpty && y.atti[a].frasi[n].immagini[0].etichette.isEmpty { y.atti[a].frasi[n].immagini[0].etichette = [.init(ancora: ancore[j] ?? y.atti[a].frasi[n].immagini[0].parte, testo: t, fatto: nil)] } }
            if case .success(let z) = comp.verificata(y) { s = z } else if schemi[j] == nil { nota(j, "l'etichetta \"\(t)\" qui non ci sta") }
        }
        if cat.tinte["arancio"] != nil, s.immagini.contains(where: { ["riempie", "svuota", "galleggia"].contains($0.evento) }) { var y = s; y.aspetto.tinta = "arancio"; if case .success(let z) = comp.verificata(y) { s = z } }
        l.scena = s; l.schede = schede; l.citate = e.citate; l.dubbi = [:]

        // --- le cose insieme e i cambiamenti che si fanno vedere come schema
        for (j, x) in schemi.sorted(by: { $0.key < $1.key }) {
            var O: [OggettoCreato] = [], vie: [String: String] = [:]
            for i in x.chi {
                let n = String(A[i].cosa.nome.prefix(SchemaVideo.lettere))
                if var p = figure[i]?.foto { p.zone = nil; p.profondita = nil; O.append(.init(nome: n, foto: p)) } else if let o = simile(i) { O.append(.init(nome: n, simile: o)) }
                vie[n] = "figura della frase"
            }
            var fatta = false
            if O.count == x.chi.count {
                for p in x.passi {
                    guard var y = con(catalogo.con(l.creati)).mettiPasso(l, "F\(j + 1)", p) else { continue }
                    let prima = Set((l.creati?[SoggettoCreato.chiaveSchema]?.schema?.oggetti ?? []).map(\.nome))
                    guard y.monta(O, vie: vie), prima.union(O.map(\.nome)).isSubset(of: Set((y.creati?[SoggettoCreato.chiaveSchema]?.schema?.oggetti ?? []).map(\.nome))) else { continue }
                    l = y; fatta = true; break
                }
            }
            if !fatta { nota(j, x.chi.count > 1 ? "\(x.chi.map { A[$0].cosa.nome }.joined(separator: " e ")) insieme non ci stanno: si vede solo \(SoggettoCreato.conArticolo(A[x.chi.first { chi[$0] != nil } ?? sempre].cosa.nome))" : "questo cambiamento qui non lo so fare: la camera si avvicina") }
        }
        if !voci.isEmpty, var y = l.scena { let p = PostiVideo(voci: voci, atti: attiPosti); y = y.con(p); if con(catalogo.con(l.creati)).controllo.controlla(y).first(where: \.blocca) == nil { l.posti = p; l.scena = y } }
        l.senzaImmagine = []; l.immaginiSemplici = semplici.isEmpty ? nil : semplici
        l.regia = .init(copione: c, note: c.manca + note)
        l.note += e.note
        let viste: [String] = (l.scena?.frasi ?? []).map { f in f.id + " " + f.immagini.map { m in m.parte + " " + m.evento }.joined(separator: " + ") }
        await log("Immagini", "scene scritte da te: " + viste.joined(separator: "; "))
        if !note.isEmpty { await log("Immagini", "diverso da come l'hai scritto: " + note.joined(separator: "; ")) }
        return l
    }
    private static let ore = #",?\s*\b(?:al tramonto|all'alba|di notte|di sera|di giorno)\b"#
    private static func ora(_ t: String) -> String? { CambioScena.piega(t).range(of: #"\b(?:al tramonto|all'alba|di notte|di sera)\b"#, options: .regularExpression).map { String(CambioScena.piega(t)[$0]) } }
    /// "il sottomarino in fondo al mare": il posto detto dentro la scena libera.
    private static func dove(_ t: String) -> String? {
        CambioScena.piega(t).range(of: #"\b(?:sott'? ?acqua|in fondo al mare|sul fondo del mare|sul fondale|sul mare|in mare(?: aperto)?|sulla superficie del mare|in cucina|nello spazio|nel cielo|in cielo|in officina|in laboratorio|nel deserto|nel bosco|su un prato|in un prato|in strada|in una stanza|in casa)\b"#, options: .regularExpression).map { String(CambioScena.piega(t)[$0]) }
            ?? pezziDiPosto(CambioScena.piega(t)).first { $0.range(of: #"^(?:in (?:fondo|alto|aria|volo|orbita)\b|sul fondo)"#, options: .regularExpression) == nil && postoScritto($0) != nil }
    }
    private static func pezziDiPosto(_ t: String) -> [String] {
        let v = t as NSString, re = try! NSRegularExpression(pattern: #"\b(?:in un|in una|in uno|su un|su una|in|nel|nello|nella|nei|nelle|sul|sullo|sulla|nell'|sull'|un'|dentro il|dentro la)\s?\p{L}+(?:\s\p{L}+)?"#)
        return re.matches(in: t, range: NSRange(location: 0, length: v.length)).map { v.substring(with: $0.range) }
    }
}

// MARK: - La figura descritta dalla persona

extension FiguraGenerata {
    static let systemScritta = "You translate from Italian to English for an illustrator. Add nothing. Answer only with the requested lines."
    static func promptScritta(_ c: CopioneScene.Cosa, domanda: String, titolo: String?) -> String {
        var t = "A video explains: \"\(domanda)\"\nThe picture shows one thing, in Italian: \"\(c.nome)\""
        if let titolo { t += " (its encyclopedia page: \(titolo))" }
        t += ".\n"
        if !c.aspetto.isEmpty { t += "The author describes it in Italian: \"\(c.aspetto)\"\n" }
        t += "\nWrite in English:\nNAME: the common English name of this thing, one to three words"
        if !c.aspetto.isEmpty { t += "\nLOOK: the author's description, at most 20 words" }
        if !c.pezzi.isEmpty { t += "\nThen one line for each part: number. English name of the part | OUTSIDE or INSIDE (OUTSIDE = you see it looking at the closed thing, like a wheel, a wing or a door. INSIDE = you must cut the thing open to see it, like an engine)" }
        for (i, p) in c.pezzi.prefix(4).enumerated() { t += "\n\(i + 1). \(p)" }
        return t
    }
    /// Com'e' scritta, tradotta dall'AI dell'app. Il colore lo traduce il vocabolario e sta nel nome: "yellow submarine", anche quando il disegno si rifa'. nil = la traduzione non torna.
    func scritta(_ r: Richiesta, _ c: CopioneScene.Cosa, domanda: String) async throws -> Descrizione? {
        let titolo = await inglese(r.cosa), raw = try await chiedi("Scultore", Self.systemScritta, Self.promptScritta(c, domanda: domanda, titolo: titolo), .init(tetto: 160, temperatura: 0))
        var nome = "", look = "", P: [Pezzo] = []
        for g in raw.replacingOccurrences(of: "*", with: "").split(separator: "\n") {
            let t = g.trimmingCharacters(in: .whitespaces)
            if t.uppercased().hasPrefix("NAME:") { nome = Self.una(String(t.dropFirst(5)).trimmingCharacters(in: CharacterSet(charactersIn: " .\"'")).lowercased(), cosa: c.nome) }
            else if t.uppercased().hasPrefix("LOOK:") { look = String(t.dropFirst(5)).trimmingCharacters(in: CharacterSet(charactersIn: " .\"")) }
            else if let n = Int(t.prefix { $0.isNumber }), (1...4).contains(n), c.pezzi.indices.contains(n - 1), !P.contains(where: { $0.italiano == c.pezzi[n - 1] }) {
                let x = t.drop { $0.isNumber }.split(separator: "|").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .):")) }
                if let e = x.first?.lowercased(), e.count > 2, e != nome { P.append(.init(inglese: e, italiano: c.pezzi[n - 1], nascosto: x.dropFirst().joined().uppercased().contains("INSIDE") || Scala.cavo(Scultura.id(c.pezzi[n - 1])))) }
            }
        }
        if nome.isEmpty { nome = titolo?.lowercased() ?? "" }
        let colore = CopioneScene.coloreInglese(c.colore)
        if !colore.isEmpty, !nome.contains(colore), nome.split(separator: " ").count + colore.split(separator: " ").count <= 4 { nome = colore + " " + nome }
        let fuori = P.filter { !$0.nascosto }, vedi = fuori.map { Self.pulito($0.inglese) }.filter { !$0.isEmpty }.joined(separator: ", ")
        if !vedi.isEmpty { look += (look.isEmpty ? "" : ". ") + "Clearly visible: " + vedi }
        let nomi = (fuori.isEmpty ? P : fuori).map(\.italiano).joined(separator: ", ")
        guard var d = Self.leggi("NOME: \(nome)\nVISTA: FUORI\nASPETTO: \(look)\nPARTI: \(nomi)", cosa: r.cosa) else { return nil }
        d.colore = colore; d.pezzi = P; d.voce = titolo ?? nome
        await log("\(c.nome): la disegno come l'hai scritta (\(nome)\(d.aspetto.isEmpty ? "" : "; " + d.aspetto))")
        return d
    }
}
