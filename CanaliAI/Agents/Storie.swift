import Foundation

/// Storie, duelli e confronti: riconosce la richiesta, sceglie i campioni e prepara la coreografia. Solo regole, niente AI.
/// In scena recitano sempre i campioni ORIGINALI dell'app (nome, forma e colori loro). Se l'utente nomina personaggi famosi il video
/// ne parla per nome, con i fatti delle fonti e un finale dichiarato come ipotesi; ma non li disegna e non rifa' le loro storie.
enum Storie {
    /// Stessi id e nomi di FIGHTERS in Resources/Scene/lib/fighters.js.
    struct Campione: Hashable {
        let id: String, nome: String, elemento: String, aspetto: String
        /// Parole generiche che lo richiamano ("un robot", "la maga dell'acqua").
        let parole: Set<String>
    }
    private static func c(_ id: String, _ nome: String, _ elemento: String, _ aspetto: String, _ parole: String) -> Campione {
        Campione(id: id, nome: nome, elemento: elemento, aspetto: aspetto, parole: Set(parole.split(separator: " ").map(String.init)))
    }
    static let campioni: [Campione] = [
        c("zefira", "Zefira", "vento", "agile, maschera di porcellana e nastri corallo", "vento aria ninja uccello aquila falco tempesta corridore"),
        c("basalto", "Basalto", "pietra", "gigante di colonne di roccia", "pietra roccia golem gigante terra montagna orco troll orso mostro"),
        c("lumen", "Lumen", "luce", "alto, la testa e' una lanterna accesa", "luce sole mago stregone cavaliere angelo samurai"),
        c("ottone", "Ottone", "ingranaggi", "automa a carica tondo e lucido", "robot automa macchina androide cyborg metallo ferro meccanico"),
        c("marea", "Marea", "acqua", "pinne lilla e puntini luminosi", "acqua mare squalo sirena ghiaccio pesce pirata piovra polpo"),
        c("felce", "Felce", "foglie", "corpo di legno e mantello di foglie", "foresta albero natura elfo pianta bosco lupo cervo guerriero"),
        c("cenere", "Cenere", "fuoco", "corpo di carbone con una fiamma in testa", "fuoco drago demone fenice vulcano lava leone tigre"),
        c("notturna", "Notturna", "ombra", "corna di luna e un anello viola", "ombra notte vampiro strega fantasma alieno zombie luna spia"),
    ]
    static func campione(_ id: String) -> Campione { campioni.first { $0.id == id } ?? campioni[0] }

    enum Genere: String, Codable { case duello, confronto, storia }

    struct Richiesta: Hashable {
        var genere: Genere
        var argomento: String
        var a: String? = nil
        var b: String? = nil
        /// "sono personaggi miei": i loro nomi vanno sulle barre.
        var miei = false
        /// Nomi detti con "un" o "una": "un vichingo" e' una parola comune, non il personaggio di qualcuno.
        var comuni: Set<String> = []
        /// Tutti i nomi sono parole comuni ("un robot contro un drago"): nessuna ricerca.
        var generica: Bool { [a, b].compactMap { $0 }.allSatisfy { comuni.contains($0) || Storie.generico($0) } }
    }

    // MARK: - Riconoscere la richiesta

