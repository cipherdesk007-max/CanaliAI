import Foundation

/// Le correzioni dopo che la scena c'e': quelle della persona sulla scheda ("cambia questa") e quelle dei conti. Un campo per volta,
/// e la scena nuova vale solo se passa lo stesso controllo di prima.
extension Compilatore {
    /// Che cosa puo' succedere a questa parte e alle altre dello stesso soggetto, per la scelta sulla scheda.
    struct Scelta: Hashable, Identifiable { var parte: String, evento: String, dice: String; var id: String { parte + "|" + evento } }

    static func nome(evento e: String) -> String { e.replacingOccurrences(of: "_", with: " ") }
    static func nome(piano p: String) -> String { ["macro": "primissimo piano", "medio": "da vicino", "intero": "tutto l'oggetto", "sezione": "visto dentro", "esploso": "pezzi separati", "panorama": "da lontano"][p] ?? p }

    func scelte(_ s: Scena, _ id: String) -> [Scelta] {
        guard let m = s.immagini.first(where: { $0.id == id }) else { return [] }
        let n = String(m.parte.prefix { $0 != "." })
        // un passo di schema viene dalle parole della sua frase: quelli delle altre frasi qui direbbero un'altra cosa
        guard let sog = s.soggetti[n], sog.costruttore != SoggettoCreato.chiaveSchema else { return [] }
        return catalogo.parti(sog).flatMap { p -> [Scelta] in
            guard let q = catalogo.parte(sog, p) else { return [] }
            return q.eventi.keys.sorted().filter { "\(n).\(p)|\($0)" != m.parte + "|" + m.evento }.map { Scelta(parte: n + "." + p, evento: $0, dice: "\(p.replacingOccurrences(of: ".", with: " ")): \(Self.nome(evento: $0))") }
        }
    }
    func piani(_ s: Scena, _ id: String) -> [String] {
        guard let m = s.immagini.first(where: { $0.id == id }), let sog = s.soggetti[String(m.parte.prefix { $0 != "." })] else { return [] }
        return catalogo.costruttori[sog.costruttore]?.piani ?? []
    }

    /// Cambia un'immagine e ricontrolla tutto. Errore = la scena di prima resta com'era.
    func cambia(_ s: Scena, _ id: String, _ fai: (inout Scena.Immagine) -> Void) -> Result<Scena, Problema> {
        var x = s
        for a in x.atti.indices { for f in x.atti[a].frasi.indices { for i in x.atti[a].frasi[f].immagini.indices where x.atti[a].frasi[f].immagini[i].id == id { fai(&x.atti[a].frasi[f].immagini[i]) } } }
        return verificata(x)
    }
    func cambia(_ s: Scena, _ id: String, scelta c: Scelta) -> Result<Scena, Problema> {
        cambia(s, id) { m in
            let n = String(c.parte.prefix { $0 != "." }), r = String(c.parte.dropFirst(n.count + 1))
            let dice = s.soggetti[n].flatMap { catalogo.parte($0, r) }.map { chiama($0, r) } ?? r
            m.parte = c.parte; m.evento = c.evento; m.argomenti = obbligatori(s, c); m.etichette = []; m.misura = nil
            m.prima = String("\(dice), prima".prefix(80)); m.dopo = String("\(dice): \(Self.nome(evento: c.evento))".prefix(80))
        }
    }
    /// Gli argomenti che servono per forza: si prende il primo ammesso (per un "su" la prima parte ammessa), e la scheda lo fa vedere.
    private func obbligatori(_ s: Scena, _ c: Scelta) -> [String: Valore] {
        let n = String(c.parte.prefix { $0 != "." })
        guard let sog = s.soggetti[n], let P = catalogo.parte(sog, String(c.parte.dropFirst(n.count + 1)))?.eventi[c.evento] else { return [:] }
        var out: [String: Valore] = [:]
        for (k, p) in P where p.obbligatorio {
            switch p.tipo {
            case "scelta": out[k] = p.valori?.first.map { .testo($0) }
            case "si_no": out[k] = .siNo(true)
            case "numero": out[k] = .numero(p.max ?? 1)
            case "parte": out[k] = catalogo.parti(sog).last { x in (p.fra ?? []).contains { Catalogo.combacia(x, $0) } && n + "." + x != c.parte }.map { .testo($0) }
            default: break
            }
        }
        return out
    }

