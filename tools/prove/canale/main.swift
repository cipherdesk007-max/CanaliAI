// Prove della pagina Monetizza, del controllo di originalita' e della ripresa dei caricamenti. Si lanciano con tools/prove/canale/prova.sh
import Foundation
@testable import App
UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)   // su Mac restano le preferenze della prova di prima

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1 }; print((ok ? "ok  " : "NO  ") + cosa) }

let canale = Channel(title: "Prova"), ora = Date(timeIntervalSince1970: 1_798_200_000)
func video(_ titolo: String, _ righe: [String], _ desc: String = "", giorni: Double = 5, su: Bool = true) -> VideoProject {
    var p = VideoProject(channelId: canale.id, topic: titolo)
    p.youtubeTitle = titolo; p.description = desc; p.createdAt = ora.addingTimeInterval(-giorni * 86_400)
    p.shots = righe.map { var s = Shot(); s.narration = $0; return s }
    if su { p.status = .uploaded; p.youtubeVideoId = "x" }
    return p
}

// ---- 1. testi veri: gli esempi scritti a mano del progetto non devono sembrare copie uno dell'altro
struct Esempio: Decodable { var youtubeTitle: String; var description: String?; var lines: [String]? }
let radice = CommandLine.arguments[1]
let es = try JSONDecoder().decode([Esempio].self, from: Data(contentsOf: URL(fileURLWithPath: radice + "/training/seed_examples.json"))).filter { ($0.lines?.count ?? 0) > 2 }
let veri = es.enumerated().map { video($1.youtubeTitle, $1.lines!, $1.description ?? "", giorni: Double($0 + 2)) }
var massimo = (0.0, 0.0, 0.0, 0.0)
for i in veri.indices { for j in veri.indices where j > i {
    let a = Originalita.parole(veri[i].shots.map(\.narration).joined(separator: " ")), b = Originalita.parole(veri[j].shots.map(\.narration).joined(separator: " "))
    massimo.0 = max(massimo.0, Originalita.jaccard(Originalita.terne(a), Originalita.terne(b)))
    massimo.1 = max(massimo.1, Originalita.ordine(a, b))
    massimo.2 = max(massimo.2, Originalita.similiTitoli(veri[i].youtubeTitle, veri[j].youtubeTitle))
    massimo.3 = max(massimo.3, Originalita.jaccard(Originalita.terne(Originalita.descrizionePulita(veri[i])), Originalita.terne(Originalita.descrizionePulita(veri[j]))))
} }
print("    \(veri.count) copioni veri, somiglianza massima: terne \(massimo.0), ordine \(massimo.1), titoli \(massimo.2), descrizioni \(massimo.3)")
prova(veri.count >= 8 && veri.allSatisfy { p in Originalita.valuta(p, tutti: veri, adesso: ora).daSolo }, "copioni diversi: nessuno fermato")
prova(veri.filter { Originalita.valuta($0, tutti: veri, adesso: ora).avvisi.contains { $0.testo.contains("copione") } }.isEmpty, "copioni diversi: nessun avviso sul copione")

// ---- 2. copie e copie travestite
let base = video("Perche' il polpo ha tre cuori", ["Il polpo ha tre cuori e sangue blu.", "Due cuori spingono il sangue nelle branchie, il terzo in tutto il corpo.",
    "Quando nuota, il cuore principale si ferma.", "Per questo preferisce camminare sul fondo.", "Segui il canale per altri animali incredibili."],
    "Il polpo ha tre cuori: due per le branchie e uno per il resto del corpo. Ecco come funziona davvero. #polpo #mare")
func g(_ p: VideoProject, _ altri: [VideoProject]) -> Originalita.Giudizio { Originalita.valuta(p, tutti: altri + [p], adesso: ora) }
var copia = base; copia.id = UUID(); copia.status = .rendered; copia.youtubeVideoId = nil; copia.youtubeTitle = "Tre cuori e sangue blu"
prova(!g(copia, [base]).daSolo, "stesso copione, titolo nuovo: fermo")
let stampo = { (a: String, n: String, m: String) in video("\(n) cose su \(a)", ["Oggi parliamo di \(a), un paese davvero speciale.", "Ci vivono \(m) milioni di persone e si parlano molte lingue.",
    "La sua capitale e' una delle piu' visitate al mondo ogni anno.", "Il piatto piu' famoso si mangia in ogni strada del centro.", "Se vuoi scoprire altri paesi iscriviti al canale."], giorni: 3, su: false) }
