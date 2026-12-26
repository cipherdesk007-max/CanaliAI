import Foundation

var fatte = 0, male = 0
func prova(_ ok: Bool, _ n: String) { fatte += 1; if !ok { male += 1; print("NO  \(n)") } }
let fm = FileManager.default
let base = fm.temporaryDirectory.appendingPathComponent("consegna-\(UUID().uuidString)")
defer { try? fm.removeItem(at: base) }
let radice = base.appendingPathComponent("Studio", isDirectory: true)

// ---- Studio: la libreria vuole origine e licenza, e guarda dentro ai file
let jpg = Data([0xFF, 0xD8, 0xFF, 0xE0] + [UInt8](repeating: 7, count: 500)), glb = Data("glTF".utf8) + Data(count: 300)
var s = Studio(radice)
prova(s.indice().contains("ancora vuoto"), "vuoto si dice")
func luna(_ licenza: String, _ origine: String = "https://images.nasa.gov/x", autore: String? = "NASA") -> Studio.Voce { .init(tipo: .foto, nome: "Luna piena", file: "x.jpg", origine: origine, licenza: licenza, autore: autore, parole: ["luna", "cielo"]) }
prova(s.aggiungi(jpg, luna("CC BY-NC 4.0")) != nil, "non commerciale fuori")
prova(s.aggiungi(jpg, luna("CC BY-ND 4.0")) != nil, "niente modifiche fuori")
prova(s.aggiungi(jpg, luna("")) != nil && s.aggiungi(jpg, luna("boh")) != nil, "licenza ignota fuori")
prova(s.aggiungi(jpg, luna("CC0", "non so")) != nil, "senza origine fuori")
prova(s.aggiungi(jpg, luna("CC BY 4.0", autore: nil)) != nil, "CC BY vuole l'autore")
prova(s.aggiungi(glb, luna("CC0")) != nil, "un modello col nome di una foto resta fuori")
prova(s.voci.isEmpty, "niente e' entrato per sbaglio")
prova(s.aggiungi(jpg, luna("CC BY 4.0")) == nil && s.voci.count == 1, "foto libera entra")
prova(s.aggiungi(glb, .init(tipo: .modello3D, nome: "Razzo a stadi", file: "r.glb", origine: "app", licenza: "nostra", parole: ["razzo"])) == nil, "modello nostro entra")
prova(s.registra(.init(tipo: .abilita, nome: "Conta i secondi", origine: "app", licenza: "nostra")) == nil, "abilita' registrata")
s = Studio(radice)
prova(s.voci.count == 3 && s.voci[0].credito.contains("images.nasa.gov") && s.voci[0].credito.contains("NASA"), "riaperta: tutto li', con i crediti")
let f = s.file(s.voci[0])!
prova(fm.fileExists(atPath: f.path), "il file c'e'")
var cattiva = s.voci[0]; cattiva.file = "../../fuori.jpg"; prova(s.file(cattiva) == nil, "non si esce dalla cartella")
cattiva.file = nil; cattiva.altrove = "/etc/passwd"; prova(s.file(cattiva) == nil, "ne' con altrove")

// ---- prima qui, poi in rete, poi si crea
let idLuna = s.voci[0].id
prova(s.trova("la luna piena", .foto, rete: true) == .qui(idLuna), "quella che c'e' si usa")
prova(s.trova("gatto pieno di pelo", .foto, rete: true) == .rete(Studio.fonti[.foto]!), "quella che manca si cerca")
prova(s.trova("gatto pieno di pelo", .foto, rete: false) == .crea && s.trova("polmone", .programmino, rete: true) == .crea, "senza rete o senza fonti si crea")
try fm.removeItem(at: f)
prova(s.trova("luna piena", .foto, rete: false) == .crea, "file sparito: non si dice che c'e'")

