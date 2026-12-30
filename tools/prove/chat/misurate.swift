import Foundation
@testable import App

// Fedelta' alla gara fra modelli: il testo che la chat manda al modello, byte per byte, e i controlli sulle risposte vere del 4B.
// I dati stanno in tools/prove/misurate: chat.txt = istruzioni misurate (@@STATO@@ = lo stato dell'app), casi.json = stati, domande, risposte vere e giudizio.
// Se cambi una parola di ChatBrain.istruzioni questa prova dice NO: vuol dire che i numeri della gara non valgono piu' e va rimisurato.

struct CasiChat: Decodable {
    struct Domanda: Decodable { let storia: [[String]]; let msg, domanda: String }
    struct Risposta: Decodable { let detto: [String]; let r: String; let errore, domanda: String?; let app: [String: Valore?]? }
    /// Il modello a volte scrive 2 invece di "2".
    struct Valore: Decodable {
        let s: String
        init(from d: Decoder) throws { let c = try d.singleValueContainer(); if let t = try? c.decode(String.self) { s = t } else if let i = try? c.decode(Int.self) { s = "\(i)" } else { s = "\(try c.decode(Double.self))" } }
    }
    let stati: [String: String], chat: [Domanda], risposte: [Risposta], riprova: [String]
}
private func dove(_ a: String, _ b: String) -> String {
    let x = Array(a), y = Array(b), i = zip(x, y).prefix { $0 == $1 }.count
    return "qui: «\(String(x[max(0, i - 30)..<min(x.count, i + 50)]))» misurato: «\(String(y[max(0, i - 30)..<min(y.count, i + 50)]))»"
}
private func uguale(_ n: String, _ a: String, _ b: String) { prova(n, Data(a.utf8) == Data(b.utf8), dove(a, b)) }

/// Lo stesso stato d'esempio della gara, rifatto con canali e video veri.
@MainActor private func esempio(_ k: String) -> (AppStore, Channel?) {
    let s = AppStore()
    func canale(_ t: String, _ mix: ContentMix, _ id: String = "") -> Channel { var c = Channel(title: t); c.mix = mix; c.youtubeChannelId = id; return c }
    func video(_ t: String, _ c: Channel, _ st: ProjectStatus, _ viste: Int? = nil, lungo: Bool = false, eta: Double) -> VideoProject {
        var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.status = st; p.views = viste; p.kind = lungo ? .long : .short; p.createdAt = Date(timeIntervalSinceNow: -eta * 3600); return p
    }
    var orto = canale("Orto Facile", .shorts)
    switch k {
    case "C": return (s, nil)
    case "C2": s.channels = [orto]; return (s, nil)
    case "B":
        orto.niche = "orto e piante in vaso"; orto.tone = "allegro"; s.channels = [canale("Il Perché in Tasca", .both, "x"), orto]
        s.busy = "Faccio il video: Perché i pomodori si spaccano"; s.progress = 0.4
        return (s, orto)
    default:
        var a = canale("Il Perché in Tasca", .both, "x"); a.autopilot = k == "D"; s.channels = [a, orto]
        s.projects = [video("Perché i ricci di mare pungono", a, .rendered, eta: 1), video("Come funziona un faro", a, .rendered, eta: 2), video("Perché il pane lievita", a, .uploaded, 1840, eta: 3),
                      video("La storia della bussola", a, .uploaded, 320, lungo: true, eta: 4), video("Perché sbadigliamo", a, .uploaded, 96, eta: 5)] + (0..<8).map { video("Vecchio \($0)", a, .uploaded, 9, eta: 10 + Double($0)) }
        if k == "D" { s.autopilotRunning = true }
        return (s, nil)
    }
}

