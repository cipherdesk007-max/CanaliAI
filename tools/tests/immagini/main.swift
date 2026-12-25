import Foundation

// Prove delle immagini vere con risposte salvate davvero dagli archivi (cartella risposte, 25/12/2026). Openverse qui non e' raggiungibile:
// la sua risposta e' simulata a mano seguendo il codice pubblico dell'API. L'occhio (Vision) e' finto: sul telefono e' OcchioVision.
var prove = 0, errori = 0
func ok(_ c: Bool, _ cosa: String) { prove += 1; if !c { errori += 1; print("KO", cosa) } }
let R = URL(fileURLWithPath: CommandLine.arguments[1])
func leggi(_ n: String) -> Data { try! Data(contentsOf: R.appendingPathComponent(n + ".json")) }

// licenze
for (t, atteso) in [("CC BY 4.0", "CC BY 4.0"), ("cc-by-2.0", "CC BY 2.0"), ("Public domain", "pubblico dominio"), ("CC0", "CC0"), ("pdm", "pubblico dominio")] { ok(LicenzaImmagine(t)?.nome == atteso, "licenza \(t)") }
for t in ["CC BY-SA 4.0", "CC BY-NC 2.0", "CC BY-ND 4.0", "GFDL", "", "Copyrighted free use", "CC BY", "FAL", "CC BY-NC-SA 3.0", "Attribution"] { ok(LicenzaImmagine(t) == nil, "licenza da rifiutare: \(t)") }
ok(LicenzaImmagine("by", versione: "4.0") == .ccBy("4.0"), "codice by"); ok(LicenzaImmagine("by-nc", versione: "4.0") == nil, "codice by-nc")
ok(LicenzaImmagine("CC BY 4.0", url: "https://creativecommons.org/licenses/by-sa/4.0") == nil, "nome e indirizzo in disaccordo")

// soggetti
let voci = Archivi.leggiSoggetti(leggi("wiki-titoli"))
ok(voci["Polpo"]?.elemento == "Q651361" && voci["Polpi"]?.elemento == "Q651361", "polpo e polpi"); ok(voci["Giove"] == nil, "pagina di disambiguazione")
ok(voci["Polpo"]!.visibile && voci["Giove (astronomia)"]!.visibile && voci["Leone"]!.visibile && voci["Torre Eiffel"]!.visibile, "visibili")
for k in ["Cuore", "Sangue", "Occhio", "Energia", "Sonno", "Albert Einstein", "Ferrari"] { ok(!(voci[k]?.visibile ?? false), "\(k) non si fotografa") }
let pp = Soggetti.piano(argomento: "Il polpo ha tre cuori", titolo: "Il polpo ha tre cuori", frasi: ["Il polpo ha tre cuori.", "E il suo sangue è blu.", "Un elefante invece ne ha uno."], voci: voci)
ok(pp.principale?.elemento == "Q651361" && pp.scene[1]?.elemento == "Q651361" && pp.scene[2]?.inglese == "Elephantidae", "piano del polpo \(pp.scene.map { $0?.inglese ?? "-" })")
ok(Soggetti.piano(argomento: "Chi era Albert Einstein", titolo: "", frasi: ["Era un genio."], voci: voci).principale == nil, "niente foto di persone")
ok(Soggetti.piano(argomento: "La Ferrari", titolo: "", frasi: ["Corre forte."], voci: voci).principale == nil, "niente marchi")
ok(Soggetti.titoli("Quanto e' alta la Torre Eiffel").contains("Torre Eiffel"), "nomi composti"); ok(Soggetti.titoli("Giove").contains("Giove (astronomia)"), "pianeti"); ok(Soggetti.titoli("i vulcani attivi").contains("Vulcano"), "singolare")
ok(Soggetti.daChiedere(argomento: "x y", titolo: "", frasi: (0..<80).map { "parola\($0) strana\($0)" }).count <= 50, "al massimo 50 titoli")