// ---- una foto dell'utente chiamata per nome
_ = s.aggiungi(jpg, .init(tipo: .foto, nome: "Gatto nero", file: "x.jpg", origine: "utente", licenza: "tua"))
_ = s.aggiungi(jpg, .init(tipo: .foto, nome: "foto", file: "x.jpg", origine: "utente", licenza: "tua"))
prova(s.nominate("fammi uno short sui gatti e usa la foto gatto nero", .foto).map(\.nome) == ["Gatto nero"], "foto per nome")
prova(s.nominate("fammi uno short sul cielo nero e usa una foto", .foto).isEmpty, "nome a meta' non basta")

// ---- indice corto anche con mille cose
for i in 0..<300 { _ = s.registra(.init(tipo: .abilita, nome: "Abilita' con un nome piuttosto lungo numero \(i)", origine: "app", licenza: "nostra")) }
prova(s.indice().count <= 420 && s.indice().contains("Prima usa quello che c'e' qui"), "indice corto: \(s.indice().count)")
prova(s.indice(massimo: 200).count <= 200, "limite rispettato")

// ---- cartella per video
let v = UUID()
s.scrivi(.init(id: v, titolo: "Perché il ghiaccio/galleggia?", testo: ["Prima frase.", "Seconda."], fatti: [("Ghiaccio", "it.wikipedia.org", "https://it.wikipedia.org/wiki/Ghiaccio", "CC BY-SA")], scene: Data("[]".utf8), video: "Videos/a.mp4"))
let c = s.cartella(v)
prova(c?.lastPathComponent.hasPrefix("Perche il ghiaccio galleggia") == true, "nome leggibile: \(c?.lastPathComponent ?? "-")")
prova(Set((try? fm.contentsOfDirectory(atPath: c!.path)) ?? []) == ["testo.txt", "fatti.txt", "scene.json", "dove.txt", "fotogrammi"], "dentro c'e' tutto")
s.scrivi(.init(id: v, titolo: "Titolo nuovo", testo: ["Cambiata."]))
prova(s.cartelleVideo.count == 1, "titolo cambiato, stessa cartella")
prova(s.orfane([v]).isEmpty && s.orfane([]).count == 1, "orfane")
try jpg.write(to: c!.appendingPathComponent("fotogrammi/s1-0.jpg"))
prova(s.togliFotogrammi(v) == 1 && s.cartella(v) != nil, "video pubblicato: via i fotogrammi, resta il resto")
s.togliVideo(v); prova(s.cartelleVideo.isEmpty, "video cancellato, cartella via")
try Data("{rotto".utf8).write(to: radice.appendingPathComponent("Libreria/libreria.json"))
var r = Studio(radice)
prova(r.rotto && r.registra(.init(tipo: .abilita, nome: "x", origine: "app", licenza: "nostra")) != nil && (try? String(contentsOf: radice.appendingPathComponent("Libreria/libreria.json"), encoding: .utf8)) == "{rotto", "elenco rovinato: non ci si scrive sopra")

