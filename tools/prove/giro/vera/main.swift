import Foundation

// Prova vera: domande, fonti di it.wikipedia prese col codice dell'app, modello vero dietro llama-server. Scrive ogni passo in una cartella e riparte da li'.
// SCELTE=1: le fonti le sceglie il modello (FontiScelte), come nell'app. TESTO=1: si ferma alle frasi controllate, senza chiedere se il soggetto ha un modello 3D. CONFINE=1: solo le fonti, niente testo. PORTA=1: le fonti e la porta sulla premessa.
// PAGINE=file.json ({"domanda": [{"titolo", "testo", "url", "lingua"}]}): pagine gia' prese, al posto della ricerca (per provare le fonti in inglese dove en.wikipedia non si apre).
// WEB=1: anche Treccani, NASA ed Europe PMC, come nell'app (CandidatiWeb). Il motore di ricerca qui e' finto e risponde 202, cioe' "no", come faceva davvero dalla macchina delle prove. en.wikipedia si chiama una volta: se dice 429 non si riprova.
// uso: HOME=cartella-vuota vera catalogo.json domande.txt cartella porta [numero]     porta 0 = solo le fonti. In fondo scrive cartella/copioni.md, coi copioni cosi' come escono.
setvbuf(stdout, nil, _IONBF, 0)
// CREATI=a.json,b.json = soggetti creati apposta (li scrive fotografa): il giro li trova nel catalogo, come nell'app.
let A = CommandLine.arguments, creati = Dictionary(uniqueKeysWithValues: try (ProcessInfo.processInfo.environment["CREATI"] ?? "").split(separator: ",").map { try JSONDecoder().decode(SoggettoCreato.self, from: Data(contentsOf: URL(fileURLWithPath: String($0)))) }.map { ($0.chiave, $0) })
let catalogo = try JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: A[1]))).con(creati)
/// .json = fonti gia' pronte ([{"domanda", "fonti": [[titolo, testo, url]]}]): per provare il giro senza rete.
struct Pronta: Codable { var domanda: String, fonti: [[String]] }
let pronte = A[2].hasSuffix(".json") ? try JSONDecoder().decode([Pronta].self, from: Data(contentsOf: URL(fileURLWithPath: A[2]))) : []
let domande = pronte.isEmpty ? try String(contentsOf: URL(fileURLWithPath: A[2]), encoding: .utf8).split(separator: "\n").map(String.init) : pronte.map(\.domanda)
let porta = A[4]

/// La rete dell'app, ma solo it.wikipedia e con curl: su Linux URLSession non conosce il certificato del proxy.
let ancheWeb = ProcessInfo.processInfo.environment["WEB"] == "1"
let rete = ReteFonti(scarica: { q in
    guard let u = q.url, let h = u.host else { throw URLError(.cannotFindHost) }
    if ancheWeb, h == "html.duckduckgo.com" { return u.path == "/robots.txt" ? (200, ["content-type": "text/plain"], Data("User-agent: *\nAllow: /".utf8)) : (202, ["content-type": "text/html"], Data()) }
    guard (["it.wikipedia.org", "en.wikipedia.org"] + (ancheWeb ? ["www.treccani.it", "www.nasa.gov", "www.ebi.ac.uk"] : [])).contains(h) else { throw URLError(.cannotFindHost) }
    // piano, e quando Wikipedia dice di aspettare si aspetta quanto dice: quello che si e' letto resta su disco
    var k = 429, d = Data()
    for _ in 0..<(h == "en.wikipedia.org" ? 1 : 60) where k == 429 {
        try await Task.sleep(nanoseconds: 2_000_000_000)
        let c = Process(), tubo = Pipe(); c.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        c.arguments = ["-sS", "--max-time", "25", "-A", "prova-fonti/1.0", "-w", "\n%{http_code} %header{retry-after}", u.absoluteString]; c.standardOutput = tubo
        try c.run(); d = tubo.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit()
        guard c.terminationStatus == 0, let i = d.lastIndex(of: 10) else { throw URLError(.badServerResponse) }
        let coda = String(decoding: d[(i + 1)...], as: UTF8.self).split(separator: " ").compactMap { Int($0) }
        k = coda.first ?? 0; d = d[..<i]
        if k == 429, h != "en.wikipedia.org" { try await Task.sleep(nanoseconds: UInt64(min(120, coda.dropFirst().first ?? 60) + 2) * 1_000_000_000) }
    }
    return (k, ["content-type": u.path == "/robots.txt" ? "text/plain" : d.first == 60 ? "text/html" : "application/json"], Data(d))
})

