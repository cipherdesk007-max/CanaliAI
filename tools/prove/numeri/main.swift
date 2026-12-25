import Foundation
// Numeri presi dal fatto sbagliato: 40 coppie vera/falsa su Grounding.swift vero. Dal ramo lavori/modello (P2 del progetto).
struct Caso: Decodable { let tema: String, vera: String, falsa: String, fatti: [[String]] }
let casi = try! JSONDecoder().decode([Caso].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
var fermate = 0, bocciate = 0
for c in casi {
    let f = c.fatti.enumerated().map { Grounding.Fact(title: $1[0], text: $1[1], article: 0, index: $0, url: "") }
    func no(_ s: String) -> Bool { Grounding.verify(s, facts: f, topic: c.tema).contains { $0.hasPrefix("numero") } }
    if no(c.falsa) { fermate += 1 } else { print("passa:", c.falsa) }
    if no(c.vera) { bocciate += 1; print("bocciata, ma vera:", c.vera) }
}
print("false fermate \(fermate)/\(casi.count), vere bocciate \(bocciate)/\(casi.count)")
exit(fermate >= 34 && bocciate == 0 ? 0 : 1)
