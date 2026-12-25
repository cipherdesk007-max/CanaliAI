// Aggiornamento dalle versioni vecchie: dopo, tutto quello che conta dev'essere identico byte per byte, anche se l'app si chiude in un
// punto qualsiasi. Uso: prova <cartella coi dati seminati> <cartella di lavoro> | prova figlio <casa> <chiudi al passo> <modo>
import Foundation
#if canImport(Glibc)
import Glibc
#endif

let fm = FileManager.default
let S = "Library/Application Support/", VERSIONE = "3.0 (99)"
let args = CommandLine.arguments

/// Come AppStore, coi tipi di oggi. La parte che legge il database e' presa dal suo codice (prova.sh).
func leggiDB(_ d: Data) -> (canali: [Channel], video: [VideoProject])? {
    guard LettoreDB.leggibile(d) else { return nil }
    let x = LettoreDB.leggi(d)
    return (x.channels, x.projects)
}
func leggibile(_ n: String, _ d: Data) -> Bool {
    switch n {
    case Migrazione.database: LettoreDB.leggibile(d)
    case "canaliai-chat.json": (try? JSONDecoder().decode([ChatMessage].self, from: d)) != nil
    default: (try? JSONSerialization.jsonObject(with: d)) != nil
    }
}

/// Da qui nessun file puo' superare 200 byte: scrivere fallisce come col disco pieno.
func limita() {
    var r = rlimit(rlim_cur: 200, rlim_max: 200)
    #if canImport(Glibc)
    setrlimit(__rlimit_resource_t(RLIMIT_FSIZE.rawValue), &r)
    #else
    setrlimit(RLIMIT_FSIZE, &r)
    #endif
}

final class Passi: @unchecked Sendable { var n = 0; var chiudi = 0; func passo(_ s: String) { n += 1; if n == chiudi { _exit(9) } } }

func migrazione(_ casa: URL, _ versione: String = VERSIONE) -> Migrazione {
    var m = Migrazione(documenti: casa.appendingPathComponent("Documents"), supporto: casa.appendingPathComponent(String(S.dropLast())), versione: versione)
    m.leggibile = leggibile
    return m
}
func pulitore(_ casa: URL, doppioni: [String]) -> StorageCleaner {
    var s = StatoPulizia()
    if let d = try? Data(contentsOf: casa.appendingPathComponent("Documents/canaliai.json")), let db = leggiDB(d) {
        s.databaseLetto = true
        s.video = Set(db.video.flatMap { [$0.videoFile, $0.thumbnailFile].compactMap { $0 } })
        s.progetti = Set(db.video.map(\.id.uuidString))
        s.canali = Set(db.canali.map(\.title))
    }
    s.foto = ["Esempi/foto-mare.jpg"]
    s.adattatoriInUso = ["canaliai-20261220-101010"]
    s.modelloInUso = "mio-modello"
    s.modelliApp = ["Qwen3.5-2B-4bit": "2B", "Qwen3.5-4B-MLX-4bit": "4B", "Ternary-Bonsai-2-9B-mlx-2bit": "Bonsai 9B"]
    s.basePronto = true
    // come Aggiornamento.prova: il file e la sua copia a meta'
    s.doppioni = Dictionary(uniqueKeysWithValues: doppioni.flatMap { [$0, $0 + ".parte"] }.map { ($0, "Voce scaricata prima") })
    return StorageCleaner(documenti: casa.appendingPathComponent("Documents"), supporto: casa.appendingPathComponent(String(S.dropLast())), cache: casa.appendingPathComponent("Library/Caches"), stato: s)
}
/// Un'apertura dell'app: copia di riserva, pulizia, messaggio in chat (qui un file fuori dalla casa, una riga per messaggio).
func apri(_ casa: URL, chiudi: Int = 0, doppioni: [String] = [], rimandati: Bool = false, versione: String = VERSIONE, altro: @escaping () -> [String: String] = { [:] }) -> Migrazione.Diario? {
    var m = migrazione(casa, versione)
    let passi = Passi(); passi.chiudi = chiudi
    m.passo = { passi.passo($0) }
    var preparato: Migrazione.Diario?
    if let d = m.diario, d.fase != .riserva { if d.rimandati { m.riprovaDoppioni() } } else { preparato = m.prepara(preferenze: Data("impostazioni".utf8)) }
    var d = m.diario ?? preparato   // col disco pieno il diario non si riesce nemmeno a scrivere
    if d?.fase == .pulizia { d = m.pulisci(pulitore(casa, doppioni: doppioni), rimandati: rimandati, altro: altro) }
    if var x = d, x.detto != (x.problema ?? "ok"), !x.nuova {
        let chat = casa.deletingLastPathComponent().appendingPathComponent(casa.lastPathComponent + ".chat")
        var t = (try? String(contentsOf: chat, encoding: .utf8)) ?? ""
        if !t.contains(x.messaggio.uuidString) { t += x.messaggio.uuidString + "\n"; try? t.write(to: chat, atomically: true, encoding: .utf8) }
        passi.passo("dopo il messaggio")
        x.detto = x.problema ?? "ok"; x.messaggio = UUID()
        try? m.scrivi(x)
        return m.diario ?? x
    }
    return d
}

