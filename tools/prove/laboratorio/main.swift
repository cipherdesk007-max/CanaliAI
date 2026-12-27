import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Il giro del laboratorio con la pagina chiusa vera (Chromium, banco.js) e un modello che recita: prova FILE_PORTA
// Con il modello vero: prova FILE_PORTA vero http://127.0.0.1:8199 [cartella]
nonisolated(unsafe) var n = 0, err = 0
func check(_ ok: Bool, _ che: String) { n += 1; if !ok { err += 1; print(" NO", che) } }

let sessione: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 900; return URLSession(configuration: c) }()
func manda(_ u: String, _ corpo: Data, _ secondi: Double) async throws -> Data {
    var q = URLRequest(url: URL(string: u)!, timeoutInterval: secondi)
    q.httpMethod = "POST"; q.httpBody = corpo; q.setValue("application/json", forHTTPHeaderField: "Content-Type")
    return try await withCheckedThrowingContinuation { c in sessione.dataTask(with: q) { d, _, e in if let d { c.resume(returning: d) } else { c.resume(throwing: e ?? URLError(.unknown)) } }.resume() }
}
/// Il banco dell'app ha WebKit; qui la stessa pagina in Chromium. Conta che nessuno accenda due cose insieme.
actor Banco: BancoLab {
    let porta: String; var aperto = false, giri = 0, prove = 0, fermo: String?, interrompi = false, aiDentro = false
    init(_ p: String) { porta = p }
    func apri() async throws { if let f = fermo { throw BancoFermo(motivo: f) }; check(!aperto && !aiDentro, "banco aperto mentre l'AI scrive"); aperto = true; giri += 1 }
    func chiudi() async { check(aperto, "chiuso due volte"); aperto = false }
    func imposta(fermo f: String? = nil, interrompi i: Bool = false) { fermo = f; interrompi = i }
    func ai(_ d: Bool) { check(!aperto, "l'AI scrive col banco aperto"); aiDentro = d }
    func prova(_ r: RichiestaBanco) async -> EsitoBanco {
        check(aperto, "prova a banco chiuso"); prove += 1
        if interrompi { return .no("interrotto", "Uscito dallo schermo.") }
        do { return .leggi(String(data: try await manda("http://127.0.0.1:\(porta)/", JSONEncoder().encode(r), 60), encoding: .utf8)) } catch { return .no("memoria", "\(error)") }
    }
}
/// Risponde quello che gli si dice, in ordine; l'ultima risposta si ripete.
actor Attore { var copione: [String]; var chieste: [String] = []; let banco: Banco
    init(_ c: [String], _ b: Banco) { copione = c; banco = b }
    func rispondi(_ p: String) async -> String { await banco.ai(true); await banco.ai(false); chieste.append(p); return copione.count > 1 ? copione.removeFirst() : copione[0] } }
func js(_ s: String) -> String { "Ecco:\n```js\n\(s)\n```\nSpero vada bene." }

let a = CommandLine.arguments
guard a.count > 1, let porta = try? String(contentsOfFile: a[1], encoding: .utf8) else { print("manca il file con la porta"); exit(2) }
let banco = Banco(porta)
if a.count > 3, a[2] == "vero" { await vero(a[3], banco, a.count > 4 ? a[4] : nil); exit(0) }
if a.count > 4, a[2] == "componenti" { await componentiVeri(a[3], banco, a[4]); exit(0) }

func giro(_ copione: [String], _ f: (Laboratorio) async -> EsitoLab) async -> (EsitoLab, [String]) {
    let m = Attore(copione, banco)
    let e = await f(Laboratorio(scrivi: { _, p, _ in await m.rispondi(p) }, banco: banco))
    return (e, await m.chieste)
}

// dati e tolleranze
for (x, y, va) in [("33.33", "33.3333", true), ("33.33", "33.34", false), ("33", "33.33", false), ("0.3", "0.30000000000000004", true), ("\"a  b\"", "\"a b \"", true), ("\"a\"", "\"b\"", false), ("[1,2]", "[1,2,3]", false), ("{\"a\":1}", "{\"a\":1.0}", true), ("{\"a\":1}", "{\"a\":1,\"b\":2}", false),
                   ("true", "1", false), ("null", "0", false), ("1e21", "1e21", true), ("[]", "[]", true)] { check(Dato(json: x)!.torna(Dato(json: y)!) == va, "torna \(x) \(y)") }