// Commons
let polpo = voci["Polpo"]!, c1 = Archivi.leggiCommons(leggi("commons-polpo"), ritrae: true), c2 = Archivi.leggiCommons(leggi("commons-octopus"), ritrae: false)
ok(!c1.isEmpty && !c2.isEmpty && (c1 + c2).allSatisfy { $0.file.scheme == "https" && ($0.licenza.obbligo ? !$0.credito.autore.isEmpty : true) }, "commons si legge")
ok(!c1.contains { $0.credito.titolo.contains("vulgaris 03") }, "CC BY-SA scartata")
let o1 = Archivi.ordina(c1 + c2, polpo, verticale: true)
print("polpo:"); for c in o1.prefix(9) { print("   ", String(format: "%.1f", Archivi.voto(c, polpo, verticale: true)!), c.credito.titolo.prefix(60), "|", c.licenza.nome, "|", c.credito.autore.prefix(24)) }
ok(o1.count >= 6, "abbastanza polpi"); for x in ["Tako to ama", "cat dressed", "chalk", "for sale", "Frozen", "Ario-maru", "Merculiano", "OBSPOULP"] { ok(!o1.prefix(8).contains { $0.credito.titolo.contains(x) }, "tra le prime: \(x)") }
ok(!o1.contains { $0.credito.titolo.contains("Tako to ama") }, "contenuto per adulti")
let ele = voci["Elefante"]!, oe = Archivi.ordina(Archivi.leggiCommons(leggi("commons-elefante"), ritrae: false), ele, verticale: true)
print("elefante:"); for c in oe.prefix(6) { print("   ", c.credito.titolo.prefix(70), "|", c.licenza.nome) }
for x in ["French patriots", "Tram", "Ewer", "Minerva", "coats of arms", "fountain", "Blind monks", "statue"] { ok(!oe.contains { $0.credito.titolo.localizedCaseInsensitiveContains(x) }, "elefante: \(x)") }
ok(oe.count >= 3, "elefanti trovati")

// NASA
let giove = voci["Giove (astronomia)"]!, ng = Archivi.leggiNASA(leggi("nasa-giove")), og = Archivi.ordina(ng, giove, verticale: true)
print("giove:"); for c in og.prefix(6) { print("   ", c.credito.titolo.prefix(60), "|", c.credito.autore, "|", c.file.lastPathComponent, c.larga, c.alta) }
ok(!og.isEmpty && giove.spazio && !polpo.spazio, "Giove dalla NASA"); ok(!ng.contains { $0.credito.titolo.contains("Eighth Close") || $0.credito.titolo.contains("Turbulence") }, "elaborazioni di terzi escluse")
let nv = Archivi.ordina(Archivi.leggiNASA(leggi("nasa-video")), giove, verticale: true), puntata = nv.filter { $0.credito.titolo.range(of: "\\b(Live|Trailer|Expert|Ep )", options: .regularExpression) != nil }; ok(puntata.isEmpty, "niente puntate e interviste: \(puntata.map(\.credito.titolo))"); print("filmati:", nv.map(\.credito.titolo))
ok(Archivi.fileFilmato(leggi("nasa-asset-video"))?.absoluteString == "https://images-assets.nasa.gov/video/BalloonAscension_TL_VOTY/BalloonAscension_TL_VOTY~large.mp4", "file del filmato")
ok(Archivi.indirizzo("http://images-assets.nasa.gov/video/a b/a b~large.mp4")?.absoluteString == "https://images-assets.nasa.gov/video/a%20b/a%20b~large.mp4", "spazi"); ok(Archivi.indirizzo("http://altro.example/x.mp4") == nil, "solo sito NASA")
// Openverse (simulata)
let ov = Archivi.leggiOpenverse(leggi("openverse-SIMULATA")); ok(ov.map(\.credito.id) == ["openverse:sim-1", "openverse:sim-4"], "openverse \(ov.map(\.credito.id))")
ok(Archivi.commons(polpo, .ritrae).absoluteString.contains("P180%3DQ651361"), "indirizzo commons \(Archivi.commons(polpo, .ritrae))")

