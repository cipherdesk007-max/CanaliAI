// Studio delle tendenze (YouTube finto), hashtag, descrizione, "pronto a pubblicare", suono. ./prova.sh
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import App
UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)   // su Mac restano le preferenze della prova di prima
var n = 0, male = 0
@MainActor func prova(_ che: String, _ ok: Bool, _ visto: Any = "") { n += 1; if !ok { male += 1; print("NO  \(che)  \(visto)") } }
let base = "http://127.0.0.1:" + CommandLine.arguments[1]
YouTubeExtra.base = base
func conto() async -> (cerca: Int, video: Int, ultima: [String: String]) {
    let (d, _) = try! await URLSession.shared.data(from: URL(string: base + "/conto")!), j = try! JSONSerialization.jsonObject(with: d) as! [String: Any]
    return (j["search"] as! Int, j["videos"] as! Int, j["ultima"] as! [String: String])
}
func video(_ tema: String, _ frasi: [String], _ c: Channel) -> VideoProject {
    var p = VideoProject(channelId: c.id, topic: tema); p.youtubeTitle = tema + " #Shorts"; p.shots = frasi.map { var s = Shot(); s.narration = $0; s.duration = 6; return s }; return p
}
let store = AppStore()
var c = Channel(title: "Zampe"); c.niche = "animali spiegati semplice: gatti, polpi"; c.youtubeChannelId = "UCx"; c.privacy = .public; store.update(c)

// MARK: cosa cercare, anche per un canale nato oggi
func cerca(_ niche: String, _ brief: String? = nil, _ titolo: String = "Canale", _ l: String = "it-IT") -> [String] { var x = Channel(title: titolo); x.niche = niche; x.brief = brief; x.language = l; return Nicchia.domande(x) }
prova("nicchia di serie", cerca("curiosita' scientifiche") == ["curiosita scientifiche", "scienza"], cerca("curiosita' scientifiche"))
prova("descritta a parole", cerca("canale di ricette veloci, Shorts, tono simpatico") == ["ricette veloci", "cucina"], cerca("canale di ricette veloci, Shorts, tono simpatico"))
prova("nicchia lunga", cerca(Channel.aiPreset().niche) == ["intelligenza artificiale", "tecnologia"], cerca(Channel.aiPreset().niche))
prova("nicchia vuota: note del canale", cerca("", "vorrei video sui vulcani") .first == "vulcani", cerca("", "vorrei video sui vulcani"))
prova("nicchia e note vuote: il nome", cerca("video", nil, "Antica Roma").first == "antica roma", cerca("video", nil, "Antica Roma"))
prova("niente di niente: una ricerca c'e'", cerca("", nil, "Il mio canale") == ["curiosita"], cerca("", nil, "Il mio canale"))
prova("altra lingua", cerca("space facts", nil, "x", "en-US").last == "space", cerca("space facts", nil, "x", "en-US"))