var s1 = stampo("Francia", "5", "68"); s1.status = .uploaded
let s2 = stampo("Giappone", "7", "124")
print("    " + g(s2, [s1]).testo)
prova(!g(s2, [s1]).daSolo, "stesso stampo con nomi e numeri cambiati: fermo")
var tit = veri[0]; tit.id = UUID(); tit.status = .rendered; tit.youtubeVideoId = nil; tit.youtubeTitle = base.youtubeTitle.uppercased() + "!"
prova(!g(tit, [base]).daSolo, "stesso titolo: fermo")
var des = tit; des.youtubeTitle = "Un altro titolo"; des.description = base.description + "\n\nVideo creato con animazioni 3D generate e voce sintetica."
prova(!g(des, [base]).daSolo && g(des, [base]).avvisi.count == 1, "descrizione copiata (nota fissa a parte): fermo")
var fissa = veri[1]; fissa.id = UUID(); fissa.status = .rendered; fissa.description = "Video creato con animazioni 3D generate e voce sintetica.\n\n" + VoiceDisclosure.italian
var fissa2 = veri[2]; fissa2.description = fissa.description
prova(g(fissa, [fissa2]).livello == .bene, "le frasi obbligatorie uguali non contano")
var altrove = base; altrove.id = UUID(); altrove.channelId = UUID()
prova(g(copia, [altrove]).livello == .bene, "un altro canale non si confronta")
var bozza = base; bozza.status = .rendered; bozza.youtubeVideoId = nil
prova(g(copia, [bozza]).livello == .bene, "si confronta solo con quelli gia' caricati")
prova(g(video("x", []), [base]).livello == .bene, "video vuoto: nessun errore")
// il testo scritto dalla persona (AppStore.creaDalTesto): fatti non controllati, lo pubblica solo lei. Anche il giorno in cui gli Short spiegati saranno provati
var testoTuo = veri[0]; testoTuo.giro = true; testoTuo.factsChecked = false
prova(Pubblicazione.daGuardare(testoTuo) == .fatti && Pubblicazione.consiglio(testoTuo)?.contains("non lo carica da solo") == true, "testo tuo: il pilota automatico non lo pubblica")

// ---- 3. ritmo e aspetto
func oggi(_ n: Int) -> [VideoProject] { (0..<n).map { i in var p = veri[i]; p.id = UUID(); p.createdAt = ora.addingTimeInterval(-Double(i) * 3_600 - 60); return p } }
var nuovo = veri[9]; nuovo.id = UUID(); nuovo.status = .rendered; nuovo.youtubeVideoId = nil; nuovo.createdAt = ora
prova(g(nuovo, oggi(2)).livello == .bene, "terzo video del giorno: bene")
prova(g(nuovo, oggi(3)).livello == .attento, "quarto del giorno: avviso")
prova(g(nuovo, oggi(6)).daSolo && Originalita.valuta(nuovo, tutti: oggi(6) + [nuovo], adesso: ora, scelti: 7).livello == .bene, "settimo del giorno: avviso e basta; se l'hai scelto tu, niente")
nuovo.publishAt = ora.addingTimeInterval(3 * 86_400)
prova(g(nuovo, oggi(6)).daSolo, "stesso video programmato tra tre giorni: va")
var ug = (0..<3).map { i in var p = veri[i]; p.look = .neon; p.lookVariant = 0; return p }
var quarto = veri[5]; quarto.id = UUID(); quarto.status = .rendered; quarto.look = .neon; quarto.lookVariant = 0
for i in ug.indices { ug[i].shots = Array(ug[i].shots.prefix(3)) }; quarto.shots = Array(quarto.shots.prefix(3))
prova(g(quarto, ug).livello == .attento, "stesso aspetto e stesse scene: avviso")
let c0 = Originalita.canale(canale.id, tutti: veri + [base, { var c = copia; c.status = .uploaded; c.createdAt = ora; return c }()])
prova(c0.simili.count == 1 && c0.simili[0].id == copia.id, "tutto il canale: segnalata solo la copia, non l'originale")
var lunghi = (0..<61).map { i in video("Lungo \(i)", (0..<60).map { r in (0..<14).map { w in "p\((i * 7919 + r * 131 + w * 17) % 5003)" }.joined(separator: " ") }) }
lunghi[60].status = .rendered; lunghi[60].youtubeVideoId = nil
let t0 = Date(); _ = g(lunghi[60], Array(lunghi.prefix(60))); print(String(format: "    60 video lunghi confrontati in %.2f s", Date().timeIntervalSince(t0)))

