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

    // le stesse parole dicono anche altro: una cosa pronta entra solo se e' gia' nel video o se la domanda chiede proprio quel fatto
    func con(_ domanda: String, _ testo: String, _ togli: Bool = true) -> [String] {
        var x = gh; x.domanda = domanda; x.atti[0].frasi[0].testo = testo; x.atti[0].frasi[0].sottotitoli = []; x.atti[0].frasi[0].immagini = [x.atti[0].frasi[0].immagini[0]]
        x.atti[0].frasi[0].immagini[0].parola = String(testo.split(separator: " ")[1]); x.atti[0].frasi[0].immagini[0].volta = 1
        var l = lavoro(x); l.domanda = domanda
        return frase(g.racconta(l)?.lavoro.scena ?? x, "F1").map { $0.parte + " " + $0.evento }
    }
    for (d, t) in [("Perché una montagna può franare?", "I massi pesanti cadono a terra."), ("Come si difendeva un castello?", "Le pietre pesanti cadono a terra con un boato."), ("Come nasce una campana?", "Il metallo liquido scende nello stampo sotto terra."),
                   ("Come funziona una locomotiva a vapore?", "L'acqua arriva nei tubi di ferro della caldaia."), ("Come si difendeva un castello?", "L'acqua arriva al ponte con le catene di ferro."), ("Come fa la rana a respirare?", "L'acqua fredda scende verso il fondo e la rana dorme."),
                   ("Perché il pinguino non gela?", "La corrente fredda sale dal fondo e l'acqua porta i pesci."), ("Perché i metalli pesanti cadono?", "I massi pesanti cadono a terra.")] {
        ok("regia: niente scena d'altri: \(t)", con(d, t).allSatisfy { $0.hasPrefix("molecole.") }, "\(con(d, t))")
    }
    ok("regia: la domanda chiede quel fatto: si vede", con("Perché il ghiaccio galleggia?", "Perché il ghiaccio galleggia sull'acqua?") == ["liquido.ghiaccio galleggia"], "\(con("Perché il ghiaccio galleggia?", "Perché il ghiaccio galleggia sull'acqua?"))")
    ok("regia: la domanda chiede il pianeta, e ci arriva", con("Perché i metalli pesanti sono scesi verso il centro della Terra?", "I metalli pesanti sono scesi nel centro della Terra.").first == "terra.metalli immerge", "\(con("Perché i metalli pesanti sono scesi verso il centro della Terra?", "I metalli pesanti sono scesi nel centro della Terra."))")

    // un serbatoio si mostra solo dove c'e' un serbatoio, con dentro un liquido o un gas detto dalla frase
    for (p, t, si) in [("casse_zavorra", "L'acqua di mare riempie le casse di zavorra.", true), ("caldaia", "La caldaia si riempie di vapore ad alta pressione.", true), ("serbatoio", "Il serbatoio si svuota dell'aria.", true), ("cisterna", "La cisterna si riempie subito d’acqua.", true),
                       ("sotterranei", "I sotterranei si riempiono di animali.", false), ("cassa_armonica", "La cassa armonica si riempie d'aria.", false), ("semi", "I semi si riempiono di olio.", false), ("serbatoio", "Il serbatoio si riempie di monete vicino al mare.", false), ("polmoni", "I polmoni si riempiono d'aria.", false), ("bottega", "La bottega si riempie d'acqua.", false)] {
        ok("serbatoio \(si ? "si'" : "no"): \(t)", (Scala.cavo(p) && Scala.contenuto(t)) == si)
    }
    let flussi = (try? String(contentsOfFile: "CanaliAI/Resources/Scene/lib/cs-flussi.js", encoding: .utf8))?.replacingOccurrences(of: "\\\\", with: "\\") ?? ""
    ok("serbatoi: gli stessi elenchi nella pagina", flussi.contains("\"" + Scala.recipienti + "\"") && flussi.contains("'" + Scala.fluidi + "'"))

    // l'ultima frase parla di una parte precisa: si guarda quella, anche se tornare alla cosa intera alzerebbe il voto
    do {
        var x = so; let a = x.atti.indices.last!, b = x.atti[a].frasi.indices.last!
        var u = x.immagini.first { $0.parte == casse && catalogo.eventi[$0.evento]?.tipo == "camera" } ?? x.immagini[0]
        u.parte = "creato_sottomarino.scafo"; u.evento = "avvicina"; u.insieme = []; u.etichette = []; u.parola = "sottomarino"; u.volta = 1; u.taglio = "frase"; u.id = "I99"
        x.atti[a].frasi[b].immagini = [u]; var l = lavoro(x); await g.comeFinestrino(&l)
        ok("regia: l'ultima frase resta sulla parte di cui parla", l.scena.map { $0.frasi.last!.immagini.last!.parte } == "creato_sottomarino.scafo", "\(l.scena.map { $0.frasi.last!.immagini.map { $0.parte + " " + $0.evento } } ?? [])")
    }

    // non si inventa: senza il verbo, o con un nome solo, la scena resta com'e'
    var no = gh; no.atti[0].frasi[0].testo = "Perché il ghiaccio è freddo?"
    ok("regia: senza il verbo non galleggia niente", g.racconta(lavoro(no))?.lavoro.scena.map { frase($0, "F1").first?.parte.hasPrefix("molecole") == true } ?? true)
    var ing = gh; ing.lingua = "en"
    ok("regia: solo in italiano", g.racconta(lavoro(ing)) == nil)
    ok("regia: le frasi scelte dalla persona non si toccano", { var l = lavoro(gh); l.mie = gh.frasi.map(\.id); return g.racconta(l) == nil }())
}