if args.count > 4, args[1] == "figlio" {
    let modo = args[4]
    if modo == "pieno" { signal(SIGXFSZ, SIG_IGN); limita() }
    let d = apri(URL(fileURLWithPath: args[2]), chiudi: Int(args[3])!, doppioni: args.count > 5 ? args[5].components(separatedBy: "|").filter { !$0.isEmpty } : [])
    print(d?.problema ?? "ok")
    exit(0)
}

// MARK: attrezzi della prova

var errori = 0, fatte = 0
func ok(_ c: Bool, _ cosa: @autoclosure () -> String) { fatte += 1; if !c { errori += 1; print("NO  \(cosa())") } }

/// Percorso -> contenuto e data, di ogni file; le cose della migrazione stanno a parte.
func foto(_ casa: URL, tutto: Bool = false) -> [String: String] {
    var out: [String: String] = [:]
    func guarda(_ p: String, _ n: String) {
        guard let a = try? fm.attributesOfItem(atPath: p) else { return }
        if a[.type] as? FileAttributeType == .typeDirectory { for f in try! fm.contentsOfDirectory(atPath: p) { guarda(p + "/" + f, n.isEmpty ? f : n + "/" + f) }; return }
        if !tutto, n.hasPrefix(S + "Riserva/") || n == S + "aggiornamento.json" { return }
        out[n] = (try! Data(contentsOf: URL(fileURLWithPath: p))).base64EncodedString() + " \((a[.modificationDate] as! Date).timeIntervalSince1970)"
    }
    guarda(casa.path, "")
    return out
}
func figlio(_ casa: URL, _ passo: Int, _ modo: String, _ doppioni: [String]) -> (Int32, String) {
    let p = Process(), o = Pipe()
    p.executableURL = URL(fileURLWithPath: args[0])
    p.arguments = ["figlio", casa.path, "\(passo)", modo, doppioni.joined(separator: "|")]
    p.standardOutput = o
    try! p.run()
    let t = String(data: o.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)!
    p.waitUntilExit()
    return (p.terminationStatus, t.trimmingCharacters(in: .whitespacesAndNewlines))
}
func riserve(_ casa: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: casa.appendingPathComponent(S + "Riserva").path)) ?? []).sorted() }
func messaggi(_ casa: URL) -> Int { ((try? String(contentsOf: casa.deletingLastPathComponent().appendingPathComponent(casa.lastPathComponent + ".chat"), encoding: .utf8)) ?? "").split(separator: "\n").count }

struct Seme: Decodable { var versione: String; var avanzi: [String]; var doppioni: [String] }
let semi = URL(fileURLWithPath: args[1]), lavoro = URL(fileURLWithPath: args[2])
try! fm.createDirectory(at: lavoro, withIntermediateDirectories: true)
var numero = 0
func copiaDi(_ v: String) -> URL {
    numero += 1
    let u = lavoro.appendingPathComponent("casa\(numero)")
    // cp -p: le date restano quelle
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/cp"); p.arguments = ["-Rp", semi.appendingPathComponent(v).path, u.path]
    try! p.run(); p.waitUntilExit()
    return u
}
/// Deve sparire solo quello che era previsto, il resto identico.
func uguale(_ casa: URL, _ prima: [String: String], meno via: [String], _ dove: String) {
    let dopo = foto(casa)
    let spariti = Set(prima.keys).subtracting(dopo.keys)
    ok(spariti == Set(via), "\(dove): spariti \(spariti.subtracting(via).sorted()), rimasti \(Set(via).subtracting(spariti).sorted())")
    ok(dopo.allSatisfy { prima[$0.key] == $0.value }, "\(dove): cambiati \(dopo.filter { prima[$0.key] != $0.value }.keys.sorted())")
}

