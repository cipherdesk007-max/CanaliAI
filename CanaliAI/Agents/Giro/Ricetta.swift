import Foundation

/// Un pezzo di un oggetto fatto dalla AI: solo parole di elenchi chiusi e numeri limitati. Lo monta la pagina (cs-ricette.js), che lo appoggia sull'altro pezzo.
struct PezzoRicetta: Codable, Hashable, Sendable {
    var id: String, forma: String
    /// Larghezza, altezza, profondita' vere, in centimetri: contano solo le proporzioni.
    var m: [Double]
    var dove: String? = nil, su: String? = nil, verso: [String]? = nil
    var materia: String
    /// Colonne e righe: [3, 2] = sei copie.
    var quanti: [Int]? = nil
    var gira: Double? = nil
}

/// Come la AI si fa un oggetto che non c'e': una ricetta di pezzi, scritta guardando le ricette di oggetti gia' riusciti. Qui le parole ammesse, la lettura, la riparazione e il no all'assurdo.
enum Ricetta {
    /// Forma -> che cosa e'. Gli stessi nomi di NOMI_FORME in cs-ricette.js: una prova li confronta.
    static let forme: [(nome: String, dice: String)] = [
        ("scatola", ""), ("cuscino", "scatola con gli spigoli molto tondi"), ("palla", ""), ("cupola", "mezza palla"), ("cilindro", "in piedi"), ("rullo", "cilindro sdraiato"), ("cono", "punta in su"), ("tronco", "cono tagliato, stretto in alto"), ("piramide", ""), ("disco", "tondo piatto"), ("anello", "cerchio vuoto, visto di faccia"), ("capsula", "salsicciotto"), ("asta", "bastone sottile"),
        ("bottiglia", ""), ("vaso", ""), ("ciotola", ""), ("bicchiere", ""), ("campana", ""), ("imbuto", ""), ("calice", ""), ("botte", ""), ("goccia", ""), ("pera", ""), ("cappello", "di fungo o copricapo"), ("busto", "testa e spalle di una persona"),
        ("triangolo", ""), ("trapezio", "stretto in alto"), ("rampa", "triangolo che sale a destra"), ("scafo", "di barca"), ("rombo", ""), ("esagono", ""), ("croce", ""), ("stella", ""), ("cuore", ""), ("foglia", ""), ("freccia", "verso destra"), ("lama", ""), ("sega", ""), ("ala", ""), ("vela", ""), ("luna", ""), ("fulmine", ""), ("fiamma", ""), ("ingranaggio", ""),
        ("arco", "tubo a U rovesciata"), ("gancio", "tubo a uncino"), ("curva", "tubo piegato"), ("onda", "tubo ondulato"), ("molla", ""), ("manico", "tubo a D"), ("ruota", "con la gomma"), ("raggiata", "ruota coi raggi"), ("quadrante", "con le tacche e la lancetta"), ("righe", "righe di testo"),
    ]
    static let materie = ["grigio", "scuro", "metallo", "bianco", "nero", "colore", "luce", "vetro", "schermo"]
    static let posti = ["sopra", "sotto", "sinistra", "destra", "lati", "davanti", "dietro", "dentro", "attorno"], versi = ["alto", "basso", "sinistra", "destra"]
    static let maxPezzi = 12, maxCopie = 24, maxRighe = 6
    private static let nomiForme = Set(forme.map(\.nome))
    static let vicine: [String: String] = ["cubo": "scatola", "parallelepipedo": "scatola", "rettangolo": "scatola", "lastra": "scatola", "quadrato": "scatola", "sfera": "palla", "ovale": "palla", "uovo": "palla", "ellisse": "palla", "semisfera": "cupola", "cerchio": "disco", "cilindri": "cilindro", "colonna": "cilindro", "tubo": "cilindro", "barra": "asta", "palo": "asta", "bastone": "asta", "filo": "curva", "corda": "curva", "spirale": "molla", "ruote": "ruota", "coppa": "calice", "tazza": "bicchiere", "barile": "botte", "lancia": "lama", "ali": "ala", "ciambella": "anello", "pallina": "palla", "scodella": "ciotola", "fuoco": "fiamma", "persona": "busto", "testo": "righe", "saetta": "fulmine", "uncino": "gancio", "vele": "vela", "foglie": "foglia", "cappella": "cappello", "tronco_di_cono": "tronco", "barca": "scafo"]
    private static let stoffe: [String: String] = ["acciaio": "metallo", "ferro": "metallo", "legno": "grigio", "plastica": "grigio", "pietra": "grigio", "gomma": "nero", "carta": "bianco", "rosso": "colore", "giallo": "colore", "verde": "colore", "blu": "colore", "arancio": "colore", "arancione": "colore", "marrone": "scuro", "argento": "metallo", "oro": "colore", "trasparente": "vetro", "stoffa": "grigio", "grigia": "grigio", "scura": "scuro", "bianca": "bianco", "nera": "nero", "rame": "metallo", "ottone": "metallo"]

