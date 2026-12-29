import Foundation

// Ritmo del chip, attesa a calore critico, diario del calore e scelta del modello, con orologio e temperature finti.
// Compilare insieme a Agents/{ModelTier,FastGeneration,LLMEngine}.swift e Store/{Ritmo,RitmoVivo,DiarioCalore}.swift.
// Il telefono finto che serve a RitmoVivo.
enum Livelli { nonisolated(unsafe) static var calore = Calore.normale; static let modo = ModoPrestazioni.automatico }
enum AppStore { static func diary(_ s: String) {} }
#if os(Linux)
extension ProcessInfo { var isLowPowerModeEnabled: Bool { false } }
#endif
var male = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { male += 1; print("KO   \(cosa)") } }
let zero = Date(timeIntervalSince1970: 1_800_000_000)
func t(_ s: Double) -> Date { zero.addingTimeInterval(s) }
typealias S = Ritmo.Segnale

// ---- la chat e' sempre pronta
var r = Ritmo()
prova(r.aggiorna(S(ora: t(0), calore: .normale)) == .libero, "chat a telefono fresco: nessuna pausa")
prova(r.aggiorna(S(ora: t(1), calore: .tiepido)) == .libero, "chat a telefono tiepido ma riposato: nessuna pausa")
// ---- un video va regolare dall'inizio, a telefono ancora freddo
r = Ritmo()
prova(r.aggiorna(S(ora: t(2), calore: .normale, lungo: true)) == .regolare, "video: regolare dall'inizio")
prova(r.aggiorna(S(ora: t(3), calore: .normale)) == .libero, "chat in mezzo a un video: libera")
// ---- lavoro lungo: piano piano rallenta da solo, senza aspettare iOS
r = Ritmo()
var passi: [Ritmo.Passo] = [], ora = 0.0
while ora < 1800 { r.lavorato(8, t(ora)); passi.append(r.aggiorna(S(ora: t(ora), calore: .normale, lungo: true))); ora += 10 }
prova(passi.first == .regolare && passi.last == .lento && zip(passi, passi.dropFirst()).allSatisfy { $0 <= $1 }, "lavoro lungo: da regolare a lento, senza tornare indietro")
prova(r.aggiorna(S(ora: t(ora + 60), calore: .normale, lungo: true)) == .lento, "dopo un minuto non riaccelera")
prova(r.aggiorna(S(ora: t(ora + 1500), calore: .normale, lungo: true)) == .regolare, "dopo 25 minuti di riposo torna regolare")
// ---- in carica, risparmio, Fresco, Massima
func fresco(_ s: S, fatica: Double = 0) -> Ritmo.Passo { var x = Ritmo(); x.lavorato(fatica, s.ora); return x.aggiorna(s) }
prova(fresco(S(ora: zero, calore: .normale, inCarica: true, lungo: true), fatica: 120) == .lento, "in carica e al lavoro: un passo in meno")
prova(fresco(S(ora: zero, calore: .normale, inCarica: true)) == .libero, "in carica ma fermo: libero")
prova(fresco(S(ora: zero, calore: .normale, risparmio: true, lungo: true)) == .lento, "risparmio energetico")
prova(fresco(S(ora: zero, calore: .normale, modo: .fresco, lungo: true)) == .lento && fresco(S(ora: zero, calore: .normale, modo: .fresco)) == .regolare, "Fresco")
prova(fresco(S(ora: zero, calore: .caldo, modo: .massima, lungo: true)) == .moltoLento && fresco(S(ora: zero, calore: .tiepido, modo: .massima, lungo: true)) == .libero && fresco(S(ora: zero, calore: .critico, modo: .massima, lungo: true)) == .fermo, "Massima")
// ---- calore
prova(fresco(S(ora: zero, calore: .caldo, lungo: true)) >= .lento, "caldo")
prova(fresco(S(ora: zero, calore: .critico, lungo: true)) == .fermo && fresco(S(ora: zero, calore: .critico)) == .moltoLento, "critico: il video aspetta, la chat risponde")
r = Ritmo(); r.aggiorna(S(ora: t(0), calore: .normale, lungo: true))
let sale = r.aggiorna(S(ora: t(10), calore: .tiepido, lungo: true))
prova(sale == .lento, "appena sale rallenta prima di diventare caldo")
// ---- stati che oscillano ogni 20 secondi: il passo non balla
r = Ritmo(); passi = []
for i in 0..<120 { passi.append(r.aggiorna(S(ora: t(Double(i) * 20), calore: i % 2 == 0 ? .tiepido : .caldo, lungo: true))) }
let cambi = zip(passi, passi.dropFirst()).filter { $0 != $1 }.count
prova(cambi <= 2, "calore che oscilla: \(cambi) cambi di passo")
r = Ritmo(); passi = []
for i in 0..<120 { passi.append(r.aggiorna(S(ora: t(Double(i) * 20), calore: .tiepido, inCarica: i % 2 == 0, risparmio: i % 3 == 0, lungo: true))) }
prova(zip(passi, passi.dropFirst()).filter { $0 != $1 }.count <= 3, "cavo che va e viene: il passo non balla")
// ---- da fermo si esce appena il calore scende, ma pianissimo
r = Ritmo(); r.aggiorna(S(ora: t(0), calore: .critico, lungo: true))
prova(r.aggiorna(S(ora: t(5), calore: .caldo, lungo: true)) == .moltoLento, "dopo il critico riparte pianissimo")
prova(r.aggiorna(S(ora: t(100), calore: .normale, lungo: true)) == .moltoLento, "e resta piano finche' non e' tranquillo")
// ---- orologio spostato indietro: niente numeri assurdi
r = Ritmo(); r.lavorato(100, t(1000)); prova(r.fatica(t(0)) <= 100, "orologio indietro"); r.lavorato(-5, t(1001)); prova(r.fatica(t(1001)) >= 0, "secondi negativi")
// ---- pause crescenti e limitate
for (a, b) in zip(Ritmo.Passo.allCases, Ritmo.Passo.allCases.dropFirst()) {
    prova(a.pausa < b.pausa && a.riposo(dopo: 20) < b.riposo(dopo: 20) && a.respiro(fotogramma: 0.2) < b.respiro(fotogramma: 0.2), "pause crescenti \(a.nome) < \(b.nome)")
}
prova(Ritmo.Passo.allCases.allSatisfy { $0.pausa < 1 && $0.riposo(dopo: 9999) <= 20 && $0.respiro(fotogramma: 99) <= 1 && $0.respiro(fotogramma: -1) == 0 }, "pause limitate")
prova(Ritmo.Passo.libero.riposo(dopo: 60) == 0 && Ritmo.Passo.libero.respiro(fotogramma: 1) == 0, "libero = nessuna pausa")

