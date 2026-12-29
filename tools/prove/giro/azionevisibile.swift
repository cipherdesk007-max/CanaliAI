import Foundation

// Le azioni che si vedono (AzioneVisibile.swift): chi, che cosa fa, a che cosa. Attivo, passivo, "si", "che", "lo", "fa girare"; e quello che non si deve disegnare.
func provaAzioni() {
    func una(_ f: String, _ cose: [String]? = nil) -> String {
        let q = AzioneVisibile.passo(f) { n in cose.map { $0.contains { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(n.testa)) } } ?? (!AzioneVisibile.sciolta(n) && !Giro.senzaForma(n.testa)) }
        guard let p = q?.passo else { return "-" }
        return ([p.esito!.rawValue] + [("da:", p.da), ("a:", p.a), ("cosa:", p.cosa), ("e:", p.voci?.first), ("", p.verso?.rawValue)].compactMap { k, v in v.map { k + $0 } }).joined(separator: " ")
    }
    let casi: [(String, String)] = [
        // chi agisce, anche col passivo e col "che"
        ("I denti sollevano i perni.", "solleva da:denti a:perni"), ("La ruota viene fermata dal freno.", "ferma da:freno a:ruota"), ("La nave è spinta dal vento.", "spinge a:nave cosa:vento"),
        ("Il cilindro è bloccato da una fila di piccoli perni spinti da molle.", "ferma da:perni a:cilindro"), ("Il martello che colpisce il chiodo è pesante.", "urta da:martello a:chiodo"),
        ("Se la cabina va troppo veloce, dei freni di sicurezza la bloccano sulle guide.", "ferma da:freni di sicurezza a:cabina"), ("Quando premi il pulsante, un motore elettrico fa girare la puleggia.", "gira da:motore elettrico a:puleggia"),
        ("Il freno preme contro la ruota.", "preme da:ruota a:freno"), ("Il foglio di carta veniva premuto contro il legno bagnato.", "preme da:legno bagnato a:foglio di carta"),
        ("Allora il cilindro gira e tira indietro il chiavistello.", "tira da:cilindro a:chiavistello"), ("La foglia si stacca dal ramo.", "stacca da:ramo a:foglia"), ("La cabina è appesa a dei cavi di acciaio.", "appeso da:cavi di acciaio a:cabina"),
        // quello che non ha una forma: lo disegna il motore
        ("Prima il pistone scende e aspira una miscela di aria e benzina.", "entra da:pistone cosa:aria giu"), ("Poi il pistone risale e comprime la miscela.", "comprime da:pistone cosa:miscela su"), ("Infine il pistone risale e butta fuori i gas di scarico.", "fuori da:pistone cosa:gas di scarico su"),
        ("Lo scoppio spinge il pistone verso il basso.", "abbassa a:pistone cosa:scoppio"), ("Dal tubo esce il vapore.", "fuori da:tubo cosa:vapore"), ("La pompa spinge l'acqua nel radiatore.", "trasferisce da:pompa a:radiatore cosa:acqua"),
        ("L'inchiostro si trasferiva dal legno al foglio di carta bianco.", "trasferisce da:legno a:foglio di carta cosa:inchiostro"), ("I polmoni si riempiono di aria.", "riempie a:polmoni cosa:aria"),
        ("Se la cabina sale, il contrappeso scende.", "solleva a:cabina e:contrappeso"),
        ("Nel motore ci sono dei cilindri, e dentro ognuno un pistone va su e giù.", "solleva a:pistone alterna"),
        // quello che la frase nega, chiede o non dice non si disegna
        ("Il magnete non attira il rame.", "-"), ("La serratura non si apre.", "-"), ("Nessuna forza ferma il treno.", "-"), ("Senza la chiave la porta resta chiusa.", "-"), ("Per aprire la porta serve la chiave.", "-"), ("Come fa il ragno a sollevare la mosca?", "-"),
        ("Il coperchio impedisce al vapore di uscire.", "-"), ("Il treno passa sotto il ponte.", "-"), ("Due calamite uguali si respingono.", "-"), ("Il fulmine scalda l'aria.", "-"),
    ]
    for (f, g) in casi { let r = una(f); ok("si vede: \(f)", r == g, r) }
    // senza il disegno della seconda cosa: solo l'effetto, o niente
    ok("si vede: solo quello che cambia", una("Un motore elettrico fa girare la puleggia.", ["puleggia"]) == "gira a:puleggia" && una("Una mosca sbatte contro la tela.", ["tela"]) == "-" && una("Quando infili la chiave, i suoi denti sollevano i perni.", ["chiave", "perni"]) == "solleva da:chiave a:perni")
    // la domanda al modello: la risposta giusta e' quella letta, e ci sono lo scambio e "nessuno"
    var posti = Set<Int>()
    for (f, _) in casi { guard let p = AzioneVisibile.passo(f, corpo: { !AzioneVisibile.sciolta($0) })?.passo else { continue }; let d = AzioneVisibile.domanda(f, p), righe = d.testo.components(separatedBy: "\n"); posti.insert(d.giusta); ok("domanda: \(f)", righe.contains("\(d.giusta). \(AzioneVisibile.dice(p))") && righe.contains { $0.hasSuffix("nessuno di questi") } && Set(righe.compactMap { r in r.first?.isNumber == true ? String(r.drop { $0 != " " }) : nil }).count == righe.filter { $0.first?.isNumber == true }.count, d.testo) }
    ok("domanda: la risposta giusta non sta sempre allo stesso posto", posti.count > 1)
    // stesse parole in Swift, nella pagina e nel contratto
    func leggi(_ p: String) -> String { (try? String(contentsOfFile: p, encoding: .utf8)) ?? "" }
    let js = leggi("CanaliAI/Resources/Scene/lib/cs-schema.js"), scene = leggi("CanaliAI/Resources/Scene/lib/cs-azioni.js"), patto = leggi("CanaliAI/Resources/Scene/contratto/scena.schema.json"), due = js.components(separatedBy: "IN_DUE = [").dropFirst().first?.components(separatedBy: "]").first ?? ""
    for e in SchemaVideo.Esito.visibili { ok("azione \(e.rawValue): pagina, contratto e scena", js.contains("'\(e.rawValue)'") && patto.contains("\"\(e.rawValue)\"") && (scene.contains("\n  \(e.rawValue)(") || scene.contains("\n  \(e.rawValue):")) && due.contains("'\(e.rawValue)'") == SchemaVideo.Esito.inDue.contains(e)) }
}
