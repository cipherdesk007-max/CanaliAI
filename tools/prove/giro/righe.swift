import Foundation

let fontiFinestrino: [Giro.Fonte] = [
    ("Finestrino degli aerei", "Il finestrino di un aereo di linea e' composto da 3 lastre, una dietro l'altra."),
    ("Finestrino degli aerei", "La lastra che tocca il passeggero serve solo a proteggere le altre dai graffi."),
    ("Pressione in cabina", "In quota la pressione dell'aria in cabina e' di 75262 Pa, mentre fuori la pressione dell'aria e' di 22632 Pa."),
    ("Finestrino degli aerei", "Il buco nella lastra di mezzo lascia passare l'aria e porta la stessa pressione sui due lati della lastra di mezzo."),
    ("Finestrino degli aerei", "Tutta la spinta dell'aria arriva sulla lastra esterna, e quella di mezzo resta di riserva se la lastra esterna si rompe."),
    ("Finestrino degli aerei", "Dal buco esce anche l'umidità, e il vetro del finestrino si appanna meno."),
].map { .init(titolo: $0.0, testo: $0.1, url: "https://example.org/finestrino") }

func provaRighe() {
    let f = fontiFinestrino.map(\.fatto)
    func s(_ r: String, _ gia: [SchedaFatto] = []) -> Result<SchedaFatto, Problema> { LettoreFatti.scheda(r, fonti: f, gia: gia) }
    func bene(_ r: String, _ gia: [SchedaFatto] = []) -> SchedaFatto? { try? s(r, gia).get() }
    func male(_ r: String, _ gia: [SchedaFatto] = []) -> String { if case .failure(let p) = s(r, gia) { return p.testo }; return "" }
    let dentro = bene("S1 | aria in cabina | pressione | 75262 | Pa | in quota | [3]")
    ok("scheda buona", dentro?.valore == 75262 && dentro?.unita == "Pa" && dentro?.citazione == f[2].text && dentro?.sito == "https://example.org/finestrino", "\(s("S1 | aria in cabina | pressione | 75262 | Pa | in quota | [3]"))")
    let fuori = bene("**S2** | aria fuori | pressione | 22.632 | pascal | - | [3] |")
    ok("grassetto, migliaia, unita' estesa", fuori?.valore == 22632 && fuori?.unita == "Pa")
    ok("numero inventato", male("S3 | aria | pressione | 101325 | Pa | - | [3]").contains("non e' scritto"))
    ok("unita' inventata", male("S3 | aria in cabina | pressione | 75262 | kg | - | [3]").contains("unita'"))
    ok("numero scambiato", male("S3 | aria fuori | pressione | 75262 | Pa | - | [3]").contains("altra cosa"), "\(s("S3 | aria fuori | pressione | 75262 | Pa | - | [3]"))")
    ok("frase che non esiste", male("S3 | aria | pressione | 3 | Pa | - | [9]").contains("numero della frase"))
    ok("fatto a parole", bene("S3 | lastra che tocca il passeggero | protegge dai graffi | - | - | - | [2]")?.valore == nil && bene("S3 | lastra che tocca il passeggero | protegge dai graffi | - | - | - | [2]") != nil)
    let sp = bene("S3 | lastra del passeggero | funzione | proteggere | dai graffi | [2]")
    ok("parole nel posto del numero", sp?.valore == nil && sp?.proprieta == "funzione proteggere dai graffi", "\(s("S3 | lastra del passeggero | funzione | proteggere | dai graffi | [2]"))")
    ok("fatto a parole inventato", male("S3 | pilota | dorme durante il volo | - | - | - | [2]").contains("non dice"))
    let r = bene("S4 | aria fuori | quota di quella dentro | = rapporto S2 S1 | - | - |", [dentro!, fuori!])
    ok("conto", abs((r?.valore ?? 0) - 0.3007) < 0.001 && r?.perLaScena?.origine == "calcolo", "\(s("S4 | aria fuori | quota di quella dentro | = rapporto S2 S1 | - | - |", [dentro!, fuori!]))")
    ok("conto con schede ignote", male("S4 | a | b | = rapporto S8 S1 | - | -", [dentro!]).contains("schede"))
    let lastre = bene("S5 | finestrino di aereo | numero di lastre | 3 lastre | - | - | [1]")
    ok("unita' nel campo valore", lastre?.valore == 3 && lastre?.unita == "lastre")
    ok("conto con unita' diverse", male("S6 | a | b | = differenza S1 S5 | - | -", [dentro!, lastre!]).contains("unita' diverse"))

    // righe del copione
    func t(_ r: String) -> RigaCopione.Tipo? { RigaCopione.leggi(r)?.tipo }
    if case .atto(let a)? = t("A2 causa: l'aria spinge | scena: fin = lastre modello=finestrino_aereo foro=lastra.mezzo; aereo") { ok("atto", a.soggetti.count == 2 && a.soggetti[0].parametri["foro"] == "lastra.mezzo" && a.soggetti[1].costruttore == nil && !a.daCapo) } else { ok("atto", false) }
    if case .immagine(let m)? = t(" \"buco\" | finestrino.lastra.mezzo | si riempie livello = 0,5 | prima: vuoto | dopo: pieno | sezione vuoto |") { ok("immagine", m.parola == "buco" && m.evento == "riempie" && m.argomenti["livello"] == "0,5" && m.vista == ["sezione", "vuoto"], "\(m)") } else { ok("immagine", false) }
    if case .frase(let x, let i)? = t("F4: Sono {S1}. | S1, S2") { ok("frase", x == "Sono {S1}." && i == ["S1", "S2"]) } else { ok("frase", false) }
    for r in ["buco | lastra | apre", "buco | lastra | apre | prima: uguale | dopo: uguale | macro", "A3 | scena: lastre"] { if case .rotta? = t(r) { ok("rotta", true) } else { ok("rotta: \(r)", false) } }
    ok("righe da saltare", RigaCopione.copione("Ecco il copione:\n\n```\nS1 | aria | pressione | 3 | Pa\nF1 Ciao a tutti.\n```").count == 1)
    ok("corrette: solo quelle chieste", Giro.corrette("2) F1 Nuova frase qui.\n9) F9 Altra.\nerrore: boh", attese: [1], RigaCopione.copione("A1 causa: prova | scena: x = lastre\nF1 Vecchia.")).map(\.0) == [1])

    // soggetti
    ok("adatti", catalogo.adatti("Perché il finestrino dell'aereo ha un buco?").contains("lastre") && catalogo.adatti("Perché il ghiaccio galleggia?").isEmpty && catalogo.adatti("Perché il pane lievita?").isEmpty, "\(catalogo.adatti("Perché il ghiaccio galleggia?"))")
    for x in ["lastra", "telefono", "motori", "cuore"] where catalogo.saMostrare(x) != ["lastra", "telefono"].contains(x) { print("   saMostrare", x) }
    ok("sa mostrare", catalogo.saMostrare("lastra") && catalogo.saMostrare("telefono") && !catalogo.saMostrare("motori") && !catalogo.saMostrare("cuore"))
}

