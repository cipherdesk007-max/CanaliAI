import Foundation
// Scrive ogni frase come la legge l'app (Detto): su questo testo impara addestra.py. Righe: LETTERA|frase
for riga in try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n") {
    guard let i = riga.firstIndex(of: "|") else { continue }
    print("\(riga[..<i])|\(Detto(String(riga[riga.index(after: i)...])).t)")
}
