import Foundation

/// Che cosa regge una frase: le sue schede, oppure perche' non sta in piedi.
struct Prova: Hashable, Sendable {
    var problema: String?
    var schede: [String]
    /// Numero, nome o senso contrario alla fonte: qui il codice e' sicuro. Senza, sono solo parole lontane.
    var certo = false
    init(problema: String?, schede: [String], certo: Bool = false) { self.problema = problema; self.schede = schede; self.certo = certo }
}

// Ogni frase con un fatto poggia su una frase della fonte. Prima lo guarda il codice (parole, numeri, contrari), poi il modello confronta frase e fonte:
// il modello puo' solo fermare, mai promuovere quello che il codice ha fermato.
extension Giro {
    /// La parte che afferma qualcosa: le domande non sono fatti.
    static func dice(_ t: String) -> String { ScriptParser.splitSentences(t).filter { !$0.trimmingCharacters(in: .whitespaces).hasSuffix("?") }.joined(separator: " ") }

    private static let contrari: [(String, String)] = [("piu", "meno"), ("aument\\w+", "diminui\\w+"), ("cresc\\w+", "cala(?:no|re)?"), ("sal(?:gono|ire|ita)", "scend\\w+|disces\\w"), ("cald\\w+", "fredd\\w+"), ("dentro|intern\\w+", "fuori|estern\\w+"),
        ("sopra", "sotto"), ("maggior\\w*", "minor\\w*"), ("grand[ei]", "piccol\\w"), ("alt[oaie]", "bass[oaie]"), ("pesant\\w", "legger\\w"), ("dens[oaie]", "rad[oaie]|rarefatt\\w"), ("espand\\w+|dilat\\w+", "contra(?:e|ggono|rre|zione)|restring\\w+"),
        ("veloc\\w+", "lent\\w+"), ("fort[ei]", "debol\\w"), ("vicin\\w", "lontan\\w"), ("apr\\w+|apert\\w", "chiud\\w+|chius\\w"), ("assorb\\w+", "riflett\\w+|rifless\\w"), ("lungh?[oaie]", "cort\\w|brev[ei]"), ("giorn[oi]", "nott[ei]"), ("estat[ei]|estiv\\w", "invern\\w+"), ("nord", "sud"), ("spess[oaie]", "sottil\\w")]
    /// Parole di dubbio che reggono tutto quello che segue ("si pensa che...", "secondo alcuni studiosi..."). "Secondo il principio di Archimede", "10 metri al secondo" e "la teoria della gravita'" non sono dubbi.
    private static let regge = #"ipotes[ie]\w*|ipotizz\w*|(?:e|sembra|pare|appare) (?:molto |poco |piu )?probabil[ei] che|(?:si|ci si) (?:presuppone|presume|pensa|ritiene|suppone|crede)|(?:alcuni|molti|gli|certi|vari|diversi) (?:\w+ ){1,2}(?:pensano|ritengono|credono|suppongono|sospettano)|(?:una|alcune|varie|diverse|altra|altre|certe) teori[ae]|teori[ae](?! (?:di|del|dell|dello|della|dei|degli|delle|cinetica)\b)|suggerisc\w*|sembra(?:no)? che|pare che|secondo (?:l |la |le |gli |i |un |una |uno )?(?:alcun\w+|molt\w+|divers\w+|vari\w*|cert\w+|recent\w+|stud\w+|ricer\w+|espert\w+|scienziat\w+|storic\w+|biolog\w+|astronom\w+|geolog\w+|archeolog\w+)"#
    /// E quelle che riguardano solo la loro proposizione. "Puo'" e "possono" dicono che cosa una cosa sa fare: non sono un dubbio.
    private static let locale = #"forse|probabil(?:e|i|mente)|dovrebb\w*|potrebb\w*|sarebb\w*|avrebb\w*|sembr\w*"#
    private static let forse = #"\b(?:"# + regge + "|" + locale + #")\b"#
    private static func pieghe(_ t: String) -> String { ScriptParser.fold(t).replacingOccurrences(of: "['\u{2019}]", with: " ", options: .regularExpression) }
    /// I pezzi della fonte detti come ipotesi, e tutto il resto.
    private static func ipotesi(_ fonte: String) -> (dubbi: [String], certi: [String]) {
        var dubbi: [String] = [], certi: [String] = []
        func c(_ t: String, _ r: String) -> Range<String.Index>? { t.range(of: r, options: .regularExpression) }
        func parole(_ t: String) -> Int { ScriptParser.content(t.replacingOccurrences(of: forse, with: " ", options: .regularExpression)).count }
        let stacca = #"[;:]|,? (?:ma|mentre|invece|pero|tuttavia|anche se)\b"#
        for intera in ScriptParser.splitSentences(fonte) {
            // "come potrebbe suggerire un'analisi superficiale" non e' un dubbio della fonte
            let f = pieghe(intera).replacingOccurrences(of: #"\bcome (?:potrebbe|si potrebbe|puo) \w+"#, with: "", options: .regularExpression)
            // "se non ci fosse l'aria sarebbe buio", "altrimenti sarebbe": non e' un'ipotesi, e' che cosa succede senza
            let immaginata = c(f, #"\b(?:altrimenti|senza|se (?:\w+ ){0,4}\w+ss(?:e|ero|imo))\b"#) != nil
            for tratto in f.replacingOccurrences(of: stacca, with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init) {
                if let r = c(tratto, #"\b(?:"# + regge + #")\b"#) {
                    // "la causa e' ancora un'ipotesi": quello che la parola regge sta prima
                    let dopo = String(tratto[r.lowerBound...]), prima = String(tratto[..<r.lowerBound])
                    if parole(dopo) >= 2 { dubbi.append(dopo); certi.append(prima) } else { dubbi.append(tratto) }
                    continue
                }
                let P = tratto.replacingOccurrences(of: ",| (?=(?:perche|poiche|dato che|dove|quando)\\b)| e (?=(?:\\w+ ){0,1}(?:\(locale))\\b)", with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init)
                var d = Set(P.indices.filter { c(P[$0], #"\b(?:"# + locale + #")\b"#) != nil })
                if immaginata { d = d.filter { c(P[$0], #"\b(?:forse|probabil\w+)\b"#) != nil } }
                // "Gli anelli, fatti di ghiaccio, potrebbero sparire": da sola non dice di che cosa, valgono anche le vicine
                for k in d where parole(P[k]) < 2 { for v in [k - 1, k + 1] where P.indices.contains(v) { d.insert(v) } }
                for k in P.indices { if d.contains(k) { dubbi.append(P[k]) } else { certi.append(P[k]) } }
            }
        }
        return (dubbi, certi)
    }
    /// La fonte dice "dovrebbero", la frase dice "faranno": un'ipotesi raccontata come certa. Conta solo il dubbio su quella cosa: un "forse" in un'altra proposizione,
    /// o in un'altra citazione della stessa frase, faceva dire "Probabilmente un sottomarino si muove in acqua controllando il suo peso".
    static func troppoSicura(_ frase: String, _ fonte: String) -> Bool {
        let detta = pieghe(dice(frase))
        guard !detta.isEmpty, detta.range(of: forse, options: .regularExpression) == nil else { return false }
        let (dubbi, certi) = ipotesi(fonte)
        guard !dubbi.isEmpty else { return false }
        let mie = Array(Set(ScriptParser.content(detta))), sicure = certi.flatMap { ScriptParser.content($0) }
        return dubbi.contains { d in
            // "a forse 500 metri": in dubbio e' il numero, e basta
            if let r = d.range(of: #"\b(?:forse|probabilmente) (?:\w{1,5} ){0,2}\d[\d.,]*"#, options: .regularExpression), let n = d[r].split(separator: " ").last { return detta.contains(n) }
            let sue = Set(ScriptParser.content(d.replacingOccurrences(of: forse, with: " ", options: .regularExpression)))
            let comuni = mie.filter { w in sue.contains { ScriptParser.sameWord(w, $0) } }
            return comuni.count >= min(2, max(1, sue.count - 1)) && comuni.contains { w in !sicure.contains { ScriptParser.sameWord(w, $0) } }
        }
    }
    /// La frase usa il contrario di quello che dice la fonte: "piu' pressione" quando la fonte dice solo "meno". nil = niente da dire.
    static func rovesciata(_ frase: String, _ fonte: String) -> String? {
        let a = ScriptParser.fold(frase), b = ScriptParser.fold(fonte)
        func ha(_ t: String, _ r: String) -> String? { t.range(of: "\\b(?:\(r))\\b", options: .regularExpression).map { String(t[$0]) } }
        for (x, y) in contrari { for (p, q) in [(x, y), (y, x)] {
            guard let w = ha(a, p), ha(a, q) == nil, ha(b, p) == nil, let v = ha(b, q) else { continue }
            return "dice \"\(w)\" ma la fonte dice \"\(v)\""
        } }
        if troppoSicura(frase, fonte) { return "la fonte lo dice come ipotesi: aggiungi \"probabilmente\"" }
        // "e non si rompe", "sempre", "solo": se la fonte non nega e non assolutizza, non lo fa nemmeno la frase
        let nega = "non|mai|nessun\\w*|senza|niente|nulla|neanche|nemmeno", vietaGia = nega + "|meno|imped\\w+|evita\\w*|elimin\\w+|priv[oaie]|ferm\\w+|manca\\w*|assen\\w+|scompar\\w+|esclu\\w+|solo|soltanto|protegg\\w+|perd\\w+"
        // "Non e' un vetro solo: sono 3 lastre" corregge un'idea sbagliata, non aggiunge un fatto
        let corregge = a.range(of: #"\bnon (?:e|sono|solo|basta|serve a|si tratta)\b[^.!?]*(?::|,? ma\b|,? sono\b|,? e\b)"#, options: .regularExpression) != nil
        if !corregge, let w = ha(a, nega), ha(b, vietaGia) == nil { return "dice \"\(w)\" ma la fonte non lo dice" }
        if let w = ha(a, "sempre|tutt[ie]|ogni volta|unic[oaie]|soltanto"), ha(b, "sempre|ogni|tutt[oaie]|qualsiasi|qualunque|unic[oaie]|sol[oaie]|soltanto|esclusiv\\w+|costantemente|ciascun\\w*") == nil { return "dice \"\(w)\" ma la fonte non lo dice" }
        // "impedisce l'appannamento" quando la fonte dice "si appanna meno": e' di piu' di quello che si sa
        if let w = ha(a, "imped\\w+|elimin\\w+|azzer\\w+|evita\\w*"), ha(b, "imped\\w+|elimin\\w+|azzer\\w+|evita\\w*|protegg\\w+|non") == nil, let v = ha(b, "meno|ridu\\w+|diminui\\w+|rallent\\w+") { return "dice \"\(w)\" ma la fonte dice solo \"\(v)\"" }
        return nil
    }

    /// "I farmaci non possono eliminarli" quando la fonte dice "i farmaci antibiotici": tolta la parola di cui parla la domanda, la frase vale per tutti ed e' falsa.
    static func allargata(_ frase: String, _ fonte: String, domanda: String) -> String? {
        let w = ScriptParser.words(frase), b = ScriptParser.words(fonte), chiavi = Grounding.keywords(domanda)
        for i in w.indices.dropFirst() where w[i].count >= 5 && ["i", "gli", "le", "tutti", "tutte", "dei", "degli", "delle"].contains(w[i - 1]) {
            let dove = b.indices.filter { b[$0] == w[i] }
            guard !dove.isEmpty, dove.allSatisfy({ j in j + 1 < b.count && chiavi.contains { ScriptParser.sameWord($0, b[j + 1]) } }), let j = dove.first, !chiavi.contains(where: { ScriptParser.sameWord($0, w[i]) }),
                  !w.contains(where: { ScriptParser.sameWord($0, b[j + 1]) }) else { continue }
            return "parla di tutti: \"\(w[i])\", la fonte dice solo \"\(w[i]) \(b[j + 1])\""
        }
        return nil
    }
    /// Queste schede, da sole, reggono la frase? Le parole della domanda contano poco: ci sono sempre.
    func regge(_ t: String, _ schede: [SchedaFatto], domanda: String) -> Double {
        guard !schede.isEmpty else { return 0 }
        let fonte = schede.map { "\($0.citazione) \($0.titolo)" }.joined(separator: " ")
        let q = ScriptParser.content(domanda), sue = ScriptParser.content(t).filter { w in !q.contains { ScriptParser.sameWord(w, $0) } }
        let tutto = Grounding.support(t, fonte)
        return sue.count >= 3 ? min(tutto, Grounding.support(sue.joined(separator: " "), fonte) + 0.1) : tutto
    }
    /// Parole che dicono "questo causa quello".
    private static let legame = #"\b(?:perche|poiche|quindi|cosi|percio|in seguito a\w*|per questo|di conseguenza|grazie (?:a|al|alla|ai|agli|alle|allo)|a causa|dovut\w+|caus(?:a|ano|ando|ato|ata)|provoc\w+|cre(?:a|ano|ando|ato)|form(?:ando|ato)|produc\w+|gener(?:a|ano|ando|ato)|rend(?:e|ono|endo)|stimol\w+|fa(?:cendo|nno)? (?:si che|diventare)|trasform\w+|reag\w+|(?:fino a|da|a) (?:formare|creare|generare|produrre|causare|rendere|far)|per (?:la |il |l |una |lo )?(?:grande |maggior |forte )?(?:quantita|presenza|perdita|mancanza|aumento|differenza|azione|via|effetto|colpa))\b"#
    static let minimo = 0.45, minimoPezzo = 0.3

    /// La frase con le sue schede. Se quelle citate non la reggono si cercano quelle giuste; `problema` = non la regge nessuna.
    func prova(_ testo: String, _ citate: [String], _ l: Lavoro) -> Prova {
        // fonte in inglese: il codice guarda quello che puo', il resto lo conferma il Controllore, frase per frase (`confronta`)
        if straniera(citate, l) || citate.isEmpty && !Self.dice(testo).isEmpty && !(l.schede ?? []).isEmpty && (l.schede ?? []).allSatisfy({ $0.lingua == "en" }) {
            let t = Self.dice(testo), s = (l.schede ?? []).filter { citate.contains($0.id) && $0.valore == nil }
            return .init(problema: t.isEmpty ? nil : Inglese.problema(t, s, domanda: l.domanda), schede: citate, certo: true)
        }
        var p = retta(testo, citate, l)
        if p.problema == nil, let q = Self.senzaMotivo(Self.dice(testo), l.schede ?? []) { p.problema = q }
        return p
    }
    func straniera(_ citate: [String], _ l: Lavoro) -> Bool { (l.schede ?? []).contains { $0.lingua == "en" && citate.contains($0.id) } }
    /// "Le foglie sono verdi perche' producono zuccheri": che producono zuccheri la fonte lo dice, che per questo sono verdi no.
    /// Ci vuole almeno una frase della fonte che dica un motivo e parli proprio di quella cosa.
    static func senzaMotivo(_ t: String, _ schede: [SchedaFatto]) -> String? {
        guard let r = t.range(of: #"\s(?:perché|poiché|grazie a\w*|a causa d\w+)\s"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let cosa = Set(ScriptParser.content(t[..<r.lowerBound].replacingOccurrences(of: #"(?i)^\s*(?:in conclusione|insomma|in breve|in sintesi|in pratica)\b"#, with: "", options: .regularExpression))).subtracting(["contro", "verso", "dentro", "sopra", "sotto", "proprio", "sempre"])
        guard cosa.count >= 2 else { return nil }
        let c = schede.contains { s in
            let w = ScriptParser.content(s.citazione + " " + s.titolo)
            return s.valore == nil && spiega(s.citazione, cosa) && cosa.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count * 5 >= cosa.count * 3
        }
        return c ? nil : "nessuna frase della fonte dice il motivo per cui \(t[..<r.lowerBound].prefix(1).lowercased() + t[..<r.lowerBound].dropFirst())"
    }
    /// "Producono il cibo" spiega il cibo, non le piante verdi: con "crea, genera, produce" la cosa da spiegare deve venire dopo il verbo.
    private static func spiega(_ f: String, _ cosa: Set<String>) -> Bool {
        let x = ScriptParser.fold(f)
        if let v = x.range(of: #"\b(?:cre(?:a|ano|ando|ato)|form(?:a|ano|ando|ato)|produc\w+|produrre|gener(?:a|ano|ando|ato)|rend(?:e|ono|endo)|trasform\w+|reag\w+)\b"#, options: .regularExpression) {
            if ScriptParser.content(String(x[v.upperBound...])).contains(where: { w in cosa.contains { ScriptParser.sameWord(ScriptParser.fold($0), w) } }) { return true }
            return causa(x.replacingCharacters(in: v, with: " ")) && x.range(of: #"\b(?:perche|poiche|a causa|dovut\w+|caus\w+|in seguito a\w*|per (?:la )?(?:grande )?quantita)\b"#, options: .regularExpression) != nil
        }
        return causa(f) || SceltaFatti.diceIlMotivo(f)
    }
    static func causa(_ x: String) -> Bool { ScriptParser.fold(x).range(of: legame, options: .regularExpression) != nil }
    private func retta(_ testo: String, _ citate: [String], _ l: Lavoro) -> Prova {
        let t = Self.dice(testo), schede = (l.schede ?? []).filter { $0.valore == nil }
        if t.isEmpty { return .init(problema: nil, schede: citate) }
        func contro(_ s: [SchedaFatto]) -> String? {
            if let p = altroSoggetto(t, s, domanda: l.domanda, tutte: schede, accettati: l.accettati ?? []) { return p }
            if let p = Frasi.fuoriFonte(t, [], s.map(\.citazione), domanda: l.domanda).first { return p + (p.contains("altro fatto") ? "" : " che non e' nella fonte") }
            let f = s.map(\.citazione).joined(separator: " ")
            return Self.rovesciata(t, f) ?? Self.allargata(t, f, domanda: l.domanda)
        }
        func bene(_ s: [SchedaFatto]) -> Bool { regge(t, s, domanda: l.domanda) >= Self.minimo && contro(s) == nil }
        // "l'acqua ha reagito creando l'ossido di ferro" quando una frase parla dell'acqua e un'altra dell'ossido: il legame fra le due non lo dice nessuna
        // (il "Cosi'" con cui comincia una frase la lega a quella prima del video, non e' un fatto)
        // "cosi'" e "quindi" dentro la frase possono solo mettere in fila; "crea", "provoca", "perche'" affermano una causa: quella deve dirla la fonte
        let mia = Frasi.sciolta(t), lega = Self.causa(mia), forte = Self.causa(mia.replacingOccurrences(of: #"(?i)\b(?:così|quindi)\b"#, with: "", options: .regularExpression))
        func vale(_ s: [SchedaFatto]) -> Bool { bene(s) && (!lega || s.contains { bene([$0]) && (!forte || Self.causa($0.citazione) || SceltaFatti.diceIlMotivo($0.citazione)) }) }
        let mie = schede.filter { citate.contains($0.id) }
        if !mie.isEmpty, vale(mie) { return .init(problema: nil, schede: mie.map(\.id)) }
        // "la lastra esterna protegge dai graffi" quando la fonte dice quella interna: un'altra frase che le somiglia meno non la salva
        let voti = schede.map { ($0, regge(t, [$0], domanda: l.domanda)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }, ordine = voti.prefix(4).map(\.0)
        if let x = voti.first, x.1 >= Self.minimo, let r = contro([x.0]) { return .init(problema: r, schede: [x.0.id], certo: true) }
        for s in ordine where vale([s]) { return .init(problema: nil, schede: [s.id]) }
        // due frasi insieme valgono solo se ognuna regge un pezzo vero: parole raccolte qua e la' (il colore da una, il ghiaccio da un'altra che parla d'altro) non sono una fonte
        let pezzi = ordine.filter { regge(t, [$0], domanda: l.domanda) >= Self.minimoPezzo }
        for (i, a) in pezzi.enumerated() { for b in pezzi.dropFirst(i + 1) where vale([a, b]) { return .init(problema: nil, schede: [a.id, b.id]) } }
        if lega, let (a, b) = pezzi.enumerated().lazy.flatMap({ i, a in pezzi.dropFirst(i + 1).map { (a, $0) } }).first(where: { bene([$0, $1]) }) { return .init(problema: "unisce due frasi della fonte: che una causi l'altra non lo dice nessuna", schede: [a.id, b.id]) }
        if forte, let a = (mie + ordine).first(where: { bene([$0]) }) { return .init(problema: "dice che una cosa ne causa un'altra, la fonte no", schede: [a.id]) }
        let restano = mie.isEmpty ? Array(ordine.prefix(1)) : mie
        if !restano.isEmpty, let r = contro(restano) { return .init(problema: r, schede: restano.map(\.id), certo: true) }
        return .init(problema: "le parole sono lontane da quelle della fonte", schede: restano.map(\.id))
    }

    // MARK: Controllore

    func fonteDi(_ ids: [String], _ l: Lavoro) -> String {
        let s = (l.schede ?? []).filter { ids.contains($0.id) }
        return s.isEmpty ? "nessuna" : s.map { "(\($0.titolo)) \($0.citazione)" }.joined(separator: " ")
    }
    static let muta = "non sono riuscito a controllarla"
    private static let chi = "non si capisce chi lo fa: metti il soggetto col suo nome"
    /// Le frasi che il modello non conferma. Senza risposta = non confermata.
    func confronta(_ frasi: [(id: String, f: FraseDetta)], _ l: Lavoro, ancora: Bool = true) async throws -> [String: String] {
        // una frase presa dalla fonte parola per parola non ha niente da confermare
        func piatta(_ t: String) -> String { ScriptParser.words(Frasi.sciolta(t)).joined(separator: " ") }
        let frasi = frasi.filter { x in !(l.schede ?? []).contains { x.f.citate.contains($0.id) && $0.valore == nil && piatta($0.citazione) == piatta(x.f.testo) } }
        guard !frasi.isEmpty else { return [:] }
        // con la fonte in inglese il Controllore e' l'unico che confronta il senso: le guarda una alla volta, non in un elenco
        let inglesi = frasi.filter { straniera($0.f.citate, l) }
        if !inglesi.isEmpty, frasi.count > 1 {
            var out = try await confronta(frasi.filter { x in !inglesi.contains { $0.id == x.id } }, l, ancora: ancora)
            for x in inglesi { out.merge(try await confronta([x], l, ancora: ancora)) { _, b in b } }
            return out
        }
        let testo = "Domanda del video: \(l.domanda)\n\n" + frasi.map { "\($0.id)) \(Self.dice($0.f.testo))\n   fonte: \(fonteDi($0.f.citate, l))" }.joined(separator: "\n") + (ancora ? "" : MetodoFrasi.controlloreAncora(frasi.map(\.id)))
        var no: [String: String] = Dictionary(uniqueKeysWithValues: frasi.map { ($0.id, Self.muta) })
        for r in LettoreFatti.righe(try await chiedi("Controllore", MetodoFrasi.controlloreSystem, testo, MetodoFrasi.controllore)) {
            guard let m = r.range(of: #"^F\d{1,2}(?=\s*[).:|-]|\s+(?:[Ss][IiìÌ]|[Nn][Oo])\b)"#, options: .regularExpression), no[String(r[m])] != nil else { continue }
            // a volte ricopia l'esempio: "F3) F2) SI". Vale il primo numero
            let v = r[m.upperBound...].replacingOccurrences(of: #"^[ ).:|-]*(?:F\d{1,2}[ ).:|-]+)?"#, with: "", options: .regularExpression)
            if v.range(of: #"^s[iì](?![\p{L}])"#, options: [.regularExpression, .caseInsensitive]) != nil { no[String(r[m])] = nil }
            else if v.range(of: #"^no\b"#, options: [.regularExpression, .caseInsensitive]) != nil { let p = v.dropFirst(2).trimmingCharacters(in: CharacterSet(charactersIn: " |:,.-")); no[String(r[m])] = p.isEmpty ? "la fonte non dice questo" : String(p.prefix(160)) }
        }
        // risposta illeggibile ("F1) F2)"): si richiedono solo quelle, una volta. Se non risponde ancora restano da guardare
        let mute = frasi.filter { no[$0.id] == Self.muta }
        if ancora, !mute.isEmpty {
            for m in mute { no[m.id] = nil }
            no.merge(try await confronta(mute, l, ancora: false)) { _, b in b }
        }
        return no
    }
    /// La riscrittura corregge la frase, non la cambia con un'altra. Sulle 57 riscritture del modello base misurate il 27/12, 32 non avevano una parola in comune
    /// con la frase di partenza ("Il sole colpisce solo una parte dello stelo" -> "La pianta ha il nome greco di Helianthus") e 20 di quelle passavano il controllo.
    /// E non aggiunge un perche' che prima non c'era: li' entravano i falsi.
    static func stessaIdea(_ nuova: String, _ vecchia: String) -> Bool {
        giaDetto(nuova, vecchia) >= 0.3 && !causaNuova(nuova, vecchia)
    }
    static func causaNuova(_ nuova: String, _ vecchia: String) -> Bool {
        let causa = { (t: String) in ScriptParser.fold(t).range(of: #"\b(?:perche|poiche|siccome|a causa|grazie a|dovut\w+)\b"#, options: .regularExpression) != nil }
        return causa(nuova) && !causa(vecchia)
    }
    /// Quanto di `nuova` e' gia' stato detto da `detta`: 1 = non aggiunge niente.
    static func giaDetto(_ nuova: String, _ detta: String) -> Double {
        let x = Set(ScriptParser.content(nuova)), y = Set(ScriptParser.content(detta))
        return x.count < 2 ? 0 : Double(x.filter { w in y.contains { ScriptParser.sameWord(w, $0) } }.count) / Double(x.count)
    }

    private static let comuni: Set<String> = ["ogni", "quando", "questo", "questa", "questi", "queste", "anche", "dopo", "prima", "molti", "molte", "alcuni", "alcune", "tutti", "tutte", "nella", "nelle", "negli", "della", "delle", "degli", "dalla", "dalle", "alla", "alle", "sulla", "dove", "come", "perché", "secondo", "sono", "solo", "durante", "così", "quindi", "loro", "altri", "altre"]
    /// Un'ipotesi della fonte resta un'ipotesi.
    func conForse(_ t: String, _ citate: [String], _ l: Lavoro) -> String {
        let f = (l.schede ?? []).filter { citate.contains($0.id) }.map(\.citazione).joined(separator: " ")
        guard Self.troppoSicura(t, f), !t.contains("?"), Frasi.parole(t) < 20, let a = t.first else { return t }
        // "Saturno" resta maiuscolo: lo e' in mezzo a una frase, o le fonti non lo scrivono mai piccolo
        let prima = String(t.prefix { $0.isLetter }), tutte = " " + (l.schede ?? []).map(\.citazione).joined(separator: " ") + " "
        let nome = f.contains(" " + prima) || (prima.count > 3 && !Self.comuni.contains(prima.lowercased()) && tutte.contains(" \(prima) ") && !tutte.contains(" \(prima.lowercased()) "))
        return "Probabilmente " + (nome ? String(a) : a.lowercased()) + t.dropFirst()
    }

    /// Che cosa non va in una frase. `grave` = non si puo' dire; se no e' solo lontana dalle parole della fonte, e resta un dubbio da far vedere.
    private struct Guaio { var perche: String, grave: Bool }

    /// Ogni frase contro la frase citata: prima il codice, poi il modello. Chi non passa si riscrive una volta; se non passa ancora si toglie,
    /// e quello che non si puo' togliere (la risposta, o un testo che resterebbe troppo corto) resta segnato DUBBIO e lo decide la persona.
    func controllore(_ l: inout Lavoro) async throws {
        guard var F = l.frasi, !F.isEmpty else { return }
        let domanda = l.domanda.trimmingCharacters(in: CharacterSet(charactersIn: " ?.")) + "?"
        // una domanda, ma un'altra ("Perche' le foglie sono verdi?"): vale la tua
        if F[0].testo.hasSuffix("?"), Self.giaDetto(l.domanda, F[0].testo) < 0.7, Frasi.parole(domanda) <= ControlloScena.paroleGancio { F[0] = .init(testo: domanda, citate: []) }
        // si comincia sempre con la domanda: se la sua e' stata scartata, o non c'era, si mette la tua
        if !F[0].testo.hasSuffix("?"), !F.contains(where: { $0.testo.hasSuffix("?") }), Frasi.parole(domanda) <= ControlloScena.paroleGancio { F.insert(.init(testo: domanda, citate: []), at: 0); await log("Autore", "mancava la domanda, messa in cima") }
        // il modello ha chiuso con altro: si aggiunge la risposta dello Spiegatore, che poi passa gli stessi controlli delle altre
        let ris = l.spiegazione?.risposta ?? ""
        if !Frasi.risponde(F[F.count - 1].testo, domanda: l.domanda, risposta: ris), (6...ControlloScena.paroleFrase).contains(Frasi.parole(ris)), !F.contains(where: { Frasi.stessa($0.testo, ris) || Self.giaDetto(ris, $0.testo) >= 0.8 }) {
            F.append(.init(testo: ris, citate: schedeDella(ris, l))); await log("Autore", "mancava la risposta, aggiunta in fondo: \(ris)")
        }
        let copia = l
        func codice(_ F: [FraseDetta], _ i: Int, _ ignote: Set<String>, tagliata: Bool = false) -> (Guaio?, [String]) {
            let f = F[i], n = Frasi.parole(f.testo), p = prova(f.testo, f.citate, copia), r = Frasi.Riga(testo: f.testo, fonti: [])
            if n > (i == 0 ? ControlloScena.paroleGancio : ControlloScena.paroleFrase) { return (.init(perche: "e' troppo lunga: \(n) parole", grave: true), p.schede) }
            if let x = Frasi.difettiInPiu([r], domanda: l.domanda, risposta: "", ignote: ignote).detti.first(where: { $0.hasPrefix("la parola") }) { return (.init(perche: x.components(separatedBy: ":")[0], grave: true), p.schede) }
            if Frasi.senzaSenso(f.testo, prima: i > 0 ? F[i - 1].testo : nil, dopoTaglio: tagliata) { return (.init(perche: "da sola non si capisce di che cosa parla", grave: true), p.schede) }
            if Frasi.parlaDelCompito(f.testo) { return (.init(perche: "parla della fonte o del compito, non della cosa", grave: true), p.schede) }
            if i > 0, Frasi.senzaSoggetto(f.testo, prima: F[i - 1].testo) { return (.init(perche: Self.chi, grave: true), p.schede) }
            if i > 0, let n = Frasi.maiNominata(f.testo, prime: [l.domanda] + F[..<i].map(\.testo)) { return (.init(perche: "\"\(n)\" non e' mai stato nominato prima: di' che cos'e'", grave: true), p.schede) }
            if i > 0, Frasi.riempitivo(f.testo, domanda: l.domanda) { return (.init(perche: "non spiega niente", grave: true), p.schede) }
            // stessa fonte e quasi le stesse parole, girate: "indispensabile per la crescita estiva" e "...per la crescita durante l'estate". L'ultima puo' riassumere
            // con fonti diverse ci vuole un po' di piu': su 486 frasi uscite dal modello, da 0,7 in su erano tutte ripetizioni vere, piu' sotto anche passi nuovi della stessa catena
            func girata(_ g: FraseDetta) -> Bool { i < F.count - 1 && ScriptParser.content(f.testo).count >= 4 && Self.giaDetto(f.testo, g.testo) >= (Set(f.citate).isDisjoint(with: g.citate) ? 0.7 : 0.65) }
            if i > 1, (1..<i).contains(where: { Frasi.stessa(F[$0].testo, f.testo) || girata(F[$0]) }) { return (.init(perche: "ripete un'idea gia' detta", grave: true), p.schede) }
            if p.problema == nil, CandidatiWeb.copiata(f.testo, (copia.schede ?? []).filter { p.schede.contains($0.id) }) { return (.init(perche: "e' uguale alla fonte: dillo con parole tue", grave: true), p.schede) }
            return (p.problema.map { .init(perche: $0, grave: p.certo) }, p.schede)
        }
        /// La frase controllata dal codice, gia' col "probabilmente" se la fonte lo dice come ipotesi.
        func prudente(_ F: inout [FraseDetta], _ i: Int, _ ignote: Set<String>) -> Guaio? {
            var (g, ids) = codice(F, i, ignote)
            let t = conForse(F[i].testo, ids, copia)
            if t != F[i].testo { F[i].testo = t; F[i].citate = ids; (g, ids) = codice(F, i, ignote) }
            F[i].citate = ids
            return g
        }
        func durata(_ F: [FraseDetta]) -> Double { TempiScena.stima(F.map(\.testo)) }

        var ignote = await sconosciute(F.map(\.testo), l), no: [String: Guaio] = [:]
        for i in F.indices {
            F[i].testo = Grounding.accents(F[i].testo)
            no["F\(i + 1)"] = prudente(&F, i, ignote)
        }
        let daVedere = F.enumerated().map { (id: "F\($0 + 1)", f: $1) }.filter { !Self.dice($0.f.testo).isEmpty && no[$0.id]?.grave != true }
        for (id, p) in try await confronta(daVedere, l) where p != Self.muta || no[id] == nil { no[id] = .init(perche: p, grave: p != Self.muta) }
        if no.isEmpty { await log("Controllore", "tutte le frasi stanno nelle fonti") } else {
            await log("Controllore", no.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value.perche)" }.joined(separator: "; "))
            // 1. riscritte, una volta sola
            // quelle su cui il Controllore non si e' espresso non sono sbagliate: non si riscrivono, restano da guardare
            let rotte = F.indices.filter { no["F\($0 + 1)"].map { $0.perche != Self.muta } ?? false }
            let raw = rotte.isEmpty ? "" : try await chiedi("Riparatore", MetodoFrasi.riparatoreSystem, "Domanda del video: \(l.domanda)\n\n" + rotte.map { i in
                // chi manca di solito sta nella frase prima: chi riscrive la deve vedere
                "F\(i + 1)) \(F[i].testo)\n   non va: \(no["F\(i + 1)"]!.perche)" + (i > 0 && [Self.chi, "da sola non si capisce di che cosa parla"].contains(no["F\(i + 1)"]!.perche) ? "\n   la frase prima dice: \(F[i - 1].testo)" : "") + "\n   fonte: \(fonteDi(F[i].citate, l))" }.joined(separator: "\n") + MetodoFrasi.riparatoreAncora(rotte.map { "F\($0 + 1)" }), MetodoFrasi.riparatore)
            var rifatte: [Int: FraseDetta] = [:]
            let righe = LettoreFatti.righe(raw)
            for r in righe {
                // una frase da rifare e una sola riga senza numero: e' quella
                let m = r.range(of: #"^F\d{1,2}\s*[).:]\s*"#, options: .regularExpression), sola = m == nil && rotte.count == 1 && righe.count == 1
                guard let n = m.flatMap({ Int(r[$0].filter(\.isNumber)) }) ?? (sola ? rotte[0] + 1 : nil), rotte.contains(n - 1) else { continue }
                let t = String(r[(m?.upperBound ?? r.startIndex)...]).components(separatedBy: "|")[0].trimmingCharacters(in: CharacterSet(charactersIn: " \""))
                if Frasi.parole(t) >= 6, t != F[n - 1].testo, n == F.count ? !Self.causaNuova(t, F[n - 1].testo) : Self.stessaIdea(t, F[n - 1].testo) { rifatte[n - 1] = .init(testo: Grounding.accents(t), citate: F[n - 1].citate) }
            }
            // l'ultima deve ancora dare la risposta: se riscritta parla d'altro vale quella dello Spiegatore, che passa gli stessi controlli
            let u = F.count - 1
            if rotte.contains(u), !(rifatte[u].map { Frasi.risponde($0.testo, domanda: l.domanda, risposta: ris) } ?? false) {
                // ma non se dice la stessa cosa appena bocciata: cambierebbe solo il giro di parole
                rifatte[u] = Self.giaDetto(ris, F[u].testo) < 0.6 && (6...ControlloScena.paroleFrase).contains(Frasi.parole(ris)) ? .init(testo: ris, citate: schedeDella(ris, l)) : nil
            }
            ignote.formUnion(await sconosciute(rifatte.values.map(\.testo), l))
            var nuove: [(id: String, f: FraseDetta)] = []
            for (i, f) in rifatte.sorted(by: { $0.key < $1.key }) {
                var G = F; G[i] = f
                let g = prudente(&G, i, ignote)
                // riscritta ma ancora sbagliata: resta quella di prima, col suo guaio
                if g?.grave == true || G.indices.contains(where: { $0 != i && $0 > 0 && (Frasi.stessa(G[$0].testo, f.testo) || Self.giaDetto(f.testo, G[$0].testo) >= 0.8) }) { continue }
                nuove.append(("F\(i + 1)", G[i])); F = G; no["F\(i + 1)"] = g
            }
            for (id, p) in try await confronta(nuove, l) { no[id] = .init(perche: p, grave: p != Self.muta) }
        }
        for (id, g) in no { F[Int(id.dropFirst())! - 1].dubbio = g.perche }
        // 2. tolte, dall'ultima. La prima se non passa diventa la tua domanda; la risposta non si toglie
        if no["F1"]?.grave == true, Frasi.parole(domanda) <= ControlloScena.paroleGancio { F[0] = .init(testo: domanda, citate: []) }
        for i in F.indices.reversed() where i > 0 && i < F.count - 1 && no["F\(i + 1)"]?.grave == true {
            var G = F
            G.remove(at: i)
            G[i].testo = Frasi.sciolta(G[i].testo)
            guard G.count >= 4, durata(G) >= ControlloScena.durate.lowerBound, !Frasi.senzaSenso(G[i].testo, prima: G[i - 1].testo, dopoTaglio: true) else { continue }
            l.note.append("tolta perche' non passa il controllo (\(no["F\(i + 1)"]!.perche)): \(F[i].testo)")
            F = G
        }
        // troppo lungo: via una frase di mezzo, dal fondo, prima quelle la cui fonte e' gia' usata da un'altra
        // mai quella che da' la risposta: senza, il video non dice quello che ha promesso
        while F.count > 4, durata(F) > massimo || F.count > ControlloScena.frasi {
            let salva = Frasi.laRisposta(F.map(\.testo), domanda: l.domanda, risposta: ris), mezzo = (1..<(F.count - 1)).reversed().filter { $0 != salva }, k = mezzo.first { k in F[k].citate.allSatisfy { x in F.indices.contains { $0 != k && F[$0].citate.contains(x) } } } ?? mezzo.first ?? F.count - 2
            l.note.append("tolta perche' il video era troppo lungo: \(F[k].testo)")
            F.remove(at: k); F[k].testo = Frasi.sciolta(F[k].testo)
        }
        if !F.dropFirst().contains(where: { Frasi.risponde($0.testo, domanda: l.domanda, risposta: ris) }), F[F.count - 1].dubbio == nil { F[F.count - 1].dubbio = "non e' chiaro se risponde alla domanda" }
        let d = durata(F)
        guard d >= ControlloScena.durate.lowerBound else { throw ErroreGiro.nonRiuscito("Le frasi sicure bastano solo per \(Int(d)) secondi: ne servono almeno \(Int(ControlloScena.durate.lowerBound)). Non riempio con cose che non so: prova una domanda piu' ricca.") }
        l.frasi = F
        for n in l.note { await log("Controllore", n) }
        let d2 = F.filter { $0.dubbio != nil }
        await log("Controllore", d2.isEmpty ? "tutte le frasi rimaste hanno passato il controllo" : "restano da guardare: " + d2.map { "\"\($0.testo)\" (\($0.dubbio!))" }.joined(separator: "; "))
    }
    /// Le schede che reggono la risposta dello Spiegatore. In inglese non si trovano dalle parole: valgono quelle dei suoi passi.
    private func schedeDella(_ ris: String, _ l: Lavoro) -> [String] {
        guard (l.schede ?? []).contains(where: { $0.lingua == "en" }) else { return prova(ris, [], l).schede }
        return (l.spiegazione?.anelli.flatMap(\.fatti) ?? []).reduce(into: []) { if !$0.contains($1), $0.count < 4 { $0.append($1) } }
    }
    /// Parole che il vocabolario italiano non conosce e che nella fonte non ci sono.
    func sconosciute(_ testi: [String], _ l: Lavoro) async -> Set<String> {
        let fonte = l.domanda + " " + l.fonti.map { $0.titolo + " " + $0.testo }.joined(separator: " ")
        let w = Set(testi.flatMap { Frasi.daCercare($0, fonte: fonte) })
        return w.isEmpty ? [] : await ignote(w.sorted())
    }
}

/// Quali frasi delle fonti dare allo Spiegatore: prima quelle che dicono il motivo, poi le altre utili.
enum SceltaFatti {
    private static let motivo = #"\b(?:perche|poiche|siccome|giacche|dal momento che|in quanto|grazie a|dovut[oaie]|a causa|causat[oaie]|caus(?:a|ano)|provoc\w*|per via|per effetto|quindi|percio|di conseguenza|cosi (?:che|da)|permett\w*|serv(?:e|ono|ire) (?:a|per)|consent\w*|imped\w*|evita\w*|in modo (?:da|che)|determina\w*|produc(?:e|ono)|fa si che|rend(?:e|ono)|ha(?:nno)? origine|conseguenz\w*|dipend(?:e|ono)|si form(?:a|ano)|nasc(?:e|ono)|responsabil\w*|conferi\w*|funzion[ei]|effett[oi]|because|due to|causes?|allows?|prevents?|so that)\b"#
    private static let storia = #"\b(?:1[0-9]{3}|20[0-2][0-9]|secolo|a\.c\.|spiego|scopri|dimostro|mostro|pubblic\w*|trattato|filosof\w*|astronomo|scienziat\w*|egli|copertin\w*)\b"#
    private static let origine = #"\b(?:ha(?:nno)? origine|dovut[oaie] a\w*|causat[oaie] da\w*|conseguenza|serv(?:e|ono) (?:a|per)|perche|si form(?:a|ano))\b"#
    /// Una frase che comincia riferendosi a quella di prima non si puo' dire da sola.
    static func appesa(_ t: String) -> Bool { ScriptParser.fold(t).range(of: #"^(?:quest\w*|tal[ei]|cio|ess[oaie]|inoltre|infatti|tuttavia|pero|quindi|percio|anche|ma|e|egli|di conseguenza|come risultato|ecco|al contrario|invece|si pensa)\b"#, options: .regularExpression) != nil }
    /// "Quest'ultimo riduce l'affinita'...": chi e' non si sa, e il modello ci mette un nome a caso (con "il ferro" ne e' uscita una frase falsa data per provata).
    static func senzaNome(_ t: String) -> Bool { ScriptParser.fold(t).range(of: #"^(?:quest['’]? ?ultim\w*|ess[oaie]|egli|ella|l[ae] (?:sua|sue)|il suo|i suoi)\b"#, options: .regularExpression) != nil }
    static func parlaDiStoria(_ t: String) -> Bool { ScriptParser.fold(t).range(of: storia, options: .regularExpression) != nil }
    static func diceIlMotivo(_ t: String) -> Bool { ScriptParser.fold(t).range(of: motivo, options: .regularExpression) != nil }
    static func chiedeIlMotivo(_ domanda: String) -> Bool { ScriptParser.fold(domanda).range(of: #"\b(?:perche|come mai|come (?:fa|fanno|funziona|funzionano|nasc\w*|si)|a cosa serv\w*|che cosa succede|cosa succede|why|how)\b"#, options: .regularExpression) != nil }

    /// Continua un ragionamento cominciato prima.
    static func continua(_ t: String) -> Bool { appesa(t) || ScriptParser.fold(t).range(of: #"\b(?:cosi|pertanto|dunque|tale|tali|quest[oaie] (?:fenomeno|process\w+|motivo|effetto|reazion\w+))\b"#, options: .regularExpression) != nil }
    /// Film, canzoni, romanzi: "Bianca come la neve e' un film" non spiega la neve.
    static func opere(_ l: [Grounding.Fact]) -> Set<Int> {
        Set(l.filter { $0.index == 0 && ScriptParser.fold($0.text).range(of: #"\be (?:un['’]?|una|il|la|l['’]|stat[oa] un[ao]?['’]?) ?(?:\w+ ){0,2}(?:film|romanzo|racconto|fiaba|album|singolo|brano|canzone|videogioco|fumetto|manga|anime|serie|dipinto|gruppo musicale|libro|programma|app|software|applicazione)\b"#, options: .regularExpression) != nil }.map(\.article))
    }
    static func chiedeOpere(_ domanda: String) -> Bool { ScriptParser.fold(domanda).range(of: #"\b(?:film|romanz\w+|libr[oi]|canzon[ei]|serie|giochi?|videogioc\w+|album|dipint[oi]|quadr[oi])\b"#, options: .regularExpression) != nil }
    /// Le pagine che parlano della cosa chiesta: nel titolo, o all'inizio della prima frase ("La cipolla e' una pianta..." nella pagina "Allium cepa"). Quelle scelte dalla persona valgono sempre.
    static func pagineGiuste(_ l: [Grounding.Fact], domanda: String) -> Set<Int> {
        let k = Grounding.keywords(domanda), no = chiedeOpere(domanda) ? [] : opere(l)
        func nomina(_ t: String) -> Bool { let w = ScriptParser.content(t); return k.contains { x in w.contains { ScriptParser.sameWord(x, $0) } } }
        return Set(l.filter { f in f.pertinente || f.da?.tipo == .utente || !no.contains(f.article) && (nomina(f.title) || f.index == 0 && nomina(f.text.split(separator: " ").prefix(5).joined(separator: " "))) }.map(\.article))
    }
    /// Una seconda ricerca serve se il motivo manca, o se quasi tutto viene da pagine che parlano d'altro.
    static func cercaAncora(_ scelti: [Grounding.Fact], _ libreria: [Grounding.Fact], domanda: String) -> Bool {
        guard chiedeIlMotivo(domanda) else { return false }
        let mie = pagineGiuste(libreria, domanda: domanda)
        return !haIlMotivo(scelti, domanda: domanda) || scelti.filter { mie.contains($0.article) }.count < 4
    }

    static func scegli(_ tutta: [Grounding.Fact], domanda: String, limite: Int = 12) -> [Grounding.Fact] {
        let chiavi = Grounding.keywords(domanda)
        func quante(_ t: String) -> Int { let w = ScriptParser.content(t); return chiavi.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count }
        func lega(_ f: Grounding.Fact) -> Int { quante(f.text) }
        // le frasi di una pagina che parla d'altro ("Larice" per "perche' cadono le foglie") spiegherebbero quell'altro: valgono solo quelle che nominano due cose della domanda
        let mie = pagineGiuste(tutta, domanda: domanda), strette = tutta.filter { mie.contains($0.article) || !opere(tutta).contains($0.article) && lega($0) >= 2 }
        let libreria = strette.count >= 4 ? strette : tutta, base = Grounding.pick(libreria, topic: domanda, limit: limite)
        // il motivo conta se parla di quello che si chiede: almeno due parole della domanda, o una se la voce e' quella giusta
        var cause: [(i: Int, f: Grounding.Fact, voto: Double)] = []
        // una voce che dice proprio quello che si chiede ("la Luna mostra sempre la stessa faccia" in "Rotazione sincrona"): contano anche i motivi del suo titolo
        let risponde = Set(libreria.filter { f in chiavi.count >= 2 && lega(f) * 3 >= chiavi.count * 2 }.map(\.article))
        for (i, f) in libreria.enumerated() where f.text.count < 330 && diceIlMotivo(f.text) {
            var v = Double(lega(f)) - Double(f.article) * 0.1
            if ScriptParser.overlap(f.title, domanda) { v += 0.6 * Double(max(1, quante(f.title))) }
            else if risponde.contains(f.article), case let t = ScriptParser.content(f.title), !t.isEmpty, case let w = ScriptParser.content(f.text), t.allSatisfy({ x in w.contains { ScriptParser.sameWord(x, $0) } }) { v += 2.2 }
            // chi l'ha scoperto e quando non dice perche' succede
            if ScriptParser.fold(f.text).range(of: storia, options: .regularExpression) != nil { v -= 1.5 }
            if ScriptParser.fold(f.text).range(of: origine, options: .regularExpression) != nil { v += 0.7 }
            if v >= 1.3 { cause.append((i, f, v)) }
        }
        cause.sort { $0.voto != $1.voto ? $0.voto > $1.voto : $0.i < $1.i }
        var out: [Grounding.Fact] = []
        func metti(_ f: Grounding.Fact) { if out.count < limite, !senzaNome(f.text), !out.contains(where: { $0.text == f.text || Grounding.jaccard(ScriptParser.content($0.text), ScriptParser.content(f.text)) > 0.6 }) { out.append(f) } }
        // prima di tutto le frasi che rispondono proprio alla domanda, da qualunque voce vengano: "Le piante sono verdi dal momento che la clorofilla..." sta nella pagina del verde
        if chiedeIlMotivo(domanda) {
            for m in Risposta(domanda).migliori(libreria).prefix(4) {
                if let p = Risposta.prima(libreria, m.i), continua(libreria[m.i].text), p.text.count < 330 { metti(p) }
                metti(libreria[m.i])
            }
        }
        // la spiegazione continua nelle frasi subito dopo: "La luce viene prima rifratta..., poi riflessa..."
        for c in cause.prefix(2) {
            // "Ai nostri occhi arrivano cosi' tutti i colori": il perche' sta nella frase prima, senza quella non si capisce
            var j = c.i
            while j > 0, c.i - j < 2, libreria[j - 1].article == c.f.article, libreria[j - 1].index == libreria[j].index - 1, continua(libreria[j].text) { j -= 1 }
            for k in j..<c.i where libreria[k].text.count < 330 { metti(libreria[k]) }
            metti(c.f)
            for k in 1...3 where c.i + k < libreria.count {
                let f = libreria[c.i + k]
                if f.article == c.f.article, f.text.count < 330, ScriptParser.fold(f.text).range(of: storia, options: .regularExpression) == nil { metti(f) }
            }
        }
        for c in cause.dropFirst(2).prefix(limite / 3) { metti(c.f) }
        for f in base { metti(f) }
        // "sudiamo" non somiglia a "sudorazione": se le parole della domanda non ci sono, valgono l'inizio e i motivi della voce trovata
        if out.count < 4, let a = libreria.first?.article {
            let voce = libreria.filter { $0.article == a && $0.text.count < 330 && ScriptParser.fold($0.text).range(of: storia, options: .regularExpression) == nil }
            for f in Array(voce.prefix(3)) + voce.filter({ diceIlMotivo($0.text) }) + voce { metti(f) }
        }
        // nell'ordine in cui le fonti le dicono: due frasi vicine si spiegano a vicenda
        let ordine = Dictionary(libreria.enumerated().map { ($0.element.text, $0.offset) }, uniquingKeysWith: { a, _ in a })
        return out.sorted { (ordine[$0.text] ?? 0) < (ordine[$1.text] ?? 0) }
    }
    /// Dalle frasi della prima ricerca a quelle da dare allo Spiegatore, cercando ancora solo se manca la risposta. Lo stesso passo per l'app e per le prove vere.
    /// `altre`: la vecchia seconda ricerca, su tutte le fonti: si fa solo se nemmeno l'approfondimento basta.
    static func raccogli(_ prima: [Grounding.Fact], domanda: String, catalogo: Catalogo, limite: Int, rete: ReteFonti = .shared, dillo: (String) async -> Void = { _ in }, altre: (String) async -> [Grounding.Fact]) async -> (libreria: [Grounding.Fact], scelti: [Grounding.Fact]) {
        var l = prima, s = scegli(l, domanda: domanda, limite: limite)
        guard chiedeIlMotivo(domanda) else { return (l, s) }
        let r = Risposta(domanda)
        if !r.trovata(l) {
            await dillo("nelle fonti trovate non c'e' la frase che risponde: cerco le voci collegate")
            let n = await Approfondisci.cerca(domanda, libreria: l, rete: rete)
            if !n.isEmpty { l += n; s = scegli(l, domanda: domanda, limite: limite); await dillo("trovato in: " + n.map(\.title).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")) }
        }
        if r.migliori(l).isEmpty, cercaAncora(s, l, domanda: domanda) {
            await dillo("le fonti trovate spiegano poco: cerco ancora")
            l = unite(l, await altre(secondaRicerca(domanda, catalogo)), domanda: domanda)
            s = scegli(l, domanda: domanda, limite: limite)
        }
        return (l, s)
    }
    /// Se la prima ricerca non dice il motivo si cerca la voce della cosa che si vede ("arcobaleno"): i verbi della domanda ("vediamo") portano a pagine che non c'entrano.
    static func secondaRicerca(_ domanda: String, _ catalogo: Catalogo) -> String {
        let nomi = catalogo.costruttori.values.flatMap(\.parole), w = Grounding.keywords(domanda).filter { k in nomi.contains { ScriptParser.sameWord(ScriptParser.fold($0), k) } }
        return w.isEmpty ? domanda + " causa spiegazione" : w.joined(separator: " ")
    }
    /// Le frasi delle due ricerche insieme, senza quelle che non nominano niente della domanda, ne' nel testo ne' nel titolo.
    static func unite(_ a: [Grounding.Fact], _ b: [Grounding.Fact], domanda: String) -> [Grounding.Fact] {
        let k = Grounding.keywords(domanda), base = (a.map(\.article).max() ?? -1) + 1
        return a + b.filter { f in !a.contains { $0.text == f.text } && ScriptParser.content(f.title + " " + f.text).contains { w in k.contains { ScriptParser.sameWord($0, w) } } }
            .map { .init(title: $0.title, text: $0.text, article: base + $0.article, index: $0.index, url: $0.url, da: $0.da, pertinente: $0.pertinente) }
    }
    /// Il motivo di quello che si chiede, non di un'altra cosa della stessa pagina.
    static func haIlMotivo(_ f: [Grounding.Fact], domanda: String? = nil) -> Bool {
        let k = domanda.map(Grounding.keywords) ?? []
        return f.contains { x in diceIlMotivo(x.text) && (k.isEmpty || ScriptParser.content(x.text + " " + x.title).contains { w in k.contains { ScriptParser.sameWord($0, w) } }) }
    }
}
