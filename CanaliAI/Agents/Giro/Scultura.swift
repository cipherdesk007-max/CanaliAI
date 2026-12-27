import Foundation

/// Una riga della scultura: solo parole di elenchi chiusi e numeri coi limiti. Niente coordinate e niente codice: la geometria la fa la pagina (creato-forme.js).
struct RigaScultura: Codable, Hashable, Sendable {
    var id: String, nome: String, forma: String
    var m: [Double]                  // larghezza, altezza, lunghezza: 100 = la cosa intera
    var s: [Double]? = nil           // spessori di tornio e sagoma
    var dove: String, verso: [String]? = nil, su: String? = nil
    var quante: Int, colore: String, mat: String, motivo: String? = nil
}

/// La scultura: il modello parte dallo schema della famiglia piu' vicina e lo adatta; il codice legge, ripara e boccia.
enum Scultura {
    static let forme = ["palla", "uovo", "goccia", "capsula", "scatola", "cilindro", "cono", "cupola", "disco", "anello", "ruota", "ingranaggio", "tubo", "molla", "zampa", "ala", "pinna", "corno", "foglia", "filo", "piramide", "tetto", "tornio", "sagoma"]
    static let colori = ["nero", "grigio", "bianco", "marrone", "giallo", "rosso", "arancio", "verde", "blu", "rosa", "beige"]
    static let materiali = ["pelle", "pelo", "metallo", "legno", "vetro", "pietra", "plastica", "gomma", "ossa", "stoffa", "foglia"]
    static let motivi = ["strisce", "macchie", "mattoni"]
    static let dove = ["base", "sopra", "sotto", "davanti", "dietro", "lati", "dentro", "attorno"]
    /// Tetti: pochi pezzi, altrimenti la scena pesa e non si legge.
    static let maxRighe = 12, maxCopie = 12

    // MARK: schemi di partenza

