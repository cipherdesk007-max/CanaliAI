import Foundation

// Frasi vere di 18 argomenti che venivano mostrate male (contratto/mancanti.json): che cosa si legge, che cosa si ridisegna, che cosa si muove.
func provaMancanti() async throws {
struct Voce9: Decodable { var nome: String, domanda: String, frasi: [String] }
let T = Dictionary(uniqueKeysWithValues: try JSONDecoder().decode([Voce9].self, from: file("mancanti.json")).map { ($0.nome, $0) })
let cat = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json")))
func ok(_ n: String, _ b: Bool, _ x: @autoclosure () -> String = "") { mostraOK("mancanti: " + n, b, x()) }
let g = Giro(catalogo: cat, controllo: ControlloScena(catalogo: cat), chiedi: { _, s, _, _ in s == Giro.figureSystem ? "NESSUNA" : [MetodoFrasi.immaginiSystem, Giro.schemaSystem].contains(s) ? (1...24).map { "F\($0) 1" }.joined(separator: "\n") : "1" })
func parte(_ c: String, _ p: String) -> Catalogo.Parte? { cat.costruttori[c]?.parti[p] }
func passi(_ f: String) -> [SchemaVideo.Passo] { LettoreSchema(f).proposte().map(\.passo) }
func dico(_ f: String) -> String { passi(f).map { "\($0.azione): " + LettoreSchema.dice($0) }.joined(separator: " | ") }
func lav(_ k: String) -> (Giro.Lavoro, [FraseDetta]) { let v = T[k]!; return (.init(id: k, seme: 3, domanda: v.domanda, fonti: []), v.frasi.map { .init(testo: $0, citate: []) }) }
func op(_ k: String, _ i: Int) -> [Giro.Opzione] { let (l, F) = lav(k), (s, d) = g.soggettiVideo(l, F); return g.opzioni(F[i - 1].testo, s, domanda: d) }
func d(_ o: [Giro.Opzione]) -> String { o.map { "\($0.nome).\($0.parte) \($0.parola) \($0.punti)" }.joined(separator: "; ") }
func tutto(_ f: String, _ fig: [String]) -> [String] { LettorePunta(f).momenti([], figura: fig).compactMap(\.evento) }

ok("A1 pressione si esaurisce non gonfia", cat.quando("gonfia", in: "L'eruzione termina quando la pressione interna si esaurisce.", di: parte("vulcano", "gas")) == nil)
ok("A2 la pressione aumenta gonfia ancora", cat.quando("gonfia", in: "La pressione aumenta man mano che il magma cresce.", di: parte("vulcano", "gas")) != nil)
ok("A3 il lievito (nome) non gonfia", cat.quando("gonfia", in: "Nell'impasto c'è il lievito, un fungo formato da cellule minuscole.", di: parte("impasto", "insieme")) == nil)
ok("A4 l'impasto lievita gonfia ancora", cat.quando("gonfia", in: "L'impasto lievita piano.", di: parte("impasto", "insieme")) != nil)
ok("B1 il blu arriva agli occhi: non l'onda del suono", op("cielo", 6).first?.parte != "onda", d(op("cielo", 6)))
let u = cat.adatti("Di notte guardano le stelle."); ok("B2 le stelle: non il Sole", !cat.scelti("Di notte guardano le stelle.").contains("sole"), "\(u) \(cat.scelti("Di notte guardano le stelle."))")

let (l0, _) = lav("luna")
func fig(_ r: String, _ f: String) -> [String] { g.leggiFigure("1 | " + r, [("F1", f)], l0, posti: 3).map(\.cosa) }
ok("C1 come un fiume caldo", fig("fiume", "La lava scorre lungo il terreno come un fiume caldo.").isEmpty, "\(fig("fiume", "La lava scorre lungo il terreno come un fiume caldo."))")
ok("C2 d'Esta", fig("esta", "Giovanni d'Esta ha creato un nuovo modo per scrivere.").isEmpty)
ok("C3 densita e struttura", fig("densità", "La densità del ghiaccio è inferiore all'acqua.").isEmpty && fig("struttura", "La struttura cristallina rende il ghiaccio meno denso.").isEmpty)
do {
  let (l, F) = lav("luna"); _ = F
  ok("C4 il Sole c'e' nel catalogo: si usa quello, non se ne disegna un altro", g.delCatalogo("Sole", l) == "sole" && g.delCatalogo("fiume", l) == nil && g.delCatalogo("mondo", l) == nil, "\(g.delCatalogo("Sole", l) ?? "-")")
  var x = TestoTuo.lavoro(id: "luna", seme: 3, domanda: T["luna"]!.domanda, frasi: T["luna"]!.frasi); x = try await g.scriviComunque(x, crea: nil, salva: { _ in })
  let y = g.mettiSoggetto(x, frase: "F3", "sole"), m = y?.scena?.frasi.first { $0.id == "F3" }?.immagini.first
  ok("C4 e la frase mostra il Sole vero", m?.parte.hasPrefix("sole.") == true, "\(m?.parte ?? "la scena non passa") \(m?.evento ?? "")")
}
for (cosa, f) in [("densità", "La densità cala."), ("altezza", "L'altezza conta."), ("Marconi", "Guglielmo Marconi mandò il primo segnale."), ("spugna", "La roccia assorbe acqua come una spugna.")] { ok("C7 non si disegna: " + cosa, fig(cosa, f).isEmpty) }
for (cosa, f) in [("città", "La cenere copre la città."), ("calamita", "La calamita attira i chiodi."), ("spugna", "La spugna si riempie come una spugna.")] { ok("C8 si disegna ancora: " + cosa, !fig(cosa, f).isEmpty) }
ok("C5 un fiume vero passa ancora", !fig("fiume", "Il fiume scava la roccia.").isEmpty)
ok("C6 parola 'alta' non e' una cosa", fig("alta", "Un piccolo segnale elettrico nasce nella parte alta del cuore.").isEmpty)
do {
  var s = Scena.Soggetto(costruttore: "virus", parametri: [:]); _ = s
  let v = T["vulcano"]!; var l = TestoTuo.lavoro(id: "x", seme: 3, domanda: "Come funziona un virus?", frasi: ["Come funziona un virus?", "Il virus è piccolissimo.", "Il virus entra nella cellula.", "Il virus si moltiplica nella cellula.", "Gli anticorpi bloccano il virus."]); _ = v
  l = try await g.scriviComunque(l, crea: nil, salva: { _ in }); let sc = l.scena!
  for f in ["I globuli bianchi producono gli anticorpi, che si attaccano al virus.", "Gli anticorpi bloccano il virus prima che entri nelle cellule."] {
    let P = passi(f).filter { [.attacca, .blocca].contains($0.azione) }; ok("D \(f)", P.contains { !g.giaInScena($0, sc) }, P.map(LettoreSchema.dice).joined(separator: "; ")) }
  s.costruttore = "virus"
  let b = passi("Il virus si moltiplica."); ok("D3 il soggetto da solo resta la figura vera", b.filter { $0.azione == .moltiplica }.allSatisfy { g.giaInScena($0, sc) })
}
for f in ["Il ghiaccio occupa più volume dell'acqua liquida.", "La densità del ghiaccio è inferiore all'acqua.", "La luce blu viene deviata molto più di quella rossa.", "Il cuore è un muscolo grande come un pugno."] { ok("E confronto: " + f, passi(f).contains { $0.azione == .confronta }, dico(f)) }
for (f, a, b, e) in [("Il ghiaccio occupa più volume dell'acqua liquida.", "ghiaccio", "acqua", SchemaVideo.Esito.primo), ("La densità del ghiaccio è inferiore all'acqua.", "ghiaccio", "acqua", .secondo), ("La luce blu viene deviata molto più di quella rossa.", "luce blu", "luce rossa", .primo), ("Senza vaccino il corpo impiega molti giorni per difendersi, con il vaccino poche ore.", "senza vaccino", "con vaccino", .primo), ("La pietra pesa meno del ferro.", "pietra", "ferro", .secondo)] {
  let c = passi(f).first { $0.azione == .confronta }, v = (c?.voci ?? []).map { ScriptParser.fold($0) }
  ok("E chi e' di piu': " + f, v.count == 2 && v[0].contains(a) && v[1].contains(b) && c?.esito == e, "\(v) \(c?.esito?.rawValue ?? "-")")
}
for f in ["Gli uccelli volano per più di mille chilometri.", "Il Sole è il più grande dei corpi del sistema solare.", "La nuvola diventa sempre più grande.", "La lava esce più velocemente di notte.", "Il vulcano non è più grande della montagna.", "Il cuore batte più di centomila volte al giorno."] { ok("E non e' un confronto: " + f, !passi(f).contains { $0.azione == .confronta }, dico(f)) }
ok("E10 da Roma a Milano resta un viaggio", !passi("Il treno va da Roma a Milano.").contains { $0.azione == .passaggi }, dico("Il treno va da Roma a Milano."))
ok("E6 'costa di più del gas' non e' 'sale'", !passi("L'energia costa di più del gas.").contains { $0.azione == .cresce }, dico("L'energia costa di più del gas."))
ok("E5 i prezzi rallentano non scendono", !passi("La gente spende meno e i prezzi rallentano.").contains { $0.azione == .cala }, dico("La gente spende meno e i prezzi rallentano."))
ok("E6 l'energia costa di più: su", passi("L'energia costa di più.").contains { $0.azione == .cresce }, dico("L'energia costa di più."))
ok("E7 'è' non e' un'etichetta", !passi("L'inflazione è l'aumento generale dei prezzi nel tempo.").contains { $0.azione == .fa }, dico("L'inflazione è l'aumento generale dei prezzi nel tempo."))
for f in ["Se lo stipendio resta uguale, puoi comprare meno cose.", "Un'inflazione bassa, circa il 2 per cento all'anno, è considerata normale."] { ok("E8 non succede niente, non e' un'etichetta: " + f, !passi(f).contains { $0.azione == .fa }, dico(f)) }
ok("E9 'dormiamo' non e' una cosa", !passi("Quando dormiamo il cervello non si spegne.").contains { $0.porta == "dormiamo" || $0.nomi.contains("dormiamo") }, dico("Quando dormiamo il cervello non si spegne."))
ok("E10 da A a B poi C", passi("Ogni notte passiamo da un sonno leggero a un sonno profondo, e poi alla fase REM.").contains { $0.azione == .passaggi && ($0.voci ?? []).count >= 2 }, dico("Ogni notte passiamo da un sonno leggero a un sonno profondo, e poi alla fase REM."))
ok("E11 Nella fase REM: chi e' gli occhi", Giro.protagonista("Nella fase REM gli occhi si muovono veloci sotto le palpebre.") == "occhi", Giro.protagonista("Nella fase REM gli occhi si muovono veloci sotto le palpebre.") ?? "-")
for (f, k) in [("Il pistone risale e comprime la miscela.", "pistone"), ("Lo scoppio spinge il pistone verso il basso con molta forza.", "pistone"), ("I suoi denti sollevano i perni.", "perni"), ("Allora il cilindro gira.", "cilindro"), ("Gli uccelli volano per migliaia di chilometri.", "uccelli"), ("Il ragno cammina sui fili asciutti.", "ragno"), ("Il ragno corre veloce.", "ragno"), ("Il pesce nuota nel mare.", "pesce"), ("La mosca scappa.", "mosca"), ("Una mosca sbatte contro la tela.", "mosca")] { let e = tutto(f, [k]); ok("F " + f, !e.isEmpty, "\(e)") }
ok("F soggetti del catalogo: l'aereo scende", ["cade"].allSatisfy { parte("ala", "aereo")!.eventi[$0] != nil })
ok("F la mosca non scappa", tutto("La mosca non può scappare.", ["mosca"]).isEmpty)
for k in ["cuore", "luna", "vulcano", "ghiaccio", "diamante"] {
  var l = TestoTuo.lavoro(id: k, seme: 3, domanda: T[k]!.domanda, frasi: T[k]!.frasi); l = try await g.scriviComunque(l, crea: nil, salva: { _ in })
  print("   ", k, (l.scena?.frasi ?? []).map { f in f.id + " " + f.immagini.map { $0.parte + " " + $0.evento }.joined(separator: "+") }.joined(separator: "; ")); print("     da disegnare:", g.frasiDaDisegnare(l).map(\.id))
  if k == "cuore" { ok("G1 F3 F4 del cuore restano al cuore", !g.frasiDaDisegnare(l).contains { ["F3", "F4"].contains($0.id) }) }
}
do { var l = TestoTuo.lavoro(id: "v", seme: 3, domanda: T["vulcano"]!.domanda, frasi: T["vulcano"]!.frasi); l = try await g.scriviComunque(l, crea: nil, salva: { _ in })
  ok("G3 la lava che scorre e i gas che spingono non si ridisegnano", !g.frasiDaDisegnare(l).contains { ["F4", "F7"].contains($0.id) }, "\(g.frasiDaDisegnare(l).map(\.id))")
  ok("G4 il nome di una parte e' gia' detto", g.giaDette(l).contains("lava")) }
let sf = try await Giro(catalogo: cat, controllo: ControlloScena(catalogo: cat), chiedi: { _, _, _, _ in "2" }).senzaForma("Perché cadde Pompei?", frasi: T["pompei"]!.frasi)
ok("G2 Pompei: il vulcano nominato due volte vale piu' dello schema", !sf)
let due = Giro(catalogo: cat, controllo: ControlloScena(catalogo: cat), chiedi: { _, _, _, _ in "2" })
for (d, f) in [("Che cos'è l'inflazione?", ["Il pane costa 3 euro.", "Dopo un anno il pane costa 4 euro.", "I prezzi salgono."]), ("Che cos'è l'inflazione?", T["inflazione"]!.frasi), ("Come si diventa ricchi?", ["Il cuore del problema sono le spese.", "Al cuore di tutto c'è il risparmio."])] { let r = try await due.senzaForma(d, frasi: f); ok("G2 resta uno schema: " + d + " " + f[0], r, "\(due.protagonisti(f))") }
ok("G2 chi racconta Pompei fa vedere il vulcano", due.protagonisti(T["pompei"]!.frasi) == ["vulcano"], "\(due.protagonisti(T["pompei"]!.frasi))")
// i contrari: quello che la cosa fa davvero, e quello che non fa
for (n, parte, f, e) in [("ala", "aereo", "L'aereo si stacca da terra.", "solleva"), ("ala", "aereo", "L'aereo scende verso la pista.", "cade"), ("cuore", "ventricoli", "I ventricoli si rilassano e si riempiono di sangue.", "gonfia"), ("muscolo", "insieme", "Il muscolo si rilassa e si allunga.", "raddrizza"), ("mongolfiera", "insieme", "La mongolfiera scende piano.", "cade")] {
  let q = cat.costruttori[n]?.parti[parte], v = (q?.eventi.keys.sorted() ?? []).filter { cat.spiega(evento: $0) && cat.detto($0, in: f, di: q) }
  ok("H verso giusto: " + f, v.contains(e) && !(v.contains("cade") && v.contains("solleva")), "\(v)")
}
for f in ["A volte gli animali dormono.", "Succede una volta l'anno."] { ok("F non e' un volo: " + f, !LettorePunta(f).momenti([], figura: ["animale"]).contains { $0.evento == "scorre" }) }

// il verbo resta a chi lo fa: dopo la "e" comincia un altro fatto
for (f, k, no) in [("Il fiume scende e il ponte resta in piedi.", "ponte", "cade"), ("La marea cala e la barca resta ferma.", "barca", "cade"), ("La temperatura scende e la pianta muore.", "pianta", "cade"), ("Le tasse salgono e i contadini scappano.", "contadini", "solleva"), ("Il prezzo sale e il cliente scappa.", "cliente", "solleva"), ("Il sole sale e la nebbia svanisce.", "nebbia", "solleva"), ("La chiave gira e la porta si apre.", "porta", "orbita"), ("La ruota gira e la bici avanza.", "bici", "orbita"), ("Il tempo vola quando ti diverti.", "tempo", "scorre"), ("Una bugia corre veloce.", "bugia", "scorre"), ("Una gomma sgonfia fa più attrito.", "gomma", "stringe"), ("Una gomma sgonfia fa più attrito di una gonfia.", "gomma", "gonfia")] { ok("L non e' suo: " + f + " " + k, !tutto(f, [k]).contains(no), "\(tutto(f, [k]))") }
for (f, k, e) in [("Le tasse salgono e i contadini scappano.", "contadini", "scorre"), ("La ruota gira e la bici avanza.", "bici", "scorre"), ("La gru solleva il cofano.", "cofano", "solleva"), ("Il serbatoio si svuota e sale.", "serbatoio", "solleva"), ("Una gomma si sgonfia piano.", "gomma", "stringe")] { ok("L e' suo: " + f + " " + k, tutto(f, [k]).contains(e), "\(tutto(f, [k]))") }
do { let v = [LettorePunta.Parte(id: "valvola", dice: "valvola", parole: ["valvola"])], r = LettorePunta("Il serbatoio si riempie e la valvola si chiude.").momenti(v, figura: ["motore"]); ok("L la valvola non si riempie", !r.contains { $0.evento == "riempie" }, "\(r)") }
// il caldo e il freddo sono di chi li dice la frase
for (f, k, si) in [("Quando l'aria si raffredda, la mongolfiera scende.", "mongolfiera", false), ("I barbari attraversano il Reno ghiacciato.", "barbari", false), ("Il ferro si raffredda e diventa duro.", "ferro", true), ("La stufa scalda la stanza.", "stanza", true), ("Il bruciatore scalda l'aria.", "mongolfiera", true)] { ok("M caldo e freddo: " + f + " " + k, Giro.suoCaldo(f, [k]) == si) }
// un confronto: chi, con chi, di che cosa. Solo il peso sta sulla bilancia (misura nil)
for (f, a, b, e, m) in [("Il ferro è più freddo del legno.", "ferro", "legno", SchemaVideo.Esito.secondo, "temperatura"), ("Lo squalo è più veloce del polpo.", "squalo", "polpo", .primo, "velocità"), ("L'antilope però resiste più a lungo del ghepardo.", "antilope", "ghepardo", .primo, "durata"), ("La quercia cresce più lentamente del pioppo.", "quercia", "pioppo", .secondo, "velocità"), ("La fiducia è più fragile del vetro.", "fiducia", "vetro", .primo, "fragile"), ("Marte ha meno gravità della Terra.", "Marte", "Terra", .secondo, "gravità"), ("Una gomma sgonfia fa più attrito di una gonfia.", "gomma sgonfia", "gomma gonfia", .primo, "attrito"), ("L'aria calda è più leggera dell'aria fredda.", "aria calda", "aria fredda", .secondo, nil), ("Il contrappeso pesa più della cabina vuota.", "contrappeso", "cabina", .primo, nil), ("Le sue ali sono più corte di quelle del gabbiano.", "ali", "ali del gabbiano", .secondo, "lunghezza"), ("Il Titanic era più lungo di due campi da calcio.", "Titanic", "due campi", .primo, "lunghezza"), ("La lumaca è lenta come una tartaruga.", "lumaca", "tartaruga", .pari, "velocità"), ("L'iceberg era molto più grande della parte visibile.", "iceberg", "parte visibile", .primo, "grandezza"), ("Con il casco la testa è protetta, senza il casco rischi molto.", "con casco", "senza casco", .secondo, "rischi")] as [(String, String, String, SchemaVideo.Esito, String?)] {
  let c = passi(f).filter { $0.azione == .confronta }; ok("N misura: " + f, c.count == 1 && c[0].voci == [a, b] && c[0].esito == e && c[0].porta == m, c.map { "\($0.voci ?? []) \($0.esito?.rawValue ?? "-") \($0.porta ?? "peso")" }.joined(separator: "; "))
}
for f in ["Il Sole attira il mare meno della Luna.", "Il cane insegue il gatto più del topo.", "Il sale scioglie il ghiaccio più della sabbia.", "Mangiamo la pasta più della carne.", "Nessun animale terrestre è più veloce del ghepardo.", "Il telefono pesa più di un chilo.", "L'aereo che porta la posta pesa meno del treno."] { ok("N due modi di leggerla: niente confronto: " + f, !passi(f).contains { $0.azione == .confronta }, dico(f)) }
ok("N e resta la lettura giusta", passi("Il Sole attira il mare meno della Luna.").first?.azione == .attira && passi("Il sale scioglie il ghiaccio più della sabbia.").first?.azione == .svanisce)
ok("O tre piani", passi("La cabina va dal piano terra al terzo piano, e poi al quinto.").first?.voci == ["piano terra", "terzo piano", "quinto piano"], dico("La cabina va dal piano terra al terzo piano, e poi al quinto."))

// voce 3: lo schema del legame e le cose tutte insieme non devono mettersi tutti e due sulla stessa frase
for k in T.keys.sorted() {
  var x = TestoTuo.lavoro(id: k, seme: 3, domanda: T[k]!.domanda, frasi: T[k]!.frasi); x = try await g.scriviComunque(x, crea: nil, salva: { _ in }); x = await g.insiemi(x, [])
  let doppie = (x.scena?.frasi ?? []).filter { f in f.immagini.filter { $0.parte.hasPrefix("schema.") }.count > 1 || Set(f.immagini.map { $0.parte + $0.evento }).count < f.immagini.count }
  ok("D4 una scena sola per frase: " + k, x.scena != nil && doppie.isEmpty, doppie.map { $0.id + " " + $0.immagini.map { $0.parte + " " + $0.evento }.joined(separator: "+") }.joined(separator: "; "))
}

}
