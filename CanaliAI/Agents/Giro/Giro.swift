import Foundation

/// Perche' uno Short non si puo' fare: sempre in parole semplici, mai un ripiego a caso.
enum ErroreGiro: LocalizedError, Hashable {
    case nonSo(String), senzaFatti(String), nonRiuscito(String)
    /// La porta sulle domande non trova conferma: decide la persona, che legge la frase trovata.
    case nonConferma(NonConferma)
    var errorDescription: String? { switch self { case .nonSo(let s), .senzaFatti(let s), .nonRiuscito(let s): s; case .nonConferma(let n): n.testo } }
}
struct NonConferma: Hashable, Sendable {
    var domanda: String, affermazione: String, frase: String?, sito: String?
    var testo: String {
        "Nelle fonti non trovo conferma che \(affermazione). " + (frase.map { "La frase piu' vicina che ho letto e': \"\($0)\"" } ?? "Nessuna frase che ho letto ne parla.")
    }
    static let avviso = "Posso sbagliarmi io. Se vai avanti lo stesso scrivo il video, ma quello lo pubblichi solo tu: il pilota automatico non lo tocca."
}

/// I tetti in token dei passi che non scrivono il testo: servono a non scaldare il telefono con risposte che non finiscono. Gli altri stanno in MetodoFrasi.
enum TettoGiro { static let righe = 400, occhio = 120 }

/// Il giro che scrive uno Short: fonti -> porta -> Spiegatore -> Autore -> Controllore -> immagini. Prima le frasi, ognuna col numero della frase della fonte;
/// poi, a testo controllato, atti e immagini li mette il codice (PROGETTO 3.1 bis).
struct Giro: Sendable {
    typealias Chiedi = @Sendable (_ agente: String, _ system: String, _ prompt: String, _ come: ParametriAI) async throws -> String
    let catalogo: Catalogo, controllo: ControlloScena
    let chiedi: Chiedi
    var log: @Sendable (_ agente: String, _ testo: String) async -> Void = { _, _ in }
    /// Quali di queste parole non esistono in italiano. Sul telefono risponde il correttore di iOS; dove non c'e' nessuna e' ignota.
    var ignote: @Sendable ([String]) async -> Set<String> = { _ in [] }
    /// Le regole e le lezioni del canale, gia' scritte in righe ("" = nessuna).
    var regole = ""
    /// Quello che chi ha chiesto il video vuole vedere ("Fai vedere le casse che si riempiono"). Vuoto = niente di particolare.
    var vedere: [String] = []
    /// In coda alle domande sulle figure: aiuta a scegliere, non aggiunge possibilita'.
    var daVedere: String { vedere.isEmpty ? "" : "\nChi ha chiesto il video ha scritto: \(vedere.joined(separator: ". "))." }
    /// Lavora il pilota automatico: un video che si spiega gia' da solo non prende passi di schema, se no aspetterebbe il "Va bene" di una persona.
    var daSolo = false
    /// Sotto questi secondi l'Autore riprova una volta con altre cose della fonte. Se non ce ne sono il video resta corto: meglio che allungato.
    var secondi = 30.0
    /// Il massimo scritto in una regola del canale; se no solo il tetto di sicurezza: uno Short finisce quando ha finito di spiegare.
    var massimo = 96.0
    /// Le regole che il codice sa controllare: i difetti da dire all'Autore, le frasi da togliere, gli aggiusti da fare senza chiedere. Le collega AppStore+Giro.
    var guai: @Sendable ([String]) -> [String] = { _ in [] }
    var vietata: @Sendable (String) -> Bool = { _ in false }
    var aggiusta: @Sendable (String) -> String = { $0 }
    /// Domande corte dette dopo la risposta ("E tu, lo sapevi?"): le mette il codice, a testo controllato.
    var chiusure: [String] = []
    var figure = FigureVolute()
    /// Le ricette e gli esempi fatti bene (RicetteVideo.swift). Vuoto = i video restano come li fa il compilatore.
    var ricettario = RicettarioVideo()

