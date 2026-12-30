import Foundation

extension SchemaVideo.Esito {
    /// Le azioni che si vedono fra una o due cose vere (.fa): `a` = la cosa che cambia, `da` = chi agisce o il posto, `cosa` = quello che non ha una forma sua (aria, acqua, calore). Disegno: lib/cs-azioni.js.
    static let visibili: Set<Self> = [.solleva, .abbassa, .spinge, .tira, .respinge, .entra, .fuori, .comprime, .allarga, .scoppia, .divide, .scalda, .raffredda, .attacca, .stacca, .urta, .preme, .gira, .ferma, .apre, .chiude, .riempie, .svuota, .bagna, .trasferisce, .percorre, .appeso]
    /// Senza la seconda cosa queste non si capiscono.
    static let inDue: Set<Self> = [.respinge, .entra, .attacca, .urta, .ferma, .trasferisce, .percorre, .appeso]
    var contraria: Self? {
        switch self {
        case .solleva: .abbassa; case .abbassa: .solleva; case .spinge: .tira; case .tira: .respinge; case .respinge: .tira; case .entra: .fuori; case .fuori: .entra; case .comprime: .allarga; case .allarga: .comprime
        case .scalda: .raffredda; case .raffredda: .scalda; case .attacca: .stacca; case .stacca: .attacca; case .apre: .chiude; case .chiude: .apre; case .riempie: .svuota; case .svuota: .riempie; case .gira: .ferma; case .ferma: .gira
        default: nil }
    }
}

/// Che cosa succede in una frase, chi lo fa e a che cosa: solo azioni che si possono disegnare. Regole di lingua, nessuna parola di un argomento. Nel dubbio non legge niente: resta la scena di prima.
struct AzioneVisibile: Hashable {
    typealias Nome = LettoreSchema.Nome
    typealias Esito = SchemaVideo.Esito
    var che: Esito, chi: Nome?, cosa: Nome, verbo: Int
    /// Da che parte va chi agisce ("risale e comprime").
    var verso: SchemaVideo.Verso? = nil
    /// Quello che passa o che bagna: "l'inchiostro si trasferisce dal legno al foglio".
    var conChe: Nome? = nil
    /// Detto di passaggio, attaccato al nome: "perni spinti da molle".
    var detto = false

