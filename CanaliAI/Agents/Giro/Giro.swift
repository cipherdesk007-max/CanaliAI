import Foundation

/// Perche' uno Short non si puo' fare: sempre in parole semplici, mai un ripiego a caso.
enum ErroreGiro: LocalizedError, Hashable {
    case nonSo(String), senzaFatti(String), nonRiuscito(String)
    var errorDescription: String? { switch self { case .nonSo(let s), .senzaFatti(let s), .nonRiuscito(let s): s } }
}

/// I tetti in token di ogni passo: servono a non scaldare il telefono con risposte che non finiscono.
enum TettoGiro { static let notaio = 700, spiegatore = 260, autore = 1100, righe = 400, controllore = 420, occhio = 120 }

/// Il giro che scrive uno Short: fonti -> Notaio -> Spiegatore -> Autore -> compilatore. Al modello solo testo a righe; fra un passo e l'altro decide il codice.
struct Giro: Sendable {
    typealias Chiedi = @Sendable (_ agente: String, _ system: String, _ prompt: String, _ tetto: Int) async throws -> String
    let catalogo: Catalogo, controllo: ControlloScena
    let chiedi: Chiedi
    var log: @Sendable (_ agente: String, _ testo: String) async -> Void = { _, _ in }
    /// Le regole e le lezioni del canale, gia' scritte in righe ("" = nessuna).
    var regole = ""

    /// Quello che resta sul disco: ogni passo finito non si rifa'.
    struct Lavoro: Codable, Sendable {
        var id: String, seme: Int, domanda: String
        var fonti: [Fonte] = [], schede: [SchedaFatto]? = nil, premessa: String? = nil, spiegazione: Spiegazione? = nil
        var copione: String? = nil, scena: Scena? = nil, note: [String] = []
        /// Frase -> schede che la reggono; frase -> che cosa non torna. `dubbi` nil = controllo non ancora fatto.
        var citate: [String: [String]]? = nil, dubbi: [String: String]? = nil
        /// Ogni frase con un fatto poggia su una scheda ed e' passata al controllo: solo cosi' il pilota automatico puo' pubblicare.
        var tutteProvate: Bool {
            guard let s = scena, let c = citate, let d = dubbi, d.isEmpty, !s.frasi.isEmpty else { return false }
            return s.frasi.allSatisfy { Giro.dice($0.testo).isEmpty || !(c[$0.id] ?? []).isEmpty }
        }
        init(id: String, seme: Int, domanda: String, fonti: [Fonte]) { self.id = id; self.seme = seme; self.domanda = domanda; self.fonti = fonti }
    }
    struct Fonte: Codable, Hashable, Sendable {
        var titolo: String, testo: String, url: String
        var fatto: Grounding.Fact { .init(title: titolo, text: testo, article: 0, index: 0, url: url) }
    }

    /// Dalla domanda alla scena, ripartendo dal primo passo che manca. `salva` si chiama a ogni passo finito.
    func scrivi(_ inizio: Lavoro, salva: @Sendable (Lavoro) async throws -> Void) async throws -> Lavoro {
        var l = inizio
        if l.scena != nil && l.dubbi != nil { return l }
        try soggetto(l)
        if l.schede == nil { try await notaio(&l); try await salva(l) }
        if l.spiegazione == nil { try await spiegatore(&l); try await salva(l) }
        if l.scena == nil { try await autore(&l, salva: salva); try await salva(l) }
        try await controllore(&l)
        try await salva(l)
        return l
    }

    // MARK: soggetto

    /// Prima di accendere il modello: se ne' la domanda ne' le voci lette parlano di qualcosa che sappiamo mostrare, ci si ferma qui.
    func soggetto(_ l: Lavoro) throws {
        guard catalogo.adatti(l.domanda).isEmpty, catalogo.adatti(Set(l.fonti.map(\.titolo)).joined(separator: " ")).isEmpty else { return }
        throw ErroreGiro.nonSo(catalogo.nonSo(cosa(l.domanda)))
    }
    private func cosa(_ domanda: String) -> String { Grounding.keywords(domanda).first ?? domanda }

    // MARK: Notaio

