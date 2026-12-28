import Foundation

// La finestrella senza telefono: il permesso della scheda grafica, le interruzioni e i testi veri dell'app contro un iPhone finto.
// Prova la LOGICA. Che la finestrella tenga viva l'app, e che cosa concede iOS, lo misura solo il telefono (Impostazioni > Prova la finestrella).
setvbuf(stdout, nil, _IOLBF, 0)
var ok = 0, no = 0
func prova(_ c: Bool, _ s: String) { if c { ok += 1; print("  si \(s)") } else { no += 1; print("  NO \(s)") } }

/// iOS finto: che cosa concede da dietro.
final class Telefono: @unchecked Sendable {
    private let l = NSLock()
    private var _modello = false, _pagina = false, _sonde = 0
    func da(modello: Bool, pagina: Bool) { l.withLock { _modello = modello; _pagina = pagina } }
    var sonde: Int { l.withLock { _sonde } }
    func azzera() { l.withLock { _sonde = 0 } }
    func si(_ u: PermessoGPU.Uso) -> Bool { l.withLock { u == .modello ? _modello : _pagina } }
    func sonda(_ u: PermessoGPU.Uso) -> Bool { l.withLock { _sonde += 1; return u == .modello ? _modello : _pagina } }
}
let tel = Telefono()
/// La scheda grafica davvero disponibile, qualunque cosa creda l'app.
func gpu(_ u: PermessoGPU.Uso) -> Bool { PrimoPiano.davanti && !tel.finto || tel.si(u) }
extension Telefono { var finto: Bool { get { Multitask.acceso } } }
enum Multitask { nonisolated(unsafe) static var acceso = false }        // l'app crede di essere davanti, ma iOS nega

// se qualcosa si blocca (e' proprio quello che si cerca) la prova finisce e lo dice
DispatchQueue.global().asyncAfter(deadline: .now() + 240) { print("  NO bloccata: ferma da 4 minuti"); exit(1) }

struct Rifiuto: LocalizedError { var errorDescription: String? { "Insufficient Permission (to submit GPU work from background) (kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted)" } }
struct Altro: Error {}
func ms(_ n: Double) async { try? await Task.sleep(nanoseconds: UInt64(n * 1_000_000)) }

@MainActor func esci(finestra: Bool, aperta: Bool = true) async {
    PrimoPiano.finestra(pronta: finestra)
    PrimoPiano.segna(davanti: false)
    guard finestra else { return }
    await ms(20)
    PrimoPiano.finestra(aperta: aperta)
    if aperta { await PrimoPiano.provaUscita() }
}
func torna() { PrimoPiano.segna(davanti: true) }

// MARK: 1. il permesso, da solo

print("Il permesso")
do {
    let t = Date(timeIntervalSince1970: 1_000_000)
    var p = PermessoGPU()
    prova(p.puo(.modello) && p.puo(.pagina), "davanti si puo' tutto")
    p.esce(finestra: false)
    prova(!p.puo(.modello) && p.stato(.pagina) == .no && !p.inDubbio, "senza finestrella: come sempre, da dietro niente")
    p.rientra(); p.esce(finestra: true)
    let u = p.uscite
    prova(p.inDubbio && !p.puo(.modello), "con la finestrella non si usa niente finche' la prova non risponde")
    p.esce(finestra: true)
    prova(p.uscite == u, "due avvisi di fila sono un'uscita sola")
    p.esito(.modello, true, giro: u, t); p.esito(.pagina, false, giro: u, t)
    prova(p.puo(.modello) && !p.puo(.pagina), "modello e 3D hanno ognuno la sua risposta")
    prova(!p.iniziaRiprova(.pagina, t.addingTimeInterval(9999)), "un no da dietro vale fino al ritorno: non si riprova a vuoto")
    p.rifiutata(.modello, giro: u, t)
    prova(!p.puo(.modello) && p.uscite == u + 1, "la prova diceva si', il lavoro vero no: vale il lavoro vero")
    p.rientra()
    prova(p.puo(.modello) && p.puo(.pagina), "al ritorno si riparte")
    p.esce(finestra: true); let g = p.uscite; p.rientra(); p.esce(finestra: true)
    p.esito(.modello, true, giro: g, t)
    prova(p.stato(.modello) == .daProvare, "la risposta di un'uscita vecchia non vale per quella nuova")
    p.esito(.modello, true, giro: p.uscite, t); let h = p.uscite; p.senzaFinestra()
    prova(!p.puo(.modello) && p.uscite > h, "finestrella chiusa con la X: si ferma tutto al punto giusto")
    p.rientra()
    // l'app crede di essere davanti (Multitask)
    var ora = t, prove = 0
    p.rifiutata(.modello, giro: p.uscite, ora)
    for _ in 0..<600 { ora += 1; if p.iniziaRiprova(.modello, ora) { prove += 1; p.esito(.modello, false, giro: p.uscite, ora) } }
    prova(prove >= 8 && prove <= 15, "rifiuto da davanti: in dieci minuti \(prove) prove, sempre piu' rade")
    p.rientra()
    for _ in 0..<PermessoGPU.massimoSmentite { p.rifiutata(.modello, giro: p.uscite, ora); if p.negata(.modello, ora) { break }; ora += 61; _ = p.iniziaRiprova(.modello, ora); p.esito(.modello, true, giro: p.uscite, ora) }
    prova(p.negata(.modello, ora), "la prova dice si' e il lavoro sempre no: errore chiaro, non un giro infinito")
    ora += 61
    prova(!p.negata(.modello, ora) && p.iniziaRiprova(.modello, ora), "e dopo la pausa ci si riprova")
}

