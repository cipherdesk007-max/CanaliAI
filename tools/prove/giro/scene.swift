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
}
