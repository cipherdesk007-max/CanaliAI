import Foundation

/// Un oggetto trovato o fatto dalla AI per una parola di uno schema: uno dei pronti (`simile`), un modello 3D libero (Modello3D.swift), o una foto libera ritagliata. Uno solo dei tre. Viaggia dentro la scena: telefono e Mac disegnano la stessa cosa.
struct OggettoCreato: Codable, Hashable, Sendable {
    /// La parola com'e' scritta nello schema.
    var nome: String
    var simile: String? = nil, modello: Modello3D? = nil, foto: SoggettoCreato.Foto? = nil
    /// Da dove viene: quello che la persona boccia non torna.
    var provenienza: String { simile.map { "pronto:" + $0 } ?? modello?.credito.pagina ?? foto?.credito?.pagina ?? "" }
    /// Trovato apposta, non uno dei pronti.
    var nuovo: Bool { simile == nil }
    static let maxFoto = 5, maxModelli = 8
    /// Come guastiSchema e guastiCreati della pagina.
    static func guasti(_ O: [OggettoCreato]?, pronti: Set<String>? = nil) -> [String] {
        guard let O else { return [] }
        guard O.count <= SchemaVideo.massimo else { return ["numero di oggetti"] }
        var e: [String] = []
        if Set(O.map(\.nome)).count != O.count { e.append("oggetti con lo stesso nome") }
        if O.filter({ $0.foto != nil }).count > maxFoto { e.append("troppe foto") }
        if O.filter({ $0.modello != nil }).count > maxModelli { e.append("troppi modelli") }
        for o in O {
            let modi = [o.simile != nil, o.modello != nil, o.foto != nil].filter { $0 }.count
            if modi != 1 || o.nome.isEmpty || o.nome.count > SchemaVideo.lettere || o.nome.rangeOfCharacter(from: CharacterSet(charactersIn: "<>{}")) != nil { e.append("oggetto \(o.nome.prefix(24))") }
            if let s = o.simile, s.range(of: "^[a-z][a-z0-9_]{0,39}$", options: .regularExpression) == nil || pronti.map({ !$0.contains(s) }) == true { e.append("oggetto \(o.nome): \(s.prefix(40)) non c'e'") }
            if let m = o.modello { e += m.guasti.map { "oggetto \(o.nome): \($0)" } }
            if let f = o.foto, !f.immagine.hasPrefix("data:image/jpeg;base64,") || !(f.maschera.hasPrefix("data:image/jpeg;base64,") || f.maschera.hasPrefix("data:image/png;base64,")) || f.immagine.utf8.count > 3_200_000 || f.maschera.utf8.count > 800_000 || f.credito == nil && f.propria != true && f.generata != true { e.append("oggetto \(o.nome): foto non valida") }
        }
        return e
    }
}

/// Quali parole hanno gia' un oggetto. Le liste sono quelle di cs-parole.js, scritte in catalogo.json: qui la stessa lettura, e una prova confronta le due.
struct ParoleOggetti: Codable, Sendable {
    struct Senso: Codable, Sendable { var re: String?, campo: String?, oggetto: String? }
    struct Coppia: Codable, Sendable { var re: String, oggetto: String }
    /// Due parole insieme con un senso preciso, e le parole che da sole dicono poco ("suite di cifratura"). nil = catalogo di prima.
    var coppie: [Coppia]? = nil, vuote: [String]? = nil
    var parole: [String: String], dubbie: [String: [Senso]], campi: [String: [String]], nazioni: [String], cambia: String
    /// oggetto -> che cos'e', in due parole: l'elenco chiuso da cui sceglie il modello.
    var dice: [String: String]