func impronta(_ s: String) -> String { String(s.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }, radix: 16) }

@Sendable func modello(_ s: String, _ p: String, _ come: ParametriAI) async throws -> (String, Int, Int) {
    let body = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": s], ["role": "user", "content": p]], "temperature": Double(come.temperatura), "top_p": Double(come.topP), "top_k": come.topK, "min_p": 0, "seed": 7, "max_tokens": come.tetto,
                                                           "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
    // curl e non URLSession: su Linux questa tiene occupato un processore mentre aspetta
    let f = FileManager.default.temporaryDirectory.appendingPathComponent("vera-\(UUID().uuidString).json"); try body.write(to: f); defer { try? FileManager.default.removeItem(at: f) }
    let c = Process(), tubo = Pipe(); c.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    c.arguments = ["-s", "--noproxy", "*", "-H", "Content-Type: application/json", "--data-binary", "@" + f.path, "http://127.0.0.1:\(porta)/v1/chat/completions"]; c.standardOutput = tubo
    try c.run(); let d = tubo.fileHandleForReading.readDataToEndOfFile(); c.waitUntilExit()
    guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let c = (j["choices"] as? [[String: Any]])?.first, let m = c["message"] as? [String: Any], let t = m["content"] as? String else { throw ErroreGiro.nonRiuscito("risposta strana: " + String(decoding: d.prefix(300), as: UTF8.self)) }
    let u = j["usage"] as? [String: Any]
    return (t, u?["prompt_tokens"] as? Int ?? 0, u?["completion_tokens"] as? Int ?? 0)
}
var md = "# Copioni usciti dalla prova vera\n\nCosi' come escono: niente e' stato corretto a mano. Fonti: solo it.wikipedia, prese col codice dell'app. Il controllo delle parole inesistenti qui era SPENTO (il vocabolario italiano c'e' solo su iPhone). La durata e' stimata, non misurata sulla voce.\n"
func salvaCopioni() throws { try Data(md.utf8).write(to: URL(fileURLWithPath: A[3]).appendingPathComponent("copioni.md")) }
for (i, q) in domande.enumerated() where A.count < 6 || Int(A[5]) == i + 1 {
    let dir = try CartellaGiro(URL(fileURLWithPath: A[3]).appendingPathComponent("\(i + 1)")), diario = dir.file("diario.txt")
    @Sendable func scrivi(_ t: String) { if let h = try? FileHandle(forWritingTo: diario) { h.seekToEndOfFile(); h.write(Data((t + "\n").utf8)); try? h.close() } else { try? Data((t + "\n").utf8).write(to: diario) } }
    md += "\n## \(i + 1). \(q)\n\n"
    let opzioni = ProcessInfo.processInfo.environment
    @Sendable func domandaAI(_ a: String, _ s: String, _ p: String, _ c: ParametriAI) async throws -> String {
        // RISPOSTE=cartella: a temperatura 0 la stessa domanda ha la stessa risposta, non si rifa' (il diario dice "ripresa"). RIPRENDI=1: anche a temperatura piu' alta, col seme fisso, per confrontare due strade a parita' di risposte
        let ripresa = c.temperatura == 0 || opzioni["RIPRENDI"] == "1" ? opzioni["RISPOSTE"].map { URL(fileURLWithPath: $0).appendingPathComponent(impronta(s + p) + ".txt") } : nil
        if let f = ripresa, let r = try? String(contentsOf: f, encoding: .utf8) { scrivi("\n######## \(a): ripresa\n--- chiesto\n\(p)\n--- risposto\n\(r)"); return r }
        let t0 = Date(), (r, n, m) = try await modello(s, p, c)
        if let f = ripresa { try? Data(r.utf8).write(to: f) }
        scrivi("\n######## \(a): \(n)+\(m) token, \(Int(Date().timeIntervalSince(t0))) s\n--- chiesto\n\(p)\n--- risposto\n\(r)")
        return r
    }
    if opzioni["SCELTE"] == "1" {
        let t0 = Date()
        var fonti: [Giro.Fonte] = dir.lavoro?.fonti ?? []
        if fonti.isEmpty {
            struct Pagina: Decodable { var titolo: String, testo: String, url: String, lingua: String }
            let date = try opzioni["PAGINE"].map { try JSONDecoder().decode([String: [Pagina]].self, from: Data(contentsOf: URL(fileURLWithPath: $0))) }?[q] ?? []
            let web = ancheWeb ? CandidatiWeb(rete: rete, secondi: 1200) : nil
            defer { if let web { Task { let u = await web.usato(); scrivi("[web] richieste \(u.richieste), byte \(u.byte)") } } }
            switch try await FontiScelte.cerca(q, tuoi: date.flatMap { FontiScelte.paragrafi($0.testo, voce: $0.titolo, url: $0.url, lingua: $0.lingua) }, rete: rete, web: web, dillo: { scrivi("[Fonti] " + $0) }, chiedi: domandaAI) {
            case .trovate(let f): fonti = f.map { .init(titolo: $0.title, testo: $0.text, url: $0.url, lingua: $0.da?.lingua == "en" ? "en" : nil) }
            case .nessuna(let v): print("== \(i + 1). \(q)\nNESSUNA, \(Int(Date().timeIntervalSince(t0))) s: \(FontiScelte.avviso(q, lette: v))"); md += "**Fermato:** \(FontiScelte.avviso(q, lette: v))\n"; try salvaCopioni(); continue
            case .nonRiuscita(let m): print("== \(i + 1). \(q)\nNON RIUSCITA: \(m)"); md += "**Non riuscita:** \(m)\n"; try salvaCopioni(); continue
            }
        }
        var l = dir.lavoro ?? Giro.Lavoro(id: "vera-\(i + 1)", seme: 7 + i, domanda: q, fonti: fonti)
        try dir.salva(l)
        print("== \(i + 1). \(q)  (fonti \(Int(Date().timeIntervalSince(t0))) s)")
        for (k, f) in fonti.enumerated() { print("[\(k + 1)] (\(f.titolo)\(f.lingua.map { ", " + $0 } ?? "")) \(f.testo)") }
        if opzioni["CONFINE"] == "1" { continue }
        if opzioni["PORTA"] == "1" {
            switch try await Porta.controlla(q, fonti.map(\.fatto), chiedi: domandaAI) {
            case .passa: print("PORTA passa")
            case .nonConferma(let a, let f, _): print("PORTA ferma: \(a) | \(f ?? "niente di vicino")")
            }
            continue
        }
        if opzioni["TESTO"] == "1" {
            if opzioni["AVANTI"] == "1" { l.forzata = true }
            let g = Giro(catalogo: catalogo, controllo: ControlloScena(catalogo: catalogo), chiedi: domandaAI, log: { a, t in scrivi("[\(a)] \(t)") })
            do { try await g.testo(&l) { try dir.salva($0) } } catch { print("FERMATO: \(error.localizedDescription)"); md += "**FERMATO:** \(error.localizedDescription)\n"; l = dir.lavoro ?? l }
            print("   testo, in tutto \(Int(Date().timeIntervalSince(t0))) s")
            for f in l.frasi ?? [] {
                let c = f.citate.compactMap { x in l.schede?.first { $0.id == x } }
                print("- \(f.testo)" + (f.dubbio.map { "  DUBBIO: \($0)" } ?? "") + " " + f.citate.joined(separator: ","))
                md += "- \(f.testo)" + (f.dubbio.map { " **DUBBIO: \($0)**" } ?? "") + "\n" + c.map { "  - fonte (\($0.titolo)): \"\($0.citazione)\" \($0.sito)\n" }.joined()
            }
            for n in l.note { md += "Nota: \(n)\n" }
            try salvaCopioni(); continue
        }
    }
    // come scriviGiro nell'app: se le frasi scelte non dicono il motivo si cerca una seconda volta
    var libreria = pronte.isEmpty ? await Fonti.cerca(tema: q, lingua: "it", rete: rete, secondi: 1200).fatti : pronte[i].fonti.enumerated().map { Grounding.Fact(title: $1[0], text: $1[1], article: 0, index: $0, url: $1[2]) }
    var scelti = SceltaFatti.scegli(libreria, domanda: q, limite: MetodoFrasi.fonti)
    if pronte.isEmpty {
        (libreria, scelti) = await SceltaFatti.raccogli(libreria, domanda: q, catalogo: catalogo, limite: MetodoFrasi.fonti, rete: rete, dillo: { print("   (\($0))") }, altre: { await Fonti.cerca(tema: $0, lingua: "it", rete: rete, secondi: 1200).fatti })
        if SceltaFatti.chiedeIlMotivo(q), !SceltaFatti.haIlMotivo(scelti, domanda: q) { md += "**Fermato prima del modello:** nelle fonti lette non c'e' il motivo.\n"; print("== \(i + 1). \(q)\nnelle fonti non c'e' il motivo"); if porta != "0" { try salvaCopioni(); continue } }
    }
    if porta == "0" { print("== \(i + 1). \(q)"); let r = Risposta(q); print("   risponde: " + (r.migliori(libreria).first.map { "(\(libreria[$0.i].title)) \(libreria[$0.i].text) [\(String(format: "%.2f", $0.voto))]" } ?? "nessuna")); if let p = Porta.premessa(q) { let t = scelti; print("   porta, senza modello: " + (Porta.esiste(p, t) || Porta.scontata(p, t) ? "passa" : "la guarda il modello")) }; for (k, f) in scelti.enumerated() { print("[\(k + 1)] (\(f.title)) \(f.text)") }; continue }
    var inizio = dir.lavoro ?? Giro.Lavoro(id: "vera-\(i + 1)", seme: 7 + i, domanda: q, fonti: scelti.map { .init(titolo: $0.title, testo: $0.text, url: $0.url) })
    if !creati.isEmpty { inizio.creati = creati }
    if ProcessInfo.processInfo.environment["AVANTI"] == "1" { inizio.forzata = true }      // come "Vai avanti lo stesso"
    let g = Giro(catalogo: catalogo, controllo: ControlloScena(catalogo: catalogo), chiedi: { a, s, p, c in
        let t0 = Date(), (r, n, m) = try await modello(s, p, c)
        scrivi("\n######## \(a): \(n)+\(m) token, \(Int(Date().timeIntervalSince(t0))) s\n--- chiesto\n\(p)\n--- risposto\n\(r)")
        return r
    }, log: { a, t in scrivi("[\(a)] \(t)") })
    // come nell'app: senza una forma si va con lo schema
    if inizio.scena == nil, inizio.schema == nil, (try? await g.senzaForma(q)) == true { inizio.schema = true }
    let partenza = inizio, t0 = Date()
    do {
        let l = try await g.scrivi(partenza) { try dir.salva($0) }, s = l.scena!, secondi = Int(Date().timeIntervalSince(t0)), schede = Dictionary(uniqueKeysWithValues: (l.schede ?? []).map { ($0.id, $0) })
        print("== \(i + 1). \(q)  (\(secondi) s, durata \(Int(TempiScena.stima(s).durata)) s, dubbi: \(l.dubbi?.count ?? 0))")
        md += "Durata stimata \(Int(TempiScena.stima(s).durata.rounded())) s. Tempo impiegato \(secondi) s. Frasi da controllare: \(l.dubbi?.count ?? 0).\n\n"
        for f in s.frasi {
            print("\(f.id) \(f.testo)" + (l.dubbi?[f.id].map { "  DUBBIO: \($0)" } ?? ""))
            md += "**\(f.id).** \(f.testo)" + (l.dubbi?[f.id].map { "  **DUBBIO: \($0)**" } ?? "") + "\n"
            for x in (l.citate?[f.id] ?? []).compactMap({ schede[$0] }).filter({ $0.valore == nil }) { md += "- fonte (\(x.titolo)): \"\(x.citazione)\" \(x.sito)\n" }
            if (l.citate?[f.id] ?? []).isEmpty { md += "- fonte: nessuna\(f.testo.hasSuffix("?") ? " (e' la domanda)" : "")\n" }
            for m in f.immagini { md += "- immagine su \"\(m.parola)\": \(m.parte), \(m.evento)\n" }
            if l.senzaImmagine?.contains(f.id) == true { md += "- nessun soggetto adatto: resta l'immagine di prima\n" }
            md += "\n"
        }
        try? dir.scrivi(TempiScena.stima(s), "tempi.json")      // con scena.json si apre nella pagina vera
        for n in l.note { md += "Nota: \(n)\n\n" }
    } catch {
        let secondi = Int(Date().timeIntervalSince(t0))
        print("== \(i + 1). \(q)  (\(secondi) s)\nFERMATO: \(error.localizedDescription)"); md += "**FERMATO** dopo \(secondi) s: \(error.localizedDescription)\n"
        // il testo c'era, ma le immagini no: si legge lo stesso
        if let l = dir.lavoro, let F = l.frasi { md += "\nFrasi scritte (\(l.controllate == true ? "gia' controllate" : "non ancora controllate")), senza video:\n"; for f in F { md += "- \(f.testo)" + (f.dubbio.map { " **DUBBIO: \($0)**" } ?? "") + " [" + f.citate.compactMap { c in l.schede?.first { $0.id == c }?.citazione }.joined(separator: " / ") + "]\n" } }
    }
    try salvaCopioni()
}
