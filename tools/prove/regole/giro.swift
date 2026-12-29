import Foundation
@testable import App

// Le regole dentro il giro vero degli Short, dalla frase dell'utente al risultato: modello finto, tutto il resto e' l'app (Agents/Giro, collegate da AppStore+Giro.swift).
final class Penna: @unchecked Sendable {
    var autore: [String], chieste: [(String, String, String)] = []
    let spiega: String
    init(_ a: [String], _ s: String) { autore = a; spiega = s }
    func rispondi(_ a: String, _ s: String, _ p: String) -> String {
        chieste.append((a, s, p))
        switch a {
        case "Porta": return chieste.filter { $0.0 == "Porta" }.count == 1 ? "4" : "SÌ"
        case "Spiegatore": return spiega
        case "Autore": return autore.count > 1 ? autore.removeFirst() : autore[0]
        case "Controllore": return "SI"
        default: return ""
        }
    }
}
let spiegaAereo = "RISPOSTA: Il buco tiene a riposo la lastra di mezzo, che resta di riserva.\n1. Il finestrino è fatto di 3 lastre. [1]\n2. Il buco nella lastra di mezzo lascia passare l'aria. [4]\n3. Tutta la spinta arriva sulla lastra esterna. [5]"
let fontiAereo = ["Il finestrino di un aereo di linea è composto da 3 lastre di materiale trasparente.", "La lastra interna, quella che tocca il passeggero, protegge le altre dai graffi.", "La lastra esterna regge la differenza di pressione fra cabina e cielo.",
    "Il piccolo buco nella lastra di mezzo lascia passare l'aria sui due lati della lastra.", "Grazie al buco tutta la spinta dell'aria arriva sulla lastra esterna, e quella di mezzo resta di riserva se la esterna si rompe.", "Dal buco esce anche l'umidità, così il vetro si appanna meno."]
let testoBuono = """
Perché il finestrino dell'aereo ha un buco? | 0
Il finestrino è composto da 3 lastre, una dietro l'altra. | 1
La lastra che tocca il passeggero protegge le altre dai graffi. | 2
Il buco nella lastra di mezzo lascia passare l'aria sui due lati. | 4
Così tutta la spinta dell'aria arriva sulla lastra esterna. | 5
Dal buco esce anche l'umidità, e il vetro si appanna meno. | 6
Il buco tiene quella di mezzo di riserva, se la lastra esterna si rompe. | 5
"""
let catalogoVero = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
func regole(_ l: [String]) -> RegoleVive { var b = LibroRegole(); for t in l.reversed() { b.aggiungi(t) }; return RegoleVive(b, canale: nil) }
/// Uno Short scritto con queste regole. `massimo`: come lo mette AppStore+Giro.
func short(_ l: [String], _ testi: [String] = [testoBuono], _ D: String = "Perché il finestrino dell'aereo ha un buco?", _ fonti: [String] = fontiAereo, _ spiega: String = spiegaAereo) async throws -> (l: Giro.Lavoro, scena: Scena, penna: Penna, regole: RegoleVive, video: VideoProject) {
    let r = regole(l), P = Penna(testi, spiega)
    var g = Giro(catalogo: catalogoVero, controllo: ControlloScena(catalogo: catalogoVero), chiedi: { a, s, p, _ in let (s2, p2) = r.dette(s, p); return P.rispondi(a, s2, p2) })
    g.daSolo = true; g.secondi = 14
    if let m = r.durata(lungo: false)?.massimo { g.massimo = min(g.massimo, Double(m)); g.secondi = min(14, Double(m) * 0.7) }
    r.collega(&g, seme: 7, richieste: nil)
    var x = try await g.scrivi(.init(id: "prova", seme: 7, domanda: D, fonti: fonti.map { .init(titolo: "Fonte", testo: $0, url: "https://it.wikipedia.org/wiki/Fonte") })) { _ in }
    let s = Compilatore(catalogoVero).volute(x.scena!, g.figure); x.scena = s; x.passo = r.passo
    var v = VideoProject(channelId: UUID(), topic: D); v.kind = .short; v.giro = true; v.youtubeTitle = D
    v.shots = s.frasi.map { Shot(style: .reveal, narration: $0.testo) }
    return (x, s, P, r, v)
}
func disegno(_ x: Giro.Lavoro, _ r: RegoleVive) -> RegoleVive.Disegno { let s = x.scena!, c = r.volute.conta(s); return .init(tinta: s.aspetto.tinta, vicine: c.vicine, tagliate: c.tagliate, dentro: c.dentro, spaccati: c.spaccati, schemi: c.schemi, scritte: c.scritte, passo: x.passo) }

