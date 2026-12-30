import Foundation

// Il giro che scrive gli Short: contratto, lettore, compilatore, tempi, agenti con un modello finto e pagina finta.
setvbuf(stdout, nil, _IONBF, 0)
var no = 0, si = 0
func ok(_ n: String, _ b: Bool, _ che: @autoclosure () -> String = "") { if b { si += 1 } else { no += 1; print(" NO  \(n) \(che())") } }
func mostraOK(_ n: String, _ b: Bool, _ che: String) { ok(n, b, che) }
let K = URL(fileURLWithPath: CommandLine.arguments[1])
extension Giro.Lavoro {
    /// Fatti provati, niente immagini semplici ne' soggetti ancora da guardare: gli stessi motivi di Pubblicazione.motivi.
    var tutteProvate: Bool { fattiProvati && (immaginiSemplici ?? [:]).isEmpty && (creatiVisti == true || creatiUsati.isEmpty) }
}
func file(_ n: String) -> Data { try! Data(contentsOf: K.appendingPathComponent(n)) }
let catalogo = try! JSONDecoder().decode(Catalogo.self, from: file("catalogo.esempio.json"))
let schemi = URL(fileURLWithPath: CommandLine.arguments[2])
let controllo = ControlloScena(catalogo: catalogo, schemaScena: try! SchemaJSON.leggi(Data(contentsOf: schemi.appendingPathComponent("scena.schema.json"))), schemaTempi: try! SchemaJSON.leggi(Data(contentsOf: schemi.appendingPathComponent("tempi.schema.json"))))

// "mancanti" da solo: per chi corregge la lettura delle frasi
if CommandLine.arguments.contains("mancanti") { await provaPuntate(); provaInsieme(); try await provaMancanti(); await provaSchema(); await provaMisto(); print("KO \(no), riuscite \(si)"); exit(no == 0 ? 0 : 1) }
if CommandLine.arguments.contains("scritte") { await provaRegiaScritta(); print("KO \(no), riuscite \(si)"); exit(no == 0 ? 0 : 1) }
provaContratto()
provaRighe()
provaTempi()
provaScene()
try proveLimiti(try JSONDecoder().decode(Scena.self, from: file("esempio-finestrino.scena.json")), catalogo, controllo)
provaDomande(); await provaFontiMotivo(); await provaFontiScelte(); await provaCandidatiWeb()
do {   // la stessa figura non torna mai uguale: cambiano lato e distanza, non parte ed evento
    func im(_ i: Int, _ e: String) -> Scena.Immagine { .init(id: "I\(i)", parola: "x", parte: "luna.insieme", evento: e, argomenti: [:], prima: "a", dopo: "b", taglio: "frase", vista: .init(piano: "intero", ambiente: "vuoto", lato: "tre_quarti", mossa: "scorre")) }
    var atti: [Scena.Atto] = [.init(id: "A1", causa: "c", continua: false)]
    for i in 1...6 { atti[0].frasi.append(.init(id: "F\(i)", testo: "x", detto: "x", fatti: [])); atti[0].frasi[i - 1].immagini = [im(i, i == 6 ? "accende" : "sorvola")] }
    Compilatore.varia(&atti, piani: { _ in ["intero", "medio", "macro"] }, camera: { $0 == "sorvola" })
    let v = atti[0].immagini.prefix(5).map { $0.vista.piano + ($0.vista.lato ?? "") }
    ok("figure ripetute: sempre viste in modo diverso", Set(v).count == 5 && zip(v, v.dropFirst()).allSatisfy { $0 != $1 }, "\(v)")
    ok("figure ripetute: la prima e l'evento non si toccano", v[0] == "interotre_quarti" && atti[0].immagini.prefix(5).allSatisfy { $0.evento == "sorvola" } && atti[0].immagini[5].vista.lato == "tre_quarti")
    // gia' rossa: non puo' ridiventare rossa. Gia' accesa: non si riaccende
    func co(_ i: Int, _ e: String, _ c: String?, _ t: String = "frase") -> Scena.Immagine { var m = im(i, e); if let c { m.argomenti = ["colore": .testo(c)] }; m.taglio = t; return m }
    var due: [Scena.Atto] = [.init(id: "A1", causa: "c", continua: true)]
    due[0].frasi = [.init(id: "F1", testo: "x", detto: "x", fatti: [])]
    due[0].frasi[0].immagini = [co(1, "trasforma", "rosso"), co(2, "trasforma", "verde"), co(3, "trasforma", "rosso"), co(4, "accende", nil), co(5, "accende", nil, "no"), co(6, "trasforma", "rosso")]
    Compilatore.varia(&due, piani: { _ in ["intero", "medio", "macro"] }, camera: { $0 == "sorvola" })
    ok("un cambiamento gia' avvenuto non si ripete", due[0].immagini.map(\.evento) == ["trasforma", "trasforma", "trasforma", "accende", "sorvola", "sorvola"], "\(due[0].immagini.map(\.evento))")
}
await provaCreato(); await provaGenerata(); await provaRiferimenti(); await provaUnione()
await provaGiro()
await provaPuntate(); provaInsieme(); try await provaMancanti()
await provaMiglioria()
await provaTreShort()
await provaTestoTuo(); await provaRegiaScritta()
await provaSchema()
await provaOggetti()
await provaMisto()
await provaRicette()
await provaPosti()
await provaMontaggio()
await provaRegia()
print(no == 0 ? "GIRO: \(si) prove riuscite" : "KO \(no) prove fallite, \(si) riuscite")
exit(no == 0 ? 0 : 1)