// ---- aspettare che si raffreddi
var orologio = 0.0
let a1 = try await Raffreddamento.aspetta(critico: { orologio < 42 }, dorme: { orologio += $0 })
prova(a1 == 45, "aspetta finche' scende: \(a1)")
orologio = 0
let a2 = try await Raffreddamento.aspetta(critico: { orologio < 4000 }, dorme: { orologio += $0 })
prova(a2 == 4000, "a calore critico non riparte da sola dopo dieci minuti: \(a2)")
// ---- batteria
prova(Riserva.bassa(0.19, inCarica: false) && !Riserva.bassa(0.20, inCarica: false) && !Riserva.bassa(0.05, inCarica: true) && !Riserva.bassa(nil, inCarica: false), "sotto il 20% senza carica si aspetta")
prova(Riserva.frase(0.19).contains("19%"), "la frase dice il valore vero")
let lavoro = Task { try await Raffreddamento.aspetta(ogni: 0.01, critico: { true }, dorme: { try await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }) }
try await Task.sleep(nanoseconds: 50_000_000); lavoro.cancel()
do { _ = try await lavoro.value; prova(false, "Ferma ignorato") } catch { prova(error is CancellationError, "Ferma durante l'attesa") }

// ---- diario
func risposta(_ letti: Int, _ riusati: Int, _ scritti: Int, _ lettura: Double, _ scrittura: Double, _ riposo: Double?) -> MisuraRisposta {
    var m = MisuraRisposta(); m.tokenDomanda = letti; m.tokenRiusati = riusati; m.tokenRisposta = scritti; m.secondiLettura = lettura; m.secondiScrittura = scrittura; m.secondiRiposo = riposo; return m
}
var d = DiarioCalore()
prova(d.riassunto.contains("Nessun video"), "diario vuoto")
let provvisorio = UUID(), vero = UUID()
d.apri(provvisorio, calore: .normale, batteria: 0.80, inCarica: false, ora: t(0))
d.caricato()
d.risposta(risposta(1000, 0, 200, 4, 24, 4), modello: "Bonsai 2 9B")
d.segna(calore: .tiepido, batteria: 0.79, inCarica: false, ora: t(60))
d.risposta(risposta(700, 300, 40, 2, 5, nil), modello: "Bonsai 2 9B")
d.segna(calore: .tiepido, batteria: 0.79, inCarica: false, ora: t(120))
d.chiudi(ora: t(120), riuscito: true, nuovo: vero, scritto: true)
d.risposta(risposta(9, 0, 9, 1, 1, nil), modello: "2B")        // fuori da un video: non si conta
d.apri(vero, calore: .tiepido, batteria: 0.70, inCarica: false, ora: t(5000))   // il rendering, piu' tardi: stesso video
d.rendering(0.2); d.riposato(0.02)
d.segna(calore: .caldo, batteria: 0.68, inCarica: false, ora: t(5300))
d.chiudi(ora: t(5300), riuscito: true, girato: true)
let v = d.video[0]
prova(d.video.count == 1 && v.id == vero && v.scritto && v.girato && !v.interrotto && d.aperto == nil, "un video solo, scritto e girato")
prova(v.letti == 1700 && v.riusati == 300 && v.scritti == 240 && v.chiamate == 2 && v.caricamenti == 1, "token")
prova(v.secondiAI == 31 && v.secondiScrittura == 25 && abs(v.secondiRiposo - 4.02) < 1e-9, "tempi senza le pause: \(v.secondiAI) \(v.secondiScrittura)")
prova(v.stati == [60, 360, 0, 0] && v.caloreInizio == .normale && v.caloreFine == .caldo && v.caloreMassimo == .caldo, "minuti in ogni stato, senza il tempo tra scrittura e rendering: \(v.stati)")
prova(abs((v.batteria ?? 0) - 3) < 1e-6, "batteria: \(v.batteria ?? -1)")
prova(DiarioCalore.riga(v).contains("batteria -3%") && DiarioCalore.riga(v).contains("da normale a caldo"), DiarioCalore.riga(v))
prova(d.confronto.contains { $0.contains("Un solo modello") }, "un solo modello: lo dice")
// interrotto: l'app si chiude a meta', al riavvio resta quello che era misurato e non entra nei confronti
let perso = UUID()
d.apri(perso, lungo: true, calore: .normale, batteria: nil, inCarica: true, ora: t(9000))
d.risposta(risposta(500, 0, 100, 1, 10, nil), modello: "Qwen3.5 2B")
d.segna(calore: .normale, batteria: nil, inCarica: true, ora: t(9030))
var d2 = try JSONDecoder().decode(DiarioCalore.self, from: JSONEncoder().encode(d)); d2.riapre()
prova(d2.aperto == nil && d2.video.last?.interrotto == true && d2.video.last?.scritti == 100 && d2.video.last?.fine == nil, "interrotto")
prova(d2.confronto.count == 3 && !d2.confronto.contains { $0.contains("2B") }, "un interrotto non entra nel confronto: \(d2.confronto)")
prova(d2.video.last.map(DiarioCalore.riga)?.contains("in carica") == true && d2.video.last.map(DiarioCalore.riga)?.contains("interrotto") == true, "riga dell'interrotto")
// due modelli
let altro = UUID()
d2.apri(altro, calore: .normale, batteria: 0.5, inCarica: false, ora: t(10_000))
d2.risposta(risposta(900, 0, 220, 1, 11, nil), modello: "Qwen3.5 2B"); d2.segna(calore: .normale, batteria: 0.5, inCarica: false, ora: t(10_020))
d2.chiudi(ora: t(10_020), riuscito: true, scritto: true)
prova(d2.confronto.contains { $0.hasPrefix("Bonsai 2 9B, Short (1)") && $0.contains("AI 31 s") } && d2.confronto.contains { $0 == "Velocita' di Bonsai 2 9B: scrive 9.6 token al secondo (1 video)" } && d2.confronto.contains { $0.hasPrefix("Qwen3.5 2B, Short (1)") && $0.contains("AI 12 s") && $0.contains("caldo in 0 su 1") } && d2.confronto.contains { $0.hasPrefix("Velocita' di Qwen3.5 2B: scrive 20.0") } && !d2.confronto.contains { $0.contains("solo modello") }, "confronto: \(d2.confronto)")
// canale in piu' lingue: copione al 9B e traduzioni al 2B. Il video conta, col nome giusto, e la velocita' resta divisa
var misto = DiarioCalore()
for i in 0..<5 {
    let u = UUID(), o = Double(i) * 1000
    misto.apri(u, calore: .normale, batteria: 0.8, inCarica: false, ora: t(o))
    misto.risposta(risposta(900, 0, 200, 2, 20, nil), modello: "Bonsai 2 9B")
    for _ in 0..<3 { misto.risposta(risposta(300, 0, 300, 1, 10, nil), modello: "Qwen3.5 2B", semplice: true) }   // piu' parole del copione
    misto.segna(calore: .tiepido, batteria: 0.79, inCarica: false, ora: t(o + 60)); misto.chiudi(ora: t(o + 60), riuscito: true, scritto: true, girato: true)
}
prova(misto.confronto.contains { $0.hasPrefix("Bonsai 2 9B + Qwen3.5 2B per le traduzioni, Short (5)") && $0.contains("batteria -1%") } && misto.confronto.contains { $0.contains("Bonsai 2 9B: scrive 10.0 token") }
      && misto.confronto.contains { $0.contains("Qwen3.5 2B: scrive 30.0 token") } && !misto.confronto.contains { $0.contains("prossimo") || $0.contains("solo modello") }, "video misti: \(misto.confronto)")