    /// Come regge il verbo: su = chi fa qualcosa a qualcosa; solo = succede alla cosa; entrambi = tutti e due; prende/manda = la cosa entra in chi agisce o ne esce; posto = la cosa e un posto.
    private enum Reggenza { case su, solo, entrambi, prende, manda, posto, colpo, cattura }
    private static let tavola: [(Esito, Reggenza, String)] = [
        (.solleva, .su, #"(?:sollev|innalz|iss)(?:a|ano|are|ava|avano|at[oaie]|ando)|alz(?:a|ano|are|ava|avano|at[oaie])"#), (.solleva, .solo, #"(?:ri)?sal(?:e|gono|ire|iva|ivano|it[oaie])|decoll(?:a|ano|are)"#),
        (.abbassa, .su, #"abbass(?:a|ano|are|ava|avano|at[oaie])"#), (.abbassa, .solo, #"(?:ri)?(?:di)?scend(?:e|ono|ere|eva|evano)|affond(?:a|ano|are|at[oaie])|cad(?:e|ono|ere|eva|evano|ut[oaie])|precipit(?:a|ano|are)"#),
        (.spinge, .su, #"sping(?:e|ono|ere|eva|evano)|spint[oaie]"#), (.tira, .su, #"(?:ri)?tir(?:a|ano|are|ava|avano|at[oaie])|attir(?:a|ano|are|at[oaie])|attra(?:e|ggono|rre|tt[oaie])|trascin(?:a|ano|are|at[oaie])"#), (.respinge, .su, #"resping(?:e|ono|ere)|respint[oaie]"#),
        (.entra, .posto, #"entr(?:a|ano|are|ava|avano|at[oaie])|penetr(?:a|ano|are)"#), (.entra, .cattura, #"(?:infil|inser|introdu)(?:a|i|ano|are|at[oaie]|isc\w+|ire|it[oaie]|ce|cono|rre)"#), (.entra, .prende, #"(?:asp|insp|resp)ir(?:a|ano|are|ava|avano|at[oaie])|risucchi(?:a|ano|are|at[oaie])|assorb(?:e|ono|ire|it[oaie])|ingoi(?:a|ano|are)|inghiott\w+|bev(?:e|ono)"#),
        (.fuori, .posto, #"(?:fuori)?(?:esc(?:e|ono)|usc(?:ire|iva|ivano|it[oaie]))"#), (.fuori, .manda, #"espell(?:e|ono|ere)|espuls[oaie]|emett(?:e|ono|ere)|rilasci(?:a|ano|are|at[oaie])|sput(?:a|ano|are)|spruzz(?:a|ano|are|at[oaie])"#),
        (.comprime, .su, #"(?:com|s)prim(?:e|ono|ere)|compress[oaie]|schiacci(?:a|ano|are|at[oaie])|strizz(?:a|ano|are|at[oaie])|string(?:e|ono|ere)"#),
        (.allarga, .entrambi, #"(?:gonfi|dilat|allarg|allung)(?:a|ano|are|at[oaie])|espand(?:e|ono|ere)|espans[oaie]"#),
        (.scoppia, .entrambi, #"esplod(?:e|ono|ere)|esplos[oaie]|scoppi(?:a|ano|are|at[oaie])|romp(?:e|ono|ere)|rott[oaie]|(?:spezz|spacc|frantum|frammen?t|sbriciol)(?:a|ano|are|at[oaie])"#),
        (.divide, .entrambi, #"(?:sud)?divid(?:e|ono|ere)|(?:sud)?divis[oaie]|separ(?:a|ano|are|at[oaie])"#),
        (.scalda, .entrambi, #"(?:ri)?scald(?:a|ano|are|at[oaie])|bruci(?:a|ano|are|at[oaie])|arrovent(?:a|ano|at[oaie])"#), (.raffredda, .entrambi, #"raffredd(?:a|ano|are|at[oaie])|congel(?:a|ano|are|at[oaie])"#),
        (.attacca, .posto, #"(?:attacc|incoll|appiccic|aggrapp|agganci)(?:a|ano|are|at[oaie])|aderi(?:sce|scono|re)"#), (.attacca, .prende, #"(?:cattur|intrappol)(?:a|ano|are|at[oaie])"#), (.stacca, .posto, #"stacc(?:a|ano|are|at[oaie])"#),
        (.urta, .colpo, #"sbatt(?:e|ono|ere)|colpisc(?:e|ono)|colpit[oaie]|urt(?:a|ano|are|at[oaie])|si scontr(?:a|ano)"#), (.preme, .colpo, #"prem(?:e|ono|ere|ut[oaie])|pigi(?:a|ano|at[oaie])"#),
        (.gira, .entrambi, #"(?:gir|ruot)(?:a|ano|are|ava|avano)"#), (.ferma, .su, #"(?:blocc|ferm|fren)(?:a|ano|are|at[oaie])|trattien(?:e)|trattengono"#),
        (.apre, .entrambi, #"apr(?:e|ono|ire)|apert[oaie]|spalanc(?:a|ano|at[oaie])"#), (.chiude, .entrambi, #"(?:ri)?chiud(?:e|ono|ere)|chius[oaie]"#),
        (.riempie, .entrambi, #"riempi(?:e|ono|re|t[oaie])"#), (.svuota, .entrambi, #"svuot(?:a|ano|are|at[oaie])"#), (.bagna, .su, #"(?:bagn|inzupp)(?:a|ano|are|at[oaie])|inumidi(?:sce|scono|re|t[oaie])"#),
        (.trasferisce, .posto, #"trasferi(?:sce|scono|re|va|vano|t[oaie])"#), (.percorre, .posto, #"(?:cammin|scivol|strisci|rotol)(?:a|ano|are|ava|avano)|corr(?:e|ono|ere)|pass(?:a|ano)"#), (.appeso, .posto, #"appes[oaie]|pend(?:e|ono)"#),
    ]
    /// Quello che si vede senza un disegno suo: lo fa il motore, del suo colore.
    static let sciolte = #"^(?:aria|gas|vapor[ei]|fum[oi]|miscel[ae]|acqua|acque|liquid[oi]|oli[oi]|sangue|inchiostr[oi]|coll[ae]|sabbi[ae]|polver[ei]|calore|fuoco|fiamm[ae]|scoppi[oi]?|esplosion[ei]|benzina|ossigeno|azoto|idrogeno|anidride|vento|venti|lava|magma|fang[oh]i?|latte|schium[ae]|pioggia|scintill[ae]|elettron[ei]|corrente|elettricita|energia|luce|cera|vernice|sal[ei]|zucchero)$"#
    static func sciolta(_ n: Nome?) -> Bool { n.map { ScriptParser.fold($0.testa).range(of: sciolte, options: .regularExpression) != nil } ?? false }

    private static let lega: Set<String> = ["e", "ed", "ma", "poi", "o", "oppure"], apre: Set<String> = ["quando", "mentre", "se", "perche", "che", "cosi", "dove", "finche", "cui", "chi", "poiche", "affinche", "come", "invece"]
    private static let passivi: Set<String> = ["viene", "vengono", "venne", "vennero", "veniva", "venivano", "e", "sono", "era", "erano", "essere", "stato", "stata", "stati", "state", "resta", "restano", "rimane", "rimangono", "fu", "furono"]
    private static let salta: Set<String> = ["si", "gia", "anche", "poi", "subito", "sempre", "ancora", "quasi", "piu", "molto", "tutto", "tutti", "tutte", "tutta", "spesso", "invece", "ha", "hanno", "puo", "possono", "deve", "devono", "dovevano", "doveva", "fa", "fanno", "sta", "stanno", "lo", "la", "li", "le", "l", "lentamente"]
    private static let gruppi: Set<String> = ["fila", "serie", "gruppo", "coppia", "pila", "mazzo", "strato", "paio", "insieme", "parte", "parti", "goccia", "gocce", "pezzo", "pezzi"]

    /// "butta fuori i gas", "va su e giu'", "vanno giu'": l'azione la dice la parola dopo il verbo.
    private static func modo(_ f: [String], _ v: Int, _ fine: (Int, String) -> Bool) -> (Esito, Reggenza, String)? {
        guard v + 1 < f.count, !fine(v, ",;:.!") else { return nil }
        if f[v + 1] == "fuori", f[v].range(of: "^(?:butt|mand|sping|port|spar|cacci|tir)(?:a|ano|e|ono)$", options: .regularExpression) != nil { return (.fuori, .manda, "") }
        if ["va", "vanno", "torna", "tornano"].contains(f[v]) { if f[v + 1] == "su" || f[v + 1] == "in" && v + 2 < f.count && f[v + 2] == "alto" { return (.solleva, .solo, "") }; if f[v + 1] == "giu" { return (.abbassa, .solo, "") } }
        return nil
    }
    /// Tutte le azioni che la frase dice davvero, nell'ordine in cui le dice.
    static func leggi(_ frase: String) -> [AzioneVisibile] {
        guard !frase.trimmingCharacters(in: .whitespaces).hasSuffix("?") else { return [] }
        let L = LettoreSchema(frase), f = L.f
        func fine(_ i: Int, _ s: String) -> Bool { L.grezze[i].last.map { s.contains($0) } ?? false }
        func fine(_ i: Int) -> Bool { fine(i, ",;:.!") }
        func vero(_ i: Int, _ w: String) -> Bool { f[i] == w && (w != "e" || ControlloScena.norma(L.grezze[i]) == "e") }
        func congiunge(_ i: Int) -> Bool { lega.contains(f[i]) && vero(i, f[i]) }
        // "una fila di piccoli perni": conta la cosa. "dei freni" a inizio di un pezzo: e' "alcuni freni", non "dei"
        let N: [Nome] = L.nomi.map { n in
            var n = n
            // "Prima il pistone": quando, non dove. "Il pistone risale": il verbo non fa parte del nome
            if n.prep == "no", ["prima", "dopo", "poi"].contains(f[n.da]) { n.prep = "" }
            if let k = (n.h + 1..<n.a + 1).first(where: { j in f[j].range(of: "[ts][oaie]$", options: .regularExpression) == nil && tavola.contains { f[j].range(of: "^(?:" + $0.2 + ")$", options: .regularExpression) != nil } }) { n.a = k - 1; n.testo = L.grezze[n.h..<k].joined(separator: " ").replacingOccurrences(of: "' ", with: "'") }
            if gruppi.contains(f[n.h]), let d = (n.h + 1..<min(f.count, n.h + 3)).first(where: { ["di", "d", "dei", "del", "della", "degli", "delle", "dell"].contains(f[$0]) }), !fine(n.h), let m = (d + 1..<min(f.count, d + 4)).first(where: { j in !["piccoli", "piccole", "grandi", "tanti", "tante", "molti", "due", "tre"].contains(f[j]) && f[j].count > 2 }) {
                n.testa = f[m]; n.testo = L.grezze[m].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()'")); n.h = m; n.a = max(n.a, m)
            }
            if n.prep == "di", ["dei", "degli", "delle"].contains(f[n.da]), n.da == 0 || fine(n.da - 1) || congiunge(n.da - 1) || apre.contains(f[n.da - 1]) || LettoreSchema.base[f[n.da - 1]] == "a" { n.prep = n.da > 0 && LettoreSchema.base[f[n.da - 1]] == "a" ? "a" : "" }
            return n
        }
        func tanti(_ n: Nome) -> Bool? { let a = f[n.da]; if ["i", "gli", "le", "dei", "degli", "delle", "due", "tre", "molti", "molte", "tutti", "tutte", "tante", "tanti", "sue", "suoi"].contains(a) { return true }; if ["il", "lo", "la", "un", "uno", "una", "ogni", "questo", "questa"].contains(a) { return false }; return nil }
        func occupa(_ i: Int) -> Nome? { N.first { $0.h == i } }
        var out: [AzioneVisibile] = [], prima: (S: Nome?, v: Int)? = nil
        for v in f.indices where occupa(v) == nil || v > 0 && ["si", "ci", "non", "e", "viene", "vengono"].contains(f[v - 1]) {
            let w = f[v]
            guard let (che0, regge0, _) = Self.modo(f, v, fine) ?? tavola.first(where: { w.range(of: "^(?:" + $0.2 + ")$", options: .regularExpression) != nil }) else {
                // un verbo che non si disegna: chi lo fa resta il soggetto di quello che segue
                if w.range(of: "(?:ano|ono)$", options: .regularExpression) != nil || L.fatti.contains(v) || ["fa", "fanno", "va", "vanno", "ha", "hanno", "c'e"].contains(w), let s = N.last(where: { $0.h < v && $0.prep.isEmpty && $0.h > (prima?.v ?? -1) }) { prima = (s, v) }
                continue
            }
            var che = che0, regge = regge0
            let nudo = v > 0 ? f[v - 1] : ""
            // "nella stretta", "di spinta": un nome
            if v > 0, !fine(v - 1), LettoreSchema.base[nudo] != nil || ["il", "un", "uno", "una", "gli", "i", "ogni"].contains(nudo) { continue }
            // indietro: ausiliari, "si", pronomi, "non"
            var i = v - 1, si = false, passivo = false, avere = false, fare = false, puo = false, nega = false, pron: String? = nil
            while i >= 0, i >= v - 5, !fine(i) {
                if ["non", "mai", "senza", "nessuno", "nessun", "nessuna", "ne'", "neanche", "nemmeno", "smette", "smettono", "evita", "evitano", "impedisce", "impediscono", "quasi", "poco"].contains(f[i]) { nega = true }
                else if f[i] == "si" { si = true } else if passivi.contains(f[i]), f[i] != "e" || !vero(i, "e") { passivo = true } else if ["ha", "hanno"].contains(f[i]) { avere = true } else if ["fa", "fanno"].contains(f[i]) { fare = true }
                else if ["puo", "possono", "deve", "devono", "dovevano", "doveva"].contains(f[i]) { puo = true }
                else if i == v - 1, ["lo", "la", "li", "le", "l"].contains(f[i]) { pron = f[i] } else if !salta.contains(f[i]) && !f[i].hasSuffix("mente") { break }
                i -= 1
            }
            // tutta la frase intorno: "nessuna cosa lo ferma", "senza rompersi"
            let capo = (f.indices.last { $0 < v && (fine($0) || congiunge($0)) } ?? -1) + 1
            nega = nega || f[capo..<v].contains { ["non", "senza", "nessun", "nessuno", "nessuna", "neanche", "nemmeno", "mai", "quasi", "almeno"].contains($0) && !["almeno", "quasi"].contains($0) }
            // "non i tagli", "poco" dopo il verbo
            nega = nega || v + 1 < f.count && ["poco", "mai", "male"].contains(f[v + 1])
            let infinito = w.range(of: "(?:are|ere|ire|rre)$", options: .regularExpression) != nil, participio = w.range(of: #"(?:[aiu]t|int|ess|ett|att|ott|os|ert|us|is|es|ans|uls)[oaie]$"#, options: .regularExpression) != nil && w.range(of: #"^(?:sbatt|sput|alz|emett)e?"#, options: .regularExpression) == nil
            // "è diviso in due pezzi", "è bloccato da una fila di perni": come sta la cosa, non una cosa che succede. Farla succedere sarebbe una scena falsa
            let ausiliare = (max(0, i + 1)..<v).last { passivi.contains(f[$0]) && (f[$0] != "e" || !vero($0, "e")) }.map { f[$0] }
            if participio, !avere, !si, !fare, ausiliare == nil && [.divide, .ferma].contains(che) || ausiliare.map { !["viene", "vengono", "venne", "vennero", "veniva", "venivano", "fu", "furono", "stato", "stata", "stati", "state"].contains($0) } == true && [.divide, .ferma].contains(che) { prima = (N.last { $0.h < v && $0.prep.isEmpty } ?? prima?.S, v); continue }
            // "c'è un cilindro che può girare": che cosa sa fare, non che cosa fa
            if puo, !fare, f[..<v].last(where: { ["che", "quando", "se", "mentre"].contains($0) }) == "che" { prima = (prima?.S, v); continue }
            if nega || infinito && !fare && !puo || f[v].hasSuffix("ando") { if !nega, !infinito { prima = (prima?.S, v) }; continue }
            // il pezzo di frase di questo verbo
            let taglio = f.indices.last { $0 < v && $0 >= 0 && (fine($0) || congiunge($0) || apre.contains(f[$0])) } ?? -1
            let dopoFine = f.indices.first { $0 >= v && ($0 >= v && fine($0) || $0 > v && (congiunge($0) || apre.contains(f[$0]))) } ?? f.count
            let mieiPrima = N.filter { $0.h > taglio && $0.h < v }, mieiDopo = N.filter { $0.h > v && $0.h <= dopoFine }
            // chi
            var S = mieiPrima.last { $0.prep.isEmpty }
            let relativa = taglio >= 0 && f[taglio] == "che" && !fine(taglio) && S == nil
            if relativa { S = N.last { $0.a < taglio || $0.h < taglio } } else if S == nil, taglio < 0 || congiunge(taglio) || fine(taglio, ",") { S = prima?.S ?? N.last { $0.h < v && $0.prep.isEmpty } }
            let attaccato = participio && !passivo && !avere && !si && !fare
            if attaccato { S = N.last { $0.a == v - 1 || $0.h == v - 1 || $0.a >= v && $0.h < v } }     // "perni spinti da molle"
            // plurale con plurale
            if !relativa, !attaccato, let s = S, let t = tanti(s) { let p: Bool? = w.range(of: "(?:ano|ono)$", options: .regularExpression) != nil ? true : (participio || infinito) ? nil : false; if let p, p != t, !(p && s.da > 1 && congiunge(s.da - 1)) { S = nil } }
            let tu = S == nil && w.hasSuffix("i") && !participio
            func con(_ p: Set<String>, _ X: [Nome]) -> Nome? { X.first { p.contains($0.prep) || $0.prep == "no" && p.contains(f[$0.da]) } }
            // a che cosa
            var O = mieiDopo.first { $0.prep.isEmpty }
            if let p = pron {
                let g: [String: Set<String>] = ["lo": ["il", "lo", "l", "un", "uno"], "la": ["la", "l", "una", "un"], "li": ["i", "gli", "dei", "degli"], "le": ["le", "delle"], "l": ["il", "lo", "la", "l", "un", "una", "uno"]]
                O = N.last { $0.h <= taglio && $0.h != S?.h && g[p]?.contains(f[$0.da]) == true } ?? N.last { $0.h < v && $0.h != S?.h && g[p]?.contains(f[$0.da]) == true }
                if O == nil { continue }
            }
            let agente = con(["da"], mieiDopo), inDove = con(["in", "a", "dentro"], mieiDopo), suDove = con(["su", "sopra", "lungo"], mieiDopo), contro = con(["contro"], mieiDopo), daDove = con(["da"], mieiDopo) ?? con(["da"], mieiPrima)
            // da che parte
            let coda = f[min(v + 1, f.count)..<min(f.count, dopoFine + 1)].joined(separator: " "), giu = coda.range(of: #"\b(?:basso|giu|sotto)\b"#, options: .regularExpression) != nil, su = coda.range(of: #"\b(?:alto|su)\b(?! e giu)"#, options: .regularExpression) != nil && suDove == nil
            var a: Nome?, chi: Nome?
            switch regge {
            case .su, .entrambi:
                if fare { a = O; chi = S }
                else if passivo || attaccato { a = S; chi = agente }
                else if si { a = S ?? O }
                else if let O { a = O; chi = S; if S == nil, !tu, !participio, regge == .entrambi || true { if S == nil && !tu { continue } } }
                else if regge == .entrambi { a = S }
            case .solo: a = S ?? O; if S == nil, O == nil { continue }; if fare { a = O; chi = S }
            case .prende: if passivo || attaccato { a = S; chi = agente } else { a = O; chi = S }     // chi prende e' il posto dove la cosa finisce
            case .manda: if passivo || attaccato { a = S; chi = agente } else { a = O; chi = S }
            case .posto:
                a = S ?? O
                switch che {
                case .entra: chi = inDove; case .fuori, .stacca: chi = daDove
                case .attacca: chi = con(["a", "su", "in", "contro"], mieiDopo) ?? (passivo ? N.last { $0.h < v && $0.h != S?.h && $0.prep == "no" } : nil); if !si, !passivo, !attaccato { if let O { a = O; if chi == nil { chi = S } } else if chi == nil { continue } }
                case .trasferisce: a = con(["a", "su", "in"], mieiDopo); chi = daDove; if let a, let chi, let S { out.append(.init(che: che, chi: chi, cosa: a, verbo: v, conChe: S)) }; prima = (S, v); continue
                case .percorre: chi = suDove; if w.hasPrefix("pass"), coda.range(of: "^(?:sopra|su|sul|sulla|sulle|sui)\\b", options: .regularExpression) == nil { continue }
                case .appeso: chi = con(["a", "da"], mieiDopo)
                default: break }
            case .colpo:
                if passivo || attaccato { a = S; chi = contro ?? agente } else if let c = contro ?? con(["su"], mieiDopo) { if che == .preme { a = S; chi = c } else { chi = S; a = c } } else { a = O; chi = S }
            case .cattura: if passivo || attaccato { a = S; chi = inDove } else { a = O; chi = inDove }
            }
            // "butta fuori": quello che esce
            guard let a else { prima = (S ?? prima?.S, v); continue }
            if che == .spinge, giu || su { che = giu ? .abbassa : .solleva }
            // "la pompa spinge l'acqua nel radiatore": quello che non ha forma passa, non si sposta come un oggetto
            if che == .spinge, chi != nil, sciolta(a), !sciolta(chi) { if let d = inDove { out.append(.init(che: .trasferisce, chi: chi, cosa: d, verbo: v, conChe: a)) } else { out.append(.init(che: .fuori, chi: chi, cosa: a, verbo: v)) }; prima = (S ?? prima?.S, v); continue }
            let conChe = [.bagna, .riempie, .svuota].contains(che) ? mieiDopo.first { $0.prep == "con" || $0.prep == "di" && $0.h != a.h } : nil
            out.append(.init(che: che, chi: chi == a ? nil : chi, cosa: a, verbo: v, conChe: conChe, detto: attaccato))
            prima = (passivo || !attaccato ? S ?? prima?.S : prima?.S, v)
        }
        return out
    }

    // MARK: dalla frase alla scena

    /// Il passo da disegnare, con le cose che hanno davvero un disegno. nil = non si e' sicuri, resta la scena di prima.
    static func passo(_ frase: String, corpo: (Nome) -> Bool) -> LettoreSchema.Proposta? {
        let L = LettoreSchema(frase), tutte = leggi(frase)
        /// "i suoi denti", "le sue zampe": se la parte non ha un disegno si vede la cosa di cui e'.
        func intero(_ n: Nome?) -> Nome? {
            guard let n else { return nil }
            if corpo(n) || sciolta(n) { return n }
            guard n.h > 0, (n.da...n.h).contains(where: { ["suo", "sua", "suoi", "sue"].contains(L.f[$0]) }) else { return n }
            return L.nomi.last { $0.h < n.da && corpo($0) } ?? n
        }
        var scelte: [(p: SchemaVideo.Passo, punti: Int, verbo: Int)] = []
        for x in tutte {
            // "i suoi denti sollevano i perni": li sollevano i denti, non la chiave intera. Senza il disegno dei denti si vede solo che cosa cambia
            var x = x; if let c = x.chi, !corpo(c), !sciolta(c), let q = intero(c), q != c { x.chi = nil }; x.cosa = intero(x.cosa) ?? x.cosa
            let ca = corpo(x.cosa), cc = x.chi.map(corpo) ?? false, sa = !ca && sciolta(x.cosa), sc = !cc && sciolta(x.chi)
            if ca, cc, let c = x.chi, ScriptParser.fold(c.testa) == ScriptParser.fold(x.cosa.testa) { continue }
            // "perni spinti da molle" senza le molle: detto di passaggio, da solo non spiega
            if x.detto, x.chi != nil, !cc, !sc { continue }
            var p = SchemaVideo.Passo(id: "p1", azione: .fa, esito: x.che)
            switch x.che {
            case .entra, .fuori: guard cc, ca || sa else { continue }; p.da = x.chi!.testo; if ca { p.a = x.cosa.testo } else { p.cosa = x.cosa.testo }
            case .trasferisce: guard cc, ca, let m = x.conChe, sciolta(m) else { continue }; p.da = x.chi!.testo; p.a = x.cosa.testo; p.cosa = m.testo
            case .bagna, .riempie, .svuota: guard ca else { continue }; p.a = x.cosa.testo; if let m = x.conChe ?? x.chi, sciolta(m) { p.cosa = m.testo } else if x.che != .bagna { continue }
            case .comprime, .allarga, .scoppia, .scalda, .raffredda:
                if ca { p.a = x.cosa.testo; if cc { p.da = x.chi!.testo } else if sc { p.cosa = x.chi!.testo } } else if sa, x.che == .scoppia || x.che == .comprime && cc { p.cosa = x.cosa.testo; if cc { p.da = x.chi!.testo } else if let d = L.nomi.last(where: { $0.h < x.verbo && corpo($0) }) { p.da = d.testo } else if x.che != .scoppia { continue } } else { continue }
            default: guard ca else { continue }; p.a = x.cosa.testo; if cc { p.da = x.chi!.testo } else if sc { p.cosa = x.chi!.testo }
            }
            if Esito.inDue.contains(x.che), p.da == nil { continue }
            // "risale e comprime", "scende e aspira": chi agisce va anche da una parte
            if p.da != nil, let m = tutte.first(where: { [.solleva, .abbassa].contains($0.che) && $0.chi == nil && $0.cosa == x.chi }) { p.verso = m.che == .solleva ? .su : .giu }
            // "la cabina sale, il contrappeso scende": tutti e due nella stessa scena
            if [.solleva, .abbassa].contains(x.che), p.da == nil, p.cosa == nil, let y = tutte.first(where: { $0.verbo > x.verbo && $0.che == x.che.contraria && $0.chi == nil && $0.cosa != x.cosa && corpo($0.cosa) }) { p.voci = [y.cosa.testo] }
            // "va su e giu'": tutti e due i versi, uno dopo l'altro
            if x.che == .solleva, p.da == nil, p.cosa == nil, L.f.dropFirst(x.verbo + 1).prefix(3) == ["su", "e", "giu"] { p.verso = .alterna; p.voci = nil }
            guard SchemaVideo.completo(p) else { continue }
            var punti = p.cosa != nil ? 3 : 1
            if p.da != nil && p.a != nil || p.voci != nil { punti = 4 }
            if p.verso != nil { punti += 1 }
            scelte.append((p, punti, x.verbo))
        }
        guard let s = scelte.max(by: { $0.punti == $1.punti ? $0.verbo > $1.verbo : $0.punti < $1.punti }), let d = L.grezze.indices.first(where: { ParolaForte.buona(L.grezze[$0]) }) else { return nil }
        // comincia presto: a meta' della frase l'azione si deve gia' vedere
        return .init(passo: s.p, parola: L.grezze[d].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: 9, dove: d)
    }

    /// "Il pistone risale": per chi legge la frase il nome e' "pistone risale", nel passo e' "pistone". Senza accordarli la figura non si trova e la scena si perde.
    static func accorda(_ N: [Nome], _ p: SchemaVideo.Passo) -> [Nome] {
        N.map { n in var n = n; if !p.nomi.contains(n.testo), let c = p.nomi.filter({ n.testo.hasPrefix($0 + " ") }).max(by: { $0.count < $1.count }) { n.testo = c }; return n }
    }

    static func dice(_ p: SchemaVideo.Passo) -> String {
        let a = p.a ?? p.cosa ?? "", d = p.da, m = p.a == nil ? nil : p.cosa, chi = d ?? m, per = chi.map { ", per: \($0)" } ?? "", v = p.verso.map { $0 == .su ? " (che sale)" : " (che scende)" } ?? ""
        switch p.esito {
        case .solleva where p.verso == .alterna: return "\(a) va su e giu', piu' volte"
        case .solleva: return "\(a) va in alto" + (p.voci?.first.map { ", \($0) va in basso" } ?? per)
        case .abbassa: return "\(a) va in basso" + (p.voci?.first.map { ", \($0) va in alto" } ?? per)
        case .spinge: return "\(a) viene spinto" + per
        case .tira: return chi.map { "\($0) tira verso di se': \(a)" } ?? "\(a) viene tirato"
        case .respinge: return "\(chi ?? "") manda lontano: \(a)"
        case .entra: return "\(a) entra in: \(d ?? "")\(v)"
        case .fuori: return "\(a) esce da: \(d ?? "")\(v)"
        case .comprime: return "\(a) viene schiacciato" + per + v
        case .allarga: return "\(a) si allarga" + per
        case .scoppia: return p.a == nil ? "\(a) scoppia" + (d.map { " dentro: \($0)" } ?? "") : "\(a) si rompe" + per
        case .divide: return "\(a) si divide in \(p.quante ?? 2) pezzi"
        case .scalda: return "\(a) diventa caldo" + per
        case .raffredda: return "\(a) diventa freddo" + per
        case .attacca: return "\(a) resta attaccato a: \(d ?? "")"
        case .stacca: return "\(a) si stacca" + (d.map { " da: \($0)" } ?? "")
        case .urta: return "\(d ?? "") sbatte contro: \(a)"
        case .preme: return chi.map { "\(a) viene premuto contro: \($0)" } ?? "\(a) viene premuto"
        case .gira: return "\(a) gira" + per
        case .ferma: return "\(a) viene fermato da: \(chi ?? "")"
        case .apre: return "\(a) si apre" + per
        case .chiude: return "\(a) si chiude" + per
        case .riempie: return "\(a) si riempie" + (m.map { " di: \($0)" } ?? "")
        case .svuota: return "\(a) si svuota" + (m.map { " di: \($0)" } ?? "")
        case .bagna: return "\(a) si bagna" + (m.map { " con: \($0)" } ?? "")
        case .trasferisce: return "\(m ?? "") passa da: \(d ?? "") a: \(a)"
        case .percorre: return "\(a) si muove sopra: \(d ?? "")"
        case .appeso: return "\(a) e' appeso a: \(d ?? "")"
        default: return a }
    }

    /// Una domanda sola a scelta chiusa: quale disegno dice quello che dice la frase. Fra le risposte c'e' lo scambio delle due cose, il contrario e "nessuno".
    static func domanda(_ frase: String, _ p: SchemaVideo.Passo) -> (testo: String, giusta: Int) {
        var altre: [String] = []
        if let d = p.da, let a = p.a, ![.trasferisce].contains(p.esito) { var q = p; q.da = a; q.a = d; q.verso = nil; altre.append(dice(q)) } else if p.esito == .trasferisce { var q = p; swap(&q.da, &q.a); altre.append(dice(q)) }
        if let c = p.esito?.contraria { var q = p; q.esito = c; q.verso = nil; if c == .tira || c == .respinge || !Esito.inDue.contains(c) || p.da != nil { altre.append(dice(q)) } }
        if altre.isEmpty { altre.append("\(p.a ?? p.cosa ?? "") resta fermo") }
        let k = frase.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff } % (altre.count + 1)
        altre.insert(dice(p), at: k); altre.append("nessuno di questi")
        return ("Frase: \(frase)\n\nQuale disegno fa vedere quello che dice la frase?\n" + altre.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") + "\n\nRispondi solo col numero.", k + 1)
    }
    static let sistema = "Leggi una frase e scegli il disegno che dice la stessa cosa. Guarda bene chi agisce e chi subisce. Se nessuno va bene scegli l'ultimo. Rispondi con un numero solo."
}