    static let notaioSystem = """
    Sei il notaio di un video che spiega. Leggi frasi numerate prese dalle fonti e ne ricavi schede dei fatti. Scrivi solo righe, niente altro testo.
    Una scheda per riga, campi divisi da |
    S1 | di che cosa parla | quale proprieta' | valore | unita' | condizione | [numero della frase]
    - Una scheda per ogni numero utile: valore e unita' copiati uguali dalla frase. Un numero solo per scheda.
    - Un fatto senza numero (a che cosa serve un pezzo, che cosa causa che cosa): al posto di valore e unita' metti -
    - Per un conto fra due schede sopra: = rapporto S3 S2, oppure = differenza S3 S2.
    - Da 4 a 8 schede, solo quelle che servono a rispondere alla domanda. Non aggiungere niente che non sia nelle frasi.
    Ultima riga: P | si | [numero] se una frase conferma quello che la domanda da' per vero, oppure P | no | [numero] se una frase lo smentisce, oppure P | non si dice.
    Esempio di forma:
    S1 | aria nel doppio vetro | spessore | 16 | mm | finestre di casa | [2]
    S2 | aria ferma | rallenta il calore | - | - | - | [3]
    P | si | [3]
    """
    private func notaio(_ l: inout Lavoro) async throws {
        let fonti = l.fonti.map(\.fatto)
        guard !fonti.isEmpty else { throw ErroreGiro.senzaFatti("Non ho trovato fonti su questa domanda: senza fatti veri il video non si fa.") }
        let testo = "Domanda: \(l.domanda)\nFrasi:\n" + fonti.enumerated().map { "[\($0 + 1)] \($1.text)" }.joined(separator: "\n") + "\n\nScrivi le schede."
        var buone: [SchedaFatto] = [], rotte: [RigaRotta] = [], premessa: (String, Int?)?
        func leggi(_ raw: String) {
            for r in LettoreFatti.righe(raw) {
                let c = LettoreFatti.campi(r)
                if c[0].uppercased() == "P", c.count > 1 { premessa = (ScriptParser.fold(c[1]), Int(c[c.count - 1].filter(\.isNumber))); continue }
                guard c[0].range(of: #"^[Ss]\d{1,2}$"#, options: .regularExpression) != nil else { continue }
                switch LettoreFatti.scheda(r, fonti: fonti, gia: buone) {
                case .success(let s): if !buone.contains(where: { $0.valore == s.valore && $0.unita == s.unita && $0.fonte == s.fonte && $0.proprieta == s.proprieta }) { buone.append(s) }
                case .failure(let p): if !buone.contains(where: { $0.id == c[0].uppercased() }) { rotte.append(.init(testo: r, motivo: p.testo)) }
                }
            }
        }
        leggi(try await chiedi("Notaio", Self.notaioSystem, testo, TettoGiro.notaio))
        if buone.isEmpty && rotte.isEmpty { leggi(try await chiedi("Notaio", Self.notaioSystem, testo + " Comincia subito con S1 |", TettoGiro.notaio)) }
        if !rotte.isEmpty {
            let r = rotte.prefix(6); rotte = []
            await log("Notaio", "righe da rifare: " + r.map { "\($0.testo) (\($0.motivo))" }.joined(separator: " / "))
            leggi(try await chiedi("Notaio", Self.notaioSystem, testo.replacingOccurrences(of: "\n\nScrivi le schede.", with: "") + "\n\nCorreggi solo queste righe, tenendo lo stesso nome S. Se il fatto non c'e' nelle frasi salta la riga.\n"
                + r.map { "\($0.testo)\n  errore: \($0.motivo)" }.joined(separator: "\n"), TettoGiro.righe))
            if !rotte.isEmpty { await log("Notaio", "schede scartate: " + rotte.map { "\($0.testo) (\($0.motivo))" }.joined(separator: " / ")) }
        }
        guard buone.count >= 3 else { throw ErroreGiro.senzaFatti("Nelle fonti ho trovato solo \(buone.count) fatti sicuri su \"\(l.domanda)\": ne servono almeno 3 per spiegarlo senza inventare.") }

        // porta della premessa: la domanda deve partire da una cosa vera
        let prova = premessa.flatMap { p in p.1.flatMap { fonti.indices.contains($0 - 1) ? fonti[$0 - 1] : nil } }
        let conferma = fonti.map { Grounding.support(l.domanda, $0.title + " " + $0.text) }.max() ?? 0
        if premessa?.0 == "no", let prova { l.premessa = "Attenzione: la domanda da' per vera una cosa che la fonte smentisce: \"\(prova.text)\" La risposta deve dirlo subito." }
        else if conferma < 0.5, premessa.map({ $0.0.hasPrefix("si") && prova != nil && Grounding.support(l.domanda, prova!.title + " " + prova!.text) >= Grounding.minSupport }) != true {
            throw ErroreGiro.senzaFatti("Nelle fonti non trovo conferma di quello che chiede la domanda \"\(l.domanda)\". Prova a scriverla in un altro modo.")
        }
        // due schede a parole dalla stessa frase dicono la stessa cosa: ne resta una, e c'e' posto per un altro fatto
        buone = buone.enumerated().filter { k, x in x.valore != nil || !buone[..<k].contains { $0.valore == nil && $0.citazione == x.citazione } }.map(\.element)
        // una frase della fonte che il modello ha saltato e' gia' un fatto: diventa una scheda a parole, uguale alla fonte
        for (k, f) in fonti.enumerated() where buone.count < 9 && !f.text.contains(where: \.isNumber) && !buone.contains(where: { $0.citazione == f.text }) {
            guard let id = (1...20).map({ "S\($0)" }).first(where: { i in !buone.contains { $0.id == i } }) else { break }
            var x = LettoreFatti.aParole(id, f); x.fonte = k; buone.append(x)
        }
        l.schede = buone
        await log("Notaio", "\(buone.count) schede: " + buone.map(\.riga).joined(separator: " / "))
    }

    // MARK: Spiegatore

    static let spiegatoreSystem = """
    Sei uno che spiega le cose semplici. Dalle schede dei fatti costruisci la spiegazione di un video di 40 secondi, prima di scriverne il testo. Scrivi solo righe:
    R risposta alla domanda in una frase, massimo 15 parole
    M l'oggetto vero che si vede mentre lo spieghi (uno o due nomi)
    1 prima causa | S2
    2 che cosa provoca | S1 S3
    3 che cosa succede alla fine | S4
    Regole: da 3 a 5 righe numerate, ognuna e' la conseguenza di quella prima. Dopo | metti le schede che lo dicono. Usa solo quello che c'e' nelle schede.
    Se per spiegarlo manca un fatto importante scrivi soltanto: MANCA: quale fatto
    Esempio di forma (altro argomento):
    R L'aria ferma fra i due vetri rallenta il calore.
    M finestra, vetro
    1 Il calore passa in fretta da un vetro solo | S2
    2 Fra due vetri l'aria resta ferma | S1
    3 L'aria ferma lascia passare poco calore | S3 S1
    """
    private func spiegatore(_ l: inout Lavoro) async throws {
        let schede = l.schede ?? [], nomi = catalogo.adatti(l.domanda + " " + l.fonti.map(\.titolo).joined(separator: " "))
        let vedo = nomi.compactMap { catalogo.costruttori[$0] }.map { $0.dice + ": " + $0.parti.values.map(\.dice).sorted().joined(separator: ", ") }.joined(separator: "; ")
        var base = "Domanda: \(l.domanda)\n" + (l.premessa.map { $0 + "\n" } ?? "") + "Schede:\n" + schede.map(\.perChiScrive).joined(separator: "\n")
        base += "\nIn 3D sappiamo mostrare: \(vedo)."
        func leggi(_ raw: String) -> Spiegazione.Letta { Spiegazione.leggi(raw, schede: schede) { prova($0, $1, l) } }
        var x = leggi(try await chiedi("Spiegatore", Self.spiegatoreSystem, base + "\n\nScrivi la spiegazione.", TettoGiro.spiegatore))
        for giro in 0..<2 {
            var cosa: [String] = []
            if let m = x.manca, x.spiegazione.anelli.count < 3 { throw ErroreGiro.senzaFatti("Per spiegarlo bene manca un fatto che nelle fonti non c'e': \(m)") }
            if x.spiegazione.risposta.count < 8 { cosa.append("manca la riga R con la risposta") } else if let p = problema(x.spiegazione.risposta, l, citate: nil, stretto: false) { cosa.append("riga R: \(p)") }
            if x.spiegazione.mostra.isEmpty { cosa.append("manca la riga M con l'oggetto che si vede") }
            if x.spiegazione.anelli.count < 3 { cosa.append("servono da 3 a 5 righe numerate") }
            cosa += x.rotte.map { "riga \($0.posto + 1): \($0.riga.motivo)" }
            if cosa.isEmpty { break }
            await log("Spiegatore", "da rifare: " + cosa.joined(separator: "; "))
            if giro == 1 { x = senzaRotti(x); break }
            let prima = x.spiegazione
            let righe = ["R \(prima.risposta)", "M \(prima.mostra.joined(separator: ", "))"] + prima.anelli.enumerated().map { "\($0 + 1) \($1.testo) | \($1.fatti.joined(separator: " "))" }
            let y = leggi(try await chiedi("Spiegatore", Self.spiegatoreSystem, base + "\n\nLa tua spiegazione:\n" + righe.joined(separator: "\n") + "\n\nDa correggere: " + cosa.joined(separator: "; ") + ".\nRiscrivi tutte le righe, cambiando solo quelle sbagliate.", TettoGiro.spiegatore))
            // si tiene la versione con meno guai
            if y.rotte.count <= x.rotte.count, y.spiegazione.anelli.count >= min(3, x.spiegazione.anelli.count) {
                x = y
                if x.spiegazione.risposta.isEmpty { x.spiegazione.risposta = prima.risposta }
                if x.spiegazione.mostra.isEmpty { x.spiegazione.mostra = prima.mostra }
            }
        }
        var s = x.spiegazione
        // ha nominato un'altra cosa che sappiamo mostrare ("Sole" per l'arcobaleno): resta quella della domanda, davanti
        if !s.mostra.contains(where: { catalogo.saMostrare($0, fra: nomi) }), s.mostra.contains(where: { catalogo.saMostrare($0) }), let c = catalogo.adatti(l.domanda).first.flatMap({ catalogo.costruttori[$0] }) { s.mostra.insert(c.parole.first ?? c.dice, at: 0) }
        guard s.anelli.count >= 2, s.risposta.count >= 8 else { throw ErroreGiro.nonRiuscito("Non sono riuscito a costruire una spiegazione che stia tutta nei fatti trovati. Prova con una domanda piu' precisa.") }
        if let p = problema(s.risposta, l, citate: nil, stretto: false) { throw ErroreGiro.nonRiuscito("La risposta \"\(s.risposta)\" non sta nei fatti trovati (\(p)): mi fermo qui invece di inventare.") }
        // la cosa da vedere dev'essere fra quelle che sappiamo mostrare
        if !s.mostra.contains(where: { catalogo.saMostrare($0, fra: nomi) }) { throw ErroreGiro.nonSo(catalogo.nonSo(s.mostra.first ?? cosa(l.domanda))) }
        l.spiegazione = s
        await log("Spiegatore", s.risposta + " / " + s.anelli.map(\.testo).joined(separator: " -> "))
    }
    /// Un anello senza prova si toglie, non si racconta.
    private func senzaRotti(_ x: Spiegazione.Letta) -> Spiegazione.Letta {
        let via = Set(x.rotte.map(\.posto))
        var y = x; y.rotte = []
        y.spiegazione.anelli = x.spiegazione.anelli.enumerated().filter { !via.contains($0.offset) }.map(\.element)
        return y
    }

    /// Quello che dice il testo sta nelle schede? nil = si'. NumeriIt: solo dalle schede, e della cosa giusta. Nomi: dalle fonti.
    func problema(_ testo: String, _ l: Lavoro, citate: [String]?, stretto: Bool) -> String? {
        let schede = l.schede ?? [], mie = citate.map { c in schede.filter { c.contains($0.id) } } ?? schede
        let n = Grounding.verify(testo, facts: (mie.isEmpty ? schede : mie).filter { $0.valore != nil }.map(\.fatto), topic: l.domanda).first { $0.hasPrefix("numero") }
        if let n { return n + (n.contains("altro fatto") ? "" : " che non e' in una scheda") }
        // un numero giusto ma detto di un'altra cosa: si guarda contro tutte le schede
        if let x = Grounding.verify(testo, facts: schede.filter { $0.valore != nil }.map(\.fatto), topic: l.domanda).first(where: { $0.contains("altro fatto") }) { return x }
        let tutto = (stretto ? mie : schede).map { Grounding.Fact(title: $0.titolo, text: "\($0.soggetto) \($0.proprieta) \($0.condizione). \($0.citazione)", article: 0, index: 0, url: "") }
        let extra = stretto ? "" : ([l.spiegazione?.risposta ?? ""] + (l.spiegazione?.anelli.map(\.testo) ?? [])).joined(separator: " ")
        let p = Grounding.verify(testo, facts: tutto + (extra.isEmpty ? [] : [.init(title: "", text: extra, article: 0, index: 0, url: "")]), topic: l.domanda).filter { !$0.hasPrefix("numero") }
        return p.first.map { $0.hasPrefix("nome") ? $0 + " che non e' nelle fonti" : "non lo dicono le schede" }
    }

    // MARK: Autore

    static let autoreSystem = """
    Scrivi il copione di uno Short in 3D che spiega una cosa: le frasi da dire e, sotto ogni frase, l'immagine che si vede mentre la dici.
    Tre tipi di riga. Ecco un esempio vero, di un altro argomento:
    A1 causa: il vapore resta chiuso
    F1 Perché la pentola a pressione cuoce prima?
    pentola | pentola.insieme | avvicina | prima: pentola lontana | dopo: pentola da vicino | intero
    F2 Il coperchio chiude tutto, e il vapore non esce. | S1
    coperchio | pentola.coperchio | chiude | prima: aperto | dopo: chiuso | medio
    A2 causa: la pressione sale
    F3 Dentro la pressione arriva a {S2}. | S2
    pressione | pentola.vapore | riempie | prima: poco vapore | dopo: tanto vapore | sezione
    F4 Così l'acqua bolle a una temperatura più alta. | S3
    acqua | pentola.acqua | accende | prima: acqua ferma | dopo: acqua che bolle | macro
    Regole:
    - Riga A: una causa. Riga F: la frase, poi | e la scheda che la dice. Riga immagine: parola della frase | parte | evento | prima | dopo | piano.
    - 4 atti (A1, A2, A3, A4), in tutto 9 frasi, massimo 16 parole l'una. La prima frase e' la domanda, l'ultima e' la risposta.
    - Ogni frase dice una cosa nuova, che sta in una scheda, con parole tue. Niente aggiunte, niente esempi tuoi, niente saluti.
    - Un numero si scrive col nome della sua scheda fra graffe, {S2}: diventa il valore con l'unita'. Mai altre cifre.
    - Parti, eventi e piani: solo quelli dell'elenco. L'immagine fa vedere quello che dice la frase, e cambia ogni volta.
    """
    /// L'elenco che l'Autore puo' usare: le parti coi nomi interi, da copiare. Gli argomenti che si possono saltare non si dicono.
    func elenco(_ sog: Compilatore.Soggetti) -> String {
        let camera = Set(catalogo.eventi.filter { $0.value.tipo == "camera" }.keys)
        return sog.compactMap { n, s -> String? in
            guard let c = catalogo.costruttori[s.costruttore], c.pronto else { return nil }
            var r = "\(n) = \(c.dice)", comuni: Set<String> = camera
            let parti = catalogo.parti(s)
            for p in parti { comuni.formIntersection(catalogo.parte(s, p)?.eventi.keys.map { $0 } ?? []) }
            for p in parti {
                guard let v = catalogo.parte(s, p) else { continue }
                let suoi = v.eventi.filter { !comuni.contains($0.key) }.sorted { $0.key < $1.key }.map { e, P in
                    e + P.filter { $0.value.obbligatorio }.sorted { $0.key < $1.key }.map { " \($0.key)=" + ControlloScena.ammessi($0.value, parti).replacingOccurrences(of: "uno fra ", with: "").replacingOccurrences(of: ", ", with: "/") }.joined()
                }
                r += "\n- \(n).\(p) (\(Compilatore(catalogo, controllo: controllo).chiama(v, p))): " + (suoi.isEmpty ? "solo gli eventi per tutte" : suoi.joined(separator: ", "))
            }
            r += "\neventi per tutte le parti: " + comuni.sorted().joined(separator: ", ") + "\npiani: " + c.piani.joined(separator: ", ")
            if let no = c.nonSa, !no.isEmpty { r += "\nnon si puo' mostrare: " + no.joined(separator: ", ") }
            return r
        }.joined(separator: "\n\n")
    }

    /// I costruttori per questa storia: prima quelli della cosa da vedere, massimo due: un elenco lungo confonde.
    func costruttori(_ l: Lavoro) -> [String] {
        let s = l.spiegazione
        let a = catalogo.adatti(l.domanda + " " + (s?.mostra ?? []).joined(separator: " ")), b = catalogo.adatti((s?.anelli.map(\.testo) ?? []).joined(separator: " ")) + catalogo.adatti(l.fonti.map(\.titolo).joined(separator: " "))
        return Array((a + b).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(2))
    }
    func soggetti(_ l: Lavoro) -> Compilatore.Soggetti {
        let s = l.spiegazione
        var testi: [String] = [l.domanda]
        testi += s?.mostra ?? []
        testi += s?.anelli.map(\.testo) ?? []
        testi += (l.schede ?? []).map(\.citazione)
        return Compilatore(catalogo, controllo: controllo).predefiniti(costruttori(l), testo: testi.joined(separator: " "))
    }
    func richiestaAutore(_ l: Lavoro) -> String {
        let s = l.spiegazione, schede = l.schede ?? []
        var righe: [String] = ["Domanda: \(l.domanda)", "Risposta: \(s?.risposta ?? "")", "Spiegazione:"]
        for (i, a) in (s?.anelli ?? []).enumerated() { righe.append("\(i + 1) \(a.testo) | \(a.fatti.joined(separator: " "))") }
        if s?.anelli.isEmpty ?? true { righe.append("") }
        righe.append("Schede:")
        righe.append(schede.map(\.perChiScrive).joined(separator: "\n"))
        righe += ["", "ELENCO DI QUELLO CHE SI PUO' MOSTRARE", elenco(soggetti(l)) + regole]
        return righe.joined(separator: "\n")
    }

    private func autore(_ l: inout Lavoro, salva: @Sendable (Lavoro) async throws -> Void) async throws {
        let comp = Compilatore(catalogo, controllo: controllo), base = richiestaAutore(l)
        let q = Compilatore.Domanda(id: l.id, seme: l.seme, domanda: l.domanda, risposta: l.spiegazione?.risposta ?? "")
        if l.copione == nil {
            var raw = try await chiedi("Autore", Self.autoreSystem, base + "\n\nScrivi il copione, dall'atto A1.", TettoGiro.autore)
            if RigaCopione.copione(raw).filter({ if case .frase = $0.tipo { true } else { false } }).count < 3, nonSo(raw) == nil {
                await log("Autore", "copione vuoto o fuori forma, richiesto da capo: " + raw.prefix(300))
                raw = try await chiedi("Autore", Self.autoreSystem, base + "\n\nScrivi il copione. La prima riga comincia con: A1 causa:", TettoGiro.autore)
            }
            if let x = nonSo(raw) { throw ErroreGiro.nonSo(catalogo.nonSo(x)) }
            l.copione = RigaCopione.copione(raw).map(\.testo).joined(separator: "\n")
            await log("Autore", raw)
            try await salva(l)
        }
        var righe = RigaCopione.raggruppa(senzaDoppie(RigaCopione.copione(l.copione ?? "")))
        let copia = l
        let sog = soggetti(l), schede = l.schede ?? []
        func compila(_ r: [RigaCopione]) -> Compilatore.Esito { comp.compila(comp.sistema(r, sog, schede: schede), q, schede: schede) { t, ids in prova(t, ids, copia) } }
        var e = compila(righe), continuato = false
        for _ in 0..<3 {
            // mancano atti o il testo e' corto: si continua da dove si e' fermato, una volta sola
            let d = e.scena.map { TempiScena.stima($0).durata } ?? 0
            if !continuato, (e.scena?.atti.count ?? 0) < 3 || d < 25 {
                continuato = true
                await log("Autore", "copione corto (\(Int(d)) secondi, \(e.scena?.atti.count ?? 0) atti): chiedo il resto")
                let n = (e.scena?.atti.count ?? 0) + 1
                let raw = try await chiedi("Autore", Self.autoreSystem, base + "\n\nHai gia' scritto:\n" + righe.map(\.testo).joined(separator: "\n") + "\n\nE' troppo corto. Scrivi solo quello che manca, da A\(n) alla risposta finale. Non ripetere le righe gia' scritte.", TettoGiro.autore / 2)
                let gia = Set(righe.map { ScriptParser.fold($0.testo) })
                righe += RigaCopione.copione(raw).filter { !gia.contains(ScriptParser.fold($0.testo)) }
                righe = RigaCopione.raggruppa(senzaDoppie(righe))
                e = compila(righe)
                continue
            }
            // tante immagini sbagliate insieme: rifarle col modello costa minuti e spesso le sbaglia ancora, le mette il codice
            if e.bloccanti.filter({ x in x.riga.map { isImmagine(righe[$0]) } ?? false }).count > 3 {
                for _ in 0..<20 {
                    var fatto = false
                    for x in e.bloccanti { if let i = x.riga, let m = conRipiego(righe, i, x.errore, e.bloccanti.count, compila, { comp.ripieghi($0, sog) }) { righe = m.righe; fatto = true; break } }
                    if !fatto { break }
                    e = compila(righe)
                }
            }
            var rotte: [Int: [String]] = [:]
            for x in e.bloccanti { if let r = x.riga { rotte[r, default: []].append(x.errore.messaggio.isEmpty ? x.errore.codice : x.errore.messaggio) } }
            if d > 50, let s = e.scena { for (i, m) in accorcia(s, righe, di: d - 48) { rotte[i, default: []].append(m) } }
            if rotte.isEmpty { break }
            let da = rotte.sorted { $0.key < $1.key }.prefix(10)
            await log("Autore", "righe da rifare: " + da.map { "\(righe[$0.key].testo) (\($0.value.joined(separator: "; ")))" }.joined(separator: " / "))
            let raw = try await chiedi("Autore", Self.autoreSystem, base + "\n\nIl copione fin qui:\n" + righe.map(\.testo).joined(separator: "\n")
                + "\n\nCorreggi solo queste righe. Riscrivi ogni riga intera, nella stessa forma, col suo numero davanti e niente altro.\n"
                + da.map { "\($0.key + 1)) \(righe[$0.key].testo)\n   errore: \($0.value.prefix(3).joined(separator: "; "))" }.joined(separator: "\n"), TettoGiro.righe)
            var nuove = righe
            for (i, r) in Self.corrette(raw, attese: da.map(\.key), righe).sorted(by: { $0.0 > $1.0 }) {
                if isImmagine(r), !isImmagine(righe[i]) { nuove.insert(r, at: i + 1) } else { nuove[i] = r }      // l'immagine che mancava sotto quella frase
            }
            // si tiene la versione nuova solo se non e' peggiore
            let f = compila(nuove)
            if nuove.map(\.testo) == righe.map(\.testo) || (f.bloccanti.count == e.bloccanti.count && Set(f.bloccanti.map(\.errore)) == Set(e.bloccanti.map(\.errore))) { break }     // non sa fare di meglio: chiude il codice
            if f.bloccanti.count <= e.bloccanti.count { righe = nuove; e = f }
        }
        // la risposta chiude il video, anche se dopo ha continuato a scrivere
        func eFrase(_ r: RigaCopione) -> String? { if case .frase(let t, _) = r.tipo { t } else { nil } }
        if let ris = l.spiegazione?.risposta, let i = righe.lastIndex(where: { eFrase($0).map { Self.uguali($0, ris) } ?? false }), i > 0, righe[(i + 1)...].contains(where: { eFrase($0) != nil }), righe[..<i].contains(where: { eFrase($0) != nil }) {
            var j = i + 1
            while j < righe.count, case .immagine = righe[j].tipo { j += 1 }
            var prova = Array(righe[..<i] + righe[j...] + righe[i..<j])
            prova = prova.enumerated().filter { k, r in !isAtto(r) || (k + 1 < prova.count && !isAtto(prova[k + 1])) }.map(\.element)
            let g = compila(prova)
            if g.bloccanti.count <= e.bloccanti.count { righe = prova; e = g }
        }
        // una domanda, ma un'altra ("Perche' le foglie sono verdi?"): vale quella che hai fatto tu
        if let i = righe.firstIndex(where: { eFrase($0) != nil }), let p = eFrase(righe[i]), p.trimmingCharacters(in: .whitespaces).hasSuffix("?"), Self.giaDetto(l.domanda, p) < 0.7, l.domanda.split(separator: " ").count <= 12,
           let r = RigaCopione.leggi("F1 " + l.domanda.trimmingCharacters(in: CharacterSet(charactersIn: " ?.")) + "?") {
            var prova = righe
            prova[i] = r
            let g = compila(prova)
            if g.bloccanti.count <= e.bloccanti.count { righe = prova; e = g }
        }
        // l'ultima frase risponde: se il modello ha chiuso con altro, la risposta controllata si aggiunge in fondo
        if let ris = l.spiegazione?.risposta, let u = righe.last(where: { eFrase($0) != nil }).flatMap(eFrase), Self.giaDetto(ris, u) < 0.5, !righe.contains(where: { eFrase($0).map { Self.uguali($0, ris) } ?? false }), let r = RigaCopione.leggi("F1 \(ris) | \(prova(ris, [], l).schede.joined(separator: " "))"), let m = comp.ripieghi(ris, sog).first(where: { m in !righe.contains { $0.testo == m.testo } }) {
            let g = compila(righe + [r, m])
            if g.bloccanti.count <= e.bloccanti.count { righe += [r, m]; e = g; await log("Autore", "aggiunta la risposta in fondo: \(ris)") }
        }
        // si comincia dalla domanda
        if let i = righe.firstIndex(where: { eFrase($0) != nil }), let p = eFrase(righe[i]), !p.contains("?"), l.domanda.split(separator: " ").count <= 12,
           let r = RigaCopione.leggi("F1 " + l.domanda.trimmingCharacters(in: CharacterSet(charactersIn: " ?.")) + "?"), let m = comp.ripieghi(l.domanda, sog).first(where: { m in !righe.contains { $0.testo == m.testo } }) {
            var prova = righe
            prova.insert(contentsOf: [r, m], at: i)
            let g = compila(prova)
            if g.bloccanti.count <= e.bloccanti.count { righe = prova; e = g }
        }
        // una frase rifatta puo' essere diventata uguale a un'altra: si toglie qui, prima di contare i secondi
        let uniche = senzaDoppie(righe)
        if uniche.count < righe.count { let g = compila(uniche); if g.scena != nil, g.bloccanti.count <= e.bloccanti.count { righe = uniche; e = g } }
        // troppo lungo: via una frase intera di mezzo, dal fondo, prima quelle la cui scheda e' gia' detta da un'altra
        while let s = e.scena, TempiScena.stima(s).durata > 48 {
            let f = righe.indices.filter { eFrase(righe[$0]) != nil }
            guard f.count > 4, f.count == s.frasi.count else { break }
            let mezzo = Array((1..<(f.count - 1)).reversed())
            let k = mezzo.first { k in let mie = e.citate[s.frasi[k].id] ?? []; return mie.isEmpty || mie.allSatisfy { x in s.frasi.contains { $0.id != s.frasi[k].id && (e.citate[$0.id] ?? []).contains(x) } } } ?? mezzo[0]
            var j = f[k] + 1
            while j < righe.count, case .immagine = righe[j].tipo { j += 1 }
            var prova = Array(righe[..<f[k]] + righe[j...])
            prova = prova.enumerated().filter { k, r in !isAtto(r) || (k + 1 < prova.count && !isAtto(prova[k + 1])) }.map(\.element)
            await log("Autore", "era lungo: tolta \(s.frasi[k].testo)")
            righe = prova; e = compila(righe)
        }
        func allunga(_ prima: [RigaCopione]) async -> [RigaCopione] {
        var righe = prima, e = compila(prima), provate: Set<String> = []
        // ancora corto: le frasi della fonte non usate si dicono cosi' come sono, prima della risposta finale. Meglio la fonte che una frase allungata
        while let s = e.scena, TempiScena.stima(s).durata < 27, let f = righe.lastIndex(where: { if case .frase = $0.tipo { true } else { false } }) {
            let usate = Set(e.citate.values.flatMap { $0 }), dette = s.frasi.map(\.testo)
            func nuova(_ t: String) -> Bool { !t.contains(where: \.isNumber) && (4...18).contains(t.split(whereSeparator: \.isWhitespace).count) && !SceltaFatti.appesa(t) && !dette.contains { Self.uguali($0, t) || Self.giaDetto(t, $0) > 0.6 } }
            // prima i passaggi della spiegazione rimasti fuori, poi le frasi della fonte: quelle che dicono il motivo davanti
            var idee = (l.spiegazione?.anelli ?? []).map { ($0.testo, $0.fatti.joined(separator: " ")) }
            // prima quelle che parlano di quello che si chiede: il "cattivo odore" non spiega perche' sudiamo
            let tema = Grounding.keywords(l.domanda) + ScriptParser.content(l.spiegazione?.risposta ?? "")
            func voto(_ t: String) -> Int { let w = ScriptParser.content(t); return min(3, tema.filter { k in w.contains { ScriptParser.sameWord(k, $0) } }.count) * 2 + (SceltaFatti.diceIlMotivo(t) ? 1 : 0) }
            // solo schede non ancora dette: mai riempire ripetendo (PROGETTO 3.1 bis, 5)
            do { idee += schede.filter { $0.valore == nil && !usate.contains($0.id) }.sorted { voto($0.citazione) > voto($1.citazione) }.map { (Self.senzaAttacco($0.citazione), $0.id) } }
            guard let x = idee.first(where: { nuova($0.0) && !provate.contains($0.0) }), let r = RigaCopione.leggi("F1 \(x.0) | \(x.1)") else { break }
            provate.insert(x.0)
            var prova = righe
            prova.insert(contentsOf: [r] + (comp.ripieghi(x.0, sog).first { m in !righe.contains { $0.testo == m.testo } }.map { [$0] } ?? []), at: f)
            let g = compila(prova)
            guard g.bloccanti.count <= e.bloccanti.count else { continue }
            righe = prova; e = g
            await log("Autore", "era corto: aggiunta \(x.0)")
        }
        return righe
        }
        righe = await allunga(righe)
        let (scena, note) = try await chiudi(&righe, compila, ripieghi: { comp.ripieghi($0, sog) }, allunga: allunga)
        l.copione = righe.map(\.testo).joined(separator: "\n")
        l.scena = scena; l.note += note; l.citate = compila(righe).citate
        for n in note { await log("Autore", n) }
    }
    /// "Inoltre, quasi tutta la luce..." -> "Quasi tutta la luce...": l'attacco lega a una frase che nel video non c'e'.
    static func senzaAttacco(_ t: String) -> String {
        guard let r = t.range(of: #"^(?:Inoltre|Infatti|Infine|Dunque|Peraltro|Oltretutto)\s*,?\s+(?=\p{L})"#, options: .regularExpression) else { return t }
        let x = t[r.upperBound...]
        return x.prefix(1).uppercased() + x.dropFirst()
    }
    /// Una frase gia' detta si toglie, con le sue immagini.
    private func senzaDoppie(_ righe: [RigaCopione]) -> [RigaCopione] {
        var dette: [String] = [], out: [RigaCopione] = [], salta = false
        let ultima = righe.lastIndex { if case .frase = $0.tipo { true } else { false } }
        for (i, r) in righe.enumerated() {
            switch r.tipo {
            case .frase(let t, _):
                // la risposta finale puo' riprendere quello che si e' detto, le altre no
                salta = dette.contains { Self.uguali($0, t) || (i != ultima && !$0.contains("?") && Self.giaDetto(t, $0) >= 0.99) }
                if !salta { dette.append(t); out.append(r) }
            case .immagine: if !salta { out.append(r) }
            default: salta = false; out.append(r)
            }
        }
        // un atto rimasto senza frasi va via
        return out.enumerated().filter { k, r in !isAtto(r) || (k + 1 < out.count && !isAtto(out[k + 1])) }.map(\.element)
    }
    private func nonSo(_ raw: String) -> String? {
        LettoreFatti.righe(raw).prefix(3).lazy.compactMap { r in r.range(of: #"^NON SO\s*[:|]\s*"#, options: [.regularExpression, .caseInsensitive]).map { String(r[$0.upperBound...]) } }.first
    }
    /// Le frasi piu' lunghe si accorciano: mai tagliate dal codice, che cambierebbe il senso.
    private func accorcia(_ s: Scena, _ righe: [RigaCopione], di sec: Double) -> [(Int, String)] {
        var resta = sec, out: [(Int, String)] = []
        let idx = righe.indices.filter { if case .frase = righe[$0].tipo { true } else { false } }
        for (i, f) in zip(idx, s.frasi).sorted(by: { $0.1.testo.count > $1.1.testo.count }) where resta > 0 { out.append((i, "il video dura troppo: stessa frase in massimo 9 parole")); resta -= max(0.5, Double(f.testo.count - 50) * 0.05) }
        return out
    }
    /// "7) riga" -> la riga 7, solo se e' dello stesso tipo. Senza numeri valgono in ordine, se sono tante quante ne avevo chieste.
    static func corrette(_ raw: String, attese: [Int], _ righe: [RigaCopione]) -> [(Int, RigaCopione)] {
        var out: [(Int, RigaCopione)] = [], sciolte: [RigaCopione] = []
        for r in LettoreFatti.righe(raw) where !r.lowercased().hasPrefix("errore") {
            if let m = r.range(of: #"^\d{1,2}\s*[).:]\s*"#, options: .regularExpression) {
                guard let n = Int(r[m].filter(\.isNumber)), attese.contains(n - 1), let x = RigaCopione.leggi(String(r[m.upperBound...])) else { continue }
                out.append((n - 1, x))
            } else if let x = RigaCopione.leggi(r) { sciolte.append(x) }
        }
        if out.isEmpty, sciolte.count == attese.count { out = Array(zip(attese, sciolte)) }
        return out.filter { i, x in
            switch (righe[i].testo.first, x.tipo) {
            case (_, .rotta): return false
            case ("A", .atto) where righe[i].testo.range(of: #"^A\d\b"#, options: .regularExpression) != nil: return true
            case ("F", .frase) where righe[i].testo.range(of: #"^F\d"#, options: .regularExpression) != nil: return true
            case (_, .immagine): return righe[i].testo.range(of: #"^A\d"#, options: .regularExpression) == nil
            default: return false
            }
        }
    }
    /// Quello che resta rotto dopo due giri: si toglie se l'atto regge lo stesso, altrimenti ci si ferma e si dice perche'.
    private func chiudi(_ righe: inout [RigaCopione], _ compila: ([RigaCopione]) -> Compilatore.Esito, ripieghi: (String) -> [RigaCopione], allunga: ([RigaCopione]) async -> [RigaCopione]) async throws -> (Scena, [String]) {
        var note: [String] = []
        for _ in 0..<40 {
            let e = compila(righe)
            guard let i = e.bloccanti.compactMap(\.riga).max() else {
                guard let s = e.scena, e.bloccanti.isEmpty else { throw ErroreGiro.nonRiuscito("Il copione non sta in piedi: " + (e.bloccanti.first?.errore.messaggio ?? "e' vuoto") + ". Riprova, o cambia un po' la domanda.") }
                let d = TempiScena.stima(s).durata
                // togliere le righe sbagliate puo' averlo accorciato: si riempie ancora con le schede non dette
                if d < 25 { let r = await allunga(righe); if r.count > righe.count { righe = r; continue } }
                guard d >= 25, d <= 52 else { throw ErroreGiro.nonRiuscito("Il copione durerebbe \(Int(d)) secondi: ne servono da 25 a 50. Riprova, o fai una domanda piu' " + (d < 25 ? "ricca." : "stretta.")) }
                return (s, note + e.note)
            }
            let perche = e.bloccanti.first { $0.riga == i }!.errore
            if perche.codice == "costruttore_ignoto" { throw ErroreGiro.nonSo(perche.messaggio) }
            if let m = conRipiego(righe, i, perche, e.bloccanti.count, compila, ripieghi) { note.append("immagine messa dal codice (\(perche.messaggio.prefix(80))): \(m.nuova)"); righe = m.righe; continue }
            var via = righe; via.remove(at: i)
            if case .frase = righe[i].tipo { while i < via.count, isImmagine(via[i]) { via.remove(at: i) } }      // via anche le sue immagini
            // un atto rimasto senza frasi va via con loro
            via = via.enumerated().filter { k, r in !isAtto(r) || (k + 1 < via.count && !isAtto(via[k + 1])) }.map(\.element)
            let dopo = compila(via)
            let nuovi = Set(dopo.bloccanti.map { $0.errore.codice }).subtracting(e.bloccanti.map { $0.errore.codice })
            // una frase in meno puo' lasciare un atto con un'immagine da rimettere: al giro dopo ci pensa il ripiego. Le righe calano sempre, quindi si finisce
            let regge = nuovi.isDisjoint(with: ["troppe_o_poche_immagini", "forma_non_valida"]) && dopo.bloccanti.count < e.bloccanti.count
                || !nuovi.contains("forma_non_valida") && dopo.bloccanti.count <= e.bloccanti.count && (dopo.scena?.frasi.count ?? 0) >= 4
            guard !isAtto(righe[i]), regge else {
                throw ErroreGiro.nonRiuscito("Non sono riuscito a sistemare questa riga del copione: \"\(righe[i].testo)\" (\(perche.messaggio)). Riprova, o cambia un po' la domanda.")
            }
            note.append("tolta perche' non andava (\(perche.messaggio)): \(righe[i].testo)")
            righe = via
        }
        throw ErroreGiro.nonRiuscito("Il copione aveva troppe righe sbagliate. Riprova.")
    }
    /// Un'immagine sbagliata o mancante: si mostra la parte di cui parla la frase.
    private func conRipiego(_ righe: [RigaCopione], _ i: Int, _ perche: ErroreScena, _ guai: Int, _ compila: ([RigaCopione]) -> Compilatore.Esito, _ ripieghi: (String) -> [RigaCopione]) -> (righe: [RigaCopione], nuova: String)? {
        let manca = perche.codice == "manca_immagine"
        guard manca || isImmagine(righe[i]), let f = righe[...i].last(where: { if case .frase = $0.tipo { true } else { false } }), case .frase(let t, _) = f.tipo else { return nil }
        // il soggetto scelto dal modello resta, se c'e' un modo di mostrarlo: era sbagliato l'evento, non la cosa
        let suo: String = if case .immagine(let m) = righe[i].tipo { String(m.parte.prefix { $0 != "." }) + "." } else { "" }
        let tutti = ripieghi(t), stessi = suo.count < 2 ? [] : tutti.filter { r in if case .immagine(let m) = r.tipo { m.parte.hasPrefix(suo) } else { false } }
        for x in (Array(stessi.prefix(6)) + tutti.prefix(14)) where !righe.contains(where: { $0.testo == x.testo }) {
            var prova = righe
            if manca { prova.insert(x, at: i + 1) } else { prova[i] = x }
            if compila(prova).bloccanti.count < guai { return (prova, x.testo) }
        }
        return nil
    }
    private func isAtto(_ r: RigaCopione) -> Bool { r.testo.range(of: #"^A\d"#, options: .regularExpression) != nil }
    private func isImmagine(_ r: RigaCopione) -> Bool { r.testo.range(of: #"^[AF]\d"#, options: .regularExpression) == nil }
}