var fatte = 0, male = 0
func prova(_ n: String, _ ok: Bool, _ d: Any = "") { fatte += 1; print("prova \(fatte): \(n)"); if !ok { male += 1; print("NO   \(n): \(d)") } }
@main enum Prove { static func main() async throws { setvbuf(stdout, nil, _IOLBF, 0)
    let base = try await short([])
    prova("senza regole: come prima", base.scena.frasi.map(\.testo).last == "Il buco tiene quella di mezzo di riserva, se la lastra esterna si rompe." && !base.penna.chieste.contains { $0.1.contains("REGOLE DELL'UTENTE") }, base.scena.frasi.map(\.testo))

    // chi legge che cosa
    typealias R = RegoleVive.Ruolo
    prova("agenti nuovi: ognuno col suo ruolo", R.di(MetodoFrasi.autoreSystem) == .autore && R.di(MetodoFrasi.spiegatoreSystem) == .tecnico && R.di(MetodoFrasi.portaSystem) == .tecnico && R.di(MetodoFrasi.controlloreSystem) == .tecnico && R.di(MetodoFrasi.immaginiSystem) == .tecnico && R.di("Scegli che cosa far vedere") == .tecnico, "\(R.di(MetodoFrasi.autoreSystem)) \(R.di(MetodoFrasi.spiegatoreSystem)) \(R.di(MetodoFrasi.portaSystem))")
    let a = try await short(["Inizia sempre con una domanda", "Finisci sempre con una domanda", "Massimo 60 secondi", "Usa parole semplici", "Le figure devono essere rosse"])
    let sue = a.penna.chieste.filter { $0.1.contains("REGOLE DELL'UTENTE") }
    prova("solo l'Autore legge le regole sul testo", !sue.isEmpty && Set(sue.map(\.0)) == ["Autore"], Set(sue.map(\.0)))
    prova("all'Autore solo le sue", sue.first.map { $0.1.contains("Inizia sempre") && $0.1.contains("parole semplici") && !$0.1.contains("Finisci") && !$0.1.contains("60 secondi") && !$0.1.contains("figure") } == true, sue.first?.1 ?? "")

    // la domanda in fondo viene dopo la risposta
    let F = a.scena.frasi.map(\.testo)
    prova("domanda corta dopo la risposta", F.last?.hasSuffix("?") == true && F.dropLast().last?.contains("di riserva") == true, F)
    prova("la domanda in fondo non fa perdere i fatti provati", a.l.fattiProvati && (a.l.immaginiSemplici ?? [:]).count == (base.l.immaginiSemplici ?? [:]).count, "\(a.l.dubbi ?? [:]) \(a.l.immaginiSemplici ?? [:])")
    prova("e la regola risulta seguita", a.regole.esiti(a.video, disegno: disegno(a.l, a.regole)).first { $0.testo.hasPrefix("Finisci") }?.ok == true, a.regole.esiti(a.video, disegno: disegno(a.l, a.regole)))
    let i = try await short(["Alla fine chiedi di iscriversi al canale", "Finisci con una domanda per i commenti"])
    prova("commenti e iscrizione, tutti e due dopo la risposta", Array(i.scena.frasi.map(\.testo).suffix(2)) == ["Tu che ne pensi? Lo scrivi nei commenti?", "Ti iscrivi al canale?"] && i.l.fattiProvati && i.regole.esiti(i.video, disegno: disegno(i.l, i.regole)).allSatisfy { $0.ok == true }, "\(i.scena.frasi.map(\.testo)) \(i.l.fattiProvati) \(i.regole.esiti(i.video, disegno: disegno(i.l, i.regole)))")

