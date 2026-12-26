import Foundation

// Una domanda "perche'" ha bisogno della frase che risponde, non solo della pagina del soggetto: "Foglia" non dice perche' e' verde, lo dicono "Verde" e "Clorofilla".
// Qui si giudica se una frase risponde proprio a quello che si chiede e, se nelle fonti lette non c'e', si va a cercarla: soggetto e fenomeno insieme, poi le voci collegate
// dalle frasi che ci vanno vicino, poi il fenomeno col suo nome. Tutto con l'API ufficiale di Wikipedia, piu' pagine intere per richiesta: al massimo quattro richieste.

/// Una cosa della domanda, con le parole che dicono la stessa cosa.
struct Concetto: Hashable, Sendable {
    var parola: String, radici: [String] = [], nome: String? = nil, colore = false
    /// Con una famiglia nota valgono le sue parole: l'inizio uguale, su parole corte, confonde ("ride" e "riduce", "duro" e "durante").
    func tocca(_ w: String) -> Bool { radici.isEmpty || parola.count >= 7 && w.count >= 7 ? Self.simile(parola, w) || radici.contains { Self.vale($0, w) } || parola.count >= 7 && w.hasSuffix(parola) : w == parola || radici.contains { Self.vale($0, w) } || parola.count >= 7 && w.hasSuffix(parola) }     // "geomagnetico"
    /// "verd*" = comincia cosi'; senza asterisco la parola intera ("dura" non e' "durante").
    private static func vale(_ r: String, _ w: String) -> Bool { r.hasSuffix("*") ? w.hasPrefix(r.dropLast()) : w == r }
    func dentro(_ w: [String]) -> Bool { w.contains(where: tocca) }

    /// Famiglie di parole italiane comuni che l'inizio uguale non basta a riconoscere ("cadono" e "caduta", "sonno" e "dormire"). `nome` = come si chiama il fenomeno in una enciclopedia.
    private static let famiglie: [(nome: String, radici: [String], colore: Bool)] = """
    verde c: verd* rinverd*
    rosso c: ross* arross*
    blu c: blu bluastr* azzurr* celest*
    giallo c: giall* ingiall*
    nero c: nero nera neri nere anneri* nerastr*
    bianco c: bianc* sbianc* imbianc*
    marrone c: marron* brun* imbrun*
    rosa c: rosa rosat*
    grigio c: grigi* ingrigi*
    scuro c: scur* oscur*
    caduta: cade cadon* cader* cadut* cadent* casca* distacc*
    volo: vola volan* volar* volat* volo voli
    sonno: sonno dorm* addorment* assopi*
    salita: sale salgon* salir* salit* risal* ascen*
    morte: muor* morir* mort*
    visione: vede vedi* vedon* veder* vista visto visiv* vision*
    udito: udir* udit* odon* ascolt* uditiv*
    pianto: piang* pianto lacrim*
    riso: ride ridi* ridon* rider* risat*
    corsa: corre corri* corron* correr* corsa corse
    nuoto: nuot*
    crescita: cresc* accresc*
    rotazione: ruot* rotaz* rotant* gira girano girare giro giri
    calore: cald* calor* riscald* surriscald* scald*
    freddo: fredd* raffredd*
    congelamento: gela gelan* gelar* gelat* gelo gelid* congel* ghiacci*
    puntura: punge pungi* pungo* punger* puntur*
    morso: morde mordi* mordon* morder* morso morsi
    odore: odor* puzz* maleodor* profum* olfatt*
    sapore: sapor* gusto gusti gustat*
    durezza: duro dura duri dure durezz* rigid*
    acidità: acid*
    trasparenza: traspar*
    scintillazione: tremol* scintill* luccic* sfarfall*
    luminosità: brill* lumin* splend*
    galleggiamento: galleggi* affond*
    solubilità: sciolg* sciogl* solubil* dissol*
    fusione: fonde fondon* fonder* fuso fusi fusa fuse fusion*
    miscela: mescol* miscel* miscib* immiscib*
    riproduzione: moltiplic* riprodu* duplic* replica* replich*
    movimento: muov* moto moti moviment*
    esplosione: esplo* scoppi*
    dolore: dolor* dolent* dolg*
    resistenza: resist*
    mutazione: muta mutano mutar* mutaz* cambia* evolv*
    ingrandimento: ingrand*
    suono: suon* rumor* sonor*
    migrazione: migra*
    respirazione: respir*
    corrosione: arruggin* ruggin* corros* ossida* intacc* inattaccab*
    vibrazione: trema tremano tremar* vibr* scuot*
    evaporazione: evapor*
    ebollizione: bolle bollon* bollir* bollent* ebolliz*
    attrazione: attrae attir* attrag* attraz*
    terra: terra terrestr*
    sole: sole solar*
    luna: luna lunar*
    mare: mare mari marin*
    sangue: sangue sanguign* ematic*
    cuore: cuore cuori cardiac*
    occhio: occhi occhio ocular*
    pelle: pelle pelli cutane* epiderm*
    osso: osso ossa osse*
    dente: dente denti dental* dentari*
    stella: stella stelle stellar*
    naso: naso nasal* nasi
    foglia: foglia foglie fogliar* fogliam*
    sfericità: rotond* tond* sfera sfere sferic*
    adesione: attacc* aderi* aderen* adesi* incoll* appiccic*
    """.split(separator: "\n").map { r in
        let p = r.split(separator: ":"), testa = p[0].split(separator: " ").map(String.init)
        return (testa[0], p[1].split(separator: " ").map(String.init), testa.count > 1)
    }
    /// Parole che non dicono niente da cercare: "vengono i crampi" chiede dei crampi.
    private static let vuote: Set<String> = Set("formano forma formarsi formare vengono viene venire avvengono avviene succede succedono diventano diventa diventare riesce riescono abbiamo hanno resta restano sembra sembrano proprio invece piu cosi fatto fanno fare ai bisogno servono serve".split(separator: " ").map(String.init))