// ---- fotogrammi guardati: uno per scena, difetto e correzione accanto
func gira(_ x: inout FotogrammiDelVideo, _ durata: Double) { var t = 0.0; while t < durata { if let n = x.vuole(t) { x.tieni(n, t: t) }; t += 0.5 } }
var g = FotogrammiDelVideo(durate: [5, 5, 5])
gira(&g, 15)
prova(g.visti.map(\.scena) == [0, 1, 2], "uno per scena: \(g.visti.map(\.scena))")
var pulito = g; let p1 = pulito.conclude(["tutto a posto"])
prova(p1.visti.allSatisfy { $0.didascalia == "nessun difetto trovato" } && p1.via.isEmpty && FotogrammiDelVideo.riassunto(p1.visti).contains("nessun difetto"), "a posto si dice")
var cieco = g; let p2 = cieco.conclude([FotogrammiDelVideo.nonGuardato])
prova(p2.visti.allSatisfy { $0.didascalia == "non ancora controllato" } && FotogrammiDelVideo.riassunto(p2.visti).contains("non ha risposto"), "se il controllo tace non si dice che e' a posto")
gira(&g, 15)      // rifatto una volta
let fine = g.conclude(["scena 2, trovato: troppo buia", "scena 2 corretta: piu' luce", "rifaccio il video una volta con le correzioni"])
prova(fine.visti.map(\.scena) == [0, 1, 1, 2] && fine.via.count == 2, "prima e dopo solo dove serviva: \(fine.visti.map(\.scena)) \(fine.via)")
prova(fine.visti[1].didascalia == "prima: troppo buia" && fine.visti[2].didascalia == "corretto: piu' luce", "didascalie: \(fine.visti.map(\.didascalia))")
var duro = FotogrammiDelVideo(durate: [5, 5, 5]); gira(&duro, 15); gira(&duro, 15)
let resta = duro.conclude(["scena 1, resta: quasi vuota", "scena 2 corretta: piu' luce", "scena 2, trovato: troppo buia", FotogrammiDelVideo.rifatto, "scena 2, resta: troppo buia", "scena 3, trovato: sfarfallio"]).visti
prova(resta.last { $0.scena == 1 }?.didascalia == "resta: troppo buia; ho provato: piu' luce" && resta.last { $0.scena == 1 }?.sistemato == false, "corretto ma il difetto c'e' ancora: si dice")
prova(resta.last { $0.scena == 0 }?.trovato == "quasi vuota" && resta.last { $0.scena == 2 }?.trovato == "sfarfallio", "i difetti del video finito stanno sul fotogramma finito")
prova(FotogrammiDelVideo.riassunto(resta).contains("3 da riguardare") && !FotogrammiDelVideo.riassunto(resta).contains("corrett"), "riassunto onesto: \(FotogrammiDelVideo.riassunto(resta))")
var lungo = FotogrammiDelVideo(durate: Array(repeating: 6, count: 60)); gira(&lungo, 360); gira(&lungo, 360)
prova(lungo.conclude(["tutto a posto"]).visti.count <= 12, "video lungo: mai piu' di 12")
var strano = FotogrammiDelVideo(durate: [.nan, 0, -1]); gira(&strano, 3); prova(strano.visti.isEmpty, "durate senza senso")
prova(NotaScena.leggi("scena 12, resta: testo tagliato") == .init(scena: 11, trovato: "testo tagliato", resta: true) && NotaScena.leggi("scena x: y") == nil, "note")

// ---- file dell'utente: solo misure
let vis = Visione(esito: .bene, pezzi: [.init(inizio: 0, secondi: 3, movimento: 0.1, luce: 0.05, saturazione: 0.4, scritte: true, viso: 0.5)])
prova(vis.parole(1)?.contains("buia") == true && vis.parole(1)?.contains("viso in primo piano") == true && vis.parole(9) == nil, "cosa si vede: \(vis.parole(1) ?? "-")")

