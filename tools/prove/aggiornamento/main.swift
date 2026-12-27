// Aggiornamento dalle versioni vecchie: dopo, tutto quello che conta dev'essere identico byte per byte, anche se l'app si chiude in un
// punto qualsiasi. Uso: prova <cartella coi dati seminati> <cartella di lavoro> | prova figlio <casa> <chiudi al passo> <modo>
import Foundation
#if canImport(Glibc)
import Glibc
#endif

let fm = FileManager.default
let S = "Library/Application Support/", VERSIONE = "3.0 (99)"
let args = CommandLine.arguments

/// Come AppStore, coi tipi di oggi. Il database lo legge Archivio.swift, quello vero.
func leggiDB(_ d: Data) -> (canali: [Channel], video: [VideoProject])? {
    guard Archivio.leggibile(d) else { return nil }
    let x = Archivio.leggi(d).dati
    return (x.channels, x.projects)
}
func leggibile(_ n: String, _ d: Data) -> Bool {
    switch n {
    case Migrazione.database: Archivio.leggibile(d)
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
    m.salvabili = Archivio.salvabili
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
    if var x = d, x.detto != x.chiave, !x.nuova {
        let chat = casa.deletingLastPathComponent().appendingPathComponent(casa.lastPathComponent + ".chat")
        var t = (try? String(contentsOf: chat, encoding: .utf8)) ?? ""
        if !t.contains(x.messaggio.uuidString) { t += x.messaggio.uuidString + "\n"; try? t.write(to: chat, atomically: true, encoding: .utf8) }
        passi.passo("dopo il messaggio")
        x.detto = x.chiave; x.messaggio = UUID()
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

func nonTocca(_ cosa: String, _ parola: String, daParte: String? = nil, _ prepara: (URL) -> Void, apri fai: (URL) -> Migrazione.Diario?) {
    let casa = copiaDi(U)
    prepara(casa)
    let prima = foto(casa), d = fai(casa)
    ok(d?.problema?.contains(parola) == true && d?.fase != .fatta, "\(cosa): \(d?.problema ?? "nessun problema")")
    if let n = daParte {   // l'originale rovinato e' stato messo da parte, uguale
        let u = casa.appendingPathComponent("Documents/" + n)
        ok((try? Data(contentsOf: u)).map { d in prima.values.contains { $0.hasPrefix(d.base64EncodedString() + " ") } } == true, "\(cosa): da parte"); try? fm.removeItem(at: u)
    }
    uguale(casa, prima, meno: [], cosa)
    ok(Migrazione.messaggio(d!, .init(), leggibile: { "\($0)" }).contains("Non ho cancellato niente"), "\(cosa): lo dice")
}
func normale(_ c: URL) -> Migrazione.Diario? { apri(c, doppioni: ultimo.doppioni) }
let DB = "Documents/canaliai.json"
nonTocca("database rovinato", "canaliai.json e' rovinato", daParte: "canaliai-rotto.json", { try! Data("{\"channels\":[{".utf8).write(to: $0.appendingPathComponent(DB)) }, apri: normale)
nonTocca("database sparito", "manca l'elenco", { try! fm.removeItem(at: $0.appendingPathComponent(DB)) }, apri: normale)
nonTocca("chat rovinata", "canaliai-chat.json e' rovinato", daParte: "canaliai-chat.rotta.json", { try! Data("[{]".utf8).write(to: $0.appendingPathComponent("Documents/canaliai-chat.json")) }, apri: normale)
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
    ok(t.contains("l'addestramento vecchio, fatto con esempi non tuoi") && t.contains("I tuoi esempi restano"), "dice dell'addestramento vecchio: \(t)")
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

// MARK: dati persi: la copia buona resta, il problema non si dimentica, si rimette

let CHAT = "Documents/canaliai-chat.json"
func leggi(_ c: URL, _ p: String) -> Data? { try? Data(contentsOf: c.appendingPathComponent(p)) }
func scrivi(_ c: URL, _ p: String, _ d: Data) { try! d.write(to: c.appendingPathComponent(p)) }
/// Come AppStore.init dopo l'aggiornamento: legge l'elenco e lo riscrive, anche vuoto.
func appStore(_ c: URL, _ versione: String = VERSIONE) {
    let m = migrazione(c, versione), u = c.appendingPathComponent(DB)
    let prima = try? Data(contentsOf: u)
    let letto = Archivio.apri(u) { m.recupera() }
    ok(letto.siSalva, "si puo' salvare: \(letto.avviso ?? "")")
    if prima != nil || fm.fileExists(atPath: u.path) { try! JSONEncoder().encode(letto.dati).write(to: u, options: .atomic) }
    else if !m.daNonSvuotare { try! JSONEncoder().encode(Archivio(channels: [], projects: [])).write(to: u, options: .atomic) }
}
/// Una casa gia' aggiornata alla 3.0 (1), con la sua copia buona.
func sana() -> (URL, String) {
    let c = copiaDi(U)
    ok(apri(c, doppioni: ultimo.doppioni, versione: "3.0 (1)")?.fase == .fatta && riserve(c).count == 1, "3.0 (1)")
    return (c, riserve(c)[0])
}
func copiaIntera(_ c: URL, _ nome: String, _ prima: [String: String], _ dove: String) {
    ok(riserve(c).contains(nome), "\(dove): la copia buona non c'e' piu' (\(riserve(c)))")
    ok(leggi(c, S + "Riserva/" + nome + "/canaliai.json").map { prima[DB]!.hasPrefix($0.base64EncodedString() + " ") } == true, "\(dove): la copia buona e' cambiata")
}
/// Un canale su tre rovinato: gli altri si leggono.
func aMeta(_ d: Data) -> Data {
    var j = try! JSONSerialization.jsonObject(with: d) as! [String: Any], c = j["channels"] as! [Any]
    c[1] = ["title": 3]; j["channels"] = c
    return try! JSONSerialization.data(withJSONObject: j)
}
func titoli(_ c: URL) -> [String] { leggi(c, DB).flatMap(leggiDB)?.canali.map(\.title) ?? [] }

for (cosa, rovina) in [("elenco a meta'", { (c: URL) in scrivi(c, DB, aMeta(leggi(c, DB)!)) }), ("chat rovinata", { scrivi($0, CHAT, Data("[{".utf8)) }),
                       ("chat sparita", { try! fm.removeItem(at: $0.appendingPathComponent(CHAT)) }), ("elenco svuotato", { scrivi($0, DB, Data(#"{"channels":[],"projects":[]}"#.utf8)) })] {
    let (c, nome) = sana(), prima = foto(c)
    rovina(c)
    let avanzo = "Documents/canaliai-setup.applied.json"; scrivi(c, avanzo, Data("{}".utf8))
    for giro in 1...5 {   // dalla quarta apertura e' una versione ancora dopo
        let v = giro < 4 ? "3.0 (2)" : "3.0 (3)", d = apri(c, versione: v)
        ok(d?.fase == .riserva && d?.persi != nil && d?.problema != nil, "\(cosa), apertura \(giro): \(d?.fase.rawValue ?? "-") \(d?.problema ?? "nessun problema")")
        ok(leggi(c, avanzo) != nil, "\(cosa), apertura \(giro): ha pulito")
        copiaIntera(c, nome, prima, "\(cosa), apertura \(giro)")
        ok(riserve(c).count <= 5, "\(cosa): \(riserve(c).count) copie")
        appStore(c, v); scrivi(c, CHAT, Data("[]".utf8)); scrivi(c, "Documents/canaliai-regole.json", Data("{\"v\":\(giro)}".utf8))   // l'app va avanti e riscrive
        usleep(3000)
    }
    ok(messaggi(c) == 3, "\(cosa): \(messaggi(c)) messaggi")   // 3.0 (1), poi uno per versione
    let m = migrazione(c, "3.0 (3)"), r = m.rimedio, chat = cosa.hasPrefix("chat")
    ok(r?.file == [chat ? Migrazione.chat : Migrazione.database], "\(cosa): rimedio \(String(describing: r))")
    var conto = Migrazione.Conto(); conto.rimedio = r
    let t = Migrazione.messaggio(m.diario!, conto, leggibile: { "\($0)" })
    ok(t.contains(chat ? "copia di riserva con la chat, del" : "copia di riserva con 3 canali, del") && t.contains("Non ho cancellato niente"), "\(cosa): \(t)")
    if cosa == "elenco svuotato" {   // va bene cosi': si pulisce, non si richiede piu', la copia coi canali resta
        ok(m.accetta() && apri(c, versione: "3.0 (3)")?.fase == .fatta && leggi(c, avanzo) == nil, "accettato: pulisce")
        ok(apri(c, versione: "3.0 (4)")?.fase == .fatta, "accettato: la versione dopo non richiede"); copiaIntera(c, nome, prima, "accettato")
    } else {
        let adesso = leggi(c, chat ? CHAT : DB)!
        ok(m.rimetti(), "\(cosa): rimette")
        ok(prima[chat ? CHAT : DB]!.hasPrefix(leggi(c, chat ? CHAT : DB)!.base64EncodedString() + " "), "\(cosa): rimesso uguale")
        ok(foto(c).values.contains { $0.hasPrefix(adesso.base64EncodedString() + " ") }, "\(cosa): quello di adesso e' da parte")
        let d = apri(c, versione: "3.0 (3)")
        ok(d?.fase == .fatta && d?.persi == nil && leggi(c, avanzo) == nil, "\(cosa): dopo pulisce (\(d?.problema ?? ""))")
        ok(Migrazione.messaggio(d!, .init(canali: 3), leggibile: { "\($0)" }).contains(chat ? "Ho rimesso la chat dalla copia" : "Ho rimesso 3 canali dalla copia"), "\(cosa): dice cosa ha rimesso")
    }
    print("\(cosa): \(t)")
}
for (cosa, rovina) in [("elenco troncato", { (c: URL) in scrivi(c, DB, leggi(c, DB)!.prefix(300)) }), ("elenco sparito", { try! fm.removeItem(at: $0.appendingPathComponent(DB)) })] {
    for mezzo in [false, true] {   // con l'aggiornamento o fra uno e l'altro: torna da solo, prima che l'app scriva
        let (c, nome) = sana(), prima = foto(c), v = mezzo ? "3.0 (1)" : "3.0 (2)", dove = "\(cosa)\(mezzo ? ", stessa versione" : "")"
        rovina(c)
        if mezzo { appStore(c, v) }
        for _ in 1...2 {
            let d = apri(c, versione: v); appStore(c, v)
            ok(d?.fase == .fatta && d?.rimesso?.canali == 3 && titoli(c) == ["Mare Prova", "Spazio Prova", "Bozza Prova"], "\(dove): \(titoli(c)) \(d?.problema ?? "")")
            copiaIntera(c, nome, prima, dove)
        }
        ok(messaggi(c) == 2, "\(dove): \(messaggi(c)) messaggi")
        if mezzo { ok(!Migrazione.messaggio(migrazione(c, v).diario!, .init(canali: 3), leggibile: { "\($0)" }).contains("App aggiornata"), "\(dove): non e' un aggiornamento"); print(Migrazione.messaggio(migrazione(c, v).diario!, .init(canali: 3), leggibile: { "\($0)" })) }
    }
}
do {   // chiusa in ogni punto mentre rimette
    var n = 1
    while true {
        let (c, nome) = sana(), prima = foto(c)
        scrivi(c, DB, leggi(c, DB)!.prefix(300))
        let (s, _) = figlio(c, n, "", [])
        copiaIntera(c, nome, prima, "rimette, chiusa al passo \(n)")
        appStore(c)
        ok(titoli(c).count == 3 && apri(c)?.fase == .fatta, "rimette, chiusa al passo \(n): \(titoli(c))")
        ok(leggi(c, "Documents/canaliai-rotto.json")?.count == 300, "rimette, chiusa al passo \(n): l'originale")
        try? fm.removeItem(at: c)
        if s == 0 { ok(n > 10, "pochi punti: \(n)"); break }
        n += 1
    }
}
for (cosa, rovina) in [("mai una copia, elenco sparito", { (c: URL) in try! fm.removeItem(at: c.appendingPathComponent(DB)) }), ("mai una copia, elenco troncato", { scrivi($0, DB, leggi($0, DB)!.prefix(300)) })] {
    let c = copiaDi(U)
    rovina(c)
    for giro in 1...3 {
        let d = apri(c, doppioni: ultimo.doppioni); appStore(c)
        ok(d?.fase == .riserva && d?.persi != nil, "\(cosa), apertura \(giro)")
        ok(ultimo.avanzi.allSatisfy { fm.fileExists(atPath: c.appendingPathComponent($0).path) }, "\(cosa), apertura \(giro): ha pulito")
    }
    let m = migrazione(c), t = Migrazione.messaggio(m.diario!, .init(), leggibile: { "\($0)" })
    ok(m.rimedio == nil && !m.rimetti() && t.contains("Non ho una copia da rimettere") && !t.contains("con "), "\(cosa): \(t)")
    ok(m.accetta() && apri(c, doppioni: ultimo.doppioni)?.fase == .fatta, "\(cosa): accettato")
    print("\(cosa): \(t)")
}
do {   // due rotture diverse: restano tutti e due gli originali, e lo stesso non si copia due volte
    let c = copiaDi(U), m = migrazione(c)
    for t in ["uno", "uno", "due"] { scrivi(c, DB, Data(t.utf8)); m.mettiDaParte(Migrazione.database) }
    let v = try! fm.contentsOfDirectory(atPath: c.appendingPathComponent("Documents").path).filter { $0.hasPrefix("canaliai-rotto") }
    ok(Set(v.map { leggi(c, "Documents/" + $0)! }) == [Data("uno".utf8), Data("due".utf8)] && v.count == 2, "da parte: \(v)")
}
do {   // quello che si rimette si aggiunge: i canali di adesso restano com'erano, uno ricollegato non si sdoppia
    let copia = Archivio.leggi(leggi(copiaDi(U), DB)!).dati
    var ora = copia
    ora.channels[2].title = "Nuovo nome"; ora.channels.remove(at: 1)
    ora.channels[0].id = UUID(); ora.projects = []
    let x = Archivio.unisci(ora, copia: copia)
    ok(x.channels.map(\.title) == ["Mare Prova", "Nuovo nome", "Spazio Prova"], "unisci: \(x.channels.map(\.title))")
    ok(x.projects.count == copia.projects.count && x.projects.allSatisfy { p in x.channels.contains { $0.id == p.channelId } }, "unisci: video senza canale")
}

// MARK: un solo elenco di cose protette, con gestione, lavori, conversazioni e diario del calore

do {
    let nuovi = ["Documents/canaliai-gestione.json", "Documents/canaliai-lavori.json", "Documents/canaliai-conversazioni.json", S + "diario-calore.json", S + "fatti.json"]
    let c = copiaDi(U); for n in nuovi { scrivi(c, n, Data(#"{"prima":1}"#.utf8)) }
    let prima = foto(c), d = apri(c, doppioni: ultimo.doppioni, versione: "3.0 (1)")
    ok(d?.fase == .fatta && d?.problema == nil, "dati nuovi: \(d?.problema ?? "")"); uguale(c, prima, meno: ultimo.avanzi + ultimo.doppioni, "dati nuovi")
    for n in nuovi { ok(leggi(c, S + "Riserva/\(riserve(c)[0])/" + (n as NSString).lastPathComponent) == Data(#"{"prima":1}"#.utf8), "nella copia: \(n)") }
    // rovinati: si dice, l'originale resta da parte una volta sola, si rimettono
    for n in ["canaliai-gestione.json", "canaliai-lavori.json"] {
        scrivi(c, "Documents/" + n, Data("{rotto".utf8)); migrazione(c, "3.0 (1)").rovinato(n); migrazione(c, "3.0 (1)").rovinato(n)
        let v = try! fm.contentsOfDirectory(atPath: c.appendingPathComponent("Documents").path).filter { $0.hasPrefix((n as NSString).deletingPathExtension + ".rotta") }
        ok(v.count == 1 && leggi(c, "Documents/" + v[0]) == Data("{rotto".utf8), "da parte: \(v)")
    }
    let m = migrazione(c, "3.0 (1)")
    ok(m.rimedio?.file == [Migrazione.gestione, Migrazione.lavori] && m.rimedio?.cose == "le modifiche da confermare e i lavori su YouTube", "rimedio: \(m.rimedio?.cose ?? "-")")
    ok(m.rimetti() && leggi(c, "Documents/canaliai-lavori.json") == Data(#"{"prima":1}"#.utf8), "rimessi")
    // niente di protetto e' cancellabile, nemmeno con la conferma, comprese le copie da parte
    let p = pulitore(c, doppioni: ultimo.doppioni), tutti = StorageCleaner.protetti.map { $0.dove + "/" + $0.nome } + ["Documents/canaliai-rotto.json", "Documents/canaliai-gestione.rotta.json", S + "tokens/x.json"]
    for t in tutti { ok(StorageCleaner.vietato(t), "protetto: \(t)") }
    ok(p.togli(Set(tutti), confermate: true).tolte.isEmpty, "protetti con la conferma")
}
do {   // telefono pieno: l'originale rovinato non si riesce a mettere da parte, quindi non si salva sopra
    let c = copiaDi(U), u = c.appendingPathComponent(DB); try! Data("{".utf8).write(to: u)
    let l = Archivio.apri(u) { false }; ok(!l.siSalva && l.avviso?.contains("non salvo niente") == true, "senza copia non si salva")
    var j = try! JSONSerialization.jsonObject(with: leggi(copiaDi(U), DB)!) as! [String: Any]; var v = j["projects"] as! [[String: Any]]; let n = v.count; v[0]["shots"] = 5; j["projects"] = v
    try! JSONSerialization.data(withJSONObject: j).write(to: u)
    let x = Archivio.apri(u) { true }; ok(x.siSalva && x.dati.projects.count == n - 1 && x.dati.channels.count == 3 && x.avviso?.contains("1 video") == true, "un video rovinato: gli altri restano (\(x.avviso ?? ""))")
}

// MARK: il Mac scrive durante la pulizia

do {
    let c = copiaDi(U), pc = "Documents/canaliai-pc-stato.json"
    for p in ["Documents/Adattatori/.nuovo-usb"] { try! fm.createDirectory(at: c.appendingPathComponent(p), withIntermediateDirectories: true) }
    scrivi(c, pc, Data(#"{"ts":1}"#.utf8)); scrivi(c, "Documents/Adattatori/.nuovo-usb/a.safetensors", Data("a".utf8)); scrivi(c, "Documents/.canaliai-pc-stato.json.mac", Data("x".utf8))
    let d = apri(c, altro: {
        let t = leggi(c, pc)!.count
        scrivi(c, pc, Data("{\"ts\":\(t)00}".utf8)); scrivi(c, "Documents/Adattatori/.nuovo-usb/a.safetensors", Data(count: t)); try? fm.removeItem(at: c.appendingPathComponent("Documents/.canaliai-pc-stato.json.mac"))
        return [:]
    })
    ok(d?.fase == .fatta && d?.problema == nil, "col cavo: \(d?.problema ?? "")")
    // ma un file tuo che cambia si dice ancora, e si puo' rimettere
    let e = copiaDi(U)
    let f = apri(e, altro: { scrivi(e, CHAT, Data("[]".utf8)); return [:] })
    ok(f?.fase == .fatta && f?.problema?.contains(CHAT) == true && migrazione(e).rimedio?.file.contains(Migrazione.chat) == true, "chat cambiata: \(f?.problema ?? "-")")
}
print(errori == 0 ? "aggiornamento: tutte e \(fatte) le prove riuscite" : "aggiornamento: \(errori) errori su \(fatte)")
exit(errori == 0 ? 0 : 1)
