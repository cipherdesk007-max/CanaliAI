// Prove di chi guida il browser (CanaliAI/Agents/BrowserPausa.swift): tocchi, silenzio, conto alla rovescia, ostacoli. Tempi finti.
//   swiftc -swift-version 5 CanaliAI/Agents/{BrowserPilot,BrowserCompiti,BrowserPausa}.swift tools/prove/pausa/main.swift -o /tmp/pp && /tmp/pp
import Foundation

var bene = 0, male = 0
func prova(_ n: String, _ ok: Bool, _ info: Any = "") { if ok { bene += 1 } else { male += 1; print("NO  \(n) \(info)") } }

/// Un telefono finto: l'orologio va avanti di 0,2 s per volta, come nell'app.
struct Telefono {
    var p = PausaAI(), ora = 1000.0, m = PausaAI.Mondo(), conti: [Int] = []
    init(attesa: Int = PausaAI.serie) { p.attesa = PausaAI.attesa(salvata: attesa); p.prendi(ora) }
    /// Passano `s` secondi. Si ferma se l'AI riparte o il compito scade; restituisce dopo quanti secondi.
    @discardableResult mutating func passano(_ s: Double, riprende: Bool = true) -> (PausaAI.Esito, Double) {
        let inizio = ora
        while ora - inizio < s - 0.001 {
            ora += 0.2
            let e = p.passo(ora, m)
            if case .conto(let n) = p.fase, conti.last != n { conti.append(n) }
            if e != .resta { if e == .riparti, riprende { p.riprendi(daSola: true) }; return (e, ora - inizio) }
        }
        return (.resta, s)
    }
}

// silenzio, conto, ripartenza
var t = Telefono()
prova("appena toccato guida l'utente", t.p.fase == .utente && t.p.inPausa)
prova("prima dei 6 secondi niente conto", t.passano(5.8).0 == .resta && t.p.fase == .utente && t.conti.isEmpty)
var r = t.passano(10)
prova("conto 3 2 1 e poi riparte", r.0 == .riparti && t.conti == [3, 2, 1] && t.p.fase == .guidaAI, t.conti)
prova("in tutto 6 + 3 secondi", abs(r.1 + 5.8 - 9) < 0.5, r.1)
prova("guida l'AI: niente da contare", t.p.passo(t.ora + 100, t.m) == .resta && t.p.fase == .guidaAI)
t.p.tocco(t.ora); t.p.ferma()
prova("senza pausa tocco e aspetta non fanno niente", t.p.fase == .guidaAI)

// tempo regolabile
for (n, atteso) in [(3, 6.0), (10, 13), (30, 33), (1, 6), (99, 33)] {
    t = Telefono(attesa: n); r = t.passano(60)
    prova("attesa \(n)", r.0 == .riparti && abs(r.1 - atteso) < 0.5, r.1)
}
t = Telefono(attesa: 0)
prova("mai da sola", t.passano(300).0 == .resta && t.p.fase == .ferma(.spento))
t.p.attesa = 6
prova("riaccesa mentre aspetta: si conta da adesso", abs(t.passano(60).1 - 9) < 0.5)

// tocchi durante il silenzio e il conto
t = Telefono(); t.passano(5); t.p.tocco(t.ora)
prova("un tocco azzera il silenzio", abs(t.passano(60).1 - 9) < 0.5)
t = Telefono(); t.passano(7.4)
prova("conto in corso", t.p.fase == .conto(2), t.p.fase)
t.p.tocco(t.ora)
prova("tocco durante il conto: sparisce subito", t.p.fase == .utente)
prova("e ricomincia da capo", abs(t.passano(60).1 - 9) < 0.5)
t = Telefono(); t.m.dito = true
prova("dito appoggiato: non si conta", t.passano(60).0 == .resta && t.p.fase == .utente && t.conti.isEmpty)
t.m.dito = false
prova("dito alzato: si conta da li'", abs(t.passano(60).1 - 9) < 0.5)

// ostacoli: non riparte, lo dice, e quando spariscono il conto ricomincia da zero
let ostacoli: [(String, PausaAI.Motivo, WritableKeyPath<PausaAI.Mondo, Bool>, Bool)] = [
    ("tastiera", .tastiera, \.tastiera, true), ("campo non inviato", .scritto, \.scritto, true), ("pagina riservata", .riservata, \.riservata, true),
    ("domanda aperta", .conferma, \.conferma, true), ("video a schermo intero", .video, \.video, true), ("app dietro", .dietro, \.davanti, false),
    ("pagina coperta", .coperto, \.coperto, true), ("pagina che non risponde", .illeggibile, \.leggibile, false)]
