import Foundation

// Quello che la pagina vera sa fare (catalogo.json dell'app, non quello d'esempio): crediti, eventi che spiegano, inquadrature, righe a schermo.
let vero = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
func provaScene() {
    // un pezzo CC BY: autore, licenza e pagina finiscono nella descrizione, ma solo se si vede
    func scena(_ e: String) -> Scena {
        var s = Scena(id: "x", catalogo: vero.impronta, seme: 1, domanda: "d", risposta: "r", struttura: "", aspetto: .init(tinta: "", luce: "", ritmo: "normale"), fatti: [], soggetti: ["f": .init(costruttore: "lastre", parametri: ["modello": .testo("finestrino_aereo")])], atti: [.init(id: "A1", causa: "c", continua: false)])
        s.atti[0].frasi = [.init(id: "F1", testo: "x", detto: "x", fatti: [])]
        s.atti[0].frasi[0].immagini = [.init(id: "I1", parola: "x", parte: "f.lastra.interna", evento: e, argomenti: [:], prima: "a", dopo: "b", taglio: "frase", vista: .init(piano: "macro", ambiente: "luogo", lato: "tre_quarti", mossa: "entra"))]
        return s
    }
    let d = Attribuzioni.unisci("Perche' il finestrino ha un buco.", vero.crediti(scena("graffia")))
    ok("la chiave di SusanKing e' citata", d.contains("\"Door key\" di SusanKing, CC BY 4.0: https://sketchfab.com/") && d.contains("creativecommons.org/licenses/by/4.0"), d)
    ok("senza la chiave a schermo non si cita", vero.crediti(scena("accende")).isEmpty)
    ok("i crediti dei pezzi sono tutti leggibili e stanno in Crediti e licenze", vero.tuttiICrediti.count == Set(vero.costruttori.values.flatMap { ($0.crediti ?? []).map(\.id) }).count && !vero.tuttiICrediti.isEmpty)
    let pezzi = (try? FileManager.default.contentsOfDirectory(atPath: "CanaliAI/Resources/Scene/modelli")) ?? []
    ok("ogni modello 3D preso da fuori ha il suo credito", pezzi.count == vero.tuttiICrediti.count, "\(pezzi)")
    provaColori(); provaParole(); provaSpiega(); provaSoggettoFonte(); provaVarieta(); provaVerbo(); provaSuoni()
}
extension Compilatore {
    /// Una frase da sola, senza la storia dei colori delle altre.
    func semplice(_ o: Giro.Opzione, frase: String, _ sog: Soggetti, dopo: RigaCopione.Immagine?) -> RigaCopione.Immagine { var c = Colori(futuri: [frase]); return semplice(o, frase: frase, sog, dopo: dopo, colori: &c) }
}
private let comp = Compilatore(vero), giroVero = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { _, _, _, _ in "" })
private func fonte(_ id: String, _ titolo: String, _ t: String) -> SchedaFatto { var s = SchedaFatto(id: id, soggetto: titolo, proprieta: "x", citazione: t); s.titolo = titolo; return s }
/// Frasi gia' controllate -> scena, senza modello.
private func monta(_ domanda: String, _ frasi: [String]) async -> Result<Giro.Lavoro, Error> {
    var l = Giro.Lavoro(id: "prova", seme: 3, domanda: domanda, fonti: []); l.schede = [fonte("S1", domanda, frasi.joined(separator: " "))]
    l.frasi = frasi.map { .init(testo: $0, citate: $0.hasSuffix("?") ? [] : ["S1"]) }
    do { try await giroVero.immagini(&l); return .success(l) } catch { return .failure(error) }
}
let luna = ["Perché la Luna ha tanti crateri?", "I meteoroidi colpiscono la superficie della Luna ad alta velocità.", "Ogni impatto scava un cratere largo e lancia rocce tutto intorno.", "Sulla Luna non c'è aria che freni i sassi in arrivo.", "Il cratere resta uguale per milioni di anni, perché niente lo cancella.", "Così la Luna ha tanti crateri: ogni impatto lascia il suo segno."]
let neve = ["Perché la neve è bianca?", "La neve è fatta di tanti piccoli cristalli di ghiaccio.", "La luce entra nella neve e rimbalza da un cristallo all'altro.", "I cristalli riflettono tutti i colori della luce nello stesso modo.", "Quasi tutta la luce esce di nuovo dalla neve, in tutte le direzioni.", "La neve è bianca perché riflette tutti i colori insieme."]
let foglie = ["Perché le foglie diventano rosse in autunno?", "D'estate la clorofilla rende le foglie verdi.", "In autunno il verde scompare, perché la clorofilla si degrada.", "Nelle foglie compare allora il rosso delle antocianine.", "Le antocianine proteggono la foglia dalla luce troppo forte.", "Così le foglie diventano rosse quando la clorofilla scompare."]

