// Prove di Modalita' notte (luce, posizione, calore) e della coda sul Mac con l'app sospesa. Si lanciano con tools/prove/sottofondo/prova.sh
import Foundation

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1 }; print((ok ? "ok  " : "NO  ") + cosa) }

// ---- luce: qualunque ordine di eventi, alla fine c'e' quella dell'utente
var luce = Notte.Luce(), schermo = 0.7
func metti(_ v: Double?) { if let v { schermo = v } }
metti(luce.entra(schermo)); prova(schermo == 0, "si scurisce"); metti(luce.entra(schermo)); metti(luce.esci()); prova(schermo == 0.7, "due tocchi per entrare, uno per uscire: torna 0,7")
metti(luce.entra(schermo)); metti(luce.dietro()); prova(schermo == 0.7, "va dietro: torna subito"); schermo = 0.4
metti(luce.davanti(schermo)); prova(schermo == 0, "torna davanti: scura"); metti(luce.esci()); prova(schermo == 0.4, "luce cambiata dall'utente nel frattempo: resta la sua")
for seme in 0..<2_000 {
    var g = SystemRandomNumberGenerator(), l = Notte.Luce(), s = 0.6, utente = 0.6, davanti = true
    for _ in 0..<12 {
        switch Int.random(in: 0..<4, using: &g) {
        case 0 where davanti: if let v = l.entra(s) { s = v }
        case 1: if let v = l.esci() { s = v }
        case 2: if davanti { if let v = l.dietro() { s = v }; davanti = false; utente = Double.random(in: 0.1...1, using: &g); s = utente }
        default: if !davanti { davanti = true; if let v = l.davanti(s) { s = v } }
        }
        if !davanti || !l.attiva, s != utente { prova(false, "sequenza \(seme): \(s) invece di \(utente)"); break }
    }
}
prova(true, "2000 sequenze a caso")

// ---- scritta: dentro lo schermo e sparsa
let sch = (430.0, 932.0), scr = (240.0, 72.0)
var griglia: [String: Int] = [:], dentro = true, vicini = 0, prec = (x: -999.0, y: -999.0)
for m in 0..<600 {
    let p = Notte.posto(minuto: m, schermo: sch, scritta: scr)
    dentro = dentro && p.x >= 20 && p.y >= 40 && p.x + scr.0 <= sch.0 - 20 && p.y + scr.1 <= sch.1 - 20
    if abs(p.x - prec.x) < 4, abs(p.y - prec.y) < 20 { vicini += 1 }
    prec = p
    // ogni riga di testo occupa circa 24 punti: quante volte un punto (centro della scritta) resta coperto
    for y in stride(from: 0.0, to: sch.1, by: 12) where p.y <= y && p.y + scr.1 > y { griglia["\(Int(y))", default: 0] += 1 }
}
prova(dentro, "sempre dentro lo schermo"); prova(vicini == 0, "ogni minuto si sposta davvero")
let picco = Double(griglia.values.max()!) / 600
prova(picco < 0.2, String(format: "in dieci ore nessuna altezza resta accesa piu' del %.0f%% del tempo", picco * 100))
prova(Notte.posto(minuto: 3, schermo: (200, 100), scritta: (300, 200)).x == 24, "scritta piu' grande dello schermo: nessun numero strano")

// ---- calore e scritta
prova(Notte.respiro(.normale, notte: true) == 0 && Notte.respiro(.caldo, notte: false) == 0 && Notte.respiro(.caldo, notte: true) > 0 && Notte.respiro(.critico, notte: false) > 0, "pause per il calore")
prova(Notte.scritta(lavoro: "Rendering X", frazione: 0.423, mac: (2, 1_500), inCarica: false, batteria: 41, calore: .caldo)
      == ["42%  Rendering X", "Mac: 2 video, circa 25 minuti", "Collega il caricatore (41%)", "Telefono caldo: vado piano", "Tocca per uscire"], "scritta piena")