    /// Quello che resta sul disco: ogni passo finito non si rifa'.
    struct Lavoro: Codable, Sendable {
        var id: String, seme: Int, domanda: String
        var fonti: [Fonte] = [], schede: [SchedaFatto]? = nil, spiegazione: Spiegazione? = nil
        var scena: Scena? = nil, note: [String] = []
        /// Frase -> schede che la reggono; frase -> che cosa non torna. `dubbi` nil = controllo non ancora fatto.
        var citate: [String: [String]]? = nil, dubbi: [String: String]? = nil
        /// 2 = prima le frasi, poi le immagini. nil = cominciato col giro di prima.
        var metodo: Int? = 2
        /// Hai letto "non trovo conferma" e hai scelto di andare avanti lo stesso: per questo video niente pilota automatico.
        var forzata: Bool? = nil
        /// I titoli delle voci che l'AI ha scelto per questa domanda (FontiScelte): non sono "un'altra cosa" solo perche' si chiamano in un altro modo.
        var accettati: [String]? = nil
        /// Il testo l'hai scritto tu: le parole non si toccano e i fatti non li ha controllati nessuno. Niente pilota automatico.
        var tuo: Bool? = nil
        var portaPassata: Bool? = nil, catena: String? = nil, frasi: [FraseDetta]? = nil, controllate: Bool? = nil
        /// Le frasi per cui il catalogo non ha un soggetto adatto: resta l'immagine di prima.
        var senzaImmagine: [String]? = nil
        /// Frase -> perche' la sua immagine e' semplice. C'e' solo se nell'insieme il video non fa vedere abbastanza la cosa mentre succede: allora il pilota automatico non pubblica.
        var immaginiSemplici: [String: String]? = nil
        /// I soggetti creati apposta per questo video. `creatiVisti` = la persona li ha guardati e ha detto che vanno bene: prima il pilota automatico non pubblica.
        var creati: [String: SoggettoCreato]? = nil, creatiVisti: Bool? = nil
        /// La domanda chiede un procedimento o un'idea senza forma: le immagini sono schemi (SchemaGiro.swift), non soggetti.
        var schema: Bool? = nil
        /// Parola dello schema -> come e' andata la ricerca del suo oggetto (Attrezzista.swift). Le parole che ci sono non si riprovano da sole.
        var oggetti: [String: String]? = nil
        /// Soggetti del catalogo che la domanda tira dentro solo per il nome (Misto.swift): in questo video non esistono.
        var esclusi: [String]? = nil
        /// Le foto gia' viste e scartate con "Rifallo" (pagina dell'archivio).
        var scartate: [String]? = nil
        /// Le frasi riscritte dalla persona sulla scheda: "Rifallo meglio" non le tocca. `passo` = quanto deve andare svelta la voce (nil = normale).
        var mie: [String]? = nil, passo: Double? = nil
        /// L'esempio indicato dalla persona: "fanne uno come quello del finestrino".
        var esempio: String? = nil
        /// Dove succede ogni atto, coi fondali disegnati (Fondali.swift). Fa fede questo: la scena ne porta una copia.
        var posti: PostiVideo? = nil
        /// Le scene scritte dalla persona, e che cosa e' venuto diverso da come le ha scritte (RegiaScritta.swift).
        var regia: RegiaScritta? = nil
        /// I disegni che mancano e perche' (DisegnoSaltato.swift): la scheda lo dice e li fa rifare.
        var saltati: [DisegnoSaltato]? = nil
        /// Soggetto scolpito -> che cosa ci vede l'AI che guarda le immagini, senza sapere che cosa doveva essere. "si" in testa = lo riconosce.
        var creatiGuardati: [String: String]? = nil
        /// La figura dove si vede intero, per farla guardare.
        func figura(di chiave: String) -> String? {
            guard let s = scena else { return nil }
            let suoi = s.immagini.filter { s.soggetti[String($0.parte.prefix { $0 != "." })]?.costruttore == chiave }, interi = suoi.filter { $0.parte.hasSuffix(".insieme") }
            return (interi.first { $0.vista.piano == "intero" } ?? interi.first ?? suoi.first)?.id
        }
        /// Quelli che si vedono nel video.
        var creatiUsati: [SoggettoCreato] { let u = Set(scena?.soggetti.values.map(\.costruttore) ?? []); return (creati ?? [:]).filter { u.contains($0.key) }.sorted { $0.key < $1.key }.map(\.value) }
        /// Ogni frase con un fatto poggia su una frase della fonte ed e' passata al controllo.
        var fattiProvati: Bool {
            guard forzata != true, tuo != true, let s = scena, let c = citate, let d = dubbi, d.isEmpty, !s.frasi.isEmpty else { return false }
            return s.frasi.allSatisfy { Giro.dice($0.testo).isEmpty || !(c[$0.id] ?? []).isEmpty }
        }
        init(id: String, seme: Int, domanda: String, fonti: [Fonte]) { self.id = id; self.seme = seme; self.domanda = domanda; self.fonti = fonti }
    }
    struct Fonte: Codable, Hashable, Sendable {
        var titolo: String, testo: String, url: String
        /// "en" = la frase e' in inglese: le parole non si possono confrontare con l'italiano, si controlla in un altro modo (Prove.swift). nil = italiano.
        var lingua: String? = nil
        var fatto: Grounding.Fact { .init(title: titolo, text: testo, article: 0, index: 0, url: url) }
    }

