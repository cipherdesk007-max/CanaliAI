import Foundation
@testable import App

/// "Impara da questo video": dove cambia, che cosa hai chiesto, le risposte del modello, i passi, la licenza di un link.
@MainActor func tutorial() async {
    // dove cambia: schermate finte 12 x 20. Una pagina, un menu che si apre (pochi punti), una pagina nuova, poi si torna alla prima
    func pagina(_ g: UInt8, _ punti: Range<Int> = 0..<0) -> [UInt8] { var x = [UInt8](repeating: g, count: 240); for k in punti { x[k] = 250 }; return x }
    let a = pagina(20), b = pagina(20, 60..<84), c = pagina(120)
    func rumore(_ x: [UInt8], _ i: Int) -> [UInt8] { var y = x; for k in y.indices { y[k] = y[k] &+ UInt8((k + i) % 3) }; return y }
    var q: [QuadroTutorial] = []
    for i in 0..<40 { let t = Double(i) * 0.5; q.append(.init(t: t, grigi: rumore([a, b, c, a][min(3, i / 10)], i))) }
    let t = Tutorial.tempi(q, durata: 20)
    prova("tutorial: un fotogramma per ogni schermata, anche se si apre solo un menu, senza ripetere", t.count == 3 && t[0] < 5 && (5..<10).contains(t[1]) && (10..<15).contains(t[2]), t)
    prova("tutorial: un video fermo = un fotogramma", Tutorial.tempi(Array(q.prefix(10)), durata: 5).count == 1)
    var molti: [QuadroTutorial] = []
    for i in 0..<120 { let k = i / 4; molti.append(QuadroTutorial(t: Double(i), grigi: pagina(UInt8(k * 8), 0..<(k % 7) * 20))) }
    let tanti = Tutorial.tempi(molti, durata: 120)
    prova("tutorial: mai piu' di otto, in ordine", tanti.count == Tutorial.massimo && tanti == tanti.sorted(), tanti)
    prova("tutorial: niente fotogrammi, niente tempi", Tutorial.tempi([], durata: 3).isEmpty)

    for (s, v) in [("impara da questo video come si taglia una clip", "taglia una clip"), ("Impara a esportare un video in CapCut", "esportare un video in CapCut"), ("guarda questo tutorial e impara", ""),
                   ("dimmi i passaggi per mettere i sottotitoli", "mettere i sottotitoli"), ("è una registrazione dello schermo, impara i passi", "")] { prova("tutorial: \(s)", Tutorial.leggi(s) == v, Tutorial.leggi(s) ?? "nil") }
    for s in ["che cosa vedi?", "impara questo stile", "impara lo stile del video", "fanne uno così", "non imparare da questo video", "bello!", "rifallo uguale"] { prova("non e' un tutorial: \(s)", Tutorial.leggi(s) == nil, Tutorial.leggi(s) as Any) }

    let r1 = Tutorial.leggiRisposta("VEDO: la pagina \"Progetti\" con un tasto \"+\"\nPASSO: Tocca il tasto \"+\" per creare un progetto.", t: 3), r2 = Tutorial.leggiRisposta("**VEDO:** un elenco di clip\n**PASSO:** Scegli la clip da tagliare", t: 9)
    prova("tutorial: legge la risposta", r1.vedo.contains("Progetti") && r1.passo == "Tocca il tasto \"+\" per creare un progetto." && r2.passo == "Scegli la clip da tagliare", (r1, r2))
    prova("tutorial: quello che non si capisce non diventa un passo", Tutorial.leggiRisposta("VEDO: sfocato\nPASSO: non si capisce", t: 1).passo == nil && Tutorial.leggiRisposta("Boh", t: 1).passo == nil)
    let visti = [r1, .init(t: 5, vedo: "", passo: "Tocca il tasto \"+\" per creare un progetto"), r2, .init(t: 12, vedo: "", passo: nil), .init(t: 75, vedo: "", passo: "Tocca \"Esporta\" in alto a destra")]
    let ab = Tutorial.abilita(visti, cosa: "taglia una clip", detto: "impara", fonte: nil)
    prova("tutorial: passi in ordine, senza doppioni, col minuto", ab?.consigli == ["Tocca il tasto \"+\" per creare un progetto (0:03)", "Scegli la clip da tagliare (0:09)", "Tocca \"Esporta\" in alto a destra (1:15)"] && ab?.stato == .daProvare && ab?.campo == .sito, ab?.consigli as Any)
    prova("tutorial: un passo solo non basta", Tutorial.abilita([r1], cosa: "x", detto: "x", fonte: nil) == nil)
    prova("tutorial: poi li usa quando glieli chiedi, e solo allora", Tutorial.blocco("come si taglia una clip?", [ab!]).contains("Scegli la clip") && Tutorial.blocco("come si forma la neve?", [ab!]).isEmpty && Tutorial.blocco("fai un video su una clip", [ab!]).isEmpty)

    // i link: decide l'archivio
    func j(_ s: String) -> Data { Data(s.utf8) }
    prova("link: YouTube e social non passano di qui", ["https://www.youtube.com/watch?v=abc", "https://youtu.be/abc", "https://www.tiktok.com/@x/video/1", "https://www.googlevideo.com/videoplayback?id=1"].allSatisfy { VideoLibero.posto(URL(string: $0)!) == nil })
    let commons = URL(string: "https://commons.wikimedia.org/wiki/File:Test_guida.webm")!
    func risposta(_ lic: String, _ url: String, _ der: String) -> Data {
        var t = #"{"query":{"pages":{"1":{"videoinfo":[{"url":"https://upload.wikimedia.org/a/Test_guida.webm","derivatives":[DER],"extmetadata":{"LicenseShortName":{"value":"LIC"},"LicenseUrl":{"value":"URL"},"Artist":{"value":"<a href='x'>Mario</a>"}}}]}}}}"#
        for (k, v) in [("DER", der), ("LIC", lic), ("URL", url)] { t = t.replacingOccurrences(of: k, with: v) }
        return j(t)
    }
    let mp4 = #"{"src":"//upload.wikimedia.org/t/Test_guida.webm.720p.mp4","height":720},{"src":"//upload.wikimedia.org/t/Test_guida.webm.360p.mp4","height":360}"#
    if case .si(let v)? = await VideoLibero.cerca(commons, prendi: { _ in risposta("CC BY 4.0", "https://creativecommons.org/licenses/by/4.0", mp4) }) {
        prova("link: Commons CC BY, la copia piccola in mp4 e l'autore pulito", v.file.lastPathComponent == "Test_guida.webm.360p.mp4" && v.autore == "Mario" && v.licenza == .ccBy("4.0") && v.pagina.hasSuffix("File:Test_guida.webm"), v)
    } else { prova("link: Commons CC BY", false) }
    for (n, d) in [("CC BY-SA", risposta("CC BY-SA 4.0", "https://creativecommons.org/licenses/by-sa/4.0", mp4)), ("senza licenza", risposta("", "", mp4)), ("solo webm", risposta("CC0", "", "")), ("altro sito", risposta("CC0", "", #"{"src":"https://evil.example/x.mp4","height":360}"#))] {
        if case .no(let p)? = await VideoLibero.cerca(commons, prendi: { _ in d }) { prova("link: Commons \(n) = no", !p.isEmpty) } else { prova("link: Commons \(n) = no", false) }
    }
    let ar = URL(string: "https://archive.org/details/guida1")!
    func arch(_ l: String) -> Data {
        let t = #"{"metadata":{"title":"Guida","creator":"Anna","licenseurl":"LIC"},"files":[{"name":"g grande.mp4","size":"900"},{"name":"g piccolo.mp4","size":"100"},{"name":"g.ogv","size":"5"}]}"#
        return j(t.replacingOccurrences(of: "LIC", with: l))
    }
    if case .si(let v)? = await VideoLibero.cerca(ar, prendi: { _ in arch("http://creativecommons.org/licenses/by/3.0/") }) { prova("link: Internet Archive CC BY, il file piu' piccolo", v.file.absoluteString == "https://archive.org/download/guida1/g%20piccolo%2Emp4" && v.licenza == .ccBy("3.0"), v.file) } else { prova("link: Internet Archive CC BY", false) }
    for l in ["", "http://creativecommons.org/licenses/by-nc/3.0/", "http://creativecommons.org/licenses/by-sa/4.0/"] { if case .no? = await VideoLibero.cerca(ar, prendi: { _ in arch(l) }) { prova("link: Internet Archive \"\(l)\" = no", true) } else { prova("link: Internet Archive \"\(l)\" = no", false) } }
    var chiesto = false
    let altro = await VideoLibero.cerca(URL(string: "https://example.com/tutorial.mp4")!, prendi: { _ in chiesto = true; return nil })
    prova("link: un mp4 qualunque non si scarica", altro == .no(VideoLibero.nonLibero) && !chiesto)

    // tutta la strada in chat, col modello che guarda finto
    let store = AppStore(), chat = ChatStore.shared
    let e = NSTemporaryDirectory() + "tut-" + UUID().uuidString; defer { try? FileManager.default.removeItem(atPath: e) }
    try? FileManager.default.createDirectory(atPath: e + "/Esempi", withIntermediateDirectories: true); MediaFiles.docs = URL(fileURLWithPath: e)
    let m = ChatMedia(video: true, anteprima: "x.jpg", fotogrammi: ["x.jpg"])
    for (i, s) in [2.0, 9.5, 11.0].enumerated() { try? Data([1]).write(to: URL(fileURLWithPath: e + "/" + Tutorial.nomeFile(m.id, i, s))) }
    prova("tutorial: ritrova i fotogrammi tenuti, col secondo giusto", Tutorial.tenuti(m.id, docs: MediaFiles.docs).map(\.t) == [2.0, 9.5, 11.0])
    await ContestoChat.$conversazione.withValue(Conversazione.generale) {
        let prima = ImparaStore.shared.abilita.count
        await chat.sendMedia("impara da questo video come si taglia una clip", media: [m], channelId: nil, store: store)
        prova("tutorial: se non capisce i passi non salva niente e lo dice", ImparaStore.shared.abilita.count == prima && chat.messages.last { !$0.fromUser }?.text.contains("non salvo niente") == true, chat.messages.last?.text ?? "")
        MLXEngine.passi = ["Apri il progetto", "Tocca la clip", "Tocca Dividi"]; defer { MLXEngine.passi = [] }
        await chat.sendMedia("impara da questo video come si taglia una clip", media: [m], channelId: nil, store: store)
        prova("tutorial: impara, lo mostra in chat e dice che va controllato", ImparaStore.shared.abilita.first { $0.nome == "Tutorial: taglia una clip" }?.consigli.count == 3 && chat.messages.last { !$0.fromUser }?.text.contains("controllali") == true, chat.messages.last?.text ?? "")
    }
    for a in ImparaStore.shared.abilita where a.nome.hasPrefix("Tutorial: ") { ImparaStore.shared.cancella(a.id) }
}
/// QUADRETTI=file: grigi 12 x 20 di un video vero, due al secondo (ffmpeg -vf fps=2,scale=12:20:flags=area,format=gray -f rawvideo): dice quali secondi guarderebbe.
func quadretti() {
    guard let f = ProcessInfo.processInfo.environment["QUADRETTI"], let d = try? Data(contentsOf: URL(fileURLWithPath: f)) else { return }
    let n = Tutorial.righe * Tutorial.colonne, q = (0..<d.count / n).map { QuadroTutorial(t: Double($0) / 2, grigi: [UInt8](d[$0 * n..<($0 + 1) * n])) }
    print("SECONDI", Tutorial.tempi(q, durata: Double(q.count) / 2))
}
