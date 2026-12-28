import Foundation

// Nessuno Short si ferma per l'oggetto: soggetto pronto, poi creato, poi lo schema. E i video misti: figura vera e passi di schema nella stessa scena.
func provaMisto() async {
    typealias A = SchemaVideo.Azione
    func con(_ c: Catalogo, _ r: @escaping @Sendable (String, String) throws -> String) -> Giro { Giro(catalogo: c, controllo: ControlloScena(catalogo: c), chiedi: { _, s, p, _ in try r(s, p) }) }
    /// Chi non c'entra: 1 o 2. Alle altre domande "1".
    @Sendable func voto(_ v: String) -> @Sendable (String, String) throws -> String { { _, p in p.contains("Ho solo questa figura") ? v : "1" } }
    final class Conta: @unchecked Sendable { var n = 0, ultima = "" }
    func mio(_ d: String, _ f: [String]) -> Giro.Lavoro { TestoTuo.lavoro(id: "misto", seme: 3, domanda: d, frasi: f) }
    func passi(_ l: Giro.Lavoro?) -> [SchemaVideo.Passo] { l?.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi ?? [] }
    /// Ogni passo che si vede dice solo parole della sua frase, e la scena passa i controlli.
    func buona(_ l: Giro.Lavoro?) -> Bool {
        guard let l, let s = l.scena else { return false }
        let P = passi(l), c = vero.senza(l.esclusi).con(l.creati)
        let k = ControlloScena(catalogo: c).controlla(s, tempi: .stima(s)).filter { $0.blocca && $0.codice != "durata" }      // qui i testi sono corti
        let sue = s.frasi.allSatisfy { f in f.immagini.allSatisfy { m in !SchemaVideo.suo(m.parte) || P.first { "schema." + $0.id == m.parte && $0.azione.evento == m.evento }?.nomi.allSatisfy { ScriptParser.fold(f.testo).contains(ScriptParser.fold($0)) } == true } }
        if !sue || !k.isEmpty { print("    ", sue, k) }
        return sue && k.isEmpty && SoggettoCreato.guasti(l.creati).isEmpty && s.immagini.map(\.id) == (1...max(1, s.immagini.count)).map { "I\($0)" }
    }

    // 1. il soggetto manca e non si riesce a crearlo: lo schema, non un no
    let fionda = ["Come funziona una fionda gigante?", "L'elastico tira indietro il sasso.", "Poi il sasso parte dalla fionda e arriva al bersaglio.", "Il colpo rompe il bersaglio."]
    let muta = con(vero, { _, _ in throw ErroreGiro.nonRiuscito("Manca il modello dell'AI") }), k = Conta()
    let a = try? await muta.scriviComunque(mio(fionda[0], fionda), crea: { c in k.n += 1; return c }, salva: { _ in })
    ok("manca e non si crea: schema con le tue frasi", k.n == 1 && a?.schema == true && buona(a) && a?.scena?.frasi.map(\.testo) == fionda && a?.scena?.immagini.contains { !SchemaVideo.suo($0.parte) } == false, "\(k.n) \(a?.scena?.immagini.map(\.dopo) ?? [])")
    let b = try? await muta.scriviComunque(mio(fionda[0], fionda), crea: nil, salva: { _ in })
    ok("provato prima: non si riprova, schema", b?.schema == true && buona(b))
    do {
        let vuote = ["Come sta?", "Bene, grazie."]
        _ = try await muta.scriviComunque(mio(vuote[0], vuote), crea: { $0 }, salva: { _ in }); ok("neanche lo schema ha niente da disegnare: si ferma", false)
    } catch { ok("neanche lo schema ha niente da disegnare: si ferma", error is ErroreGiro, "\(error)") }
    do { _ = try await muta.scriviComunque(mio(fionda[0], fionda), crea: { _ in throw CancellationError() }, salva: { _ in }); ok("fermato dalla persona: niente schema", false) } catch { ok("fermato dalla persona: niente schema", error is CancellationError) }

    // 2. misti: l'evento vero resta, la domanda resta com'e', al posto della sola camera c'e' l'azione della frase
    let foglia = ["Perché le foglie cambiano colore?", "In autunno la clorofilla sparisce e la foglia diventa gialla.", "Il vento spinge i semi verso il prato.", "Il gelo rompe i rami."]
    let g = con(vero, voto("1")), m = try? await g.scriviComunque(mio(foglia[0], foglia), crea: nil, salva: { _ in }), F = m?.scena?.frasi ?? []
    ok("misto: passi nelle frasi che la figura non sa mostrare", F.count == 4 && m?.schema != true && buona(m) && passi(m).contains { $0.azione == .spinge && $0.da == "vento" && $0.a == "semi" } && passi(m).contains { $0.azione == .rompe }, "\(F.flatMap(\.immagini).map { $0.id + " " + $0.parte + " " + $0.dopo }) \(SoggettoCreato.guasti(m?.creati)) \(passi(m))")
    ok("misto: la domanda tiene la figura vera", F.first?.immagini.isEmpty == false && F.first?.immagini.contains { SchemaVideo.suo($0.parte) } == false)
    ok("misto: chi ha gia' un evento vero non si tocca", F.count == 4 && F[1].immagini.contains { !SchemaVideo.suo($0.parte) && vero.spiega(evento: $0.evento) } && !F[1].immagini.contains { SchemaVideo.suo($0.parte) }, "\(F.count == 4 ? F[1].immagini.map { $0.parte + " " + $0.evento } : [])")
    ok("misto: il pilota automatico aspetta una persona", m?.creatiUsati.contains { $0.via == .schema } == true && m?.tutteProvate == false)
    if var x = m, let s0 = x.scena {      // un video che si spiega gia': da solo il pilota automatico non ci mette niente, con una persona davanti si'
        x.immaginiSemplici = nil; x.creati = nil; x.scena = { var s = s0; s.creati = nil; s.soggetti["schema"] = nil; for a in s.atti.indices { for f in s.atti[a].frasi.indices where s.atti[a].frasi[f].immagini.contains(where: { SchemaVideo.suo($0.parte) }) { var i = s0.frasi[0].immagini[0]; i.parola = s.atti[a].frasi[f].immagini[0].parola; s.atti[a].frasi[f].immagini = [i] } }; s.rinumera(); return s }()
        var solo = g; solo.daSolo = true; var u = x, v = x; try? await solo.conSchemi(&u); try? await g.conSchemi(&v)
        ok("pilota automatico: i passi solo se il video non si spiega gia'", u.creatiUsati.isEmpty && !v.creatiUsati.isEmpty && buona(v), "\(u.creatiUsati.map(\.nome)) \(v.creatiUsati.map(\.nome))")
    }
    ok("misto: solo azioni dette", Giro.passi("La foglia è verde e larga.", vuota: false).isEmpty && Giro.passi("La muta avviene ad intervalli regolari.", vuota: true).isEmpty && Giro.passi("Il vento spinge le nuvole?", vuota: true).isEmpty && Giro.passi("Il gatto guarda la porta.", vuota: false).isEmpty)

    // il video sui fulmini: "zone" e "differenza" erano un cartello e una bilancia in mezzo alle nuvole
    func parla(_ f: String) -> [Bool] { Giro.passi(f, vuota: false).map { Giro.soloParole($0.passo) } }
    ok("misto: niente cartelli per le parole senza forma", !parla("Il ghiaccio spinge le zone.").contains(false) && !parla("Il vento rompe la differenza.").contains(false) && !parla("Il vento spinge i semi verso il prato.").contains(true) && !parla("Il gelo rompe i rami.").contains(true))

    // 2b. il vulcano del 28 dicembre: "la bocca del vulcano" era un secondo vulcano sopra il primo, il magma dei cubetti
    let monte = ["Cosa c'è dentro un vulcano?", "Dentro una frattura della crosta terrestre sale il magma caldo.", "La pressione dei vapori sotterranei aumenta fino a sbloccare il camino.", "Il magma erutta in superficie espellendo lava, gas e ceneri.", "Dalla bocca del vulcano escono dense nubi di vapori.", "I prodotti emessi sono aeriformi, liquidi e solidi.", "Così dentro il vulcano c'è magma che crea lava e gas."]
    let vu = try? await g.scriviComunque(mio(monte[0], monte), crea: nil, salva: { _ in }), VF = vu?.scena?.frasi ?? []
    ok("vulcano: nessuno schema ridisegna il vulcano", buona(vu) && VF.count == 7 && !passi(vu).contains { p in p.nomi.contains { let n = ScriptParser.fold($0); return ["vulcan", "magma", "lava", "gas"].contains(where: n.contains) } }, "\(VF.map { "\($0.id): " + $0.immagini.map { $0.parte + " " + $0.evento + " " + $0.dopo }.joined(separator: ", ") })")
    ok("vulcano: dalla bocca esce la cenere", VF.count == 7 && VF[4].immagini.contains { $0.parte.hasSuffix(".cenere") } && VF[3...4].contains { $0.immagini.contains { $0.parte.hasSuffix(".cenere") && $0.evento == "libera" } }, "\(VF.count == 7 ? VF[4].immagini.map { $0.parte + " " + $0.evento } : [])")
    let corte = monte.map { Frasi.Riga(testo: $0, fonti: [1]) }
    func breve(_ s: Double) -> Bool { Frasi.difettiInPiu(corte, domanda: monte[0], risposta: "", ignote: [], secondi: s).detti.contains { $0.contains("troppo poche") } }
    ok("durata: sotto i secondi chiesti si riprova", breve(60) && !breve(10))

    // 2d. il regista: parole vere dell'AI davanti alle figure di quel video
    ok("regista: vede il doppio vulcano", Giro.difettoVisto("VEDO: due vulcani sovrapposti con fiamme arancioni; 2 vulcani visibili.\nDIFETTO: figura duplicata (due vulcani invece di uno), testo non coerente con l'immagine") != nil)
    ok("regista: una figura buona passa", Giro.difettoVisto("VEDO: una sezione di un vulcano con magma che sale\nDIFETTO: nessuno") == nil && Giro.difettoVisto("VEDO: un vulcano\nDIFETTO: il testo e' poco leggibile") == nil && Giro.difettoVisto("boh") == nil)
    if let vl = vu, let vs = vl.scena, let vm = vs.immagini.last {
        let n = g.altraFigura(vl, vm.id, giro: 0), m = n?.scena?.immagini.first { $0.id == vm.id }
        ok("regista: cambia solo quella figura", m != nil && m?.parola == vm.parola && m != vm && n?.scena?.immagini.count == vs.immagini.count && n?.scena?.frasi.map(\.testo) == vs.frasi.map(\.testo) && zip(n!.scena!.immagini, vs.immagini).filter { $0.0.parte != $0.1.parte || $0.0.vista.piano != $0.1.vista.piano }.allSatisfy { $0.0.id == vm.id }, "\(String(describing: m))")
        ok("regista: finite le prove si ferma", g.altraFigura(vl, vm.id, giro: 40) == nil)
    } else { ok("regista: c'e' il vulcano", false) }
    if let l = vu, var s = l.scena, let vera = s.immagini.first(where: { !SchemaVideo.suo($0.parte) }), let p = Giro.passi("La lava scende verso il mare.", vuota: true).first, let conSchema = g.mettiPasso(l, s.frasi.last!.id, p), let y = conSchema.scena, let brutta = y.immagini.last(where: { SchemaVideo.suo($0.parte) }) {
        s = y
        ok("regista: guarda le inventate, non le pronte", Giro.daRiguardare(y).contains(brutta.id) && !Giro.daRiguardare(y).contains(vera.id))
        let x = g.con(g.catalogo.con(conSchema.creati)).altraFigura(conSchema, brutta.id, giro: 0)?.scena?.immagini.first { $0.id == brutta.id }
        ok("regista: uno schema brutto diventa la figura vera", x.map { !SchemaVideo.suo($0.parte) && $0.parte.hasPrefix(vera.parte.prefix { $0 != "." }) } == true, "\(String(describing: x?.parte))")
    } else { ok("regista: si puo' provare lo schema", false) }

    // 2c. lo Short non finisce finche' la spiegazione non e' finita
    let lunga = Spiegazione(risposta: "Per la pressione del gas.", mostra: [], anelli: [.init(testo: "Dentro una frattura della crosta sale il magma caldo", fatti: ["S1"]), .init(testo: "Salendo i gas si separano e formano tante bolle", fatti: ["S2"]), .init(testo: "La pressione aumenta fino a sbloccare il camino", fatti: ["S1"])])
    let letti = ["Il magma caldo sale in una frattura. La pressione sblocca il camino.", "Salendo i gas si separano e formano tante bolle."]
    let pezzo = Array(corte[0...3]), intera = Frasi.finita(pezzo, lunga, domanda: monte[0], fonti: letti, secondi: 96)
    ok("fine: si vede il passo saltato", Frasi.mancano(pezzo, lunga).map(\.testo) == [lunga.anelli[1].testo], "\(Frasi.mancano(pezzo, lunga))")
    ok("fine: il passo saltato entra al suo posto", intera.aggiunte.count == 1 && intera.righe.count == 5 && intera.righe[2].testo.hasPrefix("Salendo i gas") && Frasi.mancano(intera.righe, lunga).isEmpty, "\(intera.righe.map(\.testo))")
    ok("fine: diciotto frasi stanno nella scena", Giro.atti(Array(repeating: true, count: 18)).reduce(0, +) == 18 && Giro.atti((0..<18).map { $0 % 3 == 0 }).count <= 9)

    // 3. la frase riscritta si porta dietro il suo passo; "annulla" rimette quello di prima
    if let m, let i = F.firstIndex(where: { $0.immagini.contains { $0.dopo.contains("spinge") && SchemaVideo.suo($0.parte) } }) {
        let h = con(vero.con(m.creati), voto("1"))
        func riscritta(_ t: String) -> Giro.Lavoro? { guard case .success(let (s, _)) = Compilatore(h.catalogo, controllo: h.controllo, comeScritto: true).cambia(m.scena!, frase: "F\(i + 1)", testo: t, schede: []) else { return nil }; var l = m; l.scena = s; return h.passoNuovo(l, "F\(i + 1)") }
        let n = riscritta("La pioggia copre il prato."), u = n?.scena?.frasi[i].immagini.first { SchemaVideo.suo($0.parte) }
        ok("frase nuova: passo nuovo", buona(n) && passi(n).first { "schema." + $0.id == u?.parte }?.azione == .copre, "\(u?.dopo ?? "niente")")
        let v = riscritta("Tutto questo è molto bello.")
        ok("frase nuova senza azioni: niente schema vecchio", buona(v) && v?.scena?.frasi[i].immagini.contains { SchemaVideo.suo($0.parte) } == false && v?.scena?.frasi[i].immagini.isEmpty == false, "\(v?.scena?.frasi[i].immagini.map(\.parte) ?? [])")
        let r = try? await h.migliora(m, chiesto: "la figura della frase \(i + 1) è brutta")
        ok("rifallo meglio: le altre frasi non si muovono", r != nil && zip(r!.dopo.scena!.frasi, F).enumerated().allSatisfy { j, q in j == i || q.0.testo == q.1.testo && q.0.immagini.map(\.parte) == q.1.immagini.map(\.parte) } && buona(r!.dopo), "\(r?.cambi.map(\.dice) ?? []) \(r?.no ?? [])")
    } else { ok("misto: c'e' il passo da cambiare", false) }

    // 4. chi ha solo il nome in comune, o ne e' un pezzo, non ruba la domanda
    func fuori(_ q: String, _ v: String, titoli: [String] = []) async -> ([String], Int) { let k = Conta(), g = con(vero, { s, p in k.n += 1; return try voto(v)(s, p) }); return ((try? await g.estranei(q, titoli: titoli)) ?? ["errore"], k.n) }
    let s1 = await fuori("Perché i serpenti cambiano pelle?", "2"), s2 = await fuori("Perché i serpenti cambiano pelle?", "1"), s3 = await fuori("Perché i serpenti cambiano pelle?", "boh")
    ok("la pelle non e' il serpente: lo dice il modello", s1.0.contains("pelle") && s2.0.isEmpty && s3.0.isEmpty && s1.1 > 0, "\(s1) \(s2) \(s3)")
    let s4 = await fuori("Perché l'acqua spegne il fuoco?", "1"); ok("la figura farebbe vedere il contrario: fuori, senza chiedere", s4.0 == ["liquido"] && s4.1 == 0, "\(s4)")
    for q in ["Perché le foglie cambiano colore in autunno?", "Perché la pelle si secca d'inverno?", "Come si forma la pelle d'oca?", "Perché il sale si scioglie nell'acqua?", "Come suona il violino?", "Come fanno gli aerei a volare?", "Perché il cuore batte più forte quando corriamo?", "Perché ci scottiamo al sole?", "Come fa la pentola a pressione a cuocere prima?"] {
        let x = await fuori(q, "2"); ok("la cosa della domanda c'e': non si chiede e non si toglie: \(q)", x == ([], 0), "\(x)")
    }
    do {
        let g = con(vero, { s, p in try voto("2")(s, p) }), v = try? await g.avvio("Perché i serpenti cambiano pelle?")
        ok("avvio: tolto chi non c'entra, il soggetto manca", v?.manca == true && v?.esclusi.contains("pelle") == true && v?.schema == false, "\(v as Any)")
        var l = mio("Perché i serpenti cambiano pelle?", ["Perché i serpenti cambiano pelle?", "Il serpente cresce e la pelle vecchia si stacca.", "La pelle nuova copre il corpo."]); l.esclusi = v?.esclusi
        let r = try? await g.scriviComunque(l, crea: { $0 }, salva: { _ in })
        ok("escluso: non si vede in nessuna frase", buona(r) && r?.scena?.soggetti.values.contains { ["pelle", "superficie_che_si_increspa"].contains($0.costruttore) } == false, "\(r?.scena?.soggetti.values.map(\.costruttore) ?? [])")
    }

    // 5. i verbi dei processi di tutti i giorni
    let casi: [(String, A, [String])] = [
        ("Il vento spinge le nuvole verso la costa.", .spinge, ["vento", "nuvole"]), ("La calamita attira il ferro ma non la plastica.", .attira, ["calamita", "ferro"]), ("Il sapone si attacca al grasso.", .attacca, ["sapone", "grasso"]),
        ("La crosta protegge la ferita dai batteri.", .copre, ["ferita", "crosta"]), ("Il freddo stringe i vasi sanguigni.", .stringe, ["vasi sanguigni", "freddo"]), ("Il ghiaccio si espande nel tubo.", .allarga, ["ghiaccio"]),
        ("Il Sole riscalda la terraferma.", .scalda, ["terraferma", "Sole"]), ("Il sudore raffredda la pelle.", .raffredda, ["pelle", "sudore"]), ("Il rumore fa vibrare il timpano.", .vibra, ["timpano", "rumore"]), ("La Luna gira intorno alla Terra.", .gira, ["Luna", "Terra"]),
        ("Il lievito produce anidride carbonica.", .nasce, ["anidride carbonica", "lievito"]), ("L'acido scioglie il cibo.", .svanisce, ["cibo", "acido"]), ("La foglia si stacca dal ramo.", .stacca, ["foglia", "ramo"]), ("Le radici assorbono l'acqua.", .viaggia, ["acqua", "radici"]),
    ]
    for (f, a, nomi) in casi { let p = LettoreSchema(f).proposte().first?.passo; ok("verbo: \(f)", p?.azione == a && Set(p?.nomi ?? []) == Set(nomi), "\(p.map(LettoreSchema.dice) ?? "niente")") }
    ok("verbo: \"calore lega proteine\" non lega il calore", LettoreSchema("Il calore lega le proteine.").proposte().first?.passo.voci == ["proteine"])
    let passi = { (f: String) in LettoreSchema(f).proposte().map(\.passo) }
    ok("la candela si spegne: la candela non sparisce", !passi("Quando la cera finisce, la candela si spegne da sola.").contains { $0.azione == .svanisce && $0.cosa == "candela" })
    ok("il fuoco si spegne: sparisce", passi("Il fuoco si spegne subito.").first?.azione == .svanisce)
    ok("seguire una strada non e' una fila di passaggi", !passi("Questi segnali guidano altre formiche a seguire il percorso fino al cibo.").contains { $0.azione == .passaggi })
    ok("seguire le istruzioni si'", passi("Il computer segue le istruzioni.").contains { $0.azione == .passaggi })
    ok("chi apre non e' chi passa", !passi("Le cellule aprono i canali del sodio.").contains { $0.azione == .apre && $0.cosa?.hasPrefix("cellule") == true })
    ok("\"la fa evaporare\" da solo non dice che cosa", !passi("Il calore la fa evaporare molto velocemente.").contains { $0.azione == .fa && $0.a == nil })
    for (f, v) in [("Così la pelle fresca permette al serpente di muoversi meglio.", "permette al"), ("Il vestibolo interno rileva i movimenti.", "rileva"), ("La struttura parzialmente vuota rende la pianta leggera.", "rende")] { let p = passi(f).first { $0.azione == .fa }; ok("l'aggettivo non sta col verbo: \(v)", p?.porta == v, "\(p as Any)") }
    ok("l'avverbio in fondo si toglie", passi("La carta prende fuoco facilmente.").first?.porta == "prende fuoco")
    ok("in superficie: verso l'alto", passi("Questa roccia viene eruttata in superficie dal vulcano.").first { $0.azione == .viaggia }?.esito == .su)
    ok("sulla superficie: dall'alto", passi("La luce arriva sulla superficie del mare.").first { $0.azione == .viaggia }.map { $0.esito == nil } == true)
    ok("un nome tagliato non resta con l'apostrofo", passi("La faglia di Sant'Andrea è un margine sismico.").allSatisfy { !$0.nomi.contains { $0.hasSuffix("'") } })
    ok("verbo: \"lontana dalla Luna\" non e' da dove parte", !LettoreSchema("Un innalzamento si crea nella parte della Terra lontana dalla Luna.").proposte().contains { $0.passo.da == "Luna" })
}