    /// Dalla domanda alla scena, ripartendo dal primo passo che manca. `salva` si chiama a ogni passo finito.
    func scrivi(_ inizio: Lavoro, salva: @Sendable (Lavoro) async throws -> Void) async throws -> Lavoro {
        var l = inizio
        if l.scena != nil && l.dubbi != nil { return l }
        // lasciato a meta' dal giro di prima: domanda e fonti valgono, il testo si riscrive col metodo di adesso
        if l.metodo != 2 { l = Lavoro(id: inizio.id, seme: inizio.seme, domanda: inizio.domanda, fonti: inizio.fonti); l.schema = inizio.schema; l.esempio = inizio.esempio; l.esclusi = inizio.esclusi; l.creati = inizio.creati }
        if let e = l.esclusi, e.contains(where: { catalogo.costruttori[$0] != nil }) { return try await con(catalogo.senza(e)).scrivi(l, salva: salva) }
        if l.schema != true { try soggetto(l) }
        try await testo(&l, salva: salva)
        try await immagini(&l)
        await conRicetta(&l)
        try await salva(l)
        return l
    }
    /// La meta' che scrive: dalle fonti alle frasi controllate, senza immagini.
    func testo(_ l: inout Lavoro, salva: @Sendable (Lavoro) async throws -> Void) async throws {
        if l.schede == nil {
            l.fonti = Array(l.fonti.prefix(MetodoFrasi.frasiScelte))
            guard l.fonti.count >= 3 else { throw ErroreGiro.senzaFatti(l.fonti.isEmpty ? "Non ho trovato fonti su questa domanda: senza fatti veri il video non si fa." : "Nelle fonti ho trovato solo \(l.fonti.count) frasi su \"\(l.domanda)\": ne servono almeno 3 per spiegarlo senza inventare.") }
            l.schede = l.fonti.enumerated().map { k, f in var s = LettoreFatti.aParole("S\(k + 1)", f.fatto); s.fonte = k; s.lingua = f.lingua; s.sito = f.url.replacingOccurrences(of: "http://", with: "https://"); return s }
        }
        if l.portaPassata != true, l.forzata != true, case .nonConferma(let a, let f, let u) = try await Porta.controlla(l.domanda, l.fonti.map(\.fatto), chiedi: chiedi) {
            throw ErroreGiro.nonConferma(.init(domanda: l.domanda, affermazione: a, frase: f, sito: u))
        }
        l.portaPassata = true
        if l.catena == nil { try await spiegatore(&l); try await salva(l) }
        if l.frasi == nil { try await autore(&l); try await salva(l) }
        if l.controllate != true { try await controllore(&l); chiudi(&l); l.controllate = true; try await salva(l) }
    }