    /// La persona riscrive una frase. Le cifre devono venire da una scheda; le immagini restano agganciate a una parola che c'e' ancora.
    func cambia(_ s: Scena, frase id: String, testo: String, schede: [SchedaFatto], verifica: (String) -> String? = { _ in nil }) -> Result<(Scena, [String]), Problema> {
        guard ScriptParser.words(testo).count >= 2 else { return .failure(.init("La frase e' vuota.")) }
        let f = frase(testo, s.frasi.first { $0.id == id }?.fatti ?? [], id, schede)
        if let p = f.problema { return .failure(.init("Questa frase non va: \(p).")) }
        if let p = verifica(f.frase.testo) { return .failure(.init("Questa frase non va: \(p).")) }
        var x = s, note: [String] = []
        for a in x.atti.indices { for i in x.atti[a].frasi.indices where x.atti[a].frasi[i].id == id {
            let vecchie = ControlloScena.taglia(x.atti[a].frasi[i].testo).map(ControlloScena.norma), nuove = ControlloScena.taglia(f.frase.testo)
            x.atti[a].frasi[i].testo = f.frase.testo; x.atti[a].frasi[i].detto = f.frase.detto; x.atti[a].frasi[i].fatti = Array(f.frase.fatti.filter { k in schede.contains { $0.id == k && $0.valore != nil } }.prefix(4)); x.atti[a].frasi[i].sottotitoli = []
            defer { x.atti[a].frasi[i].sottotitoli = RigheSchermo.fai(x.atti[a].frasi[i]) }
            for k in x.atti[a].frasi[i].immagini.indices {
                let m = x.atti[a].frasi[i].immagini[k], n = nuove.map(ControlloScena.norma)
                x.atti[a].frasi[i].immagini[k].volta = 1
                x.atti[a].frasi[i].immagini[k].etichette.removeAll { e in e.fatto.map { !f.frase.fatti.contains($0) } ?? false }
                if n.contains(ControlloScena.norma(m.parola)) { continue }
                let dove = Double(vecchie.firstIndex(of: ControlloScena.norma(m.parola)) ?? 0) / Double(max(1, vecchie.count))
                let tua = nuove[min(nuove.count - 1, Int(dove * Double(nuove.count)))].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»")), p = ParolaForte.buona(tua) ? tua : ParolaForte.scegli(f.frase.testo) ?? tua
                x.atti[a].frasi[i].immagini[k].parola = p
                note.append("\(x.nome(m.id)) ora parte su \"\(p)\".")
            }
        } }
        // una cifra nuova porta con se' la sua scheda
        for k in x.frasi.first(where: { $0.id == id })?.fatti ?? [] {
            guard let n = schede.first(where: { $0.id == k })?.perLaScena else { continue }
            if let i = x.fatti.firstIndex(where: { $0.id == k }) { x.fatti[i] = n } else { x.fatti.append(n) }
        }
        return verificata(x).map { ($0, note) }
    }

    /// Rimette i tagli (dipendono da parte e piano dell'immagine prima) e ricontrolla.
    func verificata(_ s: Scena) -> Result<Scena, Problema> {
        var x = s
        x.catalogo = catalogo.impronta
        x.domanda = Self.lunga(x.domanda, "Video su: "); x.risposta = Self.lunga(x.risposta, "Risposta: ")
        for a in x.atti.indices { for f in x.atti[a].frasi.indices { for i in x.atti[a].frasi[f].immagini.indices {
            let m = x.atti[a].frasi[f].immagini[i], p = i > 0 ? x.atti[a].frasi[f].immagini[i - 1] : nil
            x.atti[a].frasi[f].immagini[i].taglio = p == nil ? "frase" : p!.parte == m.parte && p!.vista.piano == m.vista.piano ? "no" : "parola"
            x.atti[a].frasi[f].immagini[i].taglioParola = nil
        } } }
        if let e = controllo.controlla(x).first(where: \.blocca) { return .failure(.init("Non si puo': " + (e.messaggio.isEmpty ? e.codice : e.messaggio) + ".")) }
        if let e = controllo.forma(x) { return .failure(.init("Non si puo': \(e.messaggio).")) }
        return .success(x)
    }
    /// "La Luna" e' una domanda buona ma per la pagina e' troppo corta (almeno 8 lettere). Non si vede e non si sente: e' solo scritta nel file.
    static func lunga(_ t: String, _ capo: String) -> String { t.unicodeScalars.count < 8 ? capo + t : t }
}