let versioni = try! fm.contentsOfDirectory(atPath: semi.path).filter { !$0.hasSuffix(".json") }.sorted()
let seme = Dictionary(uniqueKeysWithValues: versioni.map { v in (v, try! JSONDecoder().decode(Seme.self, from: Data(contentsOf: semi.appendingPathComponent(v + ".json")))) })

// MARK: ogni versione pubblicata

for v in versioni {
    let casa = copiaDi(v), s = seme[v]!, prima = foto(casa)
    let db = leggiDB(try! Data(contentsOf: casa.appendingPathComponent("Documents/canaliai.json")))
    ok(db?.canali.map(\.title) == ["Mare Prova", "Spazio Prova", "Bozza Prova"] && db?.video.count == 4, "\(v): canali e video si leggono")
    ok(db?.canali[0].youtubeChannelId == "UCfinto0" && db?.canali[0].lessons.count == 2 && db?.canali[0].isConnected == true, "\(v): canale collegato e lezioni")
    ok(db?.video[1].youtubeVideoId == "finto" && db?.video[1].views == 1200 && db?.video[0].shots.count == 2 && db?.video[0].prompts.count == 1, "\(v): dati dei video")
    if let d = try? Data(contentsOf: casa.appendingPathComponent("Documents/canaliai-chat.json")) {
        let c = try? JSONDecoder().decode([ChatMessage].self, from: d)
        ok(c?.count == 4 && c?[1].rating == 1 && c?[0].text == "fammi un video sul mare", "\(v): chat")
    }
    if let t = try? fm.contentsOfDirectory(atPath: casa.appendingPathComponent(S + "tokens").path) {
        ok(t.count == 2 && t.allSatisfy { (try? JSONDecoder().decode(GoogleAuth.Tokens.self, from: Data(contentsOf: casa.appendingPathComponent(S + "tokens/" + $0))))?.refreshToken == "finto-rinnovo" }, "\(v): accessi")
    }
    let d = apri(casa, doppioni: s.doppioni)
    ok(d?.fase == .fatta && d?.problema == nil && d?.detto == "ok" && d?.nuova == false, "\(v): finita (\(d?.problema ?? ""))")
    uguale(casa, prima, meno: s.avanzi + s.doppioni, v)
    ok(d!.byte > 0 && riserve(casa).count == 1 && messaggi(casa) == 1, "\(v): conto, riserva e messaggio")
    let r = casa.appendingPathComponent(S + "Riserva/" + riserve(casa)[0])
    ok(fm.contentsEqual(atPath: r.appendingPathComponent("canaliai.json").path, andPath: casa.appendingPathComponent("Documents/canaliai.json").path), "\(v): la riserva e' uguale")
    ok(!fm.fileExists(atPath: r.appendingPathComponent("tokens").path) && !(try! fm.contentsOfDirectory(atPath: r.path)).contains { $0.contains("log") || $0.contains("stato") }, "\(v): niente accessi nella riserva")
    // riaperta: non rifa' niente
    let dopo = foto(casa, tutto: true)
    _ = apri(casa, doppioni: s.doppioni)
    ok(foto(casa, tutto: true) == dopo && messaggi(casa) == 1, "\(v): alla seconda apertura non cambia niente")
}

let U = versioni.last { seme[$0]!.versione == "346d629" }!, ultimo = seme[U]!

// MARK: chiusa in ogni punto

for v in [U, versioni.first { seme[$0]!.versione == "44e2bc4" }!] {
    let s = seme[v]!
    var n = 1
    while true {
        let casa = copiaDi(v), prima = foto(casa)
        let (stato, _) = figlio(casa, n, "", s.doppioni)
        if stato == 0 { ok(n > 15, "\(v): troppo pochi punti (\(n))"); break }
        ok(stato == 9, "\(v): figlio finito con \(stato)")
        // a meta': gli intoccabili ci sono gia' tutti
        let meta = foto(casa), via = Set(s.avanzi + s.doppioni)
        ok(prima.allSatisfy { via.contains($0.key) || meta[$0.key] == $0.value }, "\(v) chiusa al passo \(n): manca qualcosa a meta'")
        // si chiude ancora, piu' avanti, e poi arriva in fondo
        _ = figlio(casa, max(1, n / 2), "", s.doppioni)
        let (fine, testo) = figlio(casa, 0, "", s.doppioni)
        ok(fine == 0 && testo == "ok", "\(v) chiusa al passo \(n): \(testo)")
        uguale(casa, prima, meno: s.avanzi + s.doppioni, "\(v) chiusa al passo \(n)")
        let d = migrazione(casa).diario!
        let peso = (s.avanzi + s.doppioni).reduce(Int64(0)) { $0 + Int64(Data(base64Encoded: String(prima[$1]!.split(separator: " ", omittingEmptySubsequences: false)[0]))!.count) }
        ok(d.fase == .fatta && d.byte == peso, "\(v) chiusa al passo \(n): liberati \(d.byte) invece di \(peso)")
        ok(messaggi(casa) == 1, "\(v) chiusa al passo \(n): \(messaggi(casa)) messaggi")
        ok(riserve(casa).allSatisfy { !$0.hasPrefix(".") } && (1...2).contains(riserve(casa).count), "\(v) chiusa al passo \(n): riserve \(riserve(casa))")
        try? fm.removeItem(at: casa)
        n += 1
    }
    print("\(s.versione): chiusa in \(n - 1) punti diversi")
}