// MARK: 2. un lavoro intero, uscendo in ogni passo

struct Passo { var nome: String; var uso: PermessoGPU.Uso? }
let passi = [Passo(nome: "ricerca", uso: nil), Passo(nome: "copione", uso: .modello), Passo(nome: "voce", uso: nil), Passo(nome: "figure", uso: .pagina),
             Passo(nome: "atto 1", uso: .pagina), Passo(nome: "atto 2", uso: .pagina), Passo(nome: "unione", uso: nil), Passo(nome: "caricamento", uso: nil)]

@MainActor final class Lavoro {
    var fatti: [String: Int] = [:], fotogrammi: [String: [Int]] = [:], rifiutati = 0, finitoDietro = 0
    var adesso = ""
    func corri() async throws {
        for p in passi {
            adesso = p.nome
            switch p.uso {
            case nil:
                for _ in 0..<6 { try Task.checkCancellation(); await ms(5) }
            case .modello:
                _ = try await LavoroGPU.rifai(.modello, dopo: 0.01) { () async throws -> Int in
                    for _ in 0..<6 {
                        await ms(5)
                        guard PrimoPiano.puo(.modello) else { throw PrimoPiano.AppDietro() }
                        guard gpu(.modello) else { self.rifiuto(); throw Rifiuto() }
                    }
                    return 1
                }
            case .pagina:
                for f in 0..<6 {
                    let x = try await LavoroGPU.fotogramma { () async throws -> Int in
                        await ms(5)
                        while !gpu(.pagina) { if Multitask.acceso { self.rifiuto(); throw Rifiuto() }; await ms(5) }      // WebKit da dietro non risponde: aspetta
                        return f
                    }
                    fotogrammi[p.nome, default: []].append(x)
                }
            }
            fatti[p.nome, default: 0] += 1
            if !PrimoPiano.davanti { finitoDietro += 1 }
        }
        adesso = "fine"
    }
    func rifiuto() { rifiutati += 1 }
    var giusto: Bool { passi.allSatisfy { fatti[$0.nome] == 1 } && passi.filter { $0.uso == .pagina }.allSatisfy { fotogrammi[$0.nome] == Array(0..<6) } }
}

@MainActor func aspettaChe(_ s: Double = 8, _ f: @MainActor () -> Bool) async -> Bool {
    let t = Date()
    while !f() { if Date().timeIntervalSince(t) > s { return false }; await ms(3) }
    return true
}

