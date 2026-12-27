import Foundation

// L'anteprima prima del video: quale figura si vede a ogni istante, e il tasto in fondo all'Editor. Con i tempi veri dell'esempio del contratto.
var no = 0, si = 0
func ok(_ n: String, _ b: Bool, _ che: @autoclosure () -> String = "") { if b { si += 1 } else { no += 1; print(" NO  \(n) \(che())") } }
func fr(_ id: String, _ t: String, _ da: Double, _ p: [(String, Double)] = []) -> Animatico.Frase { .init(id: id, testo: t, da: da, parole: p.map { .init(testo: $0.0, da: $0.1) }) }

let vuoto = Animatico([], durata: 0)
ok("vuoto: niente da vedere e non si rompe", vuoto.quadro(a: 3) == nil && vuoto.frase(a: 0) == nil && vuoto.detto(a: 1) == ("", "") && vuoto.entrata(a: 0) == 1 && vuoto.avanti(a: 0) == 0)

let a = Animatico([
    (fr("F1", "Perché l'aereo ha un buco?", 0.5, [("Perché", 0.5), ("l'", 0.8), ("aereo", 0.9), ("ha", 1.3), ("un", 1.5), ("buco?", 1.7)]), [.init(id: "I1", quando: 2), .init(id: "I2", quando: 5)]),
    (fr("F2", "Un attimo.", 3), []),
    (fr("F3", "Serve l'aria, solo l'aria.", 4, [("Serve", 4), ("l'", 4.4), ("aria,", 4.5), ("solo", 5), ("l'", 5.3), ("aria.", 5.4)]), [.init(id: "I3", quando: nil), .init(id: "I4", quando: 0), .init(id: "I5", quando: 99)]),
], durata: 7)
ok("la prima figura parte da zero", a.quadri[0].da == 0 && a.quadro(a: 0) == 0 && a.quadro(a: -1) == 0)
ok("la seconda entra sulla sua parola", a.quadri[1].da == 1.7 && a.quadro(a: 1.69) == 0 && a.quadro(a: 1.7) == 1)
ok("una frase senza figura tiene quella di prima", a.quadro(a: 3.5) == 1 && a.frase(a: 3.5) == 1)
ok("stessa parola o parola che non c'e': si vedono tutte, in ordine", zip(a.quadri, a.quadri.dropFirst()).allSatisfy { $1.da - $0.da >= 0.39 }, "\(a.quadri)")
ok("nessun buco e si arriva in fondo", zip(a.quadri, a.quadri.dropFirst()).allSatisfy { $0.a == $1.da } && a.quadri.last?.a == 7 && a.quadro(a: 100) == 4)
ok("dissolvenza da 0 a 1", a.entrata(a: 0) == 1 && a.entrata(a: 1.7) == 0 && a.entrata(a: 3) == 1)
ok("movimento da 0 a 1", a.avanti(a: 0) == 0 && a.avanti(a: 7) == 1 && a.avanti(a: 0.85) == 0.5)
ok("le parole dette", a.detto(a: 0.95) == ("Perché l'aereo", " ha un buco?") && a.detto(a: 0) == ("", "Perché l'aereo ha un buco?") && a.detto(a: 2.5).dopo == "")
ok("parole ripetute: conta quella giusta", a.detto(a: 4.6) == ("Serve l'aria,", " solo l'aria.") && a.detto(a: 6) == ("Serve l'aria, solo l'aria.", ""), "\(a.detto(a: 4.6))")
ok("andare a una figura la fa vedere", a.quadri.allSatisfy { q in a.istante(di: q.id).flatMap { a.quadro(a: $0) }.map { a.quadri[$0].id } == q.id } && a.istante(di: "X") == nil)
ok("figure piu' lunghe della voce: la durata si allunga", Animatico([(fr("F1", "x", 0), [.init(id: "I1", quando: nil), .init(id: "I2", quando: nil)])], durata: 0.1).durata == 0.8)
ok("orologio", Animatico.orologio(7.9) == "0:07" && Animatico.orologio(65) == "1:05" && Animatico.orologio(-1) == "0:00")

// l'esempio vero: gli stessi tempi della pagina che disegna
let K = URL(fileURLWithPath: CommandLine.arguments[1])
func j(_ n: String) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(contentsOf: K.appendingPathComponent(n))) as! [String: Any] }
func num(_ x: Any) -> Double { (x as! NSNumber).doubleValue }
let tempi = (j("esempio-finestrino.tempi.json")["frasi"] as! [[String: Any]]), scena = j("esempio-finestrino.scena.json")
let frasi = (scena["atti"] as! [[String: Any]]).flatMap { $0["frasi"] as! [[String: Any]] }
func nudo(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
let vero = Animatico(zip(frasi, tempi).map { f, t in
    let p = (t["parole"] as! [[Any]]).map { Animatico.Parola(testo: $0[0] as! String, da: num($0[1])) }
    return (.init(id: f["id"] as! String, testo: f["testo"] as! String, da: num(t["inizio"]!), parole: p),
            (f["immagini"] as! [[String: Any]]).map { m in .init(id: m["id"] as! String, quando: p.firstIndex { nudo($0.testo) == nudo(m["parola"] as! String) }) })
}, durata: num(j("esempio-finestrino.tempi.json")["durata"]!))
ok("esempio: tutte le figure, in ordine, senza buchi", vero.quadri.map(\.id) == (1...18).map { "I\($0)" } && zip(vero.quadri, vero.quadri.dropFirst()).allSatisfy { $0.a == $1.da && $0.da < $1.da }, "\(vero.quadri.map(\.id))")
ok("esempio: ogni frase si legge tutta", vero.frasi.indices.allSatisfy { i in let fine = i + 1 < vero.frasi.count ? vero.frasi[i + 1].da - 0.01 : vero.durata; return vero.detto(a: fine) == (vero.frasi[i].testo, "") }, "\(vero.frasi.indices.map { i in vero.detto(a: i + 1 < vero.frasi.count ? vero.frasi[i + 1].da - 0.01 : vero.durata).dopo })")
ok("esempio: la figura e' della frase che si sente", stride(from: 0.1, to: vero.durata, by: 0.1).allSatisfy { t in vero.quadri[vero.quadro(a: t)!].frase == vero.frase(a: t) })

func tasto(_ l: Bool, _ p: Bool, _ f: Bool, _ y: Bool, _ c: Bool) -> TastoVideo { .adesso(lavora: l, pronto: p, file: f, suYouTube: y, collegato: c) }
ok("tasto: bozza -> Fallo, anche con un video vecchio", tasto(false, false, false, false, true) == .fallo && tasto(false, false, true, false, true) == .fallo)
ok("tasto: pronto -> Pubblica solo se il canale e' collegato e il file c'e'", tasto(false, true, true, false, true) == .pubblica && tasto(false, true, true, false, false) == .condividi && tasto(false, true, false, false, true) == .fallo)
ok("tasto: gia' su YouTube non si ripubblica mai", [true, false].allSatisfy { x in tasto(x, true, true, true, true) == .apri })
ok("tasto: mentre lavora si aspetta", tasto(true, true, true, false, true) == .aspetta)
print(no == 0 ? "ANIMATICO: \(si) prove riuscite" : "KO \(no) prove fallite")
exit(no == 0 ? 0 : 1)