// ---- 4. soglie
let prima = Partner.cambio.addingTimeInterval(-1)
prova(Partner.pubblicita(prima).ore == 4_000 && Partner.pubblicita(Partner.cambio).ore == 8_000 && Partner.pubblicita(Partner.cambio).short == 20_000_000, "soglie nuove dal 1 febbraio 2027")
var d = Partner.Dati(quando: ora, iscritti: 620, video: 20, viste: 9_000, recenti: 4)
var l = Partner.livelli(d, adesso: prima)
prova(l[0].esito == .nonSo && l[1].esito == .manca, "senza ore: il primo livello non si sa, la pubblicita' manca per gli iscritti")
prova(l[0].mancano == ["le ore guardate o le visualizzazioni degli Shorts, che qui non si vedono ancora"], "si dice cosa non si sa")
d.ore = 3_100; d.short = 10
l = Partner.livelli(d, adesso: prima)
prova(l[0].esito == .raggiunto && l[1].esito == .manca && l[1].mancano == ["380 iscritti", "900 ore guardate oppure 9.999.990 visualizzazioni degli Shorts"], "ore sufficienti: \(l[1].mancano)")
d.recenti = 1; prova(Partner.livelli(d)[0].esito == .manca, "un solo video recente: manca")
prova(Partner.livelli(Partner.Dati())[0].esito == .nonSo && Partner.livelli(Partner.Dati())[0].iscritti.testo == "? di 500", "nessun dato: mai zero")
d.iscritti = 1_500; d.ore = 0; d.short = 12_000_000
prova(Partner.livelli(d, adesso: prima)[1].esito == .raggiunto && Partner.livelli(d, adesso: Partner.cambio)[1].esito == .manca, "strada degli Shorts, prima e dopo il cambio")
prova(Partner.cifre(1_234_567) == "1.234.567" && Partner.cifre(12) == "12", "cifre")
prova(Partner.delicato("consigli medici e Finanza") && !Partner.delicato("astronomia e animali"), "temi delicati")
prova(Partner.consigli(nil, canale: canale, miei: veri, simili: 1, adesso: ora).first?.contains("somiglia troppo") == true, "il primo consiglio e' togliere le copie")