PrimoPiano.sonda = { u in await ms(5); return tel.sonda(u) }
for (nome, finestra, modello, pagina) in [("senza finestrella", false, false, false), ("finestrella, GPU rifiutata", true, false, false), ("finestrella, solo modello", true, true, false), ("finestrella, GPU concessa", true, true, true)] {
    print("Uscita in ogni passo: \(nome)")
    tel.da(modello: modello, pagina: pagina)
    for (k, p) in passi.enumerated() {
        torna(); tel.azzera()
        let l = Lavoro(), t = Task { try await l.corri() }
        guard await aspettaChe(8, { l.adesso == p.nome }) else { prova(false, "\(p.nome): non ci arriva"); continue }
        await ms(12)
        await esci(finestra: finestra)
        // da dietro: deve arrivare al primo passo che non puo' fare, e li' aspettare senza girare a vuoto
        let puo: (PermessoGPU.Uso?) -> Bool = { u in u == nil || u == .modello && modello || u == .pagina && pagina }
        let stop = passi[k...].first { !puo($0.uso) }?.nome ?? "fine"
        let arriva = await aspettaChe(8) { l.adesso == stop }
        // su un computer lento l'attesa puo' cominciare tardi: prima che cominci, poi che resti ferma
        if stop != "fine" { _ = await aspettaChe(8) { PrimoPiano.aspettano || p.uso != nil && stop == p.nome }; await ms(700) }
        let fermo = l.adesso == stop, sonde = tel.sonde
        // chi aspetta lo segna per un sonno alla volta: fra uno e l'altro c'e' un attimo in cui non risulta (sul Mac di GitHub la prova ci cadeva dentro)
        var attesa = stop == "fine" || p.uso != nil && stop == p.nome
        if !attesa { attesa = await aspettaChe(2) { PrimoPiano.aspettano } }
        // due uscite di fila, poi il ritorno vero
        torna(); await ms(8); await esci(finestra: finestra); await ms(30); torna()
        let fine = await aspettaChe(8) { l.adesso == "fine" }
        if !fine { t.cancel() }
        prova(arriva && fermo && attesa && fine && l.giusto && l.rifiutati == 0 && sonde <= 2, "\(p.nome): va avanti fino a \"\(stop)\", poi finisce senza rifare i passi gia' fatti" + (arriva && fermo && attesa && fine && l.giusto && l.rifiutati == 0 && sonde <= 2 ? "" : " [arriva \(arriva) fermo \(fermo) attesa \(attesa) fine \(fine) giusto \(l.giusto) rifiutati \(l.rifiutati) sonde \(sonde)]"))
    }
}

// MARK: 3. iOS nega mentre l'app crede di essere davanti (Multitask)

print("GPU negata con l'app davanti")
do {
    torna(); tel.da(modello: true, pagina: true)
    let l = Lavoro(), t = Task { try await l.corri() }
    _ = await aspettaChe(8) { l.adesso == "atto 1" }
    await ms(12); tel.da(modello: false, pagina: false); Multitask.acceso = true; tel.azzera()
    await ms(2000)
    prova(l.adesso == "atto 1" && l.rifiutati == 1 && !PrimoPiano.puo(.pagina) && PrimoPiano.davanti, "un solo comando rifiutato, poi si aspetta")
    tel.da(modello: true, pagina: true)
    let fine = await aspettaChe(12) { l.adesso == "fine" }
    prova(fine && l.giusto && tel.sonde <= 2, "quando iOS la ridà riparte da solo dallo stesso fotogramma")
    if !fine { t.cancel() }
    Multitask.acceso = false
}

// MARK: 4. pagina muta, fermo dell'utente, Mac