// solo girato (scritto altrove): lo dice, senza promettere numeri
var girato = DiarioCalore(); girato.apri(UUID(), calore: .normale, batteria: nil, inCarica: false, ora: t(0)); girato.rendering(3); girato.chiudi(ora: t(9), riuscito: true, girato: true)
prova(girato.confronto.count == 1 && girato.confronto[0].contains("solo girati"), "solo girato: \(girato.confronto)")
// i posti dietro alle figure: tempo e numero nel rapporto, e un diario di prima si legge ancora
var coiPosti = DiarioCalore(); coiPosti.apri(UUID(), calore: .normale, batteria: nil, inCarica: false, ora: t(0)); coiPosti.posti(40, disegnati: 3); coiPosti.posti(7, disegnati: 3); coiPosti.chiudi(ora: t(60), riuscito: true)
var senzaPosti = DiarioCalore(); senzaPosti.apri(UUID(), calore: .caldo, batteria: nil, inCarica: false, ora: t(0)); senzaPosti.posti(4, disegnati: 0); senzaPosti.chiudi(ora: t(9), riuscito: true)
prova(coiPosti.riassunto.contains("posti 47 s (3 disegnati)") && senzaPosti.riassunto.contains("posti 4 s (fatti dal motore)") && !girato.riassunto.contains("posti"), "posti nel rapporto: \(coiPosti.riassunto)")
let diPrima = String(decoding: try! JSONEncoder().encode(girato), as: UTF8.self)
prova(!diPrima.contains("secondiPosti") && (try? JSONDecoder().decode(DiarioCalore.self, from: Data(diPrima.utf8)))?.video.first?.secondiPosti == nil && (try? JSONDecoder().decode(DiarioCalore.self, from: JSONEncoder().encode(coiPosti)))?.video.first?.posti == 3, "posti: i diari vecchi si leggono")
// app ferma per ore, tetto dei video, un altro video aperto sopra
d2.apri(UUID(), calore: .normale, batteria: 0.9, inCarica: false, ora: t(20_000)); d2.segna(calore: .normale, batteria: 0.9, inCarica: false, ora: t(40_000))
prova(d2.video.last?.minuti == 0, "le ore con l'app ferma non si contano")
for i in 0..<60 { d2.apri(UUID(), calore: .normale, batteria: nil, inCarica: false, ora: t(50_000 + Double(i))) }
prova(d2.video.count == DiarioCalore.massimo && d2.video.dropLast().allSatisfy { $0.interrotto || $0.fine != nil }, "tetto e uno aperto alla volta")