    // MARK: lettura

    private static func parole(_ s: String) -> [String] { Scultura.piatto(s).split(separator: " ").map(String.init) }
    private static func misure(_ s: String) -> [Double] {
        let t = s.replacingOccurrences(of: ",", with: ".").split { !$0.isNumber && $0 != "." }.map(String.init)
        return t.compactMap { Double($0) }.filter { $0 > 0 && $0 < 1e6 }.map { Swift.max(0.001, $0) }
    }
    /// Dal testo del modello ai pezzi. Una riga che non si capisce si salta e resta una nota; una parola vicina a una dell'elenco vale quella.
    static func leggi(_ raw: String, note: inout [String]) -> [PezzoRicetta] {
        var out: [PezzoRicetta] = []
        for l in raw.prefix(8_000).split(separator: "\n").prefix(40) {
            let c = l.prefix(240).split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " *`\t")) }
            guard c.count >= 5 else { continue }
            guard out.count < maxPezzi else { note.append("troppi pezzi: tolti gli ultimi"); break }
            let id = Scultura.id(c[0].replacingOccurrences(of: #"^[\d.)\-\s]+"#, with: "", options: .regularExpression)), fw = parole(c[1])
            guard !id.isEmpty, c[0].contains(where: \.isLetter), !out.contains(where: { $0.id == id }) else { continue }
            guard let forma = fw.lazy.compactMap({ nomiForme.contains($0) ? $0 : vicine[$0] }).first else { note.append("\(c[0]): forma sconosciuta \"\(c[1].prefix(20))\""); continue }
            var m = misure(c[2])
            guard let u = m.last else { note.append("\(c[0]): senza misure"); continue }
            while m.count < 3 { m.append(u) }
            var p = PezzoRicetta(id: id, forma: forma, m: Array(m.prefix(3)), materia: parole(c[4]).lazy.compactMap { materie.contains($0) ? $0 : stoffe[$0] }.first ?? "grigio")
            if !out.isEmpty {
                var w = parole(c[3])
                for (a, b) in [("lato", "lati"), ("intorno", "attorno"), ("interno", "dentro"), ("fronte", "davanti"), ("retro", "dietro"), ("cima", "sopra"), ("fondo", "sotto"), ("fianchi", "lati"), ("su", "sopra"), ("nel", "dentro"), ("alta", "alto"), ("bassa", "basso")] { w = w.map { $0 == a ? b : $0 } }
                p.dove = w.first(where: posti.contains) ?? "sopra"
                var resto = w; if let i = w.firstIndex(of: p.dove!) { resto.remove(at: i) }
                // il nome del pezzo a cui si attacca, poi da che parte
                p.su = resto.lazy.compactMap { x in x.count > 1 && !versi.contains(x) ? (out.first { $0.id == x } ?? out.first { $0.id.split(separator: "_").contains(Substring(x)) } ?? out.last { $0.forma == (vicine[x] ?? x) } ?? out.first { x.count > 3 && $0.id.hasPrefix(x.prefix(x.count - 1)) })?.id : nil }.first ?? out[0].id
                let v = resto.filter(versi.contains); p.verso = v.isEmpty ? nil : Array(v.prefix(2))
                for x in c.dropFirst(5) {
                    let n = x.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
                    if x.lowercased().contains("gira"), let g = n.first { p.gira = max(-180, min(180, Double(g) * (x.contains("-") ? -1 : 1))) } else if p.quanti == nil, let a = n.first { p.quanti = tetto(a, n.dropFirst().first ?? 1) }
                }
                if p.quanti == [1, 1] { p.quanti = nil }
            } else if let x = c.dropFirst(5).first(where: { $0.lowercased().contains("gira") }), let g = x.split(whereSeparator: { !$0.isNumber }).compactMap({ Double($0) }).first { p.gira = max(-180, min(180, g * (x.contains("-") ? -1 : 1))) }
            if p.gira == 0 { p.gira = nil }
            out.append(p)
        }
        return out
    }
    private static func tetto(_ a: Int, _ b: Int) -> [Int] {
        var c = max(1, min(maxCopie, a)), r = max(1, min(maxRighe, b))
        if c > 8, r == 1 { c = min(12, c) }                          // venti raggi in fila sono un pettine
        while c * r > maxCopie { if c > r { c -= 1 } else { r -= 1 } }
        return [c, r]
    }

    // MARK: riparazione e no all'assurdo

    /// Quello che il codice sa meglio del modello: un pezzo attaccato non e' molto piu' grande di tutto il resto; una cosa colorata ci vuole, ma non tutta.
    static func ripara(_ R: [PezzoRicetta], note: inout [String]) -> [PezzoRicetta] {
        guard R.count > 1 else { return R }
        var R = R
        // la misura mediana fa da metro: un pezzo venti volte piu' lungo degli altri e' un errore di unita' (metri fra i centimetri)
        let l = R.map { max($0.m[0], $0.m[1]) }.sorted(), mezzo = l[l.count / 2]
        for i in R.indices { let g = max(R[i].m[0], R[i].m[1]); if g > mezzo * 25 { let k = mezzo * 8 / g; R[i].m = R[i].m.map { $0 * k }; note.append("\(R[i].id): misura fuori scala, ridotta") } }
        if !R.contains(where: { ["colore", "luce"].contains($0.materia) }), let i = R.indices.dropFirst().filter({ !["vetro", "schermo"].contains(R[$0].materia) }).min(by: { volume(R[$0]) > volume(R[$1]) }) { R[i].materia = "colore" }
        if R.allSatisfy({ $0.materia == "colore" }) { R[0].materia = "grigio" }
        return R
    }
    private static func volume(_ p: PezzoRicetta) -> Double { p.m[0] * p.m[1] * Double((p.quanti ?? [1, 1]).reduce(1, *)) }
    /// Il motivo per cui una ricetta non vale neanche una prova; nil = si puo' montare.
    static func boccia(_ R: [PezzoRicetta]) -> String? {
        if R.count < 2 { return "un pezzo solo non basta" }
        if !guasti(R).isEmpty { return "pezzi non validi: " + guasti(R).prefix(3).joined(separator: ", ") }
        if Set(R.map { [$0.forma, "\($0.m)", $0.dove ?? "", $0.su ?? ""].joined(separator: "|") }).count == 1 { return "tutti i pezzi uguali" }
        return nil
    }
    /// Come guastiRicetta della pagina.
    static func guasti(_ R: [PezzoRicetta]) -> [String] {
        guard (2...maxPezzi).contains(R.count) else { return ["numero di pezzi"] }
        var visti = Set<String>(), e: [String] = []
        for (i, r) in R.enumerated() {
            let q = r.quanti ?? [1, 1], posto = i == 0 ? r.dove == nil && r.su == nil : r.dove.map(posti.contains) == true && r.su.map(visti.contains) == true
            let ok = r.id.range(of: "^[a-z][a-z0-9_]{0,39}$", options: .regularExpression) != nil && !visti.contains(r.id) && nomiForme.contains(r.forma) && materie.contains(r.materia) && r.m.count == 3 && r.m.allSatisfy { $0 >= 0.001 && $0 <= 1e6 } && posto
                && (r.verso ?? []).count <= 2 && (r.verso ?? []).allSatisfy(versi.contains) && q.count == 2 && (1...24).contains(q[0]) && (1...maxRighe).contains(q[1]) && q[0] * q[1] <= maxCopie && (-180...180).contains(r.gira ?? 0)
            if ok { visti.insert(r.id) } else { e.append("pezzo \(r.id.prefix(40))") }
        }
        return e
    }

    // MARK: gli esempi

    /// Oggetti dei 65 (cs-oggetti.js) riscritti come ricette: stesse forme e proporzioni, coi soli pezzi che li fanno riconoscere. Sono istruzioni nel prompt, non dati di addestramento.
    static let esempi: [(oggetto: String, nome: String, righe: String)] = [
        ("lucchetto", "lucchetto", """
            corpo | scatola | 6x5x2.2 | base | grigio
            arco | arco | 4x4x0.9 | sopra corpo | metallo
            toppa | disco | 1.3x1.3x0.3 | davanti corpo | nero
            fessura | trapezio | 0.9x1.4x0.3 | davanti corpo basso | nero
            """),
        ("chiave", "chiave", """
            testa | anello | 3x3x0.8 | base | grigio
            gambo | cilindro | 0.7x5x0.7 | sotto testa | grigio
            collare | cilindro | 1.1x0.4x1.1 | sopra gambo | metallo
            denti | scatola | 1.3x0.5x0.5 | destra gambo basso | colore | 2
            """),
        ("casa", "casa", """
            muri | scatola | 900x600x700 | base | grigio
            tetto | triangolo | 1080x430x800 | sopra muri | scuro
            porta | scatola | 200x380x30 | davanti muri basso | colore
            finestre | scatola | 170x180x20 | davanti muri alto | luce | 2
            camino | scatola | 110x260x110 | sopra tetto destra | grigio
            """),
        ("fabbrica", "fabbrica", """
            capannone | scatola | 2600x950x1200 | base | grigio
            tetti | rampa | 860x500x1200 | sopra capannone | grigio | 3
            ciminiere | tronco | 260x1500x260 | sopra tetti destra | grigio | 2
            finestre | scatola | 480x240x30 | davanti capannone | luce | 3
            fumo | palla | 420x330x300 | sopra ciminiere | bianco
            """),
        ("orologio", "orologio da parete", """
            cassa | disco | 30x30x4 | base | grigio
            quadro | quadrante | 26x26x1 | davanti cassa | bianco
            lancetta corta | scatola | 1.4x7x0.6 | davanti quadro alto | nero | 1 | gira 40
            """),
        ("bilancia", "bilancia a due piatti", """
            piede | cupola | 16x5x16 | base | grigio
            colonna | asta | 2.4x36x2.4 | sopra piede | grigio
            giogo | asta | 46x2.2x2.2 | sopra colonna | grigio
            fili | triangolo | 14x16x0.5 | sotto giogo | metallo | 2
            piatti | ciotola | 18x5x18 | sotto fili | colore | 2
            """),
        ("martelletto", "martelletto del giudice", """
            testa | rullo | 11x6x6 | base | grigio
            bordi | rullo | 1.6x7x7 | lati testa | scuro
            manico | asta | 1.8x20x1.8 | sotto testa | grigio
            fascia | rullo | 1x6.4x6.4 | davanti testa | colore
            """),
        ("lente", "lente d'ingrandimento", """
            cerchio | anello | 10x10x1.4 | base | grigio
            vetro | disco | 8.6x8.6x0.5 | dentro cerchio | vetro
            ghiera | cilindro | 1.4x1.6x1.4 | sotto cerchio | metallo
            manico | capsula | 2.2x9x2.2 | sotto ghiera | colore
            """),
        ("lampadina", "lampadina", """
            bulbo | pera | 6x8x6 | base | vetro | 1 | gira 180
            filamento | onda | 2.4x1.6x0.3 | dentro bulbo | colore
            collare | cilindro | 2.8x0.8x2.8 | sotto bulbo | scuro
            attacco | cilindro | 2.6x2.4x2.6 | sotto collare | metallo
            punta | cupola | 1.4x0.7x1.4 | sotto attacco | nero | 1 | gira 180
            """),
        ("telefono", "telefono", """
            guscio | cuscino | 7x15x0.9 | base | grigio
            schermo | scatola | 6.5x14.2x0.2 | davanti guscio | schermo
            icone | cuscino | 1.3x1.3x0.2 | davanti schermo alto | bianco | 3x4
            tasti | cuscino | 1.3x1.3x0.2 | davanti schermo basso | colore | 3
            """),
        ("computer", "computer portatile", """
            base | scatola | 34x2x22 | base | grigio
            coperchio | scatola | 34x22x1 | sopra base | grigio
            schermo | scatola | 31x19x0.4 | davanti coperchio | schermo
            finestra | righe | 20x10x0.3 | davanti schermo | luce
            barra | scatola | 26x2.4x0.3 | davanti schermo alto | colore
            """),
        ("server", "server", """
            armadio | scatola | 60x100x50 | base | scuro
            cassetti | scatola | 52x11x4 | davanti armadio | grigio | 1x6
            spie | palla | 3x3x3 | davanti armadio sinistra | colore | 1x6
            """),
        ("salvadanaio", "salvadanaio a porcellino", """
            pancia | palla | 18x14x14 | base | grigio
            muso | rullo | 4x5x5 | sinistra pancia | grigio
            zampe | cilindro | 3x4x3 | sotto pancia | grigio | 2
            orecchio | triangolo | 4x4x1.5 | sopra pancia sinistra | grigio
            fessura | scatola | 5x0.6x1.4 | sopra pancia | nero
            occhio | palla | 1.4x1.4x1.4 | davanti pancia sinistra alto | nero
            moneta | disco | 5x5x0.8 | sopra fessura | colore
            """),
        ("robot", "robot", """
            busto | cuscino | 40x36x26 | base | grigio
            collo | cilindro | 10x5x10 | sopra busto | scuro
            testa | cuscino | 50x36x34 | sopra collo | grigio
            visiera | cuscino | 40x20x4 | davanti testa | schermo
            occhi | palla | 8x8x5 | davanti visiera | colore | 2
            braccia | asta | 7x30x7 | lati busto | scuro | 1 | gira 20
            antenna | asta | 2x12x2 | sopra testa | metallo
            pallina | palla | 7x7x7 | sopra antenna | colore
            """),
        ("satellite", "satellite", """
            corpo | scatola | 120x160x120 | base | grigio
            pannelli | scatola | 220x130x8 | lati corpo | metallo
            montanti | asta | 8x130x8 | davanti pannelli | scuro
            parabola | ciotola | 100x40x100 | sotto corpo | bianco | 1 | gira 180
            punta | palla | 18x18x18 | sotto parabola | colore
            """),
        ("spada", "due spade incrociate", """
            lama | lama | 5x80x1.2 | base | metallo | 1 | gira 40
            altra lama | lama | 5x80x1.2 | dietro lama | metallo | 1 | gira -40
            """),
        ("bandiera", "bandiera", """
            asta | asta | 4x250x4 | base | metallo
            pomo | palla | 12x12x12 | sopra asta | metallo
            telo | scatola | 170x110x3 | destra asta alto | colore
            """),
        ("filtro", "imbuto che filtra", """
            cono | imbuto | 20x24x20 | base | grigio
            grani | palla | 5x5x5 | sopra cono | scuro | 3
            goccia | goccia | 3x4x3 | sotto cono | colore
            """),
        ("spesa", "borsa della spesa", """
            sacco | scatola | 30x36x16 | base | grigio
            manici | arco | 16x14x1.6 | sopra sacco | scuro
            pane | capsula | 6x26x6 | sopra sacco sinistra | bianco | 1 | gira -12
            mela | palla | 9x9x9 | sopra sacco destra | colore
            bollo | disco | 9x9x0.6 | davanti sacco | colore
            """),
        ("urna", "urna del voto", """
            cassa | scatola | 40x30x28 | base | grigio
            coperchio | scatola | 43x4x31 | sopra cassa | grigio
            fessura | scatola | 22x0.8x4 | sopra coperchio | nero
            scheda | scatola | 18x18x0.8 | sopra fessura | bianco
            segno | croce | 9x9x0.8 | davanti cassa | colore | 1 | gira 45
            """),
        ("antenna", "antenna", """
            traliccio | triangolo | 60x170x30 | base | grigio
            traverse | scatola | 60x4x34 | davanti traliccio basso | scuro | 1x3
            palo | asta | 6x50x6 | sopra traliccio | metallo
            punta | palla | 14x14x14 | sopra palo | colore
            onde | luna | 14x44x5 | lati punta | colore
            """),
        ("libro", "libro chiuso", """
            copertina | scatola | 16x23x3.4 | base | grigio
            dorso | rullo | 3x23x3.4 | sinistra copertina | scuro
            titolo | righe | 9x4x0.3 | davanti copertina alto | bianco
            segnalibro | scatola | 1.6x6x0.4 | sotto copertina destra | colore
            """),
    ]
    static func righe(_ e: String) -> String { e.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n") }
}
