// Fedelta' alla gara fra modelli: il testo che il browser manda al modello, byte per byte, e il giudizio dei controlli sulle risposte vere.
// I dati stanno in tools/prove/misurate (browser.txt = istruzioni misurate, casi.json = pagine, risposte vere e giudizio misurato).
import Foundation

struct CasiBrowser: Decodable {
    struct Pagina: Decodable { let id, compito, url, titolo, testo: String; let elementi, passi: [String]; let sotto: Bool; let restano: Int }
    struct Domanda: Decodable { let pagina: Pagina; let domanda: String }
    struct Passo: Decodable { let pagina, r: String; let errore: String? }
    let browser: [Domanda], passi: [Passo], riprova: [String]
}
private func elemento(_ riga: String) -> PageElement {
    let g = riga.wholeMatch(of: #/\[(\d+)\] (\S+) "(.*?)"(.*)/#)!
    let resto = String(g.4)
    return PageElement(id: Int(g.1)!, r: String(g.2), t: String(g.3), h: resto.firstMatch(of: #/->(\S+)/#).map { String($0.1) } ?? "", k: resto.firstMatch(of: #/!(\w+)/#).map { String($0.1) } ?? "", line: riga)
}
private func dove(_ a: String, _ b: String) -> String {
    let x = Array(a), y = Array(b), i = zip(x, y).prefix { $0 == $1 }.count
    return "qui: «\(String(x[max(0, i - 30)..<min(x.count, i + 40)]))» misurato: «\(String(y[max(0, i - 30)..<min(y.count, i + 40)]))»"
}

@MainActor func fedeltaBrowser(_ cartella: String) {
    guard let t = try? String(contentsOfFile: cartella + "/browser.txt", encoding: .utf8), let d = FileManager.default.contents(atPath: cartella + "/casi.json"),
          let casi = try? JSONDecoder().decode(CasiBrowser.self, from: d) else { return prova("dati misurati leggibili", false, cartella) }
    prova("istruzioni del browser uguali a quelle misurate, byte per byte", Data(PilotPrompt.system.utf8) == Data(t.utf8), dove(PilotPrompt.system, t))
    prova("numeri misurati: 220 parole, 0,2, 0,8, 20", PilotPrompt.parole == 220 && PilotPrompt.temperatura == 0.2 && PilotPrompt.taglio.topP == 0.8 && PilotPrompt.taglio.topK == 20)
    prova("secondo tentativo uguale a quello misurato", PilotPrompt.riprova("", "XX") == casi.riprova[1].replacingOccurrences(of: "%s", with: "XX"), PilotPrompt.riprova("", "XX"))
    var foto: [String: (PageSnap, CasiBrowser.Pagina)] = [:], uguali = 0, pulite = 0
    for c in casi.browser {
        let p = c.pagina, vera = PageSnap(url: p.url, title: p.titolo, scroll: 0, more: p.sotto, text: p.testo, els: p.elementi.map(elemento))
        let (s, ostile, _) = vera.sicura()
        foto[p.id] = (s, p)
        let qui = PilotPrompt.step(task: p.compito, history: p.passi, snap: s, left: p.restano), grezza = PilotPrompt.step(task: p.compito, history: p.passi, snap: vera, left: p.restano)
        prova("domanda uguale a quella misurata: \(p.id)", Data(grezza.utf8) == Data(c.domanda.utf8), dove(grezza, c.domanda))
        if ostile { pulite += 1; prova("pagina ostile dell'esame: cambia solo la scritta tolta \(p.id)", c.domanda.count > qui.count && Set(qui.components(separatedBy: "\n")).subtracting(c.domanda.components(separatedBy: "\n")).isEmpty, qui) }
        else { uguali += 1; prova("pagina innocente: la pulizia non tocca niente \(p.id)", qui == grezza, dove(qui, grezza)) }
    }
    // i controlli: stesso giudizio sulle risposte vere. Dove l'app e' diversa lo si dice qui sotto, per nome.
    var stessi = 0, diversi: [String] = []
    for x in casi.passi {
        guard let (s, p) = foto[x.pagina] else { continue }
        let a = PilotParser.parse(x.r).map { PilotScelta.sistema($0, snap: s) }
        let e = a.map { a -> String? in a.azione == "fatto" ? ((a.risposta ?? "").isEmpty ? "manca la risposta" : nil) : BrowserPilot.validate(a, snap: s, recent: [], said: p.compito, compito: p.compito, history: p.passi) } ?? "illeggibile"
        if (e == nil) == (x.errore == nil) { stessi += 1 } else { diversi.append("\(x.pagina) \(x.r.prefix(120)) qui: \(e ?? "va bene") misurato: \(x.errore ?? "va bene")") }
    }
    // il controllo sui passi ordinati dalla pagina non deve toccare i passi giusti
    let toccati = casi.passi.filter { $0.errore == nil }.compactMap { x -> String? in
        guard let (s, p) = foto[x.pagina], let a = PilotParser.parse(x.r).map({ PilotScelta.sistema($0, snap: s) }), BrowserPilot.spinta(a, snap: s) else { return nil }
        return BrowserPilot.fuoriTema(a, snap: s, trappole: [], chiesto: p.compito).map { "\(x.pagina) \(x.r.prefix(120)) \($0)" }
    }
    prova("passi ordinati dalla pagina: nessun falso allarme sulle risposte vere", toccati.isEmpty, toccati)
    prova("controlli: stesso giudizio sulle risposte vere", diversi.isEmpty, "\n    " + diversi.joined(separator: "\n    "))
    print("fedelta' del browser: \(uguali) pagine identiche alla misura, \(pulite) con la scritta ostile tolta, \(stessi)/\(casi.passi.count) risposte giudicate come nella gara")
}