func provaTempi() {
    // detto diverso da scritto: i tempi tornano sulle parole di `testo`
    var s = try! JSONDecoder().decode(Scena.self, from: file("esempio-finestrino.scena.json"))
    s.atti[1].frasi[1].testo = "Sono 0,54 kg su ogni centimetro."; s.atti[1].frasi[1].detto = "Sono 0,54 chili su ogni centimetro."; s.atti[1].frasi[1].sottotitoli = []
    for i in s.atti[1].frasi[1].immagini.indices { s.atti[1].frasi[1].immagini[i].parola = i == 0 ? "ogni" : "centimetro"; s.atti[1].frasi[1].immagini[i].volta = 1; s.atti[1].frasi[1].immagini[i].etichette = []; s.atti[1].frasi[1].immagini[i].taglioParola = nil }
    var t = 0.5
    let v = s.frasi.map { f -> (inizio: Double, fine: Double, parole: [Double]?) in
        let w = f.detto.split(separator: " "), a = t; let p = w.indices.map { a + Double($0) * 0.36 }; t = a + Double(w.count) * 0.36 + 0.4
        return (a, t - 0.4, p)
    }
    let m = TempiScena.daVoce(s, frasi: v, durata: t + 0.6)
    ok("voce: valida", controllo.controlla(m, s).isEmpty, "\(controllo.controlla(m, s))")
    let f5 = m.frasi[4]
    ok("voce: kg prende il tempo di chili", f5.parole.map(\.testo) == ["Sono", "0,54", "kg", "su", "ogni", "centimetro."] && abs(f5.parole[2].da - (v[4].inizio + 0.72)) < 0.002 && abs(f5.parole[5].da - (v[4].inizio + 1.8)) < 0.002, "\(f5)")
    ok("apostrofo diviso", m.frasi[0].parole.map(\.testo) == ["Perché", "il", "finestrino", "dell'", "aereo", "ha", "un", "buco?"])
    // senza tempi veri: la stima stirata, con un segno nel registro
    var segni = 0
    let n = TempiScena.daVoce(s, frasi: v.enumerated().map { $0.offset == 2 ? ($0.element.inizio, $0.element.fine, nil) : $0.element }, durata: t + 0.6) { _ in segni += 1 }
    ok("voce senza tempi", segni == 1 && controllo.controlla(n, s).isEmpty)
}
private extension ControlloScena { func controlla(_ t: TempiScena, _ s: Scena) -> [ErroreScena] { controlla(s, tempi: t).filter(\.blocca) } }
