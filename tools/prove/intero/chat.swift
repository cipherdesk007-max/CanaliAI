import Foundation
@testable import App

// chat CASO DOVE: la frase della persona passa per ChatStore vero e finisce nella richiesta di un video. Il video lo fa poi percorso.swift: qui createProject e' quello finto della prova della chat.
setvbuf(stdout, nil, _IONBF, 0)
struct Caso: Decodable { var frase: String, argomento: String }
struct Detta: Encodable { var argomento: String, lungo: Bool, indicazioni: String, figure: [String], circa: Int?, chiamate: Int }
let caso = try JSONDecoder().decode(Caso.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("caso.json")))
let modello = Registrato(URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("chat"), diario: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("diario-chat.txt"))
func fuori(_ t: String) -> Never { print("ERRORE: " + t); exit(1) }
await MLXEngine.shared.imposta(durata: 1)
await MLXEngine.shared.scegli { s, p in modello.modello("Chat", s, p) }
await MainActor.run { MediaFiles.docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
let store = await MainActor.run { () -> AppStore in let s = AppStore(); s.channels = [Channel(title: "Prova")]; return s }
let canale = await store.channels[0].id
await ContestoChat.$conversazione.withValue(canale) {
    await MainActor.run { ChatStore.shared.messages.append(ChatMessage(fromUser: true, text: caso.frase)) }
    await ChatStore.shared.elabora(caso.frase, vista: nil, store: store)
}
// il lavoro va in coda: si aspetta che esca
for _ in 0..<600 { if await !store.projects.isEmpty { break }; try await Task.sleep(nanoseconds: 50_000_000) }
guard let p = await store.projects.first else { fuori("dalla chat non e' uscito nessun video. Ultima risposta: \(await ChatStore.shared.messages.last?.text ?? "niente")") }
let i = p.indicazioni ?? .init(), argomento = Indicazioni.senzaNote(p.topic)
let d = await Detta(argomento: argomento, lungo: p.kind == .long, indicazioni: i.perIlModello, figure: i.figure, circa: i.circa, chiamate: MLXEngine.shared.chiamate.count)
guard argomento == caso.argomento, !d.lungo else { fuori("dalla frase \"\(caso.frase)\" esce l'argomento \"\(argomento)\"\(d.lungo ? " (video lungo)" : "") invece di \"\(caso.argomento)\"") }
guard i.alGiroNuovo else { fuori("la richiesta finirebbe sulla strada vecchia: \(d.indicazioni)") }
modello.chiudi()
try JSONEncoder().encode(d).write(to: URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("detta.json"))
print("chat: \"\(caso.frase)\" -> \(argomento)\(d.indicazioni.isEmpty ? "" : " " + d.indicazioni.split(separator: "\n").dropFirst().joined(separator: "; "))")
exit(0)
