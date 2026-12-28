import Foundation

/// Il testo scritto dalla persona: le parole restano quelle, le cifre valgono, il pilota automatico non pubblica.
func provaTestoTuo() async {
    func w(_ t: String) -> [String] { t.split(whereSeparator: \.isWhitespace).map(String.init) }
    let testo = """
    Perché la Luna ha tanti crateri?
    Ogni giorno 100 sassi grandi e piccoli arrivano dallo spazio e colpiscono la Luna, che non ha un'aria spessa come la nostra e quindi non riesce a fermarli prima che tocchino il suolo.
    Guarda.
    Un sasso colpisce la Luna e lascia un cratere. Sulla Terra l'acqua e il vento cancellano i segni, sulla Luna no.
    Per questo i crateri della Luna restano lì da 4 miliardi di anni
    """
    let F = TestoTuo.frasi(testo)
    ok("testo tuo: stesse parole, stesso ordine", F.flatMap(w) == w(testo), "\(F)")
    ok("testo tuo: ogni frase sta nei limiti", F.enumerated().allSatisfy { w($1).count <= ($0 == 0 ? 14 : 20) && $1.count <= 155 } && F.allSatisfy { w($0).count >= 4 }, "\(F)")
    ok("testo tuo: la frase lunga si divide dove si respira", F.contains { $0.hasSuffix("la Luna,") }, "\(F)")
    let m = TestoTuo.misura(testo); ok("testo tuo: misura", CopioneMio.avviso(m) == nil && (20...50).contains(m.secondi), "\(m)")
    ok("testo tuo: corto lo dice", CopioneMio.avviso(TestoTuo.misura("La Luna è grigia. Ha i crateri."))?.contains("almeno 20") == true)
    let quasi = TestoTuo.misura("Perché la Luna ha tanti crateri? Ogni giorno dei sassi arrivano dallo spazio. Sulla Terra l'aria li frena e li brucia. La Luna invece non ha aria. Così ogni sasso colpisce la Luna e lascia un cratere. Senza pioggia e senza vento, il cratere resta lì. Per questo la Luna conserva i segni di miliardi di anni.")
    ok("testo tuo: per poco corto, i numeri tornano", !quasi.corto || quasi.secondi < 20, "\(quasi)")
    let tanto = (1...40).map { "La frase numero \($0) parla della Luna e dei suoi crateri." }.joined(separator: " "), t = TestoTuo.misura(tanto)
    ok("testo tuo: lungo si divide senza perdere parole", t.lungo && t.parti.count > 1 && t.parti.flatMap(w) == w(tanto) && t.parti.allSatisfy { CopioneMio.avviso(TestoTuo.misura($0)) == nil }, "\(t)")
    ok("testo tuo: una frase infinita non si perde", { let x = Array(repeating: "parola", count: 90).joined(separator: " "); return TestoTuo.frasi(x).flatMap(w) == w(x) && TestoTuo.frasi(x).allSatisfy { w($0).count <= 20 } }())

    // dal testo alla scena: niente Autore, niente Controllore, niente fonti
    let f = Finto([:]), g = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { a, _, p, c in await f.rispondi(a, p, c) })
    func fai(_ t: String) async -> Result<Giro.Lavoro, Error> {
        do { return .success(try await g.scrivi(TestoTuo.lavoro(id: "t", seme: 3, domanda: CopioneMio.titolo(t).titolo, frasi: TestoTuo.frasi(t))) { _ in }) } catch { return .failure(error) }
    }
    let primo = await fai(testo)
    guard case .success(var l) = primo, let s = l.scena else { ok("testo tuo: la scena si fa", false, "\(primo)"); return }
    ok("testo tuo: nella scena ci sono le tue parole", s.frasi.map(\.testo) == F, "\(s.frasi.map(\.testo))")
    let chiamate = await f.chieste.map(\.0); ok("testo tuo: nessun agente scrive", Set(chiamate).isSubset(of: ["Immagini"]), "\(chiamate)")
    ok("testo tuo: scena valida, si vede la Luna colpita", !g.controllo.controlla(s, tempi: .stima(s)).contains(where: \.blocca) && s.immagini.contains { $0.evento == "colpisce" }, "\(s.immagini.map { $0.parte + " " + $0.evento })")
    ok("testo tuo: forma del contratto", !SchemaJSON.errori(try! SchemaJSON.leggi(try! s.json()), controllo.schemaScena!).contains { $0.dove.contains("fatti") }, "\(SchemaJSON.errori(try! SchemaJSON.leggi(try! s.json()), controllo.schemaScena!))")
    ok("testo tuo: la fonte e' il testo tuo", (l.schede ?? []).allSatisfy { $0.sito == "testo tuo" } && s.fatti.contains { $0.valore == 100 }, "\(s.fatti)")
    ok("testo tuo: nessun dubbio da confermare, ma mai da solo", (l.dubbi ?? ["": ""]).isEmpty && !l.fattiProvati && !l.tutteProvate)

    let muto = Giro(catalogo: vero, controllo: ControlloScena(catalogo: vero), chiedi: { _, _, _, _ in throw ErroreGiro.nonRiuscito("Manca il modello dell'AI") })
    let senza = try? await muto.scrivi(TestoTuo.lavoro(id: "t", seme: 3, domanda: CopioneMio.titolo(testo).titolo, frasi: F)) { _ in }
    ok("testo tuo: si fa anche senza il modello", senza?.scena.map { !$0.immagini.isEmpty && $0.frasi.map(\.testo) == F } == true)

    // una frase cambiata a mano, con una cifra che non sta in nessuna fonte
    func cambia(_ id: String, _ t: String) -> Result<Scena, Problema> {
        var n = l; n.riscrivi(id, t)
        return Compilatore(g.catalogo, controllo: g.controllo, comeScritto: true).cambia(l.scena!, frase: id, testo: t, schede: n.schede ?? []).map { x in n.scena = x.0; l = n; return x.0 }
    }
    let k = s.frasi.last!.id, nuova = "Per questo 730 crateri della Luna restano lì da 5 miliardi di anni"
    let r = cambia(k, nuova)
    ok("testo tuo: la cifra cambiata a mano passa", (try? r.get().frasi.last?.testo) == nuova && l.scena!.fatti.contains { $0.valore == 730 }, "\(r)")
    ok("testo tuo: si puo' ricambiare", (try? cambia(k, "Nel 3D la Luna mostra 12 crateri").get()) != nil && (try? cambia(k, "La Luna del modello B12 resta uguale").get()) != nil, "\(cambia(k, "La Luna del modello B12 resta uguale"))")
    if case .failure(let e) = cambia(k, Array(repeating: "Luna", count: 25).joined(separator: " ")) { ok("testo tuo: troppo lunga lo dice", e.testo.contains("20 parole"), e.testo) } else { ok("testo tuo: troppo lunga lo dice", false) }
    // il primo soggetto e' piu' avanti
    if case .success(let l) = await fai("Ti sei mai chiesto che cosa vedi lassù ogni notte? " + testo.components(separatedBy: "\n").dropFirst().joined(separator: "\n")) { ok("testo tuo: il soggetto si cerca in tutto il testo", l.scena!.soggetti.values.contains { $0.costruttore == "luna" }) } else { ok("testo tuo: il soggetto si cerca in tutto il testo", false) }
    let v = await fai("Gli scacchi sono nati in India molti secoli fa. Nel gioco degli scacchi vince chi blocca il re. La regina degli scacchi una volta era molto debole. Poi gli scacchi sono arrivati in Spagna e lei ha preso potere. Oggi una partita a scacchi può durare molte ore.")
    if case .failure(let e) = v { ok("testo tuo: soggetto che manca", e.localizedDescription.hasPrefix("Non so mostrare scacchi. Posso mostrare"), e.localizedDescription) } else { ok("testo tuo: soggetto che manca", false, "\((try? v.get().scena?.soggetti.keys.sorted()) ?? [])") }
}
