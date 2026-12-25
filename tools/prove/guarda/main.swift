import Foundation
var errori = 0, controlli = 0
func prova(_ ok: Bool, _ cosa: @autoclosure () -> String) { controlli += 1; if !ok { errori += 1; print("NO  \(cosa())") } }
if CommandLine.arguments.count > 1, ["lettore", "misura"].contains(CommandLine.arguments[1]) { perIlBrowser() }
if CommandLine.arguments.count == 3 { interruzione(CommandLine.arguments[1], URL(fileURLWithPath: CommandLine.arguments[2])) }
provaOcchi()
await provaDurata()
provaScalette()
provaUscita()
provaPulizia()
print(errori == 0 ? "GUARDA E RIFAI: \(controlli) controlli riusciti" : "\(errori) sbagliati su \(controlli)")
exit(errori == 0 ? 0 : 1)