// ---- modello giusto
let GB = 1_073_741_824.0
func scegli(_ g: Double, _ disco: Set<ModelTier>, mano: ModelTier? = nil, caricato: ModelTier? = nil, semplice: Bool = false, blocco: String? = nil) -> ModelTier? {
    SceltaModello.decidi(.init(liberi: Int64(g * GB), sulTelefono: disco, aMano: mano, regime: .adesso(.automatico, .normale, risparmio: false), bloccato: blocco, caricato: caricato, semplice: semplice))?.livello
}
let due: Set<ModelTier> = [.q2b, .q9b]
prova(scegli(5, due) == .q9b && scegli(5, due, caricato: .q9b, semplice: true) == .q2b && scegli(5, due, caricato: .q2b, semplice: true) == .q2b, "passi semplici al 2B")
prova(scegli(5, due, caricato: .q2b) == .q9b, "poi il copione torna al 9B")
prova(scegli(5, due, mano: .q9b, caricato: .q9b, semplice: true) == .q9b, "scelto a mano: sempre quello")
prova(scegli(5, [.q9b], semplice: true) == .q9b && scegli(5, [.q2b], semplice: true) == .q2b && scegli(5, [.q2b]) == .q2b, "un modello solo: funziona uguale")
func scegliInGruppo(_ c: ModelTier?, semplice: Bool = false, gruppo: Bool = true, mano: ModelTier? = nil) -> ModelTier? {
    SceltaModello.decidi(.init(liberi: Int64(5 * GB), sulTelefono: due, aMano: mano, regime: .adesso(.automatico, .normale, risparmio: false), caricato: c, semplice: semplice, gruppoSemplice: gruppo))?.livello
}
var inMemoria: ModelTier? = .q9b, carichi = 0
func chiede(semplice: Bool, gruppo: Bool = true) { let x = scegliInGruppo(inMemoria, semplice: semplice, gruppo: gruppo); if x != inMemoria { carichi += 1; inMemoria = x } }
chiede(semplice: false)      // chat prima che il 2B sia caricato: risponde il 9B che c'e' gia'
prova(carichi == 0, "gruppo appena iniziato: la chat non cambia modello")
for _ in 0..<3 { chiede(semplice: true); chiede(semplice: false) }; chiede(semplice: true)
prova(carichi == 1 && inMemoria == .q2b, "chat in mezzo alle traduzioni: un cambio solo, \(carichi)")
chiede(semplice: false, gruppo: false)
prova(carichi == 2 && inMemoria == .q9b, "finite le traduzioni torna il 9B")
prova(scegliInGruppo(nil) == .q2b && scegliInGruppo(.q2b, mano: .q9b) == .q9b, "gruppo: memoria vuota al 2B, scelto a mano sempre quello")

