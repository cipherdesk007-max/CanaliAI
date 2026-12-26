import Foundation

/// Che cosa regge una frase: le sue schede, oppure perche' non sta in piedi.
struct Prova: Hashable, Sendable {
    var problema: String?
    var schede: [String]
    init(problema: String?, schede: [String]) { self.problema = problema; self.schede = schede }
}

// Ogni frase con un fatto poggia su una scheda citata. Prima lo guarda il codice (parole, numeri, contrari), poi il modello confronta frase e fonte:
// il modello puo' solo fermare, mai promuovere quello che il codice ha fermato.
extension Giro {
    /// La parte che afferma qualcosa: le domande non sono fatti.
    static func dice(_ t: String) -> String { ScriptParser.splitSentences(t).filter { !$0.trimmingCharacters(in: .whitespaces).hasSuffix("?") }.joined(separator: " ") }

    private static let contrari: [(String, String)] = [("piu", "meno"), ("aument\\w+", "diminui\\w+"), ("cresc\\w+", "cala(?:no|re)?"), ("sal(?:gono|ire|ita)", "scend\\w+|disces\\w"), ("cald\\w+", "fredd\\w+"), ("dentro|intern\\w+", "fuori|estern\\w+"),
        ("sopra", "sotto"), ("maggior\\w*", "minor\\w*"), ("grand[ei]", "piccol\\w"), ("alt[oaie]", "bass[oaie]"), ("pesant\\w", "legger\\w"), ("dens[oaie]", "rad[oaie]|rarefatt\\w"), ("espand\\w+|dilat\\w+", "contra(?:e|ggono|rre|zione)|restring\\w+"),
        ("veloc\\w+", "lent\\w+"), ("fort[ei]", "debol\\w"), ("vicin\\w", "lontan\\w"), ("apr\\w+|apert\\w", "chiud\\w+|chius\\w"), ("assorb\\w+", "riflett\\w+|rifless\\w"), ("lungh?[oaie]", "cort\\w|brev[ei]"), ("giorn[oi]", "nott[ei]"), ("estat[ei]|estiv\\w", "invern\\w+"), ("nord", "sud"), ("spess[oaie]", "sottil\\w")]
    private static let forse = #"\b(?:forse|probabil\w*|ipotes\w*|ipotizz\w*|(?:si|ci si) (?:presuppone|presume|pensa|ritiene|suppone|crede)|dovrebb\w*|potrebb\w*|sarebb\w*|avrebb\w*|teori[ae]|suggerisc\w*|sembr\w*|secondo)\b"#
    /// La fonte dice "dovrebbero", la frase dice "faranno": un'ipotesi raccontata come certa.
    static func troppoSicura(_ frase: String, _ fonte: String) -> Bool {
        func c(_ t: String) -> Bool { ScriptParser.fold(t).range(of: forse, options: .regularExpression) != nil }
        return !dice(frase).isEmpty && c(fonte) && !c(frase)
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

    /// Queste schede, da sole, reggono la frase? Le parole della domanda contano poco: ci sono sempre.
    func regge(_ t: String, _ schede: [SchedaFatto], domanda: String) -> Double {
        guard !schede.isEmpty else { return 0 }
        let fonte = schede.map { "\($0.soggetto) \($0.proprieta) \($0.condizione). \($0.citazione) \($0.titolo)" }.joined(separator: " ")
        let q = ScriptParser.content(domanda), sue = ScriptParser.content(t).filter { w in !q.contains { ScriptParser.sameWord(w, $0) } }
        let tutto = Grounding.support(t, fonte)
        return sue.count >= 3 ? min(tutto, Grounding.support(sue.joined(separator: " "), fonte) + 0.1) : tutto
    }
    static let minimo = 0.45

    /// La frase con le sue schede. Se quelle citate non la reggono si cercano quelle giuste; se non c'e' nessuna, la riga e' da rifare.
    func prova(_ testo: String, _ citate: [String], _ l: Lavoro) -> Prova {
        if let p = problema(testo, l, citate: nil, stretto: false) { return .init(problema: p, schede: citate) }
        let t = Self.dice(testo), schede = l.schede ?? []
        if t.isEmpty { return .init(problema: nil, schede: citate) }
        func vale(_ s: [SchedaFatto]) -> Bool { regge(t, s, domanda: l.domanda) >= Self.minimo && Self.rovesciata(t, s.map { "\($0.soggetto) \($0.proprieta) \($0.condizione) \($0.citazione)" }.joined(separator: " ")) == nil }
        let mie = schede.filter { citate.contains($0.id) }
        if vale(mie) { return .init(problema: nil, schede: citate) }
        // "la lastra esterna protegge dai graffi" quando la scheda dice quella interna: un'altra scheda che le somiglia meno non la salva
        func contro(_ s: [SchedaFatto]) -> String? { Self.rovesciata(t, s.map { "\($0.soggetto) \($0.proprieta) \($0.condizione) \($0.citazione)" }.joined(separator: " ")) }
        if let s = schede.max(by: { regge(t, [$0], domanda: l.domanda) < regge(t, [$1], domanda: l.domanda) }), regge(t, [s], domanda: l.domanda) >= Self.minimo, let r = contro([s]) { return .init(problema: r, schede: [s.id]) }
        // i numeri restano legati alla scheda da cui vengono
        let numeri = mie.filter { s in s.valore != nil && t.contains(NumeriIt.scrivi(s.valore!, s.decimali)) }
        let ordine = schede.filter { s in !numeri.contains { $0.id == s.id } }.map { ($0, regge(t, [$0], domanda: l.domanda)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(4).map(\.0)
        for s in ordine where vale(numeri + [s]) { return .init(problema: nil, schede: (numeri + [s]).map(\.id)) }
        for (i, a) in ordine.enumerated() { for b in ordine.dropFirst(i + 1) where vale(numeri + [a, b]) { return .init(problema: nil, schede: (numeri + [a, b]).map(\.id)) } }
        if let r = Self.rovesciata(t, (mie.isEmpty ? Array(ordine.prefix(1)) : mie).map(\.citazione).joined(separator: " ")), !(mie.isEmpty && ordine.isEmpty) { return .init(problema: r, schede: citate) }
        return .init(problema: "nessuna scheda dice questo: di' solo quello che c'e' in una scheda e scrivi quale dopo |" + (ordine.first.map { ", per esempio \($0.id): \($0.citazione.prefix(140))" } ?? ""), schede: citate)
    }

    // MARK: Controllore

    static let controlloreSystem = """
    Confronti le frasi di un video con la loro fonte. Per ogni frase scrivi una riga sola, col suo numero:
    F2) SI   se tutto quello che dice la frase c'e' nella fonte, anche con altre parole
    F2) NO | che cosa non torna   se la frase aggiunge, cambia o rovescia qualcosa
    Attento a: causa ed effetto scambiati, cose diverse confuse, "sempre" o "solo" che la fonte non dice. Niente altro testo.
    """
    static let correttoreSystem = """
    Riscrivi frasi di un video in modo che dicano solo quello che c'e' nella fonte. Parole semplici, massimo 16 parole. La parola indicata deve restare uguale nella frase.
    Per ogni frase scrivi una riga sola: F2) la frase nuova
    """
    private func fonteDi(_ ids: [String], _ l: Lavoro) -> String {
        (l.schede ?? []).filter { ids.contains($0.id) }.map { $0.conto == nil ? $0.citazione : "\($0.soggetto), \($0.proprieta): \($0.scritto)" }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: " ")
    }
    /// Le frasi che il modello non conferma. Senza risposta = non confermata.
    private func confronta(_ frasi: [Scena.Frase], _ l: Lavoro) async throws -> [String: String] {
        guard !frasi.isEmpty else { return [:] }
        let testo = "Domanda del video: \(l.domanda)\n\n" + frasi.map { "\($0.id)) \(Self.dice($0.testo))\n   fonte: \(fonteDi(l.citate?[$0.id] ?? [], l))" }.joined(separator: "\n")
        var no: [String: String] = Dictionary(uniqueKeysWithValues: frasi.map { ($0.id, "non sono riuscito a controllarla") })
        for r in LettoreFatti.righe(try await chiedi("Controllore", Self.controlloreSystem, testo, TettoGiro.controllore)) {
            guard let m = r.range(of: #"^F\d{1,2}(?=\s*[).:|-]|\s+(?:[Ss][IiìÌ]|[Nn][Oo])\b)"#, options: .regularExpression), no[String(r[m])] != nil else { continue }
            // "F3) F2) SI": copia anche il numero dell'esempio, la risposta e' quella dopo
            let v = String(r[m.upperBound...]).replacingOccurrences(of: #"^[\s).:|-]*(?:F\d{1,2}\s*[).:|-]+\s*)*"#, with: "", options: .regularExpression)
            if v.range(of: #"^s[iì]\b"#, options: [.regularExpression, .caseInsensitive]) != nil { no[String(r[m])] = nil }
            else if v.range(of: #"^no\b"#, options: [.regularExpression, .caseInsensitive]) != nil { let p = v.dropFirst(2).trimmingCharacters(in: CharacterSet(charactersIn: " |:,.-")); no[String(r[m])] = p.isEmpty ? "la fonte non dice questo" : String(p.prefix(160)) }
        }
        // la stessa frase detta due volte non puo' essere vera una volta sola
        for f in frasi where no[f.id] == nil { if let g = frasi.first(where: { no[$0.id] != nil && Self.uguali($0.testo, f.testo) }) { no[f.id] = no[g.id] } }
        return no
    }
    /// Due frasi che dicono la stessa cosa con le stesse parole.
    static func uguali(_ a: String, _ b: String) -> Bool {
        let x = Set(ScriptParser.content(a)), y = Set(ScriptParser.content(b))
        guard min(x.count, y.count) >= 2 else { return ScriptParser.fold(a) == ScriptParser.fold(b) }
        return x.filter { w in y.contains { ScriptParser.sameWord(w, $0) } }.count * 5 >= max(x.count, y.count) * 4
    }

    /// Quanto di `nuova` e' gia' stato detto da `detta`: 1 = non aggiunge niente.
    static func giaDetto(_ nuova: String, _ detta: String) -> Double {
        let x = Set(ScriptParser.content(nuova)), y = Set(ScriptParser.content(detta))
        return x.count < 2 ? 0 : Double(x.filter { w in y.contains { ScriptParser.sameWord(w, $0) } }.count) / Double(x.count)
    }

    /// Frase contro fonte: chi non passa si riscrive una volta, poi si toglie; se il video non regge senza, resta un dubbio e decide la persona.
    func controllore(_ l: inout Lavoro) async throws {
        guard l.dubbi == nil, let s0 = l.scena else { return }
        // una frase presa dalla fonte parola per parola non ha niente da confermare
        let pari = Set((l.schede ?? []).filter { $0.conto == nil }.map { ScriptParser.fold(Self.senzaAttacco($0.citazione)).trimmingCharacters(in: .punctuationCharacters) })
        func daVedere(_ s: Scena) -> [Scena.Frase] { s.frasi.filter { !Self.dice($0.testo).isEmpty && !pari.contains(ScriptParser.fold($0.testo).trimmingCharacters(in: .punctuationCharacters)) } }
        var no = try await confronta(daVedere(s0), l)
        guard !no.isEmpty else { l.dubbi = [:]; await log("Controllore", "tutte le frasi stanno nelle fonti"); return }
        await log("Controllore", no.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "; "))

        let comp = Compilatore(catalogo, controllo: controllo), q = Compilatore.Domanda(id: l.id, seme: l.seme, domanda: l.domanda, risposta: l.spiegazione?.risposta ?? ""), copia = l, sog = soggetti(l), schede = l.schede ?? []
        func compila(_ r: [RigaCopione]) -> Compilatore.Esito { comp.compila(comp.sistema(r, sog, schede: schede), q, schede: schede) { prova($0, $1, copia) } }
        var righe = RigaCopione.copione(l.copione ?? "")
        func posto(_ id: String) -> Int? { let f = righe.indices.filter { if case .frase = righe[$0].tipo { true } else { false } }; let n = (Int(id.dropFirst()) ?? 0) - 1; return f.indices.contains(n) ? f[n] : nil }
        func tieni(_ r: [RigaCopione], _ e: Compilatore.Esito) { righe = r; l.scena = e.scena; l.citate = e.citate; l.copione = r.map(\.testo).joined(separator: "\n") }

        // 1. riscritte
        let rotte = s0.frasi.filter { no[$0.id] != nil }
        let raw = try await chiedi("Riparatore", Self.correttoreSystem, "Domanda del video: \(l.domanda)\n\n" + rotte.map { f in
            "\(f.id)) \(f.testo)\n   non va: \(no[f.id]!)\n   fonte: \(fonteDi(l.citate?[f.id] ?? [], l))" + (f.immagini.isEmpty ? "" : "\n   parole da tenere: " + f.immagini.map(\.parola).joined(separator: ", ")) }.joined(separator: "\n"), TettoGiro.righe)
        var rifatte: Set<String> = []
        for r in LettoreFatti.righe(raw) {
            guard let m = r.range(of: #"^F\d{1,2}\s*[).:]\s*"#, options: .regularExpression), let id = rotte.first(where: { r[m].hasPrefix($0.id + ")") || r[m].hasPrefix($0.id + ".") || r[m].hasPrefix($0.id + ":") || r[m].hasPrefix($0.id + " ") })?.id, let i = posto(id) else { continue }
            let t = String(r[m.upperBound...]).components(separatedBy: "|")[0].trimmingCharacters(in: .whitespaces)
            guard ScriptParser.words(t).count >= 4, t.range(of: #"(?i)[\s,](?:sia|e|o|di|che|con|per|da|in|se|ma|non|il|la|un|una)[.!?]*$"#, options: .regularExpression) == nil, !(l.scena?.frasi.contains { $0.id != id && Self.uguali($0.testo, t) } ?? false), let x = RigaCopione.leggi("\(id) \(t) | \((l.citate?[id] ?? []).joined(separator: " "))") else { continue }
            var via = righe; via[i] = x
            let e = compila(via)
            if e.bloccanti.isEmpty, let s = e.scena, (24...52).contains(TempiScena.stima(s).durata) { tieni(via, e); rifatte.insert(id) }
        }
        if !rifatte.isEmpty, let s = l.scena {
            let ancora = try await confronta(daVedere(s).filter { rifatte.contains($0.id) }, l)
            for id in rifatte { no[id] = ancora[id] }
        }
        // 2. tolte, dall'ultima: gli id dopo quella tolta scalano di uno
        for id in no.keys.sorted(by: { (Int($0.dropFirst()) ?? 0) > (Int($1.dropFirst()) ?? 0) }) {
            guard let i = posto(id), let f = l.scena?.frasi, f.last?.id != id, f.first?.id != id else { continue }     // la risposta non si toglie
            var via = righe, j = i + 1
            while j < via.count, case .immagine = via[j].tipo { j += 1 }
            via.removeSubrange(i..<j)
            // un atto rimasto vuoto va via con la sua frase
            if i > 0, case .atto = via[i - 1].tipo, i >= via.count || { if case .atto = via[i].tipo { true } else { false } }() { via.remove(at: i - 1) }
            let e = compila(via)
            guard e.bloccanti.isEmpty, let s = e.scena, TempiScena.stima(s).durata >= 25 else { continue }
            let n = Int(id.dropFirst())!
            l.note.append("tolta perche' la fonte non lo dice (\(no[id]!)): \(f.first { $0.id == id }?.testo ?? "")")
            tieni(via, e)
            no[id] = nil
            no = Dictionary(uniqueKeysWithValues: no.map { k, v in let m = Int(k.dropFirst()) ?? 0; return (m > n ? "F\(m - 1)" : k, v) })
        }
        // 3. il video sarebbe troppo corto senza: al posto della frase non confermata va una frase della fonte, parola per parola
        let tema = Grounding.keywords(l.domanda) + ScriptParser.content(l.spiegazione?.risposta ?? "")
        func voto(_ t: String) -> Int { let w = ScriptParser.content(t); return min(3, tema.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count) * 2 + (SceltaFatti.diceIlMotivo(t) ? 1 : 0) }
        for id in no.keys.sorted() {
            guard let i = posto(id), let f = l.scena?.frasi, f.first?.id != id else { continue }
            let usate = Set((l.citate ?? [:]).filter { $0.key != id }.values.flatMap { $0 }), dette = f.filter { $0.id != id }.map(\.testo)
            let idee = schede.filter { $0.valore == nil && $0.conto == nil && !usate.contains($0.id) }.map { (id: $0.id, t: Self.senzaAttacco($0.citazione)) }
                .filter { x in !x.t.contains(where: \.isNumber) && (4...18).contains(ScriptParser.words(x.t).count) && !SceltaFatti.appesa(x.t) && voto(x.t) >= 2 && Grounding.keywords(l.domanda).contains { k in ScriptParser.content(x.t).contains { ScriptParser.sameWord(k, $0) } } && !dette.contains { Self.uguali($0, x.t) || Self.giaDetto(x.t, $0) >= 0.8 } }
            var j = i + 1
            while j < righe.count, case .immagine = righe[j].tipo { j += 1 }
            for x in idee.sorted(by: { voto($0.t) > voto($1.t) }) {
                guard let r = RigaCopione.leggi("\(id) \(x.t) | \(x.id)"), let m = comp.ripieghi(x.t, sog).first(where: { m in !righe.contains { $0.testo == m.testo } }) else { continue }
                let via = Array(righe[..<i]) + [r, m] + Array(righe[j...]), e = compila(via)
                guard e.bloccanti.isEmpty, let s = e.scena, s.frasi.count == f.count, (25...52).contains(TempiScena.stima(s).durata) else { continue }
                l.note.append("messa la frase della fonte (\(no[id]!)) al posto di: \(f.first { $0.id == id }?.testo ?? "")")
                tieni(via, e); no[id] = nil; break
            }
        }
        l.dubbi = no
        await log("Controllore", no.isEmpty ? "dopo le correzioni tutte le frasi stanno nelle fonti" : "restano da guardare: " + no.keys.sorted().joined(separator: ", "))
    }
}

/// Quali frasi delle fonti dare al Notaio: prima quelle che dicono il motivo, poi le altre utili.
enum SceltaFatti {
    private static let motivo = #"\b(?:perche|poiche|siccome|giacche|grazie a|dovut[oaie]|a causa|causat[oaie]|caus(?:a|ano)|provoc\w*|per via|per effetto|quindi|percio|di conseguenza|cosi (?:che|da)|permett\w*|serv(?:e|ono|ire) (?:a|per)|consent\w*|imped\w*|evita\w*|in modo (?:da|che)|determina\w*|produc(?:e|ono)|fa si che|rend(?:e|ono)|ha(?:nno)? origine|conseguenz\w*|dipend(?:e|ono)|si form(?:a|ano)|nasc(?:e|ono)|responsabil\w*|conferi\w*|funzion[ei]|effett[oi]|because|due to|causes?|allows?|prevents?|so that)\b"#
    private static let storia = #"\b(?:1[0-9]{3}|20[0-2][0-9]|secolo|a\.c\.|spiego|scopri|dimostro|mostro|pubblic\w*|trattato|filosof\w*|astronomo|scienziat\w*|egli|copertin\w*)\b"#
    private static let origine = #"\b(?:ha(?:nno)? origine|dovut[oaie] a\w*|causat[oaie] da\w*|conseguenza|serv(?:e|ono) (?:a|per)|perche|si form(?:a|ano))\b"#
    /// Una frase che comincia riferendosi a quella di prima non si puo' dire da sola.
    static func appesa(_ t: String) -> Bool { ScriptParser.fold(t).range(of: #"^(?:quest\w*|tal[ei]|cio|ess[oaie]|inoltre|infatti|tuttavia|pero|quindi|percio|anche|ma|e|egli|di conseguenza|come risultato|ecco|al contrario|invece|si pensa)\b"#, options: .regularExpression) != nil }
    /// "Quest'ultimo riduce l'affinita'...": chi e' non si sa, e il modello ci mette un nome a caso (con "il ferro" ne e' uscita una frase falsa data per provata).
    static func senzaNome(_ t: String) -> Bool { ScriptParser.fold(t).range(of: #"^(?:quest['’]? ?ultim\w*|ess[oaie]|egli|ella|l[ae] (?:sua|sue)|il suo|i suoi)\b"#, options: .regularExpression) != nil }
    static func diceIlMotivo(_ t: String) -> Bool { ScriptParser.fold(t).range(of: motivo, options: .regularExpression) != nil }
    static func chiedeIlMotivo(_ domanda: String) -> Bool { ScriptParser.fold(domanda).range(of: #"\b(?:perche|come mai|come (?:fa|fanno|funziona|funzionano)|a cosa serv\w*|che cosa succede|cosa succede|why|how)\b"#, options: .regularExpression) != nil }

    static func scegli(_ libreria: [Grounding.Fact], domanda: String, limite: Int = 12) -> [Grounding.Fact] {
        let base = Grounding.pick(libreria, topic: domanda, limit: limite), chiavi = Grounding.keywords(domanda)
        func lega(_ f: Grounding.Fact) -> Int { let w = ScriptParser.content(f.text); return chiavi.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count }
        // il motivo conta se parla di quello che si chiede: almeno due parole della domanda, o una se la voce e' quella giusta
        var cause: [(i: Int, f: Grounding.Fact, voto: Double)] = []
        // una voce che dice proprio quello che si chiede ("la Luna mostra sempre la stessa faccia" in "Rotazione sincrona"): contano anche i motivi del suo titolo
        let risponde = Set(libreria.filter { f in chiavi.count >= 2 && lega(f) * 3 >= chiavi.count * 2 }.map(\.article))
        for (i, f) in libreria.enumerated() where f.text.count < 330 && diceIlMotivo(f.text) {
            var v = Double(lega(f)) - Double(f.article) * 0.1
            if ScriptParser.overlap(f.title, domanda) { v += 0.6 }
            else if risponde.contains(f.article), case let t = ScriptParser.content(f.title), !t.isEmpty, case let w = ScriptParser.content(f.text), t.allSatisfy({ x in w.contains { ScriptParser.sameWord(x, $0) } }) { v += 2.2 }
            // chi l'ha scoperto e quando non dice perche' succede
            if ScriptParser.fold(f.text).range(of: storia, options: .regularExpression) != nil { v -= 1.5 }
            if ScriptParser.fold(f.text).range(of: origine, options: .regularExpression) != nil { v += 0.7 }
            if v >= 1.3 { cause.append((i, f, v)) }
        }
        cause.sort { $0.voto != $1.voto ? $0.voto > $1.voto : $0.i < $1.i }
        var out: [Grounding.Fact] = []
        func metti(_ f: Grounding.Fact) { if out.count < limite, !senzaNome(f.text), !out.contains(where: { $0.text == f.text || Grounding.jaccard(ScriptParser.content($0.text), ScriptParser.content(f.text)) > 0.6 }) { out.append(f) } }
        // la spiegazione continua nelle frasi subito dopo: "La luce viene prima rifratta..., poi riflessa..."
        for c in cause.prefix(2) {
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
    /// Il motivo di quello che si chiede, non di un'altra cosa della stessa pagina.
    static func haIlMotivo(_ f: [Grounding.Fact], domanda: String? = nil) -> Bool {
        let k = domanda.map(Grounding.keywords) ?? []
        return f.contains { x in diceIlMotivo(x.text) && (k.isEmpty || ScriptParser.content(x.text + " " + x.title).contains { w in k.contains { ScriptParser.sameWord($0, w) } }) }
    }
}