// MARK: lo studio, con quota e memoria
let g0 = Quota.oggi
let s = await store.studiaTendenze(c)
var k = await conto()
prova("una ricerca sola piu' quella larga, un video.list l'una", k.cerca <= 2 && k.video == k.cerca, k)
prova("lingua, paese, ordine, 30 giorni", k.ultima["relevanceLanguage"] == "it" && k.ultima["regionCode"] == "IT" && k.ultima["order"] == "viewCount" && k.ultima["publishedAfter"] != nil && k.ultima["videoDuration"] == "short" && k.ultima["part"] == "id", k.ultima)
prova("quota contata", Quota.oggi.cerca - g0.cerca == k.cerca && Quota.oggi.unita - g0.unita == k.video, Quota.oggi)
prova("studio fatto", s != nil)
if let s {
    prova("fuori lingua e fuori tema non contano", s.quanti == 7, s.quanti)
    prova("tema che torna", s.temi.contains { $0.nome == "mare profondo" && $0.canali == 2 }, s.temi)
    prova("la nicchia stessa non e' un tema", !s.temi.contains { $0.nome.contains("animali") }, s.temi)
    prova("forme dei titoli", s.forme.first?.nome == "\"perche'\" all'inizio" || s.forme.first?.nome == "una domanda", s.forme)
    let h = s.hashtag.map(\.nome)
    prova("hashtag in ordine", h.first == "animali" && h.contains("gatti") && h.contains("natura"), h)
    prova("mai nomi di canali o marchi", !h.contains("mondozoo") && !h.contains("tiktok"), h)
    prova("parole chiave di piu' canali", s.parole.map(\.nome) == ["gatti", "animali marini"] || s.parole.map(\.nome) == ["animali marini", "gatti"], s.parole)
    prova("durata degli Short", s.secondiShort == 40, s.secondiShort ?? 0)
    prova("per gli agenti: nessun titolo intero", !s.perStratega.contains("cuori") && s.perStratega.contains("mare profondo") && s.perTitolo.contains("caratteri"), s.perStratega + s.perTitolo)
}
_ = await store.studiaTendenze(c); _ = await store.studiaTendenze(c, force: true)
var k2 = await conto(); prova("una volta al giorno", k2.cerca == k.cerca, k2)
prova("primi dieci salvati, senza testi di altri", store.tendenzeLette(c.id)?.videos.contains { $0.title.contains("animals") } == false && store.tendenzeLette(c.id)?.videos.count == 7 && store.tendenzeLette(c.id)?.videos.contains { $0.title == "Animali & velocita'" } == true && !String(data: UserDefaults.standard.data(forKey: "trending-\(c.id.uuidString)")!, encoding: .utf8)!.contains("Curiosit"), store.tendenzeLette(c.id)?.videos.map(\.title) ?? [])
var rotto = Channel(title: "R"); rotto.niche = "rotta"; rotto.brief = nil; rotto.youtubeChannelId = "UCr"; store.update(rotto)
let nullo = await store.studiaTendenze(rotto); _ = await store.studiaTendenze(rotto); let k3 = await conto()
prova("quota finita: niente studio e niente insistenza", nullo == nil && k3.cerca - k2.cerca <= 2, k3)
var sc = Channel(title: "S"); sc.niche = "animali"; store.update(sc); let senza = await store.studiaTendenze(sc); k2 = await conto(); prova("non collegato: zero chiamate", senza == nil && k2.cerca == k3.cerca)
prova("pochi video: nessuno studio", StudioTendenze.fai([], cerca: "x", lingua: "it") == nil)
// le ore dei piu' visti spostano poco
let r0 = ScheduleStudy.ranking([], long: false), r1 = ScheduleStudy.ranking([], long: false, viste: [18: 1])
prova("orari: l'ora vista sale", r1.firstIndex { $0.hour == 18 }! < r0.firstIndex { $0.hour == 18 }! && r1.contains { $0.hour == 12 }, r1.map(\.hour))

// MARK: hashtag
let polpo = ["Perche' il polpo ha tre cuori?", "Due cuori spingono il sangue nelle branchie.", "Il terzo cuore lo manda al resto del corpo.", "Il sangue del polpo e' blu perche' contiene rame.", "Per questo il polpo nel mare freddo respira bene."]
var p = video("Perche' il polpo ha tre cuori", polpo, c); p.tags = ["polpo", "cuori", "calcio"]; p.description = "Il polpo ha tre cuori. #polpo #calcio #viral"
var h = HashtagMigliori.scegli(p, canale: c, studio: s)
prova("hashtag del polpo", (3...5).contains(h.count) && h.contains("polpo") && h.contains("animali") && !h.contains("calcio") && !h.contains("gatti") && !h.contains("viral"), h)
h = HashtagMigliori.scegli(p, canale: c); prova("anche senza rete", (3...5).contains(h.count) && h.first == "polpo" && h.contains("animali"), h)
prova("parole attaccate", HashtagMigliori.dentro("buchineri", ["buchi", "neri"]) && HashtagMigliori.dentro("cuoridelpolpo", ["cuori", "polpo"]) && HashtagMigliori.dentro("cuore", ["cuori"]))
prova("parole simili ma diverse", !HashtagMigliori.dentro("universita", ["universo"]) && !HashtagMigliori.dentro("polpomania", ["polpo"]) && !HashtagMigliori.dentro("del", ["cuori"]))
var ai = Channel.aiPreset(); store.update(ai)
let gpt = HashtagMigliori.scegli(video("Come fa ChatGPT a scrivere", ["ChatGPT sceglie una parola alla volta.", "Il modello calcola la parola piu' probabile.", "Poi il modello ripete il calcolo."], ai), canale: ai)
prova("niente marchi", !gpt.contains("chatgpt") && gpt.contains("intelligenzaartificiale") && gpt.count >= 3, gpt)
let fuori = HashtagMigliori.scegli(video("La battaglia di Canne", ["Annibale vince la battaglia di Canne contro i romani.", "La battaglia cambia la storia di Roma.", "Annibale circonda le legioni."], c), canale: c)
prova("video fuori dalla nicchia: la nicchia non si mette", !fuori.contains("animali") && fuori.contains("storia") && fuori.contains("battaglia"), fuori)
prova("senza copione niente", HashtagMigliori.scegli(VideoProject(channelId: c.id, topic: "x"), canale: c).isEmpty)
var parla = Channel(title: "Fatte"); parla.niche = "cose fatte bene, come funzionano le cose"; store.update(parla)
let sensate = HashtagMigliori.scegli(video("Come funziona il frigorifero", ["Il frigorifero sposta il calore fuori.", "Il gas del frigorifero si comprime.", "Il calore del gas esce dietro."], parla), canale: parla)
prova("niente parole unite senza senso", !sensate.contains { $0.contains("fatte") || $0.contains("funziona") || $0.contains("cose") } && sensate.contains("frigorifero"), sensate)
prova("fatte, funziona, funzionano, cose non dicono niente", ["fatte", "funziona", "funzionano", "cose"].allSatisfy(Nicchia.vuota))
prova("nicchia: unite solo le parole vicine", { var x = Channel(title: "x"); x.niche = "animali marini"; let a = Nicchia.unita(x); x.niche = "animali e vulcani"; return a == "animalimarini" && Nicchia.unita(x) == "animali" }())
prova("tag con gli spazi", HashtagMigliori.attaccato("cuori del polpo") == "cuoridelpolpo" && HashtagMigliori.attaccato("cose fatte") == nil && HashtagMigliori.attaccato("come funziona") == nil, HashtagMigliori.attaccato("cuori del polpo") as Any)
prova("massimo rispettato", HashtagMigliori.scegli(p, canale: c, studio: s, massimo: 1) == ["polpo"] || HashtagMigliori.scegli(p, canale: c, studio: s, massimo: 1).count == 1)