    // MARK: soggetto

    /// Prima di accendere il modello: se ne' la domanda ne' le voci lette parlano di qualcosa che sappiamo mostrare, ci si ferma qui.
    func soggetto(_ l: Lavoro) throws {
        let suoi = chiesti(l), c = suoi.isEmpty ? catalogo.scelti(Set(l.fonti.map(\.titolo)).joined(separator: " ")) : suoi
        if c.isEmpty { throw ErroreGiro.nonSo(catalogo.nonSo(cosa(l))) }
        // lo sappiamo solo guardare da vicino: si scrive lo stesso, e la scheda dira' quali immagini sono semplici
    }
    /// Il soggetto lo dice la domanda. In un testo scritto da te la prima frase puo' non nominarlo: allora valgono quelli detti in almeno due frasi, non uno nominato di passaggio.
    func chiesti(_ l: Lavoro) -> [String] {
        let a = catalogo.scelti(l.domanda)
        guard a.isEmpty else { return a }
        guard l.tuo == true else { return protagonisti((l.frasi ?? []).map(\.testo)) }
        let f = (l.frasi ?? []).map(\.testo), dette = f.map { Set(catalogo.adatti($0)) }
        return catalogo.scelti(f.joined(separator: " ")).filter { n in dette.filter { $0.contains(n) }.count >= 2 }
    }
    private func cosa(_ l: Lavoro) -> String {
        guard l.tuo == true else { return cosa(l.domanda) }
        let f = (l.frasi ?? []).map { Grounding.keywords($0.testo) }, tutte = f.joined().reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        func volte(_ k: String) -> Int { f.filter { $0.contains(k) }.count }
        // quella detta in piu' frasi; a pari merito la prima
        return tutte.enumerated().max { volte($0.element) != volte($1.element) ? volte($0.element) < volte($1.element) : $0.offset > $1.offset }?.element ?? cosa(l.domanda)
    }
    /// "Come si forma la grandine?": la cosa e' la grandine, non "forma".
    func cosa(_ domanda: String) -> String {
        if let n = Creatore.nominata(domanda) { return n }
        let k = Grounding.keywords(domanda)
        return k.first { $0.range(of: #"^(?:form|funzion|nasc|esist|succed|avvien|divent)"#, options: .regularExpression) == nil } ?? k.first ?? domanda
    }

    // MARK: Spiegatore e Autore

    private func spiegatore(_ l: inout Lavoro) async throws {
        let raw = try await chiedi("Spiegatore", MetodoFrasi.spiegatoreSystem, MetodoFrasi.spiega(l.domanda, l.fonti.map(\.testo), vedere: vedere), MetodoFrasi.spiegatore)
        let s = Spiegazione.leggi(raw, fonti: l.fonti.count)
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, s.risposta.count >= 8 || s.anelli.count >= 2 else { throw ErroreGiro.nonRiuscito("Non sono riuscito a costruire una spiegazione con i fatti trovati. Riprova, o fai una domanda piu' precisa.") }
        l.catena = raw.trimmingCharacters(in: .whitespacesAndNewlines); l.spiegazione = s
        await log("Spiegatore", raw)
    }

    /// Le frasi, e un solo secondo tentativo se i controlli trovano difetti. Si tiene quello che ne ha meno, senza le frasi sbagliate: mai riempito.
    private func autore(_ l: inout Lavoro) async throws {
        let fonti = l.fonti.map(\.testo), perIlCodice = l.fonti.map { $0.lingua == "en" ? Inglese.numeri($0.testo) : $0.testo }, domanda = l.domanda, risposta = l.spiegazione?.risposta ?? ""
        func leggi(_ raw: String, _ l: Lavoro) async -> (righe: [Frasi.Riga], difetti: Frasi.Difetti) {
            let F = Frasi.leggi(raw, fonti: fonti.count), a = Frasi.difetti(F, domanda: domanda, fonti: perIlCodice)
            let b = Frasi.difettiInPiu(F, domanda: domanda, risposta: risposta, ignote: await sconosciute(F.map(\.testo), l), secondi: secondi)
            let c = Frasi.mancano(F, l.spiegazione).map { "la spiegazione non e' finita, manca questo passo: \"\($0.testo)\"" }
            let righe = F.map(\.testo), dura = TempiScena.stima(righe)
            // solo se un massimo l'ha detto una regola: e la fine non si taglia mai, si dicono le stesse cose in meno frasi
            let d = massimo < 90 && dura > massimo ? ["troppo lungo: circa \(Int(dura)) secondi, al massimo \(Int(massimo)). Di' le stesse cose in \(max(6, Int(Double(F.count) * massimo / dura))) frasi, unendo i passi vicini: l'ultima da' ancora la risposta"] : []
            return (F, (c + a.detti + b.detti + d + guai(righe), a.cattive.union(b.cattive)))
        }
        let raw = try await chiedi("Autore", MetodoFrasi.autoreSystem, MetodoFrasi.racconta(domanda, fonti, catena: l.catena ?? "", regole: regole), MetodoFrasi.autore)
        var tentativi = [await leggi(raw, l)]
        await log("Autore", raw)
        if !tentativi[0].difetti.detti.isEmpty {
            await log("Autore", "da rifare: " + tentativi[0].difetti.detti.joined(separator: "; "))
            let due = try await chiedi("Autore", MetodoFrasi.autoreSystem, MetodoFrasi.racconta(domanda, fonti, catena: l.catena ?? "", difetti: tentativi[0].difetti.detti, prima: raw, regole: regole), MetodoFrasi.autore)
            tentativi.append(await leggi(due, l))
            await log("Autore", due)
            if let d = tentativi.last?.difetti.detti, !d.isEmpty { await log("Autore", "restano: " + d.joined(separator: "; ")) }
        }
        guard let scelte = Frasi.scelta(tentativi) else { throw ErroreGiro.nonRiuscito("Ho scritto il testo due volte, ma le frasi che stanno davvero nelle fonti sono meno di quattro: non riempio con cose inventate. Prova una domanda un po' diversa.") }
        let (F, aggiunte) = Frasi.finita(scelte, l.spiegazione, domanda: domanda, fonti: perIlCodice, secondi: massimo)
        for a in aggiunte { await log("Autore", "mancava un passo della spiegazione, lo metto: \(a)") }
        // quello che una regola vieta non si dice nemmeno al secondo tentativo: una frase alla volta, dal fondo, finche' il resto spiega ancora e dura abbastanza
        var permesse = F
        for k in F.indices.reversed() where vietata(F[k].testo) {
            var x = permesse
            x.remove(at: k)
            if k < x.count { x[k].testo = Frasi.sciolta(x[k].testo) }
            if x.count >= 4, TempiScena.stima(x.map(\.testo)) >= ControlloScena.durate.lowerBound + 2 { permesse = x }
        }
        if permesse.count < F.count { await log("Regole", "tolte \(F.count - permesse.count) frasi che una tua regola non vuole") }
        if permesse.contains(where: { vietata($0.testo) }) { await log("Regole", "una tua regola non vuole alcune frasi, ma senza il video sarebbe troppo corto o non si capirebbe: le lascio e lo dico") }
        l.frasi = permesse.map { .init(testo: aggiusta($0.testo), citate: $0.fonti.map { "S\($0)" }) }
    }

    /// Dopo la risposta, mai al suo posto. Un testo scritto da te non si tocca.
    private func chiudi(_ l: inout Lavoro) {
        guard l.tuo != true, let F = l.frasi else { return }
        for c in chiusure where (l.frasi?.count ?? 0) < ControlloScena.frasi && !F.contains(where: { $0.testo == c }) { l.frasi?.append(.init(testo: c, citate: [])) }
    }

    // MARK: elenco

    /// L'elenco che il Riparatore delle immagini puo' usare: le parti coi nomi interi, da copiare. Gli argomenti che si possono saltare non si dicono.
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
}