    static func piega(_ s: String) -> String { s.replacingOccurrences(of: "’", with: "'").folding(options: [.diacriticInsensitive], locale: Locale(identifier: "it_IT")).lowercased() }
    func quale(_ nome: String, fra nomi: [String]) -> String? {
        func c(_ re: String, _ s: String, maiuscole: Bool = false) -> Bool { s.range(of: re, options: maiuscole ? [.regularExpression] : [.regularExpression, .caseInsensitive]) != nil }
        let f = Self.piega(nome).trimmingCharacters(in: .whitespaces), w = f.split(omittingEmptySubsequences: true) { $0 == " " || $0 == "'" }.map(String.init)
        guard let t = w.first, !c(cambia, f) else { return nil }
        if f.hasPrefix("banca dati") { return "database" }
        if w.count > 1, ["i", "gli", "le", "lo", "la", "il", "l", "un", "una", "si", "ci", "non", "sono", "e", "ha", "hanno"].contains(w[1]) { return nil }
        if let k = coppie?.first(where: { c($0.re, f, maiuscole: true) }) { return k.oggetto }
        if vuote?.contains(t) == true, let r = f.range(of: "^\\S+ (?:\\S+ )?(?:(?:di|del|dello|della|dei|degli|delle) |dell'|d')(?=.)", options: .regularExpression), let o = quale(String(f[r.upperBound...]), fra: nomi) { return o }
        if let D = dubbie[t] {
            let tutte = Set(nomi.flatMap { Self.piega($0).split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.map(String.init) })
            for d in D {
                let testo = d.re.map { c($0, $0.hasPrefix("^C") ? nome : f, maiuscole: true) } ?? true
                let campo = d.campo.map { k in (campi[k] ?? []).contains { tutte.contains($0) && !w.contains($0) } } ?? true
                if testo, campo { return d.oggetto }
            }
            return nil
        }
        if w.count == 1, nazioni.contains(t) { return "bandiera" }
        return parole[t]
    }
}

/// Chi trova gli oggetti che mancano a uno schema. In ordine: gia' approvato un'altra volta, uno dei pronti che e' la stessa cosa (per un'idea: che la fa capire), un modello 3D libero, una foto libera. Modelli e foto si usano solo se chi guarda, senza sapere che cosa sono, dice proprio quel nome. Se niente va bene resta il blocco con la scritta: il video non si ferma mai per questo.
struct Attrezzista: Sendable {
    let parole: ParoleOggetti
    let chiedi: Giro.Chiedi
    /// Disegna gli oggetti da soli, senza scritte: un JPEG per ognuno, nil se la pagina non lo accetta.
    var disegna: @Sendable ([OggettoCreato]) async -> [Data?] = { $0.map { _ in nil } }
    /// Il modello che guarda. Errore = qui non si puo' guardare: allora niente di nuovo si usa.
    var guarda: @Sendable (_ jpeg: [Data], _ prompt: String, _ tetto: Int) async throws -> String = { _, _, _ in throw ErroreGiro.nonRiuscito("niente occhio") }
    var archivio: Archivio3D? = nil
    var scarica: @Sendable (URL) async -> Data? = { _ in nil }
    /// Autore e licenza di un modello, letti adesso dalla sua scheda.
    var credito: @Sendable (Archivio3D.Voce) async -> SoggettoCreato.Credito? = { _ in nil }
    var foto: @Sendable (_ cosa: String, _ scartate: Set<String>) async -> SoggettoCreato.Foto? = { _, _ in nil }
    var libreria: LibreriaOggetti? = nil
    var log: @Sendable (String) async -> Void = { _ in }
    var adesso: @Sendable () -> Date = { Date() }

    /// Quanti se ne cercano per un video, quanti modelli si guardano per volta e quante volte, e i secondi dopo i quali non se ne cominciano altri.
    static let massimo = 4, perGiro = 3, giri = 2, tempo = 300.0

    struct Esito: Sendable {
        var oggetti: [OggettoCreato] = []
        /// parola -> come e' andata: per la scheda e per i conti.
        var vie: [String: String] = [:]
    }

