import Foundation

// Ritmo del chip, attesa a calore critico, diario del calore e scelta del modello, con orologio e temperature finti.
// Compilare insieme a Agents/{ModelTier,FastGeneration,LLMEngine}.swift e Store/{Ritmo,RitmoVivo,DiarioCalore,PrimoPiano,PermessoGPU}.swift.
// Il telefono finto che serve a RitmoVivo.
enum Livelli { nonisolated(unsafe) static var calore = Calore.normale; nonisolated(unsafe) static var modo = ModoPrestazioni.automatico }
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
prova(d2.video.count == DiarioCalore.massimo && d2.aperto == d2.video.last?.id, "tetto dei video")
d2.riapre(); prova(d2.aperto == nil && d2.video.allSatisfy { $0.interrotto || $0.fine != nil }, "all'avvio non resta aperto niente")
// due lavori incrociati: A aspetta che il telefono si raffreddi, intanto si scrive B. Ognuno il suo, e nessuno chiude l'altro
func incrocio(_ f: (inout DiarioCalore, UUID, UUID) -> Void) -> (a: MisuraVideo, b: MisuraVideo) {
    var d = DiarioCalore(); let a = UUID(), b = UUID()
    d.apri(a, calore: .caldo, batteria: 0.8, inCarica: false, ora: t(0)); d.apri(b, calore: .caldo, batteria: 0.8, inCarica: false, ora: t(60))
    f(&d, a, b); return (d.video[0], d.video[1])
}
let girati = incrocio { d, a, b in
    d.disegnato(4, in: b); d.segna(calore: .tiepido, batteria: 0.76, inCarica: false, ora: t(300), fermi: [a]); d.chiudi(ora: t(300), riuscito: true, scritto: true, in: b)
    d.rendering(300, in: a); d.segna(calore: .tiepido, batteria: 0.75, inCarica: false, ora: t(600), in: a); d.chiudi(ora: t(600), riuscito: true, girato: true, in: a)
}
prova(!girati.a.interrotto && girati.a.girato && girati.a.secondiRendering == 300 && girati.a.disegniFatti == nil && !girati.b.interrotto && girati.b.scritto && girati.b.disegniFatti == 4 && girati.b.secondiRendering == 0, "A aspetta mentre si scrive B: tutti e due giusti: \(DiarioCalore.riga(girati.a)) | \(DiarioCalore.riga(girati.b))")
prova(abs((girati.a.batteria ?? 0) - 1) < 1e-6 && abs((girati.b.batteria ?? 0) - 4) < 1e-6, "la batteria la consuma chi lavora, non chi aspetta: \(girati.a.batteria ?? -1) \(girati.b.batteria ?? -1)")
let fermati = incrocio { d, a, b in
    d.chiudi(ora: t(90), riuscito: false, perche: "fermato da te", in: a); d.disegnato(4); d.disegnato(9, in: a); d.chiudi(ora: t(300), riuscito: true, scritto: true, in: b)
}
prova(fermati.a.perche == "fermato da te" && fermati.a.disegniFatti == nil && !fermati.b.interrotto && fermati.b.disegniFatti == 4, "fermato A mentre si scrive B: B resta intero")
// un diario scritto prima, con un video rimasto aperto
let vecchioId = UUID(), vecchio = String(decoding: try JSONEncoder().encode(girato), as: UTF8.self).replacingOccurrences(of: #""video":["#, with: "\"aperto\":\"\(girato.video[0].id)\",\"ultimaBatteria\":0.5,\"video\":[")
var diVecchio = try JSONDecoder().decode(DiarioCalore.self, from: Data(vecchio.utf8)); _ = vecchioId; diVecchio.riapre()
prova(diVecchio.aperto == nil && diVecchio.video[0].perche == "l'app si e' chiusa", "diario di prima, chiuso a meta': \(diVecchio.video[0])")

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
if let a = disegno.range(of: "let costo = Date().timeIntervalSince(partenza)"), let b = disegno.range(of: "overlay.riposa("), let c = disegno.range(of: "RitmoVivo.fotogramma(costo)") {
    prova(a.upperBound < b.lowerBound && b.upperBound < c.lowerBound, "l'attesa non e' rendering")
} else { prova(false, "SceneRenderer: costo del fotogramma") }

// ---- prima di un lavoro pesante si aspetta che il telefono non sia caldo
/// Il calore minuto per minuto (un campione ogni 10 s): quanti secondi si e' aspettato prima di partire. nil = non e' partito.
func attesa(_ a: inout AttesaFresco, massima: Bool = false, _ calori: [Calore]) -> Double? {
    var s = 0.0
    for (i, c) in calori.enumerated() { if a.guarda(c, i == 0 ? 0 : 10, massima: massima) == .no { return s }; s += 10 }
    return nil
}
func ripeti(_ c: Calore, _ minuti: Double) -> [Calore] { Array(repeating: c, count: Int(minuti * 6)) }
var f = AttesaFresco()
prova(attesa(&f, [.normale]) == 0 && attesa(&f, [.tiepido]) == 0, "fresco o tiepido: si parte subito, da tiepido ci pensano le pause")
f = .init(); prova(attesa(&f, ripeti(.caldo, 5) + ripeti(.tiepido, 5)) == 350 && !f.soloIlMeglio(.tiepido), "caldo: si aspetta che scenda, e un minuto ancora")
f = .init(); prova(attesa(&f, ripeti(.caldo, 5) + [.normale]) == 300, "tornato fresco: si riparte subito")
f = .init(); prova(attesa(&f, ripeti(.caldo, 5) + ripeti(.tiepido, 0.5) + ripeti(.caldo, 1) + ripeti(.tiepido, 2)) == 440, "risale mentre si assesta: il minuto ricomincia")
f = .init(); prova(attesa(&f, ripeti(.caldo, 90)) == AttesaFresco.massimo && f.insiste == .tempo && f.soloIlMeglio(.caldo) && !f.scotta(.caldo), "sempre caldo: dopo mezz'ora si va piano, solo con le cose piu' importanti")
prova(attesa(&f, [.caldo]) == 0, "e per ogni pezzo dopo non si aspetta un'altra mezz'ora")
prova(f.guarda(.tiepido, 0) == .no && f.insiste == .no && !f.soloIlMeglio(.tiepido) && f.guarda(.caldo, 0) == .no && f.soloIlMeglio(.caldo), "sceso e poi risalito: la mezz'ora era per tutto il video, si va piano")
f = .init(); _ = attesa(&f, ripeti(.caldo, 5) + [.normale]); prova(f.guarda(.caldo, 0) == .caldo && f.scotta(.caldo), "tempo ne resta: risalito, si aspetta di nuovo")
f = .init(); var totale = 0.0; for _ in 0..<10 { totale += attesa(&f, ripeti(.caldo, 28) + ripeti(.tiepido, 3)) ?? .infinity; _ = f.guarda(.tiepido, 0) }
prova(totale <= AttesaFresco.massimo + 10 && f.guarda(.caldo, 0) == .no && f.soloIlMeglio(.caldo), "si raffredda e si riscalda a ogni pezzo: mezz'ora in tutto, non a ogni pezzo: \(totale)")
prova(f.guarda(.critico, 10) == .critico && f.guarda(.caldo, 10) == .no, "tempo finito: a critico ci si ferma lo stesso, poi non si ricomincia ad aspettare")
f = .init(); prova(attesa(&f, ripeti(.critico, 300)) == nil && f.scotta(.critico, massima: true), "critico: fermo sempre, anche dopo ore e anche in Massima")
f = .init(); _ = f.guarda(.caldo, 0); f.vaiAvanti(.caldo)
prova(f.guarda(.caldo, 0) == .no && !f.scotta(.caldo) && !f.soloIlMeglio(.caldo), "vai avanti adesso: si riparte, e si fa tutto")
prova(f.guarda(.tiepido, 0) == .no && f.guarda(.normale, 0) == .no && f.guarda(.caldo, 0) == .no && !f.soloIlMeglio(.caldo), "vai avanti adesso vale per tutto il video, anche se in mezzo si raffredda")
prova(f.guarda(.critico, 0) == .critico && f.insiste == .no, "poi critico: ci si ferma lo stesso")
f.vaiAvanti(.critico); prova(f.guarda(.critico, 0) == .critico && f.scotta(.critico), "vai avanti adesso a critico non vale")
prova(f.guarda(.caldo, 0) == .caldo, "sceso da critico a caldo: quello deciso prima non vale piu'")
f = .init(); prova(f.guarda(.caldo, 0, massima: true) == .no, "Massima: a caldo non si aspetta, l'ha scelto la persona")
prova(AttesaFresco.frase(.no, attesi: 0, dove: nil) == nil && AttesaFresco.frase(.caldo, attesi: 190, dove: "figura 2 di 5")!.contains("figura 2 di 5") && AttesaFresco.frase(.caldo, attesi: 190, dove: nil)!.contains("3 min") && AttesaFresco.frase(.critico, attesi: 0, dove: nil)!.contains("aspetto"), "la scritta dice che riposa, da quanto e a che punto e'")
// pause fra un pezzo pesante e l'altro: gia' da tiepido
let P = Ritmo.Passo.self
prova(P.regolare.pesante(.normale, .automatico) == .regolare && P.regolare.pesante(.tiepido, .automatico) == .lento && P.moltoLento.pesante(.tiepido, .automatico) == .moltoLento && P.libero.pesante(.tiepido, .massima) == .libero, "pezzi pesanti: da tiepido si va gia' lenti")
prova(P.lento.fiato(dopo: 40) == 16 && P.moltoLento.fiato(dopo: 40) == 32 && P.libero.fiato(dopo: 40) == 0 && P.fermo.fiato(dopo: 9999) == 90 && P.lento.fiato(dopo: -5) == 0, "respiro in proporzione al disegno, mai piu' di un minuto e mezzo")
prova(zip(P.allCases, P.allCases.dropFirst()).allSatisfy { $0.fiato(dopo: 30) < $1.fiato(dopo: 30) } && P.allCases.allSatisfy { $0 == .libero || $0.fiato(dopo: 60) > $0.riposo(dopo: 60) }, "respiri crescenti, e piu' lunghi che fra due risposte")
// il cavo
prova(Riserva.consiglio(0.92, inCarica: true, colMac: false, daSolo: false)?.contains("92%") == true, "in carica e quasi piena: si dice")
prova(Riserva.consiglio(0.5, inCarica: true, colMac: false, daSolo: false) == nil && Riserva.consiglio(0.92, inCarica: false, colMac: false, daSolo: false) == nil && Riserva.consiglio(nil, inCarica: true, colMac: false, daSolo: false) == nil, "batteria a meta', senza cavo o non misurata: niente")
prova(Riserva.consiglio(0.92, inCarica: true, colMac: true, daSolo: false) == nil && Riserva.consiglio(0.92, inCarica: true, colMac: false, daSolo: true) == nil, "col Mac il cavo serve, e di notte nessuno legge")

// ---- il rapporto: disegni, motivi, chi ha montato, perche' si e' interrotto
var g = DiarioCalore(); let vid = UUID()
g.apri(vid, calore: .normale, batteria: nil, inCarica: false, ora: t(0))
g.disegnato(3); g.saltato("telefono caldo"); g.saltato("telefono caldo"); g.saltato("memoria poca"); g.disegno(secondi: 200); g.disegno(secondi: 100); g.atteso(120)
g.chiudi(ora: t(900), riuscito: true, scritto: true); g.montato(vid, telefono: 2, mac: 3)
let rg = DiarioCalore.riga(g.video[0])
prova(rg.contains("disegni 3 fatti, 3 saltati (telefono caldo: 2, memoria poca: 1)") && rg.contains("tempo di disegno") && rg.contains("fermo per il caldo"), rg)
prova(rg.contains("montato da tutti e due (atti: telefono 2, Mac 3)"), rg)
g.montato(vid, telefono: 5, mac: 0); prova(DiarioCalore.riga(g.video[0]).contains("montato dal telefono"), "solo telefono")
g.montato(vid, telefono: 0, mac: 1); prova(DiarioCalore.riga(g.video[0]).contains("montato dal Mac"), "solo Mac")
g.apri(vid, calore: .caldo, batteria: nil, inCarica: false, ora: t(1000)); g.chiudi(ora: t(1100), riuscito: false, perche: DiarioCalore.perche(fermato: true, detto: nil))
prova(DiarioCalore.riga(g.video[0]).contains("interrotto: fermato da te"), DiarioCalore.riga(g.video[0]))
g.apri(vid, calore: .caldo, batteria: nil, inCarica: false, ora: t(1200)); g.chiudi(ora: t(1300), riuscito: true); prova(!DiarioCalore.riga(g.video[0]).contains("interrotto"), "ripreso e finito: non e' piu' interrotto")
g.apri(vid, calore: .caldo, batteria: nil, inCarica: false, ora: t(1400)); g.riapre(); prova(DiarioCalore.riga(g.video[0]).contains("l'app si e' chiusa"), "app chiusa a meta'")
let D = { (s: String?) in DiarioCalore.perche(fermato: false, detto: s) }
prova(D("Fermato prima della fine: gli atti restano") == "fermato da te" && D("La memoria libera non basta") == "memoria poca" && D("Il Mac non e' ancora pronto") == "aspetta il Mac" && D("Nelle fonti non trovo i vulcani") == "le fonti non bastano" && D(nil) == "motivo non registrato", "motivi in parole fisse")
prova(D("la macchina da cucire non si disegna") == "errore" && D("il disegnatore si e' fermato sulla macchina") == "errore", "mai l'argomento, e una macchina non e' il Mac")
// le misure di prima non hanno i campi nuovi
prova({ var v = g.video[0]; v.perche = nil; v.disegniFatti = nil; v.disegniSaltati = nil; v.secondiDisegno = nil; v.secondiAttesa = nil; v.attiTelefono = nil; v.attiMac = nil
    guard let d = try? JSONEncoder().encode(v), !String(decoding: d, as: UTF8.self).contains("disegni"), let r = try? JSONDecoder().decode(MisuraVideo.self, from: d) else { return false }
    return r == v && !DiarioCalore.riga(r).contains("disegni") && !DiarioCalore.riga(r).contains("montato") }(), "una misura di prima si legge ancora")

// ---- dal vivo: si aspetta, si vede dove, si va avanti, si ferma
func traPoco(_ s: Double, _ f: @escaping @Sendable () -> Void) { Task.detached { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)); f() } }
RitmoVivo.apri(UUID()); Livelli.calore = .caldo
prova(RitmoVivo.daFermare && !RitmoVivo.soloIlMeglio, "caldo: da fermare")
final class Visto: @unchecked Sendable { var s: String?, avanti = false }; let V = Visto()
traPoco(0.5) { V.s = RitmoVivo.attesa; V.avanti = RitmoVivo.puoAndareAvanti; Livelli.calore = .normale }
var da = Date(); try await RitmoVivo.fresco("figura 2 di 5")
prova(Date().timeIntervalSince(da) > 1 && V.s?.contains("figura 2 di 5") == true && V.avanti && RitmoVivo.attesa == nil, "aspetta finche' scende, e si vede: \(V.s ?? "-")")
prova((RitmoVivo.diario.video.last?.secondiAttesa ?? 0) >= 1, "l'attesa finisce nel diario")
Livelli.calore = .caldo; traPoco(0.5) { RitmoVivo.vaiAvanti() }
da = Date(); try await RitmoVivo.fresco(); prova(Date().timeIntervalSince(da) < 5 && Livelli.calore == .caldo && !RitmoVivo.daFermare, "vai avanti adesso: riprende da caldo")
try await RitmoVivo.fresco(); prova(true, "e il pezzo dopo non si ferma")
RitmoVivo.ricomincia(); prova(RitmoVivo.daFermare, "Rifallo: si aspetta di nuovo")
Livelli.calore = .critico; traPoco(0.5) { V.avanti = RitmoVivo.puoAndareAvanti; RitmoVivo.vaiAvanti() }; traPoco(3) { Livelli.calore = .normale }
da = Date(); try await RitmoVivo.fresco(); prova(Date().timeIntervalSince(da) >= 2.9 && !V.avanti, "a critico il tasto non c'e' e non vale")
Livelli.calore = .caldo; traPoco(0.5) { RitmoVivo.fermaAttesa() }; da = Date()
do { try await RitmoVivo.fresco(); prova(false, "Ferma") } catch { prova(error is CancellationError && RitmoVivo.attesa == nil && RitmoVivo.fermata(da: da), "Ferma: smette come un lavoro annullato") }
let annullato = Task { try await RitmoVivo.fresco() }; traPoco(0.3) { annullato.cancel() }
do { try await annullato.value; prova(false, "annullato") } catch { prova(error is CancellationError && RitmoVivo.attesa == nil, "annullato mentre aspetta: finisce subito, la scritta sparisce") }
Livelli.modo = .massima; prova(!RitmoVivo.daFermare, "Massima non aspetta"); Livelli.modo = .automatico
RitmoVivo.apri(UUID()); prova(RitmoVivo.daFermare, "video nuovo: si ricomincia ad aspettare")
Livelli.calore = .tiepido; da = Date(); let riposati = try await RitmoVivo.fiato(dopo: 1)
prova(riposati >= 0.3 && Date().timeIntervalSince(da) >= 0.3, "da tiepido un respiro dopo ogni pezzo: \(riposati)")
// due pezzi dello stesso video che aspettano insieme: il tempo e' uno solo, e lo schermo resta acceso finche' aspetta l'ultimo
let insieme = UUID(), altroVideo = UUID()
await SchermoAcceso.imposta("AI", false)
try await RitmoVivo.$video.withValue(insieme) {
    Livelli.calore = .caldo; RitmoVivo.apri(insieme); let da = Date()
    traPoco(5) { Task { @MainActor in V.avanti = SchermoAcceso.acceso }; Livelli.calore = .normale }
    async let a: Void = RitmoVivo.fresco("a"), b: Void = RitmoVivo.fresco("b"); _ = try await (a, b)
    let veri = Date().timeIntervalSince(da), detti = RitmoVivo.diario.video.last { $0.id == insieme }?.secondiAttesa ?? 0
    prova(detti > 3 && detti <= veri + 0.1, "due attese insieme si contano una volta: \(detti) su \(veri)")
    try? await Task.sleep(nanoseconds: 200_000_000)
    let acceso = await SchermoAcceso.acceso
    prova(V.avanti && !acceso, "schermo acceso mentre si aspetta, e dopo no")
}
// un altro video comincia mentre il primo aspetta: ognuno ha la sua mezz'ora e il suo "vai avanti"
RitmoVivo.$video.withValue(altroVideo) { Livelli.calore = .caldo; RitmoVivo.apri(altroVideo); RitmoVivo.vaiAvanti(); prova(!RitmoVivo.scotta, "vai avanti per l'altro") }
RitmoVivo.$video.withValue(insieme) { prova(RitmoVivo.scotta, "ma non per il primo") }
RitmoVivo.$video.withValue(altroVideo) { RitmoVivo.chiudi(riuscito: true, girato: true) }
RitmoVivo.$video.withValue(RitmoVivo.nessuno) { RitmoVivo.disegnato(7) }
RitmoVivo.$video.withValue(insieme) { RitmoVivo.disegnato(2); RitmoVivo.chiudi(riuscito: true, scritto: true) }
prova(RitmoVivo.diario.video.first { $0.id == insieme }.map { !$0.interrotto && $0.disegniFatti == 2 } == true, "chiuso l'altro, il primo va avanti; i disegni rifatti dalla scheda non sono suoi")
// tutti e due i modi di girare passano dalla stessa attesa, che lascia libera la chat
for file in ["AppStore", "AppStore+Giro"] { let s = (try? String(contentsOfFile: "CanaliAI/Store/\(file).swift", encoding: .utf8)) ?? ""; prova(s.contains("try await primaDelVideo(colMac:"), "\(file): attesa prima del video") }
Livelli.calore = .normale; RitmoVivo.chiudi(riuscito: false, perche: "errore")
// chi guarda i disegni riprende dopo il caldo, senza perderli
let L3 = (0..<3).map { Sguardo(immagini: [], domanda: "\($0)") }, gruppo = SguardoDiGruppo(L3)
var dette: [String] = [], caldoOra = false
let prima1 = try await gruppo.fai(ferma: { caldoOra ? SguardoDiGruppo.caldo : nil }, guarda: { s in caldoOra = true; return s.domanda }, ogni: { _, _, r in dette.append(r); return nil })
prova(prima1.map(SguardoDiGruppo.siRiprende) == true && dette == ["0"], "caldo mentre guarda: si lascia il posto"); caldoOra = false
let poi1 = try await gruppo.fai(ferma: { nil }, guarda: { $0.domanda }, ogni: { _, _, r in dette.append(r); return nil })
prova(poi1 == nil && dette == ["0", "1", "2"] && !SguardoDiGruppo.siRiprende("iOS vuole indietro la memoria"), "e poi si riprende da quella rimasta; per la memoria no")
print(male == 0 ? "fresco: tutte e \(fatte) le prove riuscite" : "fresco: \(male) male su \(fatte)")
exit(male == 0 ? 0 : 1)