// MARK: quando qualcosa non torna, non si cancella niente

func nonTocca(_ cosa: String, _ parola: String, _ prepara: (URL) -> Void, apri fai: (URL) -> Migrazione.Diario?) {
    let casa = copiaDi(U)
    prepara(casa)
    let prima = foto(casa), d = fai(casa)
    ok(d?.problema?.contains(parola) == true && d?.fase != .fatta, "\(cosa): \(d?.problema ?? "nessun problema")")
    uguale(casa, prima, meno: [], cosa)
    ok(Migrazione.messaggio(d!, .init(), leggibile: { "\($0)" }).contains("Non ho cancellato niente"), "\(cosa): lo dice")
}
func normale(_ c: URL) -> Migrazione.Diario? { apri(c, doppioni: ultimo.doppioni) }
let DB = "Documents/canaliai.json"
nonTocca("database rovinato", "canaliai.json e' rovinato", { try! Data("{\"channels\":[{".utf8).write(to: $0.appendingPathComponent(DB)) }, apri: normale)
nonTocca("database sparito", "manca l'elenco", { try! fm.removeItem(at: $0.appendingPathComponent(DB)) }, apri: normale)
nonTocca("chat rovinata", "canaliai-chat.json e' rovinato", { try! Data("[{]".utf8).write(to: $0.appendingPathComponent("Documents/canaliai-chat.json")) }, apri: normale)
nonTocca("poco spazio", "non c'e' posto", { _ in }) { c in
    var m = migrazione(c); m.libero = { 1_000_000 }
    return m.prepara(preferenze: nil)
}
nonTocca("riserva rovinata prima di pulire", "copia di riserva", { _ in }) { c in
    let m = migrazione(c); m.prepara(preferenze: nil)
    try! Data("x".utf8).write(to: c.appendingPathComponent(S + "Riserva/" + riserve(c)[0] + "/canaliai.json"))
    return m.pulisci(pulitore(c, doppioni: ultimo.doppioni))
}
do {   // e poi si riprende da sola: riserva nuova, pulizia fatta
    let c = copiaDi(U), prima = foto(c), m = migrazione(c)
    m.prepara(preferenze: nil)
    try! Data("x".utf8).write(to: c.appendingPathComponent(S + "Riserva/" + riserve(c)[0] + "/canaliai.json"))
    _ = m.pulisci(pulitore(c, doppioni: []))
    ok(normale(c)?.fase == .fatta, "dopo una riserva rovinata riparte"); uguale(c, prima, meno: ultimo.avanzi + ultimo.doppioni, "riserva rifatta")
}
do {   // il disco si riempie davvero mentre scrive (limite di 200 byte per file)
    let c = copiaDi(U), prima = foto(c)
    let (s, t) = figlio(c, 0, "pieno", ultimo.doppioni)
    ok(s == 0 && t != "ok", "disco pieno: \(s) \(t)"); uguale(c, prima, meno: [], "disco pieno")
    ok(normale(c)?.fase == .fatta, "liberato il disco, finisce"); uguale(c, prima, meno: ultimo.avanzi + ultimo.doppioni, "dopo il disco pieno")
}
if args.count > 3 {   // una partizione vera, piccola e piena (solo dove si puo' montare)
    numero += 1
    let c = copiaDi(U), p = URL(fileURLWithPath: args[3]).appendingPathComponent("casa"), prima = foto(c)
    try! fm.moveItem(at: c, to: p)
    let tappo = p.deletingLastPathComponent().appendingPathComponent("tappo")
    _ = fm.createFile(atPath: tappo.path, contents: nil)
    let h = try! FileHandle(forWritingTo: tappo); while (try? h.write(contentsOf: Data(count: 4096))) != nil {}
    try? h.close()
    let (s, t) = figlio(p, 0, "", ultimo.doppioni)
    ok(s == 0 && t != "ok", "partizione piena: \(s) \(t)")
    let dopo = foto(p); ok(prima.allSatisfy { dopo[$0.key]?.split(separator: " ").first == $0.value.split(separator: " ").first }, "partizione piena: qualcosa e' cambiato")
    try! fm.removeItem(at: tappo)
    ok(normale(p)?.fase == .fatta, "partizione liberata: finisce")
    print("partizione piena: \(t)")
}
do {   // il database non si legge quando e' ora di pulire
    let c = copiaDi(U), m = migrazione(c)
    m.prepara(preferenze: nil)
    let prima = foto(c)
    var p = pulitore(c, doppioni: ultimo.doppioni); p.stato.databaseLetto = false
    ok(m.pulisci(p)?.problema?.contains("elenco dei canali") == true, "database non letto"); uguale(c, prima, meno: [], "database non letto")
}

