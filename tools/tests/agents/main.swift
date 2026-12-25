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
for c in data["copies"]! {
    let o = ScriptParser.copiesExample(c["lines"] as! [String], title: c["title"] as! String, topic: c["topic"] as! String)
    check(o == c["out"] as! Bool, "copia dell'esempio: \(c)")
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
    let dir = "{\"shots\": [{\"style\": \"reveal\", \"hero\": \"knot\", \"title\": \"ECCOCI IN FUORI\"}, {\"style\": \"turntable\", \"hero\": \"knot\", \"title\": \"Cambia la materia\", \"subtitle\": \"vai oltre\"}, {\"style\": \"city\", \"title\": \"Milioni di anni\"}, {\"style\": \"orbs\", \"title\": \"Il sale resta\"}]}"
    var (r, _) = team([dir])
    r.memory.seed = 5
    let ls = ["Perche' il mare sa di sale?", "La pioggia scioglie i sali delle rocce.", "I fiumi li portano al mare da milioni di anni.", "Cosi' l'acqua se ne va e il sale resta."]
    let shots = await r.director(script: .init(youtubeTitle: topic, description: "", tags: [], lines: ls), channel: ch)
    print("  regia:", shots.map { "\($0.style.rawValue)/\($0.hero.rawValue) [\($0.title)|\($0.subtitle)]" })
    check(shots.map(\.narration) == ls, "la narrazione resta quella scritta")
    check(shots.map(\.style) == [.reveal, .turntable, .city, shots[3].style] && ShotStyle.nuovi.contains(shots[3].style) && shots[3].style != .orbs, "sfere astratte chieste dal modello: \(shots.map(\.style.rawValue))")
    for (i, s) in shots.enumerated() where i < 3 { check(ScriptParser.allFrom(s.title, ls[i] + (i == 0 ? topic : "")), "titolo fuori tema: \(s.title)") }
    check(shots[2].title == "Milioni di anni" && shots[3].title == "Il sale resta", "titoli buoni da tenere")
    let (z, _) = team(["niente"])
    let auto = await z.director(script: .init(youtubeTitle: topic, description: "", tags: [], lines: ls), channel: ch)
    check(auto.count == 4 && auto[0].style == .reveal && !auto[0].title.isEmpty, "regia di riserva")
    for seme in 0..<12 {   // mai sfere astratte, nemmeno per ripiego; l'ultima scena non chiede di iscriversi
        var (y, _) = team(["niente"]); y.memory.seed = seme
        let u = await y.director(script: .init(youtubeTitle: topic, description: "", tags: [], lines: ls + ls), channel: ch)
        var pv = VideoProject(channelId: ch.id, topic: "x"); pv.shots = u; _ = RuleBook.enforce(&pv, channel: ch)
        check(!pv.shots.contains { $0.style == .orbs || $0.title == "Iscriviti" } && !zip(pv.shots, pv.shots.dropFirst()).contains { $0.style == $1.style }, "ripiego: \(pv.shots.map(\.style.rawValue))")
    }
    var vecchio = VideoProject(channelId: ch.id, topic: "x"); vecchio.shots = [Shot(style: .orbs, narration: "a"), Shot(style: .orbs, narration: "b"), Shot(style: .orbs, narration: "c")]
    _ = RuleBook.enforce(&vecchio, channel: ch); check(vecchio.shots.count == 3 && vecchio.shots[1].style == .orbs && vecchio.shots[2].style != .orbs, "video vecchio: \(vecchio.shots.map(\.style.rawValue))")
    for t in [RuleBook.writerRules, RuleBook.directorRules, RuleBook.hookRules(.fatto, long: false)] { check(!t.contains("orbs") && !t.contains("invita") && !t.contains("invito all"), "regole vecchie: \(t)") }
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
// ---- controllo dei fatti: stessi casi di training/fatti/prova_grounding.py
do {
    let g = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]).deletingLastPathComponent().appendingPathComponent("casi_grounding.json"))) as! [String: Any]
    let facts = (g["fatti"] as! [[String]]).enumerated().map { Grounding.Fact(title: $0.element[0], text: $0.element[1], article: 0, index: $0.offset, url: "") }
    for c in g["casi"] as! [[String: Any]] {
        let l = c["frase"] as! String
        let got = Grounding.verify(l, facts: facts, topic: "Il polpo").filter { !$0.hasPrefix("non si") }
        check(got == c["problemi"] as! [String], "fatti: \(l) \(got)")
    }
    let sale = ["Il mare contiene in media 35 grammi di sale per ogni litro d'acqua.", "La pioggia scioglie i sali minerali delle rocce delle montagne.",
                "I fiumi trasportano i sali disciolti fino al mare da milioni di anni.", "L'evaporazione toglie l'acqua dal mare ma lascia il sale."]
        .enumerated().map { Grounding.Fact(title: "Acqua di mare", text: $0.element, article: 0, index: $0.offset, url: "") }
    func fed(_ a: [String]) -> (AgentTeam, Fake?) { var (t, f) = team(a); t.memory.library = sale; t.memory.facts = sale; return (t, f) }
    let vero = "{\"youtubeTitle\": \"Perche' il mare e' salato\", \"description\": \"Il sale arriva dalle rocce. Lo scopri' Mario Bianchi nel 1723. #mare #sale\", \"lines\": [\"Perche' il mare e' salato e i fiumi no?\", \"La pioggia scioglie i sali delle rocce delle montagne. [2]\", \"I fiumi portano i sali al mare da milioni di anni. [3]\", \"L'acqua evapora, ma il sale resta nel mare. [4]\", \"In ogni litro ci sono circa 35 grammi di sale. [1]\", \"Segui il canale per altri segreti del mare.\"]}"
    let (t, _) = fed([vero])
    let s = try await t.screenwriter(topic: topic, channel: ch)
    check(s.lines.count == 6 && !s.lines.contains { $0.contains("[") }, "citazioni nel testo: \(s.lines)")
    check(s.sources?[1] == [2] && s.sources?[4] == [1], "fonti: \(s.sources ?? [])")
    check(s.youtubeTitle == "Perché il mare è salato", "accenti: \(s.youtubeTitle)")
    check(!s.description.contains("1723") && s.description.contains("rocce") && s.description.contains("#mare"), "descrizione: \(s.description)")
    check(Grounding.trusted(s.lines, facts: sale, topic: topic, extra: ""), "testo vero non accettato")
    check(!Grounding.trusted(s.lines + ["Nel 1723 lo scopri' Mario Bianchi."], facts: sale, topic: topic, extra: ""), "testo falso accettato")
    check(!Grounding.trusted(s.lines, facts: [], topic: topic, extra: ""), "senza fonti non e' controllato")
    let shots = await t.director(script: s, channel: ch)
    check(shots.count > 1 && shots[1].facts == [2], "fonti nelle scene")
    // una frase falsa: il modello la riscrive, o si toglie
    let falso = vero.replacingOccurrences(of: "circa 35 grammi", with: "circa 90 grammi")
    let (t2, f2) = fed([falso, "In ogni litro ci sono 35 grammi di sale."])
    let s2 = try await t2.screenwriter(topic: topic, channel: ch)
    let n2 = await f2!.calls
    check(n2 == 2, "una frase falsa si corregge da sola, senza rifare il copione: \(n2) chiamate")
    check(s2.lines.contains { $0.contains("35") } && !s2.lines.contains { $0.contains("90") }, "frase riscritta: \(s2.lines)")
    let (t3, _) = fed([falso])
    let s3 = try await t3.screenwriter(topic: topic, channel: ch)
    check(s3.lines.count == 5 && !s3.lines.contains { $0.contains("90") }, "frase tolta: \(s3.lines)")
    // la correzione puo' non riuscire: col gancio falso, o se senza le frasi false il testo e' troppo corto, si chiede un altro copione
    let ganci = ["Nel 1723 Mario Bianchi scopri' il sale nel mare.", "Perche' il mare e' salato e i fiumi no?"]
    let ganciofalso = vero.replacingOccurrences(of: ganci[1], with: ganci[0])
    for (nome, primo) in [("gancio falso", ganciofalso), ("due frasi false", ganciofalso.replacingOccurrences(of: "circa 35 grammi", with: "circa 90 grammi")),
                          ("due frasi false, gancio vero", falso.replacingOccurrences(of: "da milioni di anni", with: "da 1723 anni"))] {
        let (g, fg) = fed([primo, vero, "niente"]), x = try await g.screenwriter(topic: topic, channel: ch), n = await fg!.calls
        check(n == 2 && x.lines == s.lines, "\(nome): \(n) chiamate, \(x.lines)")
    }
    // il ritocco si fa sul copione appena letto, non su uno di prima con gli stessi difetti
    let corto = "{\"youtubeTitle\": \"Perche' il mare e' salato\", \"lines\": [\"Perche' il mare e' salato?\", \"La pioggia scioglie i sali. [2]\", \"I fiumi portano i sali al mare. [3]\", \"Il sale resta nel mare. [4]\", \"Segui il canale.\"]}"
    let lungo = vero.replacingOccurrences(of: ganci[1], with: "Perche' il mare che vediamo ogni giorno in vacanza e' salato mentre i fiumi e i laghi no?")
    for (risposta, gancio) in [("1| Perche' il mare e' salato e i laghi no?", "laghi no"), ("non saprei", "in vacanza")] {
        let (g, _) = fed([corto, lungo, risposta]), x = try await g.screenwriter(topic: topic, channel: ch)
        check(x.lines.count == 6 && x.lines[0].contains(gancio) && Array(x.lines.dropFirst()) == Array(s.lines.dropFirst()), "ritocco sul copione giusto: \(x.lines)")
    }
    // il ritocco cambia solo le frasi indicate; quelle false, copiate, troppo lunghe o senza numero restano com'erano
    let (r1, f1) = fed(["1| Un litro di mare ha 35 grammi di sale: perche'?\n3| Mario Bianchi nel 1723 porto' 900 tonnellate di sale.\nciao\n99| Il mare e' salato."])
    let rit = await r1.ritocca(s, consiglio: "apri con i 35 grammi", topic: topic, channel: ch), nr = await f1!.calls
    check(nr == 1 && rit.lines.count == s.lines.count && rit.lines[0].contains("35") && Array(rit.lines.dropFirst()) == Array(s.lines.dropFirst()) && rit.sources?.count == s.sources?.count, "ritocco: \(rit.lines)")
    check(rit.youtubeTitle == s.youtubeTitle && Grounding.trusted(rit.lines, facts: sale, topic: topic, extra: ""), "ritocco non controllato")
    for risposta in ["non saprei", "SPENTO", "1| Ciao a tutti, oggi in questo video vi racconto una cosa lunghissima e bellissima che riguarda il mare e il sale e i fiumi"] {
        let (rx, _) = fed([risposta]), x = await rx.ritocca(s, consiglio: "gancio", topic: topic, channel: ch)
        check(x.lines == s.lines, "ritocco cattivo accettato: \(x.lines)")
    }
    let (r0, f0) = fed(["1| x"]); _ = await r0.ritocca(s, consiglio: " ", topic: topic, channel: ch)
    let n0 = await f0!.calls; check(n0 == 0, "senza consiglio non si chiede niente")
    // idee di scorta
    var sc = ScorteIdee(); let ora = Date(), k = ScorteIdee.chiave(ch, lungo: false, lezioni: "")
    sc.metti(["Come dormono i delfini", "Il polpo ha tre cuori", "Perche' il cielo e' blu"], k, adesso: ora)
    check(sc.prendi(k, storia: ["Come dormono i delfini?"], adesso: ora) == "Il polpo ha tre cuori", "scorta: idea gia' fatta")
    check(sc.prendi(ScorteIdee.chiave(ch, lungo: true, lezioni: ""), storia: [], adesso: ora) == nil && sc.prendi(ScorteIdee.chiave(ch, lungo: false, lezioni: "nuova"), storia: [], adesso: ora) == nil, "scorta di un altro tipo")
    check(sc.prendi(k, storia: [], adesso: ora.addingTimeInterval(3 * 86_400)) == nil && sc.prendi(k, storia: [], adesso: ora) == nil, "scorta vecchia")
    // inventato quasi tutto: niente video
    let inventato = "{\"youtubeTitle\": \"Il mare\", \"lines\": [\"Perche' il mare e' salato?\", \"Nel 1723 Mario Bianchi verso' 900 tonnellate di sale.\", \"Il mare di Genova costa 40 milioni.\", \"La NASA ci mette 77 giorni.\", \"Segui il canale.\"]}"
    let (t4, _) = fed([inventato])
    do { let x = try await t4.screenwriter(topic: topic, channel: ch); check(false, "copione inventato accettato: \(x.lines)") } catch { check(error is AgentError, "\(error)"); print("  inventato -> \(error.localizedDescription)") }
    let (t5, _) = fed(["{\"mancano\": \"non parlano del mare\"}"])
    do { _ = try await t5.screenwriter(topic: topic, channel: ch); check(false, "mancano ignorato") } catch { check(error.localizedDescription.contains("non bastano"), "\(error)") }
    // esempio ricopiato: si ritenta, e se insiste niente video
    let copia = "{\"youtubeTitle\": \"Inflazione\", \"lines\": [\"Perché il mare è salato mentre i fiumi sono dolci?\", \"L'inflazione alza i prezzi piano piano ogni anno.\", \"Con gli stessi soldi compri meno pane.\", \"Gli stipendi salgono dopo i prezzi.\", \"Segui il canale.\"]}"
    let (t6, f6) = team([copia])
    do { _ = try await t6.screenwriter(topic: "Cos'è l'inflazione", channel: ch); check(false, "copia accettata") } catch { let n = await f6!.calls; check(n == 3 && error.localizedDescription.contains("ricopiava"), "copia: \(n) \(error.localizedDescription)") }
    var (t7, _) = team([good]); t7.memory.bestScript = good
    do { _ = try await t7.screenwriter(topic: topic, channel: ch); check(false, "video migliore ricopiato") } catch {}
    // capitoli
    let (t8, _) = fed([vero])
    let c = try await t8.chapterWriter(topic: topic, outline: .init(youtubeTitle: "Il mare", description: "", tags: [], chapters: ["Le rocce", "I fiumi", "Il sale"]), index: 1, previous: nil, channel: ch)
    check(c.lines.count == c.sources.count && !c.lines.contains { $0.contains("[") }, "capitolo: \(c)")
    // progetti vecchi: senza il segno restano da controllare
    var p = VideoProject(channelId: ch.id, topic: "x"); p.shots = [Shot(narration: "a")]
    var o = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
    check(o["factsChecked"] == nil, "campo assente")
    o.removeValue(forKey: "factsChecked")
    let old = try? JSONDecoder().decode(VideoProject.self, from: JSONSerialization.data(withJSONObject: o))
    check(old != nil && old?.factsChecked == nil && old?.shots[0].facts == nil, "progetto vecchio")
    p.factsChecked = true
    check((try? JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(p)))?.factsChecked == true, "progetto controllato")
    // registro: mai l'indirizzo firmato
    let r = Diario.breve("errore https://us.aws.cdn.hf.co/xet/abc?xip=IPSEGRETO&Signature=MEQC fine")
    check(!r.contains("SEGRETO") && !r.contains("Signature") && r.hasSuffix("fine") && r.contains("us.aws.cdn.hf.co"), "registro: \(r)")
    check(Diario.errore(URLError(.networkConnectionLost)) == "la connessione si e' interrotta", "errore di rete")
    check(Diario.breve("Perche' il mare? https://it.wikipedia.org/wiki/Mare") == "Perche' il mare? https://it.wikipedia.org/wiki/Mare", "registro normale")
} catch { check(false, "controllo dei fatti: \(error)") }
print("controlli: \(checks), errori: \(errors)")
exit(errors == 0 ? 0 : 1)
