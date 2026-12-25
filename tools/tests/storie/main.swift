import Foundation

// Prove di storie e duelli con i file veri dell'app. Uso: tools/tests/storie/run.sh (serve swiftc)
var sbagli = 0
func check(_ ok: Bool, _ cosa: String) { if !ok { sbagli += 1; print("NO   \(cosa)") } }

/// Motore finto: risponde con i testi dati, in ordine.
actor Finto: LLMEngine {
    nonisolated let name = "finto"
    var risposte: [String]; private(set) var domande: [String] = []
    init(_ r: [String]) { risposte = r }
    func complete(system: String, prompt: String) async throws -> String { domande.append(prompt); return risposte.count > 1 ? risposte.removeFirst() : risposte[0] }
}

// MARK: riconoscere
let duelli: [(String, Storie.Genere, String?, String?)] = [
    ("fai un video di Naruto contro Iron Man", .confronto, "Naruto", "Iron Man"),
    ("fammi uno short naruto vs iron man", .confronto, "Naruto", "Iron man"),
    ("Naruto che combatte contro Iron Man", .confronto, "Naruto", "Iron Man"),
    ("voglio un duello tra Batman e Goku", .confronto, "Batman", "Goku"),
    ("crea un video in cui un robot combatte contro un drago", .duello, "Robot", "Drago"),
    ("un vichingo contro un cowboy", .duello, "Vichingo", "Cowboy"),
    ("fai un duello tra Zorbax e Miralda, sono miei", .duello, "Zorbax", "Miralda"),
]
for (t, g, a, b) in duelli {
    let r = Storie.richiesta(t)
    check(r?.genere == g && r?.a == a && r?.b == b, "\"\(t)\" -> \(String(describing: r))")
    check(ChatBrain.quickIntent(t)?.name == "crea_storia", "comando per \"\(t)\"")
}
for t in ["inventa una storia su un robot che cerca il mare", "raccontami una storia di un drago", "fai una favola con una volpe", "fai un video con una storia d'avventura"] { check(Storie.richiesta(t)?.genere == .storia, t) }
for t in ["fai un video sulla storia di Roma", "fai uno short sui rimedi contro il mal di testa", "fai un video sulla guerra contro Cartagine", "fai un video contro le truffe online", "pubblica il video di Naruto contro Iron Man", "chi vince tra Naruto e Goku?",
          "siamo tutti contro il fumo", "stato", "fai uno Short", "fai uno short sui buchi neri", "perche' il cielo e' blu?", "fai un video sulla differenza tra virus e batteri", "fai un video sulla lotta all'inquinamento"] {
    check(Storie.richiesta(t) == nil, "non e' una storia: \(t) -> \(String(describing: Storie.richiesta(t)))")
}
check(Storie.richiesta("fai un video su questo https://it.wikipedia.org/x", titolo: "Goku vs Superman | Wiki")?.b == "Superman", "titolo della pagina")
check(Storie.richiesta("lui contro Iron Man https://x.it", titolo: "Naruto Uzumaki - Wikipedia")?.a == "Naruto Uzumaki", "lui = pagina")
check(Storie.richiesta("https://youtu.be/x", titolo: "Come fare il pane") == nil, "pagina normale")
check(Storie.azione("fai una classifica dei pianeti piu' grandi")?.name == "crea_short", "classifica = fatti controllati")
check(Storie.nomi("Naruto che trova un tesoro") .first == "Naruto" && Storie.nomi("un robot che incontra Pikachu").contains { $0.contains("Pikachu") } && Storie.nomi("un robot e un drago").isEmpty, "nomi nelle storie \(Storie.nomi("un robot che incontra Pikachu"))")

// MARK: chi e'
func f(_ t: String, _ x: [String], _ a: Int = 0) -> [Grounding.Fact] { x.enumerated().map { .init(title: t, text: $1, article: a, index: $0, url: "") } }
check(Storie.natura("Naruto", fatti: f("Naruto Uzumaki", ["Naruto Uzumaki e' un personaggio immaginario, protagonista del manga omonimo."])) == .finzione, "finzione")
check(Storie.natura("Iron Man", fatti: f("Iron Man", ["Iron Man (Tony Stark) e' un personaggio dei fumetti."])) == .finzione, "supereroe")
check(Storie.natura("Mario Rossi", fatti: f("Mario Rossi", ["Mario Rossi (Roma, 1 gennaio 1980) e' un ex calciatore italiano, protagonista di molte stagioni."])) == .persona, "persona vera")
check(Storie.natura("Mario Rossi", fatti: f("Mario Rossi", ["Mario Rossi e' stato un attore italiano, noto per il personaggio di Tizio."])) == .persona, "attore")
check(Storie.natura("Torino", fatti: f("Torino", ["Torino e' un comune italiano."])) == .altro && Storie.natura("Zorbax", fatti: f("Torino", ["Torino e' un comune."])) == .ignoto, "altro e ignoto")