print("Pagina muta, fermo, Mac")
do {
    torna(); tel.da(modello: true, pagina: true)
    var volte = 0
    let r = try? await LavoroGPU.fotogramma(limite: 0.6) { () async throws -> Int in volte += 1; if volte == 1 { await ms(60_000) }; return 7 }
    prova(r == 7 && volte == 2, "una pagina che non risponde non blocca per sempre: si prova la scheda grafica e si rifa' il fotogramma")
    tel.da(modello: false, pagina: false)
}
do {
    torna()
    let t = Task { @MainActor in try await LavoroGPU.fotogramma { () async throws -> Int in while !gpu(.pagina) { await ms(5) }; await ms(400); return 1 } }
    await ms(30); await esci(finestra: true)
    let da = Date(); t.cancel()
    let e = await t.result
    var fermato = false; if case .failure(let x) = e { fermato = x is CancellationError }
    prova(fermato && Date().timeIntervalSince(da) < 0.5, "\"Ferma\" vale subito anche da dietro")
}
do {
    torna()
    let t = Task { @MainActor in try await LavoroGPU.$cedi.withValue({ true }) { try await LavoroGPU.fotogramma { () async throws -> Int in await ms(30); while !gpu(.pagina) { await ms(5) }; return 1 } } }
    await ms(10); await esci(finestra: true)
    let da = Date(), e = await t.result
    var dietro = false; if case .failure(let x) = e { dietro = x is PrimoPiano.AppDietro }
    prova(dietro && Date().timeIntervalSince(da) < 1, "col Mac collegato l'atto interrotto si lascia a lui, senza aspettare il ritorno")
}
do {
    torna()
    let t = Task { @MainActor in try await LavoroGPU.fotogramma(viva: { false }) { () async throws -> Int in await ms(30); while !gpu(.pagina) { await ms(5) }; return 1 } }
    await ms(10); await esci(finestra: true); await ms(30); torna()
    var dietro = false; if case .failure(let x) = await t.result { dietro = x is PrimoPiano.AppDietro }
    prova(dietro, "se al ritorno la pagina ha perso la scheda grafica si rifa' quell'atto, non si salva un'immagine ferma")
}
do {
    torna()
    var volte = 0
    let e = await Task { @MainActor in try await LavoroGPU.fotogramma { () async throws -> Int in volte += 1; throw Altro() } }.result
    if case .failure(let x) = e { prova(x is Altro && volte == 1, "un guasto vero resta un errore, subito") } else { prova(false, "un guasto vero resta un errore") }
    var foto = 0
    let t = Task { @MainActor in await LavoroGPU.intero(.modello) { () async -> Int? in foto += 1; await ms(40); return PrimoPiano.puo(.modello) ? 5 : nil } }
    await ms(10); await esci(finestra: true); await ms(60); torna()
    let v = await t.value
    prova(v == 5 && foto == 2, "una foto guardata a meta' si riguarda, non si scarta")
}
do {
    torna()
    await esci(finestra: true, aperta: false)
    prova(!PrimoPiano.vivaDietro && PrimoPiano.stato(.modello) == .no, "finestrella non aperta: resta il comportamento di sempre")
    torna(); tel.da(modello: true, pagina: true); await esci(finestra: true)
    prova(PrimoPiano.vivaDietro && PrimoPiano.puo(.pagina), "finestrella aperta e GPU concessa: si continua")
    PrimoPiano.finestra(aperta: false)
    prova(!PrimoPiano.vivaDietro && !PrimoPiano.puo(.pagina), "chiusa la finestrella ci si ferma")
    torna()
    prova(await PrimoPiano.verifica(.pagina, giro: PrimoPiano.uscite), "immagini nere ma scheda grafica buona: il guasto e' un altro")
    tel.da(modello: true, pagina: false)
    let g = PrimoPiano.uscite, v = await PrimoPiano.verifica(.pagina, giro: g)
    prova(!v && !PrimoPiano.puo(.pagina), "immagini nere e scheda grafica negata: si aspetta e si rifa'")
    torna()
}

// MARK: 5. ordine, testi, risultato

print("Ordine, testi, risultato")
typealias O = OrdineFurbo.Passo
let fila = [O(id: "figure", usaGPU: true), O(id: "voce", usaGPU: false, indipendente: true)]
prova(OrdineFurbo.prossimo(fila, gpu: true)?.id == "figure", "con la GPU l'ordine e' quello di sempre")
prova(OrdineFurbo.prossimo(fila, gpu: false)?.id == "voce", "senza GPU si fa prima quello che non la usa")
prova(OrdineFurbo.prossimo([fila[0], O(id: "x", usaGPU: false)], gpu: false) == nil, "mai se cambierebbe il risultato")
prova(OrdineFurbo.prossimo([fila[0], O(id: "x", usaGPU: false, pronto: false, indipendente: true)], gpu: false) == nil, "mai se non e' pronto")
var m = FinestraTesto.Momento(); m.lavora = true; m.passo = "Rendering"; m.frazione = 0.4; m.dietro = true
prova(FinestraTesto.di(m) == .init(titolo: "Rendering", sotto: nil, frazione: 0.4), "passo e percentuale")
m.aspettaGPU = true
prova(FinestraTesto.di(m).titolo == "In pausa: tocca per continuare" && FinestraTesto.di(m).inPausa && FinestraTesto.di(m).frazione == 0.4, "in pausa lo dice, col punto a cui era")
m.mac = "2 video"; prova(FinestraTesto.di(m).titolo == "Lavora il Mac", "col cavo dice che lavora il Mac")
m.intanto = "Carico un video"; prova(FinestraTesto.di(m).titolo == "Carico un video", "e dice cosa fa intanto")
m.attesa = "Troppo caldo"; prova(FinestraTesto.di(m).titolo == "Troppo caldo", "caldo e batteria vengono prima")
prova(FinestraTesto.di(.init(dietro: true)).titolo.hasPrefix("Finito"), "alla fine lo dice")
var e = EsitoFinestrella()
e.aperta = true; e.uscita = true; e.finita = true; e.modello = false; e.pagina = false; e.voce = true; e.rete = true; e.nomeVoce = "voce naturale"
for _ in 0..<60 { e.battito(dopo: 0.5) }
prova(e.continua && e.insomma == "Se esci vanno avanti: voce, internet. Aspettano che torni: AI, 3D." && e.righe.count == 7, "risultato: continua tutto meno la GPU")
prova(e.rapporto.contains("NO  Modello AI") && e.rapporto.contains("SI  Voce") && e.rapporto.split(separator: "\n").count == 10, "sta in una schermata")
do {
    var x = e; x.modello = true; x.pagina = true; x.voce = false; x.rete = nil
    prova(x.insomma == "Se esci vanno avanti: AI, 3D. Aspettano che torni: voce.", "dice solo quello che ha visto: \(x.insomma)")
}
e.battito(dopo: 25); prova(!e.continua && e.insomma.contains("ferma l'app lo stesso"), "se iOS ha fermato l'app si vede")
prova((try? JSONDecoder().decode(EsitoFinestrella.self, from: JSONEncoder().encode(e))) == e, "si ricorda")

