// L'altra meta' del cavo, per le prove su Linux e Mac: usa il VERO codice dell'app (protocollo, regole, audio), senza interfaccia.
//   telefono-finto progetto copione.json             stampa il lavoro che scriverebbe l'app
//   telefono-finto manda <Documents> copione.json    scrive il lavoro per il Mac e stampa l'id
//   telefono-finto chiedi <Documents> sistema domanda
//   telefono-finto rileggi <Documents>               la scheda di prova per il revisore
//   telefono-finto segui <Documents> <id> video|testo [secondi]   decide come l'app: IMPORTATO / FACCIO IO: motivo
//   telefono-finto audio lavoro.json voci/ fuori     rifa' l'audio con il codice Swift (voci/<battuta>-<pezzo>.f32 a 48 kHz)
//   telefono-finto prove                             controlli di decisioni e scelte
import Foundation

struct Copione: Decodable {
    struct S: Decodable { var stile: String; var titolo: String?; var sotto: String?; var testo: String; var capitolo: Int?; var duello: DuelScene? }
    var titolo: String; var formato: String; var look: String; var variante: Int?; var mood: String; var seme: Int; var musica: Bool?; var scene: [S]
}
let arg = CommandLine.arguments
func sha(_ d: Data) -> String {   // sha256sum: su Linux non c'e' CryptoKit
    let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString); try! d.write(to: u); defer { try? FileManager.default.removeItem(at: u) }
    return shaFile(u) ?? ""
}
func shaFile(_ u: URL) -> String? {
    let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    #if os(macOS)
    p.arguments = ["shasum", "-a", "256", u.path]
    #else
    p.arguments = ["sha256sum", u.path]
    #endif
    p.standardOutput = o; try? p.run(); let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    return String(decoding: d, as: UTF8.self).split(separator: " ").first.map(String.init)
}
func lavoro(_ f: String, scena: String) throws -> MacLavoro {
    let c = try JSONDecoder().decode(Copione.self, from: Data(contentsOf: URL(fileURLWithPath: f)))
    var ch = Channel(title: "Canale di prova"); ch.accountEmail = "segreta@example.com"
    var p = VideoProject(channelId: ch.id, topic: c.titolo)
    p.youtubeTitle = c.titolo; p.seed = c.seme; p.format = VideoFormat(rawValue: c.formato)!; p.mood = VideoMood(rawValue: c.mood)
    p.setLook(VideoLook(rawValue: c.look)!, variant: c.variante ?? 0)
    p.shots = c.scene.map { s in var x = Shot(); x.style = ShotStyle(rawValue: s.stile)!; x.title = s.titolo ?? ""; x.subtitle = s.sotto ?? ""; x.narration = s.testo; x.chapter = s.capitolo; x.duel = s.duello; return x }
    if c.scene.contains(where: { $0.capitolo != nil }) { p.kind = .long }
    var q = NarrationRequest(lines: p.shots.map(\.narration), styles: p.shots.map(\.style.rawValue), hasTitle: p.shots.map { !$0.title.isEmpty }, chapters: p.shots.map(\.chapter), duels: p.shots.map(\.duel))
    q.music = c.musica ?? true; q.seed = p.seed; q.look = p.look?.rawValue; q.mood = p.mood?.rawValue
    return MacLavoro.video(p, canale: ch, audio: q, scena: scena)
}
func stampa<T: Encodable>(_ x: T) throws { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; print(String(decoding: try e.encode(x), as: UTF8.self)) }

final class DaFile: SpeechEngine {
    let name = "file"; var coda: [[Float]] = []
    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio { SpeechAudio(samples: coda.removeFirst(), sampleRate: 48_000) }
}

let scheda = MacLavoro.Revisione(domanda: "Perche' il cielo e' blu?", secondi: 60, frasi: [.init(id: "F1", testo: "La luce blu rimbalza.", figure: [.init(id: "I1", mostra: "aria: la luce rimbalza")])])

