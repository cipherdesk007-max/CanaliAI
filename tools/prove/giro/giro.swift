import Foundation

/// Modello finto: una coda di risposte per agente; quello che gli si chiede resta scritto.
actor Finto {
    var come: [String: ParametriAI] = [:]
    var code: [String: [String]], chieste: [(String, String)] = []
    init(_ c: [String: [String]]) { code = c }
    func rispondi(_ a: String, _ p: String, _ c: ParametriAI) -> String { chieste.append((a, p)); come[a] = c; var q = code[a] ?? []
        // il Controllore, se la prova non dice altro, conferma la frase. Le domande sulle figure ("1 = ... 2 = ...") restano senza risposta
        if a == "Controllore", q.isEmpty { return p.contains("\nFonte: ") ? "SI" : "" }
        let r = q.isEmpty ? "" : q.removeFirst(); code[a] = q; return r }
    func quante(_ a: String) -> Int { chieste.filter { $0.0 == a }.count }
    func ultima(_ a: String) -> String { chieste.last { $0.0 == a }?.1 ?? "" }
}

let catena = """
RISPOSTA: Il buco tiene a riposo la lastra di mezzo, che resta di riserva.
1. Il finestrino è fatto di 3 lastre. [1]
2. Il buco nella lastra di mezzo lascia passare l'aria. [4]
3. Tutta la spinta arriva sulla lastra esterna. [5]
"""
let frasiBuone = """
Perché il finestrino dell'aereo ha un buco? | 0
Il finestrino è composto da 3 lastre, una dietro l'altra. | 1
La lastra che tocca il passeggero protegge le altre dai graffi. | 2
Il buco nella lastra di mezzo lascia passare l'aria sui due lati. | 4
Così tutta la spinta dell'aria arriva sulla lastra esterna. | 5
Dal buco esce anche l'umidità, e il vetro si appanna meno. | 6
Il buco tiene quella di mezzo di riserva, se la lastra esterna si rompe. | 5
"""
let D = "Perché il finestrino dell'aereo ha un buco?"
func giro(_ f: Finto, ignote: Set<String> = []) -> Giro { var g = Giro(catalogo: catalogo, controllo: controllo, chiedi: { a, _, p, c in await f.rispondi(a, p, c) }); g.ignote = { Set($0).intersection(ignote) }; g.daSolo = true; g.secondi = 20; return g }
/// Il Controllore vede una frase per volta: le sei dopo la domanda.
let seiVolte = Array(repeating: "Controllore", count: 6)
func lavoro(_ d: String = D, _ fonti: [Giro.Fonte] = fontiFinestrino) -> Giro.Lavoro { .init(id: "prova-1", seme: 7, domanda: d, fonti: fonti) }
let risposteBase = ["Porta": ["4", "SÌ"], "Spiegatore": [catena]]
func prova(_ c: [String: [String]], _ l: Giro.Lavoro = lavoro(), ignote: Set<String> = []) async -> (Result<Giro.Lavoro, ErroreGiro>, Finto) {
    let f = Finto(risposteBase.merging(c) { _, b in b })
    do { return (.success(try await giro(f, ignote: ignote).scrivi(l) { _ in }), f) } catch let e as ErroreGiro { return (.failure(e), f) } catch { return (.failure(.nonRiuscito("ALTRO \(error)")), f) }
}
func senza(_ r: Result<Giro.Lavoro, ErroreGiro>) -> String { if case .failure(let e) = r { return e.localizedDescription }; return "" }
func testi(_ r: Result<Giro.Lavoro, ErroreGiro>) -> [String] { (try? r.get().scena?.frasi.map(\.testo)) ?? [] }

/// Il Controllore vede una frase sola per domanda, nella forma esatta con cui e' stato misurato e addestrato.
func provaUnaPerVolta() async {
    var l = lavoro(); l.schede = fontiFinestrino.enumerated().map { LettoreFatti.aParole("S\($0 + 1)", $1.fatto) }
    let vera = "La lastra che tocca il passeggero protegge le altre dai graffi.", falsa = "Dal buco entra la pioggia e il vetro si bagna."
    let due: [(id: String, f: FraseDetta)] = [("F3", .init(testo: vera, citate: ["S2"])), ("F6", .init(testo: falsa, citate: ["S6"]))]
    let f = Finto(["Controllore": ["SI", "NO | la fonte parla di umidità, non di pioggia"]]), no = try? await giro(f).confronta(due, l), c = await f.chieste.map(\.1), come = await f.come["Controllore"]
    ok("due frasi, due domande: solo la falsa e' bocciata", no == ["F6": "la fonte parla di umidità, non di pioggia"] && c.count == 2, "\(no ?? [:]) \(c)")
    ok("la domanda ha una frase sola, con la sua fonte", c == [(vera, fontiFinestrino[1]), (falsa, fontiFinestrino[5])].map { "Domanda del video: \(D)\n\nFrase: \($0)\nFonte: (\($1.titolo)) \($1.testo)" }, "\(c)")
    ok("Controllore: risposta corta e senza fantasia", come == .init(tetto: 45, temperatura: 0))
    let g = Finto(["Controllore": ["boh", "Dipende", "SI"]]), mute = try? await giro(g).confronta(due, l), qg = await g.quante("Controllore")
    ok("illeggibile due volte: resta da guardare, e le altre si controllano lo stesso", mute == ["F3": Giro.muta] && qg == 3, "\(mute ?? [:]) \(qg)")
    let u = Finto([:]), uguale = try? await giro(u).confronta([("F2", .init(testo: fontiFinestrino[1].testo, citate: ["S2"]))], l), qu = await u.quante("Controllore")
    ok("uguale alla fonte: non si chiede", uguale == [:] && qu == 0)
    for (r, v) in [("SI", .si), ("Sì.", .si), ("F3) SI", .si), ("**SI**", .si), ("NO", .no("la fonte non dice questo")), ("NO |", .no("la fonte non dice questo")), ("F3) NO | altro", .no("altro")), ("no: altro", .no("altro")), ("NO | " + String(repeating: "a", count: 200), .no(String(repeating: "a", count: 160))),
                   ("", .muto), ("F2) F3)", .muto), ("Non lo so", .muto), ("Siccome la fonte tace", .muto), ("La frase dice\nSI", .muto)] as [(String, Giro.Verdetto)] { ok("verdetto: \(r.prefix(30))", Giro.verdetto(r) == v, "\(Giro.verdetto(r))") }
    struct Rotto: Error {}
    var h = 0; do { _ = try await Giro(catalogo: catalogo, controllo: controllo, chiedi: { _, _, _, _ in throw Rotto() }).confronta(due, l) } catch is Rotto { h = 1 } catch {}
    ok("Controllore: un errore del modello passa, non diventa un dubbio", h == 1)
}

/// Il riferimento Python che ha vinto la prova: stesse richieste, stessi difetti, stessa scelta (contratto/frasi.json).
func provaRiferimento() {
    struct Prova: Codable { var uno: String, due: String, letta: [[Voce]], difetti: [String], cattive: [Int], difetti2: [String], cattive2: [Int], tenute: [String]?, racconta: String, riscrivi: String }
    enum Voce: Codable { case t(String), n([Int])
        init(from d: Decoder) throws { let c = try d.singleValueContainer(); if let s = try? c.decode(String.self) { self = .t(s) } else { self = .n(try c.decode([Int].self)) } }
        func encode(to e: Encoder) throws {} }
    struct Tema: Codable { var domanda: String, fonti: [String], spiega: String, premessa: String?, porta3: String, porta4: String, prove: [Prova] }
    enum Misto: Codable { case s(String), b(Bool), no
        init(from d: Decoder) throws { let c = try d.singleValueContainer(); if let b = try? c.decode(Bool.self) { self = .b(b) } else if let s = try? c.decode(String.self) { self = .s(s) } else { self = .no } }
        func encode(to e: Encoder) throws {}
        var testo: String? { if case .s(let s) = self { s } else { nil } } }
    struct Tutto: Codable { var temi: [Tema], sistemi: [String], stesse: [[Misto]], premesse: [[String?]] }
    let R = try! JSONDecoder().decode(Tutto.self, from: file("frasi.json"))
    // le sole righe cambiate dal riferimento misurato (28 dicembre): la lunghezza la decide la spiegazione
    let orecchio = """
    - Scrivi per chi ascolta: una sola idea per frase. Se le idee sono due, fai due frasi. Dopo una frase lunga, una corta.
    - La punteggiatura dà il ritmo: virgola dove si prende fiato, punto dove finisce l'idea. Niente parentesi, sigle o simboli: "5 gradi", non "5 °C".
    - La parola più importante va in fondo alla frase: "Il buco sta nella lastra interna", non "Nella lastra interna sta il buco".

    """
    func oggi(_ s: String) -> String {
        s.replacingOccurrences(of: "da 3 a 5 passi, ognuno causa del successivo, dall'inizio alla risposta.", with: "tutti i passi che servono, da 3 a 9, ognuno causa del successivo, dall'inizio alla risposta, senza saltarne.")
            .replacingOccurrences(of: "- Da 6 a 8 frasi. La prima", with: "- Racconta TUTTI i passi della spiegazione, uno dopo l'altro, e fermati solo quando è finita: da 6 a 18 frasi. La prima")
            .replacingOccurrences(of: "devono essere 6-8", with: "devono essere da 6 a 18")
            // e il testo per chi ascolta (29 dicembre): frasi piu' corte, una idea per frase, la parola importante in fondo. L'esempio dice gli stessi fatti
            .replacingOccurrences(of: "A undicimila metri l'aria fuori spinge pochissimo, mentre dentro la cabina spinge forte. | 3", with: "A undicimila metri, fuori, l'aria spinge pochissimo. | 3\nDentro la cabina, invece, l'aria spinge forte. | 3")
            .replacingOccurrences(of: "Il buchino sta in quella interna e lascia passare", with: "Il buchino sta nella lastra interna, e lascia passare")
            .replacingOccurrences(of: "va sulla lastra esterna, e quella interna riposa.", with: "va sulla lastra esterna.")
            .replacingOccurrences(of: "Se la prima si rompe, la seconda è ancora intera e pronta a reggere.", with: "Se si rompe, la seconda è ancora intera, pronta a reggere.")
            .replacingOccurrences(of: "Le altre da 7 a 18 parole.\n", with: "Le altre da 6 a 14 parole.\n" + orecchio)
    }
    ok("riferimento: testi di sistema", R.sistemi == [MetodoFrasi.spiegatoreSystem, MetodoFrasi.autoreSystem, MetodoFrasi.portaSystem])
    ok("riferimento: parametri", MetodoFrasi.spiegatore == .init(tetto: 560, temperatura: 0.3, topP: 0.8, topK: 20) && MetodoFrasi.autore == .init(tetto: 900, temperatura: 0.5, topP: 0.8, topK: 20))
    for t in R.temi {
        ok("riferimento: Spiegatore", MetodoFrasi.spiega(t.domanda, t.fonti) == oggi(t.spiega), t.domanda)
        ok("riferimento: porta", Porta.premessa(t.domanda) == t.premessa && (t.premessa == nil || MetodoFrasi.portaCerca(t.premessa!, t.fonti) == t.porta3) && MetodoFrasi.portaConferma(t.premessa ?? "x", t.fonti[0]) == t.porta4, t.domanda)
        for p in t.prove {
            let a = Frasi.leggi(p.uno, fonti: t.fonti.count), b = Frasi.leggi(p.due, fonti: t.fonti.count), da = Frasi.difetti(a, domanda: t.domanda, fonti: t.fonti), db = Frasi.difetti(b, domanda: t.domanda, fonti: t.fonti)
            let attesa = p.letta.map { x -> Frasi.Riga in var r = Frasi.Riga(testo: "", fonti: []); for v in x { switch v { case .t(let s): r.testo = s; case .n(let n): r.fonti = n } }; return r }
            ok("riferimento: lettura", a == attesa, "\(a)")
            ok("riferimento: difetti", da.detti == p.difetti.map(oggi) && da.cattive.sorted() == p.cattive && db.detti == p.difetti2.map(oggi) && db.cattive.sorted() == p.cattive2, "\(da) \(db) attesi \(p.difetti)")
            ok("riferimento: richiesta", MetodoFrasi.racconta(t.domanda, t.fonti, catena: "RISPOSTA: prova\n1. passo [2]") == oggi(p.racconta))
            if !p.difetti.isEmpty { ok("riferimento: secondo tentativo", MetodoFrasi.racconta(t.domanda, t.fonti, catena: "RISPOSTA: prova\n1. passo [2]", difetti: da.detti, prima: p.uno) == oggi(p.riscrivi)) }
            // l'unica differenza voluta: dopo un taglio il "Per questo" rimasto senza causa va via
            ok("riferimento: scelta", Frasi.scelta([(a, da), (b, db)])?.map(\.testo) == p.tenute || Frasi.scelta([(a, da), (b, db)])?.count == p.tenute?.count && p.cattive.count + p.cattive2.count > 0, "\(Frasi.scelta([(a, da), (b, db)])?.map(\.testo) ?? [])")
        }
    }
    for s in R.stesse { if case .b(let v) = s[2] { ok("riferimento: ripetizione", Frasi.stessa(s[0].testo!, s[1].testo!) == v, s[1].testo!) } }
    for p in R.premesse { ok("riferimento: premessa", Porta.premessa(p[0]!) == p[1], "\(p[0]!) -> \(Porta.premessa(p[0]!) ?? "nil")") }
}

