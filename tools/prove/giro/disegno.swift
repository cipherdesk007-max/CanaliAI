import Foundation

/// I componenti fatti nel laboratorio, dentro la scena: si mettono, si tolgono, e i dati storti si rifiutano.
enum DisegnoFinto {
    static let fotogrammi = [
        "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACQAAAAoCAYAAACWwljjAAAAK0lEQVR42u3OMQ0AQAjAQJzg6/37AAf8wsZd0r0RAAAAADCol7WZoXtD8NFoQsUxgSxlHwAAAABJRU5ErkJggg==",
        "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACQAAAAoCAYAAACWwljjAAAAM0lEQVR42u3OMQ0AMAgAQZzgq/59gASGMpG75PePAACAL/WyNjNkyJAhQ4YMGTJ0bQgGDYIFd4bdxDz4AAAAAElFTkSuQmCC",
        "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACQAAAAoCAYAAACWwljjAAAAOUlEQVR42u3OMQ0AMAgAQZzgq/59gASWMpDcJ79fhLRcvayfAwEBAQEBAQEBAQEBAQEBAQHdAklDDZW2KdtP5nONAAAAAElFTkSuQmCC",
    ]
    static let video = DisegnoVideo(genere: "percento", programma: "prova", fotogrammi: fotogrammi)
    static var soggetto: SoggettoCreato { .disegni(["d1": video], dice: ["d1": "una percentuale: Corpo umano"]) }
}
func proveDisegno(_ cat: Catalogo, _ K: ControlloScena, _ scena: Scena) {
    let D = DisegnoFinto.video, g = Giro(catalogo: cat, controllo: K, chiedi: { _, _, _, _ in "" })
    var l = Giro.Lavoro(id: "x", seme: 1, domanda: "d", fonti: []); l.creati = scena.creati; l.scena = scena
    ok("disegno: i dati buoni passano", SoggettoCreato.guasti([SoggettoCreato.chiaveDisegno: DisegnoFinto.soggetto]).isEmpty, "\(SoggettoCreato.guasti([SoggettoCreato.chiaveDisegno: DisegnoFinto.soggetto]))")
    for (n, f) in [("un indirizzo", ["https://esempio.it/a.png", D.fotogrammi[0]]), ("uno solo", [D.fotogrammi[0]]), ("troppo pesanti", Array(repeating: "data:image/png;base64," + String(repeating: "A", count: 390_000), count: 9))] {
        ok("disegno: \(n) no", !SoggettoCreato.guasti([SoggettoCreato.chiaveDisegno: .disegni(["d1": .init(genere: "grafico", fotogrammi: f)], dice: [:])]).isEmpty)
    }
    guard let f = scena.frasi.first(where: { !$0.testo.hasSuffix("?") }), let n = g.mettiDisegno(l, frase: f.id, D, dice: "una percentuale: Corpo umano"), let s = n.scena else { ok("disegno: entra nella scena", false); return }
    let m = s.frasi.first { $0.id == f.id }!.immagini
    ok("disegno: entra nella sua frase, al posto della figura", m.count == 1 && m[0].parte == "disegno.d1" && m[0].evento == "forma" && s.creati?[SoggettoCreato.chiaveDisegno] != nil && s.frasi.map(\.testo) == scena.frasi.map(\.testo))
    ok("disegno: la scena passa tutti i controlli", ControlloScena(catalogo: cat.con(n.creati)).controlla(s).filter { $0.livello != "avvisa" }.isEmpty, "\(ControlloScena(catalogo: cat.con(n.creati)).controlla(s))")
    ok("disegno: prima di pubblicare lo guarda la persona", n.creatiUsati.contains { $0.via == .disegno } && !n.tutteProvate)
    ok("disegno: quella frase non e' piu' da riempire", !g.con(cat.con(n.creati)).frasiDaRiempire(n).contains { $0.id == f.id })
    let t = g.togliDisegno(n, frase: f.id, prima: l)?.scena
    ok("disegno: tolto, la scena torna com'era", t?.frasi == scena.frasi && t?.soggetti == scena.soggetti && t?.creati == scena.creati, "\(String(describing: t?.soggetti.keys)) \(scena.soggetti.keys)")
    // al massimo tre
    var x: Giro.Lavoro? = l; let F = scena.frasi.map(\.id); var messi = 0
    for id in F { if let y = x.flatMap({ g.mettiDisegno($0, frase: id, D, dice: "x") }) { x = y; messi += 1 } }
    ok("disegno: al massimo tre in un video", messi == min(3, F.count), "\(messi)")
}
