// Prove dello scarico dei modelli (Store/Specchio.swift): elenco del nostro progetto, pezzi, ripresa, impronte, strada di riserva.
// Il server finto e' server.py. Con "vero" al posto della porta guarda la release vera: elenco e due file piccoli.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1; print("NO  \(cosa)") } }
let fm = FileManager.default, casa = fm.temporaryDirectory.appendingPathComponent("specchio-" + UUID().uuidString)
try! fm.createDirectory(at: casa, withIntermediateDirectories: true)
/// sha256sum (Linux) o shasum (Mac): qui CryptoKit puo' non esserci.
@Sendable func sha(_ u: URL, _ da: Int64, _ a: Int64) -> String? {
    let p = Process(), o = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", "tail -c +$((\(da)+1)) \"$0\" | head -c \(a - da) | (sha256sum 2>/dev/null || shasum -a 256)", u.path]
    p.standardOutput = o
    try! p.run()
    let t = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); p.waitUntilExit()
    return String(t.prefix(64))
}
func misura(_ u: URL) -> Int64 { ((try? fm.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1 }
let richiesta: @Sendable (URL) -> URLRequest = { u in var r = URLRequest(url: u); r.setValue("identity", forHTTPHeaderField: "Accept-Encoding"); r.timeoutInterval = 4; return r }

/// Come fanno BigModel e ScaricoPittore, senza attese. Ritorna gli errori incontrati; nil in fondo = non finito.
func tutto(_ parte: URL, _ byte: Int64, _ s: String, _ pezzi: [Specchio.Pezzo]?, _ hf: URL?) async -> (fatto: Bool, errori: [String]) {
    var strade = Strade(nostra: pezzi != nil), e: [String] = []
    for _ in 0..<6 {
        let prima = max(0, misura(parte))
        do { try await ScaricoFile(parte: parte, byte: byte, sha: s, pezzi: pezzi, originale: hf, richiesta: richiesta, impronta: sha).esegui(nostra: strade.nostra, avanza: { _ in }); return (true, e) } catch {
            e.append((strade.nostra ? "nostra: " : "originale: ") + ((error as? Trasferimento.Errore)?.tecnico ?? "rete"))
            _ = strade.cambia(error, avanzato: misura(parte) > prima)
        }
    }
    return (false, e)
}

let buona = String(repeating: "a", count: 64)
func voce(_ byte: Int64, _ s: String, _ p: [(String, Int64)]) -> Specchio.Elenco { ["x": .init(file: [.init(nome: "f", byte: byte, sha: s, pezzi: p.map { .init(url: $0.0, byte: $0.1, sha: buona) })])] }
let R = Specchio.release
prova(R == "https://github.com/cipherdesk007-max/YT-Manager---Ai-Model/releases/download/modelli-1/", "l'indirizzo e' nel nostro progetto: \(R)")
prova(Specchio.pezzi(voce(10, buona, [(R + "a.00", 6), (R + "a.01", 4)]), byte: 10, sha: buona)?.count == 2, "elenco buono")
prova(Specchio.pezzi(nil, byte: 10, sha: buona) == nil, "senza elenco")
prova(Specchio.pezzi(voce(10, buona, [(R + "a", 10)]), byte: 11, sha: buona) == nil && Specchio.pezzi(voce(10, String(repeating: "b", count: 64), [(R + "a", 10)]), byte: 10, sha: buona) == nil, "un altro modello nell'elenco non vale")
let storti: [(String, [(String, Int64)])] = [("somma sbagliata", [(R + "a", 9)]), ("un altro sito", [("https://example.com/a", 10)]), ("un altro progetto", [("https://github.com/altro/x/releases/download/modelli-1/a", 10)]), ("esce dalla release", [(R + "../modelli-2/a", 10)]),
                  ("sottocartella", [(R + "x/a", 10)]), ("pezzo vuoto", [(R + "a", 0), (R + "b", 10)]), ("pesi negativi", [(R + "a", 12), (R + "b", -2)]), ("nessun pezzo", [])]
for (cosa, p) in storti {
    prova(Specchio.pezzi(voce(10, buona, p), byte: 10, sha: buona) == nil, "elenco: \(cosa)")
}
prova(Specchio.leggi(Data("<html>".utf8)) == nil && Specchio.leggi(Data(repeating: 32, count: 600_000)) == nil, "elenco che non si legge")

// le strade
do {
    let rete = URLError(.timedOut), no = Trasferimento.Errore.http(404), rotto = Trasferimento.Errore.rovinato, disco = Trasferimento.Errore.disco("x")
    var s = Strade(nostra: true)
    prova(s.cambia(rete, avanzato: true) == false && s.nostra, "caduta la linea dopo che arrivava: stessa strada")
    prova(s.cambia(disco, avanzato: false) == false && s.nostra, "telefono pieno: cambiare strada non serve")
    prova(s.cambia(rete, avanzato: false) && !s.nostra, "il progetto non risponde: subito l'originale")
    prova(!s.cambia(rete, avanzato: false) && s.nostra, "nemmeno l'originale: conta come prova fallita e si riprova dal progetto")
    prova(s.cambia(no, avanzato: false) && !s.nostra && !s.cambia(rete, avanzato: false) && !s.nostra && !s.cambia(rotto, avanzato: true) && !s.nostra, "errore vero dal progetto: li' non si torna")
    s = Strade(nostra: true); _ = s.cambia(rete, avanzato: false)
    prova(s.cambia(no, avanzato: false) && s.nostra && !s.cambia(rete, avanzato: false) && s.nostra, "l'originale non c'e' piu': resta il progetto")
    s = Strade(nostra: true); prova(s.cambia(rotto, avanzato: true) && !s.nostra, "pezzo rovinato: originale")
    s = Strade(nostra: false); prova(!s.cambia(no, avanzato: false) && !s.nostra, "file che nel progetto non c'e'")
}

let porta = CommandLine.arguments[1]
if porta == "vero" {
    let t0 = Date(), e = await Specchio.scarica(richiesta)
    prova(e?["testo"] != nil && e?["disegno"] != nil, "elenco vero")
    // le impronte scritte nell'app, lette dai sorgenti
    var visti = 0, da: [(String, Int64, String)] = [], fuori: [String] = []
    for n in ["BaseModel", "BigModel", "PittoreModello"] {
        for r in try! String(contentsOfFile: CommandLine.arguments[2] + "/\(n).swift", encoding: .utf8).components(separatedBy: "\n") where r.contains("Pezzo(nome: \"") {
            let v = r.components(separatedBy: "\""), b = Int64(v[2].filter(\.isNumber))!
            visti += 1
            if Specchio.pezzi(e, byte: b, sha: v[3]) != nil { da.append((n + " " + v[1], b, v[3])) } else { fuori.append(n + " " + v[1]) }
        }
    }
    print("nel nostro progetto \(da.count) file su \(visti); dall'originale: \(fuori.joined(separator: ", "))")
    prova(da.contains { $0.0 == "BigModel model.safetensors" } && da.contains { $0.0 == "PittoreModello text_encoder-mlx-4bit/model.safetensors" }, "i file grandi ci sono")
    for n in ["BigModel config.json", "PittoreModello text_encoder-mlx-4bit/model.safetensors.index.json"] {
        guard let f = da.first(where: { $0.0 == n }) else { prova(false, n); continue }
        let u = casa.appendingPathComponent(UUID().uuidString), p = Specchio.pezzi(e, byte: f.1, sha: f.2)
        let r = await tutto(u, f.1, f.2, p, nil)
        prova(r.fatto && r.errori.isEmpty && sha(u, 0, f.1) == f.2, "\(n): \(r)")
        // ripresa: si butta la seconda meta' e si continua
        let h = try! FileHandle(forWritingTo: u); try! h.truncate(atOffset: UInt64(f.1 / 2)); try! h.close()
        let r2 = await tutto(u, f.1, f.2, p, nil)
        prova(r2.fatto && r2.errori.isEmpty && sha(u, 0, f.1) == f.2, "\(n), ripreso da meta': \(r2)")
        // meta' dal progetto, il resto dall'originale: sono gli stessi byte
        if n.hasPrefix("BigModel") {
            let h = try! FileHandle(forWritingTo: u); try! h.truncate(atOffset: 1000); try! h.close()
            let r3 = await tutto(u, f.1, f.2, nil, URL(string: "https://huggingface.co/mlx-community/Qwen3.5-4B-MLX-4bit/resolve/32f3e8ecf65426fc3306969496342d504bfa13f3/config.json"))
            prova(r3.fatto && r3.errori.isEmpty && sha(u, 0, f.1) == f.2, "\(n), finito dall'originale: \(r3)")
        }
        print("scaricato e controllato: \(n), \(f.1) byte")
    }
    // l'attacco fra due pezzi veri, senza scaricare i giga: gli ultimi byte del primo pezzo del 4B
    if let g = da.first(where: { $0.0 == "BigModel model.safetensors" }), let p = Specchio.pezzi(e, byte: g.1, sha: g.2)?.first {
        let u = casa.appendingPathComponent("coda"); _ = fm.createFile(atPath: u.path, contents: nil)
        let h = try! FileHandle(forWritingTo: u); try! h.truncate(atOffset: UInt64(p.byte - 1000)); try! h.close()      // un buco: non occupa disco
        try? await Trasferimento(u, da: p.byte - 1000, a: p.byte, avanza: { _ in }).esegui(richiesta(URL(string: p.url)!))
        prova(misura(u) == p.byte, "ripresa a \(p.byte - 1000) byte dentro il pezzo grande vero: \(misura(u))")
    }
    print(String(format: "in %.1f secondi", Date().timeIntervalSince(t0)))
} else {
    let base = "http://127.0.0.1:\(porta)/", hf = URL(string: base + "hf/f")!
    func conto(_ q: String = "conto") async -> [String] { String(decoding: (try? await URLSession.shared.data(from: URL(string: base + q)!))?.0 ?? Data(), as: UTF8.self).split(separator: "\n").map(String.init) }
    guard let e = await Specchio.scarica(richiesta, da: URL(string: base + "nostri/modelli.json")!), let f = e["x"]?.file.first, let p = Specchio.pezzi(e, byte: f.byte, sha: f.sha, da: base + "nostri/"), p.count == 3 else { print("NO  elenco finto"); exit(1) }
    prova(await Specchio.scarica(richiesta, da: URL(string: base + "nostri/manca.json")!) == nil, "elenco che manca")
    let intero = f.byte, uno = p[0].byte
    func nuovo() -> URL { casa.appendingPathComponent(UUID().uuidString) }
    func via(_ guasto: String, _ dove: URL? = nil, _ pezzi: [Specchio.Pezzo]? = p, _ originale: URL? = hf) async -> (r: (fatto: Bool, errori: [String]), chieste: [String], buono: Bool, u: URL) {
        let u = dove ?? nuovo()
        _ = await conto("guasto/" + guasto)
        let r = await tutto(u, intero, f.sha, pezzi, originale)
        return (r, await conto(), sha(u, 0, intero) == f.sha && misura(u) == intero, u)
    }
    var x = await via("niente")
    prova(x.r.fatto && x.r.errori.isEmpty && x.buono && x.chieste == ["nostri/f.00 0", "nostri/f.01 0", "nostri/f.02 0"], "tutto dal progetto, tre pezzi in un file: \(x)")
    prova(try! fm.contentsOfDirectory(atPath: casa.path).count == 1, "nessuna seconda copia sul disco")
    x = await via("niente", x.u); prova(x.r.fatto && x.chieste.isEmpty, "il file intero c'e' gia': niente rete \(x.chieste)")
    // ripresa a meta' del secondo pezzo
    var h = try! FileHandle(forWritingTo: x.u); try! h.truncate(atOffset: UInt64(uno + 1000)); try! h.close()
    x = await via("niente", x.u); prova(x.buono && x.chieste == ["nostri/f.01 1000", "nostri/f.02 0"], "ripresa a meta' del secondo pezzo: \(x)")
    h = try! FileHandle(forWritingTo: x.u); try! h.truncate(atOffset: UInt64(uno)); try! h.close()
    x = await via("niente", x.u); prova(x.buono && x.chieste == ["nostri/f.01 0", "nostri/f.02 0"], "ripresa giusto fra due pezzi: \(x)")
    // chi non sa ripartire a meta' manda il pezzo intero: i pezzi prima restano
    h = try! FileHandle(forWritingTo: x.u); try! h.truncate(atOffset: UInt64(uno + 1000)); try! h.close()
    x = await via("senza-ripresa", x.u); prova(x.buono && x.r.errori.isEmpty, "server che non riparte da meta': \(x)")
    // guasti del progetto: si continua dall'originale, da dove si era
    x = await via("rotto:nostri/f.01"); prova(x.buono && x.r.errori == ["nostra: impronta sbagliata"] && x.chieste.last == "hf/f \(uno)", "secondo pezzo rovinato: \(x)")
    x = await via("404:nostri/f.02"); prova(x.buono && x.r.errori == ["nostra: il sito risponde 404"] && x.chieste.last == "hf/f \(uno + p[1].byte)", "terzo pezzo sparito: \(x)")
    x = await via("500:nostri/f.00"); prova(x.buono && x.r.errori.count == 1 && x.chieste.last == "hf/f 0", "progetto guasto: \(x)")
    x = await via("cade:nostri/f.01"); prova(x.buono && x.r.errori == ["nostra: rete"] && x.chieste.count == 4 && x.chieste[2].hasPrefix("nostri/f.01 ") && x.chieste[2] != "nostri/f.01 0", "linea caduta una volta: si riprende dallo stesso pezzo \(x)")
    x = await via("muto:nostri/f.00"); prova(x.buono && x.r.errori == ["nostra: rete"] && x.chieste.last == "hf/f 0", "il progetto non risponde: \(x)")
    x = await via("lungo:nostri/f.00"); prova(x.buono && x.r.errori.first == "nostra: impronta sbagliata", "pezzo piu' lungo del dovuto: \(x)")
    // un elenco che mente sulle impronte dei pezzi, o sul contenuto: decide l'impronta scritta nell'app
    var bugia = p; bugia[1].sha = buona
    x = await via("niente", nil, bugia); prova(x.buono && x.r.errori == ["nostra: impronta sbagliata"], "impronta di un pezzo sbagliata nell'elenco: \(x)")
    bugia = [p[1], p[0], p[2]]
    x = await via("niente", nil, bugia); prova(x.buono && x.r.errori == ["nostra: impronta sbagliata"] && x.chieste.last == "hf/f 0", "pezzi buoni ma di un altro file: non passa \(x)")
    // un guasto rimasto a meta' da prima: si butta solo da li' in poi
    x = await via("niente"); h = try! FileHandle(forWritingTo: x.u); try! h.seek(toOffset: UInt64(uno + 5)); try! h.write(contentsOf: Data([0, 1, 2, 3, 4, 5, 6, 7])); try! h.close()
    x = await via("niente", x.u); prova(x.buono && x.chieste == ["hf/f \(uno)"], "byte rovinati sul telefono: si rifa' solo da quel pezzo \(x)")
    x = await via("niente", nil, nil); prova(x.buono && x.chieste == ["hf/f 0"], "senza elenco: originale")
    x = await via("rotto:hf/f", nil, nil); prova(!x.r.fatto && !x.r.errori.contains { $0 != "originale: impronta sbagliata" }, "originale rovinato: non passa mai \(x.r)")
    // fermato da te a meta': quello che c'e' resta
    _ = await conto("guasto/lento")
    let u = nuovo(), lavoro = Task { await tutto(u, intero, f.sha, p, hf) }
    try? await Task.sleep(nanoseconds: 700_000_000); lavoro.cancel(); let fermo = await lavoro.value, resta = misura(u)
    prova(!fermo.fatto && resta > 0 && resta < intero, "in pausa resta il pezzo gia' arrivato: \(resta) di \(intero)")
    x = await via("niente", u); prova(x.buono && !x.chieste.contains("nostri/f.00 0"), "e poi si riprende da li': \(x)")
}
try? fm.removeItem(at: casa)
print(errori == 0 ? "scarico dei modelli: tutte e \(fatte) le prove riuscite" : "scarico dei modelli: \(errori) prove fallite su \(fatte)")
exit(errori == 0 ? 0 : 1)