prova(Notte.scritta(lavoro: nil, frazione: 0, mac: (0, nil), inCarica: true, batteria: 100, calore: .normale) == ["Finito", "Tocca per uscire"], "scritta finita")

// ---- coda sul Mac: file veri, orologio finto
let docs = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), c = MacCartella(documenti: docs), id = UUID().uuidString, t0 = Date()
defer { try? FileManager.default.removeItem(at: docs) }
func scrivi(_ rel: String, _ s: String, _ quando: Date) {
    let u = c.radice.appendingPathComponent(rel); try! FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! Data(s.utf8).write(to: u)
    try! FileManager.default.setAttributes([.modificationDate: quando], ofItemAtPath: u.path)
}
func mac(_ q: Date, _ occupato: Bool) { scrivi("mac.json", #"{"v":1,"mac":"M","video":{"pronto":true,"secondi_per_secondo":4},"testo":{"pronto":false}\#(occupato ? #","occupato":"altro","in_coda":3"# : "")}"#, q) }
func stato(_ fase: String, _ p: Double, _ q: Date) { scrivi("\(id)/stato.json", #"{"v":1,"id":"\#(id)","fase":"\#(fase)","progresso":\#(p)}"#, q) }
scrivi("\(id)/lavoro.json", "{}", t0); scrivi("\(id)/presa.json", "{}", t0)
/// Come MacStudio.segui: un giro al secondo da `da` a `a`; restituisce quando si riprende il video.
func segui(_ w: inout AttesaMac, da: Double, a: Double, _ ogni: (Double) -> Void) -> Double? {
    for s in stride(from: da, through: a, by: 1) {
        let ora = t0.addingTimeInterval(s); ogni(s)
        let st = c.stato(id), altro = c.presenza(adesso: ora)?.occupato != nil && (st.map { $0.fase == "in_coda" } ?? true)
        w.giro(st, altroLavoro: altro, adesso: ora)
        let letta = c.decidi(id, attesa: w.attesa(ora), ferma: w.ferma(ora), adesso: ora)
        if w.conferma(letta, adesso: ora) != .aspetta { return s }
    }
    return nil
}
var w = AttesaMac(inCoda: true, adesso: t0)
prova(segui(&w, da: 0, a: 1_500) { s in if Int(s) % 9 == 0 { mac(t0.addingTimeInterval(s), true); stato("in_coda", 0, t0.addingTimeInterval(s)) } } == nil, "25 minuti in fila dietro ad altri: non si butta")
w = AttesaMac(inCoda: false, adesso: t0)
let fermo = segui(&w, da: 0, a: 1_500) { s in if Int(s) % 9 == 0 { mac(t0.addingTimeInterval(s), false); stato("immagini", 0.5, t0.addingTimeInterval(s)) } }
prova(fermo.map { $0 > 715 && $0 < 740 } == true, "Mac davvero bloccato: dopo 12 minuti lo fa l'iPhone (\(fermo ?? -1))")
// telefono bloccato due ore, il Mac ha continuato; al ritorno la fase e' la stessa di prima
w = AttesaMac(inCoda: true, adesso: t0)
_ = segui(&w, da: 0, a: 20) { s in mac(t0.addingTimeInterval(s), false); stato("immagini", 0.5, t0.addingTimeInterval(s)) }
prova(segui(&w, da: 7_200, a: 7_260) { s in mac(t0.addingTimeInterval(s), false); stato("immagini", 0.5, t0.addingTimeInterval(s)) } == nil, "due ore a telefono bloccato: il ritorno non conta come Mac fermo")
// staccato: un video normale torna all'iPhone in un minuto, uno in coda aspetta dieci minuti
func stacca(_ coda: Bool) -> Double? { var x = AttesaMac(inCoda: coda, adesso: t0); mac(t0, false); stato("immagini", 0.2, t0); return segui(&x, da: 0, a: 900) { _ in } }
let n0 = stacca(false), n1 = stacca(true)
prova(n0.map { $0 >= 60 && $0 < 65 } == true && n1.map { $0 > 655 && $0 < 670 } == true, "cavo staccato: normale \(n0 ?? -1) s, in coda \(n1 ?? -1) s")
// bloccato e scollegato tutta la notte, ricollegato la mattina: il video finito si prende
w = AttesaMac(inCoda: true, adesso: t0); mac(t0, false); stato("immagini", 0.2, t0); _ = segui(&w, da: 0, a: 5) { _ in }
let preso = segui(&w, da: 30_000, a: 30_400) { s in if s == 30_120 { mac(t0.addingTimeInterval(s), false); scrivi("\(id)/consegna/esito.json", "{}", t0.addingTimeInterval(s)) } }
prova(preso == 30_120, "ricollegato la mattina: importa quello che il Mac aveva finito"); try? FileManager.default.removeItem(at: c.radice.appendingPathComponent("\(id)/consegna"))
var e = AttesaMac(inCoda: true, adesso: t0); stato("errore", 0, t0); prova(segui(&e, da: 0, a: 5) { _ in } == 0, "errore detto dal Mac: subito all'iPhone")

// ---- stime
func st(_ f: String, _ p: Double?, _ m: Double?) -> MacStato { MacStato(v: 1, id: id, fase: f, progresso: p, mancano_s: m, dettaglio: nil) }
let v = MacPresenza.Video(pronto: true, secondi_per_secondo: 4, secondi_fissi: 10, cavo_secondi_per_secondo: 0.1, motivo: nil)
prova(CodaMac.fine([(st("immagini", 0.5, 60), 40), (st("in_coda", nil, 240), 40)], video: v) == 240, "Mac nuovo: vale la fine dell'ultimo")
prova(CodaMac.fine([(st("immagini", 0.5, 60), 40), (st("in_coda", nil, nil), 40)], video: v) == 60 + 174, "Mac vecchio: si somma dalle misure")
prova(CodaMac.fine([], video: v) == nil && CodaMac.fine([(nil, 40)], video: nil) == nil, "non si sa: non si inventa")
prova(CodaMac.tempo(30) == "circa un minuto" && CodaMac.tempo(1_500) == "circa 25 minuti" && CodaMac.tempo(9_000) == "circa 2 ore e 30 minuti", "tempi a parole")
let dec = JSONDecoder()
prova((try? dec.decode(MacPresenza.self, from: Data(#"{"v":1,"mac":"M","video":{"pronto":true},"testo":{"pronto":false}}"#.utf8)))?.in_coda == nil, "mac.json dei programmi vecchi si legge")
var p = VideoProject(channelId: UUID(), topic: "x"); prova(!CodaMac.adatto(p), "senza copione non va in coda"); p.shots = [Shot(narration: "Una frase vera sul mare.")]; prova(CodaMac.adatto(p), "scritto: va"); p.status = .rendering; prova(!CodaMac.adatto(p), "in lavorazione: no")
p = VideoProject(channelId: UUID(), topic: "x"); p.shots = [Shot(narration: "Il drago attacca per primo.")]; p.shots[0].duel = DuelScene(mode: .vs, a: "zefira", b: "basalto", arena: .tempio); prova(CodaMac.adatto(p), "un duello lo sa fare anche il Mac")
p.shots[0].media = ["Esempi/a.jpg"]; prova(!CodaMac.adatto(p), "le immagini tue restano sul telefono")
p.giro = true; prova(CodaMac.adatto(p) && p.attiAlMac == false && !p.puoFarloIlMac, "uno Short spiegato va in coda ad atti, mai con la strada vecchia")
print(errori == 0 ? "TUTTO BENE (\(fatte) prove)" : "\(errori) PROVE FALLITE su \(fatte)")
exit(errori == 0 ? 0 : 1)
