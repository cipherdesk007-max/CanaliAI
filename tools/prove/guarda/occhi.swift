import Foundation

/// Un filmato finto disegnato qui: `scena(t)` dice colore di fondo, posizione del disco, scritte, rumore.
struct Finto { var fondo: (Int, Int, Int), disco: Double, scritte = false, rumore = 0 }
func quadro(_ f: Finto, t: Double, w: Int = 160, h: Int = 90) -> Quadro {
    var b = [UInt8](repeating: 0, count: w * h * 3), caso = UInt32(truncatingIfNeeded: Int(t * 1000) &* 7919 | 1)
    for y in 0..<h { for x in 0..<w {
        var c = f.fondo
        let dx = Double(x) - f.disco * Double(w), dy = Double(y) - Double(h) / 2
        if dx * dx + dy * dy < 500 { c = (240, 220, 40) }
        if f.scritte, y > 60, y < 78, x > 20, x < 140, (x / 2) % 2 == 0 { c = (255, 255, 255) } else if f.scritte, y > 58, y < 80, x > 16, x < 144 { c = (0, 0, 0) }
        if f.rumore > 0 { caso = caso &* 1664525 &+ 1013904223; let r = Int(caso >> 24) % f.rumore - f.rumore / 2; c = (c.0 + r, c.1 + r, c.2 + r) }
        let i = (y * w + x) * 3
        b[i] = UInt8(max(0, min(255, c.0))); b[i + 1] = UInt8(max(0, min(255, c.1))); b[i + 2] = UInt8(max(0, min(255, c.2)))
    } }
    return Quadro(w: w, h: h, rgb: b, t: t)!
}
func provaOcchi() {
    let fondi = [(30, 120, 40), (200, 60, 40), (40, 60, 180), (220, 220, 210), (90, 30, 120)]
    var o = Occhiata()
    for i in 0..<60 { let t = Double(i) / 3, k = Int(t / 4); o.guarda(quadro(.init(fondo: fondi[k % 5], disco: 0.2 + 0.1 * (t - Double(k) * 4), scritte: k == 1), t: t)) }
    let v = o.esito(durata: 20)
    prova(v.esito == .bene && v.pezzi.count == 5 && v.pezzi.allSatisfy { abs($0.secondi - 4) < 0.4 }, "tagli ogni 4 s: \(v.pezzi.map(\.secondi))")
    prova(v.pezzi.map(\.scritte) == [false, true, false, false, false], "scritte: \(v.pezzi.map(\.scritte))")
    prova(v.intero && abs(v.visti - 20) < 0.5 && !v.tavolozza.isEmpty, "visti \(v.visti) \(v.tavolozza)")
    prova(v.fattura == .disegno, "zone piatte e colori: \(v.fattura)")
    // un movimento veloce non e' un taglio
    var m = Occhiata(); for i in 0..<40 { let t = Double(i) / 3; m.guarda(quadro(.init(fondo: (30, 120, 40), disco: (t * 0.35).truncatingRemainder(dividingBy: 1)), t: t)) }
    prova(m.esito(durata: nil).pezzi.count == 1, "movimento preso per taglio: \(m.esito(durata: nil).pezzi.count)")
    prova(m.esito(durata: nil).pezzi[0].movimento > v.pezzi[0].movimento, "piu' veloce, piu' movimento")
    // ripresa vera: grana ovunque
    var g = Occhiata(); for i in 0..<30 { g.guarda(quadro(.init(fondo: (110, 100, 90), disco: 0.5, rumore: 60), t: Double(i) / 3)) }
    prova(g.esito(durata: 10).fattura == .ripresa && g.esito(durata: 10).pezzi.count == 1, "grana: \(g.esito(durata: 10).fattura)")
    // rettangolo nero del telefono: si riconosce; un inizio al buio no
    var n = Occhiata(); for i in 0..<20 { n.guarda(quadro(.init(fondo: (0, 0, 0), disco: -5), t: Double(i) / 3)) }
    prova(n.tuttoNero && n.esito(durata: 60).esito == .nero && n.esito(durata: 60).pezzi.isEmpty, "nero non visto")
    var b = Occhiata(); for i in 0..<30 { b.guarda(quadro(i < 9 ? .init(fondo: (0, 0, 0), disco: -5) : .init(fondo: (200, 60, 40), disco: 0.5), t: Double(i) / 3)) }
    prova(!b.tuttoNero && b.esito(durata: 10).esito == .bene, "inizio al buio preso per nero")
    var corto = Occhiata(); for i in 0..<10 { corto.guarda(quadro(.init(fondo: (0, 0, 0), disco: -5), t: Double(i) / 3)) }
    // il lettore mostra titolo e comandi per 3 secondi sopra a un video nero
    var coi = Occhiata()
    for i in 0..<80 { var p = [UInt8](repeating: 0, count: 160 * 90 * 3); if i < 12 { for k in 0..<4000 { p[k] = 220 } }; coi.guarda(Quadro(w: 160, h: 90, rgb: p, t: Double(i) / 4)!) }
    prova(coi.tuttoNero && coi.esito(durata: 60).pezzi.isEmpty, "comandi del lettore sul nero presi per una scena")
    var bordo = Occhiata()
    for i in 0..<40 { var p = [UInt8](repeating: 0, count: 160 * 90 * 3); for k in 0..<480 { p[k] = 200 }; bordo.guarda(Quadro(w: 160, h: 90, rgb: p, t: Double(i) / 4)!) }
    prova(bordo.esito(durata: 60).esito == .nero, "nero con un bordo: \(bordo.esito(durata: 60).esito)")
    // marchio fisso in basso a destra, titolo nei primi 4 secondi, barra che avanza: e' ancora il riquadro nero
    func segni(_ i: Int, marchio: Bool, titolo: Bool, barra: Bool) -> Quadro {
        var p = [UInt8](repeating: 0, count: 160 * 90 * 3)
        func r(_ x: Range<Int>, _ y: Range<Int>) { for b in y { for a in x { for k in 0..<3 { p[(b * 160 + a) * 3 + k] = 230 } } } }
        if marchio { r(132..<154, 80..<86) }; if titolo, i < 16 { r(4..<100, 4..<12) }; if barra { r(0..<(1 + i / 2), 88..<90) }
        return Quadro(w: 160, h: 90, rgb: p, t: Double(i) / 4)!
    }
    for (m, t, b) in [(true, false, false), (true, true, false), (false, true, true), (true, true, true)] {
        var o = Occhiata(); for i in 0..<160 { o.guarda(segni(i, marchio: m, titolo: t, barra: b)) }
        let e = o.esito(durata: 40); prova(o.tuttoNero && e.esito == .nero && e.pezzi.isEmpty && !e.utile, "nero coi segni del lettore \(m) \(t) \(b): \(e.esito)")
    }
    // un cielo stellato e una candela al centro sono video veri
    var cielo = Occhiata(), candela = Occhiata()
    for i in 0..<80 {
        var p = [UInt8](repeating: 0, count: 160 * 90 * 3), q = p
        for k in 0..<120 { let z = ((k * 7919 + i / 8 * 13) % 14_400) * 3; p[z] = 200; p[z + 1] = 200; p[z + 2] = 220 }
        for y in 40..<52 { for x in (60 + i % 20)..<(72 + i % 20) { q[(y * 160 + x) * 3] = 250; q[(y * 160 + x) * 3 + 1] = 160 } }
        cielo.guarda(Quadro(w: 160, h: 90, rgb: p, t: Double(i) / 4)!); candela.guarda(Quadro(w: 160, h: 90, rgb: q, t: Double(i) / 4)!)
    }
    prova(!cielo.tuttoNero && cielo.esito(durata: 20).esito != .nero && !candela.tuttoNero && candela.esito(durata: 20).utile, "scene buie vere: \(cielo.esito(durata: 20).esito) \(candela.esito(durata: 20).esito)")
    prova(!corto.tuttoNero, "3 secondi di buio non bastano per dire nero")
    // immagine bloccata, poche immagini, tempo che torna indietro, pezzi separati
    var f = Occhiata(); for i in 0..<30 { f.guarda(quadro(.init(fondo: (90, 30, 120), disco: 0.5), t: Double(i) / 3)) }
    prova(f.esito(durata: 10).esito == .fermo, "immagine ferma")
    var p = Occhiata(); p.guarda(quadro(.init(fondo: (90, 30, 120), disco: 0.5), t: 0)); prova(p.esito(durata: 10).esito == .poco, "una sola immagine")
    prova(Occhiata().esito(durata: nil).esito == .poco && Quadro(w: 160, h: 90, rgb: [1], t: 0) == nil, "vuoto")
    var s = Occhiata(); for t in Array(stride(from: 100.0, to: 110, by: 0.33)) + Array(stride(from: 0.0, to: 10, by: 0.33)) { s.guarda(quadro(.init(fondo: t > 50 ? (200, 60, 40) : (30, 120, 40), disco: 0.4 + (t.truncatingRemainder(dividingBy: 10)) * 0.03), t: t)) }
    let sv = s.esito(durata: 110)
    prova(sv.pezzi.count == 2 && sv.visti < 22 && !sv.intero && sv.pezzi[0].secondi < 11, "pezzi lontani: visti \(sv.visti), \(sv.pezzi.map(\.secondi))")
    let sc = Scaletta.fai(.init(titolo: "Zorblax", secondi: 110, visione: sv), tema: "x", lungo: false)
    prova(sc.nonVisto.contains { $0.contains("in mezzo") } && sc.scene.contains { $0.da == .dedotto } && sc.scene.contains { $0.da == .visto }, "parti non viste dette: \(sc.nonVisto)")
    var lampo = Occhiata(); for i in 0..<60 { lampo.guarda(quadro(.init(fondo: i == 30 ? (255, 255, 255) : (30, 60, 40), disco: 0.4), t: Double(i) / 8)) }
    prova(lampo.esito(durata: 7.5).pezzi.count <= 2, "un lampo non fa tre scene: \(lampo.esito(durata: 7.5).pezzi.count)")
    // il lettore
    prova(LettoreYouTube.pagina("abc", origine: "x") == nil && LettoreYouTube.pagina("aaaaaaaaaa'", origine: "x") == nil, "id sbagliato")
    let h = LettoreYouTube.pagina("b4WIIO9cBXI", origine: LettoreYouTube.origine("com.canaliai.CanaliAI"))!
    prova(h.contains("https://com.canaliai.canaliai") && h.contains("mute:1") && !h.contains("nocookie"), "pagina")
    prova(LettoreYouTube.leggi(#"{"pronto":true,"stato":1,"t":2.5,"durata":60,"errore":0,"fermo":false,"muto":true}"#)?.va == true && LettoreYouTube.leggi("{}") == nil && LettoreYouTube.leggi(nil) == nil, "stato")
    for d in [10.0, 180, 201, 600, 3600, 36_000] { let t = LettoreYouTube.tratti(d); prova(t.last!.upperBound <= d + 0.01 && zip(t, t.dropFirst()).allSatisfy { $0.upperBound < $1.lowerBound } && t.reduce(0) { $0 + $1.upperBound - $1.lowerBound } <= 201, "tratti \(d): \(t)") }
    prova(LettoreYouTube.tratti(0) == [0...200] && LettoreYouTube.restano(150).isEmpty && LettoreYouTube.restano(900).allSatisfy { $0.lowerBound >= 200 } && LettoreYouTube.restano(900).last?.upperBound == 900, "durata non ancora saputa")
    prova(LettoreYouTube.fuoriDaYouTube(150) && !LettoreYouTube.fuoriDaYouTube(100), "errori")
}

/// Il lettore va ma la durata arriva dopo: si aspetta e si rilegge.
func provaDurata() async {
    var n = 0
    let va = LettoreYouTube.Stato(pronto: true, stato: 1)
    let s = await LettoreYouTube.conDurata(va, entro: 2, passo: 0.02) { n += 1; var x = va; x.durata = n < 5 ? 0 : 95; return x }
    prova(s.durata == 95 && n == 5, "durata in ritardo: \(s.durata) dopo \(n)")
    let z = await LettoreYouTube.conDurata(va, entro: 0.1, passo: 0.02) { va }
    prova(z.durata == 0 && LettoreYouTube.tratti(z.durata) == [0...200], "mai detta: si guarda lo stesso")
}
