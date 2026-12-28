// Prove di StorageCleaner su una cartella dell'app finta. Con un compilatore Swift:
//   swiftc -swift-version 5 CanaliAI/Store/StorageCleaner.swift tools/prove/pulizia/main.swift -o /tmp/prova && /tmp/prova
import Foundation

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1; print("NO  \(cosa)") } }
let fm = FileManager.default
let base = fm.temporaryDirectory.appendingPathComponent("canaliai-pulizia-" + UUID().uuidString)
let casa = base.appendingPathComponent("app"), fuori = base.appendingPathComponent("fuori")
defer { try? fm.removeItem(at: base) }
let vecchio = Date().addingTimeInterval(-10 * 86_400)

func scrivi(_ p: String, _ n: Int = 10, in r: URL = casa, nuovo: Bool = false) {
    let u = r.appendingPathComponent(p)
    try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! Data(repeating: 1, count: n).write(to: u)
    if !nuovo { var d = u; while d.path.count > r.path.count { try! fm.setAttributes([.modificationDate: vecchio], ofItemAtPath: d.path); d.deleteLastPathComponent() } }
}
func ce(_ p: String, in r: URL = casa) -> Bool { (try? fm.attributesOfItem(atPath: r.appendingPathComponent(p).path)) != nil }
let D = "Documents/", S = "Library/Application Support/", C = "Library/Caches/"
let id = (0..<6).map { _ in UUID().uuidString }

// necessario
let tenere = [D + "canaliai.json", D + "canaliai-chat.json", D + "canaliai-training.jsonl", D + "canaliai-training.json", D + "canaliai-regole.json", D + "canaliai-log.txt", D + "canaliai-chat-nuova.json", D + "canaliai-programmino-\(id[0]).json", D + "Videos/\(id[0]).en.m4a",
              D + "Videos/\(id[0]).mp4", D + "Videos/\(id[0]).jpg", D + "Giri/\(id[0])/scena.json", D + "Giri/mancanti.txt", D + "Models/in-uso/model.safetensors", D + "Adattatori/buono/adapters.safetensors",
              D + "lavori-mac/\(id[3])/lavoro.json", D + "lavori-mac/mac.json", D + "Esempi/a.jpg", D + "Canali/Mio/memoria.md", D + "canaliai-conversazioni.json", D + "canaliai-chat.rotta.json",
              D + "Canali/Mio/copertine/2026-12-24 Il mare (ab12)/1-fianco.jpg", D + "Canali/Mio/lingue/2026-12-24 Il mare (ab12)/audio-en.m4a", S + "fatti.json", C + "fonti/a1b2c3",
              S + "tokens/\(id[0]).json", S + "ModelloBase/Qwen3.5-2B-4bit/model.safetensors", S + "ModelloBase/Ternary-Bonsai-2-9B-mlx-2bit/model.safetensors",
              S + "ModelloBase/Qwen3.5-4B-MLX-4bit/.model.safetensors.parte", S + "Voce/supertonic-3/onnx/a.onnx", S + "Voce/supertonic-3/onnx/b.onnx.parte",
              S + "ai-al-lavoro.json", C + "com.canaliai.app/Cache.db", D + "Soggetti creati/creato_ape.json", D + "Soggetti creati/creato_ape.splat", D + "Oggetti creati/tazza.json"]
// avanzi sicuri
let avanzi = [D + "canaliai-setup.applied.json", D + "Videos/\(id[1]).video.mp4", D + "Videos/\(id[1]).caf", D + "Videos/\(id[1]).m4a", D + "Videos/\(id[1]).music.tmp",
              D + "Models/.canaliai-qwen-download/tokenizer.json", D + "Adattatori/.vecchio-usb/adapters.safetensors", D + "Adattatori/.importo/adapter_config.json",
              D + "lavori-mac/.tolto-\(id[4])/lavoro.json", S + "ModelloBase/Qwen3.5-2B-4bit/.model.safetensors.parte", S + "Voce/supertonic-3/onnx/a.onnx.parte",
              C + "huggingface/hub/models--mlx-community--Qwen3-4B-4bit/blobs/abc.incomplete", C + "huggingface/hub/.locks/x"]