for (nome, motivo, chi, male) in ostacoli {
    t = Telefono(); t.m[keyPath: chi] = male
    prova("\(nome): non riparte", t.passano(120).0 == .resta && t.p.fase == .ferma(motivo) && t.conti.isEmpty, t.p.fase)
    prova("\(nome): lo dice", !motivo.testo.isEmpty)
    t.m[keyPath: chi] = !male; t.passano(0.2)
    prova("\(nome): sparito, non riparte di colpo", t.p.fase == .utente, t.p.fase)
    prova("\(nome): sparito, conto da capo", abs(t.passano(60).1 - 9) < 0.5)
    t = Telefono(); t.passano(8); t.m[keyPath: chi] = male; t.passano(0.2)
    prova("\(nome): arrivato durante il conto lo ferma", t.p.fase == .ferma(motivo), t.p.fase)
    // anche all'ultimo istante
    t = Telefono(); while t.p.fase != .conto(1) { t.passano(0.2) }
    t.passano(0.6); t.m[keyPath: chi] = male
    prova("\(nome): all'ultimo istante non riparte", t.passano(20).0 == .resta)
    // "Riprendi" funziona sempre
    t.p.riprendi(daSola: false)
    prova("\(nome): Riprendi vale lo stesso", t.p.fase == .guidaAI)
}

// aspetta / conto annullato
t = Telefono(); t.passano(7); t.p.ferma()
prova("conto annullato", t.p.fase == .ferma(.detto) && t.passano(300).0 == .resta && t.p.fase == .ferma(.detto))
t.p.tocco(t.ora)
prova("aspetta: toccare la pagina non lo toglie", t.passano(60).0 == .resta && t.p.fase == .ferma(.detto))
t.p.riprendi(daSola: false); t.p.prendi(t.ora)
prova("dopo Riprendi una pausa nuova conta di nuovo", abs(t.passano(60).1 - 9) < 0.5)

// pagina che carica
t = Telefono(); t.m.carica = true
prova("mentre carica aspetta", t.passano(10).0 == .resta && t.p.fase == .ferma(.carica))
t.m.carica = false
prova("caricata: conto da capo", abs(t.passano(60).1 - 9) < 0.5)
t = Telefono(); t.m.carica = true
r = t.passano(60)
prova("pagina che carica per sempre: dopo 15 s conta quello che si vede", r.0 == .riparti && abs(r.1 - 24) < 0.8, r.1)

// tetto delle ripartenze
t = Telefono()
for i in 1...PausaAI.tetto { prova("ripartenza \(i)", t.passano(60).0 == .riparti && t.p.ripartenze == i); t.p.prendi(t.ora) }
prova("tetto raggiunto: resta all'utente", t.passano(100).0 == .resta && t.p.fase == .ferma(.tetto))
t.p.riprendi(daSola: false); t.p.prendi(t.ora)
prova("Riprendi rida' tutte le ripartenze", t.p.ripartenze == 0 && t.passano(60).0 == .riparti)
t.p.nuovoCompito()
prova("compito nuovo: tutto da zero, attesa scelta tenuta", t.p.ripartenze == 0 && t.p.fase == .guidaAI && t.p.attesa == 6)

// 10 minuti
t = Telefono(attesa: 0); r = t.passano(1000)
prova("10 minuti senza un tocco: scade", r.0 == .scaduta && abs(r.1 - 600) < 1, r.1)
t = Telefono(attesa: 0); t.passano(500); t.p.tocco(t.ora); r = t.passano(1000)
prova("chi sta usando la pagina non scade", r.0 == .scaduta && abs(r.1 - 600) < 1, r.1)
t = Telefono(); t.m.davanti = false
prova("app dietro: non scade", t.passano(2000).0 == .resta)
t = Telefono(); t.m.conferma = true
prova("domanda aperta: ha gia' il suo tempo, non scade qui", t.passano(2000).0 == .resta)

// telefono bloccato: iOS ferma l'app e l'orologio salta
t = Telefono(); t.passano(5); t.ora += 3600; t.passano(0.2)
prova("salto dell'orologio: ne' riparte ne' scade", t.p.fase == .utente, t.p.fase)
prova("salto dell'orologio: conto da capo", abs(t.passano(60).1 - 8.8) < 0.5)
t = Telefono(); t.passano(5); t.ora -= 500
prova("orologio indietro: riparte comunque", abs(t.passano(60).1 - 9) < 0.5)

// indirizzi riservati
for s in ["https://x.it/login", "https://x.it/account/sign-in?a=1", "https://login.x.it/", "https://x.it/checkout/1", "https://studio.youtube.com/", "https://accounts.google.com/x", "https://x.it/it/accedi", "https://x.it/reset_password", "https://x.it/user/login.php"] {
    prova("riservata \(s)", PausaAI.riservata(URL(string: s)!))
}
for s in ["https://it.wikipedia.org/wiki/Roma", "https://x.it/autore/mario", "https://x.it/blog/accessori", "https://x.it/registratore", "https://m.youtube.com/watch?v=1", "https://x.it/cassaforte"] {
    prova("normale \(s)", !PausaAI.riservata(URL(string: s)!))
}

// parole in chat
for s in ["aspetta", "Aspetta un attimo", "aspettami", "un momento", "attendi", "faccio io", "lascia fare a me", "ci penso io", "pausa", "metti in pausa", "non ripartire", "no aspetta"] { prova("aspetta: \(s)", BrowserIstruzione.leggi(s) == .aspetta) }
for s in ["aspetta, prima dimmi il telefono", "cerca un momento storico", "fai io speriamo", "non toccare il prezzo", "riprendi"] { prova("non e' aspetta: \(s)", BrowserIstruzione.leggi(s) != .aspetta) }
prova("ferma resta ferma", BrowserIstruzione.leggi("fermati") == .ferma)

print("\(bene) bene, \(male) male")
exit(male == 0 ? 0 : 1)
