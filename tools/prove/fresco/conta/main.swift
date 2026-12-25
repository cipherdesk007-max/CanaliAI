import Foundation

// Quanto lavoro chiede l'app al modello per un video. La catena e' quella di AppStore.createProject (conta.sh controlla che l'ordine sia lo
// stesso); domande, controlli e ripetizioni sono dei file veri. Con -D PRIMA si compila sulla versione da confrontare.
let motore = Registratore()
let canale = Channel(title: "Mare Aperto")
struct Foglio: Codable { var caso: String; var chiamate: [Registratore.Chiamata] }
var fogli: [Foglio] = []

#if !PRIMA
var scorte = ScorteIdee()
#endif
func video(_ caso: String, lungo: Bool, intoppi: Bool, lingue: [String], quanti: Int = 1) async throws {
    await motore.riparti(intoppi: intoppi)
    #if !PRIMA
    scorte = ScorteIdee()
    #endif
    for _ in 0..<quanti { await motore.nuovoVideo(); try await unVideo(lungo: lungo, lingue: lingue) }
    fogli.append(.init(caso: caso, chiamate: await motore.fatte))
}
func unVideo(lungo: Bool, lingue: [String]) async throws {
    var c = canale; c.niche = "curiosita' sul mare e sugli animali"; c.tone = "curioso, semplice e veloce"; c.brief = "Spiegare il mare a chi parte da zero"
    c.lessons = ["Il gancio deve colpire nei primi due secondi.", "Frasi di narrazione brevi: massimo 22 parole.", "Niente titoli urlati."]; c.lingueExtra = lingue
    var team = AgentTeam(engine: motore, log: { a, m in if CommandLine.arguments.count > 2 { print("   \(a): \(m)") } })
    team.memory.lessons = c.lessons; team.memory.seed = 7
    let storia = ["Perche' le onde arrivano sempre a riva", "Il pesce che cammina sul fondo", "Come fanno i delfini a dormire", "La nave che sparisce dietro l'orizzonte", "Perche' le balene cantano", "Il polpo che apre i barattoli", "Quanto e' profonda la fossa delle Marianne", "Le meduse immortali"]
    #if PRIMA
    _ = try await team.ideas(channel: c, history: storia, count: 1, long: lungo)
    let tema = Testi.tema
    #else
    team.registaAI = false                      // come nell'app
    let chiave = ScorteIdee.chiave(canale, lungo: lungo, lezioni: "")
    if scorte.prendi(chiave, storia: storia) == nil {
        scorte.metti(Array(try await team.ideas(channel: c, history: storia, count: AgentTeam.scortaIdee, long: lungo).dropFirst()), chiave)
    }
    let tema = Testi.tema                       // le fonti finte parlano solo di questo
    #endif
    team.memory.library = Testi.fatti; team.memory.facts = Grounding.pick(Testi.fatti, topic: tema); team.memory.research = Grounding.block(team.memory.facts, cite: false)
    var p = VideoProject(channelId: c.id, topic: tema); p.kind = lungo ? .long : .short; p.seed = 7
    #if PRIMA
    let h = await team.artDirector(topic: tema, channel: c)
    p.hookType = LookPicker.hook(hint: h.hook, seed: 7, recent: [])
    #else
    p.hookType = LookPicker.hook(hint: nil, seed: 7, recent: [])
    #endif
    team.memory.hook = p.hookType
    if lungo {
        let o = try await team.outliner(topic: tema, channel: c)
        p.youtubeTitle = o.youtubeTitle; p.description = o.description; p.chapters = o.chapters
        var prima: String?
        for i in o.chapters.indices {
            let t = try await team.chapterWriter(topic: tema, outline: o, index: i, previous: prima, channel: c)
            p.shots += await team.direct(lines: t.lines, openTitle: o.chapters[i], openSubtitle: "", channel: c, agent: "Regia \(i + 1)", best: nil, sources: t.sources)
            prima = t.lines.last
        }
    } else {
        var s = try await team.screenwriter(topic: tema, channel: c)
        if let v = await team.critic(script: s, topic: tema, channel: c), v.score < 7 {
            #if PRIMA
            s = try await team.screenwriter(topic: tema, channel: c, feedback: v.feedback)
            #else
            s = await team.ritocca(s, consiglio: v.feedback, topic: tema, channel: c)
            #endif
        }
        p.youtubeTitle = s.youtubeTitle; p.description = s.description
        p.shots = await team.director(script: s, channel: c)
    }
    await team.qa(&p, channel: c)
    let usate = Fonti.usate(p.shots.map(\.narration), fatti: Testi.fatti, tema: tema)
    p.description = Fonti.conFonti(p.description, usate)
    await team.copertinista(&p, channel: c)
    #if PRIMA
    await team.traduttore(&p, channel: c)
    #else
    // come AppStore.traduci, coi due modelli sul telefono e la scelta automatica
    let due = PassoAI.conviene2B(caratteri: Traduttore.mancanti(p, c).count * (p.descriptionWithoutChapters.count + p.shots.reduce(0) { $0 + $1.narration.count }))
    await PassoAI.$semplice.withValue(due) { await team.traduttore(&p, channel: c) }
    #endif
    let male = (p.traduzioni ?? []).flatMap(\.problemi)
    if !male.isEmpty { print("traduzione finta non valida: \(male)"); exit(1) }
}
try await video("Short, tutto bene al primo colpo", lungo: false, intoppi: false, lingue: [])
try await video("Short, con una cosa falsa e il Critico scontento", lungo: false, intoppi: true, lingue: [])
try await video("Short in 3 lingue (italiano, inglese, spagnolo)", lungo: false, intoppi: false, lingue: ["en", "en-us", "es"].map { String($0.prefix(2)) })
try await video("Tre Short di fila, argomenti scelti dall'app", lungo: false, intoppi: false, lingue: [], quanti: 3)
try await video("Video lungo, 5 capitoli", lungo: true, intoppi: false, lingue: [])
try JSONEncoder().encode(fogli).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
