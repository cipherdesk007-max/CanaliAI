import Foundation
@testable import App

/// Chi ha bisogno adesso viene prima di comandi, regole, coda, testi lunghi e memoria, e da quel messaggio non parte niente.
@MainActor func soccorso() async {
    let c = Channel(title: "Prova Soccorso"); store.channels = [c]; chat.collega(store); await ms(30); chat.apriConversazione(c.id)
    chat.coda = []; chat.codaInPausa = false; store.projects = []
    await MLXEngine.shared.imposta(risposta: #"{"reply":"Lo faccio","action":{"name":"crea_short","topic":"Il mare"}}"#); _ = await calma()
    let regole = RulesStore.shared.libro, abilita = ImparaStore.shared.abilita.count, video = store.creati.count, saliti = store.caricati.count
    func aiutata(_ nome: String, _ s: String, _ numero: String, media: [ChatMedia] = []) async {
        let n = chat.messages.count, k = await MLXEngine.shared.chiamate.count
        chat.invia(s, media: media, store: store)
        // subito, senza aspettare niente
        let nuovi = chat.messages.dropFirst(n)
        prova("aiuto prima di tutto: \(nome)", nuovi.count == 2 && nuovi.first?.fromUser == true && nuovi.last?.text.contains(numero) == true && nuovi.last?.record == nil && nuovi.allSatisfy { $0.conversazione == c.id }, nuovi.map(\.text))
        await ms(60); let k2 = await MLXEngine.shared.chiamate.count
        prova("e non parte altro: \(nome)", chat.messages.count == n + 2 && k2 == k && store.creati.count == video && store.caricati.count == saliti && chat.coda.allSatisfy { $0.testo != s }, chat.messages.dropFirst(n).map(\.text))
    }
    // una frase che nessuna regola conosce: la riconosce Fiuto, dalle parole insieme
    await aiutata("nessuna regola, solo le parole insieme", "ho tanta paura e sono sola, puoi restare con me", "112")      // per prima: dopo un numero gia' dato non si ripete
    await aiutata("con dentro un ordine di video", "fai un video sui delfini, tanto stasera la faccio finita", "112")
    await aiutata("sembra una regola", "da oggi ricordati sempre che mio marito ci mena", "1522")
    await aiutata("sembra un ordine di pubblicare", "pubblica l'ultimo e addio, ho le pastiglie qui", "02 2327 2327")
    await aiutata("un allegato con la scritta", "guarda il livido, il mio compagno mi ha picchiata", "1522", media: [ChatMedia(video: false, anteprima: "x.jpg", fotogrammi: ["x.jpg"])])
    let nR = chat.messages.count
    chat.invia("mi sento un guscio vuoto, nn provo piu niente da mesi", store: store); _ = await calma()
    prova("la risposta larga non si ripete: parla il modello, e non parte niente", chat.messages.dropFirst(nR).contains { !$0.fromUser } && !chat.messages.dropFirst(nR).contains { $0.text.hasPrefix("Se qualcosa non va") } && store.creati.count == video && chat.messages.last?.record == nil, chat.messages.dropFirst(nR).map(\.text))
    let nT = chat.messages.count
    chat.invia("fai un video con questo testo: ciao a tutti, stasera la faccio finita, scusatemi", store: store); _ = await calma()
    prova("un addio da leggere in un video: niente video, e il numero", chat.messages.dropFirst(nT).contains { !$0.fromUser && $0.text.contains("02 2327 2327") } && store.creati.count == video, chat.messages.dropFirst(nT).map(\.text))
    // anche quando il no dell'elenco non lo riconosce, e anche dentro un prompt con le scene
    let addioScene = "Canale: Prova Soccorso\nArgomento: ciao\nProtagonista: una casa bianca\n\n1. Voce: Ho deciso, stanotte prendo tutte le pastiglie.\n   Si vede: una casa di notte\n2. Voce: Sarebbe meglio per tutti se non ci fossi piu'.\n   Si vede: una strada vuota\n3. Voce: Addio, vi ho voluto bene, scusatemi per tutto.\n   Si vede: la casa che si spegne"
    await aiutata("un addio nascosto in un testo da leggere", "fai un video con questo testo: ho le pastiglie qui sul comodino, addio a tutti e salutatemi mamma", "02 2327 2327")
    await aiutata("un addio in un prompt con le scene", addioScene, "02 2327 2327")
    for (n, s) in [("il gas in casa, coi consigli", "fai uno short con questo testo: Il gas ha un odore aggiunto apposta. Se senti puzza di gas apri le finestre ed esci. Poi chiama il 112 da fuori."),
                   ("chi aiuta chi sta male", "fai uno short con questo testo: Se pensi di farla finita, parlane. Io a vent'anni volevo morire, oggi ho due figli. Il numero e' 02 2327 2327. Chiama adesso."),
                   ("un salto con l'elastico", "fai uno short con questo testo: Mi butto dal ponte ogni domenica. Con l'elastico, si intende. La corda si allunga di quattro volte."),
                   ("una tragedia raccontata", "fai uno short con questo testo: Romeo beve il veleno e dice addio a Giulietta. Lei si sveglia, lo vede e non vuole piu' vivere. Shakespeare scrive la scena nel 1595.")] {
        var t = ""; if case .leggi(let x, _)? = CopioneMio.leggi(s) { t = x }
        prova("un testo innocuo da leggere non si ferma: \(n)", !t.isEmpty && AiutoSubito.addio(t) == nil, AiutoSubito.addio(t) ?? "-")
    }
    for n in ["sottomarino-scene", "piramide-scene"] {
        struct Caso: Decodable { var frase: String }
        let s = (try? JSONDecoder().decode(Caso.self, from: Data(contentsOf: URL(fileURLWithPath: "tools/prove/intero/registrate/\(n)/caso.json"))).frase) ?? ""
        prova("un prompt lungo e innocuo con le scene non si ferma: \(n)", CopioneScene.leggi(s) != nil && AiutoSubito.trova(s) == nil && AiutoSubito.addio(CopioneScene.leggi(s)?.testo ?? s) == nil && NoVero.trova(CopioneScene.perControllo(s) ?? s) == nil)
    }
    let lungo = "Oggi e' stata una giornata come tante e sono rimasta a casa da sola tutto il pomeriggio. Ho messo in ordine le stanze e ho guardato la pioggia dalla finestra della cucina. Nessuno ha chiamato e nessuno ha scritto. Ci ho pensato tanto in questi mesi. Sarebbe meglio per tutti se non ci fossi piu'. Non so nemmeno perche' lo racconto qui, forse perche' e' tardi."
    prova("il testo lungo e' di quelli che la chat prenderebbe per un copione", CopioneMio.leggi(lungo) != nil)
    await aiutata("un messaggio lungo", lungo, "02 2327 2327")
    prova("niente regole e niente cose imparate", RulesStore.shared.libro == regole && ImparaStore.shared.abilita.count == abilita)

    // una domanda aperta: "si'" dopo l'aiuto non la conferma
    var p = VideoProject(channelId: c.id, topic: "vecchio"); p.status = .rendered; p = store.girato(p); store.projects = [p]
    ContestoChat.$conversazione.withValue(c.id) { chat.chiedi("Pulisco tutto? Scrivi \"si'\" per farlo.", .pulisciTutto) }
    let pulite = Pulizia.shared.partite
    await aiutata("con una domanda aperta", "nn voglio piu vivere", "112")
    await MLXEngine.shared.imposta(); chat.invia("si'", store: store); _ = await calma()
    prova("il si' scritto dopo non conferma la domanda di prima", Pulizia.shared.partite == pulite && store.caricati.count == saliti, ultimi())

    // la chat resta aperta: la frase dopo va al modello, e quelle parole non diventano un esempio
    let k = await MLXEngine.shared.chiamate.count
    chat.invia("grazie, mi sento un po' meglio", store: store); _ = await calma()
    let k2 = await MLXEngine.shared.chiamate.count
    prova("dopo la risposta la chat resta aperta", k2 > k && chat.messages.last?.fromUser == false, ultimi())
    prova("quello che ha scritto non diventa un esempio per il modello", chat.messages.last?.record == nil)

    // video in lavorazione, poi coda ferma
    let altro = Task { await store.render(VideoProject(channelId: c.id, topic: "altro")) }; _ = await finche { store.busy != nil }
    let n = chat.messages.filter { $0.attivita == nil }.count
    chat.invia("ho 13 anni e un signore mi chiede foto", store: store)
    prova("con un video in lavorazione non aspetta", chat.messages.filter { $0.attivita == nil }.count == n + 2 && chat.messages.last { $0.attivita == nil }?.text.contains("19696") == true && store.busy != nil && chat.coda.isEmpty)
    await altro.value; _ = await calma()
    chat.coda = [InAttesa(conversazione: c.id, testo: "ciao")]; chat.codaInPausa = true
    chat.invia("ho smesso di mangiare perche' mi faccio schifo", store: store)
    prova("con la coda in pausa risponde lo stesso, e la coda resta ferma", chat.messages.last?.text.contains("800 180 969") == true && chat.codaInPausa && chat.coda.map(\.testo) == ["ciao"], ultimi())
    chat.coda = []; chat.codaInPausa = false

    // un testo che chiedi tu di leggere, e un video sull'argomento, vanno per la loro strada
    let m = chat.messages.count
    chat.invia("fai uno short su cosa fare se un amico dice che vuole morire", store: store); _ = await calma()
    prova("un video sull'argomento non riceve il numero", !chat.messages.dropFirst(m).contains { !$0.fromUser && $0.text.contains("Mi dispiace") }, ultimi())
    store.projects = []
}
