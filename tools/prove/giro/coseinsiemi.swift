import Foundation

// Due o tre cose della stessa frase in una scena sola (CoseInsieme.swift), e la cosa intera che fa quello che dice il verbo (PuntaParti.swift).
func provaInsieme() {
    func una(_ f: String, _ cose: [String], manda: String? = nil, riceve: String? = nil) -> String {
        func nome(_ s: String?) -> LettoreSchema.Nome? { s.flatMap { LettoreSchema("Il \($0) funziona.").nomi.first } }
        let q = Giro.insieme(f, manda: nome(manda), riceve: nome(riceve)) { n, _ in cose.first { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(n.testa)) } }
        guard let p = q?.passo else { return "-" }
        var t: [String] = [p.azione.rawValue, p.esito?.rawValue ?? "-"]
        for (k, v) in [("c:", p.cosa), ("da:", p.da), ("in:", p.porta), ("a:", p.a)] { if let v { t.append(k + v) } }
        if let v = p.voci { t.append(v.joined(separator: "+")) }
        return t.joined(separator: " ")
    }
    let casi: [(String, String)] = [
        (una("Le onde attraversano il muro e arrivano al telefono.", ["muro", "telefono"]), "fa passa c:onde in:muro a:telefono"),
        (una("A ogni muro una parte dell'onda viene assorbita.", ["muro"], manda: "router", riceve: "telefono"), "fa passa c:onda da:router in:muro a:telefono"),
        (una("Il metallo riflette le onde radio.", ["metallo", "router"], manda: "router"), "fa rimbalza c:onde da:router in:metallo"),
        (una("Il telefono riceve quelle onde.", ["telefono"], manda: "router", riceve: "telefono"), "fa onde c:onde da:router a:telefono"),
        (una("Il frigorifero toglie il calore dal pane.", ["frigorifero", "pane"]), "fa onde c:calore da:pane a:frigorifero"),
        (una("Gli operai caricano i blocchi su slitte di legno.", ["blocchi", "slitte"]), "fa sopra da:blocchi a:slitte di legno"),
        (una("Un blocco pesa più di un'automobile.", ["blocco", "automobile"]), "confronta primo blocco+automobile"),
        (una("Le rampe non toccano la piramide.", ["rampe", "piramide"]), "mostra - rampe+piramide"),
        (una("Se un caffè costava 1 euro e ora costa 1,20 euro, il prezzo sale.", ["caffe"]), "fa stati c:1 euro da:caffè in:1,20 euro"),
        (una("Al caldo il lievito lavora più in fretta, in frigorifero rallenta.", ["lievito"]), "fa stati c:caldo da:lievito in:frigorifero"),
        (una("Piccole casse di assetto spostano l'acqua verso prua e tengono lo scafo orizzontale.", ["casse", "scafo"]), "mostra - casse di assetto+scafo orizzontale"),
        (una("Prima il pistone scende e dopo risale.", ["pistone"]), "-"),
        (una("Come fa la slitta a portare il blocco?", ["slitta", "blocco"]), "-"),
    ]
    for (k, c) in casi.enumerated() { ok("insieme \(k + 1): \(c.1)", c.0 == c.1, c.0) }
    func moto(_ f: String, _ figura: [String]) -> String { LettorePunta(f).momenti([], figura: figura).compactMap(\.evento).first ?? "-" }
    let mosse: [(String, [String], String)] = [
        ("Prima il pistone scende e aspira una miscela.", ["pistone"], "cade"), ("Poi il pistone risale.", ["pistone"], "solleva"),
        ("Lo scoppio spinge il pistone verso il basso con molta forza.", ["pistone"], "cade"), ("I motori spingono l'aereo in avanti lungo la pista.", ["aereo"], "scorre"),
        ("Quando infili la chiave, i suoi denti sollevano i perni.", ["perni"], "solleva"), ("Tutti i perni si allineano alla stessa altezza.", ["perni"], "allinea"),
        ("Allora il cilindro gira e tira indietro il chiavistello.", ["cilindro"], "orbita"), ("Allora il cilindro gira e tira indietro il chiavistello.", ["chiavistello"], "scorre"),
        ("Così il sottomarino diventa più pesante dell'acqua che sposta, e comincia a scendere.", ["sottomarino"], "cade"), ("L'elica a poppa spinge l'acqua indietro, e così il sottomarino avanza.", ["sottomarino"], "scorre"),
        ("Il vento spinge in alto i cristalli di ghiaccio.", ["ghiaccio"], "solleva"), ("La slitta scivola meglio.", ["slitta"], "scorre"), ("Il palloncino si sgonfia piano.", ["palloncino"], "stringe"),
        ("Dentro ognuno un pistone va su e giù.", ["pistone"], "solleva"), ("La temperatura scende.", ["pistone"], "-"), ("Il pistone non gira.", ["pistone"], "-"),
    ]
    for (f, q, e) in mosse { ok("si muove (\(q[0])): \(f)", moto(f, q) == e, moto(f, q)) }
    // solo i nomi diventano figure
    let detto = ["Il sottomarino sale verso l'alto e diventa piu' leggero.", "Si va piu' in alto per galleggiare lentamente.", "La grande nave porta gli scalpelli di rame.", "Per salire si usano delle rampe di terra e mattoni.", "Il ghiaccio e la grandine si scontrano.", "Il ghiaccio resta a galla perché è meno denso dell'acqua.", "Dal cratere esce fumo, e la foglia diventa gialla."]
    for n in ["sottomarino", "nave", "scalpelli", "rampe", "mattoni", "ghiaccio", "grandine", "cratere", "foglia"] { ok("e' un nome: \(n)", Giro.eNome(n, detto)) }
    for n in ["alto", "leggero", "galleggiare", "lentamente", "grande", "salire", "gialla", "diventa", "scontrano", "sale", "denso"] { ok("non e' un nome: \(n)", !Giro.eNome(n, detto)) }
    for n in ["parte", "carica", "muscoli", "polline", "autunno"] { ok("senza forma: \(n)", Giro.senzaForma(n)) }
    // il gas si vede nel tubo in cui gira, la roccia sul blocco di pietra
    let frigo = ["Un gas gira in un tubo chiuso.", "Poi il gas si allarga e diventa freddissimo."]
    ok("al posto: il gas nel suo tubo", Giro.alPosto(frigo[1], frigo, ["cibi", "tubo"]) == "tubo" && Giro.alPosto(frigo[1], frigo, ["cibi"]) == nil)
    ok("al posto: la roccia e' il blocco", Giro.alPosto("Prima gli operai spianano la roccia.", [], ["barche", "blocchi"]) == "blocchi")
    ok("caldo e freddo", Giro.termica(frigo[1]) == "raffredda" && Giro.termica("Il gas cede il calore all'aria.") == "scalda" && Giro.termica("Il gas non si scalda.") == nil)
}
