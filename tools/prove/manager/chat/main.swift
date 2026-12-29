import Foundation
@testable import App
UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)   // su Mac restano le preferenze della prova di prima
// bash tools/prove/manager/chat.sh   (con SWC = il comando swiftc)
setvbuf(stdout, nil, _IONBF, 0)
var ok = 0, ko = 0
func prova(_ n: String, _ c: Bool, _ x: @autoclosure () -> Any = "") { if c { ok += 1 } else { ko += 1; print("NO  \(n)  \(x())") } }
UserDefaults.standard.set(false, forKey: "webResearch")
Freno.prova = { nil }     // il disco pieno di chi prova non c'entra: sotto 1,5 GB l'app si ferma, e fa bene
YouTubeExtra.base = "http://127.0.0.1:\(CommandLine.arguments[1])"

let commenti = "risposta breve a un commento", titoloIdee = "\"topics\""
/// Propone sempre idee nuove, risponde ai commenti; in chat dice quello che gli si dice con `imposta`.
let nomiIdee = ["Come dormono i delfini", "La memoria degli elefanti", "Il polpo e i suoi tre cuori", "Le api e la danza del miele", "Come vedono i gufi di notte", "Il viaggio delle balene", "Le formiche e i loro ponti", "Il veleno delle vipere", "Come cacciano i ragni", "Il letargo degli orsi", "Il canto dei grilli", "La velocita' dei ghepardi"]
nonisolated(unsafe) var giro = 0
await MLXEngine.shared.scegli { sistema, domanda in
    if sistema.contains(commenti) { return "Grazie Ada! Il polpo ha davvero tre cuori." }
    if sistema.contains(MotoreLibero.segno) { return nil }
    if (sistema + domanda).contains("topics") { giro += 4; return "{\"topics\":[" + (0..<4).map { "\"\(nomiIdee[(giro + $0) % nomiIdee.count])\"" }.joined(separator: ",") + "]}" }
    return "{}"
}
@MainActor func ultima() -> String { ChatStore.shared.messages.di(ChatStore.shared.aperta).last { !$0.fromUser && $0.attivita == nil }?.text ?? "" }
/// Come scrivere nel campo della chat: passa dalla fila vera. Torna quello che l'app ha risposto li'.
@MainActor func scrivo(_ s: String, _ store: AppStore) async -> String {
    let chat = ChatStore.shared, c = chat.aperta
    func testi() -> [String] { chat.messages.di(c).filter { $0.attivita == nil }.map(\.text) }
    let n = testi().count; chat.invia(s, store: store)
    for _ in 0..<2000 {
        try? await Task.sleep(nanoseconds: 5_000_000)
        if chat.corrente == nil, chat.caricamenti.isEmpty, testi().count > n + 1, !chat.coda.contains(where: { $0.azione == nil }) { break }
    }
    return testi().dropFirst(n + 1).joined(separator: "\n--\n")
}
@MainActor func tutto() async {
    let store = AppStore(), chat = ChatStore.shared, g = Gestione.shared
    store.lento = 5
    func dico(_ s: String) async -> String { await scrivo(s, store) }
    func lavora() async { while store.autopilotRunning || store.busy != nil || !g.inCoda.isEmpty { try? await Task.sleep(nanoseconds: 5_000_000) } }
    var c = Channel(title: "Animali"); c.pilotaConcesso = true; c.niche = "curiosita' sugli animali"; c.youtubeChannelId = "UCmio"; c.videosPerDay = 2; c.autopilot = true; c.privacy = .public; c.mix = .shorts
    store.update(c); let id = c.id
    chat.collega(store); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(id)
    prova("canale nuovo: insieme", store.channel(id)?.decide == .insieme)

    // idee, scelta, produzione, ok prima di pubblicare
    var r = await dico("dammi 3 idee")
    prova("3 idee numerate con un perche'", Piano.proposte(store.channel(id)!).map(\.numero) == [1, 2, 3] && r.contains("Perche':"), r)
    let nomi = Piano.proposte(store.channel(id)!).map(\.testo)
    r = await dico("ok"); prova("\"ok\" con piu' idee: chiede quali", r.contains("Quali") && store.creati.isEmpty, r)
    let prima = await MLXEngine.shared.chiamate.count
    r = await dico("ok la 1 e la 3"); await lavora()
    let dopo = await MLXEngine.shared.chiamate.count
    prova("scelta capita senza modello", r.contains("Approvata: \(nomi[0])") && prima == dopo, r)
    prova("fatti solo i due approvati, nell'ordine", store.projects.reversed().map(\.topic) == [nomi[0], nomi[2]], store.projects.map(\.topic))
    prova("niente e' uscito", store.caricati.isEmpty)
    prova("chiede l'ok mostrando titolo e testo", ultima().contains("Pronto da pubblicare") && ultima().contains("Tutto su"), ultima())
    prova("una domanda alla volta: il secondo aspetta in fila", ultima().contains(nomi[0]) && g.domande.fila.count == 1 && chat.testoOggi(store).contains("Da pubblicare: \(nomi[2])"), g.domande)
    r = await dico("sì"); prova("si' = pubblica quello mostrato, solo quello", store.titoliCaricati == [nomi[0]], (r, store.caricati))
    prova("poi mostra il secondo", ultima().contains("Titolo: \(nomi[2])"), ultima())
    ContestoChat.nelCanale(id) { chat.post("Un avviso qualunque dell'app") }
    r = await dico("sì"); prova("se in mezzo e' arrivato altro: non pubblica, lo rifa' vedere", store.caricati.count == 1 && r.contains("Titolo: \(nomi[2])"), r)
    // il modello che sbaglia non scavalca la regola
    await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"Pubblico!","action":{"name":"pubblica","channel":"Animali"}}"#)
    r = await dico("che ne dici del primo?"); prova("anche se il modello dice pubblica: prima l'anteprima", store.caricati.count == 1 && r.contains("Pronto da pubblicare"), r)
    await MLXEngine.shared.imposta(durata: 1, risposta: #"{"reply":"ciao","action":null}"#)
    await store.uploadPending(channel: store.channel(id)!); prova("nemmeno il giro automatico lo carica", store.caricati.count == 1)
    r = await dico("no"); prova("no = resta pronto", store.caricati.count == 1 && r.contains("Resta pronto") && g.domande.video.isEmpty, r)
    r = await dico("sì"); prova("un si' senza domande non pubblica", store.caricati.count == 1, r)
    let v = store.projects.first { $0.youtubeVideoId == nil }!
    _ = await store.pubblicaApprovato(v.id); prova("ok dall'anteprima", store.caricati.count == 2)

    // detto da te, con richieste
    r = await dico("domani fai uno short sulle api di 30 secondi, di' \"Il miele non scade mai\" e evita i pesticidi"); await lavora()
    let api = store.projects.first { $0.topic == "Api" }
    prova("dettato: fatto con le richieste", api?.shots.contains { $0.narration == "Il miele non scade mai" } == true && api?.indicazioni?.secondi == 30, (api?.shots.map(\.narration), api?.indicazioni))
    prova("esce domani", api?.publishAt.map { Calendar.current.isDateInTomorrow($0) } == true, api?.publishAt as Any)
    prova("ed e' segnata come fatta", store.channel(id)?.piano?.first { $0.testo == "Api" }?.stato == .fatta)
    r = await dico("va bene"); prova("ok: caricato", store.titoliCaricati.last == "Api", store.caricati)
    // cambiato dopo l'ok
    var p = VideoProject(channelId: id, topic: "Gufi"); p.youtubeTitle = "Gufi"; p.shots = [Shot(narration: "I gufi vedono di notte.")]; await store.render(p); p = store.projects.first { $0.id == p.id }!
    p.approvato = Regia.impronta(p, copertina: ""); prova("approvato vale", store.decisione(p, .autopilota).ok)
    p.youtubeTitle = "Gufi, tutto cambiato"; prova("cambiato il titolo dopo l'ok: si richiede", !store.decisione(p, .autopilota).ok && !store.decisione(p, .utente).ok)
    p.approvato = nil; p.youtubeVideoId = "x"; store.update(p)

    // idea senza fonti
    store.fallisci = ["I draghi"]
    r = await dico("domani fai i draghi"); prova("argomento non sicuro: prima chiede", r.contains("Vuoi un video su \"I draghi\"") && !store.channel(id)!.piano!.contains { $0.testo == "I draghi" }, r)
    r = await dico("sì"); await lavora()
    prova("argomento senza fonti: fermo e lo dice", store.channel(id)?.piano?.first { $0.testo == "I draghi" }?.stato == .ferma && chat.messages.contains { $0.text.contains("si e' fermata") })
    r = await dico("cosa devo fare oggi?"); prova("oggi: la riporta fra le cose da decidere", r.contains("Idea ferma: I draghi"), r)

    // chi decide
    r = await dico("fai tutto tu"); prova("fa tutto lui: prima chiede", store.channel(id)?.decide == .insieme && r.contains("Confermi"))
    r = await dico("no"); prova("no: resta insieme", store.channel(id)?.decide == .insieme)
    r = await dico("decido io"); prova("decido io", store.channel(id)?.decide == .io)
    let giriPrima = store.projects.count, propostePrima = Piano.proposte(store.channel(id)!).count; store.runAutopilot(only: id); await lavora()
    prova("decido io: da solo non propone e non fa niente", store.projects.count == giriPrima && Piano.proposte(store.channel(id)!).count == propostePrima, (giriPrima, store.projects.map(\.topic), store.channel(id)?.piano?.map { "\($0.testo) \($0.stato)" } as Any))
    r = await dico("decidiamo insieme")

    // due canali
    var c2 = Channel(title: "Cucina Lampo"); c2.niche = "ricette"; store.update(c2); try? await Task.sleep(nanoseconds: 30_000_000); chat.apriConversazione(Conversazione.generale)
    r = await dico("mostrami il piano"); prova("due canali: chiede quale", r.contains("Su quale canale"), r)
    r = await dico("Cucina Lampo"); prova("e poi lo mostra", r.contains("Piano di Cucina Lampo"), r)
    r = await dico("domani fai uno short sulla carbonara su Cucina Lampo"); await lavora()
    prova("il nome del canale non finisce nell'argomento", store.projects.contains { $0.channelId == c2.id && $0.topic == "Carbonara" }, store.projects.map(\.topic))
    r = await dico("facciamo una serie di 2 puntate sugli elefanti per Animali"); prova("serie: puntate proposte", store.channel(id)?.piano?.filter { $0.serie == "Elefanti" }.map(\.puntata) == [1, 2] && store.channel(id)?.rubriche?.count == 1, r)
    r = await dico("nessuna"); prova("nessuna: scartate", Piano.proposte(store.channel(id)!).isEmpty)

    // profilo: prima/dopo, un si' alla volta
    r = await dico("controlla il canale Animali")
    prova("controllo e prima proposta con prima e dopo", r.contains("Controllo di Animali") && r.contains("prima: Vecchia"), r)
    prova("le promesse false non passano", !r.contains("garantiti") , r)
    var d = try? await YouTubeGestione.leggi(canale: "UCmio", token: "t"); prova("prima del si' non e' cambiato niente", d?.descrizione == "Vecchia")
    r = await dico("sì"); d = try? await YouTubeGestione.leggi(canale: "UCmio", token: "t")
    prova("dopo il si' e' cambiato, il paese resta", d?.descrizione.hasPrefix("Curiosita' vere") == true && d?.paese == "IT", r)
    g.modifiche = []

    // titolo di un video gia' online, cambiato intanto da un'altra parte
    var on = VideoProject(channelId: id, topic: "Il polpo"); on.youtubeVideoId = "v1"; on.youtubeTitle = "Il polpo"; on.shots = [Shot(narration: "Il polpo ha tre cuori.")]; on.createdAt = Date().addingTimeInterval(60); store.update(on)
    r = await dico("cambia il titolo dell'ultimo video in \"Come vincere a tennis\" su Animali"); prova("titolo che non c'entra: rifiutato", r.contains("non va"), r)
    r = await dico("Animali: cambia il titolo dell'ultimo video in \"Il polpo ha tre cuori\""); prova("titolo: prima e dopo", r.contains("prima: Il polpo") && r.contains("dopo: Il polpo ha tre cuori"), r)
    _ = try? await YouTubeGestione.json("PUT", "videos", ["part": "snippet"], token: "t", corpo: ["id": "v1", "snippet": ["title": "Cambiato a mano", "categoryId": "15"]])
    r = await dico("sì"); let ora = try? await YouTubeGestione.video("v1", token: "t"); prova("cambiato intanto: si ferma e lo dice", ora?.titolo == "Cambiato a mano" && r.contains("non ho toccato niente"), r)

    // commenti
    r = await dico("leggi i commenti di Animali"); prova("riassunto", r.contains("1 commenti") || r.contains("commenti"), r)
    if let k = g.commenti[id]?.first {
        let b = await store.bozza(k, canale: store.channel(id)!); prova("bozza pronta, non mandata", b?.contains("tre cuori") == true && g.commenti[id]?.first?.risposto == false, b as Any)
        let m = ModificaPubblica(canale: id, titolo: "Risposta", cosa: .risposta(commento: k.id, testo: b ?? ""), righe: [])
        r = await store.applica(m); prova("senza passare dalla conferma non parte", r.contains("non c'e' piu'"), r)
        g.metti(m); r = await store.applica(m); prova("confermata: mandata", g.commenti[id]?.first?.risposto == true, r)
        g.metti(m); r = await store.applica(m); prova("due volte no", r.contains("gia' risposto"), r)
    } else { prova("commenti letti", false, r) }
    let salvato = try? JSONDecoder().decode([ChatMessage].self, from: JSONEncoder().encode(chat.messages)); prova("la chat si salva", salvato?.count == chat.messages.count)
    do {   // una modifica rovinata non fa perdere le altre, e l'originale si mette da parte
        let f = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-gestione.json"), buono = try! Data(contentsOf: f)
        var j = try! JSONSerialization.jsonObject(with: buono) as! [String: Any]; j["modifiche"] = (j["modifiche"] as! [Any]) + [["boh": 1]]
        try! JSONSerialization.data(withJSONObject: j).write(to: f); Aggiornamento.rovinati = []; let x = Gestione()
        prova("gestione rovinata a meta'", Aggiornamento.rovinati == ["canaliai-gestione.json"] && x.modifiche.count == g.modifiche.count && x.mandate == g.mandate, (Aggiornamento.rovinati, x.modifiche.count, g.modifiche.count)); try! buono.write(to: f)
    }
    prova("la gestione si rilegge", { let x = Gestione(); return x.mandate == g.mandate && x.profili.count == g.profili.count }(), (Gestione().mandate, g.mandate, Gestione().profili.count, g.profili.count))
}
let fine = Task { @MainActor in await tutto(); await casi(); await incroci(); await ordini(); await chiaro(); await migliorie(); await fermare(); print("\(ok) prove della chat riuscite, \(ko) no"); exit(ko == 0 ? 0 : 1) }
await fine.value
