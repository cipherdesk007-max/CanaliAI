import Foundation

// Le fonti di una domanda "perche'": quale frase risponde, il testo delle voci col loro formato, e quante richieste si fanno.
private func fatto(_ t: String, _ titolo: String = "x", art: Int = 0, i: Int = 0) -> Grounding.Fact { .init(title: titolo, text: t, article: art, index: i, url: "u\(art)") }
func provaFontiMotivo() async {
    let v = Risposta("Perché le foglie sono verdi?")
    ok("risponde: dice perche' sono verdi", v.risponde(fatto("Le piante sono verdi dal momento che la clorofilla assorbe le lunghezze d'onda della luce complementari del verde.", "Verde")) && v.risponde(fatto("La clorofilla rende verdi le foglie degli alberi.", "Clorofilla")) && v.risponde(fatto("Poiché la clorofilla riflette la luce verde, le foglie ci appaiono verdi.", "Foglia")))
    ok("non risponde: nomina il verde e un motivo d'altro", !v.risponde(fatto("Le piante verdi sono autotrofe, il che significa che non ottengono il cibo da altri esseri viventi, ma lo producono attraverso la fotosintesi.", "Foglia")) && !v.risponde(fatto("Le foglie sono verdi.", "Foglia")))
    let c = Risposta("Perché la Terra ha un campo magnetico?")
    ok("campo magnetico: la causa, non una conseguenza", c.risponde(fatto("Il campo magnetico della Terra è generato dal moto del ferro fuso, dovuto alla convezione.", "Dinamo")) && c.risponde(fatto("Il campo magnetico della Terra è dovuto ai moti convettivi del ferro liquido nel nucleo esterno.", "Nucleo")) && !c.risponde(fatto("A causa di queste differenza di posizione i meridiani geografici non sono paralleli alle linee di forza del campo magnetico della Terra.", "Polo nord")))
    let i = Risposta("Perché il virus dell'influenza cambia ogni anno?")
    ok("influenza: la Spagnola non risponde", !i.risponde(fatto("L’agente causale della Spagnola appartiene alla famiglia dei virus dell’influenza A, la stessa che si evolve provocando la classica influenza stagionale.", "Influenza spagnola")) && i.risponde(fatto("I virus dell'influenza cambiano di continuo a causa di mutazioni casuali del loro RNA.", "Orthomyxoviridae")))
    ok("parole intere: 'dura' non e' 'durante', 'ride' non e' 'riduce'", !Concetto.di("Perché il diamante è duro?")[1].tocca("durante") && Concetto.di("Perché il diamante è duro?")[1].tocca("durezza") && !Concetto.di("Perché la gente ride?").last!.tocca("riduce"))
    let w = "<!-- x -->{{Tassobox|a={{b|c}}}}\nLa '''foglia''' è verde per la [[clorofilla|clorofilla ''a'']].<ref name=\"a\">{{cita web|x}}</ref> Pesa {{M|3|u=g}} e misura {{ignoto|9}} metri.\n{| class=x\n| a || b\n|}\n* Una voce di elenco.\n[[File:x.jpg|thumb|Una [[Foglia]] verde]]\n== Note ==\n", p = Wikitesto.leggi(w)
    ok("testo della voce: pulito, coi collegamenti", p.testo.contains("La foglia è verde per la clorofilla a. Pesa 3 g e misura \(Wikitesto.segno) metri.") && !p.testo.contains("thumb") && !p.testo.contains("||") && !p.testo.contains("cita") && p.legami.contains { $0.voce == "clorofilla" && $0.detto == "clorofilla ''a''" || $0.detto == "clorofilla a" }, "\(p)")
    // la rete finta: la ricerca trova una pagina che non risponde e rimanda alla voce giusta
    actor Conta { var n: [String] = []; func piu(_ s: String) { n.append(s) } }
    let conta = Conta(), dir = FileManager.default.temporaryDirectory.appendingPathComponent("cass-\(UUID().uuidString)")
    func pag(_ t: String, _ x: String) -> [String: Any] { ["title": t, "ns": 0, "index": 1, "revisions": [["slots": ["main": ["content": x]]]]] }
    let riempi = String(repeating: "Questa frase serve solo a riempire la pagina di prova con parole che non dicono niente. ", count: 4)
    let rete = ReteFonti(cassetto: Cassetto(dir), scarica: { q in
        let u = q.url!.absoluteString; await conta.piu(u)
        let pagine = u.contains("generator=search") ? [pag("Foglia", "La foglia verde contiene la [[clorofilla]], che permette la fotosintesi alla pianta.\n" + riempi)] : [pag("Clorofilla", "La clorofilla è un pigmento delle piante.\n Le foglie sono verdi perché la clorofilla assorbe la luce rossa e quella blu.\n" + riempi)]
        return (200, ["content-type": "application/json"], try JSONSerialization.data(withJSONObject: ["query": ["pages": pagine]]))
    })
    let a = await Approfondisci.cerca("Perché le foglie sono verdi?", libreria: [], rete: rete), chieste = await conta.n
    ok("dalla foglia alla clorofilla in due richieste", a.contains { $0.text.contains("sono verdi perché la clorofilla") } && chieste.count == 2 && chieste[1].contains("lorofilla"), "\(a.map(\.text)) \(chieste)")
    // "troppo occupata" non resta su disco
    let conta2 = Conta(), dir2 = FileManager.default.temporaryDirectory.appendingPathComponent("cass-\(UUID().uuidString)"), u = URL(string: "https://it.wikipedia.org/w/api.php?x=1")!
    let occupata = ReteFonti(cassetto: Cassetto(dir2), attesaMassima: 0.3, scarica: { _ in await conta2.piu("x"); return (200, [:], Data((await conta2.n.count <= 2 ? #"{"error":{"code":"cirrussearch-too-busy-error"}}"# : #"{"query":{}}"#).utf8)) })
    var primo = false; if case .failure = await occupata.prendi(u, modo: .api, durata: 600) { primo = true }
    var poi = false; if case .success = await occupata.prendi(u, modo: .api, durata: 600) { poi = true }
    ok("troppo occupata: si riprova una volta, e non resta su disco", primo && poi)
    try? FileManager.default.removeItem(at: dir); try? FileManager.default.removeItem(at: dir2)
    let mie = Array(Approfondisci.ricerche("Perché le foglie sono verdi?"))
    ok("ricerche: soggetto e fenomeno, poi il fenomeno col suo nome", mie.first == "foglie verdi colore" && mie.count == 2 && mie[1].contains("pigmento"), "\(mie)")
}
func provaDomande() {
    ok("un'app non spiega", SceltaFatti.opere([Grounding.Fact(title: "Lente di ingrandimento", text: "Lente di ingrandimento (già Magnifier), è un'app per l'ingrandimento dello schermo.", article: 3, index: 0, url: "")]) == [3])
    let v = Risposta("Come fanno gli uccelli a volare?"), film = [Grounding.Fact(title: "Anche gli uccelli uccidono", text: "Anche gli uccelli uccidono è un film del regista Robert Altman.", article: 0, index: 0, url: ""), .init(title: "Anche gli uccelli uccidono", text: "Il giovane costruisce ali da uccelli che gli permettono di volare sopra lo stadio.", article: 0, index: 1, url: "")]
    ok("un film non spiega", v.migliori(film).isEmpty)
    let z = Risposta("Perché le zanzare pungono?"), frase = "Le zanzare pungono perché le femmine hanno bisogno delle proteine del sangue per le uova."
    ok("si smette di cercare solo nella voce giusta", z.trovata([.init(title: "Zanzara", text: frase, article: 0, index: 3, url: "")]) && !z.trovata([.init(title: "Chikungunya", text: frase, article: 0, index: 3, url: "")]))
    let rb = Risposta("Perché i batteri resistono agli antibiotici?"), virus = Grounding.Fact(title: "Virus (Resistenza)", text: "La resistenza dei virus ai farmaci è dovuta alla rapidità con cui cambiano.", article: 0, index: 0, url: ""), batt = Grounding.Fact(title: "Batterio (Resistenza)", text: "La resistenza dei batteri ai farmaci è dovuta alla rapidità con cui cambiano.", article: 0, index: 0, url: "")
    ok("la stessa cosa in un altro soggetto vale meno", (rb.voto(batt) ?? 0) > (rb.voto(virus) ?? 0) + 0.5, "\(rb.voto(batt) ?? 0) \(rb.voto(virus) ?? 0)")
    ok("parole simili", Concetto.simile("metallo", "metalli") && !Concetto.simile("metallo", "meta") && Concetto.di("Come fanno gli uccelli a volare?").map(\.parola) == ["uccelli", "volare"], "\(Concetto.di("Come fanno gli uccelli a volare?").map(\.parola))")
    let carie = Risposta("Perché vengono le carie ai denti?"), voce = { Grounding.Fact(title: "Carie dentaria", text: $0, article: 0, index: 0, url: "") }
    let rimedio = carie.voto(voce("Il fluoro blocca le vie metaboliche dei batteri responsabili della carie e serve a ridurre l'adesività sulle superfici dentarie.")) ?? 0, causa = carie.voto(voce("Le carie sono malattie dei denti causate da batteri che producono acidi.")) ?? 0
    ok("il rimedio non e' il motivo", causa > rimedio && causa >= Risposta.basta, "\(causa) \(rimedio)")
    ok("titoli al singolare", Approfondisci.singolari("lividi").contains("livido") && Approfondisci.singolari("foglie").contains("foglia") && Approfondisci.singolari("banche").contains("banca"))
    for (q, f) in [("Perché le foglie sono verdi?", "verdi"), ("Perché i batteri resistono agli antibiotici?", "resistono"), ("Perché la Terra ha un campo magnetico?", "magnetico"), ("Perché l'olio non si mescola con l'acqua?", "mescola"), ("Come fa una lente a ingrandire?", "ingrandire"),
                   ("Perché il virus dell'influenza cambia ogni anno?", "cambia"), ("Perché il metallo sembra più freddo del legno?", "freddo"), ("Perché l'aria umida pesa meno?", "pesa"), ("Perché la febbre alza la temperatura del corpo?", "alza")] {
        ok("che cosa si chiede: \(f)", Risposta(q).fine?.parola == f && !Risposta(q).origine, "\(Risposta(q).fine?.parola ?? "nil") \(Risposta(q).concetti.map(\.parola))")
    }
    for q in ["Come si formano le nuvole?", "Perché ci vengono i crampi?", "Perché esistono i fusi orari?"] { ok("si chiede come nasce: \(q)", Risposta(q).origine, "\(Risposta(q).fine?.parola ?? "")") }
    // come si forma: non quello che la cosa provoca, ne' da che cosa dipende la sua forma
    let g = Risposta("Come si forma la grandine?")
    ok("si forma: solo chi dice come nasce", g.risponde(fatto("La grandine si forma quando le gocce d'acqua congelano dentro le nubi temporalesche.", "Grandine")) && !g.risponde(fatto("La grandine provoca danni ai raccolti e genera un forte rumore sui tetti.", "Grandine")) && !g.risponde(fatto("La forma del chicco di grandine dipende dalla temperatura e dal vento.", "Grandine")))
    // la voce di un caso solo non spiega la cosa in generale, a meno che non si chieda proprio quello
    let aereo = Risposta("Come fanno gli aquiloni a volare?")
    ok("un caso solo non spiega", aereo.casoSolo("Volo Malaysia Airlines 370") && aereo.casoSolo("Disastro aereo di Tenerife") && !aereo.casoSolo("Resistenza agli antibiotici") && !aereo.casoSolo("Marte (astronomia)") && Risposta("Perché gli pneumatici sono neri?").casoSolo("Filippo Neri") && !Risposta("perché la via lattea brilla?").casoSolo("Via Lattea") && !aereo.casoSolo("Marte") && !Risposta("Perché cadde il volo Malaysia Airlines 370?").casoSolo("Volo Malaysia Airlines 370"))
    let testa = Risposta("Perché viene il mal di mare?")
    ok("due parole, una cosa sola", testa.insieme?.nome == "mal di mare" && testa.risponde(fatto("Il mal di mare è causato dal contrasto fra quello che vedono gli occhi e quello che sente l'orecchio.", "Cinetosi")) && !testa.risponde(fatto("Il mare è agitato a causa del vento, e chi sta male resta a terra.", "Mare")), "\(testa.insieme?.nome ?? "") \(testa.concetti.map(\.parola))")
    ok("'hanno bisogno di': si chiede della cosa che serve", Risposta("Perché i pesci hanno bisogno di ossigeno?").fine?.parola == "ossigeno", Risposta("Perché i pesci hanno bisogno di ossigeno?").fine?.parola ?? "")
    ok("'la loro' senza nessuno prima", Frasi.senzaSenso("La loro struttura è molto precisa.", prima: nil) && Frasi.senzaSenso("La loro struttura è molto precisa.", prima: "Come si forma la grandine?") && !Frasi.senzaSenso("La loro coda è fatta di gas.", prima: "Perché le comete hanno la coda?") && !Frasi.senzaSenso("Il suo colore viene dal ferro.", prima: "Perché Marte è rosso?"))
}
