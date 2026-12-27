import Foundation

// I componenti che l'AI si fa da sola. Mentre prepara un video il codice si accorge che a una frase manca un grafico, un'animazione, un effetto o uno
// schema: prima si guarda se ce n'e' gia' uno tenuto, se no il laboratorio lo scrive, lo prova e lo guarda. Un tentativo ha un tempo e un numero di prove:
// se non riesce il video si fa con quello che c'e'. Qui c'e' solo la parte che si prova senza telefono; il resto e' in AppStore+Componenti.swift.

enum GenereComponente: String, Codable, CaseIterable, Sendable {
    case grafico, crescita, percento, sequenza, animazione, effetto
    var dice: String {
        switch self {
        case .grafico: "un grafico"
        case .crescita: "un numero che cambia"
        case .percento: "una percentuale"
        case .sequenza: "uno schema a passi"
        case .animazione: "un'animazione"
        case .effetto: "un effetto"
        }
    }
    /// Cambiando i dati fa vedere un'altra cosa: vale per ogni video. Gli altri valgono solo per la stessa cosa.
    var daDati: Bool { self != .animazione && self != .effetto }
}

/// Quello che manca a una frase, coi dati presi dalla frase: il modello scrive il disegno, non i numeri.
struct BucoVideo: Equatable, Sendable {
    var frase: String, testo: String, genere: GenereComponente, titolo: String, dati: Dato
    /// Parole che nel disegno si devono leggere.
    var scritte: [String]
    /// Per animazioni ed effetti: le parole che contano, per ritrovare un componente gia' fatto.
    var chiavi: Set<String> = []

    var scopo: String {
        let d = "Disegno a tempo per uno Short. La frase detta dalla voce: \"\(testo)\"\n"
        switch genere {
        case .grafico: return d + "Grafico a barre: una barra per ogni valore, cresce da zero con t, sotto il suo nome e sopra il suo numero con d.unita. La barra piu' alta in arancio, le altre grigie. In alto d.titolo."
        case .crescita: return d + "Un numero grande al centro che va da d.da a d.a con t (usa formatta(x, 0) e d.unita), e sotto una linea che va da d.da a d.a mentre il numero cambia. In alto d.titolo."
        case .percento: return d + "Un anello che si riempie con t fino a d.percento su 100, al centro il numero che cresce con il segno %. In alto d.titolo."
        case .sequenza: return d + "Uno schema a passi, dall'alto in basso: per ogni voce di d.passi un riquadro con la sua scritta; compaiono uno dopo l'altro con t, con una freccia fra un riquadro e quello dopo. In alto d.titolo."
        case .animazione: return d + "Fai vedere quello che succede in questa frase, con poche sagome grandi e chiare che si muovono con t. La cosa principale in arancio, il resto grigio. In alto d.titolo."
        case .effetto: return d + "Fai vedere l'effetto (\(titolo)) con tante forme semplici che si muovono con t e riempiono il centro. In alto d.titolo."
        }
    }
    /// Dati della stessa forma ma diversi: se il disegno non li segue ha i numeri scritti dentro, e non si puo' riusare.
    var altri: Dato? {
        switch genere {
        case .grafico: .oggetto(["titolo": .testo("Prova"), "nomi": .lista(["Uno", "Due", "Tre", "Quattro"].map(Dato.testo)), "valori": .lista([12, 48, 30, 21].map(Dato.numero)), "unita": .testo("kg")])
        case .crescita: .oggetto(["titolo": .testo("Prova"), "da": .numero(900), "a": .numero(40), "unita": .testo("m")])
        case .percento: .oggetto(["titolo": .testo("Prova"), "percento": .numero(23)])
        case .sequenza: .oggetto(["titolo": .testo("Prova"), "passi": .lista(["inizio", "in mezzo", "dopo ancora", "fine"].map(Dato.testo))])
        case .animazione, .effetto: nil
        }
    }
}

enum Componenti {
    static let larghezza = 1080, altezza = 1200
    /// Quanti fotogrammi porta la scena: due secondi e mezzo a 12 al secondo, il resto lo fa la pagina 3D sfumando.
    static let fotogrammi = 32
    /// In un video: al massimo due, al massimo quattro minuti in tutto, tre prove l'uno.
    static let perVideo = 2, minuti = 4.0, prove = 2

    // MARK: accorgersene