// MARK: campioni e coreografia
let nota = Storie.Richiesta(genere: .confronto, argomento: "x", a: "Fuoco Man", b: "Robot X")
check(Set((0..<40).map { Storie.scegli(nota, seme: $0).0.id }).count >= 5, "per i nomi famosi decide solo il seme")
let gen = Storie.richiesta("un robot contro un drago")!, (ga, gb) = Storie.scegli(gen, seme: 7)
check(ga.id == "ottone" && gb.id == "cenere", "robot e drago: \(ga.id) \(gb.id)")
let frasi = ["Chi vincera' questa notte sul tetto?", "Ottone attacca con un pugno ma Cenere lo para subito.", "Cenere lancia una sfera di fuoco che illumina tutta la citta' intera.", "Ottone schiva e risponde con un calcio volante potentissimo.", "Uno dei due sta per cadere, il colpo decisivo arriva adesso.", "Segui il canale per il prossimo scontro."]
for seme in 0..<300 {
    for vince in ["a", "b", "pari"] {
        for g in [Storie.Genere.duello, .storia, .confronto] {
            let (a, b) = Storie.scegli(.init(genere: g, argomento: ""), seme: seme)
            let s = Storie.regia(frasi.map { .init(testo: $0, modo: "boh", mosse: [.init(chi: "z", mossa: "laser", esito: "?"), .init(chi: "a", mossa: "pugno", esito: "ko")]) }, a: a, b: b, genere: g, vince: vince, seme: seme)
            check(a != b && s.count == frasi.count && s.last?.mode == .vittoria && s.last?.vince == vince, "forma \(seme)")
            let ko = s.flatMap(\.beats).filter { $0.esito == .ko }
            check(ko.count == (vince == "pari" ? 0 : 1) && (vince == "pari" || ko[0].chi == vince), "un solo KO, di chi vince (\(seme) \(g) \(vince): \(ko.count))")
            check(s.allSatisfy { $0.hpA >= 0 && $0.hpB >= 0 && $0.beats.count <= 4 && $0.beats.allSatisfy { $0.danno >= 0 && $0.danno <= 1 } }, "energia")
            let fine = s.last!; check(vince == "pari" ? fine.hpA > 0.2 && fine.hpB > 0.2 : vince == "a" ? fine.hpB == 0 && fine.hpA > 0.3 : fine.hpA == 0 && fine.hpB > 0.3, "finale coerente \(seme) \(vince) \(fine.hpA) \(fine.hpB)")
            for d in s where !d.beats.isEmpty {
                for dur in [1.8, 3, 4.5, 8] {
                    let t = DuelScene.tempi(d.beats, durata: dur)
                    check(t[0] > 0.2 && t.last! < dur && zip(t, t.dropFirst()).allSatisfy { $1 - $0 > 0.25 }, "tempi \(t) in \(dur)")
                }
            }
        }
    }
}

// MARK: nomi di altri fuori da argomento, titolo e tag
do {
    let a = Storie.campione("zefira"), b = Storie.campione("basalto")
    func pulita(_ t: String, famosi: [String] = [], ignoti: [String] = []) -> Storie.Richiesta { Storie.ripulita(Storie.richiesta(t)!, famosi: famosi, ignoti: ignoti, a, b) }
    let p = pulita("inventa una storia su Elio Mosca che rapina una banca", ignoti: ["Elio Mosca"])
    check(p.argomento == "Zefira che rapina una banca" && p.a == p.argomento, "ignoto: \(p.argomento)")
    for (p, n) in [(pulita("inventa una storia su Topolino che trova un tesoro", famosi: ["Topolino"]), "Topolino"), (pulita("Goku contro Zorbax", famosi: ["Goku"], ignoti: ["Zorbax"]), "Goku"), (pulita("Goku contro Zorbax", famosi: ["Goku"], ignoti: ["Zorbax"]), "Zorbax")] {
        check(![p.argomento, p.a ?? "", p.b ?? ""].joined(separator: " ").contains(n), "\(n) resta in \(p)")
    }
    check(pulita("inventa una storia su un robot che vola").argomento == "un robot che vola", "senza nomi non cambia niente")
    check(Storie.proprio("Elio", in: "Elio che vola") && Storie.proprio("mario rossi", in: "mario rossi che ruba") && !Storie.proprio("fratelli", in: "due fratelli") && !Storie.proprio("faro spento", in: "il faro spento"), "nome proprio")
}

