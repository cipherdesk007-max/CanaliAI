import Foundation

// Tipi di video diversi, anche mai visti: titolo, durata, e per alcuni le inquadrature misurate (generate qui, non prese da nessuno).
struct Caso { let titolo: String, detto: String, secondi: Double, lungo: Bool, visione: Visione?, forma: Scaletta.Ossatura, limite: String?; var capitoli: [String] = [] }
func pezzi(_ t: [Double], mosso: Double, scritte: Bool = false, viso: Double? = nil, luce: Double = 0.5, fattura: Visione.Fattura = .ripresa, colori: [String] = ["#606060"], durata: Double? = nil) -> Visione {
    var a = 0.0, v = Visione(esito: .bene)
    for s in t { v.pezzi.append(.init(inizio: a, secondi: s, movimento: mosso, luce: luce, saturazione: 0.3, scritte: scritte, viso: viso)); a += s }
    v.visti = a; v.durata = durata ?? a; v.luce = luce; v.contrasto = 0.2; v.saturazione = 0.3; v.fattura = fattura; v.tavolozza = colori; v.campioni = Int(a * 3)
    return v
}
let casi: [Caso] = [
    .init(titolo: "Naruto vs Boruto | Full Fight (Fan AI Animation)", detto: "", secondi: 60, lungo: false, visione: pezzi([4, 3, 2, 2, 3, 2, 2, 4, 3, 5, 6, 4, 8, 12], mosso: 0.12, fattura: .disegno, colori: ["#206020"]), forma: .duello, limite: "animazione disegnata"),
    .init(titolo: "TOP 5 animali piu' veloci del mondo", detto: "", secondi: 45, lungo: false, visione: pezzi(Array(repeating: 2.5, count: 18), mosso: 0.08, scritte: true), forma: .elenco, limite: nil),
    .init(titolo: "iPhone vs Samsung: quale comprare?", detto: "", secondi: 50, lungo: false, visione: nil, forma: .confronto, limite: nil),
    .init(titolo: "Come fare il pane in casa - ricetta facile", detto: "", secondi: 170, lungo: false, visione: nil, forma: .passi, limite: "mani vere"),
    .init(titolo: "Perche' il cielo e' blu?", detto: "", secondi: 35, lungo: false, visione: pezzi([3, 6, 7, 6, 7, 6], mosso: 0.03), forma: .risposta, limite: nil),
    .init(titolo: "La caduta di Roma: la storia completa", detto: "", secondi: 620, lungo: true, visione: nil, forma: .racconto, limite: nil),
    .init(titolo: "Minecraft gameplay ITA ep. 12", detto: "", secondi: 900, lungo: true, visione: nil, forma: .flusso, limite: "ripresa di un gioco"),
    .init(titolo: "Una giornata con me a Milano (vlog)", detto: "", secondi: 480, lungo: true, visione: pezzi([8, 5, 9, 4, 6, 7, 5, 9], mosso: 0.05, viso: 0.5, durata: 480), forma: .flusso, limite: "persona vera"),
    .init(titolo: "Notizie di oggi: cosa e' successo", detto: "", secondi: 58, lungo: false, visione: nil, forma: .notizia, limite: nil),
    .init(titolo: "Intervista a un astronauta | podcast", detto: "", secondi: 1800, lungo: true, visione: nil, forma: .dialogo, limite: "persona vera"),
    .init(titolo: "ASMR pioggia sul vetro per dormire", detto: "", secondi: 180, lungo: false, visione: pezzi([90, 90], mosso: 0.004, luce: 0.1), forma: .flusso, limite: "suoni registrati"),
    .init(titolo: "Indovina la bandiera! Quiz", detto: "", secondi: 60, lungo: false, visione: nil, forma: .elenco, limite: nil),
    // tipi mai visti: nessuna parola conosciuta
    .init(titolo: "Zorblax 7", detto: "", secondi: 30, lungo: false, visione: pezzi([1, 1.5, 6, 1, 1, 9, 2, 8.5], mosso: 0.2, scritte: true), forma: .libera, limite: nil),
    .init(titolo: "Lumache a Capodanno", detto: "e' un diorama che si costruisce al contrario", secondi: 40, lungo: false, visione: nil, forma: .libera, limite: nil),
    .init(titolo: "Parte 3", detto: "", secondi: 400, lungo: true, visione: nil, forma: .elenco, limite: nil, capitoli: ["Il porto", "La rete", "Il mercato", "La sera"]),
    .init(titolo: "", detto: "", secondi: 25, lungo: false, visione: pezzi([5, 5, 5, 5, 5], mosso: 0.01, viso: 0.6), forma: .libera, limite: "persona vera"),
]
func provaScalette() {
    for c in casi {
        let e = Esempio(titolo: c.titolo, capitoli: c.capitoli, secondi: c.secondi, verticale: !c.lungo, visione: c.visione, detto: c.detto)
        let s = Scaletta.fai(e, tema: "i polpi", lungo: c.lungo), somma = s.scene.reduce(0) { $0 + $1.secondi }
        prova(s.ossatura == c.forma, "\(c.titolo): forma \(s.ossatura), voluta \(c.forma)")
        prova(abs(somma - s.secondi) < 1.5, "\(c.titolo): le scene durano \(somma) invece di \(s.secondi)")
        prova(s.scene.count >= 2 && s.scene.count <= Scaletta.massimo(c.lungo) && s.scene.allSatisfy { $0.secondi >= 1.9 }, "\(c.titolo): scene \(s.scene.map(\.secondi))")
        prova(s.scene.first?.funzione == .gancio && s.scene.last?.funzione == .finale, "\(c.titolo): inizio e fine")
        prova(c.limite.map { l in s.limiti.contains { $0.cosa.contains(l) } } ?? s.limiti.isEmpty, "\(c.titolo): limiti \(s.limiti.map(\.cosa))")
        prova(c.visione == nil ? s.scene.allSatisfy { $0.da == .dedotto } && s.nonVisto.contains { $0.contains("non l'ho guardato") } : s.scene.contains { $0.da == .visto } && !s.visto.isEmpty, "\(c.titolo): visto e non visto \(s.nonVisto)")
        let tutto = (s.righe(60) + [s.guida()]).joined(separator: " ")
        prova(!tutto.contains("Naruto") && !tutto.contains("Zorblax"), "\(c.titolo): parole dell'esempio nella scaletta")
        prova(s.guida().count < 1400, "guida lunga \(s.guida().count)")
        prova((try? JSONDecoder().decode(Scaletta.self, from: JSONEncoder().encode(s))) == s, "si salva e si rilegge")
    }
    // un duello solo se e' un combattimento animato: prodotti, cibo, salute, sport e storia no
    for (t, d) in [("iPhone 17 vs Galaxy S26: quale comprare?", "Il duello dell'anno fra smartphone, prezzi e fotocamere"), ("Pizza napoletana vs romana", "Animazioni di Marco"), ("How to fight a cold fast", ""), ("Perche' il corpo ha la febbre", "il combattimento fra virus e anticorpi"), ("Il duello Coppi Bartali", "full fight"), ("Inter vs Milan: la partita", "fight"),
                   ("Fight cancer with food", ""), ("Come si combattono le zanzare", ""), ("Anime vs manga: quale scegliere", ""), ("Anime vs manga", ""), ("2D animation vs 3D animation", ""), ("La lotta tra Roma e Cartagine", "animazione storica"), ("PS5 vs Xbox, il duello finale", "")] {
        let o = Scaletta.tipo(.init(titolo: t, descrizione: d)).ossatura; prova(o != .duello, "\(t) preso per un duello")
    }
    for (t, u) in [("Goku vs Superman | Anime", ""), ("Epic sword battle animation", ""), ("Robot vs Dragon FULL FIGHT", ""), ("Due guerrieri si combattono", ""), ("Zorblax", "fammi un duello cosi'")] { prova(Scaletta.tipo(.init(titolo: t, detto: u)).ossatura == .duello, "\(t): \(Scaletta.tipo(.init(titolo: t, detto: u)))") }
    print("tipi provati: \(casi.count)")

    // dove le inquadrature sono state viste, le durate della scaletta sono le loro
    let q = Scaletta.fai(.init(titolo: "Perche' il cielo e' blu?", secondi: 35, visione: casi[4].visione), tema: "il mare", lungo: false)
    prova(q.scene.map { $0.secondi.rounded() } == [3, 6, 7, 6, 7, 6] && q.domanda, "durate viste: \(q.scene.map(\.secondi))")
    prova(q.scene[4].cosa.contains("risposta"), "funzioni: \(q.scene.map(\.cosa))")
    // il viso cambia il campo, non chi e'
    let vl = Scaletta.fai(.init(titolo: "x", secondi: 25, visione: casi[15].visione), tema: "x", lungo: false)
    prova(vl.scene.allSatisfy { $0.campo == .stretto && $0.moto == .fermo }, "campo dal viso: \(vl.scene.map(\.campo))")

    // il modello puo' dare un nome a un tipo sconosciuto, ma non cambia quello che si e' misurato
    var z = Scaletta.fai(.init(titolo: "Zorblax 7", secondi: 30, visione: casi[12].visione), tema: "x", lungo: false)
    let durate = z.scene.map(\.secondi)
    prova(z.daChiedere, "tipo sconosciuto: si chiede")
    prova(Scaletta.rispostaTipo("ciao") == nil && Scaletta.rispostaTipo(#"{"forma":"libera","nome":"x"}"#) == nil && Scaletta.rispostaTipo(#"{"forma":"duello","nome":"x"}"#) == nil, "risposte non buone")
    if let r = Scaletta.rispostaTipo("Ecco: {\"forma\": \"Dimostrazione\", \"nome\": \"prova <di> prodotto\"}") { z.prendi(r.0, r.1) }
    prova(z.ossatura == .dimostrazione && z.tipo == "prova di prodotto" && z.scene.map(\.secondi) == durate && z.nonVisto.contains { $0.contains("dal titolo") }, "nome dal modello: \(z.tipo) \(z.ossatura)")

    // ---- sul video nuovo
    let canale = Channel(title: "Prova")
    func progetto(_ r: [String], lungo: Bool = false, titolo: String = "I polpi") -> VideoProject {
        var p = VideoProject(channelId: canale.id, topic: "i polpi"); p.kind = lungo ? .long : .short; p.youtubeTitle = titolo; p.factsChecked = true
        p.shots = r.enumerated().map { Shot(style: ShotStyle.allCases[$0.offset % 5], narration: $0.element, facts: [$0.offset]) }
        return p
    }
    let testo = ["Il polpo ha tre cuori e due servono solo alle branchie.", "Il primo cuore spinge il sangue in tutto il corpo; gli altri due lo mandano alle branchie per l'ossigeno.", "Quando nuota il cuore principale si ferma, quindi preferisce camminare sul fondo del mare.",
                 "Il suo sangue e' blu: dentro c'e' rame al posto del ferro.", "Con 9 cervelli ogni braccio decide da solo come muoversi.", "Un polpo su tre perde un braccio e poi gli ricresce. Ecco perche' e' strano."]
    let veloce = Scaletta.fai(.init(titolo: "TOP 5 animali", secondi: 30, visione: pezzi(Array(repeating: 2.6, count: 12), mosso: 0.1, scritte: true)), tema: "i polpi", lungo: false)
    var p = progetto(testo); let prima = p
    prova(!veloce.differenze(p).isEmpty, "prima di sistemare non somiglia")
    veloce.applica(&p); let restano = veloce.correggi(&p, channel: canale)
    prova(p.shots.count > prima.shots.count && p.shots.count <= 12, "ritmo fitto: \(p.shots.count) scene")
    func parole(_ p: VideoProject) -> [String] { ScriptParser.words(p.shots.map(\.narration).joined(separator: " ")) }
    prova(parole(p) == parole(prima), "le parole restano quelle: \(p.shots.map(\.narration))")
    prova(p.shots.allSatisfy { !$0.title.isEmpty && $0.title.split(separator: " ").count <= 6 && $0.facts != nil }, "scritte: \(p.shots.map(\.title))")
    prova(zip(p.shots, p.shots.dropFirst()).allSatisfy { $0.style != $1.style } && p.shots[0].style == .reveal, "stili ripetuti")
    prova(Set(p.shots.map(\.id)).count == p.shots.count, "scene con lo stesso id")
    prova(veloce.somiglianza(p) > veloce.somiglianza(prima), "somiglia di piu': \(veloce.somiglianza(prima)) -> \(veloce.somiglianza(p)) \(restano)")
    // esempio lento, senza scritte: scene unite e cartelli tolti
    let lento = Scaletta.fai(.init(titolo: "Zorblax", secondi: 60, visione: pezzi([15, 15, 15, 15], mosso: 0.005, luce: 0.1, colori: ["#202020"])), tema: "i polpi", lungo: false)
    var l = progetto(testo + ["Vive poco: due anni.", "Muore dopo le uova.", "E' molto solo."]); for i in l.shots.indices { l.shots[i].title = "Scritta" }
    let n0 = l.shots.count
    lento.applica(&l); lento.correggi(&l, channel: canale)
    prova(l.shots.count < n0 && l.shots.dropFirst().allSatisfy { $0.title.isEmpty } && parole(l).count == ScriptParser.words((testo + ["Vive poco: due anni.", "Muore dopo le uova.", "E' molto solo."]).joined(separator: " ")).count, "ritmo lento: \(l.shots.count) scene, \(l.shots.map(\.title))")
    prova(l.mood == .mysterious, "atmosfera dalla luce: \(String(describing: l.mood))")
    // la domanda all'inizio
    let dom = Scaletta.fai(.init(titolo: "Perche' dormiamo?", secondi: 30), tema: "x", lungo: false)
    var d = progetto(["Il polpo e' un animale strano davvero.", "Ma perche' ha tre cuori?", "Due servono alle branchie.", "Uno serve a tutto il corpo.", "Ecco la risposta."])
    dom.applica(&d); dom.correggi(&d, channel: canale)
    prova(d.shots[0].narration.hasSuffix("?") && d.shots[0].facts == [1], "domanda davanti: \(d.shots.map(\.narration))")
    var dn = progetto(["Il polpo e' un animale strano davvero.", "Due servono alle branchie.", "Uno serve a tutto il corpo.", "Ecco la risposta."])
    prova(dom.correggi(&dn, channel: canale).contains { $0.cosa.contains("domanda") }, "se una domanda non c'e' lo dice, non la inventa")
    // elenco numerato: solo se il conto torna
    let el = Scaletta.fai(.init(titolo: "TOP 3 cose", secondi: 30), tema: "x", lungo: false)
    var e3 = progetto(["Tre fatti che non sai sul polpo.", "Ha tre cuori dentro al corpo.", "Ha il sangue di colore blu.", "Ha nove cervelli in tutto.", "Quale ti ha stupito?"])
    el.applica(&e3)
    prova(e3.shots.filter { $0.title.first?.isNumber == true && $0.title.contains(". ") }.count >= 3 && e3.shots[1].title.hasPrefix("3."), "classifica alla rovescia: \(e3.shots.map(\.title))")
    var e5 = progetto(["5 cose sul polpo.", "Ha tre cuori dentro al corpo.", "Ha il sangue di colore blu.", "Ha nove cervelli in tutto.", "Quale ti ha stupito?"])
    el.applica(&e5)
    prova(!e5.shots.contains { $0.title.hasPrefix("1. ") || $0.title.hasPrefix("3. ") }, "promette 5 e sono 3: niente numeri falsi \(e5.shots.map(\.title))")
    // duello: stesso posto, campioni nostri, primo piano dove serve
    let du = Scaletta.fai(.init(titolo: casi[0].titolo, secondi: 60, visione: casi[0].visione), tema: "un duello", lungo: false)
    var dp = progetto(Array(repeating: "Zefira attacca e Basalto para il colpo.", count: 7)); let modi: [DuelScene.Modo] = [.vs, .azione, .azione, .azione, .azione, .azione, .vittoria]
    for i in 0..<7 { dp.shots[i].duel = DuelScene(mode: modi[i], a: "zefira", b: "basalto", arena: .tempio, beats: modi[i] == .azione ? [.init(chi: "a", mossa: .pugno, esito: .colpo, danno: 0.1, forte: false), .init(chi: "b", mossa: .calcio, esito: .parata, danno: 0, forte: false)] : []) }
    du.applica(&dp)
    prova(Set(dp.shots.compactMap { $0.duel?.arena }) == [.foresta] && dp.shots.contains { $0.duel?.beats.last?.mossa == .energia && $0.duel?.beats.last?.forte == true } && dp.mood == .epic, "duello: \(dp.shots.compactMap { $0.duel?.beats.last })")
    prova(!du.differenze(dp).contains { $0.cosa.contains("duello") }, "scene di duello")
    // un video lungo a capitoli non perde i capitoli
    var lu = progetto((0..<24).map { "Questa e' la frase numero \($0) del capitolo sul polpo, che racconta una cosa vera e precisa." } + ["Ecco perche' e' strano."], lungo: true)
    for i in lu.shots.indices { lu.shots[i].chapter = min(3, i / 6) }; lu.chapters = ["a", "b", "c", "d"]
    let gu = Scaletta.fai(.init(titolo: casi[5].titolo, secondi: 620), tema: "x", lungo: true)
    gu.applica(&lu); gu.correggi(&lu, channel: canale)
    prova((p.shots + l.shots + d.shots + lu.shots).allSatisfy { $0.style != .orbs && !Grounding.isInvite($0.narration) }, "sfere o inviti aggiunti dalla scaletta")
    prova(Set(lu.shots.compactMap(\.chapter)) == [0, 1, 2, 3] && lu.shots.count <= 60 && zip(lu.shots, lu.shots.dropFirst()).allSatisfy { ($0.chapter ?? 0) <= ($1.chapter ?? 0) }, "capitoli: \(lu.shots.map(\.chapter))")
    for s in ["Roma antica nacque nel 753 a.C. sulle rive del Tevere secondo la leggenda.", "Secondo lo studio del dott. Rossi il cuore batte centomila volte al giorno.", "Nel romanzo famoso di J. Verne il capitano vive sotto il mare.", "Nel 476 d.C. cadde l'impero romano sotto i colpi di Odoacre."] { prova(Scaletta.dividi(s) == nil, "abbreviazione tagliata: \(String(describing: Scaletta.dividi(s)))") }
    prova(Scaletta.dividi("Il polpo ha tre cuori. Due servono solo alle branchie.")?.0 == "Il polpo ha tre cuori.", "due frasi vere si dividono")
    prova(Scaletta.dividi("Una frase corta.") == nil && Scaletta.dividi("Il gatto nero, il cane bianco e il topo grigio vivono insieme.") == nil, "non si taglia un elenco")
}