    private static let lotta = #"\b(?:combatt\w*|duell\w*|battagli\w*|scontr\w*|sfid\w*|lott(?:a|ano|are) (?:tra|fra|con)|vs\.?|versus|chi vinc\w*|contro chi)\b"#
    /// "contro" che non e' un duello: rimedi, regole, malattie.
    private static let nonDuello = #"\b(?:rimed\w*|consigl\w*|trucch\w*|vaccin\w*|farmac\w*|medicin\w*|cur[ae]|protezion\w*|protegg\w*|difes\w*|difend\w*|legg[ei]|prevenzion\w*|truff\w*|guerr\w*|manifestazion\w*|protest\w*|esercizi\w*|dieta|crema|causa|processo|reat[oi]|partita|partite)\b"#
    private static let comandi = #"^(?:(?:ciao|ok|dai|allora|per favore|puoi|vorrei|voglio|mi|ora|adesso)\s+)*(?:(?:fammi|fai|fare|fa|creami|crea|genera|prepara|realizza|inventa|raccontami|racconta|scrivi|voglio|facciamo)\b)?\s*(?:(?:uno?|una|il|lo|la|in|dei|un altro)\s+)?(?:(?:nuovo|bel|bello|breve|lungo)\s+)*(?:(?:video|short|shorts|corto|cortometraggio|duello|battaglia|scontro|sfida|combattimento|lotta|storia|racconto|avventura)\s*(?:lungo|breve|3d)?\s*)?(?:(?:in cui|dove|con|su|di|tra|fra|sul|sulla|epico|epica|:)\s+)*"#

    private static let vuoleVideo = #"\b(?:fai|fammi|fare|fa|crea\w*|genera\w*|prepara\w*|realizza\w*|inventa\w*|raccont\w*|scriv\w*|voglio|vorrei|video|short|shorts|corto)\b"#
    private static let altriComandi = #"^\s*(?:(?:ok|ora|adesso|puoi)\s+)?(?:pubblica|carica|elimina|cancella|rifai|rigira|stato|analizza|cerca|apri|vai|leggi|imposta|metti|programma|riassumi|spiegami|come|perche|quando|cosa|quanto|quanti)\b"#