// MARK: testi
p.fonti = [.init(titolo: "Polpo", sito: "it.wikipedia.org", url: "https://it.wikipedia.org/wiki/Polpo")]
p.description = Fonti.conFonti("Il polpo. #polpo", p.fonti!)
_ = store.scriviTesti(&p, canale: c, studio: s)
let righe = p.description.components(separatedBy: "\n")
prova("prima riga: la risposta", righe[0].contains("cuor") || righe[0].contains("sangue"), p.description)
prova("poi un riassunto e le fonti", ScriptParser.content(p.description.components(separatedBy: "\n\nFonti:")[0]).count > 12 && p.description.contains("wikipedia"), p.description)
prova("hashtag dopo le fonti, da 3 a 5", righe.last!.hasPrefix("#") && (3...5).contains(righe.last!.filter { $0 == "#" }.count) && p.description.filter { $0 == "#" }.count == righe.last!.filter { $0 == "#" }.count, p.description)
let una = p; _ = store.scriviTesti(&p, canale: c, studio: s); prova("due volte = una", una.description == p.description && una.youtubeTitle == p.youtubeTitle, p.description)
var copia = video("I gatti", ["I gatti fanno le fusa quando stanno bene.", "Le fusa sono vibrazioni della gola.", "Il gatto fa le fusa anche quando ha male."], c); copia.youtubeTitle = "Perche' i gatti fanno le fusa? #Shorts"
_ = store.scriviTesti(&copia, canale: c, studio: s); prova("mai il titolo di un altro", !AntiCopia.titoloCopiato(copia.youtubeTitle, "Perche' i gatti fanno le fusa?") && copia.youtubeTitle.hasSuffix("#Shorts"), copia.youtubeTitle)
let mandata = YouTubeAPI.hashtagInFondo("Testo\n\n#a #b" + VideoProject.chaptersMarker + "0:00 Uno\n0:20 Due\n0:40 Tre\n\nVoce AI")
prova("caricamento: hashtag ultimi, capitoli interi", mandata.hasSuffix("Voce AI\n\n#a #b") && mandata.hasPrefix("Testo\n\nCapitoli:") && TestiYouTube.capitoli(mandata).isEmpty, mandata)
prova("senza hashtag non cambia", YouTubeAPI.hashtagInFondo("Ciao\n\nfine") == "Ciao\n\nfine" && YouTubeAPI.hashtagInFondo("Ciao\n\n#a") == "Ciao\n\n#a")
prova("categoria", Famiglia.categoria(p, c) == "15" && Famiglia.categoria(video("La battaglia di Canne", ["I romani perdono."], c), c) == "27" && Famiglia.categoria(video("x", ["y"], Channel(title: "z")), Channel(title: "z")) == "28")