// ---- miniature: mai dove ci sono cose private, mai YouTube
func ok(_ u: String) -> Bool { MiniaturaPagina.permessa(URL(string: u)) }
for u in ["https://it.wikipedia.org/wiki/Polpo", "https://www.nasa.gov/moon"] { prova(ok(u), "si: \(u)") }
for u in ["https://accounts.google.com/signin", "https://mail.google.com/mail", "https://www.youtube.com/watch?v=1", "https://studio.youtube.com", "https://m.youtube.com/", "https://www.paypal.com/it", "https://outlook.live.com/", "https://shop.it/checkout", "https://shop.it/carrello", "https://banca.it/", "https://sito.it/login", "http://192.168.1.4/", "https://web.whatsapp.com/", "https://drive.google.com/x"] { prova(!ok(u), "mai: \(u)") }
let w = URL(string: "https://it.wikipedia.org/wiki/Polpo")!, buona = MiniaturaPagina.Pagina(riservata: false, lettore: false, scritto: false)
prova(MiniaturaPagina.si(prima: w, dopo: w, buona) && !MiniaturaPagina.si(prima: w, dopo: w, nil), "la pagina deve rispondere")
prova(!MiniaturaPagina.si(prima: w, dopo: URL(string: "https://x.it"), buona), "cambiata in mezzo: no")
for x in [(true, false, false), (false, true, false), (false, false, true)] { prova(!MiniaturaPagina.si(prima: w, dopo: w, .init(riservata: x.0, lettore: x.1, scritto: x.2)), "riservata, lettore o scritto: no") }
var giro = MiniaturaPagina.Giro(), quante = 0
for i in 0..<40 { if giro.tocca(w, scorsa: i * 500, ora: Double(i) * 2, calore: .normale) { quante += 1 } }
prova(quante == MiniaturaPagina.perScheda, "mai piu' di \(MiniaturaPagina.perScheda) a scheda: \(quante)")
var caldo = MiniaturaPagina.Giro(); prova(!caldo.tocca(w, scorsa: 0, ora: 0, calore: .caldo), "a telefono caldo niente")
let mini = base.appendingPathComponent("Miniature"); try fm.createDirectory(at: mini, withIntermediateDirectories: true)
let schede = (0..<15).map { _ in UUID() }
for x in schede { try Data(count: 1000).write(to: mini.appendingPathComponent("\(x.uuidString)-1.jpg")) }
prova(MiniaturaPagina.pulisci(mini, vive: schede) == 3 && fm.fileExists(atPath: mini.appendingPathComponent("\(schede[14].uuidString)-1.jpg").path), "si tengono le ultime 12 schede")
let doc = URL(fileURLWithPath: "/d"), cache = URL(fileURLWithPath: "/c")
prova(Immagini.url("Miniature/a.jpg", documenti: doc, cache: cache)?.path == "/c/Miniature/a.jpg" && Immagini.url("Studio/a.jpg", documenti: doc, cache: cache)?.path == "/d/Studio/a.jpg" && Immagini.url("../x", documenti: doc, cache: cache) == nil, "dove stanno")

// ---- orari del canale, e un canale salvato prima di questa versione
prova(ScheduleStudy.tue(nil, [18, 12, 9]) == [] && ScheduleStudy.tue([], [18]) == [], "senza scelta decide lo studio")
prova(ScheduleStudy.tue([540, 420, 9999, 1110], [18, 12, 9]) == [1110, 540, 420], "solo le ore scelte")
struct Vecchi: Decodable { var channels: [Channel] }
if let ch0 = (try? Data(contentsOf: URL(fileURLWithPath: "tools/prove/aggiornamento/versioni/346d629/canaliai.json"))).flatMap({ try? JSONDecoder().decode(Vecchi.self, from: $0) })?.channels.first {
    var ch = ch0
    prova(ch.orariUscita == nil && !ch.title.isEmpty, "canale vecchio si apre com'era")
    ch.orariUscita = [420]
    let q = ScheduleStudy.nextSlot(channel: ch, long: false, all: [])
    let tra3 = Calendar.current.date(byAdding: .day, value: 3, to: Date())!
    prova(Piano.ora(giorno: tra3, canale: ch, lungo: false, tutti: []).map { Calendar.current.component(.hour, from: $0) } == 7, "anche il piano usa le ore scelte")
    prova(SceltaUscita.proponi(VideoProject(channelId: ch.id, topic: "x"), canale: ch, tutti: []).perche.contains("scelto tu") && ScheduleStudy.scelte(ch) == "Ore scelte da te: 7:00" && ScheduleStudy.scelte(ch0) == nil, "il perche' dice chi ha scelto")
    prova(Calendar.current.component(.hour, from: q) == 7 && q > Date(), "esce all'ora scelta: \(q)")
} else { prova(false, "canale vecchio non si legge") }

print(male == 0 ? "consegna: tutte e \(fatte) le prove riuscite" : "consegna: \(male) male su \(fatte)")
exit(male == 0 ? 0 : 1)
