import Foundation

// Telefono e Mac insieme, senza telefono e senza Mac: il direttore e i file veri dell'app (Direttore.swift, LavoriInsieme.swift) contro
// due macchine finte, con l'orologio finto. Il Mac finto segue le stesse regole di training/pc/studio/atti.py.

setvbuf(stdout, nil, _IOLBF, 0)
var ok = 0, no = 0
func prova(_ c: Bool, _ s: String) { if c { ok += 1; print("  si \(s)") } else { no += 1; print("  NO \(s)") } }
let fm = FileManager.default
let radice = fm.temporaryDirectory.appendingPathComponent("insieme-\(UUID().uuidString)")
func impronta(_ u: URL) -> String? { (try? Data(contentsOf: u)).map { String($0.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }, radix: 16) } }
func leggi(_ u: URL) -> [String: Any]? { (try? Data(contentsOf: u)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }

struct Chiave: Hashable { var lavoro: String; var n: Int }

final class MacFinto {
    let cavo: URL
    var ms: Double, acceso = true, attaccato = true, rompe = 0, incapace = false, pigro = false, sordo = false, lento = 1.0
    var lista: [Chiave] = [], letta = 0
    var corso: (k: Chiave, fatto: Double, tot: Double, quadri: Int)?
    var pronti: [Chiave: Double] = [:], consegnati: [Chiave: Int] = [:], guasti: [(Chiave, Int)] = [], finiti: [Chiave: Int] = [:]
    var corretti: Set<String> = []
    init(_ c: URL, ms: Double) { cavo = c; self.ms = ms }

    func passo(_ ora: Date, _ sec: Int) {
        guard acceso else { return }
        if attaccato, sec % 5 == 0 { sincronizza(ora) }
        if corso == nil, !pigro, let k = lista.first(where: { pronti[$0] == nil && consegnati[$0] == nil }) {
            if incapace { if !guasti.contains(where: { $0.0 == k }) { guasti.append((k, letta)) }; return }
            guard let l = leggi(cavo.appendingPathComponent("\(k.lavoro)/lavoro.json")), let a = (l["atti"] as? [[String: Any]])?.first(where: { $0["n"] as? Int == k.n }) else { return }
            let q = ((a["a"] as! Int) - (a["da"] as! Int) + (a["passo"] as! Int) - 1) / (a["passo"] as! Int)
            corso = (k, 0, Double(q) * ms * lento / 1000, q)
        }
        if let c = corso {
            corso!.fatto += 1
            if corso!.fatto >= c.tot { pronti[c.k] = c.tot; finiti[c.k, default: 0] += 1; corso = nil }
        }
    }
    func sincronizza(_ ora: Date) {
        if !sordo, let c = leggi(cavo.appendingPathComponent("compiti.json")) {
            let r = c["rev"] as! Int
            if r != letta {
                lista = (c["lista"] as! [[String: Any]]).map { Chiave(lavoro: $0["id"] as! String, n: $0["n"] as! Int) }
                letta = r
                if let k = corso?.k, !lista.contains(k) { corso = nil }
                guasti.removeAll { g in lista.contains(g.0) && r > g.1 || !lista.contains(g.0) }
            }
        }
        for (k, sec) in pronti where lista.contains(k) { consegna(k, sec) }
        for (k, r) in consegnati where lista.contains(k) && letta > r && !fm.fileExists(atPath: cartella(k).path) { consegnati[k] = nil; pronti[k] = 1 }
        var s: [String: Any] = ["v": MacProtocollo.versione, "letta": letta, "pronti": pronti.keys.map { ["id": $0.lavoro, "n": $0.n] },
                                "guasti": guasti.map { ["id": $0.0.lavoro, "n": $0.0.n, "rev": $0.1, "perche": "prova"] as [String: Any] }]
        if let c = corso {
            s["corso"] = ["id": c.k.lavoro, "n": c.k.n, "progresso": c.fatto / c.tot, "manca": c.tot - c.fatto] as [String: Any]
            let f = cavo.appendingPathComponent("\(c.k.lavoro)/correzioni.json")
            if !fm.fileExists(atPath: f.path) { try? Data("{}".utf8).write(to: f) }
        }
        let u = cavo.appendingPathComponent("stato.json")
        try? JSONSerialization.data(withJSONObject: s).write(to: u, options: .atomic)
        try? fm.setAttributes([.modificationDate: ora], ofItemAtPath: u.path)
    }
    func cartella(_ k: Chiave) -> URL { cavo.appendingPathComponent("\(k.lavoro)/fatti/\(LavoriInsieme.numero(k.n))") }
    func consegna(_ k: Chiave, _ sec: Double) {
        guard let l = leggi(cavo.appendingPathComponent("\(k.lavoro)/lavoro.json")), let a = (l["atti"] as? [[String: Any]])?.first(where: { $0["n"] as? Int == k.n }) else { return }
        let q = ((a["a"] as! Int) - (a["da"] as! Int) + (a["passo"] as! Int) - 1) / (a["passo"] as! Int)
        let tmp = cavo.appendingPathComponent("\(k.lavoro)/fatti/.\(k.n)")
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        var d = Data("mac \(k.lavoro) \(k.n)".utf8)
        try? d.write(to: tmp.appendingPathComponent("atto.mp4"))
        let e: [String: Any] = ["v": MacProtocollo.versione, "id": k.lavoro, "n": k.n, "quadri": q, "byte": d.count, "sha256": impronta(tmp.appendingPathComponent("atto.mp4"))!, "secondi": sec]
        try? JSONSerialization.data(withJSONObject: e).write(to: tmp.appendingPathComponent("esito.json"))
        if rompe > 0 { rompe -= 1; d[0] ^= 1; try? d.write(to: tmp.appendingPathComponent("atto.mp4")) }
        if (try? fm.moveItem(at: tmp, to: cartella(k))) != nil { pronti[k] = nil; consegnati[k] = letta }
    }
}

/// Un giorno di lavoro, secondo per secondo.
final class Mondo {
    let casa: URL, doc: URL
    var l: LavoriInsieme, mac: MacFinto
    var ora = Date(timeIntervalSince1970: 1_800_000_000), sec = 0
    var ms = 100.0, uguali: Bool? = true, davanti = true, stanco = false, soloIPhone = false
    var mano: (s: SceltaAtto, lavoro: String, fatto: Double, tot: Double)?
    /// Titoli dei video che questo Mac disegna diversi dal telefono, e atti confrontati.
    var diversi: Set<String> = [], scarto = 40.0, confronti = 0, nonProvati = 0
    var disegnati: [Chiave: Int] = [:], doppi: [String] = [], insieme = 0, lunghiSenzaMac = 0

    init(ms: Double = 100, mac x: Double = 100) {
        let r = radice.appendingPathComponent(UUID().uuidString)
        casa = r.appendingPathComponent("casa"); doc = r.appendingPathComponent("doc")
        l = LavoriInsieme(casa: casa, documenti: doc, impronta: impronta)
        mac = MacFinto(l.cavo, ms: x)
        self.ms = ms
    }
    func video(_ id: String, _ secondi: Int = 60, lungo: Bool = false, testo: String = "a", media: Bool = false, giro: Bool = false) {
        let durate = [Double](repeating: 3, count: secondi / 3)
        var v = VideoInCoda(id: id, impronta: testo, titolo: id, lungo: lungo, soloTelefono: media, atti: Atti.dividi(durate: durate, minimo: lungo ? 20 : 6))
        if giro { v.giro = true }
        metti(v)
    }
    func metti(_ v: VideoInCoda) {
        let g = v.giro == true
        try! l.aggiungi(v, file: g ? ["scena.json": Data("{}".utf8), "tempi.json": Data("{}".utf8)] : [:]) { q in LavoroAtti(id: q.lavoro, titolo: q.titolo, formato: "short", scena: "x", campioni: 8, quadri: 1, spec: g ? nil : SceneSpec(project: VideoProject(channelId: UUID(), topic: "x")), giro: g ? .init(scena: "s", tempi: "t") : nil, rms: [], basso: [],
                                             atti: q.atti.map { .init(n: $0.n, da: $0.da, a: $0.a, passo: $0.passo) }) }
        if g { l.corretto(v.id, Data("{}".utf8)) }          // come Insieme.metti
    }
    func momento() -> Momento {
        var m = l.momento(ora: ora, macPuo: !soloIPhone, uguali: uguali)
        m.davanti = davanti
        m.telefonoDisegna = davanti && !stanco
        m.telefonoLibero = davanti && !stanco && mano == nil
        return m
    }
    func passo() {
        ora += 1; sec += 1
        mac.passo(ora, sec)
        guard davanti || finestrella || sec == ultimo + 1 else { return }          // dietro l'app e' ferma: fa solo il giro dei saluti
        let m = momento()
        if !m.vivo { perso = sec }
        // come Insieme.lavora: appena un atto del Mac e' arrivato, tra un atto e l'altro, il telefono ne ridisegna un fotogramma
        if davanti, mano == nil, let v = l.d.coda.first(where: { !$0.daProvare.isEmpty }), let a = v.daProvare.first {
            confronti += 1
            if !fm.fileExists(atPath: l.file(v, a.n).path) { nonProvati += 1 }
            l.confrontato(SceltaAtto(id: v.id, n: a.n), ProvaUguali.giudicaAtto(diversi.contains(v.titolo) ? (scarto, 0.2) : (0.8, 0), solo: v.padrone == .mac), ora: ora)
            return
        }
        if let s = l.giro(m), let v = l.d.video(s.id), let a = v.atti.first(where: { $0.n == s.n }) {
            mano = (s, v.lavoro, 0, Double(a.quadri) * ms / 1000)
            if v.lungo, !m.vivo { lunghiSenzaMac += 1 }
            // dall'altra parte del cavo lo stanno disegnando adesso?
            // (non conta il Mac appena riattaccato, ancora all'elenco vecchio, su un video che senza la prova delle immagini e' ormai tutto del
            // telefono: quel suo atto non si potrebbe usare, e lo lascia al primo elenco che legge)
            let superato = uguali != true && v.padrone == .telefono && m.letta < l.d.rev && sec - perso < 60
            if !superato, m.vivo, mac.corso?.k == Chiave(lavoro: v.lavoro, n: s.n), mac.attaccato, mac.acceso { doppi.append("\(v.titolo)/\(s.n) al secondo \(sec), Mac muto da \(Int(m.silenzio)) s, letta \(m.letta) di \(l.d.rev), perso \(sec - perso) s fa") }
        }
        if mano != nil, mac.corso != nil { insieme += 1 }
        guard let c = mano, davanti else { return }
        guard let v = l.d.video(c.s.id), v.lavoro == c.lavoro, v.atti.contains(where: { $0.n == c.s.n && $0.stato == .telefono }) else { mano = nil; return }
        mano!.fatto += 1
        if mano!.fatto == 2 { l.corretto(c.s.id, Data("{}".utf8)) }
        if mano!.fatto >= c.tot {
            try! Data("tel \(c.lavoro) \(c.s.n)".utf8).write(to: l.provvisorio(v, c.s.n))
            try! l.disegnato(c.s, secondi: c.tot, ora: ora)
            disegnati[Chiave(lavoro: c.lavoro, n: c.s.n), default: 0] += 1
            mano = nil
        }
    }
    var ultimo = -1, perso = -1000, finestrella = false           // finestrella: da dietro l'app gira, ma non disegna
    func vai(dietro: Bool) { davanti = !dietro; if dietro { ultimo = sec; if let c = mano { l.lasciato(c.s, ora: ora); mano = nil } } }
    func chiudi() { mano = nil; l = LavoriInsieme(casa: casa, documenti: doc, impronta: impronta) }
    func finiti(_ ids: [String]? = nil) -> Bool { let c = l.d.coda.filter { ids?.contains($0.id) ?? true }; return !c.isEmpty && c.allSatisfy { $0.finito && $0.daProvare.isEmpty } }
    @discardableResult func corri(_ max: Int = 4000, _ stop: (() -> Bool)? = nil, ogni: ((Int) -> Void)? = nil) -> Int {
        let da = sec
        while sec - da < max, !(stop?() ?? finiti()) { ogni?(sec - da); passo() }
        return sec - da
    }
    /// Ogni atto ha il suo file giusto, della macchina scritta nella coda.
    func aPosto() -> Bool {
        l.d.coda.allSatisfy { v in v.atti.allSatisfy { a in
            (try? String(contentsOf: l.file(v, a.n), encoding: .utf8)) == "\(a.di == .mac ? "mac" : "tel") \(v.lavoro) \(a.n)" && a.stato == .fatto
        } }
    }
    func di(_ id: String) -> Set<Macchina> { Set(l.d.video(id)?.atti.compactMap(\.di) ?? []) }
    var due: Int { disegnati.filter { (mac.finiti[$0.key] ?? 0) > 0 }.count + disegnati.values.filter { $0 > 1 }.count + mac.finiti.values.filter { $0 > 1 }.count }
}

// prova --telefono DOCUMENTI CASA SCENA: il codice dell'app, in tempo vero, contro il programma vero del Mac (training/pc/tests/test_insieme.py)
if CommandLine.arguments.count == 5, CommandLine.arguments[1] == "--telefono" {
    let a = CommandLine.arguments.map { URL(fileURLWithPath: $0) }
    func sha(_ u: URL) -> String? {
        let p = Process(), o = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sha256sum"); p.arguments = [u.path]; p.standardOutput = o
        guard (try? p.run()) != nil else { return nil }
        let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return String(decoding: d, as: UTF8.self).split(separator: " ").first.map(String.init)
    }
    let l = LavoriInsieme(casa: a[3], documenti: a[2], impronta: sha), scena = try! l.pubblicaScena(a[4])
    func metti(_ id: String, lungo: Bool) {
        let durate = [Double](repeating: 3, count: lungo ? 40 : 20), p = VideoProject(channelId: UUID(), topic: "il mare")
        var q = p; q.shots = durate.map { d in var s = Shot(); s.duration = d; s.narration = "Perché è salato?"; return s }
        try! l.aggiungi(VideoInCoda(id: id, impronta: "1", titolo: id, lungo: lungo, atti: Atti.dividi(durate: durate, minimo: lungo ? 20 : 6))) { v in
            LavoroAtti(id: v.lavoro, titolo: v.titolo, formato: "vertical", scena: scena, campioni: 8, quadri: Atti.quadri(durate).reduce(0, +), spec: SceneSpec(project: q), rms: [0.5], basso: [],
                       atti: v.atti.map { .init(n: $0.n, da: $0.da, a: $0.a, passo: $0.passo) })
        }
    }
    metti("short", lungo: false); metti("lungo", lungo: true)
    var mano: (SceltaAtto, Date)?, vistoMac = false
    let fine = Date().addingTimeInterval(90)
    while Date() < fine, !l.d.coda.allSatisfy(\.finito) {
        var m = l.momento(macPuo: true, uguali: true)
        m.telefonoLibero = mano == nil && vistoMac; m.telefonoDisegna = true
        if m.vivo { vistoMac = true }
        if let s = l.giro(m) { mano = (s, Date()); print("telefono \(s.id)/\(s.n)") }
        if let (s, t) = mano, Date().timeIntervalSince(t) > 1.5, let v = l.d.video(s.id) {
            l.corretto(s.id, Data("{}".utf8))
            try! Data("tel".utf8).write(to: l.provvisorio(v, s.n)); try! l.disegnato(s, secondi: 1.5); mano = nil
        }
        usleep(200_000)
    }
    for v in l.d.coda { for x in v.atti {
        let t = (try? String(contentsOf: l.file(v, x.n), encoding: .utf8)) ?? "manca"
        print("\(v.id)/\(x.n) \(x.di?.rawValue ?? "nessuno") \(t == (x.di == .mac ? "mac \(v.lavoro) \(x.n)" : "tel") ? "giusto" : "SBAGLIATO")")
    } }
    exit(l.d.coda.allSatisfy(\.finito) ? 0 : 1)
}

// prova --giro DOCUMENTI CASA SCENA LAVORO TELEFONO: uno Short vero del giro nuovo. Decisioni, file e confronto sono il codice dell'app; il disegno del telefono e'
// quello di vera/telefono_finto.py, gia' fatto (qui un solo Chrome per volta, e lo usa il Mac), consegnato col passo a cui era stato disegnato (PASSO = altri secondi a fotogramma).
if CommandLine.arguments.count == 7, CommandLine.arguments[1] == "--giro" {
    let a = CommandLine.arguments.map { URL(fileURLWithPath: $0) }
    func esegui(_ c: String, _ x: [String]) -> Data {
        let p = Process(), o = Pipe()
        p.executableURL = URL(fileURLWithPath: c); p.arguments = x; p.standardOutput = o
        guard (try? p.run()) != nil else { return Data() }
        let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return d
    }
    func sha(_ u: URL) -> String? { String(decoding: esegui("/usr/bin/sha256sum", [u.path]), as: UTF8.self).split(separator: " ").first.map(String.init) }
    func bgra(_ u: URL, _ filtro: String) -> [UInt8] { [UInt8](esegui("/usr/bin/ffmpeg", ["-v", "error", "-i", u.path, "-vf", filtro, "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "bgra", "-"])) }
    struct Lavoro: Decodable { var titolo: String, quadri: Int, atti: [LavoroAtti.Atto] }
    let passo = ProcessInfo.processInfo.environment["PASSO"].flatMap(Double.init), tel = a[6], lav = try! JSONDecoder().decode(Lavoro.self, from: Data(contentsOf: a[5].appendingPathComponent("lavoro.json")))
    let file = ["scena.json", "tempi.json"].map { ($0, try! Data(contentsOf: a[5].appendingPathComponent($0))) }
    let l = LavoriInsieme(casa: a[3], documenti: a[2], impronta: sha), scena = try! l.pubblicaScena(a[4]), inizio = Date()
    func dico(_ s: String) { print(String(format: "%6.0f s  ", Date().timeIntervalSince(inizio)) + s) }
    l.diario = { dico($0) }
    var v = VideoInCoda(id: "short", impronta: "1", titolo: lav.titolo, atti: lav.atti.map { AttoVideo(n: $0.n, da: $0.da, a: $0.a) })
    v.giro = true
    try! l.aggiungi(v, file: Dictionary(uniqueKeysWithValues: file)) { q in
        LavoroAtti(id: q.lavoro, titolo: q.titolo, formato: "vertical", scena: scena, campioni: 8, quadri: lav.quadri, spec: nil, giro: .init(scena: sha(a[5].appendingPathComponent("scena.json"))!, tempi: sha(a[5].appendingPathComponent("tempi.json"))!),
                   rms: [], basso: [], atti: lav.atti)
    }
    l.corretto("short", Data("{}".utf8))
    var mano: (s: SceltaAtto, fine: Date, sec: Double)?, frase = "", visto = false
    while let v = l.d.video("short"), !v.finito || !v.daProvare.isEmpty {
        var m = l.momento(macPuo: true, uguali: true)
        visto = visto || m.vivo
        m.telefonoLibero = mano == nil && visto; m.telefonoDisegna = true
        if mano == nil, let x = v.daProvare.first {
            let q = Atti.diProva(x), mio = bgra(tel.appendingPathComponent(String(format: "f%05d.png", x.da + q)), "null"), suo = bgra(l.file(v, x.n), "select=eq(n\\,\(q)),scale=in_color_matrix=bt709:in_range=tv:flags=bicubic+accurate_rnd+full_chroma_int")
            l.confrontato(SceltaAtto(id: v.id, n: x.n), ProvaUguali.giudicaAtto(mio.count == 1080 * 1920 * 4 && suo.count == mio.count ? ProvaUguali.differenza(mio, suo, larga: 1080, alta: 1920, rigaA: 4320, rigaB: 4320) : nil))
            continue
        }
        if let s = l.giro(m), let x = v.atti.first(where: { $0.n == s.n }) {
            let ogni = passo ?? Double(try! String(contentsOf: tel.appendingPathComponent(String(format: "%03d.secondi", s.n)), encoding: .utf8))!
            mano = (s, Date().addingTimeInterval(ogni * Double(x.quadri)), ogni * Double(x.quadri))
        }
        let f = l.d.chiFaCosa(m), t = "telefono: \(f.telefono) | Mac: \(f.mac)".replacingOccurrences(of: "[0-9]+ ?%", with: "", options: .regularExpression)
        if t != frase { frase = t; dico(t) }
        if let (s, fine, sec) = mano, Date() >= fine, let v = l.d.video(s.id) {
            try! fm.copyItem(at: tel.appendingPathComponent(String(format: "%03d.mp4", s.n)), to: l.provvisorio(v, s.n)); try! l.disegnato(s, secondi: sec); mano = nil
        }
        usleep(300_000)
    }
    for x in l.d.video("short")!.atti { print("ATTO \(x.n) \(x.di!.rawValue) \(l.file(l.d.video("short")!, x.n).path)") }
    exit(0)
}

print("== atti")
do {
    let a = Atti.dividi(durate: [2, 2.51, 3, 3.33, 4, 1], minimo: 6), q = Atti.quadri([2, 2.51, 3, 3.33, 4, 1]).reduce(0, +)
    prova(a.first?.da == 0 && a.last?.a == q && zip(a, a.dropFirst()).allSatisfy { $0.a == $1.da }, "gli atti coprono tutto il video, senza buchi: \(a.map { "\($0.da)-\($0.a)" })")
    let c = Atti.dividi(durate: [Double](repeating: 5, count: 24), gruppi: (0..<24).map { $0 / 6 }, minimo: 20)
    prova(c.contains { $0.a == 900 } && c.contains { $0.a == 1800 }, "nessun atto passa da un capitolo all'altro")
}
print("== uno Short, tutti e due")
do {
    let solo = Mondo(); solo.mac.acceso = false; solo.video("a"); let t1 = solo.corri()
    let w = Mondo(); w.video("a"); let t2 = w.corri()
    prova(w.finiti() && w.aPosto() && w.di("a").count == 2, "finito da tutte e due")
    prova(w.due == 0 && w.doppi.isEmpty, "nessun atto fatto due volte")
    prova(solo.aPosto() && solo.di("a") == [.telefono], "solo telefono: finito lo stesso")
    prova(Double(t2) < Double(t1) * 0.75, "insieme \(t2) s, da solo \(t1) s")
    let at = w.l.d.video("a")!.atti.map(\.di)
    prova(zip(at, at.dropFirst()).filter { $0 != $1 }.count == 1, "un solo cambio di macchina nel video")
}
print("== cavo staccato in ogni momento")
do {
    var tutto = true, posto = true, doppi = 0, peggio = 0
    for quando in stride(from: 0, through: 120, by: 1) {
        let w = Mondo(); w.video("a")
        let t = w.corri(ogni: { if $0 == quando { w.mac.attaccato = false } })
        tutto = tutto && w.finiti(); posto = posto && w.aPosto(); doppi += w.doppi.count; peggio = max(peggio, t)
    }
    prova(tutto && posto, "staccato per sempre in 121 momenti: sempre finito, al massimo in \(peggio) s")
    prova(peggio <= 180 + 60 + 25, "si perde al massimo il minuto di attesa")
    tutto = true; posto = true; var rifatti = 0
    for quando in stride(from: 0, through: 120, by: 3) { for quanto in [10, 50, 70, 200] {
        let w = Mondo(); w.video("a"); w.video("b")
        w.corri(ogni: { if $0 == quando { w.mac.attaccato = false }; if $0 == quando + quanto { w.mac.attaccato = true } })
        tutto = tutto && w.finiti(); posto = posto && w.aPosto(); doppi += w.doppi.count
        if quanto <= 50 { rifatti += w.due }
    } }
    prova(tutto && posto, "staccato e riattaccato in 164 modi, due video: sempre finito con i file giusti")
    prova(rifatti == 0, "un cavo mosso per meno di un minuto non fa rifare niente")
    prova(doppi == 0, "mai lo stesso atto in mano a tutti e due col cavo attaccato (\(doppi))")
}
print("== Mac lento, veloce, spento")
do {
    let solo = Mondo(); solo.mac.acceso = false; solo.video("a"); let t0 = solo.corri()
    let l = Mondo(mac: 900); l.mac.sincronizza(l.ora); l.l.misuraMac(900); l.video("a"); let tl = l.corri()
    prova(l.finiti() && l.aPosto() && tl <= t0 + 25, "Mac nove volte piu' lento: \(tl) s contro \(t0) da solo")
    let v = Mondo(mac: 25); v.video("a"); let tv = v.corri()
    prova(v.finiti() && v.aPosto() && v.l.d.video("a")!.atti.filter { $0.di == .mac }.count > v.l.d.video("a")!.atti.filter { $0.di == .telefono }.count, "Mac quattro volte piu' veloce: fa quasi tutto lui, \(tv) s")
    let r = Mondo(mac: 100); r.video("a"); r.corri(ogni: { if $0 == 40 { r.mac.lento = 12 } })
    prova(r.finiti() && r.aPosto(), "Mac che rallenta a meta': il telefono si riprende gli atti")
    let s = Mondo(); s.video("a"); s.corri(ogni: { if $0 == 30 { s.mac.acceso = false } })
    prova(s.finiti() && s.aPosto(), "Mac spento a meta'")
    let i = Mondo(); i.mac.incapace = true; i.video("a"); i.corri()
    prova(i.finiti() && i.di("a") == [.telefono], "Mac collegato ma non ci riesce: finisce il telefono")
}
print("== file rotto")
do {
    let w = Mondo(); w.mac.rompe = 1; w.video("a"); w.corri()
    prova(w.finiti() && w.aPosto(), "un file rovinato sul cavo: non si usa mai, si rimanda")
    prova(w.disegnati.values.allSatisfy { $0 == 1 } && w.mac.finiti.values.allSatisfy { $0 == 1 }, "e il Mac lo rimanda senza ridisegnarlo")
    let k = Mondo(); k.mac.rompe = 1000; k.video("a"); k.corri()
    prova(k.finiti() && k.aPosto() && k.di("a") == [.telefono], "tutti rovinati: finisce il telefono")
    let u = Mondo(); u.video("a"); u.corri()
    let x = u.l.d.video("a")!.atti.first { $0.di == .mac }!
    u.l.rifiuta(SceltaAtto(id: "a", n: x.n), ora: u.ora); prova(!u.finiti(), "atto rovinato scoperto all'unione: torna da fare solo quello")
    u.corri(); prova(u.finiti() && u.aPosto(), "e si finisce")
}
print("== app chiusa")
do {
    var tutto = true, posto = true, buttati = 0
    for quando in stride(from: 1, through: 90, by: 1) {
        let w = Mondo(); w.video("a"); var fatti = 0
        w.corri(ogni: { if $0 == quando { fatti = w.l.d.video("a")!.fatti; w.chiudi(); w.video("a"); if w.l.d.video("a")!.fatti < fatti { buttati += 1 } } })
        tutto = tutto && w.finiti(); posto = posto && w.aPosto()
    }
    prova(tutto && posto, "chiusa in 90 momenti: riparte e finisce")
    prova(buttati == 0, "gli atti gia' fatti restano")
    let w = Mondo(); w.video("a"); w.corri(20); w.chiudi(); w.video("a", testo: "cambiato"); w.corri()
    prova(w.finiti() && w.aPosto() && w.l.d.video("a")!.impronta == "cambiato", "video cambiato: gli atti vecchi non si usano")
    prova(try! fm.contentsOfDirectory(atPath: w.casa.path).filter(MacProtocollo.idValido).count == 1, "e i loro file sono buttati")
}
print("== due video insieme")
do {
    let w = Mondo(); w.video("a"); w.video("b"); let t = w.corri()
    prova(w.finiti() && w.aPosto() && w.due == 0, "due video in \(t) s, niente fatto due volte")
    prova(t < 240, "piu' veloce di uno alla volta (360 s col solo telefono)")
    let z = Mondo(); z.uguali = nil; z.video("a"); z.video("b"); z.corri()
    prova(z.finiti() && z.di("a").count == 1 && z.di("b").count == 1 && z.di("a") != z.di("b"), "prova delle immagini non passata: un video per macchina, mai mescolati")
}
print("== prova delle immagini non passata, cavo che va e viene")
do {
    var misti = 0, tutto = true
    for u in [nil, false] as [Bool?] { for quando in stride(from: 0, through: 150, by: 5) { for quanto in [30, 90, 900] {
        let w = Mondo(mac: 60); w.uguali = u; w.video("a"); w.video("b")
        w.corri(ogni: { if $0 == quando { w.mac.attaccato = false }; if $0 == quando + quanto { w.mac.attaccato = true } })
        tutto = tutto && w.finiti() && w.aPosto(); misti += [w.di("a"), w.di("b")].filter { $0.count > 1 }.count
    } } }
    prova(tutto, "186 casi, tutti finiti"); prova(misti == 0, "mai due macchine nello stesso video")
}
print("== video lunghi")
do {
    let w = Mondo(); w.mac.attaccato = false; w.video("l", 300, lungo: true); w.video("s")
    w.corri(1500)
    prova(w.finiti(["s"]) && w.l.d.video("l")!.fatti == 0, "senza Mac: lo Short si fa, il lungo aspetta")
    prova(w.l.d.frase(w.l.d.video("l")!, w.momento()).hasPrefix("Collega il Mac per finirlo"), w.l.d.frase(w.l.d.video("l")!, w.momento()))
    w.mac.attaccato = true; w.corri(100); w.mac.attaccato = false; w.corri(400)
    let f = w.l.d.video("l")!.fatti
    prova(f > 0 && !w.finiti(["l"]) && w.mano == nil, "staccato a meta': si ferma e tiene \(f) fotogrammi")
    w.mac.attaccato = true; w.corri()
    prova(w.finiti() && w.aPosto() && w.di("l").count == 2, "riattaccato: finito da tutte e due")
    prova(w.lunghiSenzaMac == 0, "mai un atto di video lungo cominciato senza il Mac")
}
print("== app dietro, telefono caldo, fermato")
do {
    let w = Mondo(); w.video("a", 120); w.video("b"); w.corri(20); w.vai(dietro: true)
    w.corri(700)
    w.vai(dietro: false); w.passo()
    let m = w.l.d.coda.reduce(0) { $0 + $1.atti.filter { $0.di == .mac }.count }
    prova(m >= 8, "app dietro: il Mac continua da solo (\(m) atti pronti al ritorno)")
    w.corri(); prova(w.finiti() && w.aPosto(), "poi si finisce")
    let c = Mondo(); c.stanco = true; c.video("a"); c.corri()
    prova(c.finiti() && c.di("a") == [.mac], "telefono caldo o scarico: il Mac finisce da solo")
    let f = Mondo(); f.video("a"); f.corri(40); f.l.ferma("a", ora: f.ora); f.mano = nil
    let g = f.l.d.video("a")!.fatti; f.corri(200)
    prova(f.l.d.video("a")!.fatti <= g + 400 && f.mac.corso == nil && !f.finiti(), "Ferma: si ferma anche il Mac")
    f.video("a"); f.corri(); prova(f.finiti() && f.aPosto(), "Riprendi: riparte da dove era")
    let i = Mondo(); i.video("a", media: true); i.corri()
    prova(i.finiti() && i.di("a") == [.telefono] && !fm.fileExists(atPath: i.l.cavo.appendingPathComponent(i.l.d.video("a")!.lavoro).path), "con immagini tue: solo telefono, niente sul cavo")
    let lt = Mondo(); lt.mac.attaccato = false; lt.video("a", 240, lungo: true, media: true); lt.corri()
    prova(lt.finiti() && lt.di("a") == [.telefono], "video lungo con immagini tue: il Mac non serve, lo fa il telefono anche senza cavo")
    let s = Mondo(); s.soloIPhone = true; s.video("a"); s.corri(); prova(s.di("a") == [.telefono], "scelto solo l'iPhone")
}
print("== prova dei 10 fotogrammi")
do {
    let w = Mondo(); w.uguali = nil
    var v = VideoInCoda(id: ProvaUguali.id, impronta: "p", titolo: "prova", atti: ProvaUguali.atti()); v.prova = true
    prova(v.atti.allSatisfy { $0.quadri == ProvaUguali.fotogrammi }, "dieci fotogrammi per macchina")
    w.metti(v); w.l.corretto(v.id, Data("{}".utf8)); w.corri(200)
    prova(w.finiti() && w.l.d.video(v.id)!.atti.map(\.di) == [.telefono, .mac], "gli stessi dieci, uno per macchina")
    func img(_ f: (Int, Int, Int) -> UInt8) -> [UInt8] { (0..<(90 * 90 * 4)).map { f($0 / 4 % 90, $0 / 360, $0 % 4) } }
    let a = img { x, y, _ in UInt8((x * 2 + y) % 200) }, b = img { x, y, _ in UInt8((x * 2 + y) % 200 + 1) }, c = img { x, y, _ in x < 30 && y < 30 ? 255 : UInt8((x * 2 + y) % 200) }
    let u = ProvaUguali.differenza(a, b, larga: 90, alta: 90, rigaA: 360, rigaB: 360), d = ProvaUguali.differenza(a, c, larga: 90, alta: 90, rigaA: 360, rigaB: 360)
    prova(abs(u.media - 1) < 0.01 && u.riquadri == 0, "un livello di differenza si misura 1")
    prova(ProvaUguali.giudica([(Double, Double)](repeating: u, count: 10)).ok && !ProvaUguali.giudica([u, d] + [(Double, Double)](repeating: u, count: 8)).ok, "un pezzo diverso in un fotogramma solo: non passa")
    prova(!ProvaUguali.giudica([u]).ok, "fotogrammi mancanti: non passa")
}
print("== esame: cose finite che non si perdono, e niente che resta fermo per sempre")
do {
    // l'app dietro, il Mac finisce uno Short da solo senza la prova delle immagini, poi via il cavo e si riapre
    let w = Mondo(); w.uguali = nil; w.stanco = true; w.video("a"); w.corri(5); w.vai(dietro: true); w.corri(400) { false }
    w.mac.acceso = false; w.corri(90) { false }; w.stanco = false; w.vai(dietro: false); w.passo()
    prova(w.finiti() && w.di("a") == [.mac], "finito dal Mac a telefono bloccato, cavo gia' staccato: non si ributta via (\(w.l.d.video("a")!.fatti) fotogrammi)")
    // la prova passa quando il video e' gia' cominciato
    let p = Mondo(mac: 60); p.uguali = nil; p.stanco = true; p.video("a"); p.corri(40); p.uguali = true; p.stanco = false; p.corri(10)
    let prima = p.l.d.video("a")!.fatti; p.mac.acceso = false; p.corri(70) { false }
    prova(prima > 0 && p.l.d.video("a")!.fatti >= prima, "prova passata a meta' video, poi cavo staccato: gli atti del Mac restano")
    p.corri(); prova(p.finiti() && p.aPosto(), "e il telefono lo finisce")
    // un video gia' diviso, e la prova non vale piu' (iOS o Mac aggiornati, app riaperta senza cavo)
    for (u, spento) in [(nil, true), (false, true), (nil, false), (false, false)] as [(Bool?, Bool)] {
        for chi in [Macchina.telefono, .mac, nil] {
            let x = Mondo(ms: chi == .mac ? 600 : 100, mac: chi == .telefono ? 600 : 100); x.video("a", 120)
            x.corri(4000, { let d = x.di("a"); return chi.map { d == [$0] } ?? (d.count == 2) })
            x.uguali = u; if spento { x.mac.acceso = false }
            x.chiudi(); x.video("a", 120); let t = x.corri(3000)
            prova(x.finiti() && x.aPosto() && (u == nil || x.di("a").count == 1), "prova \(u == nil ? "da rifare" : "non passata"), Mac \(spento ? "spento" : "acceso"), fatto da \(chi?.rawValue ?? "tutti e due"): finito in \(t) s")
        }
    }
    // Mac collegato e vivo che non comincia mai, o non legge gli elenchi
    for (nome, fai) in [("non comincia mai", { $0.pigro = true }), ("non legge gli elenchi", { $0.sordo = true })] as [(String, (MacFinto) -> Void)] {
        for u in [true, nil, false] as [Bool?] { for lungo in [false, true] {
            let x = Mondo(); x.uguali = u; fai(x.mac); x.stanco = true; x.video("a", 120, lungo: lungo); x.corri(5); x.stanco = false; let t = x.corri(3000)
            prova(x.finiti() && x.aPosto(), "Mac vivo che \(nome), prova \(u.map(String.init) ?? "nil"), \(lungo ? "lungo" : "Short"): finito in \(t) s")
        } }
    }
    let q = Mondo(); q.uguali = nil; q.mac.pigro = true
    var v = VideoInCoda(id: ProvaUguali.id, impronta: "p", titolo: "prova", atti: ProvaUguali.atti()); v.prova = true
    q.metti(v); q.l.corretto(v.id, Data("{}".utf8)); q.corri(400)
    prova(q.l.d.video(v.id)!.atti.contains { $0.noMac >= 2 }, "prova delle immagini col Mac che non comincia: si rinuncia, non si aspetta per sempre")
}
print("== Short del giro nuovo (scena.json)")
do {
    let w = Mondo(); w.video("g", giro: true); w.passo()
    let q = w.l.d.video("g")!, c = w.l.cavo.appendingPathComponent(q.lavoro), j = leggi(c.appendingPathComponent("lavoro.json"))
    prova(j?["spec"] == nil && j?["giro"] != nil && ["scena.json", "tempi.json"].allSatisfy { fm.fileExists(atPath: c.appendingPathComponent($0).path) }, "sul cavo scena.json e tempi.json, niente spec")
    w.corri(4000, { w.l.d.video("g")!.finito && !w.l.d.video("g")!.daProvare.isEmpty })
    let aspetta = w.finiti(); w.corri()
    let mac = w.l.d.video("g")!.atti.filter { $0.di == .mac }
    prova(!aspetta && w.finiti() && w.aPosto() && w.di("g").count == 2 && w.due == 0 && w.doppi.isEmpty, "fatto da tutte e due, niente due volte")
    prova(!mac.isEmpty && mac.allSatisfy { $0.provato == true } && w.confronti == mac.count, "ogni atto del Mac confrontato una volta prima di usarlo (\(mac.count))")
    let d = Mondo(); d.diversi = ["g"]; d.scarto = 3; d.video("g", giro: true); d.video("h", giro: true); d.corri()
    prova(d.finiti() && d.aPosto() && d.di("g") == [.telefono], "atto diverso: buttato, il video lo finisce il telefono")
    prova(d.di("h").contains(.mac), "e gli altri video il Mac li fa ancora")
    let u = Mondo(mac: 60); u.uguali = false; u.diversi = ["g"]; u.stanco = true; u.video("g", giro: true); u.corri(20); u.stanco = false; u.corri()
    prova(u.finiti() && u.aPosto() && u.di("g") == [.telefono], "tutto del Mac ma e' un'altra immagine: si rifa' sul telefono, mai mescolato")
    let u2 = Mondo(mac: 60); u2.uguali = false; u2.scarto = 3; u2.diversi = ["g"]; u2.stanco = true; u2.video("g", giro: true); u2.corri(20); u2.stanco = false; u2.corri()
    prova(u2.finiti() && u2.aPosto() && u2.di("g") == [.mac], "tutto del Mac e solo un po' diverso (la prova delle immagini non e' passata): resta, non si butta un video intero")
    let u3 = Mondo(mac: 60); u3.uguali = false; u3.scarto = 3; u3.diversi = ["g"]; u3.stanco = true; u3.video("g", giro: true); u3.corri(400, { u3.l.d.video("g")!.atti.contains { $0.di == .mac } })
    u3.stanco = false; u3.corri(3); let prov = u3.l.d.video("g")!.atti.contains { $0.provato == true }; u3.uguali = true; u3.corri()
    prova(prov && u3.finiti() && u3.aPosto() && u3.di("g") == [.telefono], "se poi la prova passa e il telefono entra nel video, gli atti del Mac si riguardano col confronto stretto")
    var tutto = true, doppi = 0, rifatti = 0, saltati = 0
    for quando in stride(from: 0, through: 120, by: 2) { for (quanto, chiude) in [(10, false), (90, true), (9999, false), (9999, true)] {
        let x = Mondo(); x.video("g", giro: true)
        x.corri(ogni: { if $0 == quando { x.mac.attaccato = false }; if $0 == quando + quanto { x.mac.attaccato = true }; if chiude, $0 == quando + 5 { x.chiudi(); x.video("g", giro: true) } })
        tutto = tutto && x.finiti() && x.aPosto(); doppi += x.doppi.count; if quanto == 10 { rifatti += x.due }
        saltati += x.nonProvati + x.l.d.video("g")!.atti.filter { $0.di == .mac && $0.provato != true }.count
    } }
    prova(tutto && doppi == 0 && rifatti == 0 && saltati == 0, "cavo staccato e app chiusa in 244 modi: sempre finito, niente doppio, niente usato senza confronto (\(doppi), \(rifatti), \(saltati))")
    let l = Mondo(); l.mac.attaccato = false; l.video("L", 240, lungo: true, giro: true); l.corri(200)
    prova(l.l.d.video("L")!.fatti == 0, "video lungo del giro nuovo: senza Mac aspetta"); l.mac.attaccato = true; l.corri(); prova(l.finiti() && l.aPosto() && l.lunghiSenzaMac == 0, "col Mac si fa")
    // esame: programma del Mac vecchio, poi aggiornato con lo stesso video in coda, e il contrario
    let ag = Mondo(); ag.video("g", 120, media: true, giro: true); ag.corri(30); prova(!fm.fileExists(atPath: ag.l.cavo.appendingPathComponent(ag.l.d.video("g")!.lavoro).path), "Mac che non conosce scena.json: niente sul cavo")
    ag.video("g", 120, giro: true); ag.corri(); prova(ag.finiti() && ag.aPosto() && ag.di("g").count == 2, "programma aggiornato, stesso video: da qui aiuta anche il Mac")
    let gi = Mondo(); gi.video("g", 120, giro: true); gi.corri(30); gi.mac.acceso = false; gi.video("g", 120, media: true, giro: true); gi.corri(); prova(gi.finiti() && gi.aPosto(), "e al contrario non resta fermo niente")
    // esame: numeri assurdi dal cavo, non devono chiudere l'app ne' impedirle di salvare la coda
    let nu = Mondo(); nu.video("g", giro: true); nu.passo(); nu.l.misuraMac(1e300)
    let gg = nu.l.d.video("g")!, ul = gg.atti.last!.n, dg = nu.l.cavo.appendingPathComponent("\(gg.lavoro)/fatti/\(LavoriInsieme.numero(ul))")
    try! fm.createDirectory(at: dg, withIntermediateDirectories: true); try! Data("mac \(gg.lavoro) \(ul)".utf8).write(to: dg.appendingPathComponent("atto.mp4"))
    try! JSONSerialization.data(withJSONObject: ["v": 1, "id": gg.lavoro, "n": ul, "quadri": gg.atti.last!.quadri, "byte": fm.contents(atPath: dg.appendingPathComponent("atto.mp4").path)!.count, "sha256": impronta(dg.appendingPathComponent("atto.mp4"))!, "secondi": 1e307]).write(to: dg.appendingPathComponent("esito.json"))
    for altro in ["-01", "1", "0002", "../x".replacingOccurrences(of: "/", with: ":"), "999"] { try! fm.createDirectory(at: dg.deletingLastPathComponent().appendingPathComponent(altro), withIntermediateDirectories: true) }
    try! JSONSerialization.data(withJSONObject: ["v": 1, "letta": nu.l.d.rev, "corso": ["id": gg.lavoro, "n": 0, "progresso": 1e300, "manca": 1e300]]).write(to: nu.l.cavo.appendingPathComponent("stato.json"))
    try! fm.setAttributes([.modificationDate: nu.ora], ofItemAtPath: nu.l.cavo.appendingPathComponent("stato.json").path)
    let mm = nu.momento(); nu.l.giro(mm); let frasi = nu.l.d.chiFaCosa(mm).mac + nu.l.d.frase(nu.l.d.video("g")!, mm); nu.chiudi()
    prova(nu.l.d.video("g")?.atti.last?.di == .mac && !frasi.contains("e+"), "numeri assurdi e cartelle strane dal cavo: si va avanti e la coda si salva (\(frasi))")
    nu.corri(); prova(nu.finiti() && nu.aPosto(), "e il video si finisce")
    let k = Mondo(); k.mac.incapace = true; k.video("g", giro: true); k.corri(); prova(k.finiti() && k.di("g") == [.telefono], "programma del Mac vecchio, che lo rifiuta: lo fa il telefono")
}
print("== a caso")
do {
    struct R: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
    var male: [Int] = [], doppi = 0, misti = 0, lunghi = 0
    let giorni = ProcessInfo.processInfo.environment["GIORNI"].flatMap(Int.init) ?? 40, inizio = ProcessInfo.processInfo.environment["DA"].flatMap(Int.init) ?? 0
    for seme in inizio..<(inizio + giorni) {
        var r = R(s: UInt64(seme) &* 7919 &+ 3)
        let w = Mondo(ms: Double.random(in: 40...300, using: &r), mac: Double.random(in: 25...900, using: &r))
        let fissa = Int.random(in: 0..<3, using: &r) > 0; w.uguali = [true, true, false, nil][Int.random(in: 0..<4, using: &r)]
        for i in 0..<Int.random(in: 1...3, using: &r) { w.video("v\(i)", Int.random(in: 4...40, using: &r) * 3, lungo: Int.random(in: 0..<4, using: &r) == 0, giro: seme % 2 == 0) }
        if seme % 6 == 0 { w.diversi = ["v0"] }
        w.scarto = seme % 12 == 0 ? 3 : 40
        w.mac.rompe = Int.random(in: 0...2, using: &r)
        w.corri(1200, ogni: { _ in
            switch Int.random(in: 0..<400, using: &r) {
            case 0: w.mac.attaccato.toggle()
            case 1: w.chiudi()
            case 2: w.vai(dietro: w.davanti)
            case 3: w.stanco.toggle()
            case 4: w.mac.lento = Double.random(in: 0.5...6, using: &r)
            case 5 where !fissa: w.uguali = [true, false, nil][Int.random(in: 0..<3, using: &r)]
            case 6: w.mac.pigro.toggle()
            default: break
            }
        })
        w.mac.attaccato = true; w.vai(dietro: false); w.stanco = false; w.mac.lento = 1; w.mac.pigro = false; w.corri(12000)
        if !w.finiti() || !w.aPosto() { male.append(seme) }
        for x in w.doppi { print("  giornata \(seme): \(x)") }
        doppi += w.doppi.count; lunghi += w.lunghiSenzaMac
        if fissa, w.uguali != true { misti += w.l.d.coda.filter { w.di($0.id).count > 1 }.count }
    }
    prova(male.isEmpty, "\(giorni) giornate storte (cavo, chiusure, sottofondo, file rotti): tutte finite \(male.prefix(10))")
    prova(doppi == 0, "mai lo stesso atto a tutti e due col cavo attaccato (\(doppi))")
    prova(misti == 0 && lunghi == 0, "mai macchine mescolate senza la prova, mai lunghi senza Mac (\(misti), \(lunghi))")
}
print("finestrella: da dietro l'app gira, ma il telefono non puo' disegnare")
do {
    let w = Mondo(); w.uguali = true
    w.video("a", 60, giro: true)
    w.corri(8)                                                  // il telefono ha cominciato, e si esce a meta' atto
    let miei = w.disegnati.count
    w.finestrella = true; w.vai(dietro: true)
    w.corri(4000) { w.l.d.video("a")!.finito }
    prova(w.l.d.video("a")!.finito && w.disegnati.count == miei, "col cavo il Mac finisce tutto mentre sei fuori, compreso l'atto lasciato a meta'")
    prova(w.doppi.isEmpty && w.due == 0, "nessun atto disegnato due volte")
    w.vai(dietro: false); w.vai(dietro: true); w.vai(dietro: false)      // rientro, doppia uscita
    w.corri(400)
    prova(w.finiti() && w.aPosto(), "al ritorno si guardano gli atti del Mac e il video e' pronto da unire")
    let q = Mondo()
    q.video("b", 30, giro: true); q.corri(8); q.finestrella = true; q.vai(dietro: true); q.corri(600)
    prova(!q.finiti() && q.mano == nil, "senza cavo aspetta te, e non prende atti che non puo' disegnare")
    q.vai(dietro: false); q.corri(4000)
    prova(q.finiti() && q.aPosto() && q.due == 0, "e al ritorno riparte senza rifare gli atti gia' fatti")
}
try? fm.removeItem(at: radice)
print(no == 0 ? "OK: \(ok) prove riuscite" : "FALLITE \(no) su \(ok + no)")
exit(no == 0 ? 0 : 1)