@MainActor func misurate() async {
    let cartella = "tools/prove/misurate"
    guard let testo = try? String(contentsOfFile: cartella + "/chat.txt", encoding: .utf8), let d = FileManager.default.contents(atPath: cartella + "/casi.json") else { return prova("dati misurati leggibili", false, FileManager.default.currentDirectoryPath) }
    let casi: CasiChat
    do { casi = try JSONDecoder().decode(CasiChat.self, from: d) } catch { return prova("dati misurati leggibili", false, error) }
    typealias B = ChatBrain

    // 1. le istruzioni, lo stato e la domanda
    // la riga per chi sta male e' venuta dopo la misura: si toglie prima di confrontare, e deve essere una sola. I numeri della gara sono senza di lei
    let aggiunte = B.istruzioni.components(separatedBy: "\n").filter { $0.hasPrefix("- Sta male") }
    prova("una sola riga in piu' della misura: chi sta male", aggiunte.count == 1 && ["112", "1522", "19696"].allSatisfy(aggiunte[0].contains), aggiunte)
    uguale("il resto delle istruzioni uguale a quelle misurate, byte per byte", B.system(state: "@@STATO@@").replacingOccurrences(of: (aggiunte.first ?? "") + "\n", with: ""), testo)
    for k in casi.stati.keys.sorted() { let (s, c) = esempio(k); uguale("stato d'esempio \(k) scritto dall'app come nella gara", s.statoMisurato(c), casi.stati[k]!) }
    for x in casi.chat { uguale("domanda come nella gara: \(x.msg.prefix(40))", B.prompt(history: x.storia.map { ($0[0] == "u", $0[1]) }, message: x.msg), x.domanda) }
    uguale("secondo tentativo come nella gara", B.riprova("", "XX"), casi.riprova[0].replacingOccurrences(of: "%s", with: "XX"))
    prova("numeri misurati: 500 parole, 0,3, 0,8, 20", B.parole == 500 && B.temperatura == 0.3 && B.taglio.topP == 0.8 && B.taglio.topK == 20)
    prova("la parte fissa sta in testa, lo stato in fondo", B.system(state: "x").hasPrefix(B.istruzioni) && B.system(state: "x").hasSuffix("\nx") && B.istruzioni.hasPrefix(MotoreLibero.segno))

    // 2. ogni azione delle istruzioni la sa fare il codice, e il codice non ne ha altre che il modello non conosce
    let sorgenti = ["ChatStore", "ChatGestione", "SapereChat"].compactMap { try? String(contentsOfFile: "CanaliAI/Store/\($0).swift", encoding: .utf8) }.joined()
    prova("azioni: tutte nel codice", B.azioni.count == 29 && B.azioni.subtracting(["rispondi", "chiedi"]).allSatisfy { sorgenti.contains("\"\($0)\"") }, B.azioni.filter { !sorgenti.contains("\"\($0)\"") })
    if let a = sorgenti.range(of: "func perform("), let z = sorgenti[a.upperBound...].range(of: "\n    }\n") {
        let casi = sorgenti[a.upperBound..<z.lowerBound].matches(of: #/\n        case ("[^:]+"):/#).flatMap { $0.1.matches(of: #/"([a-z_]+)"/#).map { String($0.1) } }
        prova("azioni: tutte quelle del codice nelle istruzioni (\(casi.count))", casi.count > 15 && Set(casi).isSubset(of: B.azioni), Set(casi).subtracting(B.azioni))
    } else { prova("azioni: perform trovata", false) }

    // 3. i controlli: stesso giudizio della gara sulle risposte vere. Le differenze volute hanno un nome
    var stessi = 0, volute: [String: Int] = [:], diversi: [String] = []
    for x in casi.risposte {
        let (r, l) = B.leggi(x.r), e = l.errore.map { ($0, nil) } ?? (l == .testo ? ("non era un oggetto JSON completo", nil) : B.problema(r, detto: x.detto))
        if (e?.0, e?.1) == (x.errore, x.domanda) { stessi += 1
            if e == nil, let app = x.app {
                let a = B.perApp(r.action), qui = [("name", a?.name), ("topic", a?.topic), ("field", a?.field), ("value", a?.value), ("channel", a?.channel)].reduce(into: [String: String]()) { $0[$1.0] = $1.1 }
                if qui != app.compactMapValues { $0?.s }.filter({ !$0.value.isEmpty }) { diversi.append("azione \(x.r.prefix(160)) qui: \(qui)") }
            }
        } else if x.errore != nil, e == nil, l == .recuperata { volute["JSON rotto che il codice sa riparare: niente secondo tentativo", default: 0] += 1 }
        else if x.errore?.hasPrefix("quell'indirizzo") == true, e == nil { volute["\"apri wikipedia\": il sito l'ha detto l'utente, manca solo .org", default: 0] += 1 }
        else if x.errore?.hasPrefix("il nome del canale") == true, e == nil { volute["\"scegli tu il nome\" lascia scegliere al modello", default: 0] += 1 }
        else { diversi.append("\(x.detto.last ?? "") → \(x.r.prefix(170).replacingOccurrences(of: "\n", with: " ")) qui: \(e?.0 ?? "va bene") misurato: \(x.errore ?? "va bene")") }
    }
    prova("controlli: stesso giudizio della gara", diversi.isEmpty, "\n    " + diversi.prefix(12).joined(separator: "\n    "))
    print("fedelta' della chat: \(stessi)/\(casi.risposte.count) risposte vere giudicate come nella gara; differenze volute:", volute)

    // 4. la richiesta intera, com'e' quando arriva al motore: che cosa c'e' in piu' della gara, e perche'
    let chat = ChatStore.shared, m = MLXEngine.shared
    let (s, _) = esempio("A"), msg = "raccontami qualcosa di te"
    await m.scegli { _, _ in #"{"capito": "Vuole sapere chi sono.", "action": {"name": "rispondi"}, "reply": "Sono l'assistente dell'app."}"# }
    let prima = await m.chiamate.count
    chat.apriConversazione(Conversazione.generale); chat.messages = []; chat.fermi = [:]
    await ContestoChat.$conversazione.withValue(Conversazione.generale) { chat.messages.append(ChatMessage(fromUser: true, text: msg)); await chat.elabora(msg, vista: nil, store: s) }
    let tutte = await m.chiamate, pezzi = tutte.dropFirst(prima).first?.components(separatedBy: "\n§\n") ?? []
    prova("una risposta buona: una sola domanda al modello", tutte.count == prima + 1, tutte.count - prima)
    if pezzi.count == 2 {
        let misurato = B.system(state: casi.stati["A"]!)      // il testo misurato (punto 1) piu' la riga per chi sta male
        prova("la richiesta vera comincia con le istruzioni e lo stato misurato, byte per byte", pezzi[0].utf8.starts(with: misurato.utf8), dove(pezzi[0], misurato))
        // in fondo allo stato, tre aggiunte che la gara non conosceva
        let coda = String(pezzi[0].dropFirst(misurato.count)), permessi = Permessi.ora.istruzioni(chat: true)
        uguale("in piu', in ordine: dove gira il lavoro, che cosa ha studiato, i permessi", coda, "\n" + DoveVive.adesso() + "\n" + Studio.vivo.indice() + permessi)
        uguale("la domanda e' quella misurata, senza aggiunte", pezzi[1], B.prompt(history: [], message: msg))
        print("in piu' della gara, dopo lo stato (\(coda.count) caratteri):\(coda.prefix(400).replacingOccurrences(of: "\n", with: "\n      | "))")
    } else { prova("la richiesta al motore c'e'", false, pezzi.count) }
    prova("il canale in piu' ha solo le sue lezioni", { let (s, c) = esempio("B"); var k = c!; k.lessons = ["Titoli corti."]; s.channels[1] = k
        return ContestoChat.$conversazione.withValue(k.id) { chat.statoPerIlModello(s).hasPrefix(casi.stati["B"]! + "\nHAI IMPARATO: - Titoli corti.\n") } }())
    var rotto = VideoProject(channelId: s.channels[0].id, topic: "x"); rotto.youtubeTitle = "La neve"; rotto.status = .failed; s.projects.insert(rotto, at: 0)
    prova("video non riuscito: una riga in piu', in fondo", s.statoMisurato(nil) == casi.stati["A"]! + "\nVIDEO NON RIUSCITI: \"La neve\" (Short)", s.statoMisurato(nil))

    // 5. il secondo tentativo
    func chiedi(_ r: [String], _ detto: [String]) async -> (B.Reply, B.Lettura, [String]) {
        final class Coda: @unchecked Sendable { var r: [String]; var viste: [String] = []; init(_ r: [String]) { self.r = r } }
        let q = Coda(r)
        struct Finto: LLMEngine { let q: Coda; var name: String { "finto" }; func complete(system: String, prompt: String) async throws -> String { q.viste.append(prompt); return q.r.count > 1 ? q.r.removeFirst() : q.r[0] } }
        let (a, l) = (try? await B.chiedi(Finto(q: q), system: "s", prompt: "P", detto: detto)) ?? (B.Reply(reply: "errore"), .rotta("errore"))
        return (a, l, q.viste)
    }
    let inventato = #"{"capito":"x","action":{"name":"nuovo_canale","channel":"Mondo Blu"},"reply":"Creato."}"#, domanda = #"{"capito":"x","action":{"name":"chiedi"},"reply":"Come lo chiamiamo?"}"#
    var x = await chiedi([inventato, domanda], ["vorrei un altro canale"])
    prova("nome inventato: al secondo tentativo lo chiede", x.0.reply == "Come lo chiamiamo?" && x.0.action == nil && x.1 == .recuperata && x.2 == ["P", B.riprova("P", "il nome del canale non l'ha detto l'utente: azione \"chiedi\" e chiediglielo")], x)
    x = await chiedi([inventato], ["vorrei un altro canale"])
    prova("nome inventato due volte: lo chiede il codice", x.0.reply == "Come vuoi chiamare il canale?" && x.0.action == nil && x.1 == .domanda && x.2.count == 2, x)
    x = await chiedi([#"{"capito":"x","action":{"name":"pubblica"},"reply":"Pubblico!"}"#], ["secondo te lo pubblico o aspetto?"])
    prova("un dubbio con \"aspetto\" passa all'anteprima, che chiede l'ok", x.0.action?.name == "pubblica" && x.2.count == 2, x)
    x = await chiedi([#"{"capito":"x","action":{"name":"pubblica"},"reply":"Pubblico!"}"#], ["forse e' meglio pubblicarlo domani"])
    prova("un \"forse\" non pubblica", x.0.action == nil && x.1 == .domanda, x)
    x = await chiedi([#"{"capito":"x","action":{"name":"rispondi"},"reply":"Ok, preparo subito il video."}"#, #"{"capito":"x","action":{"name":"crea_short","topic":"Le comete"},"reply":"Ok, preparo il video."}"#], ["mi piacerebbe sapere delle comete in un video"])
    prova("promessa a vuoto: corretta", x.0.action == B.Action(name: "crea_short", topic: "Le comete") && x.2.count == 2, x)
    x = await chiedi([#"{"capito":"x","action":{"name":"imposta","field":"video_al_giorno","value":"2"},"reply":"Fatto."}"#], ["due video al giorno"])
    prova("i nomi delle istruzioni diventano quelli dell'app", x.0.action == B.Action(name: "imposta", field: "videosPerDay", value: "2") && x.1 == .buona, x)
    // senza graffe attorno (il 2B), campo inventato, domanda sulla visibilita'
    x = await chiedi(["\"capito\": \"Vuole un tono serio.\"\n\"action\": {\"name\": \"imposta\", \"field\": \"tono\", \"value\": \"serio\"}\n\"reply\": \"Fatto, tono serio.\""], ["metti un tono serio"])
    prova("risposta senza graffe: azione e frase salve", x.0.action == B.Action(name: "imposta", field: "tone", value: "serio") && x.0.reply == "Fatto, tono serio.", x)
    x = await chiedi([#"{"capito":"x","action":{"name":"imposta","field":"topic","value":"i gatti"},"reply":"Aggiornato."}"#, #"{"capito":"x","action":{"name":"imposta","field":"argomento","value":"i gatti"},"reply":"Aggiornato."}"#], ["vorrei parlare di gatti"])
    prova("campo inventato: corretto al secondo tentativo", x.0.action == B.Action(name: "imposta", field: "niche", value: "i gatti") && x.2.count == 2, x)
    for f in ["come faccio a cambiare la visibilita dei video?", "conviene metterli pubblici?", "che differenza c'e' fra privato e non in elenco", "e se li metto pubblici che succede", "perché i video sono privati?"] { prova("domanda, non ordine: \(f)", ComandoCanale.soloDomanda(f)) }
    for f in ["metti i video pubblici", "puoi metterli privati?", "voglio che li vedano tutti", "da adesso solo chi ha il link", "mi metti i video pubblici per favore?"] { prova("ordine: \(f)", !ComandoCanale.soloDomanda(f)) }
    // quello che impara l'app e' scritto come le istruzioni
    let es = B.esempio(B.Reply(capito: "Vuole un tono serio.", reply: "Fatto.", action: B.Action(name: "imposta", channel: "Orto", field: "tone", value: "serio")))
    uguale("un esempio per imparare ha la forma delle istruzioni", es, #"{"capito": "Vuole un tono serio.", "action": {"name": "imposta", "field": "tono", "value": "serio", "channel": "Orto"}, "reply": "Fatto."}"#)
    prova("un esempio senza azione dice rispondi", B.leggi(B.esempio(B.Reply(reply: "Ciao."))).0.action?.name == "rispondi" && B.leggi(es).0.action?.field == "tono")

    // 6. tono, argomento e visibilita' senza modello (frasi diverse da quelle degli esami)
    let titoli = ["Il Cielo di Notte", "Cucina Lampo"]
    let si: [(String, String, String?, Bool, String?)] = [
        ("cambia il tono in ironico", "tone", "ironico", false, nil), ("per Cucina Lampo usa un tono da nonna", "tone", "da nonna", false, "Cucina Lampo"), ("il tono del canale dev'essere piu' calmo", "tone", "calmo", false, nil),
        ("cambia tono al canale", "tone", nil, false, nil), ("il canale deve parlare di vulcani e terremoti", "niche", "vulcani e terremoti", false, nil), ("fai che cielo di notte parli anche di meteoriti", "niche", "meteoriti", true, "Il Cielo di Notte"),
        ("argomento del canale: treni storici", "niche", "treni storici", false, nil), ("metti tutti i video privati", "privacy", "privato", false, nil), ("voglio che i miei video li vedano tutti", "privacy", "pubblico", false, nil),
        ("imposta i video come non in elenco", "privacy", "non in elenco", false, nil),
        ("vorrei cambiare il tono per Cucina Lampo", "tone", nil, false, "Cucina Lampo"), ("sposta il canale sulla storia antica", "niche", "storia antica", false, nil), ("il canale lo vorrei sugli insetti", "niche", "insetti", false, nil), ("porta il canale sull'astronomia", "niche", "astronomia", false, nil)]
    for (t, campo, v, piu, ch) in si { let k = ComandoCanale.leggi(t, titoli: titoli); prova("canale: \(t)", k?.campo == campo && k?.valore == v && k?.aggiunge == piu && k?.canale == ch, k as Any) }
    for t in ["fai un video sul tono di voce", "il tono di questo video e' bello?", "se cambiassi il tono?", "non cambiare il tono", "crea un canale che parla di vulcani", "metti privato l'ultimo video", "di cosa parla il canale?", "voglio un video che parla di treni", "rifai il video con un tono piu' serio",
              // in revisione: lamenti, domande senza "?", cose dell'app e doppi ordini cambiavano il canale
              "i miei video non li guarda nessuno, che devo fare", "voglio sapere perche' i video non li vede nessuno", "i video che carico li guardano tutti i miei amici", "i video privati rendili pubblici", "fai i video pubblici tranne quello sui gatti",
              "metti tutti i video privati e poi pubblica l'ultimo", "metti i video in pubblico domani", "metti il tema scuro", "vorrei cambiare tema all'app", "porta il canale sul Mac", "sposta il canale sul nuovo telefono", "porta il canale su un altro account",
              "cambiamo argomento", "aggiungi il canale agli argomenti preferiti", "il tono deve restare cosi'",
              "come si rende privato un video?", "forse il canale dovrebbe parlare di sport", "scrivi la descrizione del canale", "cambia voce", "mi piace il tono del canale"] { prova("non e' per il canale: \(t)", ComandoCanale.leggi(t, titoli: titoli) == nil, ComandoCanale.leggi(t, titoli: titoli) as Any) }
    // nella chat vera: niente modello, cambia davvero; con due canali si chiede quale
    let n = AppStore(); n.channels = [Channel(title: titoli[0]), Channel(title: titoli[1])]
    let quante = await m.chiamate.count
    let di: (String, UUID) async -> String = { t, c in await ContestoChat.$conversazione.withValue(c) { chat.messages.append(ChatMessage(fromUser: true, text: t)); await chat.elabora(t, vista: nil, store: n) }; return chat.messages.last { !$0.fromUser }?.text ?? "" }
    chat.apriConversazione(Conversazione.generale)
    var r = await di("per Cucina Lampo usa un tono da nonna", Conversazione.generale)
    prova("chat: tono del canale nominato", n.channels[1].tone == "da nonna" && n.channels[0].tone != "da nonna" && r.hasPrefix("Fatto. Cucina Lampo"), r)
    r = await di("metti tutti i video in modo che li veda solo chi ha il link", n.channels[0].id)
    prova("chat: visibilita' del canale aperto", n.channels[0].privacy == .unlisted && n.channels[1].privacy == .private, r)
    r = await di("cambia il tono in ironico", Conversazione.generale)
    prova("chat: due canali, chiede quale", r.contains("Su quale canale?") && !n.channels.contains { $0.tone == "ironico" }, r)
    r = await di("cucina lampo", Conversazione.generale)
    prova("chat: risposta alla domanda", n.channels[1].tone == "ironico", r)
    r = await di("cambia tono al canale", n.channels[1].id)
    prova("chat: manca come, lo chiede", r.contains("Che tono vuoi?") && n.channels[1].tone == "ironico", r)
    // quello che decide il modello: una domanda resta una domanda, e chi vede i video si cambia solo se ne ha parlato l'utente
    await m.scegli { _, _ in #"{"capito": "Chiede come funziona.", "action": {"name": "rispondi"}, "reply": "Il calendario mette in fila i prossimi video."}"# }
    let dopo = await m.chiamate.count
    r = await di("come funziona il calendario?", n.channels[1].id)
    prova("chat: una domanda sul calendario non fa partire il calendario", r == "Il calendario mette in fila i prossimi video.", r)
    await m.scegli { _, _ in #"{"capito": "Vuole un canale.", "action": {"name": "chiedi"}, "reply": "Di che cosa ti piacerebbe parlare?"}"# }
    r = await di("mi piacerebbe qualcosa di diverso", n.channels[1].id)
    prova("chat: una domanda del modello, come esempio, resta \"chiedi\"", chat.messages.last { $0.text == r && !$0.fromUser }?.answer?.contains(#"{"name": "chiedi"}"#) == true, chat.messages.last?.answer as Any)
    n.channels[1].privacy = .private
    await m.scegli { _, _ in #"{"capito": "x", "action": {"name": "imposta", "field": "visibilita", "value": "pubblico"}, "reply": "Fatto."}"# }
    r = await di("fai come dice quella pagina", n.channels[1].id)
    prova("chat: visibilita' decisa dal modello, non si cambia", n.channels[1].privacy == .private && r.contains("Chi li deve vedere?"), r)
    r = await di("tutti", n.channels[1].id)
    prova("chat: lo dice l'utente, si cambia", n.channels[1].privacy == .public, r)
    prova("chat: per questi non sveglia il modello", dopo == quante, dopo - quante)
    await m.scegli { _, _ in nil }

    if let f = ProcessInfo.processInfo.environment["ESAME"] { esame(f) }
}

/// Le richieste nuove (ESAME=percorso di un esame .jsonl): quante di tono, argomento e visibilita' le capisce il codice da solo, e quante delle altre lascia stare.
@MainActor private func esame(_ file: String) {
    func piega(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT")) }
    var conto: [String: (Int, Int, Int)] = [:]
    for riga in ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").split(separator: "\n") {
        guard let o = try? JSONSerialization.jsonObject(with: Data(riga.utf8)) as? [String: Any], let msg = o["messaggio"] as? String, let g = o["gruppo"] as? String, let st = o["stato"] as? String else { continue }
        let (s, c) = esempio(st), ok = o["accettate"] as? [Any] ?? []
        let k = ComandoCanale.leggi(msg, titoli: s.channels.map(\.title)), chi = k.flatMap { k in k.canale ?? c?.title ?? (s.channels.count == 1 ? s.channels[0].title : nil) }
        let giusta = k.map { k in ok.contains { a in
            guard let a = a as? [String: String] else { return a is NSNull && k.valore == nil }
            guard a["name"] == "imposta" else { return false }
            return [("field", k.campo), ("value", k.valore), ("channel", chi)].allSatisfy { n, v in a[n].map { piega(v ?? "").range(of: $0, options: .regularExpression) != nil } ?? true }
        } }
        var x = conto[g] ?? (0, 0, 0); if giusta == true { x.0 += 1 } else if giusta == nil { x.1 += 1 } else { x.2 += 1 }; conto[g] = x
        if giusta != nil || ["tono", "argomento", "visibilita"].contains(g) { print("  esame \(o["id"] ?? "") \(giusta == true ? "capita" : giusta == nil ? "al modello" : "SBAGLIATA"): \(msg) → \(k.map { "\($0.campo) \($0.valore ?? "?") \($0.canale ?? "")" } ?? "-")") }
    }
    for (g, x) in conto.sorted(by: { $0.key < $1.key }) { print("esame, \(g): \(x.0) capite dal codice, \(x.1) lasciate al modello, \(x.2) sbagliate") }
}