// MARK: accessi, doppioni non provati, nuova installazione, versione dopo

do {
    let c = copiaDi(U)
    try! fm.removeItem(at: c.appendingPathComponent(S + "tokens"))   // accessi solo nel Portachiavi, o persi
    let prima = foto(c), d = apri(c, doppioni: ultimo.doppioni)
    ok(d?.fase == .fatta && d?.problema == nil, "senza file degli accessi"); uguale(c, prima, meno: ultimo.avanzi + ultimo.doppioni, "senza file degli accessi")
    let t = Migrazione.messaggio(d!, .init(canali: 3, video: 4, messaggi: 4, lezioni: 1, daRicollegare: ["Mare Prova"], dentro: ["la voce naturale"]), leggibile: { "\($0) byte" })
    ok(t.contains("Da ricollegare a YouTube (Canali > Collega): Mare Prova.") && t.contains("3 canali, 4 video, 4 messaggi della chat e 1 cosa imparata"), "messaggio: \(t)")
    print(t)
}
do {   // un accesso cambia durante la pulizia: lo si dice
    var giro = 0
    let d = apri(copiaDi(U), altro: { giro += 1; return ["accesso di Mare Prova": "\(giro)"] })
    ok(d?.problema?.contains("accesso di Mare Prova") == true, "accesso cambiato: \(d?.problema ?? "-")")
}
do {   // la voce dentro l'app non si e' potuta provare: la copia resta, senza messaggi in piu'; la volta dopo si toglie
    let c = copiaDi(U), prima = foto(c), d = apri(c, rimandati: true)
    ok(d?.fase == .fatta && d?.rimandati == true, "rimandata"); uguale(c, prima, meno: ultimo.avanzi, "voce non provata")
    let e = apri(c, doppioni: ultimo.doppioni)
    ok(e?.fase == .fatta && e?.rimandati == false && messaggi(c) == 1, "provata dopo"); uguale(c, prima, meno: ultimo.avanzi + ultimo.doppioni, "voce provata dopo")
}
do {
    numero += 1
    let c = lavoro.appendingPathComponent("nuova")
    let d = apri(c)
    ok(d?.fase == .fatta && d?.nuova == true && messaggi(c) == 0 && riserve(c).isEmpty, "app appena installata: niente da dire")
}
do {   // le versioni dopo: restano due riserve, sempre le ultime
    let c = copiaDi(U)
    var viste: [String] = []
    for i in 0..<4 { ok(apri(c, versione: "3.\(i)")?.fase == .fatta, "versione 3.\(i)"); viste.append(contentsOf: riserve(c).filter { !viste.contains($0) }); usleep(3000) }
    ok(viste.count == 4 && riserve(c) == Array(viste.suffix(2)), "riserve: \(riserve(c)) di \(viste)")
}
do {   // un collegamento verso fuori non si segue
    let c = copiaDi(U), fuori = lavoro.appendingPathComponent("fuori")
    try! fm.createDirectory(at: fuori, withIntermediateDirectories: true); try! Data("mio".utf8).write(to: fuori.appendingPathComponent("vocoder.onnx"))
    let v = c.appendingPathComponent(S + "Voce/supertonic-3/onnx")
    try! fm.removeItem(at: v); try! fm.createSymbolicLink(at: v, withDestinationURL: fuori)
    _ = apri(c, doppioni: ultimo.doppioni)
    ok(fm.fileExists(atPath: fuori.appendingPathComponent("vocoder.onnx").path), "collegamento seguito")
}
print(errori == 0 ? "aggiornamento: tutte e \(fatte) le prove riuscite" : "aggiornamento: \(errori) errori su \(fatte)")
exit(errori == 0 ? 0 : 1)