    /// Uno schema generico: vale per centinaia di cose della stessa famiglia. `*` = quella parte c'e' sempre; `fisso` = l'anatomia non si inventa: posti, forme e quante vengono dallo schema.
    struct Famiglia: Sendable { var nome: String, quando: String, fisso: Bool, righe: String
        var pulite: String { righe.replacingOccurrences(of: "*", with: "") }
    }
    static let famiglie: [Famiglia] = [
        .init(nome: "insetto", quando: "ape, farfalla, mosca, coleottero", fisso: true, righe: """
            *torace | uovo | 17x17x19 | base | 1 | marrone pelo
            *addome | uovo | 21x21x36 | dietro torace | 1 | marrone pelle
            *testa | uovo | 17x16x13 | davanti torace | 1 | nero pelle
            *occhi | uovo | 6x9x6 | lati davanti testa | 2 | nero vetro
            *antenne | filo | 5x13x17 | davanti sopra testa | 2 | nero pelle
            *zampe | zampa | 24x24x5 | lati sotto torace | 6 | nero pelle
            ali | ala | 44x2x17 | sopra torace | 2 | grigio vetro
            """),
        .init(nome: "ragno", quando: "ragno, scorpione, granchio: otto zampe o piu'", fisso: true, righe: """
            *corpo | uovo | 21x14x23 | base | 1 | marrone pelo
            *addome | uovo | 28x25x36 | dietro corpo | 1 | marrone pelo
            *occhi | palla | 3x3x3 | davanti sopra corpo | 4 | nero vetro
            *zampe | zampa | 40x36x7 | lati corpo | 8 | marrone pelo
            *cheliceri | corno | 5x5x10 | davanti sotto corpo | 2 | nero pelle
            """),
        .init(nome: "animale a quattro zampe", quando: "cane, cavallo, elefante, lucertola", fisso: true, righe: """
            *corpo | uovo | 27x31x62 | base | 1 | marrone pelo
            *collo | tubo | 15x18x18 | davanti sopra corpo | 1 | marrone pelo
            *testa | goccia | 16x17x27 | davanti sopra collo | 1 | marrone pelo
            *orecchie | foglia | 6x10x4 | sopra dietro testa | 2 | marrone pelo
            *occhi | palla | 3x3x3 | lati sopra testa | 2 | nero vetro
            *zampe | zampa | 11x40x12 | sotto corpo | 4 | marrone pelo
            coda | filo | 4x26x8 | dietro sopra corpo | 1 | marrone pelo
            """),
        .init(nome: "uccello", quando: "aquila, gufo, gallina, pinguino", fisso: true, righe: """
            *corpo | uovo | 34x38x52 | base | 1 | marrone pelo
            *testa | uovo | 21x21x23 | sopra davanti corpo | 1 | marrone pelo
            *becco | cono | 6x6x14 | davanti testa | 1 | giallo ossa
            *occhi | palla | 5x5x5 | lati davanti testa | 2 | nero vetro
            *ali | pinna | 6x26x50 | lati corpo | 2 | marrone pelo
            *coda | foglia | 18x4x30 | dietro corpo | 1 | marrone pelo
            *zampe | zampa | 5x26x6 | sotto corpo | 2 | giallo pelle
            """),
        .init(nome: "pesce o animale che nuota", quando: "squalo, tonno, balena, delfino", fisso: true, righe: """
            *corpo | goccia | 24x27x84 | base | 1 | grigio pelle
            *coda | pinna | 6x30x16 | dietro corpo | 1 | grigio pelle
            *pinne | pinna | 22x4x13 | lati davanti corpo | 2 | grigio pelle
            pinna sul dorso | pinna | 3x13x15 | sopra corpo | 1 | grigio pelle
            *occhi | palla | 4x4x4 | lati davanti corpo | 2 | nero vetro
            """),
        .init(nome: "pianta o fungo", quando: "fiore, albero, cactus, fungo", fisso: false, righe: """
            fusto | tornio 12 10 9 9 10 | 13x62x13 | base | 1 | verde foglia
            chioma | uovo | 60x44x60 | sopra fusto | 1 | verde foglia
            foglie | foglia | 14x30x8 | attorno fusto | 5 | verde foglia
            radici | filo | 16x14x16 | sotto fusto | 6 | marrone legno
            """),
        .init(nome: "edificio", quando: "casa, torre, castello, tempio", fisso: true, righe: """
            *corpo | scatola | 60x38x44 | base | 1 | beige pietra a mattoni
            tetto | tetto | 66x20x50 | sopra corpo | 1 | rosso pietra
            torri | cilindro | 16x62x16 | lati corpo | 2 | grigio pietra a mattoni
            punte | cono | 19x20x19 | sopra torri | 2 | rosso pietra
            portone | sagoma 20 20 20 16 8 | 13x20x3 | davanti sotto corpo | 1 | marrone legno
            finestre | sagoma 8 8 8 6 3 | 5x10x2 | davanti sopra corpo | 4 | nero vetro
            """),
        .init(nome: "mezzo a due ruote", quando: "moto, monopattino, bicicletta", fisso: true, righe: """
            *telaio | telaio | 4x34x46 | base | 1 | rosso metallo
            *ruota davanti | ruota | 5x48x48 | davanti sotto telaio | 1 | nero gomma
            *ruota dietro | ruota | 5x48x48 | dietro sotto telaio | 1 | nero gomma
            *sella | goccia | 9x5x18 | sopra dietro telaio | 1 | nero pelle
            *manubrio | manubrio | 36x9x9 | sopra davanti telaio | 1 | grigio metallo
            pedali | pedali | 15x20x20 | sotto telaio | 1 | grigio metallo
            """),
        .init(nome: "mezzo a quattro o piu' ruote", quando: "automobile, camion, treno, carro armato", fisso: false, righe: """
            corpo | scatola | 28x20x80 | base | 1 | rosso metallo
            cabina | scatola | 25x22x28 | sopra dietro corpo | 1 | rosso metallo
            finestrini | scatola | 2x10x17 | lati sopra cabina | 2 | nero vetro
            ruote | ruota | 7x22x22 | lati sotto corpo | 4 | nero gomma
            fari | disco | 6x6x2 | davanti corpo | 2 | giallo vetro
            camino | cilindro | 7x18x7 | sopra davanti corpo | 1 | nero metallo
            """),
        .init(nome: "nave o sottomarino", quando: "barca, veliero, sottomarino", fisso: false, righe: """
            scafo | goccia | 24x22x92 | base | 1 | grigio metallo
            torretta | capsula | 10x18x20 | sopra scafo | 1 | grigio metallo
            albero | cilindro | 2x40x2 | sopra scafo | 1 | marrone legno
            vela | pinna | 2x44x36 | sopra scafo | 1 | bianco stoffa
            elica | ingranaggio | 14x14x3 | dietro scafo | 1 | giallo metallo
            """),
        .init(nome: "aereo o razzo", quando: "aeroplano, elicottero, razzo, satellite", fisso: false, righe: """
            fusoliera | capsula | 15x15x84 | base | 1 | bianco metallo
            ali | pinna | 46x2x20 | lati fusoliera | 2 | bianco metallo
            coda | pinna | 2x20x16 | sopra dietro fusoliera | 1 | rosso metallo
            motori | cilindro | 8x8x16 | sotto fusoliera | 2 | grigio metallo
            finestrini | disco | 2x3x3 | lati fusoliera | 10 | nero vetro
            """),
        .init(nome: "strumento a corde", quando: "violino, arpa, chitarra", fisso: true, righe: """
            *cassa | sagoma 28 40 42 34 26 28 34 32 20 | 38x46x9 | base | 1 | marrone legno
            *manico | scatola | 6x44x7 | sopra cassa | 1 | nero legno
            *paletta | sagoma 6 8 9 9 8 | 9x13x4 | sopra manico | 1 | marrone legno
            *buca | disco | 12x12x1.5 | davanti cassa | 1 | nero legno
            *ponte | scatola | 14x2.5x3 | davanti sotto cassa | 1 | nero legno
            *corde | corde | 5x74x1 | davanti cassa | 6 | bianco metallo
            chiavi | disco | 4x3x3 | lati paletta | 6 | grigio metallo
            """),
        .init(nome: "apparecchio su un sostegno", quando: "microscopio, telescopio, lampada, ventilatore", fisso: false, righe: """
            corpo | cilindro | 18x18x64 | base | 1 | bianco metallo
            lente | disco | 21x21x5 | davanti corpo | 1 | nero vetro
            oculare | cilindro | 7x7x12 | dietro corpo | 1 | nero metallo
            snodo | palla | 11x11x11 | sotto corpo | 1 | grigio metallo
            gambe | gamba | 44x50x44 | sotto snodo | 3 | grigio metallo
            """),
        .init(nome: "macchina con pezzi dentro", quando: "motore, orologio, pompa", fisso: false, righe: """
            cassa | cilindro | 62x62x18 | base | 1 | grigio metallo
            quadrante | disco | 54x54x3 | davanti cassa | 1 | bianco plastica
            ingranaggi | ingranaggio | 20x20x4 | dentro cassa | 3 | giallo metallo
            lancette | lancetta | 4x22x2 | davanti quadrante | 2 | nero metallo
            corona | cilindro | 8x7x7 | lati cassa | 1 | grigio metallo
            """),
        .init(nome: "vaso o contenitore", quando: "bottiglia, bicchiere, pentola, lampadina", fisso: false, righe: """
            corpo | tornio 22 34 42 44 38 24 16 | 46x68x46 | base | 1 | bianco vetro
            collo | cilindro | 18x14x18 | sopra corpo | 1 | grigio metallo
            fondo | cilindro | 24x6x24 | sotto corpo | 1 | grigio metallo
            contenuto | tornio 20 30 34 30 | 36x36x36 | dentro corpo | 1 | arancio vetro
            """),
        .init(nome: "attrezzo col manico", quando: "martello, forbici, spazzola, ombrello", fisso: false, righe: """
            manico | capsula | 9x70x9 | base | 1 | marrone legno
            testa | scatola | 14x16x36 | sopra manico | 1 | grigio metallo
            anello | anello | 11x4x11 | attorno sopra manico | 1 | nero gomma
            """),
        .init(nome: "mobile o strumento grande", quando: "tavolo, sedia, pianoforte, forno", fisso: false, righe: """
            corpo | scatola | 70x26x50 | base | 1 | nero legno
            piano | scatola | 74x4x54 | sopra corpo | 1 | nero legno
            gambe | cilindro | 6x34x6 | sotto corpo | 4 | nero legno
            cassetti | scatola | 28x9x3 | davanti corpo | 2 | marrone legno
            """),
        .init(nome: "organo del corpo", quando: "fegato, reni, stomaco, polmoni", fisso: false, righe: """
            corpo | sagoma 26 40 46 44 36 24 | 48x66x30 | base | 1 | rosa pelle
            condotto | tubo | 9x30x9 | sopra corpo | 1 | beige pelle
            vasi | filo | 6x40x6 | attorno corpo | 5 | rosso pelle
            """),
    ]
    static func famiglia(_ raw: String) -> Famiglia? {
        let t = piatto(raw)
        return famiglie.first { t.contains(piatto($0.nome)) } ?? famiglie.max { a, b in comuni(a, t) < comuni(b, t) }.flatMap { comuni($0, t) > 0 ? $0 : nil }
    }
    private static func comuni(_ f: Famiglia, _ t: String) -> Int { let w = Set(piatto(f.nome + " " + f.quando).split(separator: " ").filter { $0.count > 3 }); return t.split(separator: " ").filter { w.contains($0) }.count }

