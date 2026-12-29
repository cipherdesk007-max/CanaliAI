import Foundation

/// Una foto con la sua sagoma, come esce da Vision (OcchioVision.scontorna): gia' tagliata attorno al soggetto.
struct Scontorno: Sendable {
    var immagine: Data, maschera: Data                // JPEG, stesse proporzioni
    /// Quanto della foto occupa il soggetto; quanti bordi della foto tocca (0...4); quanta parte sta nel pezzo piu' grande; lato lungo del soggetto in punti.
    var area: Double, bordi: Int, unico: Double, lato: Int
    var volti = 0, persone = 0, testo = 0.0
    /// La sagoma in piccolo, 24x24 riga per riga: per sapere se il riquadro di una parte cade sul soggetto.
    var griglia: [Double] = []
    /// Il soggetto ritagliato sul nero, cosi' come si vedra' nel video: e' questo che si fa guardare al modello. nil = l'immagine intera.
    var ritaglio: Data? = nil
    /// Solo per un disegno dell'AI: perche' la sagoma non e' sicura (RitaglioPulito.swift).
    var guasto: RitaglioPulito.Guasto? = nil
    var daGuardare: Data { ritaglio ?? immagine }
    static let passo = 24

    /// Area, bordi toccati, peso del pezzo piu' grande e riquadro (0...1) di una sagoma in bianco e nero.
    static func misura(_ m: [Bool], _ w: Int, _ h: Int) -> (area: Double, bordi: Int, unico: Double, box: [Double]) {
        var visti = [Bool](repeating: false, count: m.count), tutto = 0, grosso = 0, x0 = w, x1 = 0, y0 = h, y1 = 0
        for i in m.indices where m[i] && !visti[i] {
            var pila = [i], n = 0
            visti[i] = true
            while let k = pila.popLast() {
                n += 1
                let x = k % w, y = k / w
                x0 = min(x0, x); x1 = max(x1, x + 1); y0 = min(y0, y); y1 = max(y1, y + 1)
                for (a, b) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where a >= 0 && b >= 0 && a < w && b < h && m[b * w + a] && !visti[b * w + a] { visti[b * w + a] = true; pila.append(b * w + a) }
            }
            tutto += n; grosso = max(grosso, n)
        }
        guard tutto > 0 else { return (0, 0, 0, [0, 0, 1, 1]) }
        let righe = [0, h - 1].map { y in Double((0..<w).filter { m[y * w + $0] }.count) / Double(w) }, colonne = [0, w - 1].map { x in Double((0..<h).filter { m[$0 * w + x] }.count) / Double(h) }
        return (Double(tutto) / Double(m.count), (righe + colonne).filter { $0 > 0.03 }.count, Double(grosso) / Double(tutto), [Double(x0) / Double(w), Double(y0) / Double(h), Double(x1) / Double(w), Double(y1) / Double(h)])
    }
}