    // le stesse cose chieste in chat per un video solo, senza nessuna regola
    do {
        var g = Giro(catalogo: catalogoVero, controllo: ControlloScena(catalogo: catalogoVero), chiedi: { _, _, _, _ in "" })
        RegoleVive(LibroRegole(), canale: nil).collega(&g, seme: 7, richieste: Indicazioni.leggi("Fammi uno short sui gatti. Finisci con una domanda per i commenti. Chiedi di iscriversi").0)
        prova("chieste in chat: arrivano al giro anche senza regole", g.chiusure == ["Tu che ne pensi? Lo scrivi nei commenti?", "Ti iscrivi al canale?"], g.chiusure)
        RegoleVive(LibroRegole(), canale: nil).collega(&g, seme: 7, richieste: Indicazioni.leggi("Fammi uno short sui gatti. Non parlare di cani. Finisci dicendo \"Alla prossima curiosita'!\"").0)
        prova("frase finale dettata e cose da evitare: nel giro nuovo, senza regole", g.chiusure == ["Alla prossima curiosita'!"] && g.vietata("I cani inseguono i gatti.") && !g.vietata("I gatti dormono molto."), g.chiusure)
        let fissa = regole(["Finisci sempre dicendo \"Alla prossima!\""])
        prova("frase finale di una regola: nel giro nuovo", fissa.alGiroNuovo && fissa.chiusure(seme: 1) == ["Alla prossima!"], fissa.chiusure(seme: 1))
        prova("un inizio dettato resta alla strada di prima", !regole(["Inizia sempre dicendo \"Ciao a tutti!\""]).alGiroNuovo)
    }

    // durata: il difetto torna all'Autore, la fine non si taglia
    let lungo = testoBuono + "\nLa differenza di pressione fra la cabina e il cielo la regge tutta la lastra esterna. | 3\nCosì se la lastra esterna si rompe, quella di mezzo resta di riserva e regge ancora. | 5"
    let corto = testoBuono.split(separator: "\n").enumerated().filter { ![2].contains($0.offset) }.map { String($0.element) }.joined(separator: "\n")
    let d = try await short(["Massimo 30 secondi"], [lungo, corto]), chieste = d.penna.chieste.filter { $0.0 == "Autore" }
    prova("troppo lungo: lo dice all'Autore coi numeri", chieste.count == 2 && chieste[1].2.contains("troppo lungo") && chieste[1].2.contains("al massimo 30"), chieste.last?.2.suffix(600) ?? "")
    prova("resta quello piu' corto, con la sua risposta in fondo", d.scena.frasi.count == 6 && d.scena.frasi.last?.testo.contains("di riserva") == true, d.scena.frasi.map(\.testo))
    let t = try await short(["Massimo 30 secondi"], [lungo])
    prova("se non ci riesce la fine resta, e si dice", t.scena.frasi.last?.testo.contains("regge ancora") == true && t.regole.esiti(t.video, disegno: disegno(t.l, t.regole)).first?.ok == false, t.scena.frasi.map(\.testo))
    prova("senza una durata nessuno accorcia", try await short([], [lungo]).penna.chieste.filter { $0.0 == "Autore" }.allSatisfy { !$0.2.contains("troppo lungo") })

    // quello che non si deve dire
    let v = try await short(["Non dire mai umidità"])
    prova("parola vietata: difetto al secondo tentativo, poi la frase se ne va", v.penna.chieste.last { $0.0 == "Autore" }!.2.contains("regola del proprietario") && !v.scena.frasi.contains { $0.testo.contains("umidit") } && v.scena.frasi.last?.testo.contains("di riserva") == true, v.scena.frasi.map(\.testo))