    /// Un nome che puo' avere una figura: non un verbo coniugato, non un numero, non una frase.
    static func nominabile(_ n: String) -> Bool {
        let w = Scultura.piatto(n).split(separator: " ").map(String.init)
        guard let t = w.first, (1...4).contains(w.count), t.count > 2, !n.contains(where: \.isNumber), !n.contains("?") else { return false }
        return w.count == 1 || !["i", "gli", "le", "lo", "la", "il", "l", "un", "una", "si", "ci", "non", "sono", "e", "ha", "hanno"].contains(w[1])
    }
    /// Le parole dello schema senza oggetto, dalla piu' usata.
    func mancanti(_ passi: [SchemaVideo.Passo], gia: Set<String> = []) -> [String] {
        // la porta di "fa" e' un verbo ("chiede"), non una cosa
        let tutti = passi.flatMap { p in p.azione == .fa ? [p.cosa, p.da, p.a].compactMap { $0 } + (p.voci ?? []) : p.nomi }, nomi = passi.flatMap(\.nomi)
        var n: [String: Int] = [:], ordine: [String] = []
        for x in tutti where !gia.contains(x) && Self.nominabile(x) && parole.quale(x, fra: nomi) == nil { if n[x] == nil { ordine.append(x) }; n[x, default: 0] += 1 }
        return ordine.enumerated().sorted { (n[$0.element]!, -$0.offset) > (n[$1.element]!, -$1.offset) }.map(\.element)
    }

    // MARK: domande

    static let sistemaNumero = "Rispondi solo con un numero."
    static func corpoPrompt(_ c: String, _ d: String) -> String {
        "Un video risponde a: \"\(d)\".\nIn questo video, che cos'e' \"\(c)\"?\n1. qualcosa che si vede, anche solo al microscopio, e si puo' disegnare: un oggetto, una macchina, un foglio, un cibo, una pianta, un animale, un edificio, una parte del corpo, una cellula o una molecola, una persona che fa un mestiere\n2. una persona famosa\n3. una marca o un prodotto di una marca precisa\n4. un personaggio inventato (film, fumetti, giochi)\n5. qualcosa che non si vede: un'idea, un sentimento, una regola, un'azione, una quantita'"
    }
    /// Una persona che fa un mestiere puo' essere solo l'omino gia' pronto: non si cerca, non si disegna e non se ne prende una foto (vale come per le figure).
    static func gentePrompt(_ c: String) -> String { "\"\(c)\": e' il nome di una persona, di un mestiere o di chi fa qualcosa?" }
    func similePrompt(_ c: String, _ d: String, _ L: [String]) -> String {
        "Ho queste figure gia' disegnate:\n" + L.enumerated().map { "\($0 + 1) = \(parole.dice[$1] ?? $1)" }.joined(separator: "\n") + "\n\nIn un video su \"\(d)\" devo far vedere: \(c).\nC'e' una figura che e' proprio quella cosa, o quasi uguale? Scrivi il suo numero. Se e' solo un argomento vicino, o non c'e', scrivi 0."
    }
    /// Un'idea non ha una forma sua, ma spesso una figura la dice subito a tutti: il cervello per la memoria, la catena per un legame.
    func simboloPrompt(_ c: String, _ d: String, _ L: [String]) -> String {
        "Ho queste figure gia' disegnate:\n" + L.enumerated().map { "\($0 + 1) = \(parole.dice[$1] ?? $1)" }.joined(separator: "\n") + "\n\nIn un video su \"\(d)\" devo far capire questa idea: \(c).\nQuale figura la fa capire subito, anche senza parole? Scrivi il suo numero. Se nessuna la fa capire, scrivi 0."
    }
    static func confermaSimbolo(_ c: String, _ y: String) -> String { "In un video, accanto alla parola \"\(c)\", si vede: \(y).\n1 = va bene, la figura c'entra con la parola\n2 = no, confonde" }
    static func confermaPrompt(_ c: String, _ y: String) -> String { "Si vede il disegno di: \(y).\nChi lo guarda dice che e': \(c)?\n1 = si', e' la stessa cosa\n2 = no, e' un'altra cosa" }
    static func inglesePrompt(_ c: String, _ d: String) -> String { "In un video su \"\(d)\" si vede questo oggetto: \(c). Come si chiama quell'oggetto in inglese? Solo il nome." }
    static func numeri(_ r: String) -> [Int] { r.split { !$0.isNumber }.compactMap { Int($0) } }
    // MARK: il lavoro

