import Foundation
var errori = 0, controlli = 0
func prova(_ ok: Bool, _ cosa: @autoclosure () -> String) { controlli += 1; if !ok { errori += 1; print("NO  \(cosa())") } }
provaOcchi()
provaScalette()
print(errori == 0 ? "GUARDA E RIFAI: \(controlli) controlli riusciti" : "\(errori) sbagliati su \(controlli)")
exit(errori == 0 ? 0 : 1)
