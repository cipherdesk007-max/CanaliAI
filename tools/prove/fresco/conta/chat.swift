import Foundation
@testable import App
// Quante volte la chat vera sveglia il modello per i messaggi comuni (chat.sh la compila con la chat vera e il modello finto).
setvbuf(stdout, nil, _IONBF, 0)
struct Riga: Codable { var frase: String; var domande: [String] }
let risposte: @Sendable (String, String) -> String? = { _, _ in #"{"reply":"Va bene, ci penso io.","action":null}"# }
await MLXEngine.shared.imposta(durata: 1)
await MLXEngine.shared.scegli(risposte)
let chat = await MainActor.run { ChatStore.shared }, store = await MainActor.run { AppStore() }
await MainActor.run {
    var c = Channel(title: "Mare Aperto"); c.niche = "curiosita' sul mare"; c.tone = "curioso"; store.channels = [c]
    var p = VideoProject(channelId: c.id, topic: "Perche' il mare e' salato"); p.youtubeTitle = "Perche' il mare e' salato"; p.shots = [Shot(narration: "Il mare e' salato.")]
    p.views = 1200; store.projects = [store.girato(p)]; store.lento = 1
}
var righe: [Riga] = []
for f in ["ciao come va?", "stato", "statistiche", "come vanno i video?", "tendenze", "mostrami gli ultimi video", "fammi uno short sui vulcani", "fammi un video lungo su come funziona un motore",
          "fai tre idee per la settimana", "i titoli sono troppo lunghi", "perche' il cielo e' blu?"] {
    let prima = await MLXEngine.shared.chiamate.count
    await MainActor.run { chat.invia(f, store: store) }          // la strada vera: comandi veloci, coda, poi la risposta
    for _ in 0..<300 {
        try? await Task.sleep(nanoseconds: 20_000_000)
        if await MainActor.run(body: { chat.corrente == nil && chat.coda.isEmpty }) { break }
    }
    righe.append(.init(frase: f, domande: Array(await MLXEngine.shared.chiamate.dropFirst(prima))))
}
try JSONEncoder().encode(righe).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
exit(0)