// MARK: - Riparatore

extension Giro {
    /// Quello che i conti dicono si aggiusta da solo quando basta il codice: soggetto piccolo -> un piano piu' stretto, scritte che si coprono -> via l'etichetta.
    /// `giro`: 0, 1... per provare un piano diverso ogni volta. nil = qui serve il modello.
    static func ripara(_ s: Scena, _ e: ErroreScena, _ comp: Compilatore, giro: Int) -> Scena? {
        guard let m = s.immagini.first(where: { $0.id == e.dove }) else {
            guard ["testi_sovrapposti", "testo_fuori"].contains(e.codice) else { return nil }
            var x = s       // le scritte non dicono di quale immagine sono: via le etichette, la frase dice gia' il numero
            for a in x.atti.indices { for f in x.atti[a].frasi.indices { for i in x.atti[a].frasi[f].immagini.indices { x.atti[a].frasi[f].immagini[i].etichette = [] } } }
            return x == s ? nil : try? comp.verificata(x).get()
        }
        switch e.codice {
        case "copertura_bassa", "immagine_nera":
            let stretti = ["macro", "sezione", "medio", "esploso", "intero", "panorama"].filter { comp.piani(s, m.id).contains($0) && $0 != m.vista.piano }
            guard giro < stretti.count else { return nil }
            return try? comp.cambia(s, m.id) { $0.vista.piano = stretti[giro] }.get()
        case "righello_sbagliato": return try? comp.cambia(s, m.id) { $0.misura = nil }.get()
        default: return nil
        }
    }

    /// L'ultima strada: la stessa figura, guardata e basta. Un evento che i conti non vedono succedere non deve fermare il video.
    static func semplice(_ s: Scena, _ id: String, _ comp: Compilatore, giro: Int) -> Scena? {
        guard let f = s.frasi.first(where: { $0.immagini.contains { $0.id == id } }), let m = f.immagini.first(where: { $0.id == id }) else { return nil }
        // di un cartello che non si muove resta la cosa che la sua parola dice, se e' gia' nel video
        let cartello: Bool = SchemaVideo.suo(m.parte), detta: String = ScriptParser.words(m.parola).first.map { ScriptParser.fold($0) } ?? ""
        let cosa: String? = !cartello || detta.isEmpty ? nil : s.soggetti.keys.sorted().first { n -> Bool in
            guard n != SchemaVideo.nome, let c = s.soggetti[n].flatMap({ comp.catalogo.costruttori[$0.costruttore] }) else { return false }
            return c.parole.contains { Catalogo.nomina(ScriptParser.fold($0), detta) }
        }
        let nome = cosa ?? String(m.parte.prefix { $0 != "." }), q = s.soggetti[nome].flatMap { comp.catalogo.parte($0, "insieme") }
        let prove: [(String, String, String)] = [("avvicina", "medio", "entra"), ("sorvola", "intero", "scorre"), ("avvicina", "intero", "entra"), ("allontana", "medio", "esce")]
        if q != nil {
            let piani: [String] = s.soggetti[nome].flatMap { comp.catalogo.costruttori[$0.costruttore]?.piani } ?? []
            for k in prove.indices {
                let (e, piano, mossa) = prove[(k + giro) % prove.count]
                guard q?.eventi[e] != nil, piani.contains(piano) else { continue }
                if case .success(let x) = comp.cambia(s, id, { $0.parte = nome + ".insieme"; $0.evento = e; $0.argomenti = [:]; $0.insieme = []; $0.etichette = []; $0.misura = nil; $0.vista.piano = piano; $0.vista.mossa = mossa
                    if cosa != nil, let q { $0.prima = String("\(q.dice), prima".prefix(80)); $0.dopo = String("\(q.dice), guardato".prefix(80)) } }), x != s { return x }
            }
        }
        // la frase ha un'altra immagine: basta quella
        guard f.immagini.count > 1 else { return nil }
        var x = s
        for a in x.atti.indices { for i in x.atti[a].frasi.indices where x.atti[a].frasi[i].id == f.id { x.atti[a].frasi[i].immagini.removeAll { $0.id == id } } }
        return try? comp.verificata(x).get()
    }