func prove() {
    var ko = 0
    func ok(_ b: Bool, _ s: String) { print((b ? "ok      " : "FALLITO ") + s); if !b { ko += 1 } }
    let docs = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString), c = MacCartella(documenti: docs)
    defer { try? FileManager.default.removeItem(at: docs) }
    func scrivi(_ rel: String, _ s: String) { let u = c.radice.appendingPathComponent(rel); try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! Data(s.utf8).write(to: u) }
    let vivo = #"{"v":1,"mac":"M","video":{"pronto":true,"secondi_per_secondo":4},"testo":{"pronto":false}}"#
    ok(c.presenza() == nil, "senza mac.json non c'e' nessun Mac")
    scrivi("mac.json", vivo); ok(c.presenza() != nil, "Mac collegato")
    ok(c.presenza(adesso: Date().addingTimeInterval(31)) == nil, "battito vecchio: Mac non collegato")
    scrivi("mac.json", vivo.replacingOccurrences(of: "\"v\":1", with: "\"v\":2")); ok(c.presenza() == nil, "protocollo di un'altra versione: si ignora")
    scrivi("mac.json", vivo)
    ok(c.lavoro("../../x") == nil && c.lavoro("abc") == nil && c.lavoro(UUID().uuidString.lowercased()) == nil, "percorsi: solo identificativi veri")
    let l = MacLavoro.testo(system: "a", prompt: "b"); try! c.consegnaAlMac(l)
    ok(c.aperti() == [l.id], "lavoro scritto")
    ok(c.decidi(l.id, attesa: 5, ferma: 0) == .aspetta, "si aspetta")
    ok(c.decidi(l.id, attesa: 91, ferma: 0) == .faccioIo("il Mac non risponde"), "nessuno lo prende: lo fa il telefono")
    scrivi("\(l.id)/presa.json", "{}"); ok(c.decidi(l.id, attesa: 91, ferma: 0) == .aspetta, "preso: si aspetta")
    ok(c.decidi(l.id, attesa: 200, ferma: 0, adesso: Date().addingTimeInterval(61)) == .faccioIo("il cavo è staccato"), "cavo staccato")
    ok(c.decidi(l.id, attesa: 2_000, ferma: 721) == .faccioIo("il Mac si è bloccato"), "Mac bloccato")
    scrivi("\(l.id)/stato.json", #"{"v":1,"id":"\#(l.id)","fase":"errore","dettaglio":"boh"}"#); ok(c.decidi(l.id, attesa: 5, ferma: 0) == .faccioIo("boh"), "errore del Mac")
    scrivi("\(l.id)/consegna/esito.json", #"{"v":1,"id":"\#(l.id)","tipo":"testo","file":[],"testo":{"risposta":"ciao"}}"#)
    ok(c.decidi(l.id, attesa: 5, ferma: 0, adesso: Date().addingTimeInterval(9_000)) == .importa, "consegnato: si importa anche a cavo staccato")
    ok(!c.ritira(l.id, motivo: "x"), "non si ritira un lavoro gia' consegnato")
    ok((try? c.esito(l.id, tipo: "testo") { _ in nil })?.testo?.risposta == "ciao", "consegna letta")
    ok((try? c.esito(l.id, tipo: "video") { _ in nil }) == nil, "consegna di un altro tipo rifiutata")
    scrivi("\(l.id)/consegna/esito.json", #"{"v":1,"id":"\#(l.id)","tipo":"video","file":[{"nome":"../../canaliai.json","byte":1,"sha256":"00"}],"video":{"durate":[],"parlato":[],"parole":[]}}"#)
    ok((try? c.esito(l.id, tipo: "video") { _ in "00" }) == nil, "nome di file estraneo rifiutato")
    let m = MacLavoro.testo(system: "a", prompt: "b"); try! c.consegnaAlMac(m)
    ok(c.ritira(m.id, motivo: "x") && c.ritirato(m.id) && c.decidi(m.id, attesa: 1, ferma: 0) == .faccioIo("già ritirato"), "ritirato: la consegna che arriva dopo non vale")
    c.elimina(m.id); ok(c.aperti() == [l.id], "cartella tolta")
    typealias V = MacPresenza.Video
    let v = V(pronto: true, secondi_per_secondo: 4, secondi_fissi: 20, cavo_secondi_per_secondo: 0.1)     // 45 s di video: 204,5 s
    ok(MacScelta.video(v, durata: 45, telefono: 6) && !MacScelta.video(v, durata: 45, telefono: 5.5), "Mac solo se chiaramente piu' veloce, cavo compreso")
    ok(!MacScelta.video(v, durata: 45, telefono: nil), "iPhone mai misurato: iPhone")
    ok(!MacScelta.video(V(pronto: true, secondi_per_secondo: 1), durata: 45, telefono: 99), "cavo mai misurato: iPhone")
    ok(!MacScelta.video(V(pronto: true, cavo_secondi_per_secondo: 0), durata: 45, telefono: 99), "Mac mai misurato: iPhone")
    ok(MacScelta.video(v, durata: 45, telefono: 3, altri: 1) && !MacScelta.video(v, durata: 45, telefono: 2, altri: 1) && MacScelta.video(v, durata: 45, telefono: 2, altri: 2), "in parallelo: il Mac aiuta anche se piu' lento, purche' finisca in tempo")
    ok(MacScelta.video(v, durata: 45, telefono: nil, affaticato: true) && !MacScelta.video(V(pronto: true), durata: 45, telefono: nil, affaticato: true), "iPhone affaticato: Mac, se misurato")
    ok(MacScelta.video(V(pronto: true), durata: 45, telefono: 1, scelto: true) && !MacScelta.video(V(pronto: false), durata: 45, telefono: 1, scelto: true), "«Fallo sul Mac» vale sempre, se il Mac e' pronto")
    typealias T = MacPresenza.Testo
    ok(!MacScelta.testo(T(pronto: true, caratteri_al_secondo: 11), telefono: 10) && MacScelta.testo(T(pronto: true, caratteri_al_secondo: 13), telefono: 10) && !MacScelta.testo(T(pronto: true, caratteri_al_secondo: 99), telefono: nil), "testi: stessa regola, misurata a parte")
    ok(MacScelta.testo(T(pronto: true, caratteri_al_secondo: 1), telefono: 10, curati: true) && !MacScelta.testo(T(pronto: false), telefono: 1, curati: true), "testi curati: scelta di qualita', non di velocita'")
    // il revisore: solo con un Mac che lo sa fare, libero e abbastanza svelto
    func mac(_ s: String) -> MacPresenza? { scrivi("mac.json", String(vivo.dropLast()) + s + "}"); return c.presenza() }
    ok(mac("").map { $0.revisore == nil && !MacRevisore.conviene($0) } == true, "programma del Mac vecchio: niente rilettura")
    ok(MacRevisore.conviene(mac(#","revisore":{"pronto":true,"secondi":90}"#)) && !MacRevisore.conviene(nil), "Mac pronto: rilegge")
    ok(!MacRevisore.conviene(mac(#","revisore":{"pronto":false,"motivo":"sto disegnando"}"#)) && !MacRevisore.conviene(mac(#","occupato":"x","revisore":{"pronto":true}"#)) && !MacRevisore.conviene(mac(#","in_coda":1,"revisore":{"pronto":true}"#)), "il disegno viene prima")
    ok(!MacRevisore.conviene(mac(#","revisore":{"pronto":true,"secondi":400}"#)), "Mac troppo lento: non si aspetta")
    ok(mac(#","novita":{"x":[1]}"#) != nil, "campi che questa app non conosce: si ignorano")
    let tanti = [RilievoMac(dove: "F1", tipo: "senza_senso", problema: "male", correzione: " "), RilievoMac(dove: "F1", tipo: "figura", problema: "doppio"), RilievoMac(dove: "F9", tipo: "figura", problema: "x"), RilievoMac(dove: "I1", tipo: "figura", problema: " ")]
    ok(MacRevisore.buoni(tanti, di: scheda) == [RilievoMac(dove: "F1", tipo: "senza_senso", problema: "male")], "rilievi: solo su cose che ci sono, uno per cosa")
    print(ko == 0 ? "TUTTO OK" : "\(ko) controlli falliti"); exit(ko == 0 ? 0 : 1)
}

switch arg.count > 1 ? arg[1] : "" {
case "progetto": try stampa(try lavoro(arg[2], scena: arg.count > 3 ? arg[3] : String(repeating: "0", count: 64)))
case "manda":
    let c = MacCartella(documenti: URL(fileURLWithPath: arg[2]))
    let s = try c.pubblicaScena(URL(fileURLWithPath: ProcessInfo.processInfo.environment["SCENA"]!), impronta: sha)
    if arg.count > 3 { let l = try lavoro(arg[3], scena: s); try c.consegnaAlMac(l); print(l.id) } else { print(s) }
case "chiedi": let c = MacCartella(documenti: URL(fileURLWithPath: arg[2])), l = MacLavoro.testo(system: arg[3], prompt: arg[4]); try c.consegnaAlMac(l); print(l.id)
case "rileggi": let c = MacCartella(documenti: URL(fileURLWithPath: arg[2])), l = MacLavoro.revisione(scheda); try c.consegnaAlMac(l); print(l.id)
case "segui":
    let c = MacCartella(documenti: URL(fileURLWithPath: arg[2])), id = arg[3], t0 = Date(), limite = arg.count > 5 ? Double(arg[5])! : 600
    var ultimo: MacStato?, cambiato = Date()
    while true {
        let s = c.stato(id); if s != ultimo { ultimo = s; cambiato = Date() }
        switch c.decidi(id, attesa: Date().timeIntervalSince(t0), ferma: Date().timeIntervalSince(cambiato)) {
        case .importa:
            do { let e = try c.esito(id, tipo: arg[4], impronta: shaFile)
                if arg[4] == "video" { var p = c.leggi(MacLavoro.self, c.lavoro(id)!.appendingPathComponent("lavoro.json"))!.video!.progetto; guard MacCartella.applica(e, a: &p) else { print("FACCIO IO: scene diverse"); exit(3) }; print("IMPORTATO \(p.totalDuration) \(p.audioSignature ?? "-")") } else if arg[4] == "revisione" { print("IMPORTATO " + MacRevisore.buoni(e.revisione!.problemi, di: scheda).map { "\($0.dove) \($0.tipo) \($0.correzione ?? "-")" }.joined(separator: "|")) } else { print("IMPORTATO " + e.testo!.risposta) }
                exit(0) } catch { _ = c.ritira(id, motivo: "\(error.localizedDescription)"); print("FACCIO IO: \(error.localizedDescription)"); exit(3) }
        case .faccioIo(let w): print(c.ritira(id, motivo: w) ? "FACCIO IO: \(w)" : "di nuovo"); exit(3)
        case .aspetta: if Date().timeIntervalSince(t0) > limite { print("TROPPO TEMPO \(String(describing: ultimo))"); exit(4) }; usleep(200_000)
        }
    }
case "audio":
    let l = try JSONDecoder().decode(MacLavoro.self, from: Data(contentsOf: URL(fileURLWithPath: arg[2]))).video!, a = l.audio, e = DaFile()
    for (i, b) in a.battute.enumerated() { for k in b.pezzi.indices { e.coda.append(try Data(contentsOf: URL(fileURLWithPath: "\(arg[3])/\(i)-\(k).f32")).withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }) } }
    var q = NarrationRequest(lines: l.progetto.shots.map(\.narration), styles: a.stili, hasTitle: a.conTitolo, chapters: a.capitoli, duels: a.duelli ?? [])
    q.music = a.musica; q.seed = a.seme; q.look = a.look; q.mood = a.mood; q.avoidSignature = a.evita
    var out: [Float] = []; let t0 = Date()
    let n = try await AudioPipeline.build(q, engine: e, url: URL(fileURLWithPath: arg[4] + ".caf"), resample: { s, _ in s }) { for i in $0.indices { out.append($0[i]); out.append($1[i]) } }
    try out.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: arg[4] + ".f32")) }
    struct R: Encodable { let durate: [Double], parlato: [Double], parole: [[Double]?], firma: String?, effetti: [SFXCue], battiti: [Double], rms: [Float], basso: [Float], lufs: Double, limitatoreDb: Double, secondi: Double }
    try JSONEncoder().encode(R(durate: n.shotDurations, parlato: n.speechDurations, parole: n.wordTimes, firma: n.signature, effetti: n.cues, battiti: n.beats, rms: n.rms, basso: n.musicLow, lufs: n.report!.lufs, limitatoreDb: n.report!.limiterDb, secondi: Date().timeIntervalSince(t0))).write(to: URL(fileURLWithPath: arg[4] + ".json"))
case "prove": prove()
default: print("uso: vedi l'inizio di main.swift"); exit(2)
}
