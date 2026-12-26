import Foundation

// Quante frasi ricevono una cosa che SUCCEDE e quante solo la camera, con la scelta immagini vera dell'app.
// uso: conta catalogo.json frasi.txt        frasi.txt: "# domanda", poi una frase per riga. Dove l'app chiede al modello, qui si prende sempre la prima possibilita'.
let A = CommandLine.arguments, cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1])))
var copioni: [(q: String, f: [String])] = []
for r in try String(contentsOf: URL(fileURLWithPath: A[2]), encoding: .utf8).split(separator: "\n").map(String.init) {
    if r.hasPrefix("# ") { copioni.append((String(r.dropFirst(2)), [])) } else { copioni[copioni.count - 1].f.append(r) }
}
final class Diario: @unchecked Sendable { var righe: [String] = [] }
var tot = [0, 0, 0, 0], video = 0
for (q, frasi) in copioni {
    let d = Diario()
    let g = Giro(catalogo: cat, controllo: ControlloScena(catalogo: cat), chiedi: { _, _, p, _ in
        p.split(separator: "\n").filter { $0.hasPrefix("F") }.compactMap { $0.split(separator: ")").first }.map { "\($0) 1" }.joined(separator: "\n")
    }, log: { _, t in d.righe.append(t) })
    var l = Giro.Lavoro(id: "conta", seme: 3, domanda: q, fonti: [])
    var s = SchedaFatto(id: "S1", soggetto: q, proprieta: "x", citazione: frasi.joined(separator: " ")); s.titolo = q
    l.schede = [s]; l.frasi = frasi.map { .init(testo: $0, citate: $0.hasSuffix("?") ? [] : ["S1"]) }
    let F = l.frasi!, comp = Compilatore(cat), (sog, dom) = g.soggettiVideo(l, F), scelte = try await g.scegliImmagini(l, F, sog, domanda: dom)
    var esito = "VIDEO", scena: Scena?
    do { try g.soggetto(l); try await g.immagini(&l); scena = l.scena; video += 1 } catch { esito = "FERMO: " + error.localizedDescription }
    // terzo argomento: cartella dove lasciare scena e tempi, da guardare con tools/prove/scena-nuova/vedi.js
    if A.count > 3, let x = scena {
        let nome = A[3] + "/" + ScriptParser.words(q).joined(separator: "-")
        try JSONEncoder().encode(x).write(to: URL(fileURLWithPath: nome + ".scena.json")); try JSONEncoder().encode(TempiScena.stima(x)).write(to: URL(fileURLWithPath: nome + ".tempi.json"))
    }
    print("\n## \(q)\n   soggetti: \(sog.map(\.nome).joined(separator: ", "))   \(esito)")
    var ultima: RigaCopione.Immagine?, C = Compilatore.Colori(futuri: frasi)
    for (i, f) in frasi.enumerated() {
        C.frase = i
        // nel video finito valgono le immagini vere; se il video non parte, quelle che la frase riceverebbe da sola
        let mie: [(String, String)] = scena.map { s in s.frasi[i].immagini.map { ($0.parte, $0.evento) } } ?? scelte[i].map { o in let m = comp.semplice(o, frase: f, sog, dopo: ultima, colori: &C); ultima = m; return (m.parte, m.evento) }
        let k = mie.contains { cat.spiega(evento: $0.1) } ? 0 : mie.contains { $0.1 == "accende" } ? 1 : mie.isEmpty ? 3 : 2
        tot[k] += 1
        print("   \(["SUCCEDE", "accende", "camera ", "niente "][k]) \(f)   \(mie.map { $0.0 + " " + $0.1 }.joined(separator: " + "))")
    }
}
let n = tot.reduce(0, +)
print("\nFRASI \(n): succede \(tot[0]), solo accende \(tot[1]), solo camera \(tot[2]), niente di suo \(tot[3]). DOMANDE che arrivano al video: \(video) su \(copioni.count)")