    static let riparatoreSystem = """
    Correggi le immagini di un video 3D gia' scritto. Per ogni immagine scrivi una riga sola, col suo numero davanti:
    I3) parola | nome.parte | evento argomento=valore | prima: ... | dopo: ... | piano
    Usa solo parti, eventi e piani dell'elenco. La parola e' una della frase. Cambia il meno possibile. Niente altro testo.
    """
    /// Un'immagine rifatta dal modello: per un difetto dei conti o per una richiesta scritta dalla persona. Le sbagliate restano com'erano.
    func ridisegna(_ l: Lavoro, _ s: Scena, _ richieste: [(id: String, perche: String)]) async throws -> (Scena, [String: String]) {
        let comp = Compilatore(catalogo, controllo: controllo)
        var out = s, no: [String: String] = [:], restano = richieste
        for _ in 0..<2 where !restano.isEmpty {
            let t = restano.compactMap { r -> String? in
                guard let f = out.frasi.first(where: { $0.immagini.contains { $0.id == r.id } }), let m = f.immagini.first(where: { $0.id == r.id }) else { return nil }
                return "Frase: \(f.testo)\n\(m.id)) \(Self.riga(m))\n   da correggere: \(no[m.id] ?? r.perche)"
            }
            let raw = try await chiedi("Riparatore", Self.riparatoreSystem, elenco(out.soggetti.filter { $0.key != SchemaVideo.nome }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }) + "\n\n" + t.joined(separator: "\n\n"), .init(tetto: TettoGiro.righe, temperatura: 0.3))
            for r in LettoreFatti.righe(raw) {
                guard let k = r.range(of: #"^I\d{1,2}\s*[).:|]\s*"#, options: .regularExpression), let q = restano.first(where: { $0.id == r[k].filter { $0.isLetter || $0.isNumber } }) else { continue }
                guard let riga = RigaCopione.leggi(String(r[k.upperBound...])), case .immagine(let m) = riga.tipo, !SchemaVideo.suo(m.parte), let f = out.frasi.first(where: { $0.immagini.contains { $0.id == q.id } }) else { no[q.id] = "riga scritta male; serve: \(RigaCopione.formaImmagine)"; continue }
                let v = f.immagini.first { $0.id == q.id }!
                switch comp.sostituisci(out, q.id, m, frase: f, schede: l.schede ?? []) {
                case .failure(let p): no[q.id] = p.testo
                case .success(let x):
                    if x.immagini.first(where: { $0.id == q.id }) == v { no[q.id] = "e' uguale a prima" } else { out = x; no[q.id] = nil; restano.removeAll { $0.id == q.id } }
                }
            }
            for r in restano where no[r.id] == nil { no[r.id] = r.perche }
        }
        return (out, no.filter { k, _ in restano.contains { $0.id == k } })
    }
    static func riga(_ m: Scena.Immagine) -> String {
        let a = m.argomenti.sorted { $0.key < $1.key }.map { k, v in " \(k)=" + { switch v { case .numero(let n): NumeriIt.corto(n); case .siNo(let b): b ? "si" : "no"; case .testo(let t): t; case .fatto(let f): f } }() }.joined()
        return "\(m.parola) | \(m.parte) | \(m.evento)\(a) | prima: \(m.prima) | dopo: \(m.dopo) | \(m.vista.piano)"
    }

    /// L'occhio dice solo che cosa vede, senza sapere il titolo. Informa la persona, non boccia (P8 non fatta).
    static let occhioPrompt = "Elenca le 3 cose che vedi in questa immagine, una per riga, poche parole. Niente altro."
    static func visto(_ raw: String) -> [String] {
        Array(LettoreFatti.righe(raw).map { $0.replacingOccurrences(of: #"^\d\s*[).:-]?\s*"#, with: "", options: .regularExpression) }.filter { $0.count > 2 }.prefix(3))
    }
}

extension Compilatore {
    fileprivate func sostituisci(_ s: Scena, _ id: String, _ m: RigaCopione.Immagine, frase f: Scena.Frase, schede: [SchedaFatto]) -> Result<Scena, Problema> {
        let v = f.immagini.first { $0.id == id }!
        var note: [String] = []
        var n = immagine(m, id: id, frase: f, prima: nil, principale: String(v.parte.prefix { $0 != "." }), soggetti: s.soggetti, schede: schede, note: &note)
        n.vista.ambiente = catalogo.ambienti(s.soggetti[String(n.parte.prefix { $0 != "." })] ?? .init(costruttore: "", parametri: [:])).contains(v.vista.ambiente) ? v.vista.ambiente : n.vista.ambiente
        return cambia(s, id) { $0 = n }
    }
}