    /// "metallo" e "metalli", non "metallo" e "meta'".
    static func simile(_ a: String, _ b: String) -> Bool { ScriptParser.sameWord(a, b) && (a == b || Double(a.commonPrefix(with: b).count) >= 0.6 * Double(max(a.count, b.count))) }
    static func di(_ domanda: String) -> [Concetto] {
        let k = Grounding.keywords(domanda), piene = k.filter { !vuote.contains($0) }
        return (piene.isEmpty ? k : piene).map(uno)
    }
    static func uno(_ p: String) -> Concetto {
            let f = famiglie.first { x in x.radici.contains { vale($0, p) } }
            return Concetto(parola: p, radici: f?.radici ?? [], nome: f?.nome, colore: f?.colore ?? false)
    }

    /// Che cosa si chiede: il verbo ("resistono"), o quello che sta dopo "e'", "ha", "diventa" ("verdi", "campo magnetico"). nil = si chiede solo come nasce una cosa ("vengono le carie").
    /// In italiano davanti a un nome c'e' quasi sempre un articolo o una preposizione, davanti a un verbo no.
    static func fenomeno(_ domanda: String, _ c: [Concetto]) -> Concetto? {
        let w = ScriptParser.words(domanda), copule: Set<String> = ["e", "sono", "ha", "hanno", "sembra", "sembrano", "diventa", "diventano", "resta", "restano", "appare", "appaiono"]
        let brevi: Set<String> = ["il", "lo", "la", "l", "i", "gli", "le", "un", "uno", "una", "cosi", "piu", "tanto", "molto", "sempre", "davvero", "non", "di", "colore", "bisogno"], prep: Set<String> = ["di", "del", "dello", "della", "dell", "dei", "degli", "delle", "in", "nel", "nella", "a", "al", "alla", "con", "da", "dal", "dalla", "per", "quando", "se", "come", "su", "sul", "sulla", "d", "sotto", "sopra", "prima", "invece", "e"]
        func concetto(_ x: String) -> Concetto? { c.first { $0.parola == x } }
        // "come fa una lente a ingrandire"
        if w.count > 3, w[0] == "come", ["fa", "fanno"].contains(w[1]), let a = w.indices.dropFirst(3).first(where: { w[$0] == "a" || w[$0] == "ad" }) { if let x = w[(a + 1)...].lazy.compactMap(concetto).first { return x } }
        if let i = w.indices.dropFirst().first(where: { copule.contains(w[$0]) && !["ci", "si"].contains(w[$0 - 1]) && $0 > 1 }) {
            let dopo = w[(i + 1)...].drop { brevi.contains($0) }.prefix { !prep.contains($0) }
            if let x = dopo.reversed().lazy.compactMap(concetto).first { return x }
        }
        let clitici: Set<String> = ["si", "non", "ci", "ne", "mi", "ti", "vi", "lo"]
        var trovato: Concetto?
        for i in w.indices.dropFirst(2) {
            guard let x = concetto(w[i]), w[i].range(of: #"(?:a|e|ono|ano|iamo)$"#, options: .regularExpression) != nil else { continue }
            if clitici.contains(w[i - 1]) || concetto(w[i - 1]) != nil && c.first?.parola != w[i] { trovato = x }
        }
        // "perche' sudiamo?", "perche' arrossiamo?"
        return trovato ?? (c.count == 1 && w.count > 1 && w.last == c[0].parola && w[w.count - 2] == "perche" ? c[0] : nil)
    }
}

/// Quanto una frase risponde a una domanda precisa.
struct Risposta {
    let concetti: [Concetto], fine: Concetto?, origine: Bool, nega: Bool, diOpere: Bool
    /// "Come si forma un fulmine?": risponde solo una frase che dice come si forma, non una su che cosa provoca o da che dipende la sua forma.
    let siForma: Bool
    /// "la pelle d'oca", "il mal di testa": due parole che insieme dicono una cosa sola. Una frase che le ha lontane ("oca... la pelle") parla d'altro.
    let insieme: (nome: String, re: String)?
    private let domanda: Set<String>
    init(_ domanda: String) {
        concetti = Concetto.di(domanda)
        let f = Concetto.fenomeno(domanda, concetti)
        fine = f ?? concetti.first
        origine = f == nil
        diOpere = SceltaFatti.chiedeOpere(domanda)
        let w = ScriptParser.words(domanda)
        nega = w.contains { ["non", "mai"].contains($0) }
        self.domanda = Set(w)
        siForma = origine && ScriptParser.fold(domanda).range(of: #"^(?:come|perche|da dove|dove) (?:mai )?(?:si |ci )?(?:form|nasc|origin|crea|svilupp|gener|vien)"#, options: .regularExpression) != nil && ScriptParser.fold(domanda).range(of: #"\b(?:si form|si crea|si svilupp|si gener|nasc|origin)"#, options: .regularExpression) != nil
        let c = concetti
        insieme = origine && c.count == 2 ? w.indices.dropFirst().dropLast().first { i in ["d", "di"].contains(w[i]) && w[i - 1] == c[0].parola && w[i + 1] == c[1].parola }.map { i in (nome: w[i - 1] + (w[i] == "d" ? " d'" : " di ") + w[i + 1], re: "\\b" + w[i - 1] + "\\W+" + w[i] + "\\W+" + w[i + 1] + "\\b") } : nil
    }
    /// Di chi si chiede: la prima cosa nominata che non e' il fenomeno.
    var soggetto: Concetto? { origine ? nil : concetti.first { $0 != fine } }
    private static let mito = #"\b(?:astrolog\w*|zodiac\w*|istrionismo|etimolog\w*|latino|greco|parola|termine|leggenda|mito|credenza|si credeva|si riteneva|erroneamente|falso|romanzo|film|canzone|album|partito|squadra|stemma|bandiera|simbol\w*|associat[oaie] (?:a|al|alla|con)|assimilabil\w*|come se|puo essere (?:vist|considerat|immaginat|paragonat)[oa])\b"#
    /// Parole che legano causa ed effetto, con quanto sono chiare. `dopo` = l'effetto viene dopo ("la clorofilla RENDE verdi le foglie"); se no sta prima ("le foglie sono verdi PERCHE'...").
    private static let legami: [(re: NSRegularExpression, dopo: Bool, forza: Double)] = [
        (#"\b(?:perche|poiche|siccome|giacche|dal momento che|visto che|in quanto|dovut[oaie]|dipend(?:e|ono) da\w*|a causa|causat[oaie]|provocat[oaie]|generat[oaie] da\w*|per via|per effetto|grazie a\w*|in seguito a\w*|a seguito|deriva(?:no)? da\w*|(?:e|sono) (?:la |una )?conseguenza|ha(?:nno)? origine|originat[oaie]|a[d]? opera)\b"#, false, 1),
        (#"\b(?:quando|attraverso|mediante|tramite|per mezzo|per opera|prodott[oaie] da\w*)\b"#, false, 0.6),
        (#"\b(?:caus(?:a|ano|ando)|provoc(?:a|ano|ando)|rend(?:e|ono|endo)|fa si che|fanno si che|responsabil\w*|di conseguenza|da(?:nno)? origine|determina(?:no|ndo)?|conferi\w*)\b"#, true, 1),
        (#"\b(?:quindi|percio|pertanto|cosi (?:da|che)|in modo (?:da|che)|permett\w*|consent\w*|serv(?:e|ono) (?:a|per)|lo scopo|la funzione|produc(?:e|ono|endo)|genera(?:no|ndo)?|imped\w*|evita\w*|fa(?:nno)? (?=\w+(?:are|ere|ire)\b)|fino a (?=\w+(?:are|ere|ire)\b)|port(?:a|ano|ando) a\w*)\b"#, true, 0.7),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1, $0.2) }

    /// 0...1: quante cose della domanda ci sono, nella frase o (un po' meno) nel titolo e nella frase di cui e' il seguito.
    func copre(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Double { copre(ScriptParser.content(f.text), ScriptParser.content(f.title), prima.map { ScriptParser.content($0.text) } ?? []) }
    private func copre(_ w: [String], _ t: [String], _ p: [String]) -> Double {
        guard !concetti.isEmpty else { return 0 }
        return concetti.reduce(0.0) { $0 + ($1.dentro(w) ? 1 : $1.dentro(t) ? 0.8 : $1.dentro(p) ? 0.5 : 0) } / Double(concetti.count)
    }
    /// Quanto va vicino a rispondere, anche se il motivo non c'e': serve a scegliere quali voci collegate aprire.
    func vicino(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Double {
        copre(f, prima: prima) * 2 + (fine?.dentro(ScriptParser.content(f.text)) == true ? 0.3 : 0) + (SceltaFatti.diceIlMotivo(f.text) ? 1 : 0) - scarto(f)
    }
    private static let nasce = #"\b(?:si (?:form\w+|crea\w*|svilupp\w+|gener\w+|origin\w+|produc\w+|innesc\w+|condens\w+)|formar(?:e|si|lo|la|li|le)|(?:da|danno|ha|hanno|dando) (?:origine|luogo)|formazione|(?:viene|vengono|e|sono) (?:format|creat|generat|prodott|originat|innescat)[oaie]|nasc(?:e|ono|ere|ita)|cristallizz\w+|solidific\w+|condens\w+)\b"#
    /// La voce di un caso solo, con un nome proprio o un numero ("Volo Malaysia Airlines 370", "Disastro aereo di Tenerife"): racconta quello, non spiega la cosa in generale.
    func casoSolo(_ titolo: String) -> Bool {
        let nudo = String(titolo.prefix { $0 != "(" }), w = nudo.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let suoi = w.dropFirst().filter { $0.first?.isUppercase == true || $0.first?.isNumber == true }.filter { !domanda.contains(ScriptParser.fold($0)) }
        // "Filippo Neri" per gli pneumatici neri: una persona o un posto, tutto con la maiuscola
        if w.count >= 2, w.allSatisfy({ $0.first?.isUppercase == true }), !w.allSatisfy({ domanda.contains(ScriptParser.fold($0)) }) { return true }
        if suoi.isEmpty { return false }
        return suoi.count >= 2 || suoi.contains { $0.first?.isNumber == true } || ScriptParser.fold(nudo).range(of: #"^(?:volo|incidente|disastro|collisione|attentato|naufragio|battaglia|strage|esplosione|incendio|terremoto|alluvione|eruzione|epidemia)\b"#, options: .regularExpression) != nil
    }
    private func scarto(_ f: Grounding.Fact) -> Double {
        let t = ScriptParser.fold(f.text)
        var v = 0.004 * Double(max(0, f.text.count - 200))
        if SceltaFatti.parlaDiStoria(f.text) { v += 0.8 }
        if casoSolo(f.title) { v += 1.2 }
        // l'origine della parola tra parentesi non dice niente contro la frase
        if t.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression).range(of: Self.mito, options: .regularExpression) != nil { v += 1 }
        if SceltaFatti.senzaNome(f.text) { v += 0.6 } else if SceltaFatti.appesa(f.text) { v += 0.2 }
        // come si evita o si cura non e' perche' viene
        if origine, t.range(of: #"\b(?:cur(?:a|ano|are)|terapi\w*|trattament[oi]|farmac\w*|vaccin\w*|rimedi\w*|prevenzione|preven(?:ire|gono)|ridurre|bloccare|combattere)\b"#, options: .regularExpression) != nil { v += 1 }
        // comincia col verbo: di chi parla lo diceva la frase prima
        if t.range(of: #"^(?:puo|possono|e|ha|sono|hanno|viene|vengono|si)\b"#, options: .regularExpression) != nil { v += 0.3 }
        // "a causa di queste differenze": quali, non si sa
        if t.range(of: #"\b(?:a causa|per via|grazie|dovut[oaie]|per effetto) (?:di |a |alla |al )?(?:quest|tal[ei]\b)"#, options: .regularExpression) != nil { v += 0.4 }
        return v
    }
    static let basta = 2.2, ottima = 2.8
    /// nil = non dice perche' succede proprio quello che si chiede. Il fenomeno deve stare dalla parte dell'effetto, e dalla parte della causa ci deve essere qualcosa che la domanda non dice gia'.
    /// "Le piante verdi producono il cibo" nomina il verde ma non lo spiega.
    func voto(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Double? {
        guard f.text.count < 330, let fine else { return nil }
        let t = ScriptParser.fold(f.text)
        if siForma, t.range(of: Self.nasce, options: .regularExpression) == nil { return nil }
        if let x = insieme, (t + " | " + ScriptParser.fold(f.title)).range(of: x.re, options: .regularExpression) == nil { return nil }
        let titolo = ScriptParser.content(f.title), sopra = SceltaFatti.continua(f.text) ? prima.map { ScriptParser.content($0.text) } ?? [] : []     // la frase prima conta solo se questa ne e' il seguito
        let tutte = ScriptParser.content(t)
        let dellaCosa = origine && concetti.allSatisfy { $0.dentro(titolo) }     // la voce della cosa chiesta: "A causarla sono i batteri"
        guard dellaCosa || concetti.contains(where: { $0.dentro(tutte) }), fine.dentro(tutte) || fine.dentro(titolo) else { return nil }
        let r = NSRange(t.startIndex..., in: t)
        var meglio = 0.0
        for (re, dopo, forza) in Self.legami { for m in re.matches(in: t, range: r) {
            guard let q = Range(m.range, in: t) else { continue }
            let a = String(t[..<q.lowerBound]), b = String(t[q.upperBound...])
            var effetto = dopo ? b : a, causa = dopo ? a : b
            // "Poiche' la clorofilla assorbe il rosso, le foglie sono verdi": il legame apre la frase, l'effetto viene dopo la virgola
            if !dopo, ScriptParser.content(a).count < 2 { guard let v = b.firstIndex(of: ",") else { continue }; causa = String(b[..<v]); effetto = String(b[b.index(after: v)...]) }
            let e = ScriptParser.content(effetto), vicino = dopo ? Array(e.prefix(10)) : Array(e.suffix(12)), c = ScriptParser.content(causa)
            guard fine.dentro(vicino) || fine.dentro(titolo) && (origine || (soggetto ?? fine).dentro(vicino)) else { continue }
            guard c.filter({ x in !concetti.contains { $0.tocca(x) } }).count >= 1 else { continue }
            var v = copre(vicino, titolo, sopra + tutte) * 2 + forza + (fine.dentro(vicino) ? 0.3 : 0)
            // la domanda afferma, la frase nega (o il contrario): parla d'altro
            if ScriptParser.words(effetto).suffix(dopo ? 200 : 12).prefix(dopo ? 10 : 12).contains(where: { ["non", "nessun", "mai"].contains($0) }) != nega { v -= 1 }
            // il fenomeno lo dice solo il titolo: la frase puo' spiegare un'altra cosa della stessa voce
            if !origine, !fine.dentro(tutte) { v -= 0.5 }
            // la voce di quelli che non lo fanno ("Uccelli non volatori")
            if !nega, ScriptParser.words(f.title).contains("non") { v -= 1 }
            meglio = max(meglio, v)
        } }
        // di che cosa e' fatto il soggetto chiesto: una sola cosa chiesta, e la frase dice come si forma
        if origine, concetti[0].dentro(tutte) || concetti[0].dentro(titolo), t.range(of: #"\b(?:derivant[ei] da\w*|a causar\w* (?:e|sono)|(?:causat|provocat|dovut)[oaie] (?:\w+ )?(?:da|a)\w*|si (?:form|svilupp|gener|verific)(?:a|ano)|formazione|nasc(?:e|ono)|avvien(?:e|gono)|(?:e|sono) (?:format|provocat|causat|prodott)[oaie])\b"#, options: .regularExpression) != nil { meglio = max(meglio, copre(tutte, titolo, sopra) * 2 + (concetti[0].dentro(tutte) ? 0.6 : 0.3)) }
        guard meglio > 0 else { return nil }
        // la voce della cosa chiesta vale di piu'; quella di un'altra cosa ("Te'" per le foglie verdi) solo se la frase nomina tutto quello che si chiede
        let nelTitolo = concetti.filter { $0.dentro(titolo) }.count
        let v = meglio - scarto(f) + (nelTitolo > 0 ? min(0.4, 0.2 * Double(nelTitolo)) : concetti.count > 1 && concetti.allSatisfy { $0.dentro(tutte) } ? -0.3 : concetti.count > 1 ? -0.5 : -1)
            - (soggetto.map { $0.dentro(tutte) || $0.dentro(titolo) || $0.dentro(sopra) } ?? true ? 0 : concetti.contains { c in c.dentro(ScriptParser.content(String(f.title.prefix { $0 != "(" }))) } ? 0.25 : 0.6)     // spiega la stessa cosa di un altro: i virus per i batteri. Meno grave nella voce di una delle cose chieste: "Verde" dice "le piante", "Odore" non nomina il naso
        return v >= Self.basta ? v : nil
    }
    func risponde(_ f: Grounding.Fact, prima: Grounding.Fact? = nil) -> Bool { voto(f, prima: prima) != nil }
    /// Le frasi che rispondono, la migliore per prima, con la loro posizione.
    func migliori(_ l: [Grounding.Fact]) -> [(i: Int, voto: Double)] {
        let no = diOpere ? [] : SceltaFatti.opere(l)
        return l.indices.compactMap { i -> (i: Int, voto: Double)? in
            no.contains(l[i].article) ? nil :
            voto(l[i], prima: Self.prima(l, i)).map { (i, $0) }
        }.sorted { $0.voto != $1.voto ? $0.voto > $1.voto : $0.i < $1.i }
    }
    /// Si puo' smettere di cercare: una frase risponde bene, e viene dalla voce di una delle cose chieste. La storia di un'altra malattia che nomina le zanzare non basta. Una voce aperta perche' la cita la frase piu' vicina ("Clorofilla" per le foglie verdi) vale lo stesso.
    func trovata(_ l: [Grounding.Fact], collegate: Bool = false) -> Bool {
        migliori(l).contains { m in
            let w = ScriptParser.content(l[m.i].title)
            return m.voto >= Self.ottima && collegate || m.voto >= Self.ottima && 2 * w.filter { x in concetti.contains { $0.tocca(x) } }.count >= w.count
        }
    }
    static func prima(_ l: [Grounding.Fact], _ i: Int) -> Grounding.Fact? { i > 0 && l[i - 1].article == l[i].article && l[i - 1].index == l[i].index - 1 ? l[i - 1] : nil }
}

/// Il testo di una voce come lo scrive chi la compila: le frasi pulite e le voci a cui rimandano. Cosi' una richiesta porta molte pagine intere coi loro collegamenti.
enum Wikitesto {
    struct Pagina: Sendable { var testo: String, legami: [(detto: String, voce: String)] }
    /// Modelli che nel testo non si vedono; quelli con un valore dentro (misure, formule) lasciano un segno e la frase non si usa: mai un numero perso.
    private static let invisibili = ["cita", "sfn", "nota", "senza fonte", "citazione necessaria", "webarchive", "portale", "interprogetto", "controllo di autorit", "collegamenti esterni", "nota disambigua", "tassobox", "p", "s", "f", "nn", "c", "chiarire", "non chiaro", "treccani", "tmp", "infobox", "torna a", "avvisounicode", "dead link", "clear", "div col", "div col end", "references"]
    static let segno = "\u{FFFC}"
    private static let segnoVoce = "\u{E000}"

    static func leggi(_ grezzo: String) -> Pagina {
        var s = grezzo.replacingOccurrences(of: #"(?s)<!--.*?-->"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)<ref[^>]*/>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?is)<ref[^>]*>.*?</ref>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?is)<(math|chem|gallery|timeline|code|syntaxhighlight|score)[^>]*>.*?</\1>"#, with: segno, options: .regularExpression)
        var pila: [(tipo: Character, testo: [UInt8])] = [("t", [])], legami: [(String, String)] = []
        let b = Array(s.utf8), n = b.count
        var i = 0
        func due(_ x: UInt8) -> Bool { i + 1 < n && b[i] == x && b[i + 1] == x }
        func inizioRiga() -> Bool { i == 0 || b[i - 1] == 10 }
        while i < n {
            if due(123) { pila.append(("m", [])); i += 2; continue }                       // {{
            if b[i] == 123, i + 1 < n, b[i + 1] == 124, inizioRiga() { pila.append(("b", [])); i += 2; continue }     // {| tabella
            if due(91) { pila.append(("l", [])); i += 2; continue }                        // [[
            if due(125), pila.last?.tipo == "m" { let x = pila.removeLast(); pila[pila.count - 1].testo += modello(String(decoding: x.testo, as: UTF8.self)).utf8; i += 2; continue }
            if b[i] == 124, i + 1 < n, b[i + 1] == 125, pila.last?.tipo == "b" { pila.removeLast(); i += 2; continue }
            if due(93), pila.last?.tipo == "l" {
                let x = pila.removeLast(), r = legame(String(decoding: x.testo, as: UTF8.self))
                pila[pila.count - 1].testo += r.detto.utf8
                if let v = r.voce, !r.detto.isEmpty { legami.append((r.detto, v)) }
                i += 2; continue
            }
            pila[pila.count - 1].testo.append(b[i]); i += 1
        }
        // un segno mai chiuso: quello che viene dopo resta testo, non sparisce mezza pagina
        while pila.count > 1 { let x = pila.removeLast(); if x.tipo != "b" { pila[pila.count - 1].testo += x.testo } }
        s = String(decoding: pila[0].testo, as: UTF8.self)
        // "Vedi anche: Resistenza agli antibiotici" sotto il titolo di un capitolo: un rimando scelto da chi ha scritto la voce
        let pezzi = s.components(separatedBy: segnoVoce)
        if pezzi.count > 2 { for k in stride(from: 1, to: pezzi.count - 1, by: 2) { legami.append((pezzi[k], pezzi[k])) }; s = stride(from: 0, to: pezzi.count, by: 2).map { pezzi[$0] }.joined() }
        for (p, r) in [(#"\[https?://[^\s\]]+ ?([^\]]*)\]"#, "$1"), (#"'{2,5}"#, ""), (#"(?i)<br ?/?>"#, " "), (#"<[^>\n]{1,200}>"#, ""), (#"(?m)^[*#:;]+ *"#, ""), (#"__[A-Z]+__"#, "")] { s = s.replacingOccurrences(of: p, with: r, options: .regularExpression) }
        for (a, z) in [("&nbsp;", " "), ("\u{A0}", " "), ("&ndash;", "–"), ("&mdash;", "—"), ("&minus;", "−"), ("&amp;", "&"), ("&deg;", "°"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\"")] { s = s.replacingOccurrences(of: a, with: z) }
        return Pagina(testo: s, legami: legami.map { (detto: $0.0, voce: $0.1) })
    }
    private static func legame(_ t: String) -> (detto: String, voce: String?) {
        let p = t.split(separator: "|", omittingEmptySubsequences: false).map(String.init), voce = (p.first ?? "").trimmingCharacters(in: .whitespaces)
        // immagini, categorie, altre lingue: niente
        if voce.contains(":"), !voce.hasPrefix(":") { return ("", nil) }
        let v = String(voce.drop { $0 == ":" }.prefix { $0 != "#" })
        return (p.count > 1 ? p[p.count - 1] : voce, v.isEmpty ? nil : v)
    }
    private static func modello(_ t: String) -> String {
        let p = t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }, nome = (p.first ?? "").lowercased()
        if nome == "vedi anche" { return p.dropFirst().filter { !$0.contains("=") }.map { segnoVoce + $0 + segnoVoce }.joined() }
        if nome == "lang" || nome == "abbr" || nome == "ill", p.count > 1 { return nome == "lang" ? p[p.count - 1] : p[1] }
        if nome.hasPrefix("formatnum:") { return String((p.first ?? "").dropFirst(10)) }
        // {{M|100|ul=°C}}: valore e unita', quando si leggono
        if nome == "m" || nome == "val" {
            let u = p.first { $0.hasPrefix("ul=") || $0.hasPrefix("u=") }.map { String($0.drop { $0 != "=" }.dropFirst()) }, v = p.dropFirst().filter { !$0.contains("=") }
            if v.count == 1, let x = v.first, !x.isEmpty { return x + (u.map { " " + $0 } ?? "") }
            if v.count == 2, let x = v.first, u == nil, v[1].rangeOfCharacter(from: .letters) != nil { return x + " " + v[1] }
            return segno
        }
        if t.contains("\n") || invisibili.contains(where: { nome == $0 || nome.hasPrefix($0 + " ") || $0.count > 3 && nome.hasPrefix($0) }) { return "" }
        return segno
    }
}

/// Cerca la frase che risponde quando le fonti lette non ce l'hanno.
enum Approfondisci {
    struct Letta: Sendable { var titolo: String, url: String, frasi: [String], capitoli: [String], legami: [(detto: String, voce: String)]
        /// Il nome con cui la si e' chiesta, se la voce si chiama in un altro modo ("Livido" -> "Ecchimosi").
        var alias = "" }
    static let massimoRichieste = 4

    private struct Risp: Decodable {
        struct Q: Decodable { let pages: [P]?; let redirects: [V]? }
        struct V: Decodable { let from: String; let to: String }
        struct P: Decodable { let title: String; let index: Int?; let revisions: [R]?; let ns: Int? }
        struct R: Decodable { struct S: Decodable { struct M: Decodable { let content: String? }; let main: M }; let slots: S }
        let query: Q?
    }
    /// Pagine intere in una richiesta sola: quelle di una ricerca, o quelle con questi titoli.
    static func pagine(_ cosa: [String: String], lingua: String = "it", rete: ReteFonti) async -> [Letta] {
        guard let d = await Grounding.query(lingua, ["prop": "revisions", "rvprop": "content", "rvslots": "main"].merging(cosa) { _, b in b }, rete: rete) else { return [] }
        return leggi(d, lingua: lingua)
    }
    static func leggi(_ d: Data, lingua: String = "it") -> [Letta] {
        guard let r = try? JSONDecoder().decode(Risp.self, from: d), let p = r.query?.pages else { return [] }
        return p.sorted { ($0.index ?? 0) < ($1.index ?? 0) }.compactMap { x in
            guard x.ns ?? 0 == 0, let w = x.revisions?.first?.slots.main.content, w.count > 200, w.range(of: #"(?i)\{\{\s*disambigua|#(?:redirect|rinvia)"#, options: .regularExpression) == nil else { return nil }
            let t = Wikitesto.leggi(w), via = x.title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            var frasi: [String] = [], capitoli: [String] = [], capitolo = "", corpo = ""
            func chiudi() { let f = Grounding.sentences(corpo).filter { !$0.contains(Wikitesto.segno) }; frasi += f; capitoli += f.map { _ in capitolo }; corpo = "" }
            for riga in Fiducia.pulisci(t.testo).testo.split(whereSeparator: \.isNewline) {
                guard riga.hasPrefix("=") else { corpo += riga + "\n"; continue }
                chiudi(); capitolo = riga.trimmingCharacters(in: CharacterSet(charactersIn: "= "))
                if ["note", "bibliografia", "voci correlate", "altri progetti", "collegamenti esterni", "nella cultura di massa"].contains(capitolo.lowercased()) { corpo = ""; break }
            }
            chiudi()
            return frasi.isEmpty ? nil : Letta(titolo: x.title, url: "https://\(lingua).wikipedia.org/wiki/" + via, frasi: Array(frasi.prefix(400)), capitoli: Array(capitoli.prefix(400)), legami: t.legami, alias: (r.query?.redirects ?? []).first { $0.to == x.title }?.from ?? "")
        }
    }
    static func ricerca(_ parole: String) -> [String: String] { ["generator": "search", "gsrsearch": String(parole.prefix(200)), "gsrlimit": "8"] }

    /// Le parole da cercare, in ordine: soggetto e fenomeno col suo nome ("batteri resistenza antibiotici"), poi le parole della domanda.
    static func ricerche(_ domanda: String) -> [String] {
        let r = Risposta(domanda)
        guard let u = r.fine else { return [] }
        let dette = r.concetti.map(\.parola)
        let nomi = r.concetti.map { !r.origine && $0 == u && !$0.colore ? $0.nome ?? $0.parola : $0.parola }
        let a = nomi + (u.colore ? ["colore"] : []), b = dette + (u.colore ? ["pigmento"] : r.origine ? ["causa"] : a == dette ? ["perché"] : [])
        return a == b ? [a.joined(separator: " ")] : [a.joined(separator: " "), b.joined(separator: " ")]
    }

    /// Le voci da aprire: quelle collegate dalle frasi che vanno piu' vicino alla risposta.
    static func collegate(_ p: [Letta], _ r: Risposta, gia: Set<String>) -> [String] {
        var punti: [String: Double] = [:]
        // una voce che porta nel nome due cose della domanda ("Resistenza agli antibiotici") e' quella che si cerca, dovunque sia citata
        for x in p { for l in x.legami {
            let w = ScriptParser.content(l.voce), n = r.concetti.filter { $0.dentro(w) }.count, voce = l.voce.prefix(1).uppercased() + l.voce.dropFirst()
            if n >= 2 || n == 1 && w.count <= 2 && r.fine?.dentro(w) == true && r.fine?.colore != true, !gia.contains(ScriptParser.fold(voce)), !p.contains(where: { $0.titolo == voce }) { punti[voce] = Double(n * 8 - w.count) }
        } }
        for x in p {
            var fatti: [Grounding.Fact] = []
            for (i, s) in x.frasi.enumerated() { fatti.append(.init(title: Grounding.cleanTitle(x.titolo), text: s, article: 0, index: i, url: x.url)) }
            for i in fatti.indices {
                let c = r.copre(fatti[i], prima: Risposta.prima(fatti, i)), v = r.vicino(fatti[i], prima: Risposta.prima(fatti, i))
                guard c >= 0.5, v >= 1.3, r.concetti.contains(where: { $0.dentro(ScriptParser.content(fatti[i].text)) }) else { continue }
                var visti: Set<String> = []
                for l in x.legami where l.detto.count >= 4 && fatti[i].text.contains(l.detto) {
                    let voce = l.voce.prefix(1).uppercased() + l.voce.dropFirst()
                    guard !gia.contains(ScriptParser.fold(voce)), voce.first?.isNumber == false, visti.insert(voce).inserted else { continue }
                    punti[voce, default: 0] += v * v * (r.concetti.contains { $0.dentro(ScriptParser.content(voce)) } ? 1.5 : 1)
                }
            }
        }
        return punti.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(6).map(\.key)
    }

    /// Dalle pagine nuove entra solo cio' che serve: tutto se la voce e' quella del soggetto, se no le frasi che rispondono con quelle accanto.
    static func utili(_ p: [Letta], _ r: Risposta, da base: Int) -> [Grounding.Fact] {
        var out: [Grounding.Fact] = [], n = base
        let da = Provenienza(sito: "Wikipedia", host: "it.wikipedia.org", tipo: .enciclopedia, punti: 78, lingua: "it", libera: true)
        for x in p {
            let f = x.frasi.enumerated().map { Grounding.Fact(title: Grounding.cleanTitle(x.titolo), text: $1, article: n, index: $0, url: x.url, da: da) }
            guard !SceltaFatti.opere(f).contains(n) else { continue }
            var tieni: Set<Int> = []
            // il titolo del capitolo dice di che si parla: "Resistenza" dentro la voce "Antibiotico"
            let conCapitolo = f.enumerated().map { k, y in Grounding.Fact(title: y.title + " " + x.alias + " " + x.capitoli[k], text: y.text, article: y.article, index: y.index, url: y.url) }
            // la voce che porta nel nome due cose della domanda ("Resistenza agli antibiotici") si legge anche dall'inizio
            let giusta = r.concetti.filter { $0.dentro(ScriptParser.content(x.titolo + " " + x.alias)) }.count >= min(2, r.concetti.count)
            if giusta { tieni.formUnion(0..<min(4, f.count)) }
            for m in r.migliori(conCapitolo).prefix(giusta ? 6 : 3) { tieni.formUnion((max(0, m.i - 1)...min(f.count - 1, m.i + 2))) }
            guard !tieni.isEmpty else { continue }
            let nuda = !r.migliori(f).isEmpty, altro = x.alias.isEmpty ? "" : ScriptParser.overlap(x.alias, r.concetti.map(\.parola).joined(separator: " ")) ? x.alias.lowercased() : ""
            out += tieni.sorted().map { k in nuda || x.capitoli[k].isEmpty && altro.isEmpty ? f[k] : .init(title: f[k].title + " (" + (altro.isEmpty ? x.capitoli[k] : altro) + ")", text: f[k].text, article: n, index: k, url: f[k].url, da: da) }; n += 1
        }
        return out
    }

    /// "lividi" -> livido, livide: i titoli delle voci sono al singolare.
    static func singolari(_ p: String) -> [String] {
        guard p.count > 4, let u = p.last else { return [p] }
        let r = String(p.dropLast())
        switch u {
        case "i": return [p, r.hasSuffix("h") ? String(r.dropLast()) + "o" : r + "o", r + "e"]
        case "e": return [p, r.hasSuffix("h") ? String(r.dropLast()) + "a" : r + "a"]
        default: return [p]
        }
    }

    /// Le frasi in piu'. Ci si ferma appena una risponde bene.
    static func cerca(_ domanda: String, libreria: [Grounding.Fact], rete: ReteFonti = .shared) async -> [Grounding.Fact] {
        let r = Risposta(domanda)
        guard !r.concetti.isEmpty else { return [] }
        var lette: [Letta] = [], richieste = 0, chiesti: Set<String> = []
        let base = (libreria.map(\.article).max() ?? -1) + 1
        func trovata(_ collegate: Bool) -> Bool { r.trovata(utili(lette, r, da: base), collegate: collegate) }
        func aggiungi(_ cosa: [String: String]) async {
            guard richieste < massimoRichieste, !Task.isCancelled else { return }
            richieste += 1
            for x in await pagine(cosa, rete: rete) {
                // gia' letta con un altro nome: si tiene il nome chiesto
                if let k = lette.firstIndex(where: { $0.titolo == x.titolo }) { if !x.alias.isEmpty { lette[k].alias = x.alias } } else { lette.append(x) }
            }
        }
        for q in ricerche(domanda) {
            await aggiungi(ricerca(q))
            if trovata(false) { break }
            let gia = Set((lette.map(\.titolo) + libreria.map(\.title)).map(ScriptParser.fold))
            // la voce del soggetto e quella del fenomeno, chieste per nome (un nome che non c'e' non costa niente), e quelle a cui rimandano le frasi piu' vicine
            // il fenomeno senza un nome suo si cerca con la sua parola ("la luce" di "hanno bisogno di luce")
            let nomi = (r.insieme.map { [$0.nome] } ?? []) + r.concetti.prefix(1).flatMap { singolari($0.parola) } + (r.origine ? [] : r.fine.map { $0.nome.map { [$0] } ?? singolari($0.parola) } ?? [])
            let c = (collegate(lette, r, gia: gia) + nomi.filter { !$0.isEmpty }.map { $0.prefix(1).uppercased() + $0.dropFirst() }.filter { !gia.contains(ScriptParser.fold($0)) && !chiesti.contains($0) }).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            chiesti.formUnion(c)
            if !c.isEmpty { await aggiungi(["titles": c.joined(separator: "|"), "redirects": "1"]) }
            if trovata(true) { break }
        }
        return utili(lette, r, da: base)
    }
}