/// Il testo per chi ascolta: si dice al modello, ma non costa mai un fatto.
func provaOrecchio() async {
    func righe(_ t: String) -> [Frasi.Riga] { Frasi.leggi(t, fonti: 6) }
    let lunga = "La lastra che tocca il passeggero protegge le altre dai graffi, e quella di fuori regge la spinta dell'aria.", parentesi = "Il buco nella lastra di mezzo (quella interna) lascia passare l'aria."
    ok("orecchio: frasi corte senza difetti", Frasi.perOrecchio(righe(frasiBuone)).isEmpty, "\(Frasi.perOrecchio(righe(frasiBuone)))")
    let d = Frasi.perOrecchio(righe("Perché? No? | 0\n\(lunga) | 2\n\(parentesi) | 4"))
    ok("orecchio: lunga e parentesi", d.count == 2 && d[0].contains("19 parole") && d[1].contains("parentesi"), "\(d)")
    let q0 = Frasi.perOrecchio(righe("Perché? No? | 0\nQuando la differenza supera la rigidità dell'aria. | 2\nQuando il vetro si rompe, regge l'altro. | 3\nSe il vetro si rompe? | 3\nL'altro regge quando il primo si rompe. | 3"))
    ok("orecchio: \"Quando...\" lasciato a meta'", q0.count == 1 && q0[0].contains("ci vuole la virgola"), "\(q0)")
    // l'esempio dato al modello deve passare gli stessi controlli che si fanno a lui
    let p = MetodoFrasi.racconta("D?", ["a"], catena: ""), e = righe(p.components(separatedBy: "altro argomento:\n")[1].components(separatedBy: "\n\nRegole")[0])
    let q = Frasi.difettiInPiu(e, domanda: e[0].testo, risposta: e.last!.testo, ignote: [])
    ok("orecchio: l'esempio segue le regole", e.count == 8 && Frasi.perOrecchio(e).isEmpty && q.detti.isEmpty && e.dropFirst().allSatisfy { $0.testo.count > 0 && Frasi.parole($0.testo) >= 6 }, "\(q.detti) \(e.map { Frasi.parole($0.testo) })")
    // a pari fatti vince la piu' facile da ascoltare; con un fatto sbagliato in piu' perde anche se e' corta
    let A = righe(frasiBuone + "\n\(lunga) | 2"), B = righe(frasiBuone), zero = ([String](), Set<Int>())
    ok("orecchio: a pari fatti la piu' corta", Frasi.scelta([(A, zero), (B, zero)]) == B && Frasi.scelta([(B, zero), (A, zero)]) == B)
    ok("orecchio: mai al posto di un fatto", Frasi.scelta([(A, zero), (B, (["la spiegazione non e' finita"], []))]) == A)
    let riga = "La lastra che tocca il passeggero protegge le altre dai graffi. | 2", (_, f) = await prova(["Autore": [frasiBuone.replacingOccurrences(of: riga, with: lunga + " | 2"), frasiBuone]]), u = await f.ultima("Autore")
    ok("orecchio: una frase lunga chiede il secondo tentativo", u.contains("dividila in due senza perdere niente"), String(u.suffix(300)))
}

