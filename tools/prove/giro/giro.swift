import Foundation

/// Modello finto: una coda di risposte per agente; quello che gli si chiede resta scritto.
actor Finto {
    var code: [String: [String]], chieste: [(String, String)] = []
    init(_ c: [String: [String]]) { code = c }
    func rispondi(_ a: String, _ p: String) -> String { chieste.append((a, p)); var q = code[a] ?? []
        // il Controllore, se la prova non dice altro, conferma tutte le frasi
        if a == "Controllore", q.isEmpty { return p.split(separator: "\n").filter { $0.hasPrefix("F") }.map { $0.prefix { $0 != ")" } + ") SI" }.joined(separator: "\n") }
        let r = q.isEmpty ? "" : q.removeFirst(); code[a] = q; return r }
    func quante(_ a: String) -> Int { chieste.filter { $0.0 == a }.count }
    func ultima(_ a: String) -> String { chieste.last { $0.0 == a }?.1 ?? "" }
}
let schedeBuone = """
Ecco le schede:
S1 | finestrino di un aereo | numero di lastre | 3 | lastre | - | [1]
S2 | aria in cabina | pressione | 75262 | Pa | in quota | [3]
S3 | aria fuori | pressione | 22632 | Pa | in quota | [3]
S4 | buco nella lastra di mezzo | lascia passare l'aria, stessa pressione sui due lati | - | - | - | [4]
S5 | lastra esterna | prende tutta la spinta dell'aria | - | - | - | [5]
S6 | buco | fa uscire l'umidità, il vetro si appanna meno | - | - | - | [6]
S7 | lastra che tocca il passeggero | protegge dai graffi | - | - | - | [2]
P | si | [4]
"""
let catena = """
R Il buco tiene a riposo la lastra di mezzo, che resta di riserva.
M finestrino, lastre
1 Il finestrino è fatto di 3 lastre | S1
2 L'aria in cabina ha più pressione di quella fuori | S2 S3
3 Il buco nella lastra di mezzo lascia passare l'aria | S4
4 Tutta la spinta arriva sulla lastra esterna | S5
"""
let copione = """
A1 causa: non è un vetro solo, sono tre lastre | scena: finestrino = lastre modello=finestrino_aereo foro=lastra.mezzo
F1 Perché il finestrino dell'aereo ha un buco?
finestrino | finestrino.insieme | avvicina | prima: lontano | dopo: riempie lo schermo | intero
buco | finestrino.foro | avvicina | prima: un puntino | dopo: enorme | macro
F2 Non è un vetro solo: sono {S1}, una dietro l'altra. | S1
3 | finestrino.insieme | apre | prima: un blocco | dopo: pezzi staccati | esploso
F3 Quella che tocchi tu protegge solo dai graffi. | S7
graffi | finestrino.lastra.graffi | graffia con_cosa=chiave | prima: liscia | dopo: un graffio lungo | macro
A2 causa: dentro c'è più pressione che fuori | scena: finestrino
F4 In cabina l'aria ha una pressione di {S2}, fuori molta meno. | S2
pressione | finestrino.aria.dentro | spinge su=lastra.esterna | prima: aria ferma | dopo: preme | sezione
fuori | finestrino.aria.fuori | svuota livello=0.3 | prima: uguale | dopo: molta meno | sezione
F5 E quell'aria spinge forte sulla lastra esterna. | S5
spinge | finestrino.lastra.esterna | carica sforzo=1 piega=si | prima: dritta | dopo: piegata | sezione
A3 causa: il buco pareggia la pressione | scena: finestrino
F6 Il buco sta nella lastra di mezzo, e lascia passare l'aria. | S4
passare | finestrino.aria.dentro | attraversa attraverso=foro | prima: vuoto | dopo: passa dal foro | macro
F7 Così la pressione è uguale sui due lati, e quella lastra riposa. | S4
riposa | finestrino.lastra.mezzo | scarica | prima: accesa | dopo: grigia | sezione
A4 causa: la lastra di mezzo è la riserva | scena: finestrino
F8 E se la lastra esterna si rompe? Quella di mezzo resta di riserva. | S5
rompe | finestrino.lastra.esterna | incrina | prima: intera | dopo: crepa | intero
riserva | finestrino.lastra.mezzo | carica sforzo=1 | prima: ferma | dopo: prende la spinta | sezione
F9 Dal buco esce anche l'umidità, e il vetro si appanna meno. | S6
esce | finestrino.appannamento | asciuga | prima: appannato | dopo: limpido | medio
F10 Ecco a cosa serve il buco: tiene a riposo la lastra di riserva. | S4
serve | finestrino.insieme | chiude | prima: staccate | dopo: un finestrino | esploso
"""
let D = "Perché il finestrino dell'aereo ha un buco?"
func giro(_ f: Finto) -> Giro { Giro(catalogo: catalogo, controllo: controllo, chiedi: { a, _, p, _ in await f.rispondi(a, p) }) }
func lavoro(_ d: String = D, _ fonti: [Giro.Fonte] = fontiFinestrino) -> Giro.Lavoro { .init(id: "prova-1", seme: 7, domanda: d, fonti: fonti) }
func prova(_ c: [String: [String]], _ l: Giro.Lavoro = lavoro()) async -> (Result<Giro.Lavoro, ErroreGiro>, Finto) {
    let f = Finto(c)
    do { return (.success(try await giro(f).scrivi(l) { _ in }), f) } catch let e as ErroreGiro { return (.failure(e), f) } catch { return (.failure(.nonRiuscito("ALTRO \(error)")), f) }
}
func senza(_ r: Result<Giro.Lavoro, ErroreGiro>) -> String { if case .failure(let e) = r { return e.localizedDescription }; return "" }

