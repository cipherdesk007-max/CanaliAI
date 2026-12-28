import Foundation
@testable import Pezzi

// percorso --limiti DOVE: i confini fra Swift e la pagina 3D. Quello che Swift lascia passare la pagina lo deve accettare: Compilatore, Officina.apri e pagina veri. DOVE = il caso lungo gia' fatto.
func limiti() async throws {
    let dove = URL(fileURLWithPath: A[2]), cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: AMB["SCENA_APP"]!).appendingPathComponent("catalogo.json")))
    let ponte = try Ponte(), pagina = PaginaNodo(p: ponte, scrivi: { _ in })
    let motivi = Conta(); var male = 0
    func officina(_ c: Catalogo) throws -> Officina { Officina(cartella: try CartellaGiro(dove.appendingPathComponent("giro", isDirectory: true)), giro: Giro(catalogo: c, controllo: ControlloScena(catalogo: c), chiedi: { a, _, _, _ in muori("qui il modello non serve, e lo chiede \(a)") }), log: { _, t in motivi.piu(t) }) }
    /// `ferma`: di una scena cosi' ci si aspetta il no, ma di Swift e con un motivo, non della pagina.
    func prova(_ nome: String, puoFermare: String? = nil, _ c: Catalogo, _ fai: () throws -> (Scena, TempiScena)) async {
        do { let (s, t) = try fai(); _ = try await officina(c).apri(pagina, s, t); print("ok    limiti: \(nome)") } catch {
            let t = (error as? ErroreGiro)?.localizedDescription ?? "\(error)", dallaPagina = t.contains("motore 3D")
            if let puoFermare, !dallaPagina, t.contains(puoFermare) { print("ok    limiti: \(nome) (fermata prima della pagina: \(t))") } else { male += 1; print("NO    limiti: \(nome): \(dallaPagina ? "Swift la lascia passare e la pagina no" : "non esce la scena"): \(dallaPagina ? motivi.n.last ?? t : t)") }
        }
    }
    let molecole = "acqua | molecole.reticolo | avvicina | prima: da lontano | dopo: da vicino | intero", larghe = "acqua | molecole.insieme | allontana | prima: da vicino | dopo: da lontano | intero"
    func scritta(_ domanda: String = "Perché il ghiaccio galleggia sull'acqua", frasi n: Int = 8, prima: String? = nil, schede: [SchedaFatto] = [], scena: String = "molecole", immagini: [String]? = nil) throws -> (Scena, TempiScena) {
        var r: [String] = []
        for i in 0..<n {
            if i % (n > 12 ? 3 : 2) == 0 { r.append("A\(i / (n > 12 ? 3 : 2) + 1) causa: il freddo ordina le molecole dell'acqua | scena: " + scena) }
            r.append("F\(i + 1) " + ((i == 0 ? prima : nil) ?? "L'acqua fredda \(["lascia posto", "si muove piano", "forma degli anelli", "resta in alto"][i % 4]) \(["di giorno", "di notte", "nel lago", "nel mare", "nel fiume"][i / 4])."))
            r.append(immagini.map { $0[i % $0.count] } ?? (i % 2 == 0 ? molecole : larghe))
        }
        let e = Compilatore(cat, controllo: ControlloScena(catalogo: cat)).compila(r.compactMap(RigaCopione.leggi), .init(id: "limiti", seme: 7, domanda: domanda, risposta: "Il ghiaccio resta a galla perché è meno denso dell'acqua."), schede: schede)
        if let g = e.bloccanti.first { throw ErroreGiro.nonRiuscito("\(g.errore.codice) \(g.errore.dove): \(g.errore.messaggio)") }
        guard let s = e.scena else { throw ErroreGiro.nonRiuscito("nessuna scena") }
        return (s, .stima(s))
    }
    await prova("la scena di partenza", cat) { try scritta() }
    await prova("argomento di sette lettere", cat) { try scritta("La Luna") }
    await prova("venti frasi", cat) { let x = try scritta(frasi: 20); guard x.0.frasi.count == 20 else { throw ErroreGiro.nonRiuscito("frasi \(x.0.frasi.count)") }; return x }
    await prova("sito di quattrocento lettere", cat) {
        let s = SchedaFatto(id: "S1", soggetto: "ghiaccio", proprieta: "spessore", valore: 9, unita: "metri", citazione: "Il ghiaccio arriva a 9 metri di spessore.", sito: "https://esempio.it/pagina?" + String(repeating: "a", count: 400))
        let x = try scritta(prima: "L'acqua gelata del lago arriva a {S1} di spessore.", schede: [s]); guard x.0.fatti.count == 1 else { throw ErroreGiro.nonRiuscito("il numero non e' entrato nella scena") }; return x
    }
    await prova("cinque soggetti", puoFermare: "soggetti", cat) {
        let nomi = ["molecole", "luna", "sole", "uovo", "neve"]
        let x = try scritta(scena: nomi.joined(separator: "; "), immagini: nomi.enumerated().map { "acqua | \($1).insieme | \($0 % 2 == 0 ? "avvicina" : "allontana") | prima: prima | dopo: dopo | intero" }); guard x.0.soggetti.count == 5 else { throw ErroreGiro.nonRiuscito("nella scena sono rimasti \(x.0.soggetti.count) soggetti") }; return x
    }
    let l = try JSONDecoder().decode(Giro.Lavoro.self, from: Data(contentsOf: dove.appendingPathComponent("giro/lavoro.json"))), c = cat.senza(l.esclusi).con(l.creati)
    let t = try JSONDecoder().decode(TempiScena.self, from: Data(contentsOf: dove.appendingPathComponent("tempi.json")))
    await prova("il video di \(Int(t.durata)) secondi", c) { var s = l.scena!; s.creati = c.creati(usati: s.soggetti); return (s, t) }
    _ = try ponte.fai("fine")
    exit(male == 0 ? 0 : 1)
}