func provaGiro() async {
    provaRiferimento()
    await provaOrecchio()
    // 1. tutto buono: niente seconda stesura, niente Notaio, e il modello non sceglie immagini se il codice sa gia' quale
    let (r, f) = await prova(["Autore": [frasiBuone]])
    let l = try? r.get(), s = l?.scena
    ok("giro buono", s != nil, senza(r))
    guard let s, let l else { return }
    let e = controllo.controlla(file: try! s.json(), tempi: try! TempiScena.stima(s).json())
    ok("scena valida anche per la forma", !e.contains(where: \.blocca), "\(e.filter(\.blocca))")
    let ordine = await f.chieste.map(\.0)
    ok("chiamate al modello", ordine.filter { $0 != "Immagini" } == ["Porta", "Porta", "Spiegatore", "Autore"] + seiVolte && ordine.count <= 10 + 6, "\(ordine)")
    let come = await f.come
    ok("parametri misurati arrivano al modello", come["Autore"] == MetodoFrasi.autore && come["Spiegatore"] == MetodoFrasi.spiegatore)
    ok("tutte provate", l.tutteProvate && l.citate?["F4"] == ["S4"], "\(l.dubbi ?? [:]) \(l.citate ?? [:])")
    ok("la cifra ha la sua scheda", s.frasi[1].fatti.count == 1 && s.fatti.count == 1 && s.fatti[0].valore == 3 && s.fatti[0].citazione == fontiFinestrino[0].testo, "\(s.fatti)")
    ok("ogni parola d'aggancio sta nella sua frase, ogni atto ha un'immagine", s.atti.allSatisfy { !$0.immagini.isEmpty } && ControlloScena.atti.contains(s.atti.count))
    ok("il buco si vede quando lo dice", s.frasi[3].immagini.contains { $0.parte == "lastre.foro" || $0.parte == "lastre.lastra.mezzo" }, "\(s.frasi.map { $0.immagini.map { "\($0.parola)|\($0.parte)|\($0.evento)" } })")
    if let o = ProcessInfo.processInfo.environment["GIRO_SCENA"] { try! s.json().write(to: URL(fileURLWithPath: o + "/uscita.scena.json")); try! TempiScena.stima(s).json().write(to: URL(fileURLWithPath: o + "/uscita.tempi.json")) }

    // 2. un solo secondo tentativo, coi difetti detti; si tiene il migliore
    let brutta = frasiBuone.replacingOccurrences(of: "Il finestrino è composto da 3 lastre, una dietro l'altra. | 1", with: "Il finestrino pesa 900 chili, più di un'automobile intera. | 1")
    let (r2, f2) = await prova(["Autore": [brutta, frasiBuone]]), u2 = await f2.ultima("Autore")
    ok("numero inventato: secondo tentativo", testi(r2) == s.frasi.map(\.testo) && u2.contains("numero 900 non sta nella frase della fonte citata") && u2.contains("Primo tentativo:"), senza(r2) + u2.suffix(300))
    let (r3, f3) = await prova(["Autore": [brutta, brutta]]), n3 = await f3.quante("Autore")
    ok("due volte sbagliata: via la frase, mai una terza richiesta", !testi(r3).isEmpty && !testi(r3).contains { $0.contains("900") } && n3 == 2, senza(r3) + "\(testi(r3))")
    let (r4, _) = await prova(["Autore": ["boh", "Il buco serve. | 4"]])
    ok("poche frasi buone: si ferma e lo dice", senza(r4).contains("meno di quattro"), senza(r4))
    let (r4b, _) = await prova(["Spiegatore": [""]])
    ok("Spiegatore muto: si ferma", senza(r4b).contains("spiegazione"), senza(r4b))

    // 3. i difetti in piu': parole inesistenti, frasi che da sole non si capiscono, riempitivi, risposta che manca
    let (r5, f5) = await prova(["Autore": [frasiBuone.replacingOccurrences(of: "protegge le altre", with: "protegga menomasse le altre"), frasiBuone]], ignote: ["menomasse"]), u5 = await f5.ultima("Autore")
    ok("parola inesistente", u5.contains("la parola \"menomasse\" non esiste in italiano") && !testi(r5).contains { $0.contains("menomasse") }, senza(r5))
    ok("le parole della fonte non si cercano", Frasi.daCercare("La clorofilla menomasse Rossi le foglie.", fonte: "le clorofille della foglia") == ["menomasse"], "\(Frasi.daCercare("La clorofilla menomasse Rossi le foglie.", fonte: "le clorofille della foglia"))")
    ok("da sola non si capisce", Frasi.senzaSenso("Questa osservazione dimostra che il ghiaccio galleggia.", prima: "Il ghiaccio è leggero.") && Frasi.senzaSenso("Il buco serve a far passare la", prima: "x") && Frasi.senzaSenso("Quello esce dal vetro piano piano.", prima: nil)
        && !Frasi.senzaSenso("Questa differenza preme sul finestrino, che ha due lastre.", prima: "Fuori l'aria spinge poco, dentro tanto.") && Frasi.senzaSenso("Questa differenza preme sul finestrino.", prima: "Il vetro è spesso.", dopoTaglio: true))
    // chi lo fa, che cos'e', di che cosa si parla
    for (x, prima, no) in [("Si uniscono tra loro formando fiocchi enormi.", "Il vapore incontra impurità nell'aria e inizia a cristallizzare.", true), ("Si uniscono tra loro formando fiocchi enormi.", "I cristalli incontrano altri cristalli.", false), ("Secondo loro la fine fu causata dai vulcani.", "Un asteroide ha colpito la Terra.", true),
                           ("Si forma quindi un canale carico.", "Le cariche si separano.", false), ("Si pensa che nascano a grande profondità.", "Il carbonio diventa diamante.", false), ("Catturano la luce con le foglie.", "Usano il sole per crescere.", false), ("Usano la luce per crescere.", "Perché le piante hanno bisogno di luce?", false),
                           ("Deve crescere per vivere bene.", "Perché i serpenti cambiano pelle?", true), ("Il sole e la luna girano.", "Perché?", false), ("Succede quando fa freddo.", "Perché?", false), ("Vulcano è un'isola.", "Dove?", false), ("Girano insieme per ore.", "Il sole e la luna si vedono.", false)] {
        ok("soggetto \(no ? "che manca" : "chiaro"): \(x)", Frasi.senzaSoggetto(x, prima: prima) == no)
    }
    ok("mai nominata", Frasi.maiNominata("Questa arteria porta sangue al cervello.", prime: ["Perché ci fa male la testa?", "I vasi del palato si stringono."]) == "arteria" && Frasi.maiNominata("Questa arteria porta sangue al cervello.", prime: ["Un'arteria del palato si allarga."]) == nil
        && Frasi.maiNominata("Questo fenomeno dura poco.", prime: ["x"]) == nil && Frasi.maiNominata("Questi animali dormono.", prime: ["Gli orsi mangiano."]) == nil && Frasi.maiNominata("Questo permette di volare.", prime: ["x"]) == nil && Frasi.maiNominata("Questa contrazione scalda.", prime: ["I muscoli si muovono."]) == nil)
    for x in ["Riscrivi tutte le frasi con parole semplici.", "Nessuna informazione specifica su come nasce il vento.", "La fonte dice che il ghiaccio galleggia.", "Secondo il testo le api volano.", "Non è specificato quanto dura.", "Non ci sono informazioni sul colore."] { ok("parla del compito: \(x)", Frasi.parlaDelCompito(x)) }
    for x in ["La fonte di calore scalda l'acqua.", "Il Sole è la fonte dell'energia.", "La voce cambia quando cresciamo.", "Il cervello riceve informazioni dagli occhi.", "Le frasi lunghe stancano chi ascolta.", "Il testo del DNA è scritto con quattro lettere."] { ok("parla della cosa: \(x)", !Frasi.parlaDelCompito(x)) }
    ok("subito dopo la domanda: quale forza?", Frasi.senzaSenso("Tale forza produce effetti giganteschi.", prima: "Perché si formano le maree?") && !Frasi.senzaSenso("Quel buco serve all'aria.", prima: D))
    ok("nomi: mare non e' marte, luna non e' lungo", !Catalogo.nomina("mare", "marte") && !Catalogo.nomina("mare", "marea") && !Catalogo.nomina("luna", "lungo") && !Catalogo.nomina("sole", "solo") && !Catalogo.nomina("apre", "aprile") && [("foglia", "foglie"), ("occhio", "occhi"), ("batterio", "batteri"), ("gira", "girano"), ("crateri", "cratere"), ("sudiamo", "sudore"), ("neve", "nevi")].allSatisfy { Catalogo.nomina($0.0, $0.1) && Catalogo.nomina($0.1, $0.0) })
    ok("un'ipotesi negata non e' un'ipotesi", !Giro.troppoSicura("La marea torna due volte al giorno.", "La marea torna due volte al giorno e non una, come potrebbe suggerire un'analisi superficiale.") && Giro.troppoSicura("Il buco serve all'aria.", "Il buco forse serve all'aria."))
    // il "Probabilmente" solo se la fonte dubita proprio di quella cosa. Frase, fonte, in dubbio?
    for (f, s, d) in [
        ("Un sottomarino si muove in acqua controllando il suo peso con aria e acqua.", "Il sottomarino controlla il proprio peso riempiendo d'acqua o d'aria le casse di zavorra. Il primo sottomarino fu probabilmente costruito da Drebbel nel 1620.", false),
        ("Un sottomarino si muove in acqua controllando il suo peso con aria e acqua.", "Secondo il principio di Archimede, il sottomarino galleggia se pesa meno dell'acqua spostata.", false),
        ("Il sottomarino scende quando le casse si riempiono.", "Il sottomarino può immergersi riempiendo le casse d'acqua.", false),
        ("Le balene restano sott'acqua a lungo.", "Le balene possono restare sott'acqua per più di un'ora.", false),
        ("La luce viaggia più veloce del suono.", "La luce percorre 300.000 chilometri al secondo, il suono 340 metri al secondo.", false),
        ("La mela cade perché la Terra la attira.", "La teoria della gravitazione dice che la Terra attira la mela.", false),
        ("Il secondo serbatoio si riempie d'aria.", "Un secondo serbatoio si riempie d'aria compressa.", false),
        ("Il castoro costruisce dighe con i rami.", "Il castoro costruisce dighe con rami e fango; il nome deriva forse dal greco.", false),
        ("Il caffè tiene svegli bloccando l'adenosina.", "La caffeina blocca l'adenosina e tiene svegli, mentre l'effetto sulla memoria potrebbe essere minore.", false),
        ("Senza atmosfera la Terra diventa gelida.", "Senza l'atmosfera la Terra sarebbe molto più gelida.", false),
        ("Il ragno tesse la tela con la seta.", "Il ragno tesse la tela con la seta e probabilmente sente le vibrazioni con le zampe.", false),
        ("La pioggia cade quando le gocce pesano troppo.", "Le gocce cadono quando pesano troppo. Con le nuvole basse la probabilità di pioggia aumenta.", false),
        ("Il relitto si trova in fondo al mare.", "Il relitto si trova in fondo al mare, a forse 500 metri dalla costa.", false),
        ("Il pane lievita grazie al gas dei lieviti.", "I lieviti producono gas e il pane lievita. Si pensa che gli Egizi abbiano scoperto la lievitazione per caso.", false),
        ("Le zanzare trovano le persone con l'anidride carbonica.", "Le zanzare trovano le persone seguendo l'anidride carbonica, ma il colore dei vestiti potrebbe contare.", false),
        ("Il camaleonte cambia colore per comunicare.", "Probabilmente il camaleonte cambia colore per comunicare con gli altri.", true),
        ("Gli anelli di Saturno spariranno.", "Gli anelli di Saturno, fatti di ghiaccio, potrebbero sparire.", true),
        ("I dinosauri si sono estinti per un asteroide.", "Si pensa che i dinosauri, animali enormi, si siano estinti per l'impatto di un asteroide.", true),
        ("Lo sbadiglio raffredda il cervello.", "Secondo alcuni studiosi, lo sbadiglio raffredda il cervello.", true),
        ("Il gatto fa le fusa per guarire le ossa.", "Il gatto fa le fusa quando è rilassato. Forse le fusa aiutano a guarire le ossa.", true),
        ("Stonehenge serviva a seguire il Sole.", "Una teoria dice che Stonehenge servisse a seguire il Sole.", true),
        ("La Luna è nata da uno scontro con la Terra.", "L'ipotesi più accreditata è che la Luna sia nata da uno scontro fra la Terra e un altro pianeta.", true),
        ("Le strisce della zebra allontanano le mosche.", "Uno studio suggerisce che le strisce della zebra allontanino le mosche.", true),
        ("Marte aveva un oceano.", "È probabile che Marte avesse un oceano.", true),
        ("La zebra ha le strisce perché confondono i leoni.", "La zebra ha le strisce perché forse confondono i leoni.", true),
        ("Il vulcano si sveglierà fra pochi anni.", "Il vulcano dorme da secoli, ma dovrebbe svegliarsi fra pochi anni.", true),
        ("I sogni servono a fissare i ricordi.", "I sogni, probabilmente, servono a fissare i ricordi.", true),
        ("Il relitto è a 500 metri dalla costa.", "Il relitto si trova in fondo al mare, a forse 500 metri dalla costa.", true),
        ("Le piramidi furono alzate con rampe di sabbia.", "Gli archeologi ritengono che le piramidi siano state alzate con rampe di sabbia.", true),
        ("L'acqua della Terra è arrivata con le comete.", "La Terra è coperta d'acqua. Sembra che l'acqua sia arrivata con le comete.", true),
    ] { ok("dubbio \(d ? "vero" : "di un'altra cosa"): \(f)", Giro.troppoSicura(f, s) == d, s) }
    ok("riempitivi", Frasi.riempitivo("La natura è davvero incredibile!", domanda: D) && Frasi.riempitivo("Il finestrino dell'aereo ha un buco.", domanda: D) && !Frasi.riempitivo("Il buco lascia passare l'aria.", domanda: D))
    ok("risposta", Frasi.risponde("Il buco tiene la lastra di riserva.", domanda: D, risposta: "Il buco tiene a riposo la lastra di mezzo.") && !Frasi.risponde("Il pilota beve il caffè.", domanda: D, risposta: "Il buco tiene a riposo la lastra di mezzo."))
    let monca = frasiBuone.components(separatedBy: "\n").dropLast(2).joined(separator: "\n").replacingOccurrences(of: "Dal buco esce anche l'umidità, e il vetro si appanna meno. | 6", with: "Anche l'umidità esce, così il vetro si appanna molto meno. | 6")
    let (r6, f6) = await prova(["Autore": [monca, monca]]), u6 = await f6.ultima("Autore")
    ok("risposta finale mancante: chiesta, poi aggiunta e controllata", u6.contains("l'ultima frase non risponde") && testi(r6).last?.hasPrefix("Il buco tiene a riposo") == true, senza(r6) + "\(testi(r6))")
    ok("legame rimasto senza causa", Frasi.sciolta("Per questo il vetro si appanna meno.") == "Il vetro si appanna meno." && Frasi.sciolta("Il vetro si appanna.") == "Il vetro si appanna.")

    // troppo lungo: si taglia, ma mai la frase che da' la risposta, anche se dopo ce n'e' un'altra e la sua fonte e' gia' usata
    do {
        var l = lavoro(); l.spiegazione = .init(risposta: "Il buco tiene a riposo la lastra di mezzo, che resta di riserva.", mostra: [], anelli: [])
        l.frasi = [("Perché il finestrino dell'aereo ha un buco?", []), ("Il finestrino è composto da 3 lastre, una dietro l'altra.", ["S1"]), ("La lastra che tocca il passeggero protegge le altre dai graffi.", ["S2"]), ("La lastra esterna regge la differenza di pressione fra la cabina e il cielo.", ["S3"]), ("Così tutta la spinta dell'aria arriva sulla lastra esterna.", ["S5"]),
                   ("Il buco tiene quella di mezzo di riserva, se la lastra esterna si rompe.", ["S5"]), ("Dal buco esce anche l'umidità, e il vetro si appanna meno.", ["S6"])].map { .init(testo: $0.0, citate: $0.1) }
        var g = giro(Finto([:])); g.massimo = 25
        try? await g.controllore(&l)
        let F = l.frasi!.map(\.testo)
        ok("taglio per durata: la risposta resta", F.count < 7 && F.count >= 5 && F.contains { $0.contains("di riserva") }, "\(F) \(l.note)")
    }
    // 4. Controllore: riscritta una volta, tolta, o segnata dubbia
    /// Le risposte alle sei frasi, nell'ordine in cui le chiede: da F2 a F7.
    func voto(_ no: [Int: String]) -> [String] { (2...7).map { no[$0] ?? "SI" } }
    func controlli(_ f: Finto) async -> [String] { await f.chieste.filter { $0.0 == "Controllore" }.map(\.1) }
    let (b3, fb3) = await prova(["Autore": [frasiBuone], "Controllore": voto([6: "NO | non dice che esce sempre"]) + ["SI"], "Riparatore": ["F6) Dal buco esce l'umidità, così il vetro si appanna meno."]]), vb3 = await fb3.ultima("Controllore")
    ok("bocciata, riscritta, confermata", testi(b3).contains("Dal buco esce l'umidità, così il vetro si appanna meno.") && (try? b3.get().tutteProvate) == true && vb3.contains("Frase: Dal buco esce l'umidità, così il vetro si appanna meno.\n") && !vb3.contains("lastra che tocca"), senza(b3))
    let vr3 = await fb3.ultima("Riparatore"); ok("Riparatore: in fondo ci sono le etichette vere, non un esempio fisso", vr3.hasSuffix("Riscrivi adesso, una riga per ogni frase:\nF6) la frase nuova") && !MetodoFrasi.riparatoreSystem.contains("F2"), vr3)
    let (b3n, _) = await prova(["Autore": [frasiBuone], "Controllore": voto([6: "NO | non dice che esce sempre"]) + ["SI"], "Riparatore": ["Dal buco esce l'umidità, così il vetro si appanna meno."]])
    ok("una frase da rifare, risposta senza numero: e' quella", testi(b3n).contains("Dal buco esce l'umidità, così il vetro si appanna meno."), senza(b3n))
    let (b3d, fb3d) = await prova(["Autore": [frasiBuone], "Controllore": voto([3: "NO | altro", 6: "NO | altro"]) + ["SI"], "Riparatore": ["Dal buco esce l'umidità, così il vetro si appanna meno."]]), vr3d = await fb3d.ultima("Riparatore")
    ok("due da rifare: tutte e due le etichette, e una riga senza numero non si indovina", vr3d.contains("\nF3) la frase nuova\nF6) la frase nuova") && !testi(b3d).contains("Dal buco esce l'umidità, così il vetro si appanna meno."), vr3d)
    let (b4, fb4) = await prova(["Autore": [frasiBuone], "Controllore": voto([6: "NO | altro"]) + ["NO"], "Riparatore": ["F6) Dal buco esce l'umidità e il vetro si appanna meno."]]), q4 = await fb4.quante("Riparatore")
    ok("bocciata due volte: tolta e detto", testi(b4).count == 6 && !testi(b4).contains { $0.contains("umidità") } && (try? b4.get().tutteProvate) == true && (try? b4.get().note.contains { $0.contains("non passa il controllo") }) == true && q4 == 1, senza(b4) + "\(testi(b4))")
    let (b4c, fb4c) = await prova(["Autore": [frasiBuone], "Controllore": voto([6: "NO | altro"]) + ["SI"], "Riparatore": ["F6) Il primo volo di linea partì nel 1914."]]), q4c = await fb4c.quante("Controllore")
    ok("riscritta con un'altra cosa: non entra, la frase si toglie", testi(b4c).count == 6 && !testi(b4c).contains { $0.contains("1914") || $0.contains("umidità") } && q4c == 6, senza(b4c) + "\(q4c) \(testi(b4c))")
    ok("riscrittura: corregge o cambia discorso", Giro.stessaIdea("Lo stelo cresce più velocemente sul lato ombroso.", "Questo accumulo fa crescere lo stelo più velocemente sul lato ombroso.") && Giro.stessaIdea("Il miele è un alimento dolce che dura a lungo.", "Questo processo crea un alimento stabile e dolce che si conserva a lungo.")
        && !Giro.stessaIdea("La pianta ha il nome greco di Helianthus.", "Il sole colpisce solo una parte dello stelo.") && !Giro.stessaIdea("Tagliare la cipolla sotto l'acqua evita di piangere.", "Questo meccanismo naturale protegge gli occhi dal danno.")
        && !Giro.stessaIdea("L'alta e la bassa marea si alternano due volte al giorno perché l'onda di marea viene riflessa dalla costa.", "L'alta e la bassa marea si alternano due volte al giorno."))
    let (b5, _) = await prova(["Autore": [frasiBuone], "Controllore": voto([7: "NO | altro"]) + ["NO | altro"], "Riparatore": [""]])
    ok("la risposta non si toglie: resta il dubbio, niente pilota automatico", testi(b5).count == 7 && (try? b5.get().dubbi?["F7"] != nil) == true && (try? b5.get().tutteProvate) == false, senza(b5) + "\((try? b5.get().dubbi) ?? [:]) \(testi(b5))")
    let (b6, _) = await prova(["Autore": [frasiBuone], "Controllore": Array(repeating: "boh", count: 12), "Riparatore": [""]])
    ok("Controllore muto: non e' un si'", (try? b6.get().tutteProvate) != true && (try? b6.get().dubbi) == Dictionary(uniqueKeysWithValues: (2...7).map { ("F\($0)", Giro.muta) }), "\((try? b6.get().dubbi) ?? [:])")
    let (b8, fb8) = await prova(["Autore": [frasiBuone], "Controllore": ["F2) SI", "F3) F2) SI", "F9) SI", "F5: SI", "F6 - SI", "F7) F2) SI"]]), q8 = await fb8.quante("Riparatore"), c8 = await controlli(fb8)
    ok("Controllore che mette un'etichetta, anche sbagliata o doppia: vale per la frase chiesta", (try? b8.get().tutteProvate) == true && q8 == 0 && c8.count == 6, senza(b8))
    let (b10, fb10) = await prova(["Autore": [frasiBuone], "Controllore": ["F2) F3)\nF4) F5)", "SI", "SI", "boh", "SI"]]), c10 = await controlli(fb10)
    ok("Controllore illeggibile: si richiede una volta", (try? b10.get().tutteProvate) == true && c10.count == 8 && c10[1] == c10[0] + "\n\nRispondi adesso solo con SI oppure con NO | motivo" && c10[4] == c10[3] + MetodoFrasi.controlloreAncora && c10.filter { $0.contains("Rispondi adesso") }.count == 2, senza(b10) + "\(c10)")
    await provaUnaPerVolta()
    let (b11, _) = await prova(["Autore": [frasiBuone.replacingOccurrences(of: "Il buco tiene quella di mezzo di riserva, se la lastra esterna si rompe.", with: "Il buco tiene a riposo la lastra di mezzo, che poi resta di riserva.")], "Controllore": voto([7: "NO | altro"]) + ["SI"], "Riparatore": [""]])
    ok("la risposta bocciata non torna con altre parole", (try? b11.get().dubbi?["F7"]) == "altro", senza(b11) + "\((try? b11.get().dubbi) ?? [:])")
    let (b9, _) = await prova(["Autore": [frasiBuone.replacingOccurrences(of: "Il buco tiene quella di mezzo di riserva, se la lastra esterna si rompe.", with: "Per questo il buco serve a chi guarda dal finestrino.")], "Controllore": voto([7: "NO | altro"]) + ["SI"], "Riparatore": ["F7) Il vetro del finestrino si appanna molto meno."]])
    ok("ultima frase riscritta che parla d'altro: vale la risposta dello Spiegatore", testi(b9).last?.hasPrefix("Il buco tiene a riposo") == true, senza(b9) + "\(testi(b9).last ?? "")")
    let (b9c, _) = await prova(["Autore": [frasiBuone], "Controllore": voto([7: "NO | altro"]) + ["SI"], "Riparatore": ["F7) Il buco tiene a riposo la lastra di mezzo perché l'onda viene riflessa dalla costa."]])
    ok("nemmeno l'ultima frase riceve un perche' che non c'era", !testi(b9c).contains { $0.contains("costa") }, senza(b9c) + "\(testi(b9c))")
    let (b7, _) = await prova(["Autore": [frasiBuone.replacingOccurrences(of: "protegge le altre dai graffi. | 2", with: "protegge le altre dai graffi. | 1")]])
    ok("numero di frase sbagliato: il codice mette quello giusto", (try? b7.get().citate?["F3"]) == ["S2"], senza(b7) + "\((try? b7.get().citate) ?? [:])")
    ok("contrari", Giro.rovesciata("Fuori c'è più pressione", "all'esterno la pressione è molto meno") != nil && Giro.rovesciata("Il ghiaccio è meno denso", "il ghiaccio è meno denso dell'acqua") == nil && Giro.rovesciata("L'altro lato ha sale", "la bassa marea scende") == nil)
    let lib = ["Il cielo è una volta.", "Il blu è un colore.", "Il cielo si vede blu perché l'aria diffonde di più la luce blu.", "Nel 1871 Rayleigh studiò il cielo.", "Il cielo di notte è nero.", "Il mare è vasto perché sì."].enumerated().map { Grounding.Fact(title: "Cielo", text: $1, article: 0, index: $0, url: "") }
    ok("prima il motivo", SceltaFatti.scegli(lib, domanda: "Perché il cielo è blu?", limite: 2).contains { $0.text.contains("diffonde") } && SceltaFatti.haIlMotivo(lib) && !SceltaFatti.haIlMotivo(Array(lib.prefix(2))))

    // 5. porta sulle domande: isolata, non definitiva, decide la persona
    let falsa = lavoro("Perché il finestrino cambia colore quando dorme il pilota?")
    let (p1, fp1) = await prova(["Porta": ["0"]], falsa), dopo = await fp1.chieste.map(\.0)
    if case .failure(.nonConferma(let n)) = p1 { ok("premessa senza conferma: si legge la frase trovata", n.testo.contains("non trovo conferma") && n.frase != nil && dopo == ["Porta", "Porta"], n.testo) } else { ok("premessa senza conferma", false, senza(p1)) }
    let (p2, _) = await prova(["Porta": ["4", "NON LO DICE"]])
    if case .failure(.nonConferma(let n)) = p2 { ok("frase che non conferma", n.frase == fontiFinestrino[3].testo) } else { ok("frase che non conferma", false) }
    var forzato = lavoro(); forzato.forzata = true
    // una frase scelta male non basta a fermare: le altre che nominano tutta la premessa si guardano comunque
    func fatto(_ t: String, _ v: String = "X") -> Grounding.Fact { .init(title: v, text: t, article: 0, index: 0, url: "u") }
    func porta(_ d: String, _ f: [Grounding.Fact], _ r: @escaping @Sendable (String) -> String) async -> Porta.Esito? { try? await Porta.controlla(d, f, chiedi: { _, _, p, _ in r(p) }) }
    let letargo = [fatto("L'ibernazione è uno stato di quiescenza."), fatto("Fra gli animali che vanno in letargo ci sono gli orsi e i ghiri.")]
    ok("porta: la frase giusta si guarda anche se il modello non la sceglie", await porta("Perché gli orsi vanno in letargo?", letargo) { $0.contains("Rispondi solo con un numero") ? "0" : $0.contains("luogo comune") ? "VERA" : $0.contains("ghiri") ? "SÌ" : "NO" } == .passa)
    if case .nonConferma? = await porta("Perché gli orsi vanno in letargo?", letargo, { $0.contains("Rispondi solo con un numero") ? "0" : "NON LO DICE" }) { ok("porta: se nessuna conferma si ferma", true) } else { ok("porta: se nessuna conferma si ferma", false) }
    if case .nonConferma(_, let f, _)? = await porta("Perché gli struzzi nascondono la testa sotto la sabbia?", [fatto("È una leggenda che gli struzzi nascondano la testa sotto la sabbia.")], { _ in "1 SÌ" }) { ok("porta: una leggenda ferma sempre", f?.contains("leggenda") == true) } else { ok("porta: una leggenda ferma sempre", false) }
    // il soggetto sta in un'altra frase della stessa pagina: le due si leggono insieme
    let bruno = [fatto("L'orso bruno è un mammifero diffuso in Asia.", "Ursus arctos"), fatto("Durante l'inverno cade in letargo.", "Ursus arctos")]
    ok("porta: il soggetto dalla stessa pagina", Porta.dice("gli orsi vanno in letargo", bruno[1], pagina: bruno) && !Porta.dice("gli orsi vanno in letargo", bruno[1])
        && Porta.colSoggetto("gli orsi vanno in letargo", bruno[1], bruno) == "L'orso bruno è un mammifero diffuso in Asia. Durante l'inverno cade in letargo." && Porta.colSoggetto("gli orsi vanno in letargo", letargo[1], letargo) == letargo[1].text)
    ok("porta: dalle pagine lette arrivano soggetto e frase insieme", Porta.perLaPremessa("Perché gli orsi vanno in letargo?", fra: bruno).map(\.text) == bruno.map(\.text))
    let nega = [fatto("Gli orsi neri asiatici non vanno in letargo quasi mai."), fatto("Gli orsi bruni vanno in letargo.")]
    ok("porta: chi afferma prima di chi nega, ma si leggono tutti e due", Porta.candidate("gli orsi vanno in letargo", nega, pagina: nega).map(\.text) == [nega[1].text, nega[0].text] && Porta.perLaPremessa("Perché gli orsi vanno in letargo?", fra: nega).map(\.text) == [nega[1].text, nega[0].text])
    // nessuna frase sola la dice, tutte insieme si': servono due si', sui fatti e su quello che si sa. Uno solo non basta
    let eco = [fatto("L'eco è la riflessione di onde sonore contro un ostacolo.", "Eco"), fatto("Il suono torna indietro con un certo ritardo.", "Eco")]
    for (fatti, sapere, passa) in [("SÌ", "VERA", true), ("SÌ", "FALSA", false), ("NON SI SA", "VERA", false), ("NO", "VERA", false), ("SÌ", "", false)] {
        let e = await porta("Perché l'eco ripete la voce?", eco) { $0.contains("solo con un numero") ? "0" : $0.contains("Mettendo insieme") ? fatti : $0.contains("luogo comune") ? sapere : "NON LO DICE" }
        ok("porta: fatti insieme \(fatti), sapere \(sapere)", (e == .passa) == passa, "\(String(describing: e))")
    }
    ok("porta: la premessa intera, non un pezzo", Porta.dice("gli orsi vanno in letargo", letargo[1]) && !Porta.dice("gli orsi vanno in letargo", letargo[0]) && Porta.dice("gli orsi vanno in letargo", fatto("Alcuni orsi dormono tutto l'inverno.", "Letargo")))
    let (p3, fp3) = await prova(["Autore": [frasiBuone]], forzato), q3 = await fp3.quante("Porta")
    ok("vai avanti lo stesso: il video si fa, il pilota no", testi(p3).count == 7 && q3 == 0 && (try? p3.get().dubbi?.isEmpty) == true && (try? p3.get().tutteProvate) == false, senza(p3))
    ok("sudiamo e' la voce Sudorazione", Porta.esiste("sudiamo", [.init(title: "Sudorazione", text: "x", article: 0, index: 0, url: "")]) && !Porta.esiste("i topi amano il formaggio", [.init(title: "Topo", text: "x", article: 0, index: 0, url: "")]))
    ok("si formano le maree: esiste", Porta.esiste("si formano le maree", [.init(title: "Marea", text: "x", article: 0, index: 0, url: "")]) && !Porta.esiste("si formano le maree sulla Luna", [.init(title: "Marea", text: "x", article: 0, index: 0, url: "")]))
    func frase(_ t: String) -> [Grounding.Fact] { [.init(title: "X", text: t, article: 0, index: 0, url: "")] }
    ok("quello che la fonte da' per scontato", Porta.scontata("la Terra ha un campo magnetico", frase("Le linee di forza del campo magnetico della Terra vanno da un polo all'altro.")) && Porta.scontata("le foglie sono verdi", frase("Le foglie verdi catturano la luce."))
        && Porta.scontata("la Terra ha un campo magnetico", frase("I meridiani geografici non sono paralleli alle linee di forza del campo magnetico della Terra.")) && !Porta.scontata("la Luna ha un campo magnetico", frase("Non c'è traccia del campo magnetico della Luna.")) && !Porta.scontata("Venere ha un campo magnetico", frase("Il campo magnetico di Venere non esiste."))
        && !Porta.scontata("la Terra ha un campo magnetico", frase("Il campo magnetico del Sole è forte e la Terra lo sente.")) && !Porta.scontata("i ragni sono insetti", frase("I ragni non sono insetti.")) && !Porta.scontata("i ragni sono insetti", frase("I ragni mangiano insetti.")) && !Porta.scontata("Venere è il pianeta più freddo", frase("Venere è un pianeta caldo.")))
    func voce(_ t: String) -> [Grounding.Fact] { [.init(title: t, text: "x", article: 0, index: 0, url: "")] }
    ok("il sangue coagula: c'e' la voce; il contrario, una leggenda o un'altra cosa no", Porta.esiste("il sangue riesce davvero a coagulare", voce("Coagulazione del sangue")) && !Porta.esiste("il sangue non riesce davvero a coagulare", voce("Coagulazione del sangue"))
        && !Porta.esiste("il drago riesce davvero a volare", voce("Leggenda del drago che vola")) && !Porta.esiste("il latte è acido", voce("Acido lattico")) && !Porta.esiste("i Romani riuscirono davvero a costruire Machu Picchu", voce("Machu Picchu")))
    ok("risposta detta con altre parole: niente seconda stesura inutile", ["Le maree si formano proprio per questa attrazione gravitazionale che muove gli oceani.", "Le maree si formano grazie alla Luna."].allSatisfy { Frasi.risponde($0, domanda: "Perché si formano le maree?", risposta: "Le maree si formano perché la gravità del Sole e della Luna attira l'acqua della Terra.") } && !Frasi.risponde("Le maree arrivano anche nei fiumi.", domanda: "Perché si formano le maree?", risposta: "Le maree si formano perché la gravità del Sole e della Luna attira l'acqua della Terra."))
    // fonti: vince la pagina che parla della cosa chiesta
    func pag(_ t: String, _ a: Int, _ f: [String]) -> [Grounding.Fact] { f.enumerated().map { .init(title: t, text: $1, article: a, index: $0, url: "") } }
    let QN = "Perché la neve è bianca?", neve = pag("Bianca come la neve", 0, ["Bianca come la neve è un film del 2019 diretto da una regista.", "La protagonista scappa dalla neve bianca perché ha paura."])
        + pag("Neve", 1, ["La neve è fatta di cristalli di ghiaccio.", "La luce entra nella neve e rimbalza molte volte fra i cristalli senza essere assorbita.", "Ai nostri occhi arrivano così tutti i colori, e di conseguenza vediamo il bianco che ne è la somma.", "La neve fresca è soffice.", "La neve cade in inverno."])
        + pag("Abete", 2, ["L'abete è un albero dei monti.", "I suoi rami sono flessibili perché così la neve scivola via.", "Il legno è chiaro."])
    let sn = SceltaFatti.scegli(neve, domanda: QN, limite: 10).map(\.text)
    ok("fonti: via il film e la pagina che parla d'altro", !sn.contains { $0.contains("film") || $0.contains("protagonista") || $0.contains("abete") || $0.contains("rami") } && sn.count == 5, "\(sn)")
    ok("fonti: con la conseguenza viene la frase che dice la causa", SceltaFatti.scegli(neve, domanda: QN, limite: 2).map(\.text) == [neve[3].text, neve[4].text], "\(SceltaFatti.scegli(neve, domanda: QN, limite: 2).map(\.text))")
    ok("fonti: se parlano quasi solo d'altro si cerca ancora", SceltaFatti.cercaAncora(Array(neve.suffix(3)), neve, domanda: QN) && !SceltaFatti.cercaAncora(SceltaFatti.scegli(neve, domanda: QN, limite: 10), neve, domanda: QN))
    ok("fonti: la cipolla sta nella pagina Allium cepa", SceltaFatti.pagineGiuste(pag("Allium cepa", 4, ["La cipolla è una pianta bulbosa."]), domanda: "Perché la cipolla fa piangere?") == [4])
    // una prova fatta con parole prese qua e la' non regge
    var lp = lavoro(QN, []); lp.schede = [.init(id: "S1", soggetto: "neve", proprieta: "x", citazione: "Ai nostri occhi arrivano così tutti i colori di partenza, e di conseguenza percepiamo il bianco che ne è la somma."), .init(id: "S2", soggetto: "neve", proprieta: "x", citazione: "L'umidità alta sfavorisce la neve perché l'aria fa fondere più in fretta i cristalli di ghiaccio in caduta.")]
    let QA = "Perché gli antibiotici non funzionano contro i virus?", FA = "I farmaci antibiotici non possono eliminare i virus."
    ok("tolta la parola che conta, la frase vale per tutti: no", Giro.allargata("I farmaci non possono eliminarli.", FA, domanda: QA) != nil && Giro.allargata("I farmaci antibiotici non possono eliminarli.", FA, domanda: QA) == nil && Giro.allargata("I virus restano lì.", FA, domanda: QA) == nil
        && Giro.allargata("Le lastre reggono la spinta.", "Le lastre robuste reggono la spinta.", domanda: D) == nil)
    var lma = lavoro("Perché Marte è rosso?", []); lma.schede = [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "Marte è rosso per la grande quantità di ossido di ferro che lo ricopre."), .init(id: "S2", soggetto: "x", proprieta: "x", citazione: "L'acqua liquida del passato è provata da alcuni minerali di Marte.")]
    let cucita = giro(Finto([:])).prova("L'acqua ha reagito con i minerali creando ossido di ferro.", ["S1", "S2"], lma), unita = giro(Finto([:])).prova("Marte ha ossido di ferro e minerali formati nell'acqua.", ["S1", "S2"], lma)
    var lc = lavoro("Perché la Terra ha un campo magnetico?", []); lc.schede = [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "Le variazioni del campo vengono dalle correnti elettriche che scorrono fra nucleo e mantello.")]
    func pc(_ t: String) -> String? { giro(Finto([:])).prova(t, ["S1"], lc).problema }
    ok("una causa che la fonte non dice resta un dubbio", pc("Questo movimento crea correnti elettriche fra nucleo e mantello.")?.contains("ne causa un'altra") == true && pc("Così le correnti elettriche scorrono fra nucleo e mantello.") == nil && pc("Le correnti elettriche scorrono fra nucleo e mantello.") == nil, "\(pc("Questo movimento crea correnti elettriche fra nucleo e mantello.") ?? "nil")")
    var lf = lavoro("Perché le foglie sono verdi?", []); lf.schede = [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "Catturano la luce solare per produrre zuccheri semplici, permettendo alla pianta di vivere.", titolo: "Foglia"), .init(id: "S2", soggetto: "x", proprieta: "x", citazione: "Le piante verdi producono il cibo con la fotosintesi.", titolo: "Foglia")]
    ok("il motivo di un'altra cosa messo dopo il perche'", giro(Finto([:])).prova("Le foglie sono verdi perché catturano la luce solare per produrre zuccheri.", ["S1"], lf).problema?.contains("motivo per cui le foglie sono verdi") == true
        && Giro.senzaMotivo("Marte è rosso perché lo ricopre l'ossido di ferro.", lma.schede!) == nil && Giro.senzaMotivo("La pelle si scurisce perché il sole la stimola.", [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "La pelle umana si scurisce in seguito all'esposizione ai raggi.")]) == nil, "\(giro(Finto([:])).prova("Le foglie sono verdi perché catturano la luce solare per produrre zuccheri.", ["S1"], lf)) \(Giro.senzaMotivo("Marte è rosso perché lo ricopre l'ossido di ferro.", lma.schede!) ?? "nil") \(Giro.senzaMotivo("La pelle si scurisce perché il sole la stimola.", [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "La pelle umana si scurisce in seguito all'esposizione ai raggi.")]) ?? "nil")")
    ok("in conclusione non e' parte della cosa", Giro.senzaMotivo("In conclusione, gli antibiotici non funzionano contro i virus perché questi non hanno un metabolismo.", [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "Poiché i virus non hanno un metabolismo, i farmaci antibiotici non possono eliminarli.")]) == nil)
    var lt = lavoro("Perché la Terra è rotonda?", []); lt.schede = [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "Ogni porzione della Terra tende verso il centro fino a formare una sfera per compressione.")]
    ok("fino a formare e' una causa detta", giro(Finto([:])).prova("La Terra è una sfera perché ogni porzione tende verso il centro.", ["S1"], lt).problema == nil, "\(giro(Finto([:])).prova("La Terra è una sfera perché ogni porzione tende verso il centro.", ["S1"], lt))")
    ok("una causa cucita fra due fonti resta un dubbio", cucita.problema?.hasPrefix("unisce due frasi") == true && !cucita.certo && unita.problema == nil && giro(Finto([:])).prova("Marte è rosso perché lo ricopre l'ossido di ferro.", ["S1", "S2"], lma).problema == nil, "\(cucita) \(unita)")
    ok("due fonti che parlano d'altro non fanno una prova", giro(Finto([:])).prova("I cristalli di ghiaccio riflettono invece di assorbire questi colori.", ["S1"], lp).problema != nil)
    let vero = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json"))), fg = Compilatore(vero).predefiniti(["foglia"], testo: "foglia")
    func col(_ t: String) -> RigaCopione.Immagine { Compilatore(vero).semplice(.init(nome: "foglia", parte: "insieme", parola: "foglie", punti: 2, sicura: true, dice: ""), frase: t, fg, dopo: nil) }
    let gv = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { _, _, _, _ in "" }), due = Compilatore(vero).predefiniti(["superficie_che_si_increspa", "pelle"], testo: "pelle")
    ok("la pelle e' il soggetto pelle, non un polpastrello", gv.opzioni("La pelle si scurisce sotto i raggi del sole.", due, domanda: ["superficie_che_si_increspa", "pelle"]).first?.nome == "pelle" && gv.opzioni("Il nervo arriva fino alla punta del dito.", due, domanda: ["superficie_che_si_increspa", "pelle"]).first?.parte == "nervo")
    let san = Compilatore(vero).predefiniti(["sangue"], testo: "sangue")
    ok("la luce rossa non e' un globulo rosso", gv.opzioni("Il grasso assorbe la luce rossa e lascia passare quella blu.", san, domanda: ["sangue"]).isEmpty && gv.opzioni("I globuli rossi portano l'ossigeno.", san, domanda: ["sangue"]).first?.parte == "globuli_rossi")
    ok("una parte che copre tutto non si accende", vero.costruttori.filter { $0.value.parti.count > 0 }.count > 20 && Compilatore.tutte.allSatisfy { x in let p = x.split(separator: ".", maxSplits: 1).map(String.init); return vero.costruttori[p[0]]?.parti[p[1]] != nil }
        && Compilatore(vero).semplice(.init(nome: "superficie_che_si_increspa", parte: "pelle", parola: "pelle", punti: 3, sicura: true, dice: ""), frase: "La pelle del dito è sottile.", due, dopo: nil).evento == "avvicina")
    ok("la foglia cambia colore solo se la frase lo dice", fg.count == 1 && col("In autunno le foglie diventano gialle.").argomenti == ["colore": "giallo"] && col("In autunno le foglie non sono gialle.").evento != "trasforma" && col("Le foglie cadono dal ramo.").evento != "trasforma", "\(col("In autunno le foglie diventano gialle."))")
    ok("seconda ricerca: la cosa, non il verbo", SceltaFatti.secondaRicerca("Perché il finestrino trema?", catalogo) == "finestrino" && SceltaFatti.unite([.init(title: "A", text: "Il finestrino trema.", article: 0, index: 0, url: "")], [.init(title: "Mafia", text: "La causa fu un omicidio.", article: 0, index: 0, url: ""), .init(title: "Finestrino", text: "Ha tre lastre.", article: 0, index: 0, url: "")], domanda: "Perché il finestrino trema?").map(\.article) == [0, 1])
    ok("risposta senza la parola RISPOSTA", Spiegazione.leggi("Il buco pareggia la pressione fra le due lastre.\n\n1. Il buco lascia passare l'aria. [4]", fonti: 6) == Spiegazione(risposta: "Il buco pareggia la pressione fra le due lastre.", mostra: [], anelli: [.init(testo: "Il buco lascia passare l'aria.", fatti: ["S4"])]))
    let (p4, fp4) = await prova([:], lavoro("Perché il ghiaccio galleggia?", [.init(titolo: "Ghiaccio", testo: "Il ghiaccio galleggia.", url: "https://example.org")]))
    ok("fuori catalogo, senza accendere il modello", senza(p4).hasPrefix("Non so mostrare ghiaccio. Posso mostrare: ") && senza(p4).contains("finestrino"), senza(p4)); ok("nessuna domanda", await fp4.chieste.isEmpty)
    let (p5, _) = await prova([:], lavoro(D, Array(fontiFinestrino.prefix(2))))
    ok("poche fonti: si ferma", senza(p5).contains("almeno 3"), senza(p5))

    // 6. immagini: dal catalogo, scelta chiusa solo dove serve, mai una che non c'entra
    ok("atti dal codice", Giro.atti([true, true, true, true, true, true]) == [2, 2, 2] && Giro.atti([true, false, false, true, true, true, true]).reduce(0, +) == 7 && Giro.atti([true, true, false, true]).count == 3 && Giro.atti([true, true]).isEmpty, "\(Giro.atti([true, false, false, true, true, true, true]))")
    let g = giro(f), F = l.frasi!, (sog, dom) = g.soggettiVideo(l, F)
    if case .testo("lastra.mezzo")? = s.soggetti["lastre"]?.parametri["foro"] { ok("il buco e' nella lastra giusta", true) } else { ok("il buco e' nella lastra giusta", false, "\(s.soggetti)") }
    ok("soggetti dalla domanda", sog.first?.nome == "lastre" && dom.contains("lastre"), "\(sog.map(\.nome))")
    ok("una parola vaga non basta", Catalogo.vaghe.contains("strati") && catalogo.adatti("Perché la torta ha gli strati?").isEmpty && !catalogo.adatti("Perché il vetro ha gli strati?").isEmpty)
    ok("niente di adatto: nessuna opzione", g.opzioni("Il contadino semina il grano in primavera.", sog, domanda: dom).isEmpty)
    let o = g.opzioni("Il buco nella lastra di mezzo lascia passare l'aria.", sog, domanda: dom)
    ok("opzioni con la parola della frase", !o.isEmpty && o.allSatisfy { x in "Il buco nella lastra di mezzo lascia passare l'aria.".contains(x.parola) }, "\(o)")
    ok("soggetto non della domanda: mai certo", Giro.certa([.init(nome: "x", parte: "insieme", parola: "x", punti: 5, sicura: false, dice: "x")]) == nil && Giro.certa(o + o) == nil)
    do {   // una domanda per frase, col testo esatto; "nessuna" e' sempre l'ultima e vuol dire nessuna immagine
        ok("scelta: il testo della domanda", MetodoFrasi.immagini("D?", "La frase.", ["una cosa", "un'altra"]) == "Domanda del video: D?\n\nLa voce dice: La frase.\nSi puo' far vedere:\n   1 = una cosa\n   2 = un'altra\n   3 = nessuna: la frase parla d'altro\nQuale mostra proprio la cosa di cui parla la frase?")
        let s2: Compilatore.Soggetti = sog.map { $0 }, tutte = F.map { g.opzioni($0.testo, s2, domanda: []) }, dubbie = tutte.indices.filter { !tutte[$0].isEmpty }
        func scelte(_ r: [String]) async -> ([[Giro.Opzione]], [(String, String)]) { let k = Finto(["Immagini": r]); return ((try? await giro(k).scegliImmagini(l, F, s2, domanda: [])) ?? [], await k.chieste) }
        let (a, ca) = await scelte(Array(repeating: "1", count: 30)), (z, _) = await scelte(tutte.filter { !$0.isEmpty }.map { "\($0.count + 1)" }), (st, _) = await scelte(Array(repeating: "non so", count: 30))
        ok("scelta: una chiamata per ogni frase incerta, quattro gettoni", dubbie.count > 1 && ca.count == dubbie.count && ca.allSatisfy { $0.1.components(separatedBy: "La voce dice: ").count == 2 } && MetodoFrasi.immagini.tetto == 4, "\(dubbie.count) \(ca.count)")
        ok("scelta: vale il primo numero", dubbie.allSatisfy { a[$0].contains(tutte[$0][0]) }); ok("scelta: nessuna, o una risposta storta, non mostra niente", z.allSatisfy(\.isEmpty) && st.allSatisfy(\.isEmpty), "\(z)")
    }
    let muta = [FraseDetta(testo: F[0].testo, citate: [])] + [FraseDetta(testo: "Il contadino semina il grano in primavera.", citate: ["S1"])] + F.dropFirst(2)
    var lm = l; lm.scena = nil; lm.frasi = muta
    try? await giro(Finto([:])).immagini(&lm)
    ok("frase senza soggetto: resta l'immagine di prima, e si dice", lm.senzaImmagine?.contains("F2") == true && lm.scena.map { x in x.frasi[1].immagini.allSatisfy { m in m.parte == x.frasi[0].immagini.last?.parte && ["avvicina", "allontana", "sorvola"].contains(m.evento) } } == true, "\(lm.scena?.frasi[1].immagini ?? [])")
    var lz = l; lz.scena = nil; lz.frasi = F.map { .init(testo: $0.testo.hasSuffix("?") ? $0.testo : "Il contadino semina il grano in primavera.", citate: ["S1"]) }
    do { try await giro(Finto([:])).immagini(&lz); ok("quasi niente da mostrare: si va avanti e si dice", lz.scena != nil && !(lz.immaginiSemplici ?? [:]).isEmpty && !lz.tutteProvate, "\(lz.immaginiSemplici ?? [:])") } catch { ok("quasi niente da mostrare: si va avanti", false, error.localizedDescription) }

    // 6 bis. ripresa: dopo un'interruzione non si rifa' il gia' fatto; un lavoro del giro di prima si riapre
    let dir = try! CartellaGiro(FileManager.default.temporaryDirectory.appendingPathComponent("giro-\(UUID().uuidString)"))
    defer { try? FileManager.default.removeItem(at: dir.url) }
    let f16 = Finto(risposteBase.merging(["Autore": [frasiBuone]]) { _, b in b })
    struct Spento: Error {}
    do { _ = try await giro(f16).scrivi(lavoro()) { l in try dir.salva(l); if l.frasi != nil { throw Spento() } } } catch {}
    ok("fermato dopo le frasi", dir.lavoro?.frasi?.count == 7 && dir.lavoro?.scena == nil)
    let ripreso = try? await giro(f16).scrivi(dir.lavoro!) { try dir.salva($0) }
    ok("ripreso", ripreso?.scena != nil); ok("senza rifare porta, Spiegatore e Autore", await f16.chieste.map(\.0).filter { $0 != "Immagini" } == ["Porta", "Porta", "Spiegatore", "Autore"] + seiVolte)
    try! Data("rotto".utf8).write(to: dir.file("lavoro.json")); ok("file rovinato: quel passo si rifa'", dir.lavoro == nil)
    // lavoro.json com'era scritto dal giro di prima
    var j = try! JSONSerialization.jsonObject(with: Scena.scrittore.encode(l)) as! [String: Any]
    for k in ["metodo", "catena", "frasi", "controllate", "portaPassata", "senzaImmagine"] { j[k] = nil }
    j["copione"] = "A1 causa: prova\nF1 Perché? | S1"; j["premessa"] = "vecchia"
    try! JSONSerialization.data(withJSONObject: j).write(to: dir.file("lavoro.json"))
    let vf = Finto([:]), aperto = try? await giro(vf).scrivi(dir.lavoro!) { _ in }
    ok("scheda gia' fatta col giro di prima: si riapre uguale", await vf.chieste.isEmpty && aperto?.scena == s)
    j["scena"] = nil; j["dubbi"] = nil
    try! JSONSerialization.data(withJSONObject: j).write(to: dir.file("lavoro.json"))
    let vf2 = Finto(risposteBase.merging(["Autore": [frasiBuone]]) { _, b in b }), rifatto = try? await giro(vf2).scrivi(dir.lavoro!) { _ in }
    ok("lasciato a meta' dal giro di prima: stesse fonti, testo nuovo", rifatto?.scena?.frasi.count == 7 && rifatto?.metodo == 2)
    try! dir.salva(l)

    // 7. scheda, conti, riparazione e pezzi con la pagina finta
    let pag = PaginaFinta()
    let f17 = Finto(["Riparatore": ["I3) \(s.immagini[2].parola) | lastre.insieme | seziona | prima: un blocco | dopo: aperto | sezione"]])
    let off = Officina(cartella: dir, giro: giro(f17))
    await pag.metti(["I2": "copertura_bassa", "I3": "evento_non_avvenuto"])
    let p = try? await off.scheda { pag }
    ok("scheda fatta", p != nil && p!.scena.immagini.allSatisfy { dir.c_e($0.id + ".jpg") })
    ok("il codice cambia piano, il modello l'evento", p?.scena.immagini[1].vista.piano != "macro" && p?.scena.immagini[2].evento == "seziona" && p?.difetti.isEmpty == true, "\(p?.difetti ?? [])")
    ok("pagina chiusa prima del modello", await pag.liberata >= 2)
    let n0 = await pag.figure
    _ = try? await off.scheda { pag }
    ok("figure gia' fatte: non si rifanno", await pag.figure == n0)
    // peggiora: resta quella di prima
    let sc = dir.lavoro!.scena!
    await pag.metti(["I2": "evento_non_avvenuto"], sempre: true)
    let q = try? await off.scheda { pag }
    ok("riparazione che non migliora: resta la scena di prima, difetto detto", q?.scena == sc && q?.difetti.count == 1)
    await pag.metti([:], sempre: false)
    // la pagina riaperta dopo il Riparatore si guasta (app uscita): va chiusa prima di aprirne un'altra, se no il turno del 3D non torna piu'
    do {
        let turno = TurnoFinto(), off2 = Officina(cartella: dir, giro: giro(Finto(["Riparatore": ["I2) \(sc.immagini[1].parola) | lastre.lastra.mezzo | accende | prima: grigia | dopo: accesa | macro"]])))
        let r = try? await off2.scheda { await turno.apri() }
        let (insieme, aperte) = await (turno.massimo, turno.create)
        ok("mai due pagine 3D aperte insieme", insieme == 1 && aperte >= 3 && r != nil, "\(insieme) insieme, \(aperte) in tutto")
        try? dir.salva({ var k = dir.lavoro!; k.scena = sc; return k }())
    }

    let tempi = TempiScena.stima(sc)
    // prima degli atti: gli stessi byte e gli stessi tagli per telefono e Mac
    let a0 = await pag.caricate, a = try? await off.prepara(tempi) { pag }
    ok("pronto per gli atti", a?.linea.atti.map(\.id) == ["A1", "A2", "A3", "A4"] && a?.linea.intera == true && a?.tempi == (try? tempi.json()) && a?.scena == (try? sc.json()))
    let b = try? await off.prepara(tempi) { pag }
    ok("ripreso: la pagina non si riapre", await pag.caricate == a0 + 1 && b?.linea == a?.linea && b?.scena == a?.scena)
    var t2 = tempi; t2.durata += 0.1
    _ = try? await off.prepara(t2) { pag }
    ok("tempi cambiati: si rifa'", await pag.caricate == a0 + 2)
    await pag.bucata(true)
    var t3 = t2; t3.durata += 0.1; let l3 = await pag.liberata
    do { _ = try await off.prepara(t3) { pag }; ok("linea bucata", false) } catch { ok("linea bucata", error.localizedDescription.contains("buchi")) }
    ok("e la pagina e' chiusa", await pag.liberata == l3 + 1)

    // 8. "cambia questa"
    let c = Compilatore(catalogo, controllo: controllo)
    ok("scelte solo dal catalogo", !c.scelte(sc, "I2").isEmpty && c.scelte(sc, "I2").allSatisfy { x in (try? c.cambia(sc, "I2", scelta: x).get()) != nil || { if case .failure(let p) = c.cambia(sc, "I2", scelta: x) { return p.testo.hasPrefix("Non si puo'") }; return false }() })
    let provate = c.scelte(sc, "I2").filter { (try? c.cambia(sc, "I2", scelta: $0).get()) != nil }.count
    ok("quasi tutte le scelte valide", provate * 10 >= c.scelte(sc, "I2").count * 9, "\(provate) su \(c.scelte(sc, "I2").count)")
    if case .success(let (x, n)) = c.cambia(sc, frase: "F6", testo: "Il foro è nella lastra di mezzo e fa entrare l'aria", schede: l.schede!) { ok("frase riscritta", x.frasi[5].testo.hasSuffix("aria.") && n.count == 1 && !controllo.controlla(x).contains(where: \.blocca), "\(n)") } else { ok("frase riscritta", false) }
    if case .failure(let p) = c.cambia(sc, frase: "F6", testo: "Il foro è largo 12 millimetri", schede: l.schede!) { ok("cifra a mano fermata", p.testo.contains("12")) } else { ok("cifra a mano fermata", false) }
    let (nuova, no) = (try? await giro(Finto(["Riparatore": ["I2) \(sc.immagini[1].parola) | lastre.lastra.mezzo | accende | prima: grigia | dopo: accesa | macro"]])).ridisegna(l, sc, [("I2", "voglio vedere la lastra accesa")])) ?? (sc, ["I2": "?"])
    ok("richiesta scritta dalla persona", no.isEmpty && nuova.immagini[1].evento == "accende", "\(no)")
    let (uguale, no2) = (try? await giro(Finto(["Riparatore": ["I2) buco | lastre.drago | vola | prima: a | dopo: bb | macro", "I2) buco | lastre.drago | vola | prima: aa | dopo: bb | macro"]])).ridisegna(l, sc, [("I2", "metti un drago")])) ?? (nuova, [:])
    ok("richiesta impossibile: resta com'era e lo dice", uguale == sc && no2["I2"] != nil)
    ok("varieta'", Varieta.troppoSimile(sc, a: [sc]) != nil && Varieta.troppoSimile(sc, a: []) == nil)
    // 9. verifica: la pagina vera (risposte registrate da Chromium con la scena di queste prove)
    let linea = try? JSONDecoder().decode(LineaScena.self, from: file("vera.linea.json")), conti = try? JSONDecoder().decode(ContiScena.self, from: file("vera.conti.json"))
    ok("linea vera letta", linea?.intera == true && linea?.immagini.first { $0.id == "I2" }?.istante ?? 0 > 0)
    ok("conti veri letti", conti?.difetti.map(\.dove) == ["I12"], "\(conti?.difetti ?? [])")
    // qualunque errore: la pagina si chiude, se no resta sopra l'app
    let liberate = await pag.liberata
    await pag.bucata(true)
    let rotta = try? await off.scheda { pag }
    ok("scheda andata male: pagina chiusa", rotta == nil, ""); ok("pagina liberata", await pag.liberata == liberate + 1)
    await pag.bucata(false)
    // l'app aggiornata ha un altro catalogo: la scena si ricontrolla e vale ancora
    var vecchio = dir.lavoro!; vecchio.scena!.catalogo = "0123456789abcdef"; try! dir.salva(vecchio)
    ok("catalogo nuovo, scena vecchia ancora buona", (try? await off.scheda { pag })?.scena.catalogo == catalogo.impronta && dir.lavoro?.scena?.catalogo == catalogo.impronta)
    ok("chi e' non si sa: la frase non entra fra i fatti", SceltaFatti.senzaNome("Quest'ultimo, presente nei globuli rossi, riduce l'affinità perché stabilizza la forma.") && SceltaFatti.senzaNome("La sua quantità è regolata dall'ossigeno.") && !SceltaFatti.senzaNome("La suola protegge il piede.") && !SceltaFatti.senzaNome("Questo processo dura quattro giorni."))
    ok("notte e giorno, breve e lungo", Giro.rovesciata("Il freddo e la notte breve chiudono i vasi.", "In risposta al freddo e alla diminuzione della durata del giorno i vasi si chiudono.") != nil)
    ok("frase corta gia' detta dentro un'altra", Giro.giaDetto("Il sudore evapora.", "Il sudore evapora per abbassare la temperatura.") == 1)
    ok("nega cio' che la fonte non nega", Giro.rovesciata("La lastra di mezzo resta di riserva e non si rompe.", "La lastra di mezzo serve da riserva se quella esterna cede.") != nil)
    ok("correzione di un'idea sbagliata", Giro.rovesciata("Non è un vetro solo: sono 3 lastre.", "Il finestrino ha 3 lastre.") == nil)
    ok("assoluti", Giro.rovesciata("Il buco serve sempre.", "Il buco serve a pareggiare la pressione.") != nil)
    ok("gia' detto", Giro.giaDetto("Il buco lascia passare l'aria.", "Il buco nella lastra di mezzo lascia passare l'aria.") == 1 && Giro.giaDetto("Il vetro si appanna meno.", "Il buco lascia passare l'aria.") == 0)
    let elenco = Grounding.sentences("== Fisiologia ==\nLa sudorazione ha le seguenti funzioni:\ntermoregolazione con evaporazione di acqua;\ncomunicazione con altri mammiferi.\nIl sudore è un liquido secreto dalle ghiandole della pelle umana.")
    ok("elenco della pagina: il motivo non si perde", elenco.first == "La sudorazione ha le seguenti funzioni: termoregolazione con evaporazione di acqua; comunicazione con altri mammiferi." && elenco.count == 2 && SceltaFatti.diceIlMotivo(elenco[0]), "\(elenco)")
    ok("il motivo di un'altra cosa non vale", !SceltaFatti.haIlMotivo([.init(title: "Orologio", text: "Il quarzo vibra perché riceve corrente.", article: 0, index: 0, url: "")], domanda: "Perché il sangue è rosso?"))
    ok("sudiamo, sudore", ScriptParser.sameWord("sudiamo", "sudore") && ScriptParser.sameWord("sudorazione", "sudiamo") && ScriptParser.sameWord("dormiamo", "dormire") && !ScriptParser.sameWord("sudiamo", "sudest") && !ScriptParser.sameWord("ridiamo", "ridurre"))
    ok("voce nei tempi", TempiScena.svelta(40) == nil && TempiScena.svelta(80) == nil && 104 / (TempiScena.svelta(104) ?? 1) <= 100 && TempiScena.svelta(21) == nil && 18.5 / (TempiScena.svelta(18.5) ?? 1) >= 20)
    ok("occhio", Giro.visto("1. un vetro\n2) una crepa\n- aria") == ["un vetro", "una crepa", "aria"])
}

