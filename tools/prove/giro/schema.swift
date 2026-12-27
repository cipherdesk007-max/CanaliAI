import Foundation

// Lo schema per quello che non ha una forma: lettura delle frasi, nomi solo dalla frase, scelta del modello, scena, elenco uguale a quello della pagina.
func provaSchema() async {
    let vero = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
    typealias A = SchemaVideo.Azione
    func primo(_ f: String) -> SchemaVideo.Passo? { LettoreSchema(f).proposte().first?.passo }
    let casi: [(String, A, [String])] = [
        ("Ogni pacchetto parte dal telefono e arriva al router.", .viaggia, ["pacchetto", "telefono", "router"]), ("Il telefono divide il messaggio in piccoli pacchetti.", .divide, ["messaggio", "pacchetti"]),
        ("Se un collegamento si rompe, i pacchetti prendono un'altra strada.", .rompe, ["collegamento"]), ("Quando ti registri, la password viene trasformata in un codice.", .trasforma, ["password", "codice"]),
        ("Poi confronta il nuovo codice con quello salvato.", .confronta, ["codice", "quello salvato"]), ("Se sono diversi, il sito blocca l'accesso.", .blocca, ["accesso", "sito"]), ("Il telefono cifra il messaggio con una chiave segreta.", .nasconde, ["messaggio"]),
        ("Solo il telefono del tuo amico decifra il messaggio.", .svela, ["messaggio"]), ("I prezzi salgono e il valore dei soldi scende.", .cresce, ["prezzi", "valore dei soldi"]), ("La Costituzione vale più di ogni legge.", .confronta, ["Costituzione", "legge"]),
        ("Il ragionamento ricomincia sempre da capo.", .ripete, ["ragionamento"]), ("Se il numero è troppo grande, si ferma, altrimenti continua.", .decide, ["numero", "si ferma", "continua"]), ("Poi ordina i risultati dal più utile al meno utile.", .ordina, ["risultati"])]
    for (f, a, n) in casi { let p = primo(f); ok("schema, si legge: \(f)", p?.azione == a && Set(p?.nomi ?? []) == Set(n), "\(p.map { "\($0.azione) \($0.nomi)" } ?? "niente")") }
    ok("schema: su e giu' insieme sono contrari", primo("I prezzi salgono e il valore dei soldi scende.")?.esito == .contrario)
    ok("schema: una frase negata non fa succedere la cosa", !LettoreSchema("Il server non può leggere il testo e il messaggio non arriva al telefono.").proposte().contains { $0.passo.azione == .viaggia }, "\(LettoreSchema("Il server non può leggere il testo e il messaggio non arriva al telefono.").proposte().map(\.passo))")
    let neanche = LettoreSchema("Neanche chi ruba il server può aprire il messaggio.").proposte().map(\.passo)
    ok("schema: \"neanche\" nega, e il server rubato non fa niente", neanche.first?.azione == .blocca && neanche.first?.porta == "messaggio" && !neanche.contains { $0.azione == .apre }, "\(neanche)")
    ok("schema: il numero dei pezzi e' quello detto", primo("Nel 395 l'impero fu diviso in due parti.")?.quante == 2 && primo("Il telefono divide il messaggio in piccoli pacchetti.")?.quante == nil)
    ok("schema: un verbo non entra nel nome, un comparativo non e' un nome", primo("Così la pagina arriva sullo schermo in un attimo.")?.cosa == "pagina" && primo("Alla fine il risultato migliore arriva sul tuo schermo.")?.nomi.contains { $0.hasPrefix("risultato") } == true, "\(primo("Così la pagina arriva sullo schermo in un attimo.")?.nomi ?? []) \(primo("Alla fine il risultato migliore arriva sul tuo schermo.")?.nomi ?? [])")
    ok("schema: il verbo e' quello della frase", primo("Il Presidente della Repubblica firma la legge.")?.nomi == ["Presidente", "legge", "firma"], "\(primo("Il Presidente della Repubblica firma la legge.")?.nomi ?? [])")

    // ogni parola scritta su un blocco sta nella frase, e ogni proposta si puo' disegnare
    struct Q: Codable { var campo: String, domanda: String, frasi: [String] }
    let Qs = try! JSONDecoder().decode([Q].self, from: file("schemi.esempio.json"))
    func piatto(_ s: String) -> String { " " + ScriptParser.words(s).map { ScriptParser.fold($0) }.joined(separator: " ") + " " }
    let inventate = Qs.flatMap(\.frasi).flatMap { f in LettoreSchema(f).proposte().flatMap { p in p.passo.nomi.filter { !piatto(f).contains(piatto($0)) }.map { "\($0) <- \(f)" } } }
    ok("schema: nessuna parola che la frase non dice", inventate.isEmpty, "\(inventate)")
    ok("schema: ogni proposta si puo' disegnare", Qs.flatMap(\.frasi).flatMap { LettoreSchema($0).proposte() }.allSatisfy { SchemaVideo.completo($0.passo) })

    // letture sbagliate trovate da chi ha ricontrollato, e la regola generale: chi, che cosa fa, a chi
    func p1(_ f: String) -> SchemaVideo.Passo { primo(f) ?? .init(id: "", azione: .mostra) }
    let conn = p1("A quel punto il browser si collega al sito e carica la pagina."), rest = p1("Il DNS cerca il nome in un elenco e restituisce il numero giusto.")
    ok("schema: la pagina caricata non va verso il sito, il numero non entra nell'elenco", conn.azione == .collega && rest.azione == .cerca && rest.cosa == "nome", "\(conn) \(rest)")
    ok("schema: \"dove si trova\" non cerca niente", !LettoreSchema("Come fa il browser a sapere dove si trova un sito?").proposte().contains { $0.passo.azione == .cerca })
    for (f, da, porta, a) in [("L'Austria dichiarò guerra alla Serbia.", "Austria", "dichiarò guerra alla", "Serbia"), ("Così i blocchi formano una catena.", "blocchi", "formano", "catena"), ("Il server non può leggere il testo.", "server", "non può leggere", "testo"), ("I visitatori veri restano fuori.", "visitatori", "restano fuori", nil), ("Poi il file sospetto viene chiuso in una zona isolata.", "file", "viene chiuso in", "zona isolata"), ("In ogni quadratino butta via i dettagli che l'occhio non nota.", nil, "butta via", "dettagli"),
        // il verbo non e' mai una cosa: se chi fa e' sottinteso, si vede la cosa e quello che le succede
        ("Noi però ricordiamo i nomi, non i numeri.", nil, "ricordiamo", "nomi"), ("Come fa il browser a sapere dove si trova un sito?", nil, "dove si trova", "sito"), ("Se il DNS smette di funzionare, i siti sembrano spariti anche se sono accesi.", "siti", "sembrano spariti", nil), ("Il ladro nasconde le prove.", "ladro", "nasconde", "prove"),
        ("Senza prove sicure l'imputato viene assolto.", "imputato", "viene assolto", nil), ("Da dove vengono le parole nuove?", nil, "da dove vengono", "parole"), ("Perché una casa da duecentomila euro ne costa di più?", "casa", "ne costa di più", nil)] as [(String, String?, String?, String?)] {
        let p = p1(f); ok("schema, chi fa che cosa: \(f)", p.azione == .fa && p.da == da && p.porta == porta && p.a == a, "\(p)")
    }
    for (f, a, n) in [("Il messaggio dice che il conto è bloccato.", .blocca, ["conto"]), ("In pochi minuti il conto si svuota.", .svuota, ["conto"]), ("Dormire aiuta il cervello a mettere in ordine i ricordi.", .ordina, ["ricordi"]), ("Nella rata ci sono i soldi prestati e gli interessi.", .riempie, ["soldi prestati", "rata"])] as [(String, SchemaVideo.Azione, [String])] { let p = p1(f); ok("schema, la cosa giusta: \(f)", p.azione == a && p.nomi == n, "\(p)") }
    let verbi = Qs.flatMap(\.frasi).flatMap { f in LettoreSchema(f).proposte().flatMap { p in [p.passo.cosa, p.passo.da, p.passo.a].compactMap { $0 }.filter { ["ricordiamo", "dove si trova", "butta via", "riceve", "corregge", "sembrano spariti", "restano fuori"].contains($0.lowercased()) } } }; ok("schema: nessun verbo al posto di una cosa", verbi.isEmpty, "\(verbi)")
    ok("schema: la finta non ruba da sola", !LettoreSchema("Come fa una mail finta a rubarti i soldi?").proposte().contains { $0.passo.nomi.contains("rubarti") })
    ok("schema: le maiuscole di fila sono un nome solo", p1("Il Domain Name System traduce i nomi in numeri.").nomi.contains("Domain Name System"), "\(p1("Il Domain Name System traduce i nomi in numeri."))")
    ok("schema: \"nessuno\" non diventa il contrario", !LettoreSchema("Quasi nessuno avrà un incidente nello stesso momento.").proposte().contains { $0.passo.azione != .mostra })
    ok("schema: un processo in tribunale non e' un processore", vero.scelti("Come funziona un processo in tribunale?").isEmpty && vero.scelti("Come funziona un processore?") == ["processore"])

    // forma: catalogo prima, poi la domanda a due scelte, poi il testo
    func giroCon(_ r: String?) -> (Giro, Finto) { let f = Finto([:]); return (Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { a, s, p, c in _ = await f.rispondi(a, p, c); if let r { return s == Giro.formaSystem ? r : "" }; throw ErroreGiro.nonRiuscito("Manca il modello dell'AI") }), f) }
    do { let (g, f) = giroCon("2"), si = try? await g.senzaForma("Perché la foglia cade in autunno?"), n = await f.quante("Immagini"); ok("forma: se c'e' nel catalogo non si chiede niente", si == false && n == 0) }
    do { let (g, _) = giroCon("2"), (h, _) = giroCon("1"); let a = try? await g.senzaForma("Come funziona l'inflazione?"), b = try? await h.senzaForma("Come vola un'ape?"); ok("forma: 2 = schema, 1 = una cosa da vedere", a == true && b == false) }
    do { let (g, _) = giroCon("2"), (h, f) = giroCon("1"); let a = try? await g.senzaForma("Come si diffonde un virus informatico?"), b = try? await h.senzaForma("Come si diffonde un virus informatico?"), n = await f.quante("Immagini"); ok("forma: \"virus informatico\" non e' il virus del catalogo, lo dice il modello", a == true && b == false && n == 1, "\(String(describing: a)) \(String(describing: b)) \(n)") }
    do { let (g, _) = giroCon(nil); let a = try? await g.senzaForma(Qs[0].domanda, frasi: Qs[0].frasi), b = try? await g.senzaForma("Come vola un'ape?", frasi: ["L'ape è un insetto giallo e nero.", "Le ali sono sottili."]); ok("forma senza modello: decidono le frasi", a == true && b == false) }
    ok("forma: una risposta storta non vale", Giro.leggiForma("boh") == nil && Giro.leggiForma("3") == nil && Giro.leggiForma("2 = un procedimento") == true && Giro.leggiForma("1.") == false)
    ok("forma: si chiede del nome di cui parla la domanda", Giro.formaPrompt("Come fa un motore di ricerca a trovare le pagine?").contains("\"motore di ricerca\""), Giro.formaPrompt("Come fa un motore di ricerca a trovare le pagine?"))

    // dalla domanda alla scena, anche col modello spento
    for (n, q) in Qs.enumerated() {
        let (g, _) = giroCon(n % 2 == 0 ? "2" : nil); var l = TestoTuo.lavoro(id: "s\(n)", seme: n, domanda: q.domanda, frasi: q.frasi); l.schema = true
        do {
            let r = try await g.scrivi(l) { _ in }; let s = r.scena!, c = r.creati?["creato_schema"], P = c?.schema?.passi ?? [], k = ControlloScena(catalogo: vero.con(r.creati ?? [:]))
            ok("schema \(q.domanda): scena valida con le tue frasi", !k.controlla(s, tempi: .stima(s)).contains(where: \.blocca) && s.frasi.map(\.testo) == q.frasi && SoggettoCreato.guasti(r.creati).isEmpty, "\(k.controlla(s, tempi: .stima(s)).filter(\.blocca)) \(SoggettoCreato.guasti(r.creati))")
            // ogni passo si disegna sulla frase che lo dice
            let fuori = s.frasi.flatMap { f in f.immagini.compactMap { m in P.first { "schema." + $0.id == m.parte && $0.azione.evento == m.evento } }.flatMap(\.nomi).filter { !piatto(f.testo).contains(piatto($0)) } }
            ok("schema \(q.domanda): ogni nome sulla sua frase", fuori.isEmpty && P.count >= q.frasi.count - 1, "\(fuori) \(P.count)")
        } catch { ok("schema \(q.domanda)", false, "\(error)") }
    }
    do {   // il modello sceglie solo un numero fra quelli proposti
        let f = "Il telefono divide il messaggio in pacchetti e manda i pacchetti al server.", tutte = LettoreSchema(f).proposte(), g = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { _, _, _, _ in "F1 2\nF9 1\nF1 99" })
        let s = try? await g.scegliPassi(TestoTuo.lavoro(id: "x", seme: 1, domanda: "Come?", frasi: [f]), [FraseDetta(testo: f, citate: [])]); ok("scelta: vale il numero buono, il resto si ignora", tutte.count > 1 && s?.first??.passo == tutte[1].passo, "\(tutte.map { LettoreSchema.dice($0.passo) })")
    }

    do {   // rifallo meglio su uno schema: la figura cambia coi disegni della sua frase, il resto non si muove, le parole della persona restano
        let (g, _) = giroCon("2"); var l = TestoTuo.lavoro(id: "m", seme: 1, domanda: Qs[0].domanda, frasi: Qs[0].frasi); l.schema = true
        l = try! await g.scrivi(l) { _ in }
        let h = Giro(catalogo: vero.con(l.creati), controllo: ControlloScena(catalogo: vero), chiedi: { _, _, _, _ in "NO" }), i = 1, s0 = l.scena!
        let m = try? await h.migliora(l, chiesto: "la figura della frase \(i + 1) è brutta"), s = m?.dopo.scena, P = m?.dopo.creati?["creato_schema"]?.schema?.passi ?? []
        let altri = LettoreSchema(Qs[0].frasi[i]).proposte().filter { $0.passo.azione != .mostra }.count > 1
        ok("schema, rifallo meglio: cambia solo la frase chiesta", altri && s != nil && zip(s!.frasi, s0.frasi).enumerated().allSatisfy { k, q in q.0.testo == q.1.testo && (k == i) == (q.0 != q.1 || k == i && P != l.creati!["creato_schema"]!.schema!.passi) } && m!.cambi.count == 1, "\(altri) \(m?.cambi as Any) \(m?.no as Any)")
        let fuori = s?.frasi.flatMap { f in f.immagini.compactMap { m in P.first { "schema." + $0.id == m.parte } }.flatMap(\.nomi).filter { !piatto(f.testo).contains(piatto($0)) } } ?? ["niente"]
        ok("schema, rifallo meglio: ogni nome resta sulla sua frase", fuori.isEmpty, "\(fuori)")
        let n = try? await h.migliora(l); ok("schema, senza difetti: niente cambia", n?.dopo.scena == s0 && n?.daRigirare == false, "\(n?.cambi as Any)")
    }

    // dati rotti, e l'elenco delle azioni uguale a quello della pagina
    let p = SchemaVideo.Passo(id: "p1", azione: .viaggia, cosa: "messaggio", a: "server")
    func g(_ s: SchemaVideo?, _ parti: [String] = ["p1"]) -> Bool { !SchemaVideo.guasti(s, parti: parti).isEmpty }
    ok("schema rotto: rifiutato", !g(.init(passi: [p])) && g(nil) && g(.init(passi: [])) && g(.init(passi: [p, p]), ["p1", "p1"]) && g(.init(passi: [p]), ["p2"]) && g(.init(passi: [{ var x = p; x.cosa = "<b>ciao</b>"; return x }()])) && g(.init(passi: [{ var x = p; x.a = nil; return x }()])) && g(.init(passi: [{ var x = p; x.cosa = String(repeating: "a", count: 25); return x }()])))
    let js = (try? String(contentsOfFile: "CanaliAI/Resources/Scene/lib/cs-schema.js", encoding: .utf8)) ?? ""
    let diverse = A.allCases.filter { js.range(of: "\\b\($0.rawValue): \\['\($0.evento)'", options: .regularExpression) == nil }
    ok("schema: le azioni sono le stesse nella pagina", diverse.isEmpty && A.allCases.allSatisfy { vero.eventi[$0.evento] != nil }, "\(diverse)")
}