    // MARK: prompt

    static let famigliaSystem = "Scegli una voce della lista. Rispondi solo col suo numero."
    static func famigliaPrompt(_ cosa: String) -> String { "A quale forma somiglia di piu': \(cosa)?\n" + famiglie.enumerated().map { "\($0 + 1). \($1.nome) (\($1.quando))" }.joined(separator: "\n") + "\n\(famiglie.count + 1). nessuna di queste (strumento a fiato, scarpa, ombrello, forma tutta sua)" }
    /// nil = nessuna: senza una forma da cui partire non si scolpisce (una tromba diventava un insetto), resta la foto.
    static func leggiFamiglia(_ raw: String) -> Famiglia? {
        if let n = raw.split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }) { return famiglie.indices.contains(n - 1) ? famiglie[n - 1] : nil }
        return famiglia(raw)
    }

    static let system = "Sei uno scultore. Conosci la forma vera delle cose. Rispondi solo con le righe."
    static func prompt(_ cosa: String, _ f: Famiglia, fonti: [String] = []) -> String {
        """
        Ogni riga descrive una parte di una scultura:
        nome della parte | forma | larghezza x altezza x lunghezza | dove | quante | colore materiale
        Misure: la cosa intera e' grande 100. Lunghezza = da davanti a dietro.
        Forme: \(forme.joined(separator: ", ")). Dopo tornio (tondo) e sagoma (piatto) scrivi 5-9 spessori dal basso all'alto.
        Dove: base solo per la prima; poi \(dove.dropFirst().joined(separator: ", ")) e il nome della parte a cui si attacca.
        Colori: \(colori.joined(separator: ", ")). Materiali: \(materiali.joined(separator: ", ")). Se serve: a strisce, a macchie, a mattoni.

        Questo e' lo schema generico "\(f.nome)":
        \(f.pulite)
        \(fonti.isEmpty ? "" : "\nDalle fonti: " + fonti.joined(separator: " ") + "\n")
        Riscrivilo per: \(cosa).
        Cambia misure, colori e nomi per farla riconoscere a colpo d'occhio. Togli le parti che \(cosa) non ha, aggiungi quelle che ha, coi nomi veri. Colori veri. Da 4 a 10 righe, ogni nome una volta sola.
        """
    }
    /// Le frasi delle fonti che dicono com'e' fatta la cosa: poche, corte.
    static func comeFatta(_ testi: [String]) -> [String] {
        var tot = 0
        return testi.flatMap { $0.replacingOccurrences(of: #"(?<=[.!?])\s+"#, with: "\n", options: .regularExpression).split(separator: "\n").map(String.init) }
            .filter { $0.count < 260 && $0.range(of: #"\b(?:compost\w*|formato|formata|costituit\w*|munit\w*|dotat\w*|provvist\w*|parti|possied\w*|presentano|presenta|divis\w*|suddivis\w*)\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
            .prefix(3).filter { tot += $0.count; return tot < 520 }
    }

    // MARK: lettura

    static func piatto(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT")).lowercased().replacingOccurrences(of: #"[^a-z0-9]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
    static func id(_ s: String) -> String { let t = piatto(s).split(separator: " ").filter { !["il", "lo", "la", "i", "gli", "le", "l", "di", "del", "della", "dei", "delle", "e", "a"].contains($0) }.prefix(3).joined(separator: "_"); return String((t.first?.isLetter == true ? t : "parte_" + t).prefix(28)).trimmingCharacters(in: CharacterSet(charactersIn: "_")) }
    /// Radice per dire che due nomi sono la stessa parte: "zampe posteriori" e "zampa".
    static func radice(_ s: String) -> String { let w = piatto(s).split(separator: " ").first.map(String.init) ?? ""; return String(w.prefix(max(2, w.count - 1)).prefix(6)) }
    private static let speciali = ["telaio", "manubrio", "pedali", "corde", "gamba", "lancetta"]
    private static let tutteLeForme = Set(forme + speciali)
    /// Per i dati che arrivano da un file: solo parole degli elenchi, come nella pagina.
    static func inElenco(_ r: RigaScultura) -> Bool {
        tutteLeForme.contains(r.forma) && colori.contains(r.colore) && materiali.contains(r.mat) && dove.contains(r.dove) && (r.motivo.map(motivi.contains) ?? true)
            && (r.verso ?? []).count <= 2 && (r.verso ?? []).allSatisfy(dove.contains) && (r.s ?? []).count <= 9 && (r.s ?? []).allSatisfy { $0 > 0 && $0 <= 100 } && r.nome.count <= 40
            && r.id.range(of: "^[a-z][a-z0-9_]{0,39}$", options: .regularExpression) != nil
    }
    private static let simili: [String: String] = ["sfera": "palla", "ovale": "uovo", "ellissoide": "uovo", "cubo": "scatola", "box": "scatola", "parallelepipedo": "scatola", "lastra": "scatola", "asta": "cilindro", "barra": "cilindro", "colonna": "cilindro", "cerchio": "disco", "corda": "filo", "cavo": "filo", "antenna": "filo", "gambe": "gamba", "ruote": "ruota", "ali": "ala", "pinne": "pinna", "zampe": "zampa", "corna": "corno", "foglie": "foglia", "lancette": "lancetta", "semisfera": "cupola", "spirale": "molla", "tubi": "tubo", "vela": "pinna", "elica": "ingranaggio"]
    private static let tinte: [String: String] = ["oro": "giallo", "dorato": "giallo", "argento": "grigio", "bronzo": "marrone", "ottone": "giallo", "rame": "arancio", "trasparente": "bianco", "crema": "beige", "avorio": "beige", "azzurro": "blu", "celeste": "blu", "viola": "blu", "porpora": "rosso"]
    private static let stoffe: [String: String] = ["acciaio": "metallo", "ferro": "metallo", "ottone": "metallo", "oro": "metallo", "argento": "metallo", "piume": "pelo", "peli": "pelo", "pelliccia": "pelo", "squame": "pelle", "chitina": "pelle", "carne": "pelle", "cuoio": "pelle", "marmo": "pietra", "cemento": "pietra", "mattoni": "pietra", "osso": "ossa", "avorio": "ossa", "tessuto": "stoffa", "vernice": "plastica", "cristallo": "vetro"]

    /// Dal testo del modello alle righe. Una riga che non si capisce si salta e resta una nota; le parole vicine a una dell'elenco valgono quella.
    static func leggi(_ raw: String, note: inout [String]) -> [RigaScultura] {
        var out: [RigaScultura] = []
        // un modello che si incanta scrive all'infinito: contano le prime righe, e di una riga i primi caratteri
        for l in raw.prefix(20_000).split(separator: "\n").prefix(80) {
            let c = l.prefix(300).split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " *\t")) }
            guard c.count >= 4 else { continue }
            guard out.count < maxRighe else { note.append("troppe righe: tolte le ultime"); break }
            let nome = String(c[0].lowercased().replacingOccurrences(of: #"^[\d.)\-\s]+"#, with: "", options: .regularExpression).prefix(40)), ident = id(nome)
            guard !ident.isEmpty, nome.contains(where: \.isLetter) else { continue }
            if out.contains(where: { $0.id == ident }) { note.append("\(nome): doppione tolto"); continue }
            let fw = piatto(c[1]).split(separator: " ").map(String.init), numeri = fw.compactMap(Double.init)
            guard let forma = fw.lazy.compactMap({ (w: String) -> String? in tutteLeForme.contains(w) ? w : simili[w] }).first ?? simili[piatto(c[0]).split(separator: " ").first.map(String.init) ?? ""] else { note.append("\(nome): forma sconosciuta \"\(c[1])\""); continue }
            let scritte: [Double] = c[2].replacingOccurrences(of: ",", with: ".").split(whereSeparator: { !$0.isNumber && $0 != "." }).compactMap { Double(String($0)) }
            var m: [Double] = scritte.filter { $0 > 0 }.map { min(110.0, max(0.6, $0)) }
            guard let u = m.last else { note.append("\(nome): senza misure"); continue }
            while m.count < 3 { m.append(u) }; m = Array(m.prefix(3))
            var dw = piatto(c[3]).split(separator: " ").map(String.init), primo = out.isEmpty ? "base" : "sopra", verso: [String] = []
            for (a, b) in [("lato", "lati"), ("laterale", "lati"), ("intorno", "attorno"), ("interno", "dentro"), ("fronte", "davanti"), ("retro", "dietro"), ("fianco", "lati"), ("fianchi", "lati")] { dw = dw.map { $0 == a ? b : $0 } }
            let posti = dw.prefix { dove.contains($0) }
            if let p = posti.first { primo = out.isEmpty ? "base" : p == "base" ? "sopra" : p; verso = Array(posti.dropFirst().filter { !["base", "dentro", "attorno"].contains($0) }.prefix(2)) }
            // "sopra base": se una parte si chiama proprio "base" e' quella, non il posto
            let suBase = posti.count > 1 && posti.count == dw.count && posti.last == "base" && out.contains { $0.id == "base" }
            let resto = suBase ? "base" : id(dw.dropFirst(posti.count).joined(separator: " "))
            let detta: Int = c.count > 4 ? Int(String(c[4].split(whereSeparator: { !$0.isNumber }).first ?? "1")) ?? 1 : 1, quante = min(maxCopie, max(1, detta))
            let cw = piatto(c.count > 5 ? c[5] : c.last!).split(separator: " ").map(String.init)
            func colorato(_ w: String) -> String? { colori.first { $0.dropLast() == w.dropLast() && w.count > 2 } ?? tinte[w] }
            func fatto(_ w: String) -> String? { materiali.contains(w) ? w : stoffe[w] }
            let colore: String = cw.lazy.compactMap(colorato).first ?? "grigio", mat: String = cw.lazy.compactMap(fatto).first ?? "plastica"
            let spessori: [Double]? = numeri.count >= 3 ? Array(numeri.prefix(9)).map { min(100.0, max(0.5, $0)) } : nil
            let motivo = motivi.first { k in cw.contains { $0.hasPrefix(k.prefix(5)) } }
            out.append(.init(id: ident, nome: nome, forma: forma, m: m, s: spessori, dove: primo, verso: verso.isEmpty ? nil : verso, su: out.isEmpty ? nil : resto, quante: quante, colore: colore, mat: mat, motivo: motivo))
        }
        return out
    }

    // MARK: riparazione

    /// Rimette a posto quello che il codice sa meglio del modello: anatomia dello schema, parti che si attaccano a niente, misure fuori scala.
    static func ripara(_ righe: [RigaScultura], _ f: Famiglia, note: inout [String]) -> [RigaScultura] {
        var nulla: [String] = []
        let schema = leggi(f.pulite, note: &nulla)
        let sempre = f.righe.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("*") }
        let obbligo: Set<String> = Set(sempre.map { l in id(String(l.prefix { $0 != "|" })) })
        var out: [RigaScultura] = [], usate = Set<String>(), nuovo: [String: String] = [:]
        if f.fisso {
            func grande(_ v: [RigaScultura]) -> Double { v.flatMap(\.m).max() ?? 1 }
            let k0: Double = grande(schema) / max(1, grande(righe))
            func pari(_ r: RigaScultura, _ s: RigaScultura) -> Bool { radice(r.nome) == radice(s.nome) && r.id.split(separator: "_").last == s.id.split(separator: "_").last }
            for var s in schema {
                let libere = righe.filter { !usate.contains($0.id) }, uguale = libere.first { $0.id == s.id } ?? libere.first { pari($0, s) }
                let simile = libere.first { x in x.forma == s.forma && !schema.contains { radice($0.nome) == radice(x.nome) } && (s.dove == "base" || x.dove == s.dove) }
                guard let r = uguale ?? libere.first(where: { radice($0.nome) == radice(s.nome) }) ?? simile else {
                    if obbligo.contains(s.id) { note.append("\(s.nome): mancava, viene dallo schema"); if let b = righe.first(where: { $0.dove == "base" }), !["vetro", "gomma"].contains(s.mat), s.colore == schema[0].colore { s.colore = b.colore }; nuovo[s.id] = s.id; out.append(s) }
                    continue
                }
                usate.insert(r.id); nuovo[s.id] = r.id; nuovo[r.id] = r.id
                // le proporzioni del modello contano, ma dentro limiti: un'antenna non diventa piu' grande del corpo
                let giuste = speciali.contains(s.forma)          // telaio, corde, manubrio: le misure giuste sono quelle dello schema
                let m: [Double] = giuste ? s.m : zip(s.m, r.m).map { (a: Double, b: Double) -> Double in min(a * 1.3, max(a * 0.78, b * k0)) }
                s.id = r.id; s.nome = r.nome; s.m = m; s.colore = r.colore; s.mat = accetta(r.mat, s.mat); s.motivo = r.motivo; out.append(s)
            }
            // le altre parti sue: al massimo tre, piccole, e solo se si attaccano a una parte che c'e'
            for var r in righe where !usate.contains(r.id) && out.count < 11 {
                guard let su = r.su.flatMap({ nuovo[$0] ?? trova($0, out) }), out.count - nuovo.count < 3, !speciali.contains(r.forma), !schema.contains(where: { radice($0.nome) == radice(r.nome) }) else { note.append("\(r.nome): tolta, lo schema dice gia' com'e' fatto"); continue }
                let k = min(k0, (r.dove == "dentro" ? 26 : 13) / max(1, r.m.max() ?? 1))
                r.su = su; r.m = r.m.map { max(0.6, $0 * k) }; out.append(r)
            }
            for i in out.indices where i > 0 { out[i].su = out[i].su.flatMap { nuovo[$0] ?? trova($0, Array(out[..<i])) } ?? out[0].id }
            return out
        }
        // il corpo e' quello che nello schema regge tutto: un piatto o un cerchio messo prima ("fondo") non lo e'
        var righe = righe
        if let b = schema.first, let i = righe.firstIndex(where: { $0.forma == b.forma || radice($0.nome) == radice(b.nome) }), i > 0, ["disco", "anello", "filo", "tubo"].contains(righe[0].forma) {
            note.append(righe[..<i].map(\.nome).joined(separator: ", ") + ": non regge il resto, si parte da \(righe[i].nome)")
            righe.removeSubrange(..<i)
        }
        for var r in righe {
            if out.isEmpty { r.dove = "base"; r.su = nil; r.verso = nil; r.quante = f.nome == "organo del corpo" && r.quante == 2 ? 2 : 1; out.append(r); continue }
            if let s = r.su, let t = trova(s, out) { r.su = t } else { note.append("\(r.nome): si attaccava a \"\(r.su ?? "")\" che non c'e': messa su \(out[0].nome)"); r.su = out[0].id }
            let p = out.first { $0.id == r.su }!
            if r.dove == "attorno", ["scatola", "tetto"].contains(p.forma), !["anello", "foglia"].contains(r.forma) { note.append("\(r.nome): non puo' stare attorno a \(p.nome), tolta"); continue }
            // coppie: occhi, ali e orecchie vanno a due a due
            if r.quante == 1, ["ala", "zampa"].contains(r.forma) || r.nome.range(of: #"^(?:occhi|orecchie|corna|ali|fari|pinne|manici)\b"#, options: .regularExpression) != nil { r.quante = 2 }
            // una parte attaccata non e' molto piu' grande del corpo, tranne le cose lunghe e sottili
            let corpo = out[0].m.max()!, mio = r.m.max()!, sottile = r.m.sorted()[1] < mio * 0.35
            if mio > corpo * 1.5, !sottile { let k = corpo * 1.2 / mio; r.m = r.m.map { $0 * k }; note.append("\(r.nome): troppo grande, ridotta") }
            // venti alveoli grandi quanto il polmone lo coprirebbero: tante copie sono sempre piccole
            if r.quante > 4, r.dove != "dentro", r.m.max()! > corpo * 0.3, !sottile { let k = corpo * 0.24 / r.m.max()!; r.m = r.m.map { max(0.6, $0 * k) } }
            // copie che non ci stanno: si stringono
            if r.quante > 2, ["davanti", "dietro", "sopra", "lati"].contains(r.dove), !["zampa", "filo", "corde", "gamba"].contains(r.forma) {
                let aiLati = r.dove == "lati", sopra = r.dove == "sopra"
                let largo: Double = (aiLati ? max(p.m[1], p.m[2]) : max(p.m[0], p.m[2])) * 0.95
                let fila: Int = aiLati ? (r.quante + 1) / 2 : r.quante == 4 && sopra ? 2 : r.quante, n = Double(fila)
                var asse = 0
                if aiLati { asse = p.m[2] >= p.m[1] * 0.7 ? 2 : 1 } else if sopra, p.m[2] > p.m[0] { asse = 2 }
                if r.m[asse] * n > largo, r.dove != "davanti" { r.m[asse] = max(1, largo / n) }
            }
            out.append(r)
        }
        // mai solo il corpo: quello che lo schema mette sempre e il modello ha scordato non si inventa, ma la cosa va giudicata
        return out
    }
    private static func accetta(_ a: String, _ b: String) -> String { let molli: Set = ["pelle", "pelo"], duri: Set = ["metallo", "plastica", "legno"]; return b == a || (molli.contains(a) && molli.contains(b)) || (duri.contains(a) && duri.contains(b)) ? a : b }
    private static func trova(_ s: String, _ v: [RigaScultura]) -> String? { v.first { $0.id == s }?.id ?? v.first { $0.id.hasPrefix(s) || s.hasPrefix($0.id) }?.id ?? v.first { radice($0.nome) == radice(s) }?.id }

    /// Le parti molli e grandi diventano una pelle sola (come `fuse` in creato-forme.js): si accendono ma non si staccano.
    static func fuse(_ r: [RigaScultura]) -> Set<String> {
        let f = r.filter { ["palla", "uovo", "goccia", "capsula", "cupola", "tubo", "corno", "zampa"].contains($0.forma) && ["pelle", "pelo"].contains($0.mat) && $0.dove != "dentro" && ($0.m.max() ?? 0) > 9 && !$0.id.hasPrefix("occhi") }
        return f.count > 1 ? Set(f.map(\.id)) : []
    }

    // MARK: giudizio

    /// nil = si puo' costruire. Una cosa astratta, o ridotta a due palline, non si mostra a nessuno.
    static func boccia(_ r: [RigaScultura], _ f: Famiglia? = nil) -> String? {
        if let f, !f.fisso {
            // cambiare e' giusto, ma se dello schema non resta quasi niente il modello sta tirando a indovinare
            var nulla: [String] = []
            let s = leggi(f.pulite, note: &nulla), restano = s.filter { x in r.contains { radice($0.nome) == radice(x.nome) || ($0.forma == x.forma && $0.dove == x.dove) } }.count
            if Double(restano) < Double(s.count) * 0.5 { return "della forma di partenza restano \(restano) parti su \(s.count): sta tirando a indovinare" }
        }
        if r.count < 3 { return "solo \(r.count) parti: non si riconoscerebbe" }
        if Set(r.map(\.forma)).count < 2 { return "forme tutte uguali: sembrerebbe una cosa astratta" }
        if r.filter({ $0.nome.range(of: #"^(?:parte|pezzo|elemento|dettaglio|altro|corpo \d|forma)\b"#, options: .regularExpression) != nil }).count > 1 { return "parti senza un nome vero" }
        return nil
    }
}