    /// Uno dei pronti che e' la stessa cosa, o nil. Due domande: la seconda, al contrario, ferma le scelte per argomento.
    /// `idea`: non si cerca la stessa cosa ma una figura che la faccia capire.
    func simile(_ c: String, _ d: String, idea: Bool = false) async throws -> String? {
        let L = parole.dice.keys.sorted()
        guard let n = Self.numeri(try await chiedi("Attrezzista", Self.sistemaNumero, idea ? simboloPrompt(c, d, L) : similePrompt(c, d, L), .init(tetto: 5, temperatura: 0))).first, L.indices.contains(n - 1) else { return nil }
        let si = Self.numeri(try await chiedi("Attrezzista", Self.sistemaNumero, (idea ? Self.confermaSimbolo : Self.confermaPrompt)(c, parole.dice[L[n - 1]] ?? L[n - 1]), .init(tetto: 4, temperatura: 0))).first == 1
        await log("\(c): \(si ? "uso" : "scarto") \(L[n - 1]), gia' pronto")
        return si ? L[n - 1] : nil
    }

    struct Cantiere: Sendable { var nome: String, inglese = "", nomi: [String] = [], voci: [Archivio3D.Voce] = [], scartate: Set<String> = [], trovato: OggettoCreato? = nil }

    /// Alla cieca, prima in inglese e poi in italiano: vale se una delle due volte dice proprio quel nome. nil = non si puo' guardare.
    func riconosce(_ j: Data, _ nome: String, _ inglesi: [String]) async -> (ok: Bool, visto: String)? {
        guard let e = try? await guarda([j], FotoCreata.domandaCiecaInglese, 12) else { return nil }
        if inglesi.contains(where: { !$0.isEmpty && FotoCreata.inglese(e, $0) }) { return (true, e) }
        guard let i = try? await guarda([j], FotoCreata.domandaCieca, 12) else { return (false, e) }
        let v = FotoCreata.riconosciuto(i, parole: SoggettoCreato.parole(nome))
        return (v.ok, v.ok ? v.nome : e)
    }

    /// Un giro di modelli per tutte le parole insieme: prima si scarica e si disegna, poi si guarda (modello e 3D mai insieme in memoria). false = non si puo' guardare.
    private func giroModelli(_ C: inout [Cantiere], _ giro: Int) async -> Bool {
        guard let a = archivio else { return true }
        var dove: [(Int, Archivio3D.Voce)] = [], O: [OggettoCreato] = []
        for i in C.indices where C[i].trovato == nil {
            for v in C[i].voci.dropFirst(giro * Self.perGiro).prefix(Self.perGiro) {
                if Task.isCancelled { return false }
                guard let d = await scarica(v.file) else { await log("\(C[i].nome): un modello non si scarica"); continue }
                do { O.append(.init(nome: C[i].nome, modello: try Tornio.fai(d, credito: Archivio3D.daLeggere(v), inglese: String((a.nome(C[i].inglese) ?? C[i].inglese).prefix(80))))); dove.append((i, v)) } catch { await log("\(C[i].nome): modello scartato, \(error)") }
            }
        }
        guard !O.isEmpty else { return true }
        let F = await disegna(O)
        for (n, (i, v)) in dove.enumerated() where C[i].trovato == nil {
            if Task.isCancelled { return false }
            guard F.indices.contains(n), let f = F[n] else { continue }
            guard let r = await riconosce(f, C[i].nome, C[i].nomi) else { return false }
            await log("\(C[i].nome), modello \(v.codice.prefix(6)): alla cieca ci vede \"\(r.visto)\"")
            guard r.ok else { continue }
            guard let k = await credito(v) else { await log("\(C[i].nome): autore o licenza non chiari, non lo uso"); continue }
            C[i].trovato = O[n]; C[i].trovato?.modello?.credito = k
        }
        return true
    }

