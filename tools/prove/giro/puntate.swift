import Foundation

// La figura principale puntata sulla parte di cui parla la frase, e quello che le succede (PuntaParti.swift).
private let pixel = Data(base64Encoded: "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABsSFBcUERsXFhceHBsgKEIrKCUlKFE6PTBCYFVlZF9VXVtqeJmBanGQc1tdhbWGkJ6jq62rZ4C8ybqmx5moq6T/wAALCAAQABABAREA/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/9oACAEBAAA/AOmooor/2Q==")!     // JPEG vera, 16x16: la pagina legge i lati

func provaPuntate() async {
    let P: [LettorePunta.Parte] = [.init(id: "casse_zavorra", dice: "casse di zavorra", parole: ["casse", "zavorra"]), .init(id: "elica", dice: "elica", parole: ["elica"]), .init(id: "scafo", dice: "scafo", parole: ["scafo"]), .init(id: "base", dice: "base", parole: [])]
    func m(_ f: String, _ figura: [String] = ["sottomarino"]) -> [String] { LettorePunta(f).momenti(P, figura: figura).map { "\($0.parte ?? "*") \($0.evento ?? "-")" } }
    let casi: [(String, String, [String])] = [
        ("una domanda non mostra gia' la risposta", "Come fa un sottomarino a scendere e a risalire?", []),
        ("esce dalle casse", "Si aprono gli sfoghi, e l'aria esce dalle casse.", ["casse_zavorra libera"]),
        ("riempie", "Intanto l'acqua entra dal basso e riempie le casse di zavorra.", ["casse_zavorra riempie"]),
        ("svuota", "L'aria compressa spinge fuori l'acqua dalle casse di zavorra.", ["casse_zavorra svuota"]),
        ("le casse di assetto non sono quelle di zavorra", "Le casse di assetto sono piccole.", []),
        ("scende lui", "Così il sottomarino diventa pesante e comincia a scendere.", ["* cade"]),
        ("la temperatura che scende non e' lui", "Sul fondo la temperatura scende di molto.", []),
        ("negato, non succede", "Il sottomarino non galleggia.", []),
        ("lo scopo non e' ancora successo", "Per riemergere si apre una valvola.", []),
        ("l'acqua preme su tutto", "A 300 metri di profondità l'acqua preme con circa 30 chilogrammi su ogni centimetro quadrato.", ["* spinge"]),
        ("la pressione distribuita si vede ancora", "La forma rotonda distribuisce la pressione.", ["* spinge"]),
        ("si inclina e torna dritto", "Piccole pompe spostano l'acqua e lo tengono orizzontale.", ["* allinea"]),
        ("guidato in alto e in basso", "Mentre avanza, i timoni lo guidano verso l'alto o verso il basso.", ["* scorre", "* allinea"]),
        ("lo scafo dice dove, si parla delle casse", "Attorno allo scafo ci sono le casse di zavorra.", ["casse_zavorra -"]),
        ("il peso preme e la parte 'base' si trova", "Il peso preme verso il basso, e la base larga regge tutto senza cedere.", ["* spinge", "base -"]),
        ("'in base a' non e' una parte", "Il prezzo cambia in base alla stagione.", []),
    ]
    for (n, f, a) in casi { let r = m(f, f.contains("peso") ? ["piramide"] : ["sottomarino"]); ok("puntate: \(n)", r == a, "\(r)") }

    // dentro una scena vera: la figura disegnata, senza spaccato
    let sg = Scontorno(immagine: pixel, maschera: pixel, area: 0.3, bordi: 0, unico: 1, lato: 900)
    var fig = FotoCreata.soggetto("sottomarino", sg, parti: [("scafo", [0.05, 0.4, 0.95, 0.95]), ("torretta", [0.4, 0.05, 0.6, 0.35])], credito: nil, altre: []); fig.foto?.generata = true; fig.foto?.credito = nil; fig.foto?.propria = nil
    let F = fig.conInterni(["casse di zavorra", "scafo"])
    ok("interni: solo quelli che mancano, e senza riquadro", F.parti.map(\.id) == ["scafo", "torretta", "casse_zavorra"] && F.interna("casse_zavorra") && !F.interna("scafo") && F.foto?.zone?["casse_zavorra"] == nil && SoggettoCreato.guasti([F.chiave: F]).isEmpty, "\(F.parti.map(\.id)) \(SoggettoCreato.guasti([F.chiave: F]))")
    ok("lo spaccato ha il suo nome", SoggettoCreato.chiaveDentro("sottomarino") == "creato_sottomarino_dentro")
    let frasi = ["Come fa un sottomarino a scendere e a risalire?", "Dentro lo scafo ci sono le casse di zavorra, grandi serbatoi vuoti.", "In superficie il sottomarino galleggia, perché pesa meno dell'acqua.", "Poi l'acqua di mare entra dal basso e riempie le casse di zavorra.", "Così il sottomarino diventa più pesante e comincia a scendere.", "A trecento metri di profondità l'acqua preme forte su tutto lo scafo d'acciaio."]
    let C = vero.con([F.chiave: F]); var righe: [RigaCopione] = [.init(testo: "A", tipo: .atto(.init(causa: "perche' succede", soggetti: [(nome: F.chiave, costruttore: F.chiave, parametri: [:])], daCapo: false)))]
    for f in frasi { righe.append(.init(testo: "F", tipo: .frase(testo: f, fatti: []))); righe.append(.init(testo: "I", tipo: .immagine(.init(parola: ScriptParser.words(f).last { $0.count > 5 } ?? "", parte: F.chiave + ".insieme", evento: ["avvicina", "sorvola"][righe.count / 2 % 2], argomenti: [:], prima: "prima", dopo: "dopo", vista: [])))) }
    let e = Compilatore(C).compila(righe, soggetti: [:], .init(id: "puntate", seme: 3, domanda: frasi[0], risposta: "E' lui"), schede: [])
    guard let s = e.scena else { ok("puntate: la scena di partenza", false, "\(e.bloccanti.prefix(3))"); return }
    var l = Giro.Lavoro(id: "puntate", seme: 3, domanda: frasi[0], fonti: []); l.scena = s; l.creati = [F.chiave: F]
    let g = Giro(catalogo: C, controllo: ControlloScena(catalogo: C, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), chiedi: { _, _, _, _ in "" })
    if case .failure(let p) = Compilatore(C, controllo: g.controllo).verificata(s) { ok("puntate: la scena di partenza passa", false, p.testo) }
    let fatte = await g.puntaParti(&l); await g.ultimaMano(&l)
    let im = l.scena!.frasi.map { f in f.immagini.map { String($0.parte.drop { $0 != "." }.dropFirst()) + " " + $0.evento } }
    ok("scena puntata: ogni frase mostra quello che dice", im.count == 6 && im[2].contains("insieme galleggia") && im[3].contains("casse_zavorra riempie") && im[4].contains("insieme cade") && im[5].contains { $0.hasSuffix(" spinge") } && fatte.count >= 4, "\(im) \(fatte)")
    ok("una parte che sta dentro ha il cartellino che lo dice", l.scena!.immagini.contains { $0.etichette.contains { $0.testo == "dentro: casse di zavorra" } }, "\(l.scena!.immagini.flatMap(\.etichette))")
    let tutte = l.scena!.immagini, doppie = zip(tutte, tutte.dropFirst()).filter { $0.parte == $1.parte && $0.evento == $1.evento && $0.vista.piano == $1.vista.piano }
    ok("mai due immagini uguali di fila", doppie.isEmpty, "\(doppie.map { $0.0.id })")
    ok("e la scena resta buona", { if case .success = Compilatore(C).verificata(l.scena!) { return true }; return false }())
}
