import Foundation

// La figura principale e' una sola e la frase parla di un suo pezzo, o di quello che le succede: la camera va su quel pezzo, lo colora, gli mette il nome,
// lo riempie, lo svuota, ci fa passare le frecce; oppure la figura sale, scende, galleggia, viene premuta. Prima qui arrivavano lastre con una parola sola.
// Solo cose che la frase dice, e solo figure ritagliate (disegno o foto) e oggetti 3D nati da li': i soggetti del catalogo hanno gia' i loro eventi.

/// Legge in una frase quello che succede a una figura e alle sue parti.
struct LettorePunta {
    struct Parte { var id: String, dice: String, parole: [String] }
    /// `parte` nil = tutta la figura. `evento` nil = la nomina e basta.
    struct Momento: Equatable { var i: Int, parte: String?, evento: String? }

    let L: LettoreSchema, f: [String]
    init(_ frase: String) { L = LettoreSchema(frase); f = L.f; testo = frase }
    private let testo: String

    /// Radice del verbo, evento, dove deve stare la parte: "" = la piu' vicina, "da"/"in" = dopo quella preposizione, "fa" = e' lei che lo fa.
    private static let diParte: [(String, String, String)] = [
        (#"riemp\w+"#, "riempie", ""), (#"(?:entra|entrano|entrare|entrando|affluisc\w+)"#, "riempie", "in"),
        (#"svuot\w+"#, "svuota", ""), (#"(?:espell\w+|espuls[oaie])"#, "svuota", "da"), (#"sping(?:e|ono|ere|endo)"#, "svuota", "da"),
        (#"(?:esce|escono|uscire|fuoriesc\w+|sprigiona\w*|sgorga\w*)"#, "libera", "da"),
        (#"(?:scorr(?:e|ono|ere|endo)|fluisc\w+|circola(?:no|re)?|passa(?:no)?|attravers(?:a|ano|are|ando))"#, "scorre", ""),
        (#"(?:sping(?:e|ono|endo)|pomp(?:a|ano|ando)|soffia(?:no)?)"#, "scorre", "fa"),
        (#"(?:prem(?:e|ono|ere|endo|uta|uto)|schiacci(?:a|ano|are|ando|ata|ato)|comprim\w+)"#, "spinge", "subisce"),
    ]
    private static let diTutto: [(String, String)] = [
        (#"(?:scend(?:e|ono|ere|endo)|affond(?:a|ano|are|ando)|cala(?:no|re)?|immerg(?:e|ono|ersi|endosi)|atterr(?:a|ano|are)|precipit(?:a|ano|are)|cad(?:e|ono|ere|endo))"#, "cade"),
        (#"(?:sale|salgono|salire|salendo|risal(?:e|gono|ire)|riemerg(?:e|ono|ere)|decoll(?:a|ano|are)|sollev(?:a|ano|arsi))"#, "solleva"),
        (#"(?:galleggi(?:a|ano|are|ando))"#, "galleggia"),
        // la cosa intera che si sposta, gira su se stessa, cambia grandezza
        (#"(?:vol(?:a|ano|ando)|cammin(?:a|ano|ando)|nuot(?:a|ano|ando)|strisci(?:a|ano)|scapp(?:a|ano)|fugg(?:e|ono)|sfrecci(?:a|ano)|sbatt(?:e|ono)|avanz(?:a|ano)|scivol(?:a|ano)|navig(?:a|ano)|corr(?:e|ono)|viaggi(?:a|ano)|scorr(?:e|ono)|arretr(?:a|ano)|trascin(?:a|ano|ati|ate|ato|ata)|trasport(?:a|ano|ati|ate|ato|ata)|spost(?:a|ano|ati|ate|ato|ata)|tir(?:a|ano|ati|ate|ato|ata)|rientr(?:a|ano)|tolt[oaie]|tolgono|rimoss[oaie]|smontat[oaie]|oscill(?:a|ano))"#, "scorre"),
        (#"(?:gir(?:a|ano|are)|ruot(?:a|ano|are)|rotol(?:a|ano)|avvit(?:a|ano)|svit(?:a|ano))"#, "orbita"),
        (#"(?:gonfi(?:a|ano)|dilat(?:a|ano)|espand(?:e|ono)|allarg(?:a|ano)|raddoppi(?:a|ano)|ingrandisc(?:e|ono))"#, "gonfia"),
        (#"(?:sgonfi(?:a|ano)|restring(?:e|ono)|rimpicciolisc(?:e|ono)|accorci(?:a|ano)|contra(?:e|ggono)|comprim(?:e|ono))"#, "stringe"),
        (#"(?:alline(?:a|ano))"#, "allinea"),
        (#"(?:prem(?:e|ono|ere|endo)|schiacci(?:a|ano|are)|sping(?:e|ono)|spint[oaie])"#, "spinge"),
    ]
    /// "verso il basso", "in avanti": dove va chi viene spinto.
    static func versoDove(_ t: String) -> String? {
        func c(_ r: String) -> Bool { t.range(of: "(?i)\\b(?:" + r + ")\\b", options: .regularExpression) != nil }
        return c("verso il basso|in basso|verso terra|in giù") ? "cade" : c("verso l'alto|in alto|in su") ? "solleva" : c("(?:in )?avanti|(?:all')?indietro|di lato|fuori|via") ? "scorre" : nil
    }
    private static func e(_ w: String, _ re: String) -> Bool { w.range(of: "^(?:" + re + ")$", options: .regularExpression) != nil }

    /// La frase dice davvero quel verbo: non lo nega, e non e' lo scopo ("per riemergere si apre la valvola": non sta ancora salendo).
    private func affermato(_ i: Int) -> Bool {
        if i > 0, ["per", "senza", "puo", "potrebbe", "deve", "dovrebbe"].contains(f[i - 1]) { return false }
        if i > 1, ["puo", "potrebbe", "vuole", "deve"].contains(f[i - 2]) { return false }
        let w = ScriptParser.words(testo).map { ScriptParser.fold($0) }, qui = w.indices.filter { w[$0] == f[i] }
        guard !qui.isEmpty else { return true }
        let volta = f[..<i].filter { $0 == f[i] }.count
        return !Catalogo.affermate(testo, [qui[min(volta, qui.count - 1)]]).isEmpty
    }
    private func chiude(_ i: Int) -> Bool { L.grezze[i].last.map { ".,;:!?".contains($0) } ?? false }
    /// La proposizione comincia dopo l'ultima pausa: "l'aria esce, e il sottomarino scende".
    private func inizio(_ i: Int) -> Int { var a = i; while a > 0, !chiude(a - 1) { a -= 1 }; return a }

    /// I posti in cui la frase nomina quella parte. "Casse di assetto" non sono le "casse di zavorra".
    func nominata(_ p: Parte, figura: [String]) -> [Int] {
        var suo = p.parole.map { ScriptParser.fold($0) }.filter { !Catalogo.vaghe.contains($0) }
        // una parte che si chiama proprio "base": quel nome basta, qui la frase parla gia' della figura
        if suo.isEmpty, let u = ScriptParser.words(p.dice).map({ ScriptParser.fold($0) }).last(where: { $0.count > 3 }) { suo = [u] }
        guard let testa = suo.first else { return [] }
        var out: [Int] = []
        for i in f.indices where suo.contains(where: { Catalogo.nomina($0, f[i]) }) && !(i > 0 && f[i] == "base" && f[i - 1] == "in") && (p.parole.isEmpty || !ScriptParser.content(f[i]).isEmpty) {
            if suo.count > 1, Catalogo.nomina(testa, f[i]) {
                var j = i + 1
                if f.indices.contains(j), !chiude(i), ["di", "del", "dello", "della", "dell", "dei", "degli", "delle", "d"].contains(f[j]) {
                    j += 1
                    if f.indices.contains(j), !(suo + figura).contains(where: { Catalogo.nomina($0, f[j]) }), !ScriptParser.content(f[j]).isEmpty { continue }
                }
            }
            // "zavorra" dopo "casse di" e' lo stesso nome
            if let u = out.last, i - u <= 3 { continue }
            out.append(i)
        }
        return out
    }
    /// Il verbo e la cosa stanno nello stesso fatto. "Il serbatoio si riempie e la valvola si chiude": dopo la "e" comincia un altro fatto, con chi lo fa. "Riempie i polmoni e lo stomaco" no.
    private func stessoFatto(_ v: Int, _ x: Int) -> Bool {
        guard let k = (min(v, x) + 1..<max(v, x, min(v, x) + 1)).last(where: { L.congiunge($0) && !["o"].contains(f[$0]) }) else { return true }
        if x < v { return !L.nomi.contains { $0.da > k && $0.a < v && $0.prep.isEmpty } }
        let fine = nome(x)?.a ?? x
        return chiude(fine) || fine + 1 >= f.count || LettoreSchema.base[f[fine + 1]] != nil || L.congiunge(fine + 1)
    }
    /// Verbi che si fanno a un'altra cosa: "solleva il cofano". "Scende", "sale", "cade", "corre", "vola" non hanno un oggetto: il nome che viene dopo fa un altro verbo.
    private static let conOggetto = #"^(?:sollev|trascin|trasport|spost|tir|tolgono|avvit|svit|gonfi|dilat|allarg|raddoppi|ingrandisc|sgonfi|restring|rimpicciol|accorci|contra|comprim|alline|prem|schiacc|sping)"#
    /// La cosa che subisce il verbo: subito dopo, nella stessa proposizione, prima di una "e" o di un "ma".
    private func oggetto(_ v: Int) -> LettoreSchema.Nome? {
        let gira = f[v].range(of: "^(?:gir|ruot)", options: .regularExpression) != nil
        guard !chiude(v), gira || f[v].range(of: Self.conOggetto, options: .regularExpression) != nil, let o = L.nomi.first(where: { $0.a > v && $0.prep.isEmpty }), o.da - v <= (gira ? 1 : 3) else { return nil }
        return (v + 1..<max(o.da, v + 1)).contains { chiude($0) || L.congiunge($0) } ? nil : o
    }
    private func nome(_ i: Int) -> LettoreSchema.Nome? { L.nomi.first { $0.da <= i && i <= $0.a } }
    /// Chi fa il verbo: l'ultimo nome senza preposizione che gli sta davanti. nil = non lo dice.
    /// "Diventa piu' pesante", "torna leggero" non sono nomi: un soggetto ha l'articolo o apre la proposizione.
    private func chi(_ v: Int) -> LettoreSchema.Nome? { L.nomi.last { $0.a < v && $0.prep.isEmpty && (Self.articoli.contains(f[$0.da]) || $0.da == inizio($0.da)) } }
    private static let articoli: Set<String> = ["il", "lo", "la", "l", "i", "gli", "le", "un", "uno", "una", "l'", "un'", "questo", "questa", "questi", "queste", "ogni", "ciascun", "ciascuna"]
    /// "Attorno allo scafo ci sono le casse": lo scafo dice dove, si parla delle casse.
    private func diceDove(_ i: Int) -> Bool { (max(0, i - 3)..<i).contains { ["attorno", "intorno", "accanto", "vicino", "dietro", "davanti", "sopra", "sotto", "oltre"].contains(f[$0]) } }
    private func dice(_ n: LettoreSchema.Nome, _ P: [String]) -> Bool { P.contains { Catalogo.nomina(ScriptParser.fold($0), n.testa) } }

    func momenti(_ parti: [Parte], figura: [String]) -> [Momento] {
        guard !testo.hasSuffix("?") else { return [] }
        let dove = parti.flatMap { p in nominata(p, figura: figura).map { (p, $0) } }.sorted { $0.1 < $1.1 }
        var out: [Momento] = [], usate = Set<Int>()
        for v in f.indices where nome(v)?.h != v || L.nomi.isEmpty {
            // le cose che succedono a una parte
            var preso = false
            for (re, evento, posto) in Self.diParte where !preso && Self.e(f[v], re) && affermato(v) {
                // "il peso preme verso il basso": su tutta la figura, non sulla parte nominata dopo
                if evento == "spinge", testo.range(of: #"(?i)verso (?:il basso|l'alto|terra)"#, options: .regularExpression) != nil { continue }
                let vicine = dove.sorted { (abs($0.1 - v), $0.1) < (abs($1.1 - v), $1.1) }
                let fuori = f.indices.contains(v + 1) && ["fuori", "via"].contains(f[v + 1])
                let q: (Parte, Int)? = switch posto {
                case "da": evento == "svuota" && f[v].hasPrefix("sping") && !fuori ? nil : vicine.first { $0.1 > v && nome($0.1)?.prep == "da" }
                case "in": vicine.first { $0.1 > v && nome($0.1)?.prep == "in" }
                case "fa": fuori ? nil : vicine.first { x in x.1 < v && chi(v).map { $0.da <= x.1 && x.1 <= $0.a } == true }
                case "subisce": vicine.first { x in stessoFatto(v, x.1) && !(x.1 < v && chi(v).map { $0.da <= x.1 && x.1 <= $0.a } == true && !(v > 0 && f[v - 1] == "si")) }
                // "scorre nelle vene", "si riempie di acqua": la parte e' vicina, nella stessa proposizione
                default: vicine.first { x in stessoFatto(v, x.1) && (inizio(x.1) == inizio(v) || x.1 > v && !(min(v, x.1)..<max(v, x.1)).contains { chiude($0) }) }
                }
                if let q { out.append(.init(i: v, parte: q.0.id, evento: evento)); usate.insert(q.1); preso = true }
            }
            // le cose che succedono a tutta la figura: solo se e' lei a farle ("la temperatura scende" no)
            for (re, evento) in Self.diTutto where !preso && Self.e(f[v], re) && affermato(v) {
                // "l'acqua che sposta": il verbo e' di un'altra cosa, detta prima
                if evento == "scorre", v > 0, f[v - 1] == "che" { continue }
                // "il tempo vola", "una bugia corre veloce": un modo di dire, niente si sposta davvero
                if evento == "scorre" || evento == "orbita", !figura.isEmpty, figura.contains(where: { Giro.astratta($0) }) { continue }
                // "una gomma sgonfia fa piu' attrito": com'e' la gomma, non quello che le succede
                if f[v].hasSuffix("gonfia"), v > 0, Self.articoli.contains(f[v - 1]) { continue }
                if f[v].hasSuffix("gonfia"), v + 1 < f.count, v > 0, !chiude(v), L.nomi.contains(where: { $0.a == v - 1 }), LettoreSchema.ausiliari.contains(f[v + 1]), !L.congiunge(v + 1) { continue }
                // "sbatte contro la tela" ci arriva addosso; "sbatte le ali" resta li'
                if f[v].hasPrefix("sbatt"), !f[(v + 1)..<min(f.count, v + 3)].contains(where: { ["contro", "addosso"].contains($0) }) { continue }
                let s = chi(v), oggetto = oggetto(v)
                // chi subisce: "i denti sollevano i perni", "lo scoppio spinge il pistone": si muove la cosa nominata dopo il verbo
                if evento != "spinge", s.map({ !dice($0, figura) }) ?? false, let o = oggetto, dice(o, figura) || ScriptParser.words(o.testo).contains(where: { x in figura.contains { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(x)) } }) { out.append(.init(i: v, parte: nil, evento: evento)); preso = true; continue }
                if evento == "spinge", let e = Self.versoDove(testo), let o = oggetto, dice(o, figura) || ScriptParser.words(o.testo).contains(where: { x in figura.contains { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(x)) } }) { out.append(.init(i: v, parte: nil, evento: e)); preso = true; continue }
                if evento == "spinge" {
                    // "l'elica spinge l'acqua indietro": spinge un'altra cosa, non la figura
                    if let o = oggetto, !dice(o, figura), !dove.contains(where: { o.da <= $0.1 && $0.1 <= o.a }) { continue }
                    // l'acqua preme: su tutto, se la frase non dice su che altro
                    guard s.map({ !dice($0, figura) }) ?? false, !dove.contains(where: { inizio($0.1) == inizio(v) }), !L.nomi.contains(where: { $0.prep == "su" && !dice($0, figura) && !$0.testo.contains(where: \.isNumber) && !["centimetro", "metro", "superficie", "pareti", "corpo", "tutto"].contains($0.testa) }) else { continue }
                } else {
                    // "scende con l'acqua nelle casse": senza un nome davanti parla della figura
                    guard s.map({ dice($0, figura) }) ?? f.indices.filter({ i in figura.contains { Catalogo.nomina(ScriptParser.fold($0), f[i]) } }).allSatisfy({ stessoFatto(v, $0) }) else { continue }
                }
                out.append(.init(i: v, parte: nil, evento: evento)); preso = true
            }
        }
        func tutto(_ i: Int, _ e: String) { if !out.contains(where: { $0.evento == e }), affermato(i) { out.append(.init(i: i, parte: nil, evento: e)) } }
        // "un pistone va su e giu'", "va avanti e indietro"
        if let i = f.indices.first(where: { ["va", "vanno", "si"].contains(f[$0]) }), chi(i).map({ dice($0, figura) }) == true, !out.contains(where: { $0.evento != nil }) {
            if testo.range(of: "(?i)su e giù|su e giu|sale e scende", options: .regularExpression) != nil { tutto(i, "solleva") } else if testo.range(of: "(?i)(?:in )?avanti|indietro", options: .regularExpression) != nil { tutto(i, "scorre") }
        }
        let luogo = dove.contains { !diceDove($0.1) }
        // "resta orizzontale", "lo guidano verso l'alto": si inclina e si raddrizza. "Lo scafo distribuisce la pressione": la pressione e' ancora li' attorno
        if let i = f.indices.first(where: { ["orizzontale", "orizzontali", "equilibrio", "assetto"].contains(f[$0]) }), f.contains(where: { Self.e($0, #"(?:ten|mant|rest|sta|rimett|rimang|raddrizz|bilanci)\w*"#) }) { tutto(i, "allinea") }
        if let i = f.indices.first(where: { Self.e(f[$0], #"(?:guida(?:no)?|inclina(?:no)?|orienta(?:no)?|sterza(?:no)?|vira(?:no)?)"#) && ($0 > 0 && ["lo", "la", "l", "li", "le", "si"].contains(f[$0 - 1]) || chi($0).map { dice($0, figura) } == true) }) { tutto(i, "allinea") }
        if let i = f.indices.first(where: { f[$0] == "pressione" }), f.contains(where: { Self.e($0, #"(?:distribuisc|sopport|resist|regg)\w*"#) }) { tutto(i, "spinge") }
        // "uno strato sopra l'altro", "fu costruita": la figura si fa dal basso, a fasce
        if let i = f.indices.first(where: { Self.e(f[$0], #"(?:costrui(?:sce|scono|to|ta|ti|te|vano|rono)|innalz(?:a|ano|ato|ata|arono)|eretto|eretta|cresce|crescono)"#) && (chi($0).map { dice($0, figura) } ?? true) }) { tutto(i, "forma") }
        else if let i = f.indices.first(where: { ["strato", "strati"].contains(f[$0]) }), f.contains("sopra") || f.contains("sotto") || f.contains("sull") { tutto(i, "forma") }
        for (p, i) in dove where !usate.contains(i) && !(luogo && diceDove(i)) && !out.contains(where: { $0.parte == p.id }) { out.append(.init(i: i, parte: p.id, evento: nil)) }
        return out.sorted { $0.i < $1.i }
    }
}

extension SoggettoCreato {
    /// Lo spaccato della figura principale, quando ci sono tutte e due: creato_sottomarino e creato_sottomarino_dentro.
    static let dentro = "_dentro", nomeDentro = " dentro"
    /// Una parte senza riquadro sta dentro: la pagina la mette nel corpo della figura, e il suo cartellino dice che e' li' dentro.
    static let suffissoDentro = ", dentro"
    func conInterni(_ nomi: [String]) -> SoggettoCreato {
        var x = self
        for n in nomi where x.parti.count < 6 {
            let id = Scultura.id(n), w = Self.paroleParte(n)
            guard !w.isEmpty, id.range(of: "^[a-z][a-z0-9_]{0,39}$", options: .regularExpression) != nil, id != "insieme", !x.parti.contains(where: { $0.id == id || !Set($0.parole).isDisjoint(with: w) }) else { continue }
            x.parti.append(.init(id: id, dice: n + Self.suffissoDentro, parole: w))
        }
        return x
    }
    func interna(_ p: String) -> Bool { parti.first { $0.id == p }?.dice.hasSuffix(Self.suffissoDentro) == true }
    static func chiaveDentro(_ nome: String) -> String? { let k = chiave(nome); return k.count + dentro.count <= 37 ? k + dentro : nil }
}

extension Catalogo {
    /// Eventi che mette solo `puntaParti`: scelti da una parola sola direbbero il falso ("la temperatura sale").
    func soloPuntato(_ e: String, _ s: Scena.Soggetto?) -> Bool {
        guard let s, creati?[s.costruttore]?.ritagliata == true else { return false }
        return e == "forma" && creati?[s.costruttore]?.via == .foto || SoggettoCreato.flussi.insieme.contains(e) || SoggettoCreato.flussi.parte.contains(e)
    }
}

extension Giro {
    /// Le frasi che ora puntano una parte o fanno succedere qualcosa: li' non serve uno schema.
    func puntaParti(_ l: inout Lavoro) async -> Set<String> {
        guard var s = l.scena else { return [] }
        let tutti = catalogo.creati ?? [:]
        guard let (fuori, vS) = s.soggetti.sorted(by: { a, b in quante(a.key, s) != quante(b.key, s) ? quante(a.key, s) > quante(b.key, s) : a.key < b.key }).first(where: { tutti[$0.value.costruttore]?.ritagliata == true && !$0.value.costruttore.hasSuffix(SoggettoCreato.dentro) }).map({ ($0.key, $0.value) }), let F = tutti[vS.costruttore] else { return [] }
        // lo spaccato, se c'e', entra nella scena qui
        var interno: (nome: String, c: SoggettoCreato)? = nil
        if let k = SoggettoCreato.chiaveDentro(F.nome), let c = tutti[k], c.ritagliata, let n = s.soggetti.first(where: { $0.value.costruttore == k })?.key ?? (s.soggetti.count < ControlloScena.soggetti ? k : nil) { interno = (n, c) }
        let comp = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true)
        if let x = interno, s.soggetti[x.nome] == nil {
            var y = s; y.soggetti[x.nome] = .init(costruttore: x.c.chiave, parametri: [:]); y.creati = catalogo.creati(usati: y.soggetti)
            if case .success(let z) = comp.verificata(y) { s = z } else { interno = nil }
        }
        let figura = F.parole.map { ScriptParser.fold($0) }
        func parti(_ c: SoggettoCreato) -> [LettorePunta.Parte] { c.parti.map { .init(id: $0.id, dice: $0.dice, parole: $0.parole) } }
        // le parti si cercano in tutte e due; quella che c'e' in tutte e due si guarda dove si parla
        let P = parti(F) + (interno.map { x in parti(x.c).filter { p in !F.parti.contains { $0.id == p.id } } } ?? [])
        var puntate = Set<String>(), nomi = Set<String>(), giro = 0, prima: Scena.Immagine?, eraDentro = false
        let frasi = s.frasi
        for (j, f) in frasi.enumerated() {
            let mie = f.immagini.filter { m in let n = String(m.parte.prefix { $0 != "." }); return n == fuori || n == interno?.nome }
            defer { prima = s.frasi[j].immagini.last ?? prima }
            // un'altra cosa vera, o un evento gia' scelto: resta
            let d = parlaDentro(f.testo)
            var M = LettorePunta(f.testo).momenti(P, figura: figura)
            let succede = M.contains { $0.evento != nil }, altre = f.immagini.filter { m in !mie.contains { $0.id == m.id } }
            guard altre.isEmpty || succede && !altre.contains(where: { catalogo.spiega(evento: $0.evento) || catalogo.creati?[s.soggetti[String($0.parte.prefix { $0 != "." })]?.costruttore ?? ""] != nil }), j > 0 || interno != nil else { continue }
            // una mano di colore che la frase non dice non spiega niente
            let coperta = f.testo.range(of: #"(?i)\b(?:\w*copr\w+|\w*copert\w+|rivest\w+|dipin\w+|color\w+|vernici\w+|spalm\w+|deposit\w+|strato di)\b"#, options: .regularExpression) != nil
            if let m = mie.first(where: { catalogo.spiega(evento: $0.evento) && ($0.evento != "ricopre" || coperta) }), !M.contains(where: { $0.evento != nil }) { eraDentro = m.parte.hasPrefix((interno?.nome ?? "-") + "."); if interno == nil { continue } else { M = [] } }
            let w = ControlloScena.taglia(f.testo), lunga = TempiScena.stima([f.testo]) - 1.1 > Compilatore.fermaAlMassimo
            // al massimo due cose per frase, lontane fra loro; prima quelle che succedono
            var scelti: [LettorePunta.Momento] = []
            for m in M.filter({ $0.evento != nil }) + M.filter({ $0.evento == nil }) where scelti.count < (lunga ? 2 : 1) && !scelti.contains(where: { abs($0.i - m.i) < 5 || $0.evento == m.evento && $0.parte == m.parte }) { scelti.append(m) }
            scelti.sort { $0.i < $1.i }
            func dove(_ m: LettorePunta.Momento?) -> (String, SoggettoCreato) {
                guard let x = interno else { return (fuori, F) }
                guard let m else { return d ? (x.nome, x.c) : j < 2 ? (fuori, F) : eraDentro && !L(f.testo, figura) ? (x.nome, x.c) : (fuori, F) }
                guard let p = m.parte else { return (fuori, F) }
                let li = x.c.parti.contains { $0.id == p }, qui = F.parti.contains { $0.id == p }
                return li && (!qui || d || ["riempie", "svuota", "libera"].contains(m.evento ?? "")) ? (x.nome, x.c) : (fuori, F)
            }
            var nuove: [Scena.Immagine] = [], messi = Set<String>()
            for m in scelti {
                let (n, c) = dove(m), macchie = c.via == .macchie, p = m.parte ?? "insieme"
                var e = m.evento ?? "accende"
                let dice = m.parte.flatMap { x in c.parti.first { $0.id == x }?.dice } ?? c.dice
                // gia' accesa subito prima: la si guarda da vicino
                if e == "accende", let u = nuove.last ?? prima, u.parte == n + "." + p, u.evento == "accende" { e = "avvicina" }
                // da fuori non si vede: ci si avvicina e il nome dice dov'e'
                if e == "accende", c.interna(p) { e = "avvicina" }
                if e == "libera", !c.eventi(p).contains("libera") { e = "accende" }
                guard e == "avvicina" || c.eventi(p).contains(e), let a = aggancio(w, m.i, volte: w.map(ControlloScena.norma)) else { continue }
                giro += 1
                let piano = p == "insieme" ? "intero" : macchie ? "medio" : ["scorre", "accende", "avvicina"].contains(e) && !larga(c, p) ? "macro" : "medio"
                var x = Scena.Immagine(id: "I0", parola: a.parola, volta: a.volta, parte: n + "." + p, evento: e, prima: String("\(dice), prima".prefix(80)), dopo: String("\(dice): \(e == "accende" ? "in evidenza" : e == "avvicina" ? "da vicino" : Self.nome(evento: e))".prefix(80)), taglio: "frase",
                                       vista: .init(piano: piano, ambiente: "vuoto", lato: ["tre_quarti", "davanti", "fianco"][giro % 3], mossa: ["riempie", "svuota", "cade", "solleva", "galleggia"].contains(e) ? "ferma" : e == "scorre" ? "scorre" : "entra"))
                // il nome sta attaccato alla parte la prima volta che la si vede
                if p != "insieme", !nomi.contains(p), let t = Self.cartellino(dice) { x.etichette = [.init(ancora: n + "." + p, testo: c.interna(p) ? "dentro: " + t : t, fatto: nil)]; messi.insert(p) }
                nuove.append(x)
            }
            let conta = !nuove.isEmpty
            // niente da puntare: tutta la figura, da un'altra distanza. E una frase lunga non resta ferma su una parte sola
            if nuove.isEmpty || nuove.count == 1 && lunga {
                let qui = nuove.first.flatMap { m in w.firstIndex { ControlloScena.norma($0) == ControlloScena.norma(m.parola) } }
                let (n, c) = dove(nil)
                let resto = qui.map { $0 < w.count / 2 ? Array(w[min(w.count, max($0 + 5, w.count / 2))...]) : Array(w[..<max(0, min($0 - 4, w.count / 2))]) } ?? w
                if let z = ParolaForte.scegli(resto.joined(separator: " "), parti: figura), w.filter({ ControlloScena.norma($0) == ControlloScena.norma(z) }).count == 1, conta || interno != nil || f.immagini.isEmpty || !lunga {
                    giro += 1
                    var e = ["sorvola", "avvicina", "allontana"][giro % 3]
                    // da "intero" non ci si allontana piu'
                    if e == "allontana", (qui.map { $0 >= w.count / 2 } == true ? prima : nuove.last ?? prima)?.vista.piano == "intero" { e = "avvicina" }
                    let x = Scena.Immagine(id: "I0", parola: z, parte: n + ".insieme", evento: e, prima: String("\(c.dice), prima".prefix(80)), dopo: String("\(c.dice), \(e == "avvicina" ? "da vicino" : e == "sorvola" ? "da un altro lato" : "da lontano")".prefix(80)), taglio: "frase",
                                                                                             vista: .init(piano: ["intero", "medio"][giro % 2], ambiente: "vuoto", lato: ["davanti", "tre_quarti", "fianco", "alto"][giro % 4], mossa: e == "allontana" ? "esce" : e == "sorvola" ? "scorre" : "entra"))
                    // una sola ripresa: la figura che sale, scende o e' premuta non salta da una vista all'altra
                    if let q = qui, q >= w.count / 2 { nuove.insert(x, at: 0) } else { nuove.append(x) }
                    if nuove.count == 2, nuove[0].parte == nuove[1].parte { nuove[1].vista = nuove[0].vista; nuove[1].taglio = "no"; if nuove[1].evento == nuove[0].evento { nuove[1].evento = "avvicina" } }
                }
            }
            guard !nuove.isEmpty else { continue }
            // la misura che la frase dice, scritta grande accanto alla figura: una sola, e solo con la sua unita'
            if let k = nuove.firstIndex(where: { $0.parte.hasSuffix(".insieme") && $0.etichette.isEmpty && catalogo.spiega(evento: $0.evento) }) ?? nuove.firstIndex(where: { $0.etichette.isEmpty }), let x = misura(f, in: &s) { nuove[k].etichette = [.init(ancora: nuove[k].parte, testo: nil, fatto: x)] }
            // prima tutte e due, poi una sola: se una non passa i controlli la frase resta com'era
            for prova in [nuove] + (nuove.count > 1 ? nuove.map { [$0] } : []) {
                var y = s
                for a in y.atti.indices { for i in y.atti[a].frasi.indices where y.atti[a].frasi[i].id == f.id { y.atti[a].frasi[i].immagini = prova; y.atti[a].frasi[i].sottotitoli = []; y.atti[a].frasi[i].sottotitoli = RigheSchermo.fai(y.atti[a].frasi[i]) } }
                y.rinumera()
                guard case .success(let z) = comp.verificata(y) else { continue }
                s = z; l.senzaImmagine?.removeAll { $0 == f.id }
                if conta { puntate.insert(f.id) }
                nomi.formUnion(messi); if let u = prova.last { eraDentro = u.parte.hasPrefix((interno?.nome ?? "-") + ".") }
                break
            }
        }
        // chi non serve piu' a nessuna frase non viaggia nella scena
        let inutili = s.soggetti.keys.filter { k in !s.immagini.contains { $0.parte.hasPrefix(k + ".") } }
        if !inutili.isEmpty { var y = s; for k in inutili { y.soggetti[k] = nil }; y.creati = catalogo.creati(usati: y.soggetti); if case .success(let z) = comp.verificata(y) { s = z } }
        // l'acqua e' azzurra (cs-flussi.js): frecce e bordi arancio, e il fondo dei video resta sul blu e non sul magenta
        let t = ScriptParser.fold(s.frasi.map(\.testo).joined(separator: " "))
        if catalogo.tinte["arancio"] != nil, t.range(of: #"\b(?:acqua|mare|oceano)\b"#, options: .regularExpression) != nil, s.immagini.contains(where: { ["riempie", "svuota", "galleggia"].contains($0.evento) && ($0.parte.hasPrefix(fuori + ".") || $0.parte.hasPrefix((interno?.nome ?? "-") + ".")) }) {
            var y = s; y.aspetto.tinta = "arancio"; if case .success(let z) = comp.verificata(y) { s = z }
        }
        guard s != l.scena else { return [] }
        l.scena = s; l.immaginiSemplici = immaginiSemplici(s, senza: l.senzaImmagine ?? [])
        await log("Immagini", "puntate: " + s.frasi.filter { puntate.contains($0.id) }.map { f in "\(f.id) " + f.immagini.map { "\($0.parte) \($0.evento)" }.joined(separator: " + ") }.joined(separator: "; "))
        return puntate
    }
    /// "A 300 metri": il primo numero della frase che ha un'unita' conosciuta subito dopo. L'unita' la dice la frase, e resta scritta nel fatto.
    private func misura(_ f: Scena.Frase, in s: inout Scena) -> String? {
        let w = f.testo.split(separator: " ").map(String.init)
        for id in f.fatti {
            guard let k = s.fatti.firstIndex(where: { $0.id == id }) else { continue }
            let x = s.fatti[k]
            guard let (i, n) = Self.numero(w, x.valore), w.indices.contains(n) else { continue }
            // "due milioni di blocchi", "4500 anni fa": il nome che viene dopo
            var j = n; if ["di", "d'"].contains(w[j]), w.indices.contains(j + 1) { j += 1 }
            let parola = w[j].trimmingCharacters(in: .punctuationCharacters), sigla = Unita.sigla(parola)
            let nota = ["m", "km", "cm", "mm", "kg", "t", "l", "km/h", "°C", "%"].contains(sigla), u = nota ? sigla : parola
            guard i >= 0, nota || u.range(of: #"^[a-zàèéìòù]{4,14}$"#, options: .regularExpression) != nil && !ScriptParser.content(u).isEmpty && !["circa", "oppure", "quando", "dopo", "prima"].contains(u), x.unita.isEmpty || x.unita == u else { continue }
            s.fatti[k].unita = u
            return id
        }
        return nil
    }
    /// Dove la frase scrive quel numero, in cifre o a parole ("due milioni"): la prima parola e quella dopo l'ultima.
    static func numero(_ w: [String], _ v: Double) -> (Int, Int)? {
        let P = ["due": 2.0, "tre": 3, "quattro": 4, "cinque": 5, "sei": 6, "sette": 7, "otto": 8, "nove": 9, "dieci": 10, "venti": 20, "trenta": 30, "cento": 100, "mille": 1000, "un": 1], M = ["mila": 1e3, "milione": 1e6, "milioni": 1e6, "miliardo": 1e9, "miliardi": 1e9]
        for i in w.indices {
            guard var n = Double(w[i].replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")) ?? P[w[i].lowercased()] else { continue }
            var j = i + 1; if w.indices.contains(j), let m = M[w[j]] { n *= m; j += 1 }
            if n == v { return (i, j) }
        }
        return nil
    }
    private func quante(_ n: String, _ s: Scena) -> Int { s.immagini.filter { $0.parte.hasPrefix(n + ".") }.count }
    /// La frase nomina la figura intera.
    private func L(_ t: String, _ figura: [String]) -> Bool { ScriptParser.words(t).contains { w in figura.contains { Catalogo.nomina($0, ScriptParser.fold(w)) } } }
    private func parlaDentro(_ t: String) -> Bool { FigureVolute.parlaDelDentro(t) }
    /// Una zona che prende quasi tutta la figura si guarda da un passo piu' indietro.
    private func larga(_ c: SoggettoCreato, _ p: String) -> Bool { c.foto?.zone?[p].map { $0.count == 4 && ($0[2] - $0[0]) > 0.45 } ?? true }
    /// La parola della frase su cui parte l'immagine: quella, o la prima buona li' vicino.
    private func aggancio(_ w: [String], _ i: Int, volte n: [String]) -> (parola: String, volta: Int)? {
        for k in [i, i + 1, i - 1, i + 2, i - 2] where w.indices.contains(k) && ParolaForte.buona(w[k]) {
            return (w[k].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), n[...k].filter { $0 == n[k] }.count)
        }
        return nil
    }
    /// "casse di zavorra": corto, senza articolo e senza numeri. nil = troppo lungo da leggere.
    static func cartellino(_ dice: String) -> String? {
        var t = dice.replacingOccurrences(of: SoggettoCreato.suffissoDentro, with: "").trimmingCharacters(in: .whitespaces)
        if let r = t.range(of: #"^(?:(?:il|lo|la|i|gli|le|un|uno|una) |l'|un')"#, options: [.regularExpression, .caseInsensitive]) { t = String(t[r.upperBound...]) }
        return (2...24).contains(t.count) && !t.contains(where: \.isNumber) ? t : nil
    }

    // MARK: schemi con una forma

    /// Tutte le cose che il passo mostra hanno un oggetto vero da disegnare. Una lastra con la sola parola non spiega niente: la parola e' gia' nei sottotitoli.
    /// Fanno eccezione i confronti e le quantita' che crescono o calano: li' la misura e' il punto.
    func conForma(_ p: SchemaVideo.Passo) -> Bool {
        guard let O = catalogo.oggetti else { return true }      // catalogo senza l'elenco degli oggetti
        if [.confronta, .cresce, .cala].contains(p.azione) { return true }
        let nomi = [p.cosa, p.da, p.a, p.azione == .fa ? nil : p.porta].compactMap { $0 } + (p.voci ?? [])
        return !nomi.isEmpty && nomi.allSatisfy { O.quale($0, fra: p.nomi) != nil }
    }
    /// Nel video c'e' una figura vera: uno schema le sta accanto solo se mostra cose, non parole.
    static func haFigura(_ s: Scena?) -> Bool { s?.soggetti.values.contains { $0.costruttore != SoggettoCreato.chiaveSchema && $0.costruttore != SoggettoCreato.chiaveDisegno } ?? false }
    func passi(_ frase: String, vuota: Bool, in s: Scena?) -> [LettoreSchema.Proposta] {
        let p = Self.passi(frase, vuota: vuota)
        return Self.haFigura(s) ? p.filter { conForma($0.passo) } : p
    }

    // MARK: ultima mano

    /// Mai due immagini di fila con la stessa parte, lo stesso evento e la stessa distanza: sembrano un fermo. Si cambia distanza e movimento, il fatto mostrato resta. Va fatto per ultimo, quando ci sono tutte.
    func ultimaMano(_ l: inout Lavoro) async {
        if let x = secondiFatti(l) { l = x.lavoro; await log("Art director", x.frasi.joined(separator: ", ") + ": la frase dice due fatti, ora si vedono tutti e due") }
        if let x = racconta(l) { l = x.lavoro; await log("Art director", x.perche.joined(separator: "; ")) }
        await vicine(&l)
        if let x = inquadrature(l) { l = x.lavoro; await log("Art director", "\(x.cambi) inquadrature cambiate: la stessa figura restava uguale per troppe frasi") }
        await comeFinestrino(&l)
    }
    private func vicine(_ l: inout Lavoro) async {
        guard var s = l.scena else { return }
        let comp = Compilatore(catalogo.con(l.creati), controllo: ControlloScena(catalogo: catalogo.con(l.creati), schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l.tuo == true), C = comp.catalogo
        func camera(_ e: String) -> Bool { C.eventi[e]?.tipo == "camera" }
        // una figura ritagliata intera, da lontano o a mezza distanza, e' quasi la stessa immagine
        func intera(_ m: Scena.Immagine) -> Bool { m.parte.hasSuffix(".insieme") && s.soggetti[String(m.parte.prefix { $0 != "." })].map { C.creati?[$0.costruttore]?.ritagliata == true } == true }
        func uguali(_ a: Scena.Immagine, _ b: Scena.Immagine) -> Bool { a.parte == b.parte && (a.vista.piano == b.vista.piano || intera(a) && camera(a.evento) && camera(b.evento) && a.vista.piano != "macro" && b.vista.piano != "macro") && (a.evento == b.evento || camera(a.evento) && camera(b.evento)) }
        var prima: Scena.Immagine?, cambi = 0
        for a in s.atti.indices { for f in s.atti[a].frasi.indices { for i in s.atti[a].frasi[f].immagini.indices {
            let m = s.atti[a].frasi[f].immagini[i]
            defer { prima = s.atti[a].frasi[f].immagini[i] }
            guard let p = prima, uguali(p, m), !SchemaVideo.suo(m.parte), !DisegnoVideo.suo(m.parte), let v = s.soggetti[String(m.parte.prefix { $0 != "." })], let c = C.costruttori[v.costruttore] else { continue }
            let q = C.parte(v, String(m.parte.drop { $0 != "." }.dropFirst()))
            var prove: [Scena.Immagine] = []
            for d in intera(m) && camera(m.evento) ? ["macro", "medio", "intero"] : ["intero", "medio", "macro"] where d != p.vista.piano && c.piani.contains(d) {
                var x = m; x.vista.piano = d
                if camera(m.evento), let e = ["sorvola", "allontana", "avvicina"].first(where: { $0 != p.evento && !($0 == "allontana" && p.vista.piano == "intero") && q?.eventi[$0] != nil }) { x.evento = e; x.vista.mossa = e == "allontana" ? "esce" : e == "sorvola" ? "scorre" : "entra" }
                let lati = ["tre_quarti", "davanti", "fianco", "alto"]; x.vista.lato = lati.first { $0 != p.vista.lato && $0 != m.vista.lato } ?? m.vista.lato
                prove.append(x)
            }
            // quella che sta diversa anche dall'immagine dopo
            for x in prove {
                var y = s; y.atti[a].frasi[f].immagini[i] = x
                if case .success(let z) = comp.verificata(y) { s = z; cambi += 1; break }
            }
        } } }
        guard cambi > 0 else { return }
        l.scena = s
        await log("Art director", "\(cambi) immagini erano uguali a quella prima: cambiata la distanza")
    }
}