// ---- 5. risposte dell'API
let cj = Data(#"{"items":[{"statistics":{"viewCount":"1200","subscriberCount":"431","hiddenSubscriberCount":false,"videoCount":"12"},"contentDetails":{"relatedPlaylists":{"uploads":"UUabc"}}}]}"#.utf8)
let k = PartnerDati.canale(cj); prova(k?.iscritti == 431 && k?.video == 12 && k?.viste == 1200 && k?.caricati == "UUabc", "canale")
prova(PartnerDati.canale(Data("{}".utf8)) == nil, "canale: risposta vuota")
let pj = Data(#"{"items":[{"contentDetails":{"videoPublishedAt":"2026-12-20T10:00:00Z"},"status":{"privacyStatus":"public"}},{"contentDetails":{"videoPublishedAt":"2026-12-20T10:00:00Z"},"status":{"privacyStatus":"private"}},{"contentDetails":{"videoPublishedAt":"2026-01-20T10:00:00Z"},"status":{"privacyStatus":"public"}}]}"#.utf8)
prova(PartnerDati.pubblici(pj, da: ora.addingTimeInterval(-90 * 86_400)) == 1, "video pubblici in 90 giorni")
for nomi in [("SHORTS", "VIDEO_ON_DEMAND", "LIVE_STREAM"), ("shorts", "videoOnDemand", "liveStream")] {
    let aj = Data("{\"columnHeaders\":[{\"name\":\"creatorContentType\"},{\"name\":\"estimatedMinutesWatched\"}],\"rows\":[[\"\(nomi.0)\",600],[\"\(nomi.1)\",120],[\"\(nomi.2)\",60]]}".utf8)
    let r = PartnerDati.somma(aj, colonna: "estimatedMinutesWatched"); prova(r?.short == 600 && r?.resto == 180, "ore senza gli Shorts (\(nomi.0))")
}
prova(PartnerDati.somma(Data(#"{"columnHeaders":[{"name":"creatorContentType"},{"name":"engagedViews"}]}"#.utf8), colonna: "engagedViews")?.short == 0, "canale nuovo senza righe: zero vero")
prova(PartnerDati.somma(Data("{}".utf8), colonna: "engagedViews") == nil, "risposta strana: non si sa")
prova(PartnerDati.Problema.da(403, Data("SCOPE_INSUFFICIENT".utf8)) == .permesso && PartnerDati.Problema.da(403, Data("accessNotConfigured".utf8)) == .spenta && PartnerDati.Problema.da(500, Data()) == .altro(500), "motivi")
let u = PartnerDati.indirizzo(metrica: "engagedViews", giorni: 90, adesso: ora).absoluteString
prova(u.contains("startDate=2026-09-") && u.contains("endDate=2026-12-25") && u.contains("ids=channel%3D%3DMINE"), u)

// ---- 6. ripresa dei caricamenti
let R = RipresaCaricamento.self
prova(R.punto(308, range: "bytes=0-8388607", corpo: Data()) == .da(8_388_608) && R.punto(308, range: nil, corpo: Data()) == .da(0), "308: dove era arrivato")
prova(R.punto(201, range: nil, corpo: Data(#"{"id":"abc"}"#.utf8)) == .fatto("abc") && R.punto(404, range: nil, corpo: Data()) == .scaduta && R.punto(503, range: nil, corpo: Data()) == .riprova, "gia' finito, scaduto, da riprovare")
do {      // aperta solo finche' Google la tiene: dopo non conta piu' come caricamento in corso (lo chiede la ripartenza da zero)
    let id = UUID(), f = URL(fileURLWithPath: "/non/c-e.mp4"); R.segna(id, url: f, file: f, testi: "")
    prova(R.aperto(id) && R.aperto(id, adesso: Date().addingTimeInterval(5 * 86_400)) && !R.aperto(id, adesso: Date().addingTimeInterval(7 * 86_400)) && !R.aperto(UUID()), "sessione aperta, vecchia, mai vista")
    R.dimentica(id)
}
if CommandLine.arguments.count > 2 {     // contro il finto YouTube di finto_youtube.py
    let porta = CommandLine.arguments[2]; YouTubeExtra.base = "http://127.0.0.1:\(porta)"
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("prova-carico-\(UUID().uuidString).mp4")
    let dati = Data((0..<20_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }); try dati.write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    func modo(_ m: String) async { _ = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(porta)/modo/\(m)")!) }
    func stato() async -> [String: Int] { ((try? JSONSerialization.jsonObject(with: (try! await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(porta)/stato")!)).0)) as? [String: Int]) ?? [:] }
    func carica(_ p: VideoProject) async -> Result<String, Error> { do { return .success(try await YouTubeAPI.upload(file: file, project: p, channel: canale, token: "t") { _ in }) } catch { return .failure(error) } }
    var p = video("Carico", ["ciao"], su: false)
    await modo("bene"); var r = await carica(p); prova((try? r.get()) != nil, "caricamento intero"); var s = await stato(); prova(s["aperti"] == 1 && s["finiti"] == 1 && s["buoni"] == 1, "un video solo, byte uguali: \(s)")
    prova(R.aperto(p.id), "la sessione resta finche' l'app non ha salvato l'ID")
    r = await carica(p); s = await stato(); prova((try? r.get()) != nil && s["aperti"] == 1 && s["finiti"] == 1, "app chiusa prima di salvare l'ID: stesso video, nessun doppione")
    R.dimentica(p.id); p = video("Carico 2", ["ciao"], su: false)
    await modo("cade"); r = await carica(p); s = await stato(); prova((try? r.get()) != nil && s["aperti"] == 2 && s["finiti"] == 2 && s["buoni"] == 2, "rete caduta a meta': riprende dal punto giusto \(s)")
    p = video("Carico 3", ["ciao"], su: false)
    await modo("quota"); r = await carica(p); prova((try? r.get()) == nil && R.aperto(p.id), "errore a meta': la sessione resta")
    await modo("bene"); r = await carica(p); s = await stato(); prova((try? r.get()) != nil && s["aperti"] == 3 && s["buoni"] == 3, "dopo un riavvio: riparte da meta', non da capo \(s)")
    p = video("Carico 4", ["ciao"], su: false)
    await modo("quota"); _ = await carica(p); p.youtubeTitle = "Titolo cambiato"
    await modo("bene"); r = await carica(p); s = await stato(); prova((try? r.get()) != nil && s["aperti"] == 5, "titolo cambiato nel frattempo: caricamento nuovo")
    p = video("Carico 5", ["ciao"], su: false)
    await modo("quota"); _ = await carica(p); await modo("scaduto"); r = await carica(p); prova((try? r.get()) != nil, "sessione scaduta: da capo")
    await modo("ultima"); p = video("Carico 6", ["ciao"], su: false); let f0 = await stato()["finiti"]!; r = await carica(p); s = await stato()
    prova((try? r.get()) != nil && s["finiti"] == f0 + 1, "persa solo l'ultima risposta: il video e' uno")
}
// ---- una sola decisione per tutte le strade: Regia.decidi, coi controlli presi dal video vero
@MainActor func decisioni() {
    let store = AppStore(); var k = canale; k.youtubeChannelId = "UC"; k.pilotaConcesso = true; k.autopilot = true; k.decide = .lui; store.update(k)
    var c = video("Perche' il mare e' salato", ["Il mare sembra acqua e basta, e invece nasconde sale.", "Ogni pioggia porta via dalle rocce un po' di sale.", "Segui il canale per il prossimo."], su: false)
    c.createdAt = Date(); c.factsChecked = true; c = store.girato(c)
    func sola(_ p: VideoProject) -> Regia.Esito { store.update(p); return store.decisione(p, .autopilota) }
    prova(sola(c) == .si, "fatti controllati e testo nuovo: va da solo")
    var x = c; x.factsChecked = nil; prova(!sola(x).ok && sola(x).perche.contains("fatti") && store.dubbi(x).contains { $0.contains("fatti") }, "fatti non controllati: aspetta te e lo dice")
    x = c; x.fiction = true; prova(!sola(x).ok && !store.decisione(x, .utente).ok, "finzione: mai da sola, e la conferma sempre una persona")
    x.approvato = store.impronta(x); prova(sola(x) == .si, "finzione confermata: si carica"); x.youtubeTitle += "!"; prova(!sola(x).ok, "finzione cambiata dopo la conferma: si richiede")
    x = c; x.immaginiSemplici = true; prova(!sola(x).ok && sola(x).perche.contains("semplici") && store.dubbi(x).contains { $0.contains("semplici") }, "immagini semplici: il pilota non pubblica e dice perche'")
    x = c; x.shots[1].media = ["Esempi/a.jpg"]; prova(sola(x).perche.contains("immagini"), "immagini tue: aspetta te")
    x = c; x.voto = -1; prova(sola(x).perche.contains("pollice") && Pubblicazione.consiglio(x) != nil, "bocciato da te: fermo")
    x = c; x.shots = ScriptParser.template.map { Shot(narration: $0) }; prova((!sola(x).ok && !store.decisione(x, .utente).ok), "frasi fisse: mai, nemmeno se lo chiedi")
    x = c; x.topic = "Come fa un vaccino a proteggerci?"; prova(sola(x).perche.contains("salute") && store.decisione(x, .utente) == .si, "salute, soldi, legge, politica: mai da solo, tu si'")
    x = c; x.soloAMano = true; prova(sola(x).perche.contains("Mac") && store.decisione(x, .utente) == .si && Pubblicazione.consiglio(x) != nil, "messo da te nella coda del Mac: l'autopilota non lo carica, tu si'")
    var senza = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(c)) as! [String: Any]; senza["soloAMano"] = nil
    prova(try! JSONDecoder().decode(VideoProject.self, from: JSONSerialization.data(withJSONObject: senza)).soloAMano == nil, "progetti vecchi: si leggono")
    prova(Originalita.Chiave(c, tutti: []) == Originalita.Chiave(c, tutti: []) && { var y = c; y.shots[0].narration += " a"; return Originalita.Chiave(y, tutti: []) != Originalita.Chiave(c, tutti: []) }() && Originalita.Chiave(c, tutti: [{ var y = c; y.id = UUID(); y.status = .uploaded; return y }()]) != Originalita.Chiave(c, tutti: []), "il confronto riparte se cambia il testo o esce un altro video")
    _ = sola(c)
    // un lavoro della chat lo sta rifacendo, o ha trovato qualcosa che somiglia al video di partenza
    let l = LavoriStore.shared; l.collega(ChatStore.shared, store)
    var j = LavoroYT(tipo: .rifai, titolo: "Rifaccio", conversazione: k.id); j.progetto = c.id; j.stato = .inCorso; l.lavori = [j]; l.attivo = j.id
    prova(!store.decisione(c, .utente).ok, "la chat ci sta lavorando: nessuno lo carica")
    l.attivo = nil; l.lavori[0].stato = .fatto; prova(sola(c) == .si, "finito il lavoro: di nuovo si'")
    l.lavori[0].avviso = "Il titolo somiglia a quello di partenza"; prova(sola(c).perche.contains("somiglia") && store.dubbi(c).contains { $0.contains("somiglia") }, "somiglia al video di partenza: aspetta te")
    l.lavori = []
    try? FileManager.default.removeItem(at: store.videoURL(c)!); prova(!sola(c).ok && !store.decisione(c, .utente).ok, "senza il file non si carica"); c = store.girato(c)
    var gemello = c; gemello.id = UUID(); gemello.status = .uploaded; gemello.youtubeVideoId = "y"; gemello.createdAt = Date().addingTimeInterval(-3 * 86_400); store.update(gemello)
    prova(!sola(c).ok && !store.dubbi(c).isEmpty, "copia di un video gia' uscito: fermo")
    prova(Pubblicazione.consiglio(c) == nil, "niente da dire: l'editor non mostra avvisi")
    // le fonti e la nota delle storie sono uguali in tanti video: non sono una copia
    var f1 = c, f2 = gemello
    f1.description = "Il sale arriva dalle rocce, piano piano, da milioni di anni.\n\nFonti:\n- Mare (Wikipedia, CC BY-SA): https://it.wikipedia.org/wiki/Mare"; f2.description = "Una passeggiata tra i vulcani spenti dell'isola.\n\nFonti:\n- Mare (Wikipedia, CC BY-SA): https://it.wikipedia.org/wiki/Mare"
    prova(Originalita.jaccard(Set(Originalita.descrizionePulita(f1)), Set(Originalita.descrizionePulita(f2))) < 0.2 && !Originalita.descrizionePulita(f1).contains("wikipedia"), "le fonti non contano come descrizione copiata")
    f1.description = "Chi e' piu' forte?\n\nVideo di fan, non ufficiale: A e B appartengono ai rispettivi titolari."; prova(Originalita.descrizionePulita(f1) == ["chi", "e", "piu", "forte"], "nota delle storie esclusa: \(Originalita.descrizionePulita(f1))")
}
await decisioni()
R.segna(base.id, url: URL(string: "https://x")!, file: URL(fileURLWithPath: "/nessuno"), testi: ""); R.pulisci(tieni: []); prova(!R.aperto(base.id), "pulizia all'avvio")
print(errori == 0 ? "TUTTO BENE (\(fatte) prove)" : "\(errori) PROVE FALLITE su \(fatte)")
exit(errori == 0 ? 0 : 1)