check(Dato(json: "1,2") == nil && Dato(json: "ciao") == nil && Dato(json: "{\"a\":[1,\"x/y\",true,null]}")!.json == "{\"a\":[1,\"x/y\",true,null]}", "json")
check(EsitoBanco.leggi(nil).ok == false && EsitoBanco.leggi("<html>").tipo == "risposta" && EsitoBanco.leggi(String(repeating: "x", count: EsitoBanco.tetto + 1)).tipo == "grande", "risposte strane della pagina")
let es = Laboratorio.leggiEsempi("1. ciao\nDATI: {\"v\":[1,2]}\nATTESO: 3\n- **DATI**: storto\nDATI: [] \nATTESO: 0\nATTESO: 9\nDATI: `{\"v\":[]}`\nATTESO: `\"x\"`")
check(es.map(\.atteso) == [.numero(3), .numero(0), .testo("x")], "esempi letti \(es)")
let righe = Laboratorio.leggiEsempi("**DATI:**\n```json\n{\n  \"v*\": [1,\n 2]\n}\n```\n**ATTESO:** 3\nPerche' 1 + 2 fa 3.\n\n2) DATI: [7]\nATTESO:\n7\n\nEsempio 3\nDATI: rotto\nATTESO: 1")
check(righe.map(\.atteso) == [.numero(3), .numero(7)] && righe.first?.dati.testi == ["v"], "esempi su piu' righe \(righe)")
check(Laboratorio.codice("<think>function no(){}</think>\n// Fa x\nfunction fai(d){}") == "// Fa x\nfunction fai(d){}" && Laboratorio.codice("Non posso.") == "" && Laboratorio.codice(js("function fai(){}")) == "function fai(){}" && Laboratorio.codice("```javascript\nfunction fai(){") == "function fai(){", "codice estratto")
check(Laboratorio.sistemaDati.count < 2600 && Laboratorio.sistemaDisegno.count < 2600, "istruzioni corte \(Laboratorio.sistemaDati.count) \(Laboratorio.sistemaDisegno.count)")