/// Strada B: una foto libera della cosa, scontornata e messa in 3D. Qui la scelta; rete, Vision e modello arrivano da fuori, cosi' si prova senza telefono.
struct FotoCreata: Sendable {
    /// Le foto trovate negli archivi, con licenza gia' buona, dalla migliore (vedi Archivi.ordina).
    var cerca: @Sendable (_ cosa: String) async -> (soggetto: Soggetto, foto: [Candidata])?
    var scarica: @Sendable (_ c: Candidata) async -> Data?
    var scontorna: @Sendable (_ d: Data) async -> Scontorno?
    /// Il modello che guarda le immagini.
    var guarda: @Sendable (_ jpeg: [Data], _ prompt: String, _ tetto: Int) async throws -> String
    /// Un pezzo della foto, un po' piu' largo del riquadro.
    var ritaglia: @Sendable (_ jpeg: Data, _ box: [Double]) -> Data? = { _, _ in nil }
    /// Una domanda su una o piu' immagini.
    struct Vista: Sendable { var jpeg: [Data], domanda: String, tetto: Int }
    typealias Ogni = @Sendable (_ quale: Int, _ seconda: Bool, _ risposta: String) -> Vista?
    /// Tante domande aprendo il modello che guarda una volta sola (MLXEngine.guardaInsieme): ogni risposta puo' farne nascere una seconda, e `serve` = false la salta. Torna il motivo se si e' fermato prima. nil = una alla volta.
    var guardaTutte: (@Sendable (_ viste: [Vista], _ serve: @escaping @Sendable (Int) -> Bool, _ ogni: @escaping Ogni) async throws -> String?)? = nil
    func guardaInsieme(_ viste: [Vista], serve: @escaping @Sendable (Int) -> Bool = { _ in true }, ogni: @escaping Ogni) async throws -> String? {
        if let g = guardaTutte { return try await g(viste, serve, ogni) }
        for (n, v) in viste.enumerated() where serve(n) {
            if let w = ogni(n, false, try await guarda(v.jpeg, v.domanda, v.tetto)) { _ = ogni(n, true, try await guarda(w.jpeg, w.domanda, w.tetto)) }
        }
        return nil
    }
    var log: @Sendable (String) async -> Void = { _ in }
    static let provate = 6, guardate = 3
    /// Organi, malattie, persone, marchi, personaggi, opere e idee: una foto libera non c'e', non si riconosce o non si puo' usare.
    static func fotografabile(_ s: Soggetto) -> Bool {
        func c(_ re: String) -> Bool { s.descrizione.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil }
        if c(#"\b(?:organ[oi](?! music)|muscolo|tessuto (?:biologico|muscolare|animale)|ghiandol\w*|parte del corpo|malatti\w*|patologi\w*|disturb\w*|farmac\w*)\b"#) { return false }
        // persone vere, marchi, opere, personaggi inventati da altri
        if c(#"\b(?:calciator\w*|cantant\w*|cantaut\w*|rapper|attor[ei]|attric\w*|politic[oa]|imprenditor\w*|scrittor\w*|scrittric\w*|poet\w*|pittor\w*|pittric\w*|compositor\w*|musicist\w*|filosof[oa]|scienziat[oa]|astronaut\w*|tennist\w*|cestist\w*|ciclist\w*|nuotator\w*|atleta|pilota automobilistico|pilota motociclistico|allenator\w*|conduttor\w* televisiv\w*|conduttric\w*|comic[oa]|youtuber|influencer|streamer|presidente|papa|sovran[oa]|dittator\w*|criminale|regista|giornalista|aziend\w*|impresa|casa automobilistica|casa motociclistica|società|marchi\w*|marca|linea di|modello di (?:autom|auto|smartphone|console|scarp)\w*|smartphone|automobile prodotta|autovettura|console per|film|album|bran[oi]|singolo|gruppo musicale|serie (?:televisiva|animata)|videogioc\w*|personaggi\w*|immaginari\w*|pok[eé]mon|disney|fumett\w*|manga|anime|romanz\w*|dipint\w*|squadra|franchise|supereroe|supereroina)\b|\(\d{3,4}\s*[-–]|\bn\. ?\d{4}|\bnat[oa] (?:nel|il|a)\b"#) { return false }
        // un'idea non si fotografa: per "inflazione" uscirebbe un grafico o una banconota a caso
        if c(#"^(?:in \w+,? )?(?:l[ao' ]+|il |un[ao']* ?)?(?:\w+ )?(?:concett\w*|teori\w*|principi[oa]|fenomeno (?:economico|sociale|psicologico|linguistico)|aument\w*|diminuzion\w*|variazion\w*|misura|grandezza|unità|legge|disciplina|scienza|branca|studio|emozion\w*|sentiment\w*|stato d'animo|stato (?:mentale|emotivo|fisiologico)|processo|attivit\w*|sistema (?:politico|economico|sociale)|imposta|tassa|dottrina|religion\w*|lingua|periodo|guerra|evento|pagina di)\b"#) { return false }
        // due nomi propri e nessuna descrizione: quasi sempre una persona o un marchio
        let w = s.nome.split(separator: " ")
        return !(s.descrizione.isEmpty && w.count > 1 && w.dropFirst().contains { $0.first?.isUppercase == true })
    }

    /// Quanto e' adatta una sagoma; nil = non si usa. Una sagoma tagliata dal bordo o fatta di tanti pezzi non si riconosce.
    static func voto(_ s: Scontorno, propria: Bool = false) -> Double? {
        if s.area < 0.04 || s.area > 0.92 || s.lato < 420 { return nil }
        if s.volti > 0 { return nil }                       // mai il viso di una persona vera trasformato in un oggetto
        if !propria, s.persone > 0 || s.testo > 0.04 || s.bordi > 1 || s.unico < 0.72 { return nil }
        return 3 - 1.6 * Double(s.bordi) + 2 * (s.unico - 0.72) + min(1.2, 2.4 * s.area) + min(0.6, Double(s.lato) / 2400) - 8 * s.testo
    }
    static func domanda(_ cosa: String) -> String {
"Scrivi quattro righe.\n1. il nome della cosa piu' grande che si vede, una o due parole\n2. SI se e' \(SoggettoCreato.conArticolo(cosa)), altrimenti NO\n3. SI se si vede quasi tutta, NO se ne manca un pezzo importante\n4. SI se nella foto c'e' una persona, altrimenti NO"
    }
    /// Fra piu' foto buone, quella che somiglia di piu' all'idea che tutti hanno della cosa: la prima della lista puo' essere una chitarra mostruosa o un orologio di profilo.
    static func domandaScelta(_ cosa: String, _ quante: Int) -> String {
        "Sono \(quante) foto, numerate in ordine da 1 a \(quante). In quale si riconosce meglio, a colpo d'occhio, \(SoggettoCreato.conArticolo(cosa)) come lo immaginano tutti, intero e senza stranezze? Rispondi solo col numero."
    }
    /// L'ordine in cui guardarle: prima quella scelta, poi le altre com'erano. Una risposta che non si capisce non cambia niente.
    static func leggiScelta(_ r: String, _ quante: Int) -> [Int] {
        guard let n = r.split(whereSeparator: { !$0.isNumber }).first.flatMap({ Int($0) }), (1...max(1, quante)).contains(n) else { return Array(0..<quante) }
        return [n - 1] + (0..<quante).filter { $0 != n - 1 }
    }
    /// Servono due SI e nessuna persona; se il modello nomina proprio quella cosa, e solo quella, vale di piu'.
    static func risposta(_ r: String, cosa: String, altri: [String]) -> (ok: Bool, nome: String, forte: Bool) {
        let l = r.split(separator: "\n").map { $0.replacingOccurrences(of: #"^\s*[1234][.):]\s*"#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " *.")) }.filter { !$0.isEmpty }
        let nome = l.first ?? "", n = Scultura.piatto(nome).split(separator: " ").map(String.init), voluti = ([cosa] + altri).flatMap { Scultura.piatto($0).split(separator: " ").map(String.init) }.filter { $0.count > 2 }
        let si = l.dropFirst().prefix(2).filter { Scultura.piatto($0).hasPrefix("si") }.count
        // Vision cerca gia' volti e corpi: questa e' la seconda rete, per il suonatore dietro la tromba e il macchinista nella cabina
        let gente = l.count > 3 && Scultura.piatto(l[3]).hasPrefix("si")
        return (l.count >= 3 && si >= 2 && !gente && !pezzo(nome, di: [cosa] + altri), nome, !n.contains("e") && n.contains { x in voluti.contains { Catalogo.nomina($0, x) } })
    }
    /// "fiore di cactus", "coda di balena": un pezzo della cosa, o un'altra cosa fatta da lei, non e' la cosa. VISTO: alla domanda sulle spine del cactus si vedeva un fiore senza una spina.
    static func pezzo(_ nome: String, di nomi: [String]) -> Bool {
        let w = Scultura.piatto(nome).split(separator: " ").map(String.init)
        guard let k = w.firstIndex(where: { ["di", "del", "dello", "della", "dell", "dei", "degli", "delle"].contains($0) }), k > 0, k + 1 < w.count else { return false }
        let interi = ["pianta", "albero", "esemplare", "gruppo", "coppia", "paio", "foto", "immagine", "tipo", "specie", "corpo", "modello"]
        func nomina(_ x: ArraySlice<String>) -> Bool { nomi.contains { n in let v = Scultura.piatto(n).split(separator: " ").map(String.init); return v.first.map { a in x.contains { $0.count > 2 && Catalogo.nomina($0, a) } } ?? false } }
        return !interi.contains(w[0]) && !nomina(w[..<k]) && nomina(w[(k + 1)...])
    }
    /// Per la figura finita, scolpita o da foto: senza dire che cosa dovrebbe essere. Chiedendo "e' una lampadina?" il modello diceva SI a una ciambella; cosi' ha risposto "ciambella".
    static let domandaCieca = "Che cosa si vede in questa immagine? Rispondi solo col nome della cosa in italiano, una o due parole."
    /// La stessa in inglese. MISURATO col 4B: un fenicottero perfetto era "aquila" o "foca" in italiano e "flamingo" in inglese; giuste 7 su 7, comprese le due foto sbagliate da scartare.
    static let domandaCiecaInglese = "What is shown in this image? Answer only with the English name of the thing, one or two words."
    /// "bumblebee" e' un'ape, "wristwatch" un orologio: in inglese la cosa sta in fondo alla parola.
    static func inglese(_ r: String, _ nome: String) -> Bool {
        func w(_ s: String) -> [String] { Scultura.piatto(s).split(separator: " ").map { $0.count > 3 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : String($0) } }
        let visto = w(r.split(separator: "\n").first.map(String.init) ?? ""), voluto = w(nome)
        guard let cosa = voluto.last, cosa.count > 2 else { return false }
        return visto.contains { $0 == cosa || (cosa.count > 2 && $0.hasSuffix(cosa) && $0.count > cosa.count + 2) || (voluto.count > 1 && $0 == voluto.joined()) }
    }
    static let domandaMarchio = "Si legge una marca, un logo o una scritta? Rispondi NO, oppure SI e che cosa c'e' scritto."
    static func haMarchio(_ r: String) -> Bool { Scultura.piatto(String(r.prefix(200))).hasPrefix("si") }
    static func riconosciuto(_ r: String, _ s: SoggettoCreato) -> (ok: Bool, nome: String) { riconosciuto(r, parole: s.parole) }
    static func riconosciuto(_ r: String, parole: [String]) -> (ok: Bool, nome: String) {
        let nome = (r.split(separator: "\n").first.map(String.init) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " *.\"")), v = Scultura.piatto(nome).split(separator: " ").map(String.init).filter { $0.count > 2 }
        // funghi, oche: l'acca del plurale non cambia la cosa
        func senza(_ w: String) -> String { w.replacingOccurrences(of: "([cg])h(?=[ie]$)", with: "$1", options: .regularExpression) }
        return (v.contains { x in parole.contains { Catalogo.nomina($0, x) || Catalogo.nomina(senza($0), senza(x)) } }, nome)
    }
    static func domandaParti(_ cosa: String, _ parti: [String]) -> String {
        let quali = parti.isEmpty ? "Trova 4 sue parti che si vedono bene, mai la cosa intera." : "Trova queste sue parti: " + parti.joined(separator: ", ") + ". Salta quelle che non si vedono."
        return "Questa foto mostra \(SoggettoCreato.conArticolo(cosa)). \(quali) Nomi in italiano, ogni parte una volta sola, riquadri stretti.\nRispondi solo con un JSON: [{\"bbox_2d\": [x1, y1, x2, y2], \"label\": \"nome\"}]"
    }
    /// Sotto questa parte della foto il modello indica a caso: nella prova i quattro riquadri piccoli (occhi del ragno, torri, paletta, lancette) erano tutti fuori posto, anche riguardati uno per uno. Meglio nessun nome che uno sbagliato.
    static let zonaMinima = 0.025
    /// Riquadri in millesimi (cosi' risponde Qwen). Si tengono solo quelli che cadono sul soggetto, non lo coprono tutto e non sono lo stesso riquadro con due nomi.
    static func leggiParti(_ r: String, cosa: String, griglia: [Double]) -> [(nome: String, box: [Double])] {
        let n = Scontorno.passo, re = try! NSRegularExpression(pattern: #""bbox_2d"\s*:\s*\[\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)\s*\]\s*,\s*"label"\s*:\s*"([^"]{2,40})""#), s = r as NSString
        var out: [(nome: String, box: [Double])] = []
        func area(_ b: [Double]) -> Double { max(0, b[2] - b[0]) * max(0, b[3] - b[1]) }
        for m in re.matches(in: r, range: NSRange(location: 0, length: s.length)) {
            let v = (1...4).map { min(1, max(0, (Double(s.substring(with: m.range(at: $0))) ?? 0) / 1000)) }, nome = s.substring(with: m.range(at: 5)).lowercased().trimmingCharacters(in: .whitespaces), id = Scultura.id(nome)
            guard v[2] - v[0] > 0.02, v[3] - v[1] > 0.02, area(v) > Self.zonaMinima, area(v) < 0.75, !id.isEmpty, id != "insieme", id != Scultura.id(cosa), Scultura.piatto(nome).split(separator: " ").count <= 4 else { continue }
            if griglia.count == n * n {
                var su = 0.0, tot = 0.0
                for y in 0..<n { for x in 0..<n { let a = (Double(x) + 0.5) / Double(n), b = (Double(y) + 0.5) / Double(n); if a >= v[0] - 0.02, a <= v[2] + 0.02, b >= v[1] - 0.02, b <= v[3] + 0.02 { tot += 1; su += griglia[y * n + x] } } }
                if tot == 0 || su / tot < 0.2 { continue }
            }
            if out.contains(where: { o in
                if Scultura.id(o.nome) == id { return true }
                let i = area([max(o.box[0], v[0]), max(o.box[1], v[1]), min(o.box[2], v[2]), min(o.box[3], v[3])])
                return i / max(1e-6, area(o.box) + area(v) - i) > 0.7
            }) { continue }
            out.append((nome, v))
        }
        return Array(out.prefix(6))
    }

    static func domandaPezzi(_ cosa: String, _ nomi: [String]) -> String {
        "Sono \(nomi.count) ritagli della stessa foto di \(SoggettoCreato.conArticolo(cosa)), in ordine. Per ognuno scrivi SI se fa vedere soprattutto quella parte, altrimenti NO.\n" + nomi.enumerated().map { "\($0 + 1). \($1)?" }.joined(separator: "\n") + "\nRispondi con \(nomi.count) righe: numero e SI o NO."
    }
    static func leggiPezzi(_ r: String, _ quanti: Int) -> Set<Int> {
        var out = Set<Int>(), no = Set<Int>()
        for (i, l) in r.split(separator: "\n").map({ Scultura.piatto(String($0)).split(separator: " ").map(String.init) }).filter({ !$0.isEmpty }).enumerated() {
            let k = (l.first.flatMap { Int($0) } ?? i + 1) - 1
            guard (0..<quanti).contains(k) else { continue }
            if l.contains("si") { out.insert(k) } else { no.insert(k) }
        }
        return out.subtracting(no)
    }

    static func soggetto(_ cosa: String, _ s: Scontorno, parti: [(nome: String, box: [Double])], credito c: CreditoImmagine?, altre: [String]) -> SoggettoCreato {
        let id = Scultura.id(cosa)
        return .init(nome: cosa, dice: SoggettoCreato.conArticolo(cosa), parole: SoggettoCreato.parole(cosa, altre: altre), via: .foto,
                     parti: parti.map { .init(id: Scultura.id($0.nome), dice: $0.nome, parole: SoggettoCreato.paroleParte($0.nome)) },
                     foto: .init(immagine: "data:image/jpeg;base64," + s.immagine.base64EncodedString(), maschera: "data:image/jpeg;base64," + s.maschera.base64EncodedString(),
                                 zone: Dictionary(parti.map { (Scultura.id($0.nome), $0.box) }) { a, _ in a },
                                 credito: c.map { .init(id: "foto_" + id, titolo: String($0.titolo.prefix(400)), autore: $0.autore.isEmpty ? "autore non indicato" : String($0.autore.prefix(400)), licenza: $0.licenza.nome, archivio: $0.archivio, pagina: $0.pagina) }, propria: c == nil ? true : nil))
    }

    /// La migliore foto libera. nil = nessuna si riconosce abbastanza.
    func crea(_ cosa: String, parti: [String]) async -> SoggettoCreato? {
        guard let (sog, foto) = await cerca(cosa), !foto.isEmpty else { await log("\(cosa): nessuna foto libera negli archivi"); return nil }
        var buone: [(Candidata, Scontorno, Double)] = []
        for (i, c) in foto.prefix(Self.provate).enumerated() {
            if Task.isCancelled { return nil }
            guard let d = await scarica(c), let s = await scontorna(d) else { continue }
            guard let v = Self.voto(s) else { await log("\(cosa), foto \(i): sagoma non buona (area \(Int(s.area * 100))%, bordi toccati \(s.bordi), pezzo piu' grande \(Int(s.unico * 100))%)"); continue }
            buone.append((c, s, v - 0.25 * Double(i)))
        }
        var prime = Array(buone.sorted(by: { $0.2 > $1.2 }).prefix(Self.guardate))
        if prime.count > 1, let r = try? await guarda(prime.map(\.1.daGuardare), Self.domandaScelta(cosa, prime.count), 6) {
            let o = Self.leggiScelta(r, prime.count), vecchie = prime
            prime = o.map { vecchie[$0] }
            await log("\(cosa): fra \(prime.count) foto scelgo \"\(prime[0].0.credito.titolo)\"")
        }
        // se quelle scelte non si riconoscono si guardano anche le altre
        prime += buone.filter { x in !prime.contains { $0.0.credito.id == x.0.credito.id } }.sorted { $0.2 > $1.2 }
        var forse: (c: Candidata, s: Scontorno, marchio: Bool)?
        let nomi = [cosa, sog.nome, sog.inglese] + sog.altri
        for (c, s, _) in prime {
            if Task.isCancelled { return nil }
            // prima alla cieca: chiedendo "e' una lampadina?" il modello diceva SI a una ciambella. Se da solo non dice quel nome, non lo dira' nemmeno chi guarda il video
            guard let cieca = try? await guarda([s.daGuardare], sog.inglese.isEmpty ? Self.domandaCieca : Self.domandaCiecaInglese, 12) else {
                // niente modello che guarda: ci si fida solo di chi l'archivio dichiara, e le parti restano senza nome
                if c.raffigura { return Self.soggetto(cosa, s, parti: [], credito: c.credito, altre: [sog.nome]) }
                continue
            }
            let v = Self.riconosciuto(cieca, parole: nomi.flatMap { SoggettoCreato.parole($0) })
            guard Self.inglese(cieca, sog.inglese) || v.ok else { await log("\(cosa), \(c.credito.titolo): alla cieca ci vede \"\(v.nome)\", non va bene"); continue }
            guard let r = try? await guarda([s.daGuardare], Self.domanda(cosa), 32) else { continue }
            let e = Self.risposta(r, cosa: cosa, altri: [sog.nome, sog.inglese] + sog.altri)
            await log("\(cosa), \(c.credito.titolo): ci vede \"\(e.nome)\", \(e.ok ? "va bene" : "non va bene")")
            guard e.ok else { continue }
            let m = ((try? await guarda([s.daGuardare], Self.domandaMarchio, 20)) ?? "").trimmingCharacters(in: .whitespaces), marchio = Self.haMarchio(m)
            if marchio { await log("\(cosa), \(c.credito.titolo): sembra esserci una marca o una scritta (\(m.prefix(40)))") }
            if e.forte, !marchio { return await finisci(cosa, c, s, parti, sog, marchio: false) }
            if forse == nil || (forse!.marchio && !marchio) { forse = (c, s, marchio) }
        }
        if let f = forse { return await finisci(cosa, f.c, f.s, parti, sog, marchio: f.marchio) }
        return nil
    }
    private func finisci(_ cosa: String, _ c: Candidata, _ s: Scontorno, _ parti: [String], _ sog: Soggetto, marchio: Bool) async -> SoggettoCreato {
        let p = await trovaParti(cosa, s, parti)
        var x = Self.soggetto(cosa, s, parti: p, credito: c.credito, altre: [sog.nome])
        if marchio { x.foto?.marchio = true }
        x.foto?.inglese = sog.inglese.isEmpty ? nil : String(sog.inglese.prefix(80))
        return x
    }
    func trovaParti(_ cosa: String, _ s: Scontorno, _ parti: [String]) async -> [(nome: String, box: [Double])] {
        let t = PartiTrovate()
        _ = try? await guardaInsieme([chiedeParti(cosa, s, parti)]) { _, seconda, r in seconda ? t.conferma(r) : pezzi(r, cosa, s, t) }
        if !t.candidate.isEmpty { await log("\(cosa): \(t.dice)") }
        return t.buone
    }
    func chiedeParti(_ cosa: String, _ s: Scontorno, _ parti: [String]) -> Vista { .init(jpeg: [s.daGuardare], domanda: Self.domandaParti(cosa, Array(parti.prefix(4))), tetto: 200) }
    /// Un riquadro sbagliato direbbe "addome" indicando una zampa: ogni pezzo si riguarda da solo (e' la seconda domanda), e chi non passa resta senza nome.
    func pezzi(_ r: String, _ cosa: String, _ s: Scontorno, _ t: PartiTrovate) -> Vista? {
        t.candidate = Array(Self.leggiParti(r, cosa: cosa, griglia: s.griglia).prefix(4))
        let d = t.candidate.compactMap { ritaglia(s.daGuardare, $0.box) }
        return !d.isEmpty && d.count == t.candidate.count ? .init(jpeg: d, domanda: Self.domandaPezzi(cosa, t.candidate.map(\.nome)), tetto: 40) : nil
    }
    /// Le parti di una figura mentre si trovano: le tocca una risposta alla volta.
    final class PartiTrovate: @unchecked Sendable {
        var candidate: [(nome: String, box: [Double])] = [], buoni = Set<Int>()
        var buone: [(nome: String, box: [Double])] { buoni.sorted().map { candidate[$0] } }
        var dice: String { candidate.indices.map { "\(candidate[$0].nome) \(buoni.contains($0) ? "si" : "no")" }.joined(separator: ", ") }
        func conferma(_ r: String) -> Vista? { buoni = FotoCreata.leggiPezzi(r, candidate.count); return nil }
    }
    /// La foto della persona: vale la sua parola che e' quella cosa.
    func propria(_ cosa: String, _ d: Data, parti: [String] = []) async -> SoggettoCreato? {
        guard let s = await scontorna(d), Self.voto(s, propria: true) != nil else { return nil }
        return Self.soggetto(cosa, s, parti: await trovaParti(cosa, s, parti), credito: nil, altre: [])
    }
}
