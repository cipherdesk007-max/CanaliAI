import Foundation

/// La regia: per ogni frase succede qualcosa che la spiega. Due scene vere di oggi (regia/*.json, le foto tolte) e quella del finestrino.
func provaRegia() async {
    let catalogo = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
    func leggi(_ n: String) -> Scena? { (try? Data(contentsOf: URL(fileURLWithPath: n))).flatMap { try? JSONDecoder().decode(Scena.self, from: $0) }.map { var s = $0; s.catalogo = catalogo.impronta; return s } }
    func lavoro(_ s: Scena) -> Giro.Lavoro { var l = Giro.Lavoro(id: s.id, seme: s.seme, domanda: s.domanda, fonti: []); l.scena = s; l.creati = s.creati; return l }
    func frase(_ s: Scena, _ i: String) -> [Scena.Immagine] { s.frasi.first { $0.id == i }?.immagini ?? [] }

    let g = giro(Finto([:])).con(catalogo), D = "tools/prove/giro/regia/"

    // il metro: il video del finestrino passa
    if let s = leggi("CanaliAI/Resources/Esempi/esempio-finestrino.scena.json") {
        let v = RegiaFinestrino.misura(s, catalogo)
        ok("regia: il finestrino passa", v.passa && v.voto >= 85, "\(v.voto) \(v.difetti(s))")
    } else { ok("regia: il finestrino c'e'", false) }

    // il ghiaccio: si vede galleggiare quando la voce lo dice, e l'acqua gela davvero
    guard let gh = leggi(D + "ghiaccio.json"), let (l, perche) = g.racconta(lavoro(gh)), let s = l.scena else { ok("regia: ghiaccio", false); return }
    for f in ["F1", "F6", "F7"] { ok("regia: in \(f) il ghiaccio galleggia", frase(s, f).map { $0.parte + " " + $0.evento } == ["liquido.ghiaccio galleggia"], "\(frase(s, f).map { $0.parte + " " + $0.evento }) \(perche)") }
    ok("regia: gelare resta gelare", frase(s, "F2").first?.evento == "raffredda" && frase(s, "F2").first?.parte == "molecole.reticolo")
    ok("regia: occupa piu' spazio: si allarga", frase(s, "F4").map(\.evento) == ["raffredda", "gonfia"], "\(frase(s, "F4").map(\.evento))")
    ok("regia: le frasi non cambiano", s.frasi.map(\.testo) == gh.frasi.map(\.testo))

    // il sottomarino: quando si parla delle casse si guarda dentro, mai di nuovo la cosa intera
    guard let so = leggi(D + "sottomarino.json"), let (m, _) = g.racconta(lavoro(so)), let t = m.scena else { ok("regia: sottomarino", false); return }
    let casse = "creato_sottomarino.casse_zavorra"
    for f in ["F2", "F6", "F14"] { ok("regia: in \(f) si resta dentro", !frase(t, f).isEmpty && frase(t, f).allSatisfy { $0.parte == casse }, "\(frase(t, f).map(\.parte))") }
    ok("regia: l'acqua entra e poi esce", frase(t, "F6").last?.evento == "riempie" && frase(t, "F14").last?.evento == "svuota")
    ok("regia: dentro e' un'altra distanza", frase(t, "F6").first.map { Scala.di($0, t, catalogo.con(t.creati)) } == .dentro)
    ok("regia: premuto due volte, la seconda da vicino", frase(t, "F11").first { $0.evento == "spinge" }?.vista.piano == "macro" && frase(t, "F10").first { $0.evento == "spinge" }?.vista.piano != "macro")

    // tutto insieme: il voto sale, i controlli restano verdi, nessun evento si perde, e a rifarlo non cambia piu' il racconto
    for (n, x) in [("ghiaccio", gh), ("sottomarino", so)] {
        var l = lavoro(x); if let y = g.racconta(l) { l = y.lavoro }; await g.comeFinestrino(&l)
        guard let z = l.scena else { ok("regia: \(n)", false); continue }
        let C = catalogo.con(x.creati), a = RegiaFinestrino.misura(x, C), b = RegiaFinestrino.misura(z, C)
        ok("regia: \(n), il voto sale", b.voto > a.voto, "\(a.voto) -> \(b.voto)")
        ok("regia: \(n), controlli verdi", !g.con(C).controllo.controlla(z).contains(where: \.blocca), "\(g.con(C).controllo.controlla(z).filter(\.blocca))")
        ok("regia: \(n), mai un pezzo nascosto indicato da fuori", !z.immagini.contains { i in C.creati?[z.soggetti[PianoVideo.nome(i.parte)]?.costruttore ?? ""]?.interna(PianoVideo.resto(i.parte)) == true && !Scala.recipiente(i.parte, z) })
    }

    // non si inventa: senza il verbo, o con un nome solo, la scena resta com'e'
    var no = gh; no.atti[0].frasi[0].testo = "Perché il ghiaccio è freddo?"
    ok("regia: senza il verbo non galleggia niente", g.racconta(lavoro(no))?.lavoro.scena.map { frase($0, "F1").first?.parte.hasPrefix("molecole") == true } ?? true)
    var ing = gh; ing.lingua = "en"
    ok("regia: solo in italiano", g.racconta(lavoro(ing)) == nil)
    ok("regia: le frasi scelte dalla persona non si toccano", { var l = lavoro(gh); l.mie = gh.frasi.map(\.id); return g.racconta(l) == nil }())
}