// MARK: regole dell'utente
var libro = LibroRegole(); libro.aggiungi("Massimo 2 hashtag"); let fonte = RegoleVive.fonte; RegoleVive.fonte = { _ in RegoleVive(libro, canale: nil) }
prova("la tua regola vince", store.hashtagVoluti(c.id) == 2); var due = p; _ = store.scriviTesti(&due, canale: c, studio: s); RegoleVive.di(c.id).segni(&due)
prova("due hashtag", due.description.filter { $0 == "#" }.count == 2, due.description)
libro = LibroRegole(); libro.aggiungi("Non mettere hashtag"); prova("niente hashtag", store.hashtagVoluti(c.id) == 0, store.hashtagVoluti(c.id) ?? -1)
RegoleVive.fonte = fonte

// MARK: pronto a pubblicare
func stato(_ v: [ProntoPubblicare.Voce], _ q: ProntoPubblicare.Cosa) -> ProntoPubblicare.Stato { v.first { $0.cosa == q }!.stato }
var v = ProntoPubblicare.controlla(video("Perche' il polpo ha tre cuori", polpo, c), canale: c, .init(fileVideo: false, fileCopertina: false))
prova("tutte le righe", v.map(\.cosa) == ProntoPubblicare.Cosa.allCases, v.map(\.cosa))
prova("bozza: cosa manca", [.video, .copertina, .descrizione, .hashtag, .orario].allSatisfy { stato(v, $0) == .manca } && stato(v, .titolo) == .pronto && stato(v, .fatti) == .guarda && !ProntoPubblicare.completo(v), v.map { ($0.cosa, $0.stato) })
prova("la copertina arriva col video", ProntoPubblicare.daFare(v).map(\.cosa) == [.video, .descrizione, .hashtag, .orario], ProntoPubblicare.daFare(v).map(\.cosa))
p.status = .rendered; p.videoFile = "a.mp4"; p.thumbnailFile = "a.jpg"; p.factsChecked = true; p.publishAt = Date().addingTimeInterval(86_400)
v = ProntoPubblicare.controlla(p, canale: c, .init(fileVideo: true, fileCopertina: true))
prova("completo", ProntoPubblicare.completo(v) && ProntoPubblicare.riassunto(v) == "E' tutto pronto.", v)
p.publishAt = Date().addingTimeInterval(-60); prova("ora passata", stato(ProntoPubblicare.controlla(p, canale: c, .init(fileVideo: true, fileCopertina: true)), .orario) == .manca)
prova("file sparito", stato(ProntoPubblicare.controlla(p, canale: c, .init(fileVideo: false, fileCopertina: true)), .video) == .manca)
var privato = c; privato.privacy = .private; privato.youtubeChannelId = ""; v = ProntoPubblicare.controlla(p, canale: privato, .init(fileVideo: true, fileCopertina: true)); prova("privato senza orario, canale da collegare", stato(v, .orario) == .pronto && stato(v, .canale) == .manca && !v.last!.loFaccioIo)
let vuoto = ProntoPubblicare.controlla(VideoProject(channelId: c.id, topic: "x"), canale: c, .init(fileVideo: false, fileCopertina: false)); prova("senza copione il tasto non promette niente di falso", ProntoPubblicare.daFare(vuoto).map(\.cosa) == [.orario], ProntoPubblicare.daFare(vuoto).map(\.cosa))

// MARK: suono
p.mood = .energetic; let su = SuonoConsigliato.per(p); prova("suono", su.energia == "alta" && su.testo.contains("battiti al minuto") && su.testo.contains("energetic"), su)
let inc = SuonoConsigliato.daIncollare(p, canale: c); prova("da incollare: titolo, testo, dichiarazione AI, hashtag", inc.hasPrefix(p.youtubeTitle) && inc.contains(VoiceDisclosure.italian) && inc.contains("wikipedia") && inc.components(separatedBy: "\n").last!.hasPrefix("#"), inc)
prova("i passi dicono dell'etichetta", SuonoConsigliato.passi(p, soloVoce: false).contains { $0.contains("sintetici") })
print("tendenze: \(n) prove, errori: \(male)"); exit(male == 0 ? 0 : 1)
