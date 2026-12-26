import Foundation

// Il giro che scrive gli Short: contratto, lettore, compilatore, tempi, agenti con un modello finto e pagina finta.
setvbuf(stdout, nil, _IONBF, 0)
var no = 0, si = 0
func ok(_ n: String, _ b: Bool, _ che: @autoclosure () -> String = "") { if b { si += 1 } else { no += 1; print(" NO  \(n) \(che())") } }
let K = URL(fileURLWithPath: CommandLine.arguments[1])
func file(_ n: String) -> Data { try! Data(contentsOf: K.appendingPathComponent(n)) }
let catalogo = try! JSONDecoder().decode(Catalogo.self, from: file("catalogo.esempio.json"))
let schemi = URL(fileURLWithPath: CommandLine.arguments[2])
let controllo = ControlloScena(catalogo: catalogo, schemaScena: try! SchemaJSON.leggi(Data(contentsOf: schemi.appendingPathComponent("scena.schema.json"))), schemaTempi: try! SchemaJSON.leggi(Data(contentsOf: schemi.appendingPathComponent("tempi.schema.json"))))

provaContratto()
provaRighe()
provaTempi()
await provaGiro()
print(no == 0 ? "GIRO: \(si) prove riuscite" : "KO \(no) prove fallite, \(si) riuscite")
exit(no == 0 ? 0 : 1)
