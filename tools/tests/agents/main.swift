import Foundation

// Prova i VERI file Swift degli agenti (tools/tests/run_agents.sh): stessi risultati del riferimento Python,
// e nessun video quando il modello non risponde bene.
var errors = 0, checks = 0
func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { errors += 1; if errors < 40 { print("KO", what) } } }

let data = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: [[String: Any]]]
let topic = "Perche' il mare e' salato"
for c in data["scripts"]! {
    let t = c["text"] as! String
    let d = ScriptParser.script(t), a = ScriptParser.accept(d, topic: topic)
    check((d?.lines ?? []) == c["lines"] as! [String], "frasi: \(t.prefix(300))\n   \(d?.lines ?? [])\n   \(c["lines"]!)")
    check((a != nil) == (c["ok"] as! Bool), "accettato: \(t.prefix(200))")
    if let a {
        check(a.script.title == c["title"] as! String, "titolo: \(a.script.title) / \(c["title"]!)")
        check(a.script.lines == c["final"] as! [String], "frasi finali: \(a.script.lines) / \(c["final"]!)")
        check(a.script.description == c["description"] as! String, "descrizione: \(a.script.description) / \(c["description"]!)")
        check(a.script.tags == c["tags"] as! [String], "tag: \(a.script.tags) / \(c["tags"]!)")
        check(a.problems == c["problems"] as! [String], "problemi: \(a.problems) / \(c["problems"]!)")
    }
    check(ScriptParser.chapters(t).lines == c["chapters"] as! [String], "capitoli: \(ScriptParser.chapters(t).lines) / \(c["chapters"]!)")
    check(ScriptParser.topics(t) == c["topics"] as! [String], "argomenti: \(ScriptParser.topics(t)) / \(c["topics"]!)")
}
for c in data["titles"]! { let o = ScriptParser.screenTitle(c["raw"] as! String, line: c["line"] as! String); check(o == c["out"] as! String, "schermo \(o) / \(c["out"]!)") }
for c in data["phrases"]! { let o = ScriptParser.keyPhrase(c["line"] as! String); check(o == c["out"] as! String, "frase chiave \(o) / \(c["out"]!)") }
for c in data["hooks"]! {
    let l = c["line"] as! String
    check(RuleBook.stripFillers(l) == c["fillers"] as! String, "riempitivi \(RuleBook.stripFillers(l)) / \(c["fillers"]!)")
    check(RuleBook.shortenHook(RuleBook.stripFillers(l)) == c["hook"] as! String, "gancio \(l)")
    check(RuleBook.shortenInvite(l) == c["invite"] as! String, "invito \(RuleBook.shortenInvite(l)) / \(c["invite"]!)")
}
for c in data["offtopic"]! {
    let o = RuleBook.isOffTopic(lines: c["lines"] as! [String], title: c["title"] as! String, topic: c["topic"] as! String)
    check(o == c["out"] as! Bool, "fuori tema: \(c)")
}
check(LookPicker.rules != nil, "looks.json non letto")
for c in data["looks"]! {
    let i = c["input"] as! [String: Any]
    var ch = Channel(title: "x"); ch.niche = i["niche"] as? String ?? ""
    ch.look = (i["channel_look"] as? String).flatMap { VideoLook(rawValue: $0) }
    ch.lookLocked = i["locked"] as? Bool
    ch.allowedLooks = (i["allowed"] as? [String])?.compactMap { VideoLook(rawValue: $0) }
    let r = LookPicker.pick(topic: i["topic"] as! String, channel: ch, hint: i["hint"] as? String,
                            recent: (i["recent"] as? [String] ?? []).compactMap { VideoLook(rawValue: $0) }, seed: c["seed"] as! Int)
    check(r.look.rawValue == c["look"] as! String && r.mood.rawValue == c["mood"] as! String, "look \(i) \(r) / \(c["look"]!) \(c["mood"]!)")
    check(LookPicker.variant(r.look, seed: c["seed"] as! Int) == c["variant"] as! Int, "variante")
}
for l in VideoLook.allCases { check(LookPicker.rules?.looks[l.rawValue]?.variants == l.variants, "numero varianti \(l)") }