/// Conta le pagine aperte: la seconda si guasta appena caricata.
actor TurnoFinto {
    var vive = 0, massimo = 0, create = 0
    func apri() -> PaginaTurno { create += 1; return PaginaTurno(self, guasta: create == 2) }
    func su() { vive += 1; massimo = max(massimo, vive) }
    func giu() { vive -= 1 }
}
actor PaginaTurno: PaginaScena {
    struct Guasta: Error {}
    let t: TurnoFinto, guasta: Bool, p = PaginaFinta(); var aperta = false
    init(_ t: TurnoFinto, guasta: Bool) { self.t = t; self.guasta = guasta }
    func esito() async throws -> EsitoPagina { await p.esito() }
    func carica(_ s: Data, _ x: Data) async throws -> EsitoPagina {
        if !aperta { aperta = true; await t.su(); await p.metti(["I2": "evento_non_avvenuto"], sempre: true) }
        if guasta { throw Guasta() }
        return await p.carica(s, x)
    }
    func linea() async throws -> LineaScena { await p.linea() }
    func conti(_ i: [String]?) async throws -> ContiScena { await p.conti(i) }
    func ferma(_ i: String, lato: Int) async throws -> FermaScena { await p.ferma(i, lato: lato) }
    func libera() async { if aperta { aperta = false; await t.giu() } }
}