/// Dalla scena ai suoni: solo dove succede qualcosa, sulla parola di `detto`.
private func provaSuoni() {
    func im(_ id: String, _ p: String, _ e: String, _ parte: String = "f.lastra.esterna", taglio: String = "frase") -> Scena.Immagine { .init(id: id, parola: p, parte: parte, evento: e, argomenti: [:], prima: "a", dopo: "b", taglio: taglio, vista: .init(piano: "medio", ambiente: "vuoto", lato: "tre_quarti", mossa: "entra")) }
    var s = Scena(id: "x", catalogo: vero.impronta, seme: 1, domanda: "d", risposta: "r", struttura: "", aspetto: .init(tinta: "", luce: "", ritmo: "normale"), fatti: [], soggetti: ["f": .init(costruttore: "lastre", parametri: ["modello": .testo("finestrino_aereo")]), "l": .init(costruttore: "luna", parametri: [:])], atti: [.init(id: "A1", causa: "c", continua: false)])
    s.atti[0].frasi = [.init(id: "F1", testo: "Guarda il vetro.", detto: "Guarda il vetro."), .init(id: "F2", testo: "Con 5 kg l'esterna cede.", detto: "Con 5 chili l'esterna cede."), .init(id: "F3", testo: "Un sasso colpisce la Luna.", detto: "Un sasso colpisce la Luna.")]
    s.atti[0].frasi[0].immagini = [im("I1", "vetro", "avvicina")]; s.atti[0].frasi[1].immagini = [im("I2", "esterna", "cede")]; s.atti[0].frasi[2].immagini = [im("I3", "colpisce", "colpisce", "l.insieme"), im("I4", "Luna", "avvicina", "l.insieme", taglio: "parola")]
    let q = TempiScena.suoni(s, vero)
    ok("suoni: solo cede e colpisce, non la camera", q.map(\.nome) == ["scoppio", "scoppio"] && q.map(\.parola.frase) == [1, 2], "\(q)")
    ok("suoni: 'l'esterna' comincia dentro la sua parola, 'colpisce' al suo posto", q.count == 2 && (3.1..<3.9).contains(q[0].parola.posto ?? 0) && abs((q[1].parola.posto ?? 0) - 2) < 0.001, "\(q)")
    ok("suoni: il sasso tocca la Luna dopo tre decimi, e il taglio dopo lo fa correre", q.count == 2 && q[0].colpo == 0 && q[0].fino == .init(frase: 2) && q[1].colpo == 0.3 && q[1].fino == .init(frase: 2, posto: 4), "\(q)")
    s.atti[0].frasi[0].immagini = [im("I1", "vetro", "cede")]
    ok("suoni: la prima figura parte col video", TempiScena.suoni(s, vero).first?.primo == true)
}
/// La cosa succede quando la voce la dice.
private func provaVerbo() {
    let sog = comp.predefiniti(["vulcano"], testo: "vulcano")
    func parola(_ f: String, _ p: String, _ parte: String, _ e: String, altra: Bool = false) -> String {
        let m = RigaCopione.Immagine(parola: p, parte: "vulcano." + parte, evento: e, argomenti: [:], prima: "a", dopo: "b", vista: ["medio"]); var t = [altra ? [m, m] : [m]]
        comp.partiDalVerbo(&t, [f], sog); return t[0][0].parola
    }
    let erutta = "Il magma erutta in superficie espellendo lava, gas e ceneri."
    ok("verbo prima della parola: si parte dal verbo", parola(erutta, "ceneri", "cenere", "libera") == "erutta", parola(erutta, "ceneri", "cenere", "libera"))
    ok("verbo dopo: resta com'era", parola("Dalla bocca del vulcano escono nubi di vapore.", "bocca", "cenere", "libera") == "bocca")
    ok("verbo detto due volte: resta com'era", parola("Il vulcano erutta, erutta ancora e copre tutto di ceneri.", "ceneri", "cenere", "libera") == "ceneri")
    ok("verbo negato, domanda, camera, due immagini: resta com'era", parola("Il magma non erutta sempre in nubi di ceneri.", "ceneri", "cenere", "libera") == "ceneri" && parola("Perché erutta tante ceneri?", "ceneri", "cenere", "libera") == "ceneri"
        && parola(erutta, "ceneri", "cenere", "avvicina") == "ceneri" && parola(erutta, "ceneri", "cenere", "libera", altra: true) == "ceneri")
}
private func provaColori() {
    let fg = comp.predefiniti(["foglia"], testo: "foglia")
    var C = Compilatore.Colori(futuri: foglie)
    let m = foglie.indices.map { i -> RigaCopione.Immagine in C.frase = i; return comp.semplice(.init(nome: "foglia", parte: "superficie", parola: "foglie", punti: 2, sicura: true, dice: ""), frase: foglie[i], fg, dopo: nil, colori: &C) }
    ok("colore: sulla domanda non cambia niente", m[0].evento != "trasforma")
    ok("colore: 'il verde scompare' parte dal verde e va al colore di cui si parla dopo", m[2].evento == "trasforma" && m[2].argomenti["colore"] == "rosso" && m[2].prima.hasSuffix("verde") && m[2].dopo.hasSuffix("rosso"), "\(m[2])")
    ok("colore: mai indietro, mai due volte", m.filter { $0.evento == "trasforma" }.count == 1 && C.partenza.isEmpty, "\(m.map(\.evento))")
    var D = Compilatore.Colori(futuri: ["Il giallo sparisce.", "La foglia diventa bruna."])
    let g = comp.semplice(.init(nome: "foglia", parte: "superficie", parola: "giallo", punti: 2, sicura: true, dice: ""), frase: "Il giallo sparisce.", fg, dopo: nil, colori: &D)
    ok("colore: quello di partenza sta nello stato", g.argomenti["colore"] == "bruno" && D.partenza == ["foglia": "giallo"], "\(g) \(D.partenza)")
}
private func provaParole() {
    ok("gancio: mai una parola di servizio", ParolaForte.scegli("Ha una struttura aperta ed è quindi soffice, a meno che non sia sottoposta a una pressione esterna.").map(ParolaForte.buona) == true && !["man", "mano", "sia", "meno", "quindi", "essere", "avere"].contains(where: ParolaForte.buona))
    ok("gancio: prima il nome della parte, poi l'azione", ParolaForte.scegli("Il cratere nasce da un impatto.", parti: ["cratere"], azioni: ["impatt"]) == "cratere" && ParolaForte.scegli("I sassi impattano forte.", parti: ["cratere"], azioni: ["impatt"]) == "impattano")
    let brutte = RigheSchermo.legano
    for t in luna + neve + foglie + ["La colorazione delle foglie si riduce man mano che la clorofilla diminuisce, e l'aria è più fredda di prima.", "Gli elefanti pesano fino a 6.000 kg."] {
        let r = RigheSchermo.righe(t)
        ok("righe: nessuna finisce con una parolina", r.dropLast().allSatisfy { !brutte.contains(($0.split(separator: " ").last ?? "").lowercased()) } && r.allSatisfy { $0.count <= 28 } && r.joined(separator: " ") == t, "\(r)")
    }
    var f = Scena.Frase(id: "F1", testo: "L'aria pesa 1,2 kg e l'umidità resta fuori.", detto: "x"); f.immagini = [.init(id: "I1", parola: "umidità", parte: "a.b", evento: "accende", prima: "a", dopo: "b", taglio: "frase", vista: .init(piano: "medio", ambiente: "vuoto", lato: nil, mossa: nil))]
    let r = RigheSchermo.fai(f).joined(separator: " ")
    ok("righe: forti il numero e la parola d'aggancio", r.contains("*1,2*") && r.contains("l'*umidità*") && ControlloScena.norma(r) == ControlloScena.norma(f.testo), r)
}
private func provaSpiega() {
    for (a, b) in [("batterio", "batte"), ("batteri", "batte"), ("batterio", "batteria"), ("batterio", "batterie"), ("batteri", "batteria"), ("raffreddore", "raffreddare"), ("elettroni", "elettrico"), ("mantello", "mantenere"), ("magnete", "magnesio"), ("terreno", "terremoti"), ("superficie", "superiore"), ("particelle", "particolare")] { ok("due parole diverse: \(a) e \(b)", !Catalogo.nomina(a, b) && !Catalogo.nomina(b, a)) }
    for (a, b) in [("batterio", "batteri"), ("batteri", "batterica"), ("evapora", "evaporazione"), ("galleggia", "galleggiamento"), ("cristallo", "cristalli"), ("magnete", "magnetico"), ("bianca", "bianche"), ("abbronzatura", "abbronza"), ("arrugginisce", "arrugginito"), ("superficie", "superficiale"), ("atmosfera", "atmosferica"), ("sangue", "sanguigno"), ("assorbe", "assorbite"), ("foglia", "foglie"), ("occhi", "occhio"), ("colpisce", "colpiscono"), ("riempie", "riempiono"), ("scorre", "scorrono"), ("ghiaccio", "ghiacciato")] { ok("la stessa parola: \(a) e \(b)", Catalogo.nomina(a, b) && Catalogo.nomina(b, a)) }
    ok("il cuore non e' un batterio, il frigorifero non e' un virus", vero.adatti("Perché il cuore batte?") == ["cuore"] && !vero.adatti("Come fa il frigorifero a raffreddare?").contains("virus") && !vero.adatti("Come funziona una batteria?").contains("batterio"), "\(vero.adatti("Perché il cuore batte?")) \(vero.adatti("Come fa il frigorifero a raffreddare?")) \(vero.adatti("Come funziona una batteria?"))")
    let te: Compilatore.Soggetti = [(nome: "terra", sog: .init(costruttore: "terra", parametri: [:]))]
    ok("la Terra che gira non e' il ferro del nucleo", !giroVero.opzioni("La Terra gira intorno al Sole in un anno.", te, domanda: ["terra"]).contains { $0.parte == "correnti" } && giroVero.opzioni("Nella Terra il ferro fuso si muove di continuo.", te, domanda: ["terra"]).contains { $0.parte == "correnti" })
    provaProcessi()
    ok("catalogo: Luna, neve, sangue, capello e acqua fanno succedere qualcosa", ["luna", "neve", "sangue", "capello", "liquido", "foglia"].allSatisfy(vero.spiega(costruttore:)) && vero.costruttori["saturno"]?.spiega == false && vero.costruttori["prisma"]?.spiega == false)
    ok("il 'non' vale per il suo pezzo di frase", vero.detto("colpisce", in: "La Luna è stata colpita da molti oggetti e non ha nulla che li cancelli.") && !vero.detto("colpisce", in: "La Luna non è stata colpita da asteroidi."))
    ok("neve: niente prisma", vero.adatti("Perché la neve è bianca e riflette la luce?").contains("neve") && !vero.adatti("Perché la neve è bianca e riflette i colori della luce?").contains("prisma") && !vero.adatti("Perché vediamo l'arcobaleno?").filter { ["goccia", "prisma"].contains($0) }.isEmpty && vero.adatti("La luce si divide nei suoi colori").contains("prisma"), "\(vero.adatti("Perché la neve è bianca e riflette i colori della luce?")) \(vero.adatti("Perché vediamo l'arcobaleno?")) \(vero.adatti("La luce si divide nei suoi colori"))")
    var fermo = ""; do { try giroVero.soggetto(.init(id: "x", seme: 1, domanda: "Perché Saturno è così grande?", fonti: [])) } catch { fermo = error.localizedDescription }
    ok("un soggetto che si puo' solo guardare: si va avanti", fermo.isEmpty, fermo)
}
/// I processi: si vede succedere solo quello che la frase dice, e mai una cosa falsa.
func provaProcessi() {
    func eventi(_ f: String, _ n: String, _ p: String) -> [String] { let s = Scena.Soggetto(costruttore: n, parametri: [:]); return Compilatore(vero).sicuri(vero.parte(s, p), frase: f, di: s).filter(vero.spiega(evento:)) }
    func luce(_ f: String, _ e: String) -> String? { let s = Scena.Soggetto(costruttore: "foglia", parametri: [:]); return Compilatore(vero).argomenti(vero.parte(s, "luce")!, e, frase: f, di: s)?["luce"] }
    ok("processi: assorbe e riflette, ognuno col suo colore", luce("La foglia assorbe la luce rossa e blu e riflette la verde.", "assorbe") == "rossa_e_blu" && luce("La foglia assorbe la luce rossa e blu e riflette la verde.", "rimbalza") == "verde")
    ok("processi: una foglia non riflette il rosso", luce("La foglia riflette la luce rossa.", "rimbalza") == nil && eventi("La foglia riflette la luce rossa.", "foglia", "luce").isEmpty)
    ok("processi: 'non' vale per il suo verbo", eventi("La foglia non assorbe il verde e lo riflette.", "foglia", "luce") == ["rimbalza"], "\(eventi("La foglia non assorbe il verde e lo riflette.", "foglia", "luce"))")
    ok("processi: 'non' fino alla virgola", eventi("Quando fa freddo non evapora, il sudore esce lo stesso.", "pelle", "sudore") == ["libera"] && eventi("Il sudore non evapora.", "pelle", "sudore").isEmpty && eventi("Non solo evapora, ma raffredda.", "pelle", "sudore") == ["evapora"])
    ok("processi: una misura o una cosa impedita non succedono", vero.quando("raffredda", in: "Il sale abbassa la temperatura a cui l'acqua gela.") == nil && vero.quando("raffredda", in: "Di notte l'acqua gela.") != nil && vero.quando("attacca", in: "Gli ioni impediscono alle molecole di attaccarsi.") == nil)
    ok("soggetti: niente parenti falsi", !vero.adatti("Come funziona una batteria?").contains("batterio") && !vero.adatti("Come fa il frigorifero a raffreddare?").contains("virus") && !vero.adatti("Perché gli uccelli volano?").contains("ala") && !vero.adatti("Perché il ghiaccio galleggia?").contains("nave") && !vero.adatti("Perché il Sole brilla?").contains("diamante"))
    ok("soggetti: i nuovi si trovano", [("Perché il cuore batte?", "cuore"), ("Come fa un aereo a volare?", "ala"), ("Perché le navi galleggiano?", "nave"), ("Come nasce un uragano?", "uragano"), ("Come si formano i diamanti?", "diamante"), ("Perché si sono estinti i dinosauri?", "dinosauro"), ("Perché i vulcani eruttano?", "vulcano"), ("Come si forma l'arcobaleno?", "goccia"), ("Perché i vetri si appannano?", "vetro_appannato")].allSatisfy { vero.scelti($0.0).first == $0.1 })
    ok("processi: 'la forma' non fa formare niente", vero.quando("forma", in: "La forma della goccia è tonda.") == nil && vero.quando("forma", in: "Sul fondo si forma una bolla.") != nil && vero.quando("forma", in: "Le bolle si formano sul fondo.") != nil)
    ok("processi: prima quello detto prima", eventi("Il sudore esce dai pori e poi evapora.", "pelle", "sudore") == ["libera", "evapora"])
    ok("doppioni: le bolle dell'acqua non sono di sapone", vero.scelti("Perché l'acqua bolle?").first == "liquido" && !vero.scelti("Perché l'acqua bolle?").contains("bolla") && vero.scelti("Perché le bolle di sapone sono colorate?").contains("bolla"), "\(vero.scelti("Perché l'acqua bolle?"))")
    let F = ["Su Marte c'era l'acqua.", "L'acqua scorreva nei fiumi di Marte.", "L'acqua di Marte è evaporata."].map { FraseDetta(testo: $0, citate: []) }
    let s = giroVero.soggettiVideo(.init(id: "x", seme: 1, domanda: "Perché Marte non ha più acqua?", fonti: []), F).sog.map(\.nome)
    ok("l'acqua di Marte non sta in una vasca", s.first == "marte" && !s.contains("liquido"), "\(s)")
    let sog: Compilatore.Soggetti = [(nome: "terra", sog: .init(costruttore: "terra", parametri: [:]))]
    var m: [[RigaCopione.Immagine]] = (0..<6).map { _ in [.init(parola: "Terra", parte: "terra.insieme", evento: "avvicina", argomenti: [:], prima: "a", dopo: "b", vista: ["medio"])] }
    Compilatore(vero).giraViste(&m, Array(repeating: "La Terra è il nostro pianeta.", count: 6), sog); let p = m.joined().map(\.parte)
    ok("sei frasi sulla Terra: mai due volte di fila la stessa vista", Set(p).count >= 5 && zip(p, p.dropFirst()).allSatisfy { $0 != $1 }, "\(p)")
}
private func provaSoggettoFonte() {
    let q = "Perché la Luna ha tanti crateri?"
    var l = Giro.Lavoro(id: "x", seme: 1, domanda: q, fonti: [])
    l.schede = [fonte("S1", "Cratere d'impatto", "Sulla Terra i crateri si trovano preferibilmente nell'interno dei continenti."), fonte("S2", "Luna", "I crateri della Luna sono causati da impatti di meteoroidi e asteroidi.")]
    ok("la frase sulla Terra non passa in un video sulla Luna", giroVero.prova("I crateri si trovano preferibilmente nell'interno dei continenti.", ["S1"], l).problema != nil)
    ok("la voce col nome scientifico parla della stessa cosa", { () -> Bool in
        var g = Giro.Lavoro(id: "g", seme: 1, domanda: "Come fanno i gechi a camminare sui muri?", fonti: [])
        g.schede = [.init(id: "S1", soggetto: "x", proprieta: "x", citazione: "I gekkonidi sono una famiglia di piccoli rettili noti come gechi."), .init(id: "S2", soggetto: "x", proprieta: "x", citazione: "Le lamelle sono strutture soffici che si adattano alle rugosità della superficie.")]
        for i in 0..<2 { g.schede![i].titolo = "Gekkonidae" }
        let t = "Le lamelle sono strutture soffici che si adattano alla superficie.", prima = giroVero.prova(t, ["S2"], g).problema
        g.schede![0].citazione = "I gekkonidi sono una famiglia di piccoli rettili."
        return prima == nil && giroVero.prova(t, ["S2"], g).problema?.contains("parla di Gekkonidae") == true
    }())
    // "Perche' dormiamo?" e la voce "Sonno": la stessa cosa con un altro nome. (domanda, titolo, frase della fonte, frase del video)
    func dice(_ d: String, _ titolo: String, _ cit: String, _ t: String, accettati: [String] = []) -> String? {
        var g = Giro.Lavoro(id: "a", seme: 1, domanda: d, fonti: []); g.schede = [fonte("S1", titolo, cit)]; g.accettati = accettati.isEmpty ? nil : accettati
        return giroVero.altroSoggetto(t, g.schede!, domanda: d, tutte: g.schede!, accettati: g.accettati ?? [])
    }
    let stessi = [("Perché dormiamo?", "Sonno"), ("Come fa un aereo a volare?", "Aeroplano"), ("Come funziona un'auto elettrica?", "Automobile"), ("Perché la bici sta in piedi?", "Bicicletta"), ("Perché il ferro arrugginisce?", "Ruggine"),
        ("Perché piangiamo?", "Pianto"), ("Perché sudiamo?", "Sudorazione"), ("Come funziona il frigo?", "Frigorifero"), ("Come nasce un terremoto?", "Sisma"), ("Come funziona il computer?", "Calcolatore elettronico")]
    let falsi = stessi.filter { dice($0.0, $0.1, "Il processo avviene in piu' fasi distinte.", "Il processo avviene in piu' fasi.") != nil }
    ok("A3: 10 voci con un altro nome passano", falsi.isEmpty, "\(falsi)")
    let diversi = [("Perché la Luna ha tanti crateri?", "Terra"), ("Perché dormiamo?", "Luna"), ("Come fa un aereo a volare?", "Sottomarino"), ("Come galleggia una barca?", "Sottomarino"), ("Perché il cane abbaia?", "Lupo"),
        ("Perché dormiamo?", "Respirazione"), ("Come funziona il frigo?", "Forno"), ("Perché sudiamo?", "Digestione"), ("Come nasce un terremoto?", "Uragano"), ("Come funziona il computer?", "Telefono")]
    let passati = diversi.filter { dice($0.0, $0.1, "Il processo avviene in piu' fasi distinte.", "Il processo avviene in piu' fasi.") == nil }
    ok("A3: 10 voci di altre cose restano fuori", passati.isEmpty, "\(passati)")
    let oca = "Perché ci viene la pelle d'oca?", tira = "Il muscolo erettore si contrae da solo."
    let a3 = [dice(oca, "Piloerezione", tira, tira, accettati: ["Piloerezione"]), dice(oca, "Piloerezione", tira, tira), dice(oca, "Forno", tira, tira, accettati: ["Piloerezione"])]
    ok("A3: vale il titolo gia' scelto per la domanda, e solo quello", a3[0] == nil && a3[1] != nil && a3[2] != nil, "\(a3)")
    ok("A3: con la Luna fra le scelte, la Terra scelta insieme resta un'altra cosa", dice(q, "Terra", "I crateri si trovano all'interno dei continenti.", "I crateri si trovano nei continenti.", accettati: ["Luna", "Terra"]) != nil)
    ok("A3: nemmeno da sola la Terra passa al posto della Luna", dice(q, "Terra", "I crateri si trovano all'interno dei continenti.", "I crateri si trovano nei continenti.", accettati: ["Terra"]) != nil)
    ok("se dice 'sulla Terra' passa", giroVero.prova("Sulla Terra i crateri si trovano preferibilmente nell'interno dei continenti.", ["S1"], l).problema == nil, "\(giroVero.prova("Sulla Terra i crateri si trovano preferibilmente nell'interno dei continenti.", ["S1"], l))")
    ok("la frase sulla Luna passa", giroVero.prova("I crateri della Luna sono causati da impatti di meteoroidi.", ["S2"], l).problema == nil, "\(giroVero.prova("I crateri della Luna sono causati da impatti di meteoroidi.", ["S2"], l))")
    ok("'su questa' senza il nome non passa", Frasi.senzaSenso("Poiché su questa i processi di erosione sono quasi assenti, i crateri persistono.", prima: "x") && !Frasi.senzaSenso("Su questa superficie i crateri restano a lungo.", prima: "x"))
    ok("un verbo senza il suo oggetto non chiude una frase", Frasi.senzaSenso("La colorazione si riduce man mano che la clorofilla inizia.", prima: "x") && !Frasi.senzaSenso("La colorazione si riduce quando la clorofilla scompare.", prima: "x"))
}
/// Le tre domande dei campioni, dalle frasi alla scena.
func provaTreShort() async {
    for (q, F, e) in [(luna, luna, "colpisce"), (neve, neve, "rimbalza"), (foglie, foglie, "trasforma")] {
        switch await monta(q[0], F) {
        case .failure(let x): ok("\(e): la scena si fa", false, x.localizedDescription)
        case .success(let l):
            let s = l.scena!, m = s.immagini
            ok("\(e): si vede succedere, anche dove si dice la causa", m.contains { $0.evento == e } && ControlloScena.nonSpiega(s, vero) == nil, "\(m.map(\.evento))")
            ok("\(e): comincia e finisce nel suo posto", m.first?.vista.ambiente == "luogo" && m.last?.vista.ambiente == "luogo", "\(m.map(\.vista.ambiente))")
            ok("\(e): righe scritte e parole piene", s.frasi.allSatisfy { !$0.sottotitoli.isEmpty } && m.allSatisfy { ParolaForte.buona($0.parola) }, "\(m.map(\.parola))")
            if e == "rimbalza" { proveDisegno(vero, ControlloScena(catalogo: vero), s) }
            if e == "trasforma" { ok("trasforma: una volta sola", m.filter { $0.evento == e }.count >= 1 && Set(m.filter { $0.evento == e }.map { $0.argomenti["colore"] }).count == m.filter { $0.evento == e }.count) }
        }
    }
    let r = await monta("Perché Saturno è grande?", ["Perché Saturno è grande?", "Saturno è un pianeta di gas.", "Gli anelli di Saturno sono larghi.", "Saturno pesa molto più di altri pianeti.", "Così Saturno è grande."])
    if case .success(let l) = r {
        let k = l.immaginiSemplici ?? [:]
        ok("solo camera: si va avanti e la scheda dice quali e perche'", l.scena != nil && Set(k.keys) == ["F2", "F3", "F4", "F5"] && k.values.allSatisfy { $0.contains("camera") || $0.contains("indico") || $0.contains("immagine di prima") }, "\(k)")
        ok("solo camera: il pilota non pubblica", !l.tutteProvate); var y = l; y.immaginiSemplici = [:]; ok("senza immagini semplici pubblicherebbe", y.tutteProvate)
    } else { ok("solo camera: si va avanti", false, "\(r)") }
    if case .success(let l) = await monta(luna[0], luna) { ok("immagini che spiegano: niente avviso", l.immaginiSemplici == [:], "\(l.immaginiSemplici ?? [:])") }
    // la frase nomina la Luna e dice che viene colpita: il pezzo che lo sa fare e' uno solo, il cratere
    let sl = comp.predefiniti(["luna"], testo: "luna"); var mie = [[RigaCopione.Immagine(parola: "Luna", parte: "luna.insieme", evento: "avvicina", argomenti: [:], prima: "a", dopo: "b", vista: ["medio"])]]
    giroVero.migliora(&mie, [.init(testo: "Ogni giorno i sassi colpiscono la Luna.", citate: [])], sl, domanda: ["luna"])
    ok("immagini migliori prima di arrendersi", mie[0][0].evento == "colpisce", "\(mie[0])")
    let st = comp.predefiniti(["terra"], testo: "terra"); var ter = [[RigaCopione.Immagine(parola: "Terra", parte: "terra.insieme", evento: "avvicina", argomenti: [:], prima: "a", dopo: "b", vista: ["medio"])]]
    giroVero.migliora(&ter, [.init(testo: "Questa spinta spiega perché la Terra gira intorno al Sole.", citate: [])], st, domanda: ["terra"])
    ok("la Terra intera che gira non diventa il ferro del nucleo", ter[0][0].parte == "terra.insieme", "\(ter[0])")
    var mai = [[RigaCopione.Immagine(parola: "Luna", parte: "luna.insieme", evento: "avvicina", argomenti: [:], prima: "a", dopo: "b", vista: ["medio"])]]
    giroVero.migliora(&mai, [.init(testo: "La Luna è molto lontana dalla Terra.", citate: [])], sl, domanda: ["luna"])
    ok("mai un evento che la frase non dice", mai[0][0].evento == "avvicina")
}
private func provaVarieta() {
    func s(_ q: String, _ e: [String]) -> Scena {
        var s = Scena(id: "s", catalogo: vero.impronta, seme: 1, domanda: q, risposta: "r", struttura: "viaggio", aspetto: .init(tinta: "viola", luce: "studio_nero", ritmo: "normale"), fatti: [], soggetti: ["luna": .init(costruttore: "luna", parametri: [:])], atti: [])
        for (k, x) in e.enumerated() { var a = Scena.Atto(id: "A\(k + 1)", causa: "c", continua: k > 0); a.frasi = [.init(id: "F\(k + 1)", testo: "La Luna gira piano intorno.", detto: "La Luna gira piano intorno.")]; a.frasi[0].immagini = [.init(id: "I\(k + 1)", parola: "Luna", parte: x == "colpisce" ? "luna.cratere" : "luna.insieme", evento: x, prima: "a", dopo: "b", taglio: "frase", vista: .init(piano: "medio", ambiente: "vuoto", lato: "tre_quarti", mossa: "entra"))]; s.atti.append(a) }
        return s
    }
    let a = s("uno", ["sorvola", "avvicina", "sorvola", "avvicina"]), b = s("due", ["avvicina", "colpisce", "sorvola", "colpisce"])
    ok("varieta': conta la luce e la camera", Varieta.troppoSimile(b, a: [a], vero)?.contains("stessa luce") == true && Varieta.soloCamera(a, vero) == 1)
    let d = comp.diversa(b, da: [a])
    ok("varieta': le viste si rifanno, gli eventi no", d.scena != b && d.scena.immagini.map(\.evento) == b.immagini.map(\.evento) && Varieta.nero(d.scena) < 0.7, "\(d.resta ?? "")")
}
