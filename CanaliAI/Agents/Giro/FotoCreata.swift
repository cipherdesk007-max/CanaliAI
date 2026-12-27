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
    var ritaglia: @Sendable (_ jpeg: Data, _ box: [Double]) async -> Data? = { _, _ in nil }
    var log: @Sendable (String) async -> Void = { _ in }
    static let provate = 6, guardate = 3
    /// Organi, malattie, persone, marchi e opere: una foto libera non c'e', non si riconosce o non si puo' usare. Si scolpisce.
    static func fotografabile(_ s: Soggetto) -> Bool {
        s.descrizione.range(of: #"\b(?:organ[oi](?! music)|muscolo|tessuto (?:biologico|muscolare|animale)|ghiandol\w*|parte del corpo|malatti\w*|patologi\w*|disturb\w*|farmac\w*|calciator\w*|cantant\w*|attor\w*|attric\w*|politic\w*|imprenditor\w*|scrittor\w*|regista|giornalista|aziend\w*|casa automobilistica|società|marchi\w*|film|album|bran[oi]|gruppo musicale|serie televisiva|videogioc\w*|personaggi\w*|fumett\w*|romanz\w*|dipint\w*|squadra)\b|\(\d{3,4}\s*[-–]"#, options: [.regularExpression, .caseInsensitive]) == nil
    }

    /// Quanto e' adatta una sagoma; nil = non si usa. Una sagoma tagliata dal bordo o fatta di tanti pezzi non si riconosce.
    static func voto(_ s: Scontorno, propria: Bool = false) -> Double? {
        if s.area < 0.04 || s.area > 0.92 || s.lato < 420 { return nil }
        if s.volti > 0 { return nil }                       // mai il viso di una persona vera trasformato in un oggetto
        if !propria, s.persone > 0 || s.testo > 0.04 || s.bordi > 2 || s.unico < 0.72 { return nil }
        return 3 - 1.1 * Double(s.bordi) + 2 * (s.unico - 0.72) + min(1.2, 2.4 * s.area) + min(0.6, Double(s.lato) / 2400) - 8 * s.testo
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
        return (l.count >= 3 && si >= 2 && !gente, nome, !n.contains("e") && n.contains { x in voluti.contains { Catalogo.nomina($0, x) } })
    }
    /// Per la figura finita, scolpita o da foto: senza dire che cosa dovrebbe essere. Chiedendo "e' una lampadina?" il modello diceva SI a una ciambella; cosi' ha risposto "ciambella".
    static let domandaCieca = "Che cosa si vede in questa immagine? Rispondi solo col nome della cosa in italiano, una o due parole."
    static func riconosciuto(_ r: String, _ s: SoggettoCreato) -> (ok: Bool, nome: String) {
        let nome = (r.split(separator: "\n").first.map(String.init) ?? "").trimmingCharacters(in: CharacterSet(charactersIn: " *.\"")), v = Scultura.piatto(nome).split(separator: " ").map(String.init).filter { $0.count > 2 }
        // funghi, oche: l'acca del plurale non cambia la cosa
        func senza(_ w: String) -> String { w.replacingOccurrences(of: "([cg])h(?=[ie]$)", with: "$1", options: .regularExpression) }
        return (v.contains { x in s.parole.contains { Catalogo.nomina($0, x) || Catalogo.nomina(senza($0), senza(x)) } }, nome)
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
                                 credito: c.map { .init(id: "foto_" + id, titolo: $0.titolo, autore: $0.autore.isEmpty ? "autore non indicato" : $0.autore, licenza: $0.licenza.nome, archivio: $0.archivio, pagina: $0.pagina) }, propria: c == nil ? true : nil))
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
        var forse: (Candidata, Scontorno)?
        for (c, s, _) in prime {
            guard let r = try? await guarda([s.daGuardare], Self.domanda(cosa), 32) else {
                // niente modello che guarda: ci si fida solo di chi l'archivio dichiara, e le parti restano senza nome
                if c.raffigura { return Self.soggetto(cosa, s, parti: [], credito: c.credito, altre: [sog.nome]) }
                continue
            }
            let e = Self.risposta(r, cosa: cosa, altri: [sog.nome, sog.inglese] + sog.altri)
            await log("\(cosa), \(c.credito.titolo): ci vede \"\(e.nome)\", \(e.ok ? "va bene" : "non va bene")")
            if e.ok, e.forte { return await finisci(cosa, c, s, parti, sog) }
            if e.ok, forse == nil { forse = (c, s) }
        }
        if let f = forse { return await finisci(cosa, f.0, f.1, parti, sog) }
        return nil
    }
    private func finisci(_ cosa: String, _ c: Candidata, _ s: Scontorno, _ parti: [String], _ sog: Soggetto) async -> SoggettoCreato {
        let p = await trovaParti(cosa, s, parti)
        return Self.soggetto(cosa, s, parti: p, credito: c.credito, altre: [sog.nome])
    }
    private func trovaParti(_ cosa: String, _ s: Scontorno, _ parti: [String]) async -> [(nome: String, box: [Double])] {
        guard let r = try? await guarda([s.daGuardare], Self.domandaParti(cosa, Array(parti.prefix(4))), 200) else { return [] }
        let p = Array(Self.leggiParti(r, cosa: cosa, griglia: s.griglia).prefix(4))
        // un riquadro sbagliato direbbe "addome" indicando una zampa: ogni pezzo si riguarda da solo, e chi non passa resta senza nome
        var pezzi: [Data] = []
        for x in p { if let d = await ritaglia(s.daGuardare, x.box) { pezzi.append(d) } }
        guard !p.isEmpty, pezzi.count == p.count, let c = try? await guarda(pezzi, Self.domandaPezzi(cosa, p.map(\.nome)), 40) else { return [] }
        let buoni = Self.leggiPezzi(c, p.count)
        await log("\(cosa): " + p.indices.map { "\(p[$0].nome) \(buoni.contains($0) ? "si" : "no")" }.joined(separator: ", "))
        return buoni.sorted().map { p[$0] }
    }
    /// La foto della persona: vale la sua parola che e' quella cosa.
    func propria(_ cosa: String, _ d: Data, parti: [String] = []) async -> SoggettoCreato? {
        guard let s = await scontorna(d), Self.voto(s, propria: true) != nil else { return nil }
        return Self.soggetto(cosa, s, parti: await trovaParti(cosa, s, parti), credito: nil, altre: [])
    }
}