    /// `rifai`: una parola che la persona ha rimandato indietro: si saltano la libreria, i pronti e tutto quello che ha bocciato.
    func trova(_ nomi: [String], domanda d: String, rifai: Bool = false) async throws -> Esito {
        var out = Esito(), C: [Cantiere] = []
        /// La stessa figura per due parole diverse non fa capire niente: la seconda resta una scritta.
        func usato(_ s: String) -> Bool { out.oggetti.contains { $0.simile == s } }
        let fine = adesso().addingTimeInterval(Self.tempo)
        for c in nomi {
            try Task.checkCancellation()
            let no = libreria?.bocciati(c) ?? []
            if !rifai, var o = libreria?.cerca(c) { o.nome = c; out.oggetti.append(o); out.vie[c] = "libreria"; await log("\(c): l'hai gia' approvato"); continue }
            guard adesso() < fine else { out.vie[c] = "blocco: tempo finito"; continue }
            let g = Self.numeri(try await chiedi("Attrezzista", Self.sistemaNumero, Self.corpoPrompt(c, d), .init(tetto: 4, temperatura: 0))).first
            // senza una risposta chiara si prova come una cosa: chi guarda alla cieca ferma comunque quello che non torna
            guard ![2, 3, 4].contains(g) else { out.vie[c] = "blocco: non si puo' fare"; await log("\(c): e' una persona, una marca o un personaggio, resta la scritta"); continue }
            if g == 5 {
                if let s = try await simile(c, d, idea: true), !no.contains("pronto:" + s), !usato(s) { out.oggetti.append(.init(nome: c, simile: s)); out.vie[c] = "pronto: \(s)"; continue }
                out.vie[c] = "blocco: e' un'idea"; await log("\(c): non ha una forma e nessuna figura la fa capire, resta la scritta"); continue
            }
            if !rifai, let s = try await simile(c, d), !no.contains("pronto:" + s), !usato(s) { out.oggetti.append(.init(nome: c, simile: s)); out.vie[c] = "pronto: \(s)"; continue }
            if Scultura.piatto(try await chiedi("Attrezzista", "Rispondi solo SI o NO.", Self.gentePrompt(c), .init(tetto: 3, temperatura: 0))).hasPrefix("si") { out.vie[c] = "blocco: e' una persona"; await log("\(c): e' una persona, non la disegno: resta la scritta"); continue }
            guard C.count < Self.massimo else { out.vie[c] = "blocco: troppi oggetti nuovi"; continue }
            let e = Scultura.piatto(String(try await chiedi("Attrezzista", "Rispondi solo con la traduzione.", Self.inglesePrompt(c, d), .init(tetto: 10, temperatura: 0)).prefix(50))).split(separator: " ").filter { !["the", "a", "an"].contains($0) }.joined(separator: " ")
            let v = (archivio?.cerca(e) ?? []).filter { !no.contains($0.pagina) }
            await log("\(c): in inglese \(e), modelli liberi \(v.count)")
            C.append(.init(nome: c, inglese: e, nomi: [e, archivio?.nome(e) ?? ""] + (archivio?.altri(e) ?? []), voci: v, scartate: no))
        }
        var occhio = true
        for giro in 0..<Self.giri where occhio && adesso() < fine { occhio = await giroModelli(&C, giro) }
        for k in C {
            if let o = k.trovato { out.oggetti.append(o); out.vie[k.nome] = "modello"; continue }
            guard occhio, !Task.isCancelled, adesso() < fine else { out.vie[k.nome] = occhio ? "blocco: tempo finito" : "blocco: non ho potuto guardare"; continue }
            if let f = await foto(k.nome, k.scartate) { out.oggetti.append(.init(nome: k.nome, foto: f)); out.vie[k.nome] = "foto" } else { out.vie[k.nome] = "blocco: niente che si riconosca" }
        }
        try Task.checkCancellation()
        return out
    }
}

