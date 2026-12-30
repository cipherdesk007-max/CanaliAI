import Foundation
@testable import App

// chat CASO DOVE: la frase della persona passa per ChatStore vero e finisce nella richiesta di un video. Il video lo fa poi percorso.swift: qui createProject e' quello finto della prova della chat.
setvbuf(stdout, nil, _IONBF, 0)
/// `scene`: la frase e' un prompt completo, con le scene. `canale`: dove deve finire.
struct Caso: Decodable { var frase: String, argomento: String, canale: String?, scene: Bool? }
struct Detta: Encodable { var argomento: String, lungo: Bool, indicazioni: String, figure: [String], circa: Int?, chiamate: Int, testo: String? = nil }
let caso = try JSONDecoder().decode(Caso.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("caso.json")))
let modello = Registrato(URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("chat"), diario: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("diario-chat.txt"))
func fuori(_ t: String) -> Never { print("ERRORE: " + t); exit(1) }
await MLXEngine.shared.imposta(durata: 1)
await MLXEngine.shared.scegli { s, p in modello.modello("Chat", s, p) }
await MainActor.run { MediaFiles.docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
let store = await MainActor.run { () -> AppStore in let s = AppStore(); s.channels = [Channel(title: "Prova")] + (caso.canale.map { [Channel(title: $0)] } ?? []); return s }
let canale = await store.channels[0].id
await ContestoChat.$conversazione.withValue(canale) {
    await MainActor.run { ChatStore.shared.messages.append(ChatMessage(fromUser: true, text: caso.frase)) }
    // l'ordine di ChatCoda: un testo della persona si legge prima di tutto il resto
    if caso.scene == true, await ChatStore.shared.testoMio(caso.frase, store: store) { return }
    await ChatStore.shared.elabora(caso.frase, vista: nil, store: store)
}
// il lavoro va in coda: si aspetta che esca
for _ in 0..<600 { if await !store.projects.isEmpty { break }; try await Task.sleep(nanoseconds: 50_000_000) }
guard let p = await store.projects.first else { fuori("dalla chat non e' uscito nessun video. Ultima risposta: \(await ChatStore.shared.messages.last?.text ?? "niente")") }
if let n = caso.canale { guard await store.channels.first(where: { $0.id == p.channelId })?.title == n else { fuori("il video non e' finito sul canale \"\(n)\"") } }
if caso.scene == true {
    // il prompt e' arrivato intero, e il titolo e' il suo argomento
    guard let x = await store.dalTesto.first, x.testo == caso.frase.trimmingCharacters(in: .whitespacesAndNewlines), x.titolo == caso.argomento else { fuori("dal prompt con le scene esce \"\(await store.dalTesto.first?.titolo ?? "niente")\" invece di \"\(caso.argomento)\"") }
    modello.chiudi()
    try JSONEncoder().encode(Detta(argomento: x.titolo, lungo: false, indicazioni: "", figure: [], circa: nil, chiamate: await MLXEngine.shared.chiamate.count, testo: x.testo)).write(to: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("detta.json"))
    print("chat: prompt con le scene -> \(x.titolo), canale \(caso.canale ?? "Prova"). \(await ChatStore.shared.messages.filter { !$0.fromUser && $0.text.contains("prompt") }.last?.text.prefix(300) ?? "")")
    exit(0)
}
let i = p.indicazioni ?? .init(), argomento = Indicazioni.senzaNote(p.topic)
let d = await Detta(argomento: argomento, lungo: p.kind == .long, indicazioni: i.perIlModello, figure: i.figure, circa: i.circa, chiamate: MLXEngine.shared.chiamate.count)
guard argomento == caso.argomento, !d.lungo else { fuori("dalla frase \"\(caso.frase)\" esce l'argomento \"\(argomento)\"\(d.lungo ? " (video lungo)" : "") invece di \"\(caso.argomento)\"") }
guard i.alGiroNuovo else { fuori("la richiesta finirebbe sulla strada vecchia: \(d.indicazioni)") }
modello.chiudi()
try JSONEncoder().encode(d).write(to: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("detta.json"))
print("chat: \"\(caso.frase)\" -> \(argomento)\(d.indicazioni.isEmpty ? "" : " " + d.indicazioni.split(separator: "\n").dropFirst().joined(separator: "; "))")
exit(0)
