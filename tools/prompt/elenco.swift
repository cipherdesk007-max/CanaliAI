import Foundation
@testable import Pezzi

// L'elenco di quello che il motore sa fare, dal codice (CambioScena, SoggettoCreato, SchemaVideo, Posto): cosi' non resta mai indietro. genera.sh lo mette nella guida al posto delle righe {{...}}.
var figura = SoggettoCreato(nome: "cosa", dice: "una cosa", parole: ["cosa"], via: .foto, parti: [.init(id: "pezzo", dice: "pezzo", parole: ["pezzo"])]); figura.nome = "cosa"
let camera = ["avvicina", "allontana", "sorvola"], interi = Set(figura.eventi("insieme") + camera), parti = Set(figura.eventi("pezzo") + camera)
let cambi = CambioScena.tutti.compactMap { x -> String? in
    let i = x.intero.map(interi.contains) ?? false, p = x.parte.map(parti.contains) ?? false
    guard i || p || x.azione != nil else { return nil }
    return "| `\(x.esempio)` | \(x.dice) | \(x.azione != nil ? "la cosa intera, su sfondo semplice" : x.intero == "sorvola" ? "la cosa intera; su un pezzo si avvicina e basta" : i && p ? "la cosa intera o un suo pezzo" : i ? "la cosa intera" : "solo un pezzo") |"
}
let posti = ["in mare aperto", "sotto l'acqua, sul fondo del mare", "nel cielo", "nello spazio", "nel deserto", "su un prato", "in montagna, con la neve", "in una cava", "in un bosco", "in strada", "in cucina", "in officina", "in laboratorio", "dentro il corpo"].compactMap { t in Giro.postoScritto(t).map { "| `\(t)` | \($0.tipo.rawValue), \($0.ora.rawValue) |" } }
let ore = ["al tramonto", "di notte"].compactMap { t in Giro.postoScritto("sul mare " + t).map { "`\(t)` (\($0.ora.rawValue))" } }
let valori: [String: String] = [
    "cambi": (["| Scrivi cosi' | Che cosa succede | Vale per |", "|---|---|---|"] + cambi).joined(separator: "\n"),
    "insieme": (["| Che cosa si vede | Esempio |", "|---|---|"] + CambioScena.insieme.map { "| \($0.dice) | `\($0.esempio)` |" }).joined(separator: "\n"),
    "posti": (["| Scrivi cosi' | Il motore lo legge come |", "|---|---|"] + posti).joined(separator: "\n") + "\n\nL'ora si aggiunge: " + ore.joined(separator: ", ") + ".",
    "numeri": "- da \(Int(ControlloScena.durate.lowerBound)) a \(Int(ControlloScena.durate.upperBound)) secondi di voce, al massimo 24 frasi;\n- prima frase: al massimo \(ControlloScena.paroleGancio) parole; le altre: al massimo \(ControlloScena.paroleFrase) parole. Una voce piu' lunga si divide in due e tiene la stessa scena, e per le 24 conta due volte;\n- al massimo \(SoggettoCreato.maxFigure) cose diverse da disegnare in tutto il video, e \(Posto.massimo) posti diversi;\n- etichetta: al massimo \(SchemaVideo.lettere) lettere.",
]
var t = try String(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]), encoding: .utf8)
for (k, v) in valori { t = t.replacingOccurrences(of: "{{\(k)}}", with: v) }
struct Caso: Decodable { var frase: String }
for n in ["sottomarino-scene", "piramide-scene"] { t = t.replacingOccurrences(of: "{{\(n)}}", with: try JSONDecoder().decode(Caso.self, from: Data(contentsOf: URL(fileURLWithPath: "tools/prove/intero/registrate/\(n)/caso.json"))).frase.trimmingCharacters(in: .newlines)) }
guard !t.contains("{{") else { print("ERRORE: nella guida resta una riga da riempire"); exit(1) }
try t.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), atomically: true, encoding: .utf8)
print("elenco: \(cambi.count) cambiamenti, \(CambioScena.insieme.count) modi di mettere insieme, \(posti.count) posti")