// attribuzioni
let cr = Array(Set(o1.map(\.credito))).sorted { $0.id < $1.id }, d1 = Attribuzioni.unisci("Il polpo.\n\nCapitoli:\n0:00 Uno\n1:00 Due", Array(cr.prefix(6)))
ok(d1.hasPrefix("Il polpo.\n\nCapitoli:") && cr.prefix(6).allSatisfy { d1.contains($0.pagina) && (!$0.licenza.obbligo || d1.contains(Attribuzioni.pulito($0.autore, 60))) } && d1.contains("https://creativecommons.org/licenses/by/"), "attribuzioni scritte")
ok(Attribuzioni.unisci(d1, Array(cr.prefix(6))) == d1, "una volta sola"); ok(Attribuzioni.togli(d1) == "Il polpo.\n\nCapitoli:\n0:00 Uno\n1:00 Due", "si tolgono pulite")
let lunga = Attribuzioni.unisci(String(repeating: "à parola ", count: 900), Array(cr.prefix(6))); ok(lunga.utf8.count <= 4840 && cr.prefix(6).allSatisfy { lunga.contains($0.pagina) }, "descrizione lunga: \(lunga.utf8.count)")
ok(!d1.contains("<") && !d1.contains(">"), "niente parentesi angolari"); print(d1)

// giudizio
var oss = Osservazione(); ok(Giudizio.voto(oss, polpo) != nil, "foto normale")
oss.persone = [.init(x0: 0.2, y0: 0.1, x1: 0.8, y1: 0.9)]; ok(Giudizio.voto(oss, polpo) == nil, "un sub al posto del polpo")
oss = Osservazione(); oss.testo = 0.2; ok(Giudizio.voto(oss, polpo) == nil, "scritte"); oss = Osservazione(); oss.luce = 0.01; ok(Giudizio.voto(oss, polpo) == nil, "nera")
oss = Osservazione(); let base = Giudizio.voto(oss, polpo)!; oss.etichette = ["octopus": 0.8]; ok(Giudizio.voto(oss, polpo)! > base + 1, "riconosciuto")
for v in [true, false] { for (w, h) in [(3840, 2560), (2000, 3000), (3000, 3000), (6000, 2400)] { for b in [Osservazione.Zona(x0: 0, y0: 0, x1: 1, y1: 1), .init(x0: 0.8, y0: 0.7, x1: 1, y1: 0.95), .init(x0: 0.4, y0: 0.4, x1: 0.5, y1: 0.5)] {
    let t = Giudizio.taglio(larga: w, alta: h, soggetto: b, punto: [0.9, 0.8], verticale: v), a = (t.x1 - t.x0) * Double(w) / ((t.y1 - t.y0) * Double(h)), ar = v ? 9.0 / 16 : 16.0 / 9
    ok(t.x0 >= -1e-9 && t.y0 >= -1e-9 && t.x1 <= 1 + 1e-9 && t.y1 <= 1 + 1e-9 && ((Double(w) / Double(h) > ar) ? a >= ar - 1e-6 : a <= ar + 1e-6), "taglio \(w)x\(h) \(v) \(t)")
} } }
let mov = (0..<4).map { k in (0..<144).map { Double(($0 * 7 + k * 3) % 160) + 40 } }; ok(Giudizio.continuo(mov), "filmato continuo"); ok(!Giudizio.continuo([mov[0], mov[1], (0..<144).map { _ in 3.0 }, mov[3]]), "cartello nero"); ok(!Giudizio.continuo([mov[0], mov[0], mov[0], mov[0]]), "fermo")