// MARK: autore
let canale = Channel(title: "Prova")
func squadra(_ r: [String]) -> (AgentTeam, Finto) { let e = Finto(r); return (AgentTeam(engine: e) { _, _ in }, e) }
let buono = #"{"titolo": "La notte dei due rivali", "descrizione": "Un duello sul tetto. #storia", "vince": "a", "scene": [{"testo": "Chi restera' in piedi su questo tetto?", "tipo": "vs"}, {"testo": "Ottone parte con un pugno velocissimo.", "tipo": "azione", "mosse": [{"chi": "a", "mossa": "pugno", "esito": "parata"}]}, {"testo": "Cenere risponde con una fiammata che accende il buio.", "tipo": "azione", "mosse": [{"chi": "b", "mossa": "energia", "esito": "colpo"}]}, {"testo": "Ottone si rialza e trova l'ultima energia.", "tipo": "azione"}, {"testo": "Un solo colpo decide tutto.", "tipo": "azione"}, {"testo": "Segui il canale per la rivincita.", "tipo": "vittoria"}]}"#
do {
    let (t, e) = squadra(["boh", buono])
    let r = try await t.racconto(gen, a: ga, b: gb, nomi: (ga.nome, gb.nome), vietati: [], channel: canale)
    let n = await e.domande.count
    check(n == 2 && r.righe.count == 6 && r.vince == "a" && r.righe[2].mosse.first?.mossa == "energia", "copione letto \(n) \(r.righe.count)")
    let nomiVeri = r.righe.map(\.testo)
    check(nomiVeri.allSatisfy { buono.contains($0) }, "il testo e' solo quello del modello")
} catch { check(false, "autore: \(error)") }
for cattivo in ["boh", buono.replacingOccurrences(of: "Cenere", with: "Naruto"), "{\"scene\": []}"] {
    let (t, _) = squadra([cattivo])
    do { _ = try await t.racconto(gen, a: ga, b: gb, nomi: (ga.nome, gb.nome), vietati: [], channel: canale); check(false, "copione cattivo accettato") } catch { check(error.localizedDescription.contains("niente testi finti"), "\(error)") }
}
do {
    let (t, e) = squadra([buono])
    do { _ = try await t.racconto(.init(genere: .storia, argomento: "Cenere", a: "Cenere"), a: ga, b: gb, nomi: (ga.nome, gb.nome), vietati: ["Cenere"], channel: canale); check(false, "nome vietato accettato") } catch {}
    let d = await e.domande[0]; check(!d.contains("Idea: Cenere"), "il nome famoso non arriva al modello")
}
let fatti = f("Naruto Uzumaki", ["Naruto Uzumaki e' un ninja capace di creare copie di se stesso.", "Naruto ospita dentro di se' lo spirito della volpe a nove code.", "Naruto ha una grande resistenza e recupera in fretta."])
    + f("Iron Man", ["Iron Man indossa un'armatura che gli permette di volare.", "L'armatura di Iron Man lancia raggi repulsori dalle mani.", "Iron Man e' Tony Stark, un inventore geniale."], 1)
func confr(_ ipotesi: String) -> String { "{\"titolo\": \"Naruto contro Iron Man: chi vincerebbe?\", \"descrizione\": \"Un confronto tra Naruto e Iron Man. #naruto\", \"scene\": [{\"testo\": \"Naruto contro Iron Man: chi vincerebbe?\"}, {\"testo\": \"Naruto e' un ninja e crea copie di se stesso [1]\"}, {\"testo\": \"Iron Man indossa un'armatura che gli permette di volare [4]\"}, {\"testo\": \"Naruto ospita lo spirito della volpe a nove code [2]\"}, {\"testo\": \"L'armatura di Iron Man lancia raggi repulsori dalle mani [5]\"}, {\"testo\": \"\(ipotesi)\"}, {\"testo\": \"E tu cosa ne pensi?\"}]}" }
let sfida = Storie.richiesta("fai un video di Naruto contro Iron Man")!
do {
    let (t, _) = squadra([confr("Naruto batte Iron Man."), confr("Secondo me Naruto potrebbe avere una resistenza piu' grande, ma e' solo un'ipotesi.")])
    let r = try await t.confronto(sfida, fatti: fatti, channel: canale)
    check(r.vince == "pari" && r.righe.contains { Storie.ipotesi($0.testo) && $0.testo.contains("Secondo me") } && !r.righe.contains { $0.testo.contains("batte") }, "verdetto come ipotesi: \(r.righe.map(\.testo))")
    check(!r.righe.contains { $0.testo.contains("[") }, "niente note nel testo")
} catch { check(false, "confronto: \(error.localizedDescription)") }