let somma = "// Somma tutti i valori della lista.\nfunction fai(d) { return somma(d.v); }", d = Dato(json: "{\"v\":[10,20,5]}")!, esempi = "DATI: {\"v\":[1,2]}\nATTESO: 3\nDATI: {\"v\":[]}\nATTESO: 0"
// 1. buono al primo colpo: due domande, un'accensione
var (e, q) = await giro([esempi, js(somma)]) { await $0.crea("somma i valori", dati: d) }
if case .fatto(let p, let r) = e { check(r.dato == .numero(35) && p.correzioni == 0 && p.esempi.count == 2 && p.spiegazione == "Somma tutti i valori della lista." && q.count == 2, "primo colpo") } else { check(false, "primo colpo \(e)") }
// senza dati veri il risultato e' quello del primo esempio
(e, _) = await giro([esempi, js(somma)]) { await $0.crea("somma i valori") }
if case .fatto(_, let r) = e { check(r.dato == .numero(3) && r.daEsempio, "senza dati veri \(r)") } else { check(false, "senza dati veri \(e)") }
// 2. rotto, poi sbagliato, poi buono: l'errore arriva al modello con la riga
(e, q) = await giro([esempi, js("// Prova sbagliata numero uno\nfunction fai(d) {\n  return somma(d.valori);\n}"), js("function fai(d) { return somma(d.v) + 1; }"), js(somma)]) { await $0.crea("somma i valori", dati: d) }
if case .fatto(let p, let r) = e { check(r.testo == "35" && p.correzioni == 2, "due correzioni") } else { check(false, "due correzioni \(e)") }
check(q.count == 4 && q[2].contains("Riga 3: return somma(d.valori);") && q[2].contains("undefined") && q[3].contains("doveva uscire 3 e invece esce 4"), "errore riletto \(q)")
// 3. mai piu' di 3 correzioni; lo stesso codice non si riprova nella pagina
let prima = await banco.giri
(e, q) = await giro([esempi, js("function fai(d) { return d.v.x.y; }")]) { await $0.crea("somma i valori", dati: d) }
if case .nonRiuscito(let m) = e { check(m.contains("4 volte") && q.count == 5 && q[3].contains("stesso codice"), "si ferma \(m) \(q.count)") } else { check(false, "si ferma \(e)") }
let dopo = await banco.giri; check(dopo - prima == 1, "stesso codice riprovato")
// 4. infinito e goloso, poi buono
(e, q) = await giro([js("function fai(d) { while (true) {} }"), js("function fai(d) { const a = []; for (;;) a.push(new Float64Array(1e6)); }"), js(somma)]) { await $0.crea("somma", dati: d, esempi: [EsempioLab(dati: d, atteso: .numero(35))]) }
if case .fatto(let p, _) = e { check(p.correzioni == 2 && q[1].contains("non ha finito in tempo") && q[2].contains("128 MB"), "infinito e goloso") } else { check(false, "infinito e goloso \(e)") }
// 5. l'esempio del modello e' sbagliato: due programmini diversi concordano, si chiede all'utente; con un esempio sicuro no
let falso = "DATI: {\"v\":[1,2]}\nATTESO: 4"
(e, q) = await giro([falso, js(somma), js("// Somma scritta in un altro modo.\nfunction fai(d) { let s = 0; for (const x of d.v) s += x; return s; }")]) { await $0.crea("somma", dati: d) }
if case .dubbio(_, let r, let dom) = e { check(dom.contains("mi aspettavo 4") && dom.contains("dice 3") && r.dato == .numero(35), "dubbio \(dom)") } else { check(false, "dubbio \(e)") }
(e, _) = await giro([js(somma), js("function fai(d) { let s = 0; for (const x of d.v) s += x; return s; }")]) { await $0.crea("somma", dati: d, esempi: [EsempioLab(dati: d, atteso: .numero(36))]) }
if case .nonRiuscito = e { check(true, "") } else { check(false, "esempio sicuro non rispettato \(e)") }
// 6. HTML, vuoto, copiato, niente codice: mai buoni
for (c, dice) in [("function fai(d) { return d.v ? '<b onclick=x()>35</b>' : ''; }", "HTML"), ("function fai(d) { return []; }", "vuoto"), ("function fai(d) { return Array.from({ length: 300000 }, (_, i) => i); }", "grande")] {
    (e, q) = await giro([js(c), js(somma)]) { await $0.crea("x", dati: d, esempi: []) }
    let attesi = await giro(["DATI: 1\nATTESO: 1", js(c.replacingOccurrences(of: "function fai(d) {", with: "function fai(d) { if (d === 1) return 1;"))]) { await $0.crea("x", dati: d) }
    if case .nonRiuscito(let m) = attesi.0 { check(m.contains(dice), "\(dice): \(m)") } else { check(false, "\(dice) \(attesi.0)") }
}
let pagina = "Guida. Codice: function fai(d) { let s = 0; for (let i = 0; i < d.v.length; i++) { s = s + d.v[i]; } return s; } fine", preso = "function fai(d) {\n  let s = 0;\n  for (let i = 0; i < d.v.length; i++) {\n    s = s + d.v[i];\n  }\n  return s;\n}"
(e, q) = await giro([esempi, js(preso), js(somma)]) { await $0.crea("somma", dati: d, pagine: [pagina]) }
if case .fatto(let p, _) = e { check(p.codice == somma && q[2].contains("copiato"), "copiato dal web") } else { check(false, "copiato \(e)") }
check(!Laboratorio.copiato(somma, da: [pagina]) && !Laboratorio.copiato("function fai(){return \"" + String(repeating: "parola lunga ", count: 9) + "\"}", da: [String(repeating: "parola lunga ", count: 20)]), "copiato per sbaglio")
(e, q) = await giro(["Mi dispiace, non posso."]) { await $0.crea("somma", dati: d) }
if case .nonRiuscito(let m) = e { check(m.contains("esempio") && q.count == 2, "senza esempi") } else { check(false, "senza esempi") }
// 7. disegno: vuoto, fermo, che ricorda, senza la scritta; poi buono e pronto per la scena
let palla = "// Una palla scende e il titolo resta in alto.\nfunction disegna(p, t, d) { p.sfondo(); p.scritta(d.titolo, 540, 250, 90); p.cerchio(540, vai(t, 500, 1700), 90, '#ffd166'); }", dd = Dato(json: "{\"titolo\":\"Che caduta\"}")!
(e, q) = await giro([js("function disegna(p, t, d) {}"), js("let y = 0;\nfunction disegna(p, t, d) { y += 90; p.cerchio(500, y, 90); }"), js("function disegna(p, t, d) { p.cerchio(500, 500, 90); p.scritta('giu', 500, 3000); }"), js(palla)]) { await $0.crea("una palla cade", dati: dd, tipo: .disegno, scritte: ["che caduta"]) }
if case .fatto(let p, let r) = e {
    check(p.correzioni == 3 && r.immagini.count == 6 && r.immagini.allSatisfy { $0.hasPrefix("data:image/jpeg;base64,") && $0.count < 3_900_000 }, "disegno")
    check(q[1].contains("vuoto") && q[2].contains("Lo stesso t") && q[3].contains("Non si muove") && q[3].contains("escono dal bordo: giu") && q[3].contains("Mancano queste scritte: che caduta"), "difetti del disegno \(q.map { $0.suffix(300) })")
    // riuso con dati nuovi, senza AI
    let L = Laboratorio(scrivi: { _, _, _ in check(false, "il riuso chiama l'AI"); return "" }, banco: banco)
    if case .success(let u) = await L.usa(p, dati: Dato(json: "{\"titolo\":\"Altro\"}")!) { check(u.immagini.count == 6 && u.immagini != r.immagini, "riuso") } else { check(false, "riuso") }
    if case .failure(let b) = await L.usa(Programmino(scopo: "", tipo: .dati, codice: somma, spiegazione: "", esempi: []), dati: .nullo) { check(b.motivo.contains("null"), "riuso con dati sbagliati \(b)") } else { check(false, "riuso con dati sbagliati") }
    // archivio
    let ar = ArchivioProgrammini(cartella: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)); try ar.salva(p); try Data("{".utf8).write(to: ar.cartella.appendingPathComponent(UUID().uuidString + ".json"))
    check(ar.tutti.count == 1 && ar.uno(p.id)?.codice == p.codice, "archivio"); try ar.cancella(p.id); check(ar.tutti.isEmpty, "cancellato"); try? FileManager.default.removeItem(at: ar.cartella)
} else { check(false, "disegno \(e)") }
// 7 bis. i dati come li scrive una persona, e l'immagine ferma che resta una
func nato(_ s: String) -> Programmino { Programmino(scopo: "", tipo: .dati, codice: somma, spiegazione: "", esempi: [EsempioLab(dati: Dato(json: s)!, atteso: .nullo)]) }
for (forma, scritto, esce) in [("{\"v\":[1]}", "3, 5, 8", "{\"v\":[3,5,8]}"), ("[1]", "3,5,8", "[3,5,8]"), ("[1]", "3,5; 8 e 1.200 euro", "[3.5,8,1200]"), ("7", "-2,5", "-2.5"), ("\"a\"", "ciao a tutti", "\"ciao a tutti\""), ("\"a\"", "3", "\"3\""), ("[\"a\"]", "Roma, Bari", "[\"Roma\",\"Bari\"]"),
                               ("{\"v\":[1]}", "{\"v\":[9]}", "{\"v\":[9]}"), ("[1]", "2026-12-26", "no"), ("[1]", "ciao", "no"), ("7", "1 2", "no"), ("{\"a\":1,\"b\":2}", "3", "no"), ("[{\"a\":1}]", "3", "no")] {
    check((nato(forma).dati(scritti: scritto)?.json ?? "no") == esce, "scritti \(forma) \(scritto) \(String(describing: nato(forma).dati(scritti: scritto)))")
}
let U = Laboratorio(scrivi: { _, _, _ in "" }, banco: banco)
if case .success(let r) = await U.usa(nato("{\"v\":[1]}"), scritti: "3, 5, 8") { check(r.testo == "16" && !r.daEsempio, "usa con 3, 5, 8") } else { check(false, "usa con 3, 5, 8") }
if case .failure(let b) = await U.usa(nato("{\"v\":[1]}"), scritti: "boh") { check(b.motivo.contains("{\"v\":[1]}"), "dice la forma giusta") } else { check(false, "dati non capiti accettati") }
(e, _) = await giro([js("// Un cerchio che si vede solo alla fine.\nfunction disegna(p, t) { if (t === 1) p.cerchio(500, 500, 90); }")]) { await $0.crea("un cerchio", tipo: .disegno, movimento: false) }
if case .fatto(let p, _) = e, case .success(let r) = await U.usa(p, dati: .nullo) { check(r.immagini.count == 1, "immagine ferma riusata") } else { check(false, "immagine ferma \(e)") }
check(Laboratorio.tipo(per: "effettua la somma") == .dati && Laboratorio.tipo(per: "un'animazione della pioggia") == .disegno && Laboratorio.tipo(per: "Grafico delle visite") == .disegno, "tipo")
check(!Laboratorio.html("a < b e c > d") && Laboratorio.html("x</b>"), "html")
// 8. telefono caldo o app uscita: niente correzioni a vuoto, il banco resta chiuso
await banco.imposta(fermo: "Troppo caldo."); (e, q) = await giro([esempi, js(somma)]) { await $0.crea("somma", dati: d) }
if case .nonRiuscito(let m) = e { check(m == "Troppo caldo." && q.count == 2, "caldo") } else { check(false, "caldo") }
await banco.imposta(interrompi: true); (e, q) = await giro([esempi, js(somma)]) { await $0.crea("somma", dati: d) }
if case .nonRiuscito(let m) = e { check(m.contains("schermo") && q.count == 2, "uscita \(m)") } else { check(false, "uscita") }
await banco.imposta(); let aperto = await banco.aperto; check(!aperto, "banco lasciato aperto")
// 9. fermato dall'utente a meta'
let lento = Laboratorio(scrivi: { _, _, _ in try await Task.sleep(nanoseconds: 5_000_000_000); return "" }, banco: banco), t = Task { await lento.crea("x", dati: d) }
try await Task.sleep(nanoseconds: 100_000_000); t.cancel(); if case .nonRiuscito(let m) = await t.value { check(m == "Fermato.", "fermato") } else { check(false, "fermato") }
await componentiFinti(banco)
print(err == 0 ? "LABORATORIO: \(n) controlli riusciti (modello finto, pagina vera in Chromium)" : "FALLITE \(err) su \(n)"); exit(err == 0 ? 0 : 1)