/// Gli oggetti approvati dalla persona: la volta dopo, e negli altri canali, sono gia' pronti. Quelli bocciati si ricordano, e non tornano.
struct LibreriaOggetti: Sendable {
    let cartella: URL
    var tetto = 200
    private func file(_ n: String) -> URL { cartella.appendingPathComponent(Scultura.id(n) + ".json") }
    /// Il nome intero, singolare o plurale: "camera da letto" non e' "camera d'aria".
    func cerca(_ nome: String) -> OggettoCreato? {
        let w = Scultura.piatto(nome).split(separator: " ")
        guard !w.isEmpty else { return nil }
        return tutti.first { o in let v = Scultura.piatto(o.nome).split(separator: " "); return v.count == w.count && v.dropFirst() == w.dropFirst() && (v[0] == w[0] || Creatore.stessa(String(v[0]), String(w[0]))) }
    }
    var tutti: [OggettoCreato] { ((try? FileManager.default.contentsOfDirectory(atPath: cartella.path)) ?? []).filter { $0.hasSuffix(".json") && $0 != Self.lista }.sorted().compactMap { try? JSONDecoder().decode(OggettoCreato.self, from: Data(contentsOf: cartella.appendingPathComponent($0))) }.filter { OggettoCreato.guasti([$0]).isEmpty } }
    func salva(_ o: OggettoCreato) throws {
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        try Scena.scrittore.encode(o).write(to: file(o.nome), options: .atomic)
        let f = ((try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).filter { $0.lastPathComponent != Self.lista }.sorted { a, b in func d(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }; return d(a) > d(b) }
        for x in f.dropFirst(tetto) { try? FileManager.default.removeItem(at: x) }
    }
    /// parola -> da dove venivano quelli bocciati.
    static let lista = "0-bocciati.json"
    private var tuttiBocciati: [String: [String]] { (try? JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: cartella.appendingPathComponent(Self.lista)))) ?? [:] }
    func bocciati(_ nome: String) -> Set<String> { Set(tuttiBocciati[Scultura.id(nome)] ?? []) }
    func boccia(_ o: OggettoCreato) {
        togli(o.nome)
        guard !o.provenienza.isEmpty else { return }
        var b = tuttiBocciati; b[Scultura.id(o.nome)] = Array(((b[Scultura.id(o.nome)] ?? []).filter { $0 != o.provenienza } + [o.provenienza]).suffix(40))
        try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        try? Scena.scrittore.encode(b).write(to: cartella.appendingPathComponent(Self.lista), options: .atomic)
    }
    func togli(_ nome: String) { if let o = cerca(nome) { try? FileManager.default.removeItem(at: file(o.nome)) } }
}

extension SchemaVideo {
    /// Modelli e foto liberi fra gli oggetti si citano, come sempre.
    var crediti: [CreditoPezzo]? {
        let c = (oggetti ?? []).compactMap { $0.modello?.credito ?? $0.foto?.credito }.map { CreditoPezzo(id: $0.id, titolo: $0.titolo, autore: $0.autore, licenza: $0.licenza, archivio: $0.archivio, pagina: $0.pagina, eventi: []) }
        return c.isEmpty ? nil : c
    }
}

extension Giro.Lavoro {
    var passiSchema: [SchemaVideo.Passo] { creati?[SoggettoCreato.chiaveSchema]?.schema?.passi ?? [] }
    /// Quelli fatti apposta, da far vedere sulla scheda.
    var oggettiFatti: [OggettoCreato] { creati?[SoggettoCreato.chiaveSchema]?.schema?.oggetti ?? [] }
    /// Mette gli oggetti nella scena e nel lavoro: frasi, passi e viste restano quelli. false = il controllo non li accetta, e non cambia niente.
    mutating func monta(_ nuovi: [OggettoCreato], vie: [String: String], togli: Set<String> = []) -> Bool {
        let k = SoggettoCreato.chiaveSchema
        guard var c = creati?[k], var v = c.schema, var s = scena, s.creati?[k] != nil else { return false }
        let nomi = Set(nuovi.map(\.nome)).union(togli)
        var tutti = (v.oggetti ?? []).filter { !nomi.contains($0.nome) } + nuovi, vie = vie
        // la scena resta leggera: quelli di troppo restano una scritta
        for (troppi, tetto) in [(tutti.filter { $0.foto != nil }, OggettoCreato.maxFoto), (tutti.filter { $0.modello != nil }, OggettoCreato.maxModelli)] { for o in troppi.dropFirst(tetto) { tutti.removeAll { $0.nome == o.nome }; vie[o.nome] = "blocco: troppi oggetti nuovi" } }
        v.oggetti = tutti.isEmpty ? nil : tutti; c.schema = v
        guard SoggettoCreato.guasti([k: c]).isEmpty else { return false }
        s.creati?[k] = c; creati?[k] = c; scena = s
        oggetti = (oggetti ?? [:]).merging(vie) { $1 }
        return true
    }
}