print("Chiusura, giri a vuoto")
do {
    var c = ChiusuraFinestrella(), ora = Date(timeIntervalSince1970: 0), chiuse: [Int] = []
    func giro(_ da: Int, _ a: Int, serve: Bool, davanti: Bool) { for i in da..<a { ora = Date(timeIntervalSince1970: Double(i)); if c.tocca(aperta: true, serve: serve, davanti: davanti, ora) { chiuse.append(i) } } }
    giro(0, 3600, serve: true, davanti: false); prova(chiuse.isEmpty, "mentre lavora non si chiude mai")
    giro(3600, 3630, serve: false, davanti: false); giro(3630, 3700, serve: true, davanti: false); prova(chiuse.isEmpty, "una pausa tra due lavori non la chiude")
    giro(3700, 3770, serve: false, davanti: false); prova(chiuse == [3760], "finito: un minuto e si chiude, \(chiuse)")
    chiuse = []; c = .init(); giro(0, 15, serve: false, davanti: true); prova(chiuse == [10], "con l'app davanti dieci secondi, \(chiuse)")
    prova(!c.tocca(aperta: false, serve: false, davanti: true, ora.addingTimeInterval(999)), "se e' chiusa non si tocca")
}
do {
    // la prova dice si', la pagina si riapre bene, il disegno viene sempre rifiutato (confronto degli atti del Mac)
    torna(); tel.da(modello: true, pagina: true)
    var i = Interruzioni(), giri = 0, negata = false
    while giri < 20, !negata {
        giri += 1
        let fuori = PrimoPiano.fuori
        PrimoPiano.rifiutata(.pagina, giro: PrimoPiano.uscite)
        torna()                                     // la scheda grafica sembra tornata
        do { try i.una(fuori: fuori) } catch { negata = error is PrimoPiano.Negata }
    }
    prova(negata && giri == PermessoGPU.massimoSmentite + 1, "rifiutato sempre: dopo \(giri) volte errore chiaro")
    i = .init()
    for _ in 0..<20 { let f = PrimoPiano.fuori; await esci(finestra: false); torna(); if (try? i.una(fuori: f)) == nil { prova(false, "le tue uscite non contano") } }
    prova(i.persi == 0, "le tue uscite non contano")
    let g = PrimoPiano.uscite
    PrimoPiano.rifiutata(.pagina, giro: g)
    prova(!PrimoPiano.puo(.pagina), "rifiuto segnato"); torna()
}
do {
    // dopo l'uscita iOS risponde con un errore che non nomina il secondo piano
    torna()
    var volte = 0, uscito = false        // si aspettano i fatti, non i millesimi: un Mac lento non deve cambiare l'esito
    let t = Task { @MainActor in try await LavoroGPU.rifai(.modello, dopo: 0.01) { () async throws -> Int in volte += 1; if volte == 1 { while !uscito { await ms(2) }; throw Altro() }; return 3 } }
    while volte == 0 { await ms(2) }
    await esci(finestra: false); uscito = true; await ms(60); torna()
    let v = try? await t.value
    prova(v == 3 && volte == 2, "errore strano dopo un'uscita: si rifa' la risposta, il video non e' perso")
}

print(no == 0 ? "TUTTO A POSTO: \(ok) prove" : "\(no) NON VANNO su \(ok + no)")
exit(no == 0 ? 0 : 1)