// addestramenti di prima: quello di serie e quelli del Mac ricavati da lui, anche se qualcuno li credesse in uso
let vecchiAdattatori = [("canaliai-20261221-074900", #"{"id":"ffc7e9fb23ac55f2","esempi":109}"#), ("canaliai-20261224-101010", #"{"id":"1111222233334444","iniziale":false,"esempi":115}"#)]
let nuoviAdattatori = [("buono", #"{"id":"5555666677778888","origine":"utente","esempi":31}"#), ("prima", #"{"id":"9999000011112222","esempi":40}"#)]
// da chiedere
let chiedere = [D + "Giri/\(id[2])/scena.json", D + "Videos/\(id[2]).mp4", D + "Videos/vacanze.mp4", D + "Videos/registrazione.m4a", D + "Videos/\(id[5]).mp4", D + "Models/bonsai-mio/model.safetensors",
                D + "Models/.importo-import/x.safetensors", D + "Adattatori/prima/adapters.safetensors", D + "Esempi/b.jpg", D + "Canali/Tolto/memoria.md",
                D + "Soggetti creati/In prova/interi/creato_vulcano.splat", D + "Inbox/file.pdf", D + "parte1.canaliai", D + "bonsai.gguf", D + "Appunti.txt", D + "huggingface/models/x/model.safetensors",
                S + "ModelloBase/Sconosciuto/model.safetensors", S + "Altro/x", S + "Voce/altra/x", C + "strana/x"]
for p in tenere + avanzi + chiedere { scrivi(p) }
func scheda(_ n: String, _ j: String) { try! Data(j.utf8).write(to: casa.appendingPathComponent(D + "Adattatori/" + n + "/canaliai.json")) }
// un modello intero nella vecchia cache: i pesi sono un collegamento verso blobs
let hf = C + "huggingface/hub/models--mlx-community--Qwen3-1.7B-4bit"
scrivi(hf + "/blobs/pesi", 500)
try! fm.createDirectory(at: casa.appendingPathComponent(hf + "/snapshots/r1"), withIntermediateDirectories: true)
try! fm.createSymbolicLink(atPath: casa.appendingPathComponent(hf + "/snapshots/r1/model.safetensors").path, withDestinationPath: "../../blobs/pesi")
// trappole: collegamenti verso fuori
scrivi("segreto/foto.jpg", in: fuori); scrivi("segreto/\(id[0]).caf", in: fuori)
try! fm.createSymbolicLink(at: casa.appendingPathComponent(D + "Collegata"), withDestinationURL: fuori.appendingPathComponent("segreto"))
try! fm.createSymbolicLink(at: casa.appendingPathComponent(D + "Videos/\(id[4]).caf"), withDestinationURL: fuori.appendingPathComponent("segreto/\(id[0]).caf"))
try! fm.createSymbolicLink(at: casa.appendingPathComponent(D + "Models/.trappola-download"), withDestinationURL: fuori.appendingPathComponent("segreto"))
try! fm.createSymbolicLink(at: casa.appendingPathComponent("tmp"), withDestinationURL: fuori.appendingPathComponent("segreto"))

var stato = StatoPulizia(databaseLetto: true, video: ["\(id[0]).mp4", "\(id[0]).jpg", "\(id[2]).mp4"], progetti: [id[0]], pubblicati: ["\(id[2]).mp4": "Il mare"], foto: ["Esempi/a.jpg"], canali: ["Mio"],
                         modelloInUso: "in-uso", adattatoriInUso: ["buono"], modelliApp: ["Qwen3.5-2B-4bit": "2B", "Qwen3.5-4B-MLX-4bit": "4B", "Ternary-Bonsai-2-9B-mlx-2bit": "Bonsai 9B"], basePronto: true)
func pulitore(_ s: StatoPulizia? = nil, casa c: URL = casa) -> StorageCleaner {
    StorageCleaner(documenti: c.appendingPathComponent("Documents"), supporto: c.appendingPathComponent("Library/Application Support"), cache: c.appendingPathComponent("Library/Caches"), stato: s ?? stato)
}
let inv = pulitore().inventario()
func classe(_ p: String) -> VoceSpazio.Classe? { inv.filter { p == $0.percorso || p.hasPrefix($0.percorso + "/") }.max { $0.percorso.count < $1.percorso.count }?.classe }
for p in tenere { prova(classe(p) == .necessario, "necessario: \(p) -> \(String(describing: classe(p)))") }
for p in avanzi { prova(classe(p) == .avanzo, "avanzo: \(p) -> \(String(describing: classe(p)))") }
for p in chiedere { prova(classe(p) == .chiedi, "da chiedere: \(p) -> \(String(describing: classe(p)))") }
prova(inv.first { $0.percorso == hf }?.classe == .chiedi && inv.first { $0.percorso == hf }?.byte == 500, "modello intero nella vecchia cache: si chiede, e pesa quanto pesa")
prova(inv.first { $0.percorso.hasSuffix(id[2] + ".mp4") }?.nome == "Il mare", "il video pubblicato ha il suo titolo")
prova(Set(inv.map(\.percorso)).count == inv.count, "nessuna voce doppia")
let peso = inv.reduce(Int64(0)) { $0 + $1.byte }
prova(peso == Int64(10 * (tenere.count + avanzi.count + chiedere.count) + 500), "il totale torna (niente contato due volte): \(peso)")

// la pulizia grande: cosa va via da solo, e cosa si chiede ancora
do {
    var s = stato; s.grande = .tutto; s.modelloInUso = nil
    s.finiti = [id[0]]; s.suYouTube = [:]; s.superati = ["Qwen3.5-2B-4bit"]
    func via(_ s: StatoPulizia) -> Set<String> { Set(pulitore(s).inventario().filter { $0.classe == .avanzo }.map(\.percorso)) }
    let senza = via(s), modello = [D + "Models/bonsai-mio", D + "Models/in-uso", D + "Models/.importo-import", D + "Adattatori/prima", S + "ModelloBase/Sconosciuto", S + "ModelloBase/Qwen3.5-2B-4bit", D + "parte1.canaliai", hf]
    prova(senza.isDisjoint(with: modello), "modello non provato: i vecchi restano \(senza.intersection(modello))")
    prova(senza.isSuperset(of: [D + "Giri/\(id[2])", D + "Videos/\(id[2]).mp4", D + "Esempi/b.jpg", S + "Voce/altra", C + "strana", C + "fonti", D + "canaliai-chat.rotta.json"]), "cose vecchie: \(senza.sorted())")
    s.modelloBuono = true
    let con = via(s)
    prova(con.isSuperset(of: modello), "modello provato: mancano \(Set(modello).subtracting(con))")
    let mai = [D + "Videos/vacanze.mp4", D + "Videos/registrazione.m4a", D + "Videos/\(id[5]).mp4", D + "Videos/\(id[0]).mp4", D + "Canali/Tolto", D + "Canali/Mio", D + "Inbox/file.pdf", D + "Appunti.txt", D + "bonsai.gguf", S + "Altro", S + "tokens",
               D + "canaliai.json", D + "lavori-mac", S + "ModelloBase/Ternary-Bonsai-2-9B-mlx-2bit", D + "Adattatori/buono", S + "insieme"]
    prova(con.isDisjoint(with: mai), "mai da soli: \(con.intersection(mai))")
    prova(Set(pulitore(s).sciolti().map(\.percorso)) == [D + "Videos/vacanze.mp4", D + "Videos/registrazione.m4a", D + "Videos/\(id[5]).mp4"], "da chiedere: \(pulitore(s).sciolti().map(\.percorso))")
    s.grande = .modelli; s.modelliVecchi = [D + "Models/bonsai-mio"]
    let dopo = via(s); prova(dopo.contains(D + "Models/bonsai-mio") && dopo.isDisjoint(with: Set(modello).subtracting([D + "Models/bonsai-mio"])) && !dopo.contains(D + "Esempi/b.jpg"), "solo i modelli segnati: \(dopo.sorted())")
    s.grande = .tutto; s.databaseLetto = false
    prova(!via(s).contains { $0.hasPrefix(D + "Videos/") && !avanzi.contains($0) }, "elenco non letto: nessun video")
}

// neppure con la conferma, e nemmeno le preferenze delle parti nuove
prova(pulitore().togli([S + "fatti.json", C + "fonti", D + "canaliai-conversazioni.json", D + "Canali/Mio", D + "canaliai-programmino-\(id[0]).json"], confermate: true).tolte.isEmpty, "fatti, fonti, conversazioni e cartelle dei canali: mai, nemmeno confermate")
let chiaviVive = ["macStudio.aperti", "macStudio.coda", "caricamenti.aperti", "autopilota.aperto", "avvisi", "avvisoPersonaggi", "quotaSottotitoli", "quotaBlockedUntil", "chatAperta", "notte.luce", "browserMode", "monetizza-\(id[0])"]
prova(StorageCleaner.chiaviMorte(chiaviVive, canali: []).isEmpty, "le preferenze delle parti nuove restano")

// senza database o senza chat non si giudica
var cieco = stato; cieco.databaseLetto = false; cieco.foto = nil
let ic = pulitore(cieco).inventario()
prova(ic.filter { $0.gruppo == .video || $0.gruppo == .foto || $0.gruppo == .canali }.allSatisfy { $0.classe == .necessario }, "database illeggibile: video, foto e canali non si toccano")
var senzaBase = stato; senzaBase.basePronto = false
scrivi(C + "huggingface/hub/models--mlx-community--Qwen3.5-2B-4bit/blobs/x")
prova(pulitore(senzaBase).inventario().first { $0.percorso.hasSuffix("Qwen3.5-2B-4bit") && $0.percorso.hasPrefix(C) }?.classe == .necessario, "la vecchia copia del modello base serve finche' non c'e' quella nuova")
// l'addestramento vecchio si toglie, quello fatto coi tuoi esempi no
for (n, j) in vecchiAdattatori { scrivi(D + "Adattatori/\(n)/adapters.safetensors"); scheda(n, j) }
for (n, j) in nuoviAdattatori { scheda(n, j) }
var conVecchi = stato; conVecchi.adattatoriInUso.formUnion(vecchiAdattatori.map(\.0))
let ia = pulitore(conVecchi).inventario()
prova(vecchiAdattatori.allSatisfy { v in ia.first { $0.percorso == D + "Adattatori/" + v.0 }?.classe == .avanzo }, "addestramenti di serie e ricavati: avanzi")
prova(ia.first { $0.percorso == D + "Adattatori/buono" }?.classe == .necessario && ia.first { $0.percorso == D + "Adattatori/prima" }?.classe == .chiedi, "addestramenti dell'utente: restano")
prova(!AdattatoreVecchio.e(Data("rotto".utf8)) && !AdattatoreVecchio.e(Data(#"{"iniziale":false,"origine":"utente"}"#.utf8)), "scheda illeggibile o dell'utente: non e' vecchio")
let tolti = pulitore(conVecchi).togli(Set(vecchiAdattatori.map { D + "Adattatori/" + $0.0 }), confermate: false)
prova(tolti.tolte.count == 2 && !ce(D + "Adattatori/canaliai-20261221-074900") && ce(D + "Adattatori/buono/canaliai.json") && ce(D + "canaliai-training.jsonl"), "tolti solo quelli: \(tolti)")
// chi scrive adesso
scrivi(D + "Models/.nuovo-download/x", nuovo: true); scrivi(D + "Adattatori/.adesso-usb/x", nuovo: true)
let ora = pulitore().inventario()
prova(ora.filter { $0.percorso.contains(".nuovo-") || $0.percorso.contains(".adesso-") }.allSatisfy { $0.classe == .necessario }, "quello che si sta scrivendo non si tocca")
try! fm.removeItem(at: casa.appendingPathComponent(D + "Models/.nuovo-download")); try! fm.removeItem(at: casa.appendingPathComponent(D + "Adattatori/.adesso-usb"))

// percorsi cattivi
let pu = pulitore()
for p in ["Documents/../../fuori/segreto/foto.jpg", "/etc/passwd", "tmp/foto.jpg", "Documents/Collegata/foto.jpg", "Documents", "Documents/", "Documents//canaliai.json", "", "Library/Preferences/x"] {
    prova(pu.togli([p], confermate: true).tolte.isEmpty, "rifiutato: \(p)")
}
for p in tenere + ["Documents/Videos", "Library/Application Support/ModelloBase", "Library/Application Support/tokens"] { prova(pu.togli([p], confermate: true).tolte.isEmpty, "mai, neanche confermato: \(p)") }
prova(pu.togli(Set(chiedere), confermate: false).tolte.isEmpty, "senza conferma non si toglie niente di tuo")

// pulizia automatica
let e = pu.togliAvanzi()
prova(e.saltate.isEmpty, "saltate: \(e.saltate)")
for p in avanzi { prova(!ce(p), "tolto: \(p)") }
for p in tenere + chiedere + [hf + "/blobs/pesi"] { prova(ce(p), "ancora li': \(p)") }
prova(ce("segreto/foto.jpg", in: fuori) && ce("segreto/\(id[0]).caf", in: fuori), "fuori dall'app non e' cambiato niente")
prova(ce(D + "Collegata") && ce(D + "Videos/\(id[4]).caf") && ce(D + "Models/.trappola-download"), "i collegamenti restano dove sono")
prova(pu.togliAvanzi() == StorageCleaner.Esito(), "la seconda volta non c'e' niente da fare")

// con la conferma: solo quello scelto
let scelto = D + "Videos/\(id[2]).mp4"
let k = pu.togli([scelto, hf], confermate: true)
prova(k.tolte.count == 2 && k.byte == 510 && !ce(scelto) && !ce(hf) && ce(D + "Videos/vacanze.mp4"), "tolti solo i due scelti")
// cambiato fra l'elenco e la conferma: il video e' tornato in uso
var dopo = stato; dopo.video.insert("\(id[5]).mp4")
prova(pulitore(dopo).togli([D + "Videos/\(id[5]).mp4"], confermate: true).tolte.isEmpty, "se nel frattempo serve, resta")

// la cartella stessa e' un collegamento
let finta = base.appendingPathComponent("finta"); try! fm.createDirectory(at: finta, withIntermediateDirectories: true)
try! fm.createSymbolicLink(at: finta.appendingPathComponent("Documents"), withDestinationURL: casa.appendingPathComponent("Documents"))
prova(pulitore(casa: finta).inventario().isEmpty, "Documents che e' un collegamento: non si guarda")

// preferenze
let chiavi = ["pcCode", "lanURL", "mlxModel", "largeModelTrying", "voceVelocita.it", "voceVelocita2.it-IT.x", "trending-\(id[0])", "trending-\(id[1])", "trending-altro", "googleClientId", "engine", "modelloScelto", "macStudio.testiCurati", "macStudio.aperti", "macStudio.aperto"]
prova(Set(StorageCleaner.chiaviMorte(chiavi, canali: [id[0]])) == ["pcCode", "lanURL", "mlxModel", "largeModelTrying", "voceVelocita.it", "trending-\(id[1])", "macStudio.aperto"], "chiavi morte: \(StorageCleaner.chiaviMorte(chiavi, canali: [id[0]]))")

print(errori == 0 ? "pulizia: tutte e \(fatte) le prove riuscite" : "pulizia: \(errori) prove fallite su \(fatte)")
try? fm.removeItem(at: base)
exit(errori == 0 ? 0 : 1)