    private static func norma(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it")).replacingOccurrences(of: "\u{2019}", with: "'") }
    private static func gruppi(_ r: String, _ s: String) -> [[String]] {
        guard let e = try? NSRegularExpression(pattern: r, options: .caseInsensitive) else { return [] }
        return e.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" } }
    }
    private static let vuote: Set = ["parte", "volta", "modo", "cosa", "media", "caso", "fatto", "resto", "loro", "suo", "sua", "stesso", "stessa", "cui", "quale", "quali", "altro", "altra", "altri", "altre", "prima", "poi", "fine", "gente", "quantita", "circa"]
    /// Il primo nome dopo un articolo: "l'uomo a 37" -> uomo.
    static func nome(_ s: String) -> String? {
        gruppi(#"(?<![\p{L}'])(?:(?:il|lo|la|i|gli|le|un|uno|una|del|dello|della|dei|degli|delle|nel|nella|nei|nelle|al|allo|alla|ai)\s+|(?:l|un|dell|nell|all)['\u2019])(\p{L}{3,})"#, s).map { $0[1].lowercased() }.first { !vuote.contains(norma($0)) }
    }
    private static func maiuscola(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    private static func numero(_ s: String) -> Double? { Programmino.numeri(s.trimmingCharacters(in: CharacterSet(charactersIn: ".,"))).flatMap { $0.count == 1 ? $0[0] : nil } }
    private static let cifra = #"\d+(?:\.\d{3})*(?:,\d+)?"#
    /// L'unita' subito dopo il numero. "volte", "e", "anni fa" no: li' il numero non e' una misura da confrontare.
    private static func unita(_ s: String) -> String {
        guard let u = gruppi(#"^\s*(km/h|m/s|°\s?C|°|%|\p{L}+)(?:\s+(?:all'ora|al secondo|al giorno|al minuto|quadrati|cubi))?"#, s).first else { return "" }
        let x = u[0].trimmingCharacters(in: .whitespaces)
        return ["e", "ed", "a", "ai", "in", "nel", "di", "del", "ma", "mentre", "con", "per", "contro", "o", "su", "la", "il", "le", "i", "gli", "che", "si", "da"].contains(norma(u[1])) ? "" : x
    }

    /// Che cosa ci vorrebbe per far vedere questa frase. nil = niente che il laboratorio sappia fare meglio di quello che c'e'.
    static func manca(_ testo: String, frase: String = "") -> BucoVideo? {
        let t = testo.trimmingCharacters(in: .whitespacesAndNewlines), n = norma(t)
        guard !t.hasSuffix("?"), t.count >= 12 else { return nil }
        // una frase che nega fa vedere il contrario di quello che dice: non si disegna
        let nega = n.range(of: #"\b(?:non|mai|nessun[oa]?|senza)\b"#, options: .regularExpression) != nil
        func buco(_ g: GenereComponente, _ titolo: String, _ d: [String: Dato], _ scritte: [String], _ chiavi: Set<String> = []) -> BucoVideo {
            let x = maiuscola(String(titolo.prefix(28)))
            return .init(frase: frase, testo: t, genere: g, titolo: x, dati: .oggetto(d.merging(["titolo": .testo(x)]) { $1 }), scritte: [x] + scritte, chiavi: chiavi)
        }
        // "il 60 per cento del corpo umano"
        let P = gruppi("(\(cifra))\\s*(?:%|per cento)", t)
        if P.count == 1, let v = numero(P[0][1]), v > 0, v <= 100, !nega {
            let dopo = t.range(of: P[0][0]).map { String(t[$0.upperBound...]) } ?? "", x = gruppi(#"^\s*(?:di |del |dello |della |dei |degli |delle |dell['\u2019]|d['\u2019])\s*(\p{L}{3,}(?:\s+\p{L}{4,})?)"#, dopo).first?[1]
            if let titolo = x ?? nome(t) { return buco(.percento, titolo, ["percento": .numero(v)], [], []) }
        }
        // "da 20 a 100 gradi", "passa da 3.000 a 12.000"
        if !nega, let m = gruppi("\\b(?:da|dai|dagli|dalle)\\s+(\(cifra))\\s*(?:\\p{L}+\\s+)??(?:a|ai|agli|alle)\\s+(\(cifra))(.*)", t).first, let a = numero(m[1]), let b = numero(m[2]), a != b, let titolo = nome(t) {
            return buco(.crescita, titolo, ["da": .numero(a), "a": .numero(b), "unita": .testo(unita(m[3]))], [])
        }
        // due o piu' cose, ognuna col suo numero
        if !nega {
            var nomi: [String] = [], valori: [Double] = [], misure: [String] = []
            for s in t.replacingOccurrences(of: #"(?i),(?!\d)|;|\bmentre\b|\bcontro\b|\binvece\b|\s+e(?=\s+(?:il|lo|la|i|gli|le|un|una|l['\u2019]))"#, with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init) {
                let c = gruppi(cifra, s)
                guard c.count == 1, let v = numero(c[0][0]), let k = nome(s), let r = s.range(of: c[0][0]), !(c[0][0].count == 4 && !c[0][0].contains(".") && (1000...2100).contains(v) && unita(String(s[r.upperBound...])).isEmpty) else { continue }
                nomi.append(maiuscola(String(k.prefix(14)))); valori.append(v); misure.append(unita(String(s[r.upperBound...])))
            }
            let u = Set(misure.filter { !$0.isEmpty })
            if (2...5).contains(nomi.count), Set(nomi).count == nomi.count, u.count <= 1, valori.allSatisfy({ $0 > 0 }) {
                let che = [("km/h", "Velocità"), ("orari", "Velocità"), ("all'ora", "Velocità"), ("grad", "Temperatura"), ("°", "Temperatura"), ("metr", "Misura"), ("chilometr", "Distanza"), ("chil", "Peso"), ("tonnellat", "Peso"), ("litr", "Quantità"), ("anni", "Durata"), ("giorn", "Durata"), ("ore", "Durata"), ("minut", "Durata"), ("secondi", "Durata"), ("battit", "Battiti")].first { k, _ in u.first.map { norma($0).contains(k) } ?? false }?.1 ?? "Confronto"
                return buco(.grafico, che, ["nomi": .lista(nomi.map(Dato.testo)), "valori": .lista(valori.map(Dato.numero)), "unita": .testo(u.first ?? "")], nomi)
            }
        }
        // "prima si scalda, poi si gonfia, infine scoppia"
        if n.range(of: #"\bprima\b.*\b(?:poi|dopo|quindi)\b"#, options: .regularExpression) != nil {
            let p = t.trimmingCharacters(in: CharacterSet(charactersIn: ".!")).replacingOccurrences(of: #"(?i)\b(?:prima di tutto|per prima cosa|prima|e poi|poi|dopo|quindi|e infine|infine|alla fine)\b|[,:;]"#, with: "\u{1}", options: .regularExpression)
                .split(separator: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count >= 4 }
            let suoi = n.hasPrefix("prima") || n.hasPrefix("per prima") ? p : Array(p.dropFirst()), testa = n.hasPrefix("prima") || n.hasPrefix("per prima") ? nil : p.first
            let passi = suoi.map { x in x.split(separator: " ").prefix(4).joined(separator: " ") }.map { String($0.prefix(26)) }
            if (3...5).contains(passi.count) { return buco(.sequenza, testa.flatMap(nome) ?? nome(suoi.joined(separator: " ")) ?? "In ordine", ["passi": .lista(passi.map(Dato.testo))], passi) }
        }
        guard !nega else { return nil }
        let w = n.split(whereSeparator: { !$0.isLetter }).map(String.init)
        func radice(_ R: [String]) -> String? { w.first { x in R.contains { x.hasPrefix($0) } } }
        for (che, R) in effetti where radice(R) != nil { return buco(.effetto, che, ["cosa": .testo(String(t.prefix(140)))], [], [norma(che)]) }
        if let v = radice(azioni), let chi = nome(t) {
            return buco(.animazione, chi, ["cosa": .testo(String(t.prefix(140)))], [], Set([norma(chi), String(v.prefix(5))]))
        }
        return nil
    }
    private static let effetti: [(String, [String])] = [
        ("Esplosione", ["esplo", "scoppi", "deton"]), ("Scintille", ["scintill"]), ("Vibrazione", ["vibra", "trema", "oscilla"]), ("Onde sonore", ["suono", "sonor", "risuon", "rumor"]), ("Campo magnetico", ["magnetic", "calamit"]),
        ("Fumo", ["fumo", "fuligg"]), ("Pioggia", ["pioggi", "piove"]), ("Fulmine", ["fulmin", "scarica elettr"]), ("Raggi di luce", ["raggi", "fotoni"]), ("Calore", ["calore"]), ("Bolle", ["bolle", "bollicin"]),
    ]
    private static let azioni = ["gira", "ruota", "sale", "salgon", "risal", "scend", "cade", "cadon", "corr", "vola", "salta", "nuota", "cresc", "entra", "esce", "escon", "sping", "tira", "aprono", "apre", "chiud", "scorr", "sciogl", "evapor", "congel", "gela", "romp", "batte", "batton", "respir", "mangi", "beve", "assorb", "riflett", "attira", "attrae", "resping", "gonfi", "riemp", "svuot", "divid", "separa", "unisc", "mescol", "trasform", "brucia", "illumin", "scald", "riscald", "raffredd", "rallent", "accelera", "attravers", "raggiung", "circola", "espand", "comprim", "schiacci", "allung", "accorci", "filtra", "affond", "galleggi", "rimbalz", "striscia", "deposit", "accumul"]

    /// Fra le frasi rimaste con una figura semplice, quelle che si possono riempire. Prima i numeri e gli schemi: vengono meglio e si riusano.
    static func buchi(_ frasi: [(id: String, testo: String)], massimo: Int = perVideo) -> [BucoVideo] {
        let b = frasi.compactMap { manca($0.testo, frase: $0.id) }, ordine: [GenereComponente] = [.percento, .grafico, .crescita, .sequenza, .effetto, .animazione]
        return Array(b.enumerated().sorted { (ordine.firstIndex(of: $0.element.genere)!, $0.offset) < (ordine.firstIndex(of: $1.element.genere)!, $1.offset) }.map(\.element).prefix(massimo))
    }

    // MARK: quello che c'e' gia'

    static func salvato(_ b: BucoVideo, in p: [Programmino]) -> Programmino? {
        p.first { x in
            guard x.genere == b.genere.rawValue, x.tipo == .disegno else { return false }
            return b.genere.daDati ? x.esempi.first.map { $0.dati.come(b.dati) && b.dati.come($0.dati) } ?? false : Set((x.chiavi ?? []).map { $0 }) == b.chiavi
        }
    }

    // MARK: le istruzioni

    static let sistema = """
    Scrivi un componente animato per un video: function disegna(p, t, d) { ... }
    t va da 0 a 1: a 0 si vede l'inizio, a 1 il disegno e' completo. d = i dati: usa d per testi e numeri, non scriverli nel codice.
    Il foglio e' largo 1080 e alto 1200, trasparente: niente sfondo. Tutto fra x 80 e 1000 e fra y 60 e 1140. Forme grandi, al centro.
    Colori: '#ff5a1f' per la cosa importante, '#9aa0a8' e '#4a4e57' per il resto, '#ffffff' per le scritte.
    p.scritta(testo, x, y, grandezza, colore, lato) lato: 'centro' 'sinistra' 'destra'; grandezza almeno 48; il titolo a y 110, grandezza 84
    p.cerchio(x, y, raggio, colore) p.rettangolo(x, y, largo, alto, colore, tondo) p.linea([[x,y],...], colore, spessore, piena)
    p.freccia(x1, y1, x2, y2, colore, spessore) p.curva(x1, y1, x2, y2, altezza, giri, fase, colore, spessore) = un'onda
    p.anello(x, y, raggio, quanto, colore, spessore) quanto da 0 a 1
    p.figura(nome, x, y, grandezza, colore) nomi: goccia nuvola sole fiamma fulmine foglia albero montagna onda persona cuore casa stella occhio lampadina ingranaggio batteria pesce uccello termometro calamita
    sali(t, da, a) = 0 prima di da, 1 dopo a. vai(k, da, a) = da + (a-da)*k. onda(t, giri) da -1 a 1. caso(i) numero fisso da 0 a 1. formatta(x, cifre) massimo(lista)
    Tutto si calcola da t: niente variabili fuori dalla funzione, niente rete, niente setTimeout. Una scritta non sta mai sopra un'altra.
    Esempio, un secchio che si riempie:
    // Un secchio che si riempie d'acqua mentre cadono le gocce.
    function disegna(p, t, d) {
      p.scritta(d.titolo, 540, 110, 84);
      const k = sali(t, 0.1, 1), alto = vai(k, 0, 480);
      p.rettangolo(290, 1080 - alto, 500, alto, '#ff5a1f');
      p.linea([[270, 560], [270, 1090], [810, 1090], [810, 560]], '#9aa0a8', 24);
      for (let i = 0; i < 3; i++) { const u = (t * 3 + i / 3) % 1; if (t < 0.95) p.figura('goccia', 540, vai(u, 260, 1060 - alto), 90, '#ff5a1f'); }
    }
    Prima riga: un commento che dice cosa si vede. Rispondi solo con il codice.
    """
    /// Quello che la misura della pagina dice in piu' per un componente: troppo piccolo, un fondo pieno, scritte una sull'altra.
    @Sendable static func controlla(_ m: MisureBanco) -> String? {
        var d: [String] = []
        if let s = m.sopra, !s.isEmpty { d.append("Queste scritte stanno una sopra l'altra: " + s.prefix(3).joined(separator: "; ") + ". Mettile piu' lontane.") }
        if let p = m.pieno, p < 0.05 { d.append("Il disegno e' troppo piccolo: fallo piu' grande, deve riempire il centro del foglio.") }
        if let b = m.bordo, b > 0.3 { d.append("Il disegno tocca i bordi del foglio: niente sfondo pieno, stai fra x 80 e 1000 e fra y 60 e 1140.") }
        return d.isEmpty ? nil : d.joined(separator: "\n")
    }
    static var foglio: Laboratorio.Foglio { .init(sistema: sistema, altezza: altezza, controlla: controlla) }

    // MARK: guardarlo

    static func domanda(_ b: BucoVideo) -> String {
        "E' l'ultimo fotogramma di un disegno per un video. La voce dice: \"\(b.testo)\"\nGuarda bene. 1 = il disegno e' chiaro e fa vedere quello che dice la voce. 2 = il disegno e' confuso, ha pezzi storti o fa vedere un'altra cosa.\nRispondi col numero, poi in poche parole che cosa si vede."
    }
    /// nil = va bene. Se no, quello che ha visto chi ha guardato.
    static func giudizio(_ r: String) -> String? {
        guard r.first(where: \.isNumber) == "2" else { return nil }
        let t = r.drop { !$0.isLetter }
        return String(t.prefix(160))
    }

    // MARK: farlo

    struct Fatto: Sendable { var buco: BucoVideo, programma: Programmino, fotogrammi: [String], figura: Data?, nuovo: Bool, riusabile: Bool, visto: String? = nil }
    enum Esito: Sendable { case fatto(Fatto), no(BucoVideo, provato: [String]) }

    /// Un componente per un buco: quello tenuto, o uno nuovo. Mai un errore: al massimo "non ci sono riuscito".
    static func fai(_ b: BucoVideo, lab L: Laboratorio, tenuti: [Programmino], entro: Date, soloTenuti: Bool = false, diSerie: Bool = true,
                    guarda: (@Sendable (Data, String) async throws -> String)? = nil, passo: @escaping @Sendable (String) async -> Void = { _ in }) async -> Esito {
        var lab = L, provato: [String] = []
        lab.componente = foglio; lab.prove = prove; lab.entro = entro
        if let p = salvato(b, in: tenuti) {
            if case .success(let r) = await lab.usa(p, dati: b.dati), let f = await fotogrammi(p, b.dati, lab.banco) { return .fatto(.init(buco: b, programma: p, fotogrammi: f, figura: r.immagini.last.flatMap(jpeg), nuovo: false, riusabile: true)) }
            provato.append("quello che avevo tenuto, ma con questi dati non viene")
        }
        guard !soloTenuti else { return .no(b, provato: provato) }
        var scopo = b.scopo
        // la seconda volta solo se a non andare e' quello che si vede: gli errori del codice li ha gia' corretti il laboratorio
        for giro in 0..<2 {
            guard Date() < entro, !Task.isCancelled else { break }
            let e = await lab.crea(scopo, dati: b.dati, tipo: .disegno, scritte: b.scritte, passo: passo)
            guard case .fatto(var p, let r) = e else {
                if case .nonRiuscito(let m) = e { await passo("Non viene: " + m.prefix(300)) }
                provato.append("\(b.genere.dice) scritto da me nel laboratorio: non veniva"); break
            }
            let img = r.immagini.last.flatMap(jpeg)
            var visto: String?
            if let guarda, let img {
                await passo("Guardo come e' venuto")
                visto = (try? await guarda(img, domanda(b))).flatMap(giudizio)
                if let v = visto, giro == 0, Date() < entro { provato.append("\(b.genere.dice) che non si capiva"); scopo = b.scopo + "\nLa prima volta non si capiva, si vedeva: \(v). Fallo piu' semplice e piu' chiaro."; continue }
                if visto != nil { provato.append("un secondo disegno, neanche quello si capiva"); break }
            }
            guard let f = await fotogrammi(p, b.dati, lab.banco) else { provato.append("\(b.genere.dice): i fotogrammi pesano troppo"); break }
            p.genere = b.genere.rawValue; p.scopo = nomeTenuto(b); p.chiavi = b.chiavi.isEmpty ? nil : b.chiavi.sorted()
            p.esempi = [.init(dati: b.dati, atteso: .nullo)]
            var riusabile = true
            if let altri = b.altri { if case .success(let x) = await lab.usa(p, dati: altri) { riusabile = x.immagini.last != r.immagini.last } else { riusabile = false } }
            return .fatto(.init(buco: b, programma: p, fotogrammi: f, figura: img, nuovo: true, riusabile: riusabile, visto: visto))
        }
        if provato.isEmpty { provato.append("\(b.genere.dice), ma il tempo e' finito") }
        // coi dati c'e' un disegno di serie, che non ha bisogno del modello
        if diSerie, !Task.isCancelled, var p = ComponentiDiSerie.programma(b.genere), case .success(let r) = await lab.usa(p, dati: b.dati), let f = await fotogrammi(p, b.dati, lab.banco) {
            await passo("Uso il disegno di serie")
            p.esempi = [.init(dati: b.dati, atteso: .nullo)]
            return .fatto(.init(buco: b, programma: p, fotogrammi: f, figura: r.immagini.last.flatMap(jpeg), nuovo: true, riusabile: true))
        }
        return .no(b, provato: provato)
    }
    static func nomeTenuto(_ b: BucoVideo) -> String { b.genere.daDati ? "Per i video: \(b.genere.dice)" : "Per i video: \(b.genere.dice), \(b.titolo.lowercased())" }

    static func jpeg(_ s: String) -> Data? { s.hasPrefix("data:image/jpeg;base64,") ? Data(base64Encoded: String(s.dropFirst(23))) : nil }
    /// Quelli che vanno nella scena: trasparenti, dall'inizio alla fine. nil = pesano troppo, o il telefono non puo' adesso.
    static func fotogrammi(_ p: Programmino, _ d: Dato, _ banco: any BancoLab) async -> [String]? {
        guard (try? await banco.apri()) != nil else { return nil }
        let T = (0..<fotogrammi).map { Double($0) / Double(fotogrammi - 1) }
        let e = await banco.prova(RichiestaBanco(codice: p.codice, dati: d.json, disegno: true, tempi: T, secondi: 30, altezza: altezza, trasparente: true))
        await banco.chiudi()
        guard e.ok, let i = e.immagini, i.count == T.count, i.allSatisfy({ $0.hasPrefix("data:image/png;base64,") }), i.reduce(0, { $0 + $1.utf8.count }) <= tettoFotogrammi else { return nil }
        return i
    }
    static let tettoFotogrammi = 3_200_000

    // MARK: quando serve qualcosa dalla persona

    /// "Mi serve ...": che cosa manca, perche', che cosa ho gia' provato, e le strade. Mai come una colpa di chi legge.
    static func miServe(_ b: BucoVideo, provato: [String]) -> String {
        let soggetto = b.genere == .animazione ? "una foto di \(b.titolo.lowercased())" : "un'immagine per far vedere: \(b.titolo.lowercased())"
        return "**Mi serve \(soggetto).**\nPerche': la voce dice \"\(b.testo)\" e adesso li' si vede una figura semplice.\nHo gia' provato: \(provato.joined(separator: "; ")).\nPuoi mandarmi una foto tua, darmi il link di un'immagine libera, oppure scrivere \"fai senza\": il video si fa lo stesso."
    }
    enum Risposta: Equatable { case foto, link(URL), senza }
    static func leggi(_ s: String) -> Risposta? {
        let n = norma(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!\n"))
        if n.range(of: #"^(?:(?:no,? )?(?:grazie,? )?(?:fai|fallo|vai|andiamo|procedi|va bene) (?:pure )?(?:avanti )?senza(?: niente)?|senza|no|no grazie|lascia (?:stare|perdere|cosi'?)|va bene cosi'?)$"#, options: .regularExpression) != nil { return .senza }
        if let u = gruppi(#"https://[^\s<>"]+"#, s).first.flatMap({ URL(string: $0[0].trimmingCharacters(in: CharacterSet(charactersIn: ".,;)"))) }), s.count - u.absoluteString.count < 40 { return .link(u) }
        if n.range(of: #"^(?:si,? )?(?:ti )?(?:mando|manda|invio|uso|do)(?: io)? una foto(?: mia)?$|^foto$"#, options: .regularExpression) != nil { return .foto }
        return nil
    }
}