// tutto insieme, con rete e occhio finti
struct Finto: OcchioImmagini {
    func foto(_ d: Data, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)? { cassetto.scrivi("i-\(nome).jpg", d); return d.count % 5 == 0 ? nil : (ClipReale(file: "i-\(nome).jpg", box: [0.2, 0.2, 0.8, 0.8], credito: ""), Double(d.count % 7) / 3) }
    func filmato(_ u: URL, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)? { nil }
}
actor Conta { var n = 0; var troppo = 0; func piu() { n += 1 }; func t() -> Int { troppo += 1; return troppo } }
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("imm-\(UUID().uuidString)"), conta = Conta()
let rete: ReteImmagini.Scarica = { @Sendable q in
    await conta.piu(); let u = q.url!.absoluteString
    guard q.value(forHTTPHeaderField: "User-Agent") == ReteImmagini.nome else { return (403, [:], Data()) }
    if u.contains("wikipedia.org") { return await conta.t() == 1 ? (429, ["retry-after": "1"], Data()) : (200, [:], leggi("wiki-titoli")) }
    if u.contains("P180") { return (200, [:], leggi("commons-polpo")) }
    if u.contains("commons.wikimedia.org/w/api") { return (200, [:], leggi("commons-octopus")) }
    if u.contains("api.") { return (429, ["retry-after": "3600"], Data()) }
    return (200, [:], Data(repeating: 7, count: 2000 + u.count))
}
func video() -> VideoProject {
    var p = VideoProject(channelId: UUID(), topic: "Il polpo ha tre cuori"); p.youtubeTitle = "Il polpo ha tre cuori #Shorts"; p.description = "Tre cuori e sangue blu."
    p.shots = [Shot(narration: "Il polpo ha tre cuori.", title: "Tre cuori"), Shot(narration: "Due spingono il sangue nelle branchie, uno nel resto del corpo.", title: ""), Shot(narration: "E il suo sangue è blu.", title: "Sangue blu"), Shot(narration: "Il confronto.", title: "", data: SceneData(type: "bars"))]
    return p
}
let cas = CassettoImmagini(cartella: tmp), occ = Finto()
var iv = ImmaginiVere(rete: ReteImmagini(pausa: 0.01, scarica: rete), cassetto: cas, occhio: occ, registro: { print("  registro:", $0) })
let p1 = await iv.prepara(video())
ok(p1.shots[0].reale?.count == 1 && p1.shots[1].reale?.count == 2 && p1.shots[2].reale?.count == 1 && p1.shots[3].reale == nil, "assegnate \(p1.shots.map { $0.reale?.count ?? 0 })")
let usati = p1.shots.flatMap { $0.reale ?? [] }.map(\.credito); ok(Set(usati).count == usati.count, "nessuna ripetuta"); ok(usati.allSatisfy { id in p1.crediti!.contains { $0.id == id && p1.description.contains($0.pagina) } }, "ogni immagine ha la sua attribuzione nella descrizione")
let prima = await conta.n, p2 = await iv.prepara(p1), dopo = await conta.n; ok(p2 == p1 && prima == dopo, "secondo giro: stesse immagini, niente rete")
var spec = SceneSpec(project: p1); ImmaginiVere.riempi(&spec, p1, cassetto: cas); ok(spec.shots[1].reale?.count == 2 && spec.shots[0].reale![0].src!.hasPrefix("data:image/jpeg;base64,") && spec.shots[3].reale == nil, "spec")
iv.rete = ReteImmagini(pausa: 0.01) { _ in throw URLError(.notConnectedToInternet) }
let p3 = await iv.prepara(video()); ok(p3.shots[0].reale != nil, "senza rete: si usano le immagini gia' in casa")
iv.cassetto = CassettoImmagini(cartella: tmp.appendingPathComponent("vuoto")); let p4 = await iv.prepara(video()); ok(p4 == ImmaginiVere.senza(video()).con(id: p4), "senza rete e senza cassetto: resta il 3D")
var storia = video(); storia.fiction = true; let p5 = await iv.prepara(storia); ok(p5.shots.allSatisfy { $0.reale == nil }, "storie inventate senza foto vere")
var pieno = cas; pieno.tetto = 3000; pieno.pulisci(); ok(((try? FileManager.default.contentsOfDirectory(atPath: tmp.path)) ?? []).count < 5, "tetto del cassetto")
let vecchio = try! JSONDecoder().decode(VideoProject.self, from: JSONEncoder().encode(video())); ok(vecchio.crediti == nil, "progetti vecchi")
try? FileManager.default.removeItem(at: tmp)
print("immagini vere: \(prove) prove, errori: \(errori)"); exit(errori == 0 ? 0 : 1)
extension VideoProject { func con(id p: VideoProject) -> VideoProject { var x = self; x.id = p.id; x.channelId = p.channelId; x.createdAt = p.createdAt; for i in x.shots.indices { x.shots[i].id = p.shots[i].id }; return x } }