// ---- RitmoVivo vero, con telefono finto: modelli importati e attesa a calore critico
RitmoVivo.apri(UUID())
try await PassoAI.$lungo.withValue(true) {
    RitmoVivo.lavorato(da: Date().addingTimeInterval(-2), modello: "Mio modello")
    let prima = Date(); try await RitmoVivo.riposa()
    prova(Date().timeIntervalSince(prima) >= 0.25, "modello importato: riposo tra le risposte")
}
let imp = RitmoVivo.diario.video.last!, rigaImp = DiarioCalore.riga(imp)
prova(imp.chiamate == 1 && imp.secondiAI >= 2 && imp.modello == "Mio modello" && imp.secondiRiposo > 0.2, "modello importato nel diario: \(imp)")
prova(rigaImp.contains("parole non misurate con questo modello, 1 domande") && !rigaImp.contains("scritti 0"), "riga: \(rigaImp)")
RitmoVivo.lavorato(da: Date().addingTimeInterval(-2), modello: "Mio modello")      // in chat: non va nel diario del video
prova(RitmoVivo.diario.video.last?.chiamate == 1, "la chat non entra nel diario")
RitmoVivo.chiudi(riuscito: true, scritto: true)
prova(RitmoVivo.diario.confronto.contains { $0.contains("Mio modello, Short (1)") } && RitmoVivo.diario.confronto.contains { $0.contains("non misurate") }, "confronto importato: \(RitmoVivo.diario.confronto)")
// SceneRenderer: il costo del fotogramma si prende prima dell'attesa
let disegno = (try? String(contentsOfFile: "CanaliAI/Render/SceneRenderer.swift", encoding: .utf8)) ?? ""
if let a = disegno.range(of: "let costo = Date().timeIntervalSince(partenza)"), let b = disegno.range(of: "RitmoVivo.pronto()"), let c = disegno.range(of: "RitmoVivo.fotogramma(costo)") {
    prova(a.upperBound < b.lowerBound && b.upperBound < c.lowerBound, "l'attesa non e' rendering")
} else { prova(false, "SceneRenderer: costo del fotogramma") }
print(male == 0 ? "fresco: tutte e \(fatte) le prove riuscite" : "fresco: \(male) male su \(fatte)")
exit(male == 0 ? 0 : 1)