// ---- catena completa con un motore finto
actor Fake: LLMEngine {
    nonisolated let name = "finto"
    var answers: [String]; var calls = 0
    init(_ a: [String]) { answers = a }
    func complete(system: String, prompt: String) async throws -> String {
        calls += 1
        let a = answers.count > 1 ? answers.removeFirst() : answers[0]
        if a == "SPENTO" { throw LLMError.unavailable("memoria") }
        if a == "ERRORE" { throw NSError(domain: "rete", code: 1) }
        return a
    }
}
let good = "{\"youtubeTitle\": \"Perche' il mare e' salato\", \"lines\": [\"Perche' il mare sa di sale e i fiumi no?\", \"La pioggia scioglie piano i sali nascosti dentro le rocce delle montagne.\", \"I fiumi li portano al mare da milioni di anni, un granello alla volta.\", \"Poi il Sole fa evaporare l'acqua, ma il sale resta tutto li'.\", \"Cosi' ogni litro di mare contiene circa trentacinque grammi di sale.\", \"Segui il canale per altri segreti del mare.\"]}"
let lines = "TITOLO: Il mare salato\n1. Perche' il mare sa di sale e i fiumi no?\n2. La pioggia scioglie piano i sali delle rocce.\n3. I fiumi li portano al mare da milioni di anni.\n4. Il Sole fa evaporare l'acqua, ma il sale resta.\n5. Ogni litro contiene trentacinque grammi di sale, piu' di un pugno per ogni secchio.\n6. Segui il canale per altri segreti."
let template = "{\"lines\": [\"Programmazione e AI: pronto a scoprirlo?\", \"Ecco la cosa che quasi nessuno conosce.\", \"Guardala da vicino: cambia tutto.\", \"E adesso immagina le conseguenze.\", \"Se ti e' piaciuto, iscriviti al canale.\"]}"
let ch = Channel(title: "Prova")
actor Notes { var all: [String] = []; func add(_ s: String) { all.append(s) } }
let notes = Notes()
func team(_ a: [String]?) -> (AgentTeam, Fake?) {
    let f = a.map { Fake($0) }
    return (AgentTeam(engine: f, log: { x, y in await notes.add("\(x): \(y)") }), f)
}
func writes(_ a: [String]?, _ what: String, calls: Int, ok: Bool) async {
    let (t, f) = team(a)
    do {
        let s = try await t.screenwriter(topic: topic, channel: ch)
        check(ok, "\(what): doveva fermarsi, invece \(s.lines)")
        check(!s.lines.contains { ScriptParser.isTemplate($0) }, "\(what): frasi fisse")
    } catch {
        check(!ok && error is AgentError, "\(what): \(error)")
        print("  \(what) -> \(error.localizedDescription)")
    }
    if let f { let n = await f.calls; check(n == calls, "\(what): \(n) chiamate invece di \(calls)") }
}
await writes([good], "subito giusto", calls: 1, ok: true)
await writes(["non so", lines], "giusto al secondo", calls: 2, ok: true)
await writes([good.replacingOccurrences(of: "]}", with: "")], "troncato alla fine", calls: 1, ok: true)
await writes([template], "copione predefinito", calls: 3, ok: false)
await writes([""], "vuoto", calls: 3, ok: false)
await writes(["SPENTO"], "motore spento", calls: 1, ok: false)
await writes(["ERRORE"], "errore di rete", calls: 3, ok: false)
await writes(["ERRORE", good], "errore e poi giusto", calls: 2, ok: true)
await writes(nil, "nessun motore", calls: 0, ok: false)
// fuori tema: mai un video, anche se il copione e' perfetto; se poi arriva quello giusto si usa quello
let cats = "{\"youtubeTitle\": \"Il gatto dorme molto\", \"lines\": [\"Il gatto dorme sedici ore ogni giorno.\", \"Le sue zampe hanno cuscinetti morbidi per camminare in silenzio totale.\", \"I baffi misurano la larghezza dei passaggi stretti nel buio.\", \"Con le orecchie sente suoni altissimi, molto oltre i nostri limiti.\", \"Il suo cuore batte due volte piu' veloce di quello umano.\", \"Segui il canale per altre curiosita' sui felini.\"]}"
await writes([cats], "fuori tema", calls: 3, ok: false)
await writes([cats.replacingOccurrences(of: "Il gatto dorme molto", with: "Eccoci qui")], "fuori tema senza titolo", calls: 3, ok: false)
await writes([cats, good], "fuori tema e poi giusto", calls: 2, ok: true)
// una bozza con difetti leggeri non si perde se poi il motore si ferma
let brief = "{\"youtubeTitle\": \"Perche' il mare e' salato\", \"lines\": [\"Perche' il mare e' salato e i fiumi no?\", \"La pioggia scioglie i sali delle rocce.\", \"I fiumi li portano al mare.\", \"Il Sole fa evaporare solo l'acqua.\", \"Segui il canale per altri segreti.\"]}"
await writes([brief, brief, "ERRORE"], "bozza e poi rete", calls: 3, ok: true)
await writes([brief, "SPENTO"], "bozza e poi motore spento", calls: 2, ok: true)
await writes(["boh", "boh", "ERRORE"], "risposte cattive e poi rete", calls: 3, ok: false)
do {
    let (t, _) = team(["boh"])
    let topics = await t.strategist(channel: ch, history: [], count: 1)
    check(topics.isEmpty, "stratega senza idee deve dare []")
    let o = AgentTeam.Outline(youtubeTitle: "Il mare", description: "", tags: [], chapters: ["Uno", "Due", "Tre"])
    do { _ = try await t.chapterWriter(topic: topic, outline: o, index: 0, previous: nil, channel: ch); check(false, "capitolo finto") } catch { print("  capitolo -> \(error.localizedDescription)") }
    let (g, gf) = team([cats])
    do { _ = try await g.chapterWriter(topic: topic, outline: .init(youtubeTitle: "Il mare", description: "", tags: [], chapters: ["Le rocce", "I fiumi", "Il sale"]), index: 1, previous: nil, channel: ch); check(false, "capitolo fuori tema accettato") } catch { let n = await gf!.calls; check(n == 3, "capitolo fuori tema: \(n) tentativi") }
    // progetti vecchi con le frasi fisse e scene vuote
    var old = VideoProject(channelId: ch.id, topic: "x"); old.shots = ScriptParser.template.prefix(4).map { Shot(narration: $0) }
    check(ScriptParser.isTemplateScript(old.shots.map(\.narration)), "frasi fisse non riconosciute")
    check(Shot().isBlank && Shot(narration: "Nuova frase.").isBlank && !Shot(narration: "a").isBlank && !Shot(title: "a").isBlank, "scene vuote")
    do { _ = try await t.outliner(topic: topic, channel: ch); check(false, "scaletta finta") } catch { print("  scaletta -> \(error.localizedDescription)") }
    // regista: titoli senza senso corretti, forma diversa dal video prima, numero di scene giusto
    let dir = "{\"shots\": [{\"style\": \"reveal\", \"hero\": \"knot\", \"title\": \"ECCOCI IN FUORI\"}, {\"style\": \"turntable\", \"hero\": \"knot\", \"title\": \"Cambia la materia\", \"subtitle\": \"vai oltre\"}, {\"style\": \"city\", \"title\": \"Milioni di anni\"}, {\"style\": \"orbs\", \"title\": \"Iscriviti\"}]}"
    var (r, _) = team([dir])
    r.memory.recentHeroes = [.knot]; r.memory.seed = 5
    let ls = ["Perche' il mare sa di sale?", "La pioggia scioglie i sali delle rocce.", "I fiumi li portano al mare da milioni di anni.", "Segui il canale."]
    let shots = await r.director(script: .init(youtubeTitle: topic, description: "", tags: [], lines: ls), channel: ch)
    print("  regia:", shots.map { "\($0.style.rawValue)/\($0.hero.rawValue) [\($0.title)|\($0.subtitle)]" })
    check(shots.map(\.narration) == ls, "la narrazione resta quella scritta")
    check(shots[0].hero != .knot && shots[1].hero != shots[0].hero, "forme ripetute")
    for (i, s) in shots.enumerated() where i < 3 { check(ScriptParser.allFrom(s.title, ls[i] + (i == 0 ? topic : "")), "titolo fuori tema: \(s.title)") }
    check(shots[2].title == "Milioni di anni" && shots[3].title == "Iscriviti", "titoli buoni da tenere")
    let (z, _) = team(["niente"])
    let auto = await z.director(script: .init(youtubeTitle: topic, description: "", tags: [], lines: ls), channel: ch)
    check(auto.count == 4 && auto[0].style == .reveal && !auto[0].title.isEmpty, "regia di riserva")
    // la regola del QA non inventa piu' scene
    var empty = VideoProject(channelId: ch.id, topic: "x")
    _ = RuleBook.enforce(&empty, channel: ch)
    check(empty.shots.isEmpty, "enforce non deve inventare scene")
}
// ---- file vecchi: canali e progetti senza i campi nuovi si leggono ancora
do {
    let e = JSONEncoder(), d = JSONDecoder()
    var o = try! JSONSerialization.jsonObject(with: e.encode(ch)) as! [String: Any]
    for k in ["look", "lookLocked", "allowedLooks", "brandPalette", "defaultMood"] { o.removeValue(forKey: k) }
    check((try? d.decode(Channel.self, from: JSONSerialization.data(withJSONObject: o)))?.look == nil, "canale vecchio")
    check((try? d.decode(Channel.self, from: JSONSerialization.data(withJSONObject: o))) != nil, "canale vecchio non letto")
    var p = VideoProject(channelId: ch.id, topic: "x"); p.shots = [Shot(narration: "a")]
    p.setLook(.luxury, variant: 1); p.mood = .epic
    let s = SceneSpec(project: p)
    let j = String(data: try! e.encode(s), encoding: .utf8)!
    check(j.contains("\"look\":\"luxury\"") && j.contains("\"variant\":1") && j.contains("\"mood\":\"epic\""), "spec: \(j)")
    let back = try! d.decode(VideoProject.self, from: e.encode(p))
    check(back.look == .luxury && back.lookVariant == 1 && back.palette.a == "#efc27e", "progetto nuovo")
}
print("controlli: \(checks), errori: \(errors)")
exit(errors == 0 ? 0 : 1)