    static func richiesta(_ testo: String, titolo: String? = nil) -> Richiesta? {
        var t = ScriptParser.replace(#"(?:https?://|www\.)\S+"#, in: testo, with: " ")
        t = ScriptParser.replace(#"\s+"#, in: t, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let tf = ScriptParser.fold(t), crea = ScriptParser.find(vuoleVideo, in: tf) != nil
        // altri comandi ("pubblica il video di…") e domande semplici non sono richieste di un video nuovo
        if ScriptParser.find(altriComandi, in: tf) != nil || (t.hasSuffix("?") && !crea) { return nil }
        let miei = ScriptParser.find(#"\b(?:personaggi (?:miei|inventati da me)|i miei personaggi|inventat[oi] da me|sono miei)\b"#, in: ScriptParser.fold(t)) != nil
        t = ScriptParser.replace(#"[,.(]?\s*\(?(?:sono )?(?:i miei personaggi|personaggi (?:miei|inventati da me)|inventat[oi] da me|sono miei)\)?"#, in: t, with: "").trimmingCharacters(in: .whitespaces)
        // "lui contro Iron Man" + link: il nome e' nella pagina
        if let titolo { t = ScriptParser.replace(#"(?i)\b(?:lui|lei|quest[oa]|quell[oa])(?=\s+(?:contro|vs|(?:che )?combatt))"#, in: t, with: NSRegularExpression.escapedTemplate(for: pulito(titolo))) }
        if let (a, b) = sfidanti(t) {
            var r = due(a, b, miei)
            r.comuni = Set([r.a, r.b].compactMap { $0 }.filter { n in
                let f = ScriptParser.fold(t), k = NSRegularExpression.escapedPattern(for: ScriptParser.fold(n))
                return n.dropFirst().allSatisfy { !$0.isUppercase } && !t.contains(n) && ScriptParser.find(#"\bun(?:o |a |'| )\s*"# + k, in: f) != nil
            })
            if r.generica { r.genere = .duello }
            return r
        }
        let f = ScriptParser.foldSame(t)
        if let r = ScriptParser.find(#"\b(?:favola|fiaba|storiella|cortometraggio|storia (?:inventata|di fantasia|d'azione|d'avventura)|una storia(?= (?:su|di|con|in cui|dove)\b)|un racconto|un'avventura|racconta(?:mi)? una storia|inventa(?:mi)? una storia)\b"#, in: f) {
            // "la storia di Roma" e "la storia dell'impero" restano video di fatti
            let dopo = String(t.dropFirst(f.distance(from: f.startIndex, to: r.upperBound))).trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
            let tema = ScriptParser.replace(#"^(?:su|di|con|in cui|dove|tra)\s+"#, in: dopo, with: "")
            return Richiesta(genere: .storia, argomento: tema.isEmpty ? "un'avventura d'azione" : tema, a: tema.isEmpty ? nil : tema, miei: miei)
        }
        // solo un link, oppure "fai un video su questo": conta il titolo della pagina
        if let titolo, t.count < 3 || ScriptParser.find(#"\b(?:quest[oa]|link|video|short|cosi|uguale)\b"#, in: ScriptParser.fold(t)) != nil, let (a, b) = sfidanti(pulito(titolo)) { return due(a, b, miei) }
        return nil
    }

    private static func due(_ a: String, _ b: String, _ miei: Bool) -> Richiesta {
        var r = Richiesta(genere: .confronto, argomento: "\(ScriptParser.capitalized(a)) contro \(ScriptParser.capitalized(b))", a: ScriptParser.capitalized(a), b: ScriptParser.capitalized(b), miei: miei)
        if miei || r.generica { r.genere = .duello }
        return r
    }

    /// "Naruto Uzumaki - Wikipedia" -> "Naruto Uzumaki"
    static func pulito(_ titolo: String) -> String {
        ScriptParser.replace(#"\s*(?:[|(\[–—]|\s-\s).*$"#, in: titolo, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sfidanti(_ frase: String) -> (String, String)? {
        let s = ScriptParser.replace(#"[!?"“”«»#]+"#, in: frase, with: " "), f = ScriptParser.fold(s)
        let esplicita = ScriptParser.find(lotta, in: f) != nil
        if !esplicita, ScriptParser.find(nonDuello, in: f) != nil { return nil }
        if ScriptParser.find(#"\bguerr\w*|\bpartit[ae]\b"#, in: f) != nil { return nil }
        var parti: [String] = []
        for p in [#"(?i)^(.*?)\s+(?:che\s+)?(?:(?:combatt|lott|si scontr)\w*\s+)?(?:contro|vs\.?|versus)\s+(.*)$"#, #"(?i)^.*?\b(?:tra|fra)\s+(.+?)\s+e\s+(.+)$"#, #"(?i)^(.*?)\s+(?:che\s+)?(?:combatte(?:\s+con)?|lotta\s+con|si scontra\s+con|sfida)\s+(.*)$"#] {
            guard let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) else { continue }
            if p.contains("tra|fra"), !esplicita { continue }
            parti = [1, 2].map { (s as NSString).substring(with: m.range(at: $0)) }
            break
        }
        guard parti.count == 2 else { return nil }
        let a = nome(ScriptParser.replace("(?i)" + comandi, in: parti[0], with: "")), b = nome(ScriptParser.replace(#"(?i)[,:;.]?\s*(?:chi vinc\w*.*|in (?:un|uno) (?:video|short).*|per (?:il|lo) (?:canale|short).*|per favore|grazie|epico|lungo)$"#, in: parti[1], with: ""))
        // "contro" da solo: servono due nomi, non una frase qualsiasi ("siamo contro il fumo")
        if !esplicita, let a, let b, ScriptParser.find(vuoleVideo, in: f) == nil {
            func n(_ x: String) -> Bool { generico(x) || x.first?.isUppercase == true || s.lowercased().contains("un " + x.lowercased()) }
            guard n(a), n(b) || !b.contains(" "), ScriptParser.content(a).count >= ScriptParser.words(a).count - 1 else { return nil }
        }
        guard let a, let b, ScriptParser.fold(a) != ScriptParser.fold(b) else { return nil }
        return (a, b)
    }

    /// Un nome da 1 a 4 parole, senza articolo e senza "che combatte".
    private static func nome(_ grezzo: String) -> String? {
        var s = ScriptParser.replace(#"(?i)\s+(?:che|a|si|mentre)?\s*(?:combatt\w*|lotta\w*|si scontr\w*|sfida\w*)\s*$"#, in: grezzo, with: "")
        s = ScriptParser.replace(#"(?i)^\s*(?:il|lo|la|i|gli|le|un|uno|una|l'|un')\s*(?=\S)(?<=\s|')"#, in: s, with: "").trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",.;:-")))
        let n = s.split(separator: " ").count
        if ScriptParser.find(#"^(?:di|del|dell[ao]|dei|a|al|all[ao']|ai|da|dal|in|nel|nella|su|sul|sull[ao']|con|per|che|chi|cosa|come)\b"#, in: ScriptParser.fold(s)) != nil { return nil }
        return n >= 1 && n <= 4 && s.count >= 2 && s.count <= 40 && s.contains(where: \.isLetter) ? s : nil
    }

    private static let comuni: Set<String> = Set(campioni.flatMap(\.parole)).union(["guerriera", "eroe", "eroina", "mostri", "re", "regina", "principe", "principessa", "bambino", "bambina", "gatto", "cane", "topo", "campione", "due", "tre", "piccolo", "piccola", "grande", "vecchio", "giovane", "coraggioso", "coraggiosa", "solo", "sola", "perso", "persa", "cattivo", "buono", "avventura", "azione", "amicizia", "coraggio", "paura", "viaggio", "tesoro", "castello", "spazio", "citta", "magia", "fantasy"])
    /// Tutte parole comuni: non puo' essere un personaggio di qualcuno.
    static func generico(_ s: String) -> Bool {
        let w = ScriptParser.content(s).filter { $0.count > 2 }
        return !w.isEmpty && w.allSatisfy { p in comuni.contains(p) || comuni.contains(where: { ScriptParser.sameWord($0, p) }) }
    }

    /// Il comando per la chat. `titolo`: la pagina del link appena letta.
    static func azione(_ testo: String, titolo: String? = nil) -> ChatBrain.Action? {
        if richiesta(testo, titolo: titolo) != nil { return .init(name: "crea_storia", topic: testo) }
        let f = ScriptParser.fold(testo)
        if ScriptParser.find(#"\b(?:classifica|top (?:3|5|10|tre|cinque|dieci))\b"#, in: f) != nil, ScriptParser.find(#"\b(?:fai|fammi|crea|prepara|genera|voglio|video|short)\b"#, in: f) != nil {
            // le classifiche dicono cose vere: seguono la strada dei fatti controllati, con i grafici della scena
            let tema = ScriptParser.replace(#"(?i)^.*?\b(?=classifica\b|top (?:3|5|10|tre|cinque|dieci)\b)"#, in: testo, with: "")
            return .init(name: ScriptParser.find(#"\blung[oh]"#, in: f) == nil ? "crea_short" : "crea_lungo", topic: ScriptParser.capitalized(tema))
        }
        return nil
    }

    /// I nomi da cercare nelle fonti prima di scrivere una storia ("Naruto che trova un tesoro" -> Naruto). Le parole comuni no.
    static func nomi(_ tema: String) -> [String] {
        let pezzi = ScriptParser.replace(#"(?i)\s*(?:,|\b(?:che|e|ed|con|contro|nel|nella|nello|nei|al|alla|in|a|da|dal|dalla|sul|sulla|dove|mentre|quando|insieme)\b)\s*"#, in: tema, with: "\n").components(separatedBy: "\n")
        var out: [String] = []
        for p in pezzi {
            let s = p.trimmingCharacters(in: .whitespacesAndNewlines), f = ScriptParser.fold(s)
            // articolo indeterminativo o parole comuni: non e' un nome
            if ScriptParser.find(#"^(?:un|uno|una|un'.*|due|tre|dei|degli|delle|alcuni|alcune)\b"#, in: f) != nil, !s.dropFirst().contains(where: \.isUppercase) { continue }
            // un ruolo ("il protagonista ruba") o un modo di dire ("la fa franca") tutto minuscolo: nessuno da cercare
            if !s.contains(where: \.isUppercase), ScriptParser.find(#"^(?:(?:il|lo|la|i|gli|le) |l')?(?:protagonist\w+|ladr\w+|detective|poliziott\w+|scienziat\w+|cattiv\w+|banca)\b|^(?:la|lo|li|le|si|ci) (?:fa|fanno|prende|prendono|trova|trovano|scappa|vince|vincono|salva)\b"#, in: f) != nil { continue }
            guard let n = nome(ScriptParser.replace(#"(?i)\s+(?:di|del|della)\s+.*$"#, in: s, with: "")), n.count >= 3, !generico(n), !ScriptParser.content(n).isEmpty else { continue }
            // un verbo o un aggettivo da solo costa solo una ricerca: conta cosa dicono le fonti
            out.append(n)
        }
        return Array(out.prefix(3))
    }

    /// Sembra il nome di qualcuno: ha una maiuscola, oppure e' di piu' parole senza un articolo davanti ("mario rossi").
    static func proprio(_ nome: String, in tema: String) -> Bool {
        if nome.split(separator: " ").contains(where: { $0.first?.isUppercase == true }) { return true }
        let k = NSRegularExpression.escapedPattern(for: ScriptParser.fold(nome))
        return nome.contains(" ") && ScriptParser.find(#"\b(?:il|lo|la|i|gli|le|un|uno|una)\s+"# + k, in: ScriptParser.fold(tema)) == nil
    }

    /// Toglie i nomi di altri dalla richiesta: al loro posto i campioni in scena. Da qui in poi argomento, titolo, tag e domanda
    /// al modello non li contengono piu'. `famosi`: personaggi di opere altrui, dei quali non si tiene nemmeno la trama.
    static func ripulita(_ q: Richiesta, famosi: [String], ignoti: [String], _ a: Campione, _ b: Campione) -> Richiesta {
        guard !(famosi + ignoti).isEmpty else { return q }
        var r = q, tema = famosi.isEmpty ? q.argomento : "un'avventura d'azione originale con \(a.nome) e \(b.nome)"
        for (i, n) in ignoti.sorted(by: { $0.count > $1.count }).enumerated() {
            tema = ScriptParser.replace(#"(?i)(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: n) + #"(?![\p{L}\p{N}])"#, in: tema, with: i % 2 == 0 ? a.nome : b.nome)
        }
        r.argomento = tema
        if q.genere == .storia { r.a = tema } else { r.a = a.nome; r.b = b.nome }
        return r
    }

    // MARK: - Chi e'? (dalle fonti)

    enum Natura: Equatable { case finzione, persona, altro, ignoto }
    private static let segniFinzione = #"\b(?:personagg\w*|immaginari\w*|supereroe|supereroina|protagonista|antagonista|manga|anime|fumett\w*|videogioc\w*|mitologi\w*|leggendari\w*|fictional|superhero|character|cartoon|folklore)\b"#
    private static let segniPersona = #"\b(?:e|era|fu|e'|is|was|are)\s+(?:stat[oa]\s+)?(?:un|uno|una|un'|il|la|a|an|the)?\s*(?:\w+[\s,-]+){0,5}?(?:calciator\w*|allenator\w*|attor\w*|attric\w*|cantant\w*|cantautor\w*|rapper|music\w*|politic\w*|president\w*|imprendit\w*|youtuber|streamer|influencer|sportiv\w*|tennist\w*|cestist\w*|pugil\w*|wrestler|lottator\w*|pilota|regist\w*|scrittor\w*|scrittric\w*|poeta|pittor\w*|scienziat\w*|fisic[oa]|matematic\w*|filosof\w*|inventor\w*|modell[aeo]|conduttor\w*|giornalist\w*|comic[oa]|militar\w*|general\w*|imperator\w*|sovran\w*|papa|monarc\w*|atlet\w*|karateka|artista marziale|footballer|player|actor|actress|singer|musician|politician|businessman|entrepreneur|scientist|writer|athlete|boxer|director|rapper)\b"#

    /// Guarda le prime frasi della voce trovata con quel nome.
    static func natura(_ nome: String, fatti: [Grounding.Fact]) -> Natura {
        let suoi = fatti.filter { f in ScriptParser.content(nome).allSatisfy { p in ScriptParser.words(f.title + " " + (f.index < 2 ? f.text : "")).contains { ScriptParser.sameWord(p, $0) } } }
        guard let art = suoi.first?.article else { return .ignoto }
        let testa = ScriptParser.fold(fatti.filter { $0.article == art && $0.index < 3 }.map(\.text).joined(separator: " "))
        let fin = ScriptParser.find(segniFinzione, in: testa), per = ScriptParser.find(segniPersona, in: testa)
        if let per, fin.map({ per.upperBound <= $0.lowerBound }) ?? true { return .persona }
        return fin != nil ? .finzione : .altro
    }

    // MARK: - Personaggi

    /// Due campioni diversi. Con parole comuni si scelgono quelli che ci somigliano; con i nomi famosi decide solo il seme,
    /// cosi' i campioni restano se stessi e non diventano una copia di qualcuno.
    static func scegli(_ r: Richiesta, seme: Int) -> (Campione, Campione) {
        func adatto(_ s: String?, tranne: Campione?) -> Campione? {
            guard r.genere != .confronto, let s else { return nil }
            let w = ScriptParser.words(s)
            return campioni.first { c in c != tranne && w.contains { p in c.parole.contains { ScriptParser.sameWord($0, p) } } }
        }
        var n = abs(seme)
        func altro(_ tranne: Campione?) -> Campione { let l = campioni.filter { $0 != tranne }; n = n / 7 + 3; return l[(abs(seme) + n) % l.count] }
        let b0 = adatto(r.b, tranne: nil)
        let a = adatto(r.a, tranne: nil) ?? altro(b0)
        let b = b0.flatMap { $0 == a ? nil : $0 } ?? adatto(r.b ?? r.a, tranne: a) ?? altro(a)
        return (a, b)
    }

    // MARK: - Coreografia (sempre valida: del modello si tengono solo le mosse che esistono)

    struct MossaDetta: Hashable { var chi: String; var mossa: String; var esito: String }
    struct Riga: Hashable { var testo: String; var modo: String? = nil; var mosse: [MossaDetta] = [] }

    private static let verbi: [(DuelScene.Mossa, String)] = [
        (.montante, #"\b(?:montante|uppercut|gancio)\b"#), (.giravolta, #"\b(?:girat[ao]|giravolt\w*|ruot\w*|rotant\w*|piroett\w*)\b"#),
        (.picchiata, #"\b(?:vol[ao]|volando|dall'alto|piomba|salt\w*|tuff\w*|picchiata|cielo)\b"#),
        (.energia, #"\b(?:energia|raggi\w*|sfer[ae]|lampo|lampi|fiamm\w*|fuoco|vento|raffic\w*|ond[ae]|lanci\w*|scagli\w*|tir[ao]|luce|ombr[ae]|rocc[ei]\w*|ingranagg\w*|fogli[ae]|potere)\b"#),
        (.calcio, #"\b(?:calci\w*|gamb[ae])\b"#), (.pugno, #"\b(?:pugn\w*|colpi\w*|attacc\w*)\b"#),
    ]
    private static func esito(_ f: String) -> DuelScene.Esito? {
        if ScriptParser.find(#"\b(?:para|parat[ao]|blocc\w*|respinge|scudo|resiste)\b"#, in: f) != nil { return .parata }
        if ScriptParser.find(#"\b(?:schiv\w*|evita|scansa\w*|manca)\b"#, in: f) != nil { return .schiva }
        return nil
    }

    /// Mette in scena le frasi. `vince`: "a", "b" o "pari". Il finale con il colpo decisivo c'e' solo se qualcuno vince.
    static func regia(_ righe: [Riga], a: Campione, b: Campione, genere: Genere, vince: String, seme: Int, nomi: (String?, String?) = (nil, nil)) -> [DuelScene] {
        let n = righe.count, tutte = DuelScene.Mossa.allCases, arena = DuelScene.Arena.allCases[abs(seme) % 4]
        func base(_ m: DuelScene.Modo) -> DuelScene { DuelScene(mode: m, a: a.id, b: b.id, na: nomi.0, nb: nomi.1, arena: arena) }
        var out: [DuelScene] = [], giro = abs(seme), ultimo = "b"
        for (i, r) in righe.enumerated() {
            let f = ScriptParser.fold(r.testo)
            var modo = r.modo.flatMap { DuelScene.Modo(rawValue: ScriptParser.fold($0)) }
            if genere != .storia || modo == nil {
                if genere == .storia {
                    modo = ScriptParser.find(#"\b(?:dic\w+|chied\w+|parl\w+|rispond\w+|domand\w+|incontr\w+|amic\w+)\b"#, in: f) != nil ? .dialogo
                        : ScriptParser.find(#"\b(?:corr\w+|scapp\w+|fugg\w+|insegu\w+|viaggi\w*|parte|cammin\w+)\b"#, in: f) != nil ? .corsa
                        : ScriptParser.find(#"\b(?:vol[ao]|volando|cielo|nuvol\w+)\b"#, in: f) != nil ? .volo
                        : esito(f) != nil || verbi.contains { ScriptParser.find($0.1, in: f) != nil } ? .azione : (i % 2 == 0 ? .solo : .azione)
                } else { modo = .azione }
            }
            if i == 0 { modo = genere == .storia ? (modo == .azione || modo == .vittoria ? .solo : modo) : .vs }
            else if i == n - 1 { modo = .vittoria } else if modo == .vs || modo == .vittoria { modo = .azione }
            // lo scontro decisivo sta subito prima del finale
            if i == n - 2, i > 0, vince != "pari" { modo = .azione }
            var s = base(modo ?? .azione)
            if modo == .vittoria { s.vince = vince }
            if modo == .azione {
                let sec = Double(ScriptParser.spoken(r.testo).count) / 2.6 + 0.5, quanti = max(1, min(4, Int((sec - 0.4) / 1.25)))
                var colpi = r.mosse.compactMap { m -> DuelScene.Colpo? in
                    guard ["a", "b"].contains(m.chi), let mo = DuelScene.Mossa(rawValue: m.mossa) else { return nil }
                    let e = DuelScene.Esito(rawValue: m.esito) ?? .colpo
                    return .init(chi: m.chi, mossa: mo, esito: e == .ko ? .colpo : e, danno: 0, forte: false)
                }
                let dette = verbi.filter { ScriptParser.find($0.1, in: f) != nil }.map(\.0)
                let na = ScriptParser.fold(nomi.0 ?? a.nome), nb = ScriptParser.fold(nomi.1 ?? b.nome)
                let primo: String? = { let x = f.range(of: na)?.lowerBound, y = f.range(of: nb)?.lowerBound; if let x, let y { return x < y ? "a" : "b" }; return x != nil ? "a" : y != nil ? "b" : nil }()
                while colpi.count < quanti {
                    let k = colpi.count, chi = k == 0 ? (primo ?? (ultimo == "a" ? "b" : "a")) : (colpi[k - 1].chi == "a" ? "b" : "a")
                    giro = giro &* 31 &+ 17
                    let mossa = k < dette.count ? dette[k] : tutte[(abs(giro) >> 3) % tutte.count]
                    let e = k == 0 ? esito(f) ?? .colpo : [.colpo, .parata, .colpo, .schiva][(abs(giro) >> 7) % 4]
                    colpi.append(.init(chi: chi, mossa: mossa, esito: e, danno: 0, forte: false))
                }
                colpi = Array(colpi.prefix(quanti))
                // mai due volte di fila la stessa mossa; l'ultimo colpo della scena e' quello forte
                for k in colpi.indices.dropFirst() where colpi[k].mossa == colpi[k - 1].mossa { colpi[k].mossa = tutte[(tutte.firstIndex(of: colpi[k].mossa)! + 2) % tutte.count] }
                if colpi[colpi.count - 1].esito != .schiva { colpi[colpi.count - 1].forte = true }
                if i == n - 2, vince != "pari" { colpi[colpi.count - 1].chi = vince; colpi[colpi.count - 1].esito = .ko; colpi[colpi.count - 1].forte = true }
                ultimo = colpi.last?.chi ?? ultimo
                s.beats = colpi
            }
            out.append(s)
        }
        energia(&out, vince: vince)
        return out
    }

    /// Danni coerenti con il finale: chi vince resta sopra il 35%, chi perde arriva a zero solo con il colpo decisivo.
    static func energia(_ s: inout [DuelScene], vince: String) {
        func peso(_ c: DuelScene.Colpo) -> Double { switch c.esito { case .colpo: c.forte ? 1.6 : 1; case .parata: 0.25; case .schiva, .ko: 0 } }
        var somma = ["a": 0.0, "b": 0.0]
        for c in s.flatMap(\.beats) { somma[c.chi == "a" ? "b" : "a"]! += peso(c) }
        let massimo = ["a": vince == "b" ? 0.75 : vince == "a" ? 0.6 : 0.7, "b": vince == "a" ? 0.75 : vince == "b" ? 0.6 : 0.7]
        var hp = ["a": 1.0, "b": 1.0]
        for i in s.indices {
            s[i].hpA = hp["a"]!; s[i].hpB = hp["b"]!
            for k in s[i].beats.indices {
                let c = s[i].beats[k], chi = c.chi == "a" ? "b" : "a"
                let d = c.esito == .ko ? hp[chi]! : somma[chi]! > 0 ? min(0.35, massimo[chi]! / somma[chi]!) * peso(c) : 0
                s[i].beats[k].danno = d
                hp[chi] = max(0, hp[chi]! - d)
            }
        }
    }

    // MARK: - Testi fissi dell'app (note, non copione)

    static let noteFisse = ["Video di fan, non ufficiale:", "Storia inventata, con personaggi originali."]
    static func nota(_ r: Richiesta, _ a: Campione, _ b: Campione) -> String {
        switch r.genere {
        case .confronto:
            return "\n\nVideo di fan, non ufficiale: \(r.a ?? "") e \(r.b ?? "") appartengono ai rispettivi titolari. Chi vincerebbe e' solo un'ipotesi. In scena combattono \(a.nome) e \(b.nome), personaggi originali."
        case .duello, .storia: return "\n\nStoria inventata, con personaggi originali."
        }
    }
    static let rischio = "Una cosa sola, poi non la ripeto: con nomi di personaggi famosi il titolare puo' fare un reclamo e YouTube puo' limitare la monetizzazione, anche se il video e' tuo."

    /// Una frase di confronto che dice chi vincerebbe deve suonare come un'opinione.
    static func ipotesi(_ s: String) -> Bool {
        s.hasSuffix("?") || ScriptParser.find(#"\b(?:secondo (?:me|noi|voi|te)|forse|ipotes\w*|probabil\w*|potrebbe\w*|vincerebbe\w*|avrebbe\w*|sarebbe\w*|immagin\w*|se si|per me)\b"#, in: ScriptParser.fold(s)) != nil
    }
    static func verdetto(_ s: String) -> Bool { ScriptParser.find(#"\b(?:vinc\w*|batt(?:e|ere)|sconfigg\w*|piu fort[ei]|perde|vittoria)\b"#, in: ScriptParser.fold(s)) != nil }
}