// MARK: diritti e immagini
check(MediaScena.risposta("ok") == nil && MediaScena.risposta("ho i diritti") == .si && MediaScena.risposta("no") == .no && MediaScena.risposta("non ho i diritti") == .no && MediaScena.risposta("le ho scaricate da google, ho i diritti") == .no, "conferma esplicita")
check(MediaScena.vuole("usala nel prossimo video") && !MediaScena.vuole("impara questo stile"), "vuole usarle")
var p = VideoProject(channelId: canale.id, topic: "x"); p.shots = (0..<6).map { Shot(narration: "frase \($0)") }; p.shots[2].duel = DuelScene(mode: .azione, a: "zefira", b: "cenere", arena: .tetto)
check(MediaScena.distribuisci([["Esempi/a.jpg"], ["Esempi/b.jpg", "Esempi/c.jpg"]], in: &p) && p.shots.first?.media == nil && p.shots.last?.media == nil && p.shots.filter { $0.media != nil }.count == 2 && p.shots.allSatisfy { $0.media == nil || $0.duel == nil }, "distribuite")

// MARK: progetti vecchi e nuovi
var vecchio = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
check(vecchio["fiction"] == nil, "campo assente nei video normali")
vecchio["shots"] = (vecchio["shots"] as! [[String: Any]]).map { var x = $0; x["duel"] = nil; x["media"] = nil; return x }
check((try? JSONDecoder().decode(VideoProject.self, from: JSONSerialization.data(withJSONObject: vecchio)))?.shots.count == 6, "JSON vecchio")
p.shots[1].duel = DuelScene(mode: .azione, a: "zefira", b: "cenere", arena: .tetto, beats: [.init(chi: "a", mossa: .energia, esito: .colpo, danno: 0.2, forte: true)])
check((try? JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(p))) == p, "andata e ritorno")
let suoni = SFXRules.cues([.init(start: 10, duration: 4, style: "reveal", hasTitle: false, opensChapter: false, duel: p.shots[1].duel)], kit: .cinematic, mood: .epic)
let t0 = 10 + DuelScene.tempi(p.shots[1].duel!.beats, durata: 4)[0]
check(suoni.contains { $0.kind == .punch && abs($0.t - t0) < 1e-9 } && suoni.contains { $0.kind == .impact } && suoni.contains { $0.kind == .swell }, "suoni sull'impatto: \(suoni.map { "\($0.kind.rawValue)@\($0.t)" })")

struct Caso: Codable { var colpi: [DuelScene.Colpo]; var durata: Double; var tempi: [Double] }
if CommandLine.arguments.count > 2 {
    let casi = (0..<30).flatMap { seme -> [Caso] in
        Storie.regia(frasi.map { .init(testo: $0) }, a: Storie.campioni[0], b: Storie.campioni[1], genere: .duello, vince: "a", seme: seme).filter { !$0.beats.isEmpty }.map { d in
            let dur = 1.5 + Double(seme) * 0.31
            return Caso(colpi: d.beats, durata: dur, tempi: DuelScene.tempi(d.beats, durata: dur))
        }
    }
    try! JSONEncoder().encode(casi).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
}

// spec di esempio per scena, Mac e fotogrammi
if CommandLine.arguments.count > 1 {
    let (a, b) = Storie.scegli(gen, seme: 5), r = frasi.map { Storie.Riga(testo: $0) }
    p.shots = zip(frasi, Storie.regia(r, a: a, b: b, genere: .duello, vince: "a", seme: 5)).map { var s = Shot(narration: $0); s.duel = $1; s.duration = 4; return s }
    p.shots[0].title = "Chi vincera'?"; p.fiction = true
    let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
    try! e.encode(SceneSpec(project: p)).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
print(sbagli == 0 ? "storie: ok" : "storie: \(sbagli) errori"); exit(sbagli == 0 ? 0 : 1)