func provaGiro() async {
    let buono = ["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione]]
    // 1. tutto buono: tre domande e basta
    let (r, f) = await prova(buono)
    let l = try? r.get(), s = l?.scena
    ok("giro buono", s != nil, senza(r))
    guard let s, let l else { return }
    let e = controllo.controlla(file: try! s.json(), tempi: try! TempiScena.stima(s).json())
    ok("scena valida anche per la forma", !e.contains(where: \.blocca), "\(e.filter(\.blocca))")
    ok("quattro domande in tutto", await f.chieste.map(\.0) == ["Notaio", "Spiegatore", "Autore", "Controllore"])
    ok("tutte provate", l.tutteProvate && l.citate?["F6"] == ["S4"], "\(l.dubbi ?? [:]) \(l.citate ?? [:])")
    ok("numero dalla scheda", s.frasi[1].testo == "Non è un vetro solo: sono 3 lastre, una dietro l'altra." && s.frasi[3].testo.contains("75.262 Pa") && s.frasi[3].detto.contains("75.262 pascal"), s.frasi[3].testo + " / " + s.frasi[3].detto)
    ok("solo schede usate e con valore", s.fatti.map(\.id) == ["S1", "S2"], "\(s.fatti.map(\.id))")
    ok("etichetta col fatto", s.frasi[1].immagini[0].etichette.first?.fatto == "S1")
    ok("tagli dal codice", s.frasi[0].immagini.map(\.taglio) == ["frase", "parola"] && s.atti.map(\.continua) == [false, true, true, true])
    ok("aspetto dal contenuto", s.aspetto.tinta == "arancio", "\(s.aspetto)")
    if let o = ProcessInfo.processInfo.environment["GIRO_SCENA"] { try! s.json().write(to: URL(fileURLWithPath: o + "/uscita.scena.json")); try! TempiScena.stima(s).json().write(to: URL(fileURLWithPath: o + "/uscita.tempi.json")) }

    // 2. righe rotte: si richiedono solo quelle
    let rotto = copione.replacingOccurrences(of: "passare | finestrino.aria.dentro | attraversa attraverso=foro", with: "passare | finestrino.aria.dentro | esplode").replacingOccurrences(of: "esce | finestrino.appannamento | asciuga | prima: appannato | dopo: limpido | medio", with: "vapore | finestrino.appannamento | asciuga")
    let (r2, f2) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [rotto, "17) passare | finestrino.aria.dentro | attraversa attraverso=foro | prima: vuoto | dopo: passa | macro\n25) esce | finestrino.appannamento | asciuga | prima: appannato | dopo: limpido | medio"]])
    let u = await f2.ultima("Autore")
    ok("due righe rotte rifatte", (try? r2.get().scena?.immagini.count) == s.immagini.count, senza(r2) + ((try? r2.get().note.joined(separator: " / ")) ?? "") + u.suffix(900))
    ok("chieste solo quelle, con gli ammessi", u.contains("esplode non esiste; per aria.dentro: ") && u.components(separatedBy: "   errore:").count == 3)
    // restano rotte: quella immagine sparisce se l'atto regge, e lo si dice
    let (r3, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [rotto.replacingOccurrences(of: "vapore |", with: "esce |"), "boh", "", "niente"]])
    ok("riga irrecuperabile", (try? r3.get()) != nil ? (try! r3.get()).note.contains { $0.contains("messa dal codice") } : senza(r3).contains("Non sono riuscito"), senza(r3))

    // 3. numeri inventati o scambiati nel testo
    let (r4, f4) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione.replacingOccurrences(of: "una pressione di {S2}, fuori molta meno. | S2", with: "una pressione di 900 chili, fuori molta meno."), "10) F4 In cabina l'aria ha una pressione di {S2}, fuori molta meno. | S2"]])
    let u4 = await f4.ultima("Autore")
    ok("numero inventato rifiutato", await f4.ultima("Autore").contains("900") && (try? r4.get().scena?.frasi[3].testo.contains("75.262")) == true, senza(r4) + u4.suffix(500))
    let (r5, f5) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione.replacingOccurrences(of: "In cabina l'aria ha una pressione di {S2}, fuori molta meno. | S2", with: "Le lastre del finestrino sono 75262. | S2"), "", ""]])
    ok("numero scambiato rifiutato", await f5.quante("Autore") > 1 && (try? r5.get().scena?.frasi.contains { $0.testo.contains("75262") || $0.testo.contains("75.262") }) != true, senza(r5))

    // 4. vuote, inventate, fuori catalogo
    let (r6, f6) = await prova(["Notaio": ["", ""]])
    ok("Notaio vuoto: si ferma", senza(r6).contains("solo 0 fatti"), senza(r6)); ok("ma riprova una volta", await f6.quante("Notaio") == 2)
    let (r7, _) = await prova(["Notaio": ["S1 | aria | pressione | 999 | Pa | - | [3]\nS2 | aria | pressione | 888 | Pa | - | [3]\nS3 | x | y | 7 | kg | - | [1]", "S1 | aria | pressione | 777 | Pa | - | [3]"]])
    ok("fatti tutti inventati: si ferma", senza(r7).contains("solo 0 fatti"), senza(r7))
    let (r8, f8) = await prova([:], lavoro("Perché il ghiaccio galleggia?", [.init(titolo: "Ghiaccio", testo: "Il ghiaccio galleggia.", url: "https://example.org")]))
    ok("fuori catalogo, senza accendere il modello", senza(r8).hasPrefix("Non so mostrare ghiaccio. Posso mostrare: ") && senza(r8).contains("finestrino"), senza(r8)); ok("nessuna domanda", await f8.chieste.isEmpty)
    let (r9, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena.replacingOccurrences(of: "M finestrino, lastre", with: "M motore a reazione")]])
    ok("cosa da vedere fuori catalogo", senza(r9).hasPrefix("Non so mostrare motore a reazione"), senza(r9))
    let (r10, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": ["NON SO: il pilota"]])
    ok("l'Autore dice che non sa", senza(r10).hasPrefix("Non so mostrare il pilota"), senza(r10))
    let (r11, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione.replacingOccurrences(of: "finestrino = lastre", with: "finestrino = cubo_astratto"), "", ""]])
    ok("costruttore inventato: vale quello dell'elenco", (try? r11.get().scena?.soggetti.values.map(\.costruttore)) == ["lastre"], senza(r11))
    // il copione vero di un 4B: forma copiata male, tutto su una riga, parti a meta'
    let vero = """
    A1 causa: perche' succede | scena: finestrino_aereo=parametro=lastre | piano: esploso
    F1 Perché il finestrino dell'aereo ha un buco? | S1 | finestrino_aereo | costruzione | 3 lastre | prima: allontana | dopo: sorvola | piano: esploso
    F2 Il finestrino è fatto di {S1}, una dietro l'altra. | S1 | lastra.mezzo | accende | prima: spenta | dopo: accesa | piano: esploso
    F3 La lastra che tocca il passeggero protegge le altre dai graffi. | S7 | lastra.graffi | graffia | prima: liscia | dopo: graffiata | macro
    F4 Tutta la spinta dell'aria arriva sulla lastra esterna. | S5 | aria.dentro | spinge | prima: ferma | dopo: spinge | sezione
    F5 Il buco nella lastra di mezzo lascia passare l'aria. | S4 | buco | funzione | prima: accende | dopo: sorvola | macro
    F6 Così la pressione è la stessa sui due lati di quella lastra. | S4
    F7 Se la lastra esterna si rompe, quella di mezzo resta di riserva. | S5 | lastra.esterna | incrina | prima: intera | dopo: rotta | medio
    F8 Dal buco esce anche l'umidità, e il vetro si appanna meno. | S6 | vetro | asciuga | prima: appannato | dopo: pulito | medio
    F9 Il buco tiene a riposo la lastra di riserva. | S4 | lastra.mezzo | scarica | prima: tesa | dopo: a riposo | medio
    """
    let solo = RigaCopione.copione("A1 domanda: Perché si vede l'arcobaleno?\nprisma | prisma.insieme | sorvola | prima: grigio | dopo: colori | intero\nA2 causa: la luce viene rifratta nella goccia\nprisma | prisma.vetro | accende | prima: spento | dopo: acceso | macro")
    ok("frasi scritte al posto delle cause: si leggono", solo.compactMap { if case .frase(let t, _) = $0.tipo { t } else { nil } } == ["Perché si vede l'arcobaleno?", "La luce viene rifratta nella goccia."], "\(solo)")
    ok("un'ipotesi non diventa certezza", Giro.rovesciata("Gli anelli si disperderanno.", "In pochi milioni di anni gli anelli dovrebbero disperdersi.") != nil && Giro.rovesciata("Probabilmente gli anelli si disperderanno.", "In pochi milioni di anni gli anelli dovrebbero disperdersi.") == nil)
    let nove = RigaCopione.raggruppa(RigaCopione.copione((1...9).map { "A\($0) causa: la causa vera | scena: x = lastre\nF\($0) Frase numero di prova. | S1" }.joined(separator: "\n")))
    ok("un atto per frase: si uniscono, nessuna frase persa", nove.filter { if case .atto = $0.tipo { true } else { false } }.count == 5 && nove.filter { if case .frase = $0.tipo { true } else { false } }.count == 9)
    let (r11b, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [vero, "", ""]])
    let sv = try? r11b.get().scena
    ok("copione di un modello piccolo: si aggiusta", sv?.frasi.count == 9 && (sv?.atti.count ?? 0) >= 3 && sv?.atti.allSatisfy { !$0.immagini.isEmpty } == true && sv?.immagini.contains { $0.parte == "lastre.foro" } == true, senza(r11b) + "\(sv?.immagini.map { "\($0.parola)|\($0.parte)|\($0.evento)" } ?? []) \((try? r11b.get().note) ?? [])")
    let (r12, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": ["MANCA: quanto pesa l'aria"]])
    ok("manca un fatto", senza(r12).contains("quanto pesa l'aria"))
    let (r13, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena.replacingOccurrences(of: "di riserva.", with: "di riserva da 1954."), catena], "Autore": [copione]])
    ok("risposta con numero inventato rifatta", (try? r13.get().spiegazione?.risposta.contains("1954")) == false, senza(r13))
    // premessa
    let (r14, _) = await prova(["Notaio": [schedeBuone.replacingOccurrences(of: "P | si | [4]", with: "P | non si dice")]], lavoro("Perché il finestrino cambia colore quando dorme il pilota?"))
    ok("premessa senza prova", senza(r14).contains("non trovo conferma"), senza(r14))

    // 5. copione tagliato a meta': si chiede solo il resto
    let meta = copione.components(separatedBy: "\nA3 ")
    let (r15, f15) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [meta[0], "A3 " + meta[1]]])
    ok("continua da dove si e' fermato", (try? r15.get().scena?.frasi.count) == 10, senza(r15)); ok("con una domanda in piu'", await f15.quante("Autore") == 2)

    // 5 bis. ogni frase poggia su una scheda
    let inventata = copione.replacingOccurrences(of: "F9 Dal buco esce anche l'umidità, e il vetro si appanna meno. | S6", with: "F9 Il pilota esce spesso a controllare il motore. | S6")
    let (b1, fb1) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [inventata, "24) F9 Dal buco esce l'umidità e il vetro si appanna meno. | S6"]])
    let ub = await fb1.ultima("Autore")
    ok("frase senza scheda che la regga: rifatta", ub.contains("non lo dicono le schede") && (try? b1.get().tutteProvate) == true, senza(b1) + ub.suffix(300))
    let (b2, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione.replacingOccurrences(of: "protegge solo dai graffi. | S7", with: "protegge solo dai graffi. | S1")]])
    ok("scheda sbagliata: il codice mette quella giusta", (try? b2.get().citate?["F3"]) == ["S7"], senza(b2) + "\((try? b2.get().citate) ?? [:])")
    let tutti = (1...10).map { "F\($0)) SI" }
    func voto(_ no: [Int: String]) -> String { tutti.enumerated().map { no[$0.offset + 1] ?? $0.element }.joined(separator: "\n") }
    let (b3, fb3) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione], "Controllore": [voto([9: "F9) NO | non dice che esce sempre"]), "F9) SI"], "Riparatore": ["F9) Dal buco esce l'umidità, così il vetro si appanna meno."]])
    let vb3 = await fb3.ultima("Controllore")
    ok("bocciata, riscritta, confermata", (try? b3.get().scena?.frasi[8].testo) == "Dal buco esce l'umidità, così il vetro si appanna meno." && (try? b3.get().tutteProvate) == true && vb3.contains("F9)") && !vb3.contains("F3)"), senza(b3))
    let (b4, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione], "Controllore": [voto([9: "F9) NO | altro"]), "F9) NO"], "Riparatore": ["F9) Dal buco esce l'umidità e il vetro si appanna meno."]])
    ok("bocciata due volte: tolta e detto", (try? b4.get().scena?.frasi.count) == 9 && (try? b4.get().tutteProvate) == true && (try? b4.get().note.contains { $0.contains("la fonte non lo dice") }) == true, senza(b4))
    let (b5, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione], "Controllore": [voto([10: "F10) NO | altro"])], "Riparatore": [""]])
    ok("la risposta non si toglie: resta il dubbio, niente pilota automatico", (try? b5.get().scena?.frasi.count) == 10 && (try? b5.get().dubbi?["F10"]) == "altro" && (try? b5.get().tutteProvate) == false, senza(b5))
    // risposta vera di un modello: ricopia il numero dell'esempio ("F3) F2) SI")
    let (b7, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione], "Controllore": [tutti.map { $0.replacingOccurrences(of: ") ", with: ") F2) ") }.joined(separator: "\n")]])
    ok("numero dell'esempio ricopiato: la risposta vale lo stesso", (try? b7.get().tutteProvate) == true, senza(b7))
    let (b6, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione], "Controllore": ["boh", ""], "Riparatore": [""]])
    ok("Controllore muto: non e' un si'", (try? b6.get().tutteProvate) != true)
    ok("contrari", Giro.rovesciata("Fuori c'è più pressione", "all'esterno la pressione è molto meno") != nil && Giro.rovesciata("Il ghiaccio è meno denso", "il ghiaccio è meno denso dell'acqua") == nil && Giro.rovesciata("L'altro lato ha sale", "la bassa marea scende") == nil)
    let lib = ["Il cielo è una volta.", "Il blu è un colore.", "Il cielo si vede blu perché l'aria diffonde di più la luce blu.", "Nel 1871 Rayleigh studiò il cielo.", "Il cielo di notte è nero.", "Il mare è vasto perché sì."].enumerated().map { Grounding.Fact(title: "Cielo", text: $1, article: 0, index: $0, url: "") }
    ok("prima il motivo", SceltaFatti.scegli(lib, domanda: "Perché il cielo è blu?", limite: 2).contains { $0.text.contains("diffonde") } && SceltaFatti.haIlMotivo(lib) && !SceltaFatti.haIlMotivo(Array(lib.prefix(2))))

    // 6. ripresa: dopo un'interruzione non si rifa' il gia' fatto
    let dir = try! CartellaGiro(FileManager.default.temporaryDirectory.appendingPathComponent("giro-\(UUID().uuidString)"))
    defer { try? FileManager.default.removeItem(at: dir.url) }
    let f16 = Finto(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [copione]])
    struct Spento: Error {}
    do { _ = try await giro(f16).scrivi(lavoro()) { l in try dir.salva(l); if l.spiegazione != nil { throw Spento() } } } catch {}
    ok("fermato dopo la spiegazione", dir.lavoro?.spiegazione != nil && dir.lavoro?.scena == nil)
    let ripreso = try? await giro(f16).scrivi(dir.lavoro!) { try dir.salva($0) }
    ok("ripreso", ripreso?.scena != nil); ok("senza rifare Notaio e Spiegatore", await f16.chieste.map(\.0) == ["Notaio", "Spiegatore", "Autore", "Controllore"])
    try! Data("rotto".utf8).write(to: dir.file("lavoro.json")); ok("file rovinato: quel passo si rifa'", dir.lavoro == nil)
    try! dir.salva(l)

    // 7. scheda, conti, riparazione e pezzi con la pagina finta
    let pag = PaginaFinta()
    let f17 = Finto(["Riparatore": ["I3) lastre | finestrino.insieme | seziona | prima: un blocco | dopo: aperto | sezione"]])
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

    let tempi = TempiScena.stima(sc)
    await pag.fermatiDopo(2)
    let a = try? await off.pezzi(tempi, { pag }) { _ in }
    ok("interrotto a meta'", a == nil && dir.c_e("atto-1.mp4") && dir.c_e("atto-2.mp4") && !dir.c_e("atto-3.mp4"))
    await pag.fermatiDopo(99)
    let b = try? await off.pezzi(tempi, { pag }) { _ in }
    ok("ripreso dall'atto 3", b?.1.count == 4); ok("ogni atto scritto una volta", await pag.scritti == ["A1", "A2", "A3", "A4"])
    _ = try? await off.pezzi(tempi, { pag }) { _ in }
    ok("gia' tutto fatto", await pag.scritti.count == 4)
    var t2 = tempi; t2.durata += 0.1
    _ = try? await off.pezzi(t2, { pag }) { _ in }
    ok("tempi cambiati: si rifa'", await pag.scritti.count == 8)
    await pag.bucata(true)
    var t3 = t2; t3.durata += 0.1
    do { _ = try await off.pezzi(t3, { pag }) { _ in }; ok("linea bucata", false) } catch { ok("linea bucata", error.localizedDescription.contains("buchi")) }

    // 8. "cambia questa"
    let c = Compilatore(catalogo, controllo: controllo)
    ok("scelte solo dal catalogo", !c.scelte(sc, "I2").isEmpty && c.scelte(sc, "I2").allSatisfy { x in (try? c.cambia(sc, "I2", scelta: x).get()) != nil || { if case .failure(let p) = c.cambia(sc, "I2", scelta: x) { return p.testo.hasPrefix("Non si puo'") }; return false }() })
    let provate = c.scelte(sc, "I2").filter { (try? c.cambia(sc, "I2", scelta: $0).get()) != nil }.count
    ok("quasi tutte le scelte valide", provate * 10 >= c.scelte(sc, "I2").count * 9, "\(provate) su \(c.scelte(sc, "I2").count)")
    if case .success(let (x, n)) = c.cambia(sc, frase: "F6", testo: "Il foro è nella lastra di mezzo e fa entrare l'aria", schede: l.schede!) { ok("frase riscritta", x.frasi[5].testo.hasSuffix("aria.") && n.count == 1 && !controllo.controlla(x).contains(where: \.blocca), "\(n)") } else { ok("frase riscritta", false) }
    if case .failure(let p) = c.cambia(sc, frase: "F6", testo: "Il foro è largo 12 millimetri", schede: l.schede!) { ok("cifra a mano fermata", p.testo.contains("12")) } else { ok("cifra a mano fermata", false) }
    let (nuova, no) = (try? await giro(Finto(["Riparatore": ["I2) buco | finestrino.lastra.mezzo | accende | prima: grigia | dopo: accesa | macro"]])).ridisegna(l, sc, [("I2", "voglio vedere la lastra accesa")])) ?? (sc, ["I2": "?"])
    ok("richiesta scritta dalla persona", no.isEmpty && nuova.immagini[1].evento == "accende", "\(no)")
    let (uguale, no2) = (try? await giro(Finto(["Riparatore": ["I2) buco | finestrino.drago | vola | prima: a | dopo: bb | macro", "I2) buco | finestrino.drago | vola | prima: aa | dopo: bb | macro"]])).ridisegna(l, sc, [("I2", "metti un drago")])) ?? (nuova, [:])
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
    // il modello cambia domanda e chiude con altro: valgono la tua domanda e la risposta controllata
    let storto = copione.replacingOccurrences(of: "F1 Perché il finestrino dell'aereo ha un buco?", with: "F1 Perché il finestrino si appanna?").components(separatedBy: "F10 ")[0]
    let (rs, _) = await prova(["Notaio": [schedeBuone], "Spiegatore": [catena], "Autore": [storto]])
    if case .success(let x) = rs { let f = x.scena!.frasi.map(\.testo); ok("domanda tua", f.first == D, f.first ?? ""); ok("chiude con la risposta", f.last?.hasPrefix("Il buco tiene a riposo") == true, f.last ?? "") } else { ok("domanda tua", false, senza(rs)) }
    ok("frase corta gia' detta dentro un'altra", Giro.giaDetto("Il sudore evapora.", "Il sudore evapora per abbassare la temperatura.") == 1)
    ok("nega cio' che la fonte non nega", Giro.rovesciata("La lastra di mezzo resta di riserva e non si rompe.", "La lastra di mezzo serve da riserva se quella esterna cede.") != nil)
    ok("correzione di un'idea sbagliata", Giro.rovesciata("Non è un vetro solo: sono 3 lastre.", "Il finestrino ha 3 lastre.") == nil)
    ok("assoluti", Giro.rovesciata("Il buco serve sempre.", "Il buco serve a pareggiare la pressione.") != nil)
    ok("gia' detto", Giro.giaDetto("Il buco lascia passare l'aria.", "Il buco nella lastra di mezzo lascia passare l'aria.") == 1 && Giro.giaDetto("Il vetro si appanna meno.", "Il buco lascia passare l'aria.") == 0)
    let elenco = Grounding.sentences("== Fisiologia ==\nLa sudorazione ha le seguenti funzioni:\ntermoregolazione con evaporazione di acqua;\ncomunicazione con altri mammiferi.\nIl sudore è un liquido secreto dalle ghiandole della pelle umana.")
    ok("elenco della pagina: il motivo non si perde", elenco.first == "La sudorazione ha le seguenti funzioni: termoregolazione con evaporazione di acqua; comunicazione con altri mammiferi." && elenco.count == 2 && SceltaFatti.diceIlMotivo(elenco[0]), "\(elenco)")
    ok("il motivo di un'altra cosa non vale", !SceltaFatti.haIlMotivo([.init(title: "Orologio", text: "Il quarzo vibra perché riceve corrente.", article: 0, index: 0, url: "")], domanda: "Perché il sangue è rosso?"))
    ok("sudiamo, sudore", ScriptParser.sameWord("sudiamo", "sudore") && ScriptParser.sameWord("sudorazione", "sudiamo") && ScriptParser.sameWord("dormiamo", "dormire") && !ScriptParser.sameWord("sudiamo", "sudest") && !ScriptParser.sameWord("ridiamo", "ridurre"))
    ok("voce nei tempi", TempiScena.svelta(40) == nil && 53 / (TempiScena.svelta(53) ?? 1) <= 50 && 23.5 / (TempiScena.svelta(23.5) ?? 1) >= 25)
    ok("occhio", Giro.visto("1. un vetro\n2) una crepa\n- aria") == ["un vetro", "una crepa", "aria"])
}

/// Risponde secondo la sezione 4 del contratto.
actor PaginaFinta: PaginaScena {
    var scena: Scena!, tempi: TempiScena!, liberata = 0, figure = 0, scritti: [String] = [], difetti: [String: String] = [:], sempre = false, resta = 99, buco = false, prima: Scena?
    func metti(_ d: [String: String], sempre s: Bool = false) { difetti = d; sempre = s; prima = nil }
    func fermatiDopo(_ n: Int) { resta = n }
    func bucata(_ b: Bool) { buco = b }
    func esito() -> EsitoPagina { .init(ok: scena != nil, versione: 1, impronta: catalogo.impronta, errori: []) }
    func carica(_ s: Data, _ t: Data) -> EsitoPagina {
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
    struct Spenta: Error {}
    func scrivi(_ a: LineaScena.Atto, in f: URL, avanzamento: @Sendable @escaping (Double) async -> Void) async throws {
        if resta == 0 { try Data("mezzo".utf8).write(to: f); throw Spenta() }
        resta -= 1; scritti.append(a.id); await avanzamento(1); try Data(a.id.utf8).write(to: f)
    }
    func libera() { liberata += 1 }
}
