import Foundation
@testable import App

/// I disegni che l'AI si fa per un video e "Mi serve ...": mostrati uno alla volta, tenuti, tolti, riusati.
@MainActor func componenti() async {
    let store = AppStore(), chat = ChatStore.shared, c = Conversazione.generale
    let can = Channel.aiPreset(); store.channels = [can]
    let g = Gestione.shared, permessi = Permessi.ora
    Permessi.ora = Permessi(); defer { Permessi.ora = permessi }
    var v = VideoProject(channelId: can.id, topic: "ghepardo"); v.youtubeTitle = "Il ghepardo"; store.projects = [v]
    let d = store.docs.appendingPathComponent("Giri/\(v.id.uuidString)"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    func buco(_ f: String, _ t: String) -> BucoVideo { Componenti.manca(t, frase: f)! }
    let b1 = buco("F2", "Il ghepardo corre a 110 km/h, l'uomo a 37."), b2 = buco("F3", "Il 20% dell'aria è ossigeno."), b3 = buco("F4", "La luna gira intorno alla Terra.")
    func prepara(_ stati: [(BucoVideo, ComponentiVideo.Stato)]) -> Programmino {
        var p = Programmino(scopo: Componenti.nomeTenuto(b1), tipo: .disegno, codice: "function disegna(){}", spiegazione: "x", esempi: [.init(dati: b1.dati, atteso: .nullo)]); p.genere = "grafico"
        chat.salva(.init(voci: stati.map { b, s in var x = ComponentiVideo.Voce(b, stato: s); if s == .daMostrare { x.programma = p; x.riusabile = b == b1 }; x.provato = ["un'animazione"]; return x }), v.id, store)
        store.fattoAlVideo = []; g.domande.chiudi(in: c)
        return p
    }
    func di(_ t: String) async { chat.messages.append(ChatMessage(fromUser: true, text: t)); await chat.elabora(t, vista: chat.domandaAperta?.messaggio, store: store) }
    func ultimo() -> String { chat.messages.last { !$0.fromUser }?.text ?? "" }
    func stato(_ f: String) -> ComponentiVideo.Stato? { chat.componenti(v.id, store)?.voci.first { $0.frase == f }?.stato }
    await ContestoChat.$conversazione.withValue(c) {
        var p = prepara([(b1, .daMostrare), (b3, .serve)])
        chat.mostraComponenti(v.id, store: store)
        prova("componenti: il disegno si mostra e si chiede se tenerlo", ultimo().contains("Mi mancava un grafico") && ultimo().contains("tutti i canali") && chat.domandaAperta?.cosa == .componente(v.id, frase: "F2") && chat.messages.last?.image?.hasSuffix("F2.jpg") == true, ultimo())
        await di("sì")
        prova("componenti: si' = tenuto per tutti i canali, e si vede in Cosa ha imparato", stato("F2") == .tenuto && ArchivioProgrammini.dellApp.uno(p.id) != nil && ImparaStore.shared.abilita.contains { $0.programma == p.id && $0.campo == .strumento })
        prova("componenti: per una figura che manca non chiede niente, il video si fa lo stesso", !ultimo().contains("Mi serve") && chat.domandaAperta == nil && stato("F4") == .senza, ultimo())
        // una domanda aperta da una versione di prima: si puo' ancora rispondere
        _ = prepara([(b3, .serve)]); chat.chiediFoto(v.id, "F4", store: store)
        await di("fai senza")
        prova("mi serve: fai senza", stato("F4") == .senza && chat.domandaAperta == nil && store.fattoAlVideo.isEmpty, ultimo())
        // un altro grafico tenuto prende il posto di quello di prima
        let vecchio = p.id; p = prepara([(b1, .daMostrare)]); chat.mostraComponenti(v.id, store: store); await di("si")
        prova("componenti: uno solo per tipo", ArchivioProgrammini.dellApp.uno(vecchio) == nil && ImparaStore.shared.abilita.filter { $0.nome == p.scopo }.count == 1)
        let kept = p.id
        p = prepara([(b1, .daMostrare)]); chat.mostraComponenti(v.id, store: store); await di("solo qui")
        prova("componenti: solo qui non lo tiene", stato("F2") == .soloQui && ArchivioProgrammini.dellApp.uno(p.id) == nil && ArchivioProgrammini.dellApp.uno(kept) != nil, ultimo())
        p = prepara([(b2, .daMostrare)]); chat.mostraComponenti(v.id, store: store)
        prova("componenti: se vale solo per questa frase non promette di riusarlo", ultimo().contains("Va bene cosi'?") && !ultimo().contains("canali"))
        await di("no")
        prova("componenti: no = torna la figura di prima", stato("F3") == .tolto && store.fattoAlVideo == ["togli F3"], store.fattoAlVideo)
        // riusato: lo dice e basta, e si puo' togliere
        _ = prepara([(b1, .daMostrare)]); var x = chat.componenti(v.id, store)!; x.voci[0].nuovo = false; chat.salva(x, v.id, store); chat.mostraComponenti(v.id, store: store)
        prova("componenti: riusato, nessuna domanda", ultimo().contains("ho riusato un grafico") && chat.domandaAperta == nil, ultimo())
        await di("togli il disegno"); prova("componenti: togli il disegno", store.fattoAlVideo == ["togli F2"], ultimo())
        // la foto chiesta
        let e = NSTemporaryDirectory() + "foto-" + UUID().uuidString; defer { try? FileManager.default.removeItem(atPath: e) }
        _ = prepara([(b3, .serve)]); chat.chiediFoto(v.id, "F4", store: store); await di("ti mando una foto")
        prova("mi serve: come mandarla, e i diritti", ultimo().contains("permesso") && chat.domandaAperta?.cosa == .serve(v.id, frase: "F4"), ultimo())
        try? FileManager.default.createDirectory(at: URL(fileURLWithPath: e), withIntermediateDirectories: true)
        try? Data("abc".utf8).write(to: MediaFiles.url(e + "/a.jpg")); try? Data("abcdefgh".utf8).write(to: MediaFiles.url(e + "/b.jpg"))
        await chat.sendMedia("", media: [ChatMedia(video: false, anteprima: e + "/a.jpg", fotogrammi: [e + "/a.jpg"])], channelId: nil, store: store)
        prova("mi serve: una foto che non va, si richiede", ultimo().contains("Non si vede bene") && chat.domandaAperta?.cosa == .serve(v.id, frase: "F4"), ultimo())
        await chat.sendMedia("ecco", media: [ChatMedia(video: false, anteprima: e + "/b.jpg", fotogrammi: [e + "/b.jpg"])], channelId: nil, store: store)
        prova("mi serve: la foto va in quella frase", store.fattoAlVideo.last == "foto F4 luna mia" && stato("F4") == .foto && chat.domandaAperta == nil, store.fattoAlVideo)
        // un link senza licenza non entra
        _ = prepara([(b3, .serve)]); chat.chiediFoto(v.id, "F4", store: store); await di("https://www.youtube.com/watch?v=abc")
        prova("mi serve: da YouTube non prende niente", store.fattoAlVideo.isEmpty && ultimo().contains("YouTube") && chat.domandaAperta != nil, ultimo())
        await di("no"); prova("mi serve: no = fai senza", stato("F4") == .senza, ultimo())
        _ = prepara([]); prova("componenti: niente da dire, niente messaggi", !chat.mostraComponenti(v.id, store: store))
    }
    for a in ImparaStore.shared.abilita { ImparaStore.shared.cancella(a.id) }
}