/// Risponde secondo la sezione 4 del contratto.
actor PaginaFinta: PaginaScena {
    var scena: Scena!, tempi: TempiScena!, liberata = 0, figure = 0, caricate = 0, difetti: [String: String] = [:], sempre = false, buco = false, prima: Scena?
    func metti(_ d: [String: String], sempre s: Bool = false) { difetti = d; sempre = s; prima = nil }
    func bucata(_ b: Bool) { buco = b }
    func esito() -> EsitoPagina { .init(ok: scena != nil, versione: 1, impronta: catalogo.impronta, errori: []) }
    func carica(_ s: Data, _ t: Data) -> EsitoPagina {
        caricate += 1
        let e = controllo.controlla(file: s, tempi: t)
        scena = try? JSONDecoder().decode(Scena.self, from: s); tempi = try? JSONDecoder().decode(TempiScena.self, from: t)
        prima = prima ?? scena
        return .init(ok: !e.contains(where: \.blocca), versione: 1, impronta: catalogo.impronta, errori: e)
    }
    func linea() -> LineaScena {
        let tot = Int(tempi.durata * 30); var u = 0, i = 0
        let atti = scena.atti.map { a -> LineaScena.Atto in let da = u; i += a.frasi.count; u = i < scena.frasi.count ? Int(tempi.frasi[i].inizio * 30) : tot; return .init(id: a.id, da: da + (buco && da > 0 ? 1 : 0), a: u) }
        return .init(ok: true, durata: tempi.durata, fotogrammi: tot, atti: atti, immagini: scena.immagini.map { .init(id: $0.id, atto: nil, frase: nil, da: 0, istante: 1, suono: "soffio") }, avvisi: [])
    }
    func conti(_ ids: [String]?) -> ContiScena {
        .init(ok: true, immagini: scena.immagini.map { m in
            // il difetto passa quando quell'immagine cambia, tranne se deve restare sempre
            let d = difetti[m.id], aggiustata = !sempre && prima?.immagini.first { $0.id == m.id } != m
            return .init(id: m.id, copertura: d == "copertura_bassa" ? 0.1 : 0.5, minimo: 0.25, coperturaOk: d != "copertura_bassa" || aggiustata, eventoOk: d != "evento_non_avvenuto" || aggiustata, nera: false, righello: nil, ok: d == nil || aggiustata)
        }, testi: [])
    }
    func ferma(_ id: String, lato: Int) -> FermaScena { figure += 1; return .init(ok: true, id: id, jpeg: Data([0xff, 0xd8]).base64EncodedString()) }
    func libera() { liberata += 1 }
}