    // le figure
    func piani(_ s: Scena) -> [String] { s.immagini.map(\.vista.piano) }
    let q = try await short(["Le figure si devono vedere intere non tagliate a metà"])
    prova("intere: meno piani da vicino, e mai una bugia", disegno(q.l, q.regole).vicine <= disegno(base.l, q.regole).vicine && (disegno(q.l, q.regole).vicine + disegno(q.l, q.regole).tagliate == 0) == (q.regole.esiti(q.video, disegno: disegno(q.l, q.regole)).first?.ok == true), "\(piani(base.scena)) -> \(piani(q.scena))")
    let sc = try await short(["Niente scritte sullo schermo"])
    prova("niente scritte: nessuna sulle figure", sc.scena.immagini.allSatisfy { $0.etichette.isEmpty && $0.misura == nil } && sc.regole.esiti(sc.video, disegno: disegno(sc.l, sc.regole)).first?.ok == true, "prima \(base.scena.immagini.reduce(0) { $0 + $1.etichette.count })")
    for (r, tinta) in [("Usa colori caldi", ["arancio", "rosso", "giallo"]), ("Usa il colore verde", ["verde"]), ("Usa colori blu", ["ciano"])] {
        let c = try await short([r]), e = c.regole.esiti(c.video, disegno: disegno(c.l, c.regole)).first
        prova("colore: \(r)", tinta.contains(c.scena.aspetto.tinta) && e?.ok == true, "\(c.scena.aspetto.tinta) \(e as Any)")
    }
    let b = try await short(["Usa colori chiari e luminosi"]), eb = b.regole.esiti(b.video, disegno: disegno(b.l, b.regole)).first
    prova("colori che nessuno sa fare: non seguita, col perche'", eb?.ok == nil && eb.map(PaginaRegole.stato) == "Non seguita" && b.scena.aspetto.tinta == base.scena.aspetto.tinta, eb as Any)
    let sp = try await short(["Quando spieghi cosa c'è dentro fai vedere la figura tagliata a metà"])
    prova("spaccato: qui non si parla del dentro", sp.scena == base.scena && sp.regole.figure == [.spaccato])
    // e dove se ne parla, su un soggetto che si apre
    let fc = ["La cellula è l'unità più piccola di un essere vivente.", "La cellula è chiusa da una membrana sottile che la separa dall'esterno.", "Dentro la cellula c'è il nucleo, che contiene il DNA.", "Il DNA nel nucleo contiene le istruzioni per costruire le proteine.", "I mitocondri della cellula producono l'energia che le serve."]
    let tc = "Che cosa c'è dentro una cellula? | 0\nLa cellula è l'unità più piccola di un essere vivente. | 1\nUna membrana sottile chiude la cellula e la separa dall'esterno. | 2\nDentro la cellula c'è il nucleo, che contiene il DNA. | 3\nIl DNA nel nucleo contiene le istruzioni per costruire le proteine. | 4\nI mitocondri della cellula producono l'energia che le serve. | 5\nCosì dentro la cellula ci sono il nucleo con le istruzioni e i mitocondri con l'energia. | 3 5"
    let sc2 = "RISPOSTA: Dentro la cellula ci sono il nucleo e i mitocondri.\n1. Una membrana chiude la cellula. [2]\n2. Il nucleo contiene il DNA. [3]\n3. I mitocondri producono l'energia. [5]"
    let c0 = try await short([], [tc], "Che cosa c'è dentro una cellula?", fc, sc2), c1 = try await short(["Quando spieghi cosa c'è dentro fai vedere la figura tagliata a metà"], [tc], "Che cosa c'è dentro una cellula?", fc, sc2), k0 = disegno(c0.l, c1.regole), k1 = disegno(c1.l, c1.regole), e1 = c1.regole.esiti(c1.video, disegno: k1).first
    prova("spaccato: le frasi sul dentro si vedono aperte, e la scheda dice quante", k1.dentro > 0 && k1.spaccati >= k0.spaccati && (k1.spaccati > 0) == (e1?.ok == true), "\(k0) -> \(k1) \(e1 as Any)")
    print("     cellula: \(k0.spaccati) -> \(k1.spaccati) aperte su \(k1.dentro); \(c1.scena.immagini.map { $0.parte + ":" + $0.vista.piano })")
    prova("niente schemi: i passi di schema non si aggiungono", regole(["Niente schemi e niente cartoni voglio solo cose vere"]).volute.senzaSchemi)
    let l = try await short(["Parla lentamente e chiaro"]); prova("voce calma", l.l.passo == 0.92 && l.regole.esiti(l.video, disegno: disegno(l.l, l.regole)).first?.ok != false)
    print(male == 0 ? "REGOLE NEL GIRO: TUTTO BENE (\(fatte) prove)" : "\(male) prove NON riuscite su \(fatte)")
    exit(male == 0 ? 0 : 1)
} }
