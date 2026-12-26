import Foundation

// Gli atti divisi tra telefono e Mac: i file sul telefono e sul cavo. Solo Foundation: lo stesso codice si prova su Linux contro il
// programma vero del Mac (training/pc/tests/test_insieme.py). Le decisioni stanno in Direttore.swift, il documento in PROTOCOLLO.md.
//
//   Documents/lavori-mac/atti/scena/<impronta>/   app -> Mac   la pagina 3D di QUESTA app, tutti i suoi file, con elenco.json
//   Documents/lavori-mac/atti/<id>/lavoro.json    app -> Mac   cosa disegnare: scene, suono, atti; la cartella compare tutta insieme
//   Documents/lavori-mac/atti/<id>/scena.json, tempi.json      Short del giro nuovo: gli stessi byte che disegna il telefono (impronte in lavoro.json)
//   Documents/lavori-mac/atti/<id>/correzioni.json             il controllo immagini, fatto una volta sola da chi comincia
//   Documents/lavori-mac/atti/compiti.json        app -> Mac   l'elenco degli atti che il Mac puo' fare, in ordine, con un numero che cresce
//   Documents/lavori-mac/atti/stato.json          Mac -> app   quale elenco ha letto, cosa disegna, cosa ha finito, cosa non riesce
//   Documents/lavori-mac/atti/<id>/fatti/<n>/     Mac -> app   atto.mp4 + esito.json con byte e sha256; compare tutta insieme

/// Quello che la pagina deve disegnare, uguale per tutte e due le macchine.
struct LavoroAtti: Codable {
    /// `id`: il nome dell'atto in scena.json (A1, A2...).
    struct Atto: Codable { var n: Int; var da: Int; var a: Int; var passo: Int; var id: String? }
    /// Impronte (sha256) di scena.json e tempi.json, che viaggiano accanto.
    struct Giro: Codable { var scena: String; var tempi: String }
    var v = MacProtocollo.versione
    var id: String
    var titolo: String
    var formato: String
    /// Impronta della pagina 3D.
    var scena: String
    var campioni: Int
    /// Fotogrammi di tutto il video.
    var quadri: Int
    /// Le scene di sempre. nil negli Short del giro nuovo: un programma del Mac vecchio li rifiuta invece di disegnare un'altra cosa.
    var spec: SceneSpec?
    var giro: Giro?
    /// Volume di voce e musica a 60 al secondo, a tre decimali.
    var rms: [Double]
    var basso: [Double]
    var atti: [Atto]
}

struct StatoAtti: Codable, Equatable {
    struct Corso: Codable, Equatable { var id: String; var n: Int; var progresso: Double; var manca: Double?; var fase: String? }
    struct Uno: Codable, Equatable { var id: String; var n: Int }
    struct Guasto: Codable, Equatable { var id: String; var n: Int; var rev: Int; var perche: String }
    var v: Int
    var letta: Int
    var corso: Corso?
    var pronti: [Uno]?
    var guasti: [Guasto]?
}

struct EsitoAtto: Codable { var v: Int; var id: String; var n: Int; var quadri: Int; var byte: Int; var sha256: String; var secondi: Double? }

/// Coda, file e cavo insieme. Non sa niente di schermate ne' di 3D: chi disegna chiede `giro` e dice `disegnato`.
final class LavoriInsieme {
    let casa: URL, cavo: URL
    private(set) var d = Direttore()
    private let impronta: (URL) -> String?
    private var fm: FileManager { .default }
    private var ultimiCompiti: Data?, ultimaCoda: Data?
    var diario: (String) -> Void = { _ in }

    /// `casa`: dove il telefono tiene i pezzi. `documenti`: la cartella che il Mac vede col cavo.
    init(casa: URL, documenti: URL, impronta: @escaping (URL) -> String?) {
        self.casa = casa
        self.impronta = impronta
        cavo = documenti.appendingPathComponent(MacProtocollo.cartella, isDirectory: true).appendingPathComponent("atti", isDirectory: true)
        try? fm.createDirectory(at: casa, withIntermediateDirectories: true)
        try? fm.createDirectory(at: cavo, withIntermediateDirectories: true)
        if let x = try? Data(contentsOf: casa.appendingPathComponent("coda.json")), let y = try? JSONDecoder().decode(Direttore.self, from: x) { d = y }
        d.riaperta { v, a in (self.taglia(self.file(v, a.n)) ?? 0) > 0 }
        pulisci()
        salva()
    }

    // MARK: file

    static func numero(_ n: Int) -> String { String(format: "%03d", n) }
    func cartella(_ v: VideoInCoda) -> URL { casa.appendingPathComponent(v.lavoro, isDirectory: true) }
    func file(_ v: VideoInCoda, _ n: Int) -> URL { cartella(v).appendingPathComponent("atto-\(Self.numero(n)).mp4") }
    /// Dove il telefono scrive l'atto che sta disegnando: diventa un atto solo a file chiuso.
    func provvisorio(_ v: VideoInCoda, _ n: Int) -> URL { cartella(v).appendingPathComponent(".atto-\(Self.numero(n)).mp4") }
    private func sulCavo(_ lavoro: String) -> URL { cavo.appendingPathComponent(lavoro, isDirectory: true) }
    private func taglia(_ u: URL) -> Int? { (try? fm.attributesOfItem(atPath: u.path))?[.size] as? Int }
    private func scrivi<T: Encodable>(_ x: T, _ u: URL) throws { try JSONEncoder().encode(x).write(to: u, options: .atomic) }
    private func leggi<T: Decodable>(_ t: T.Type, _ u: URL) -> T? {
        guard let n = taglia(u), n < 16_000_000, let x = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(t, from: x)
    }
    private func salva() {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        guard let x = try? e.encode(d), x != ultimaCoda else { return }          // un giro al secondo: si scrive solo se cambia qualcosa
        if (try? x.write(to: casa.appendingPathComponent("coda.json"), options: .atomic)) != nil { ultimaCoda = x }
    }

    /// Toglie in un colpo solo: prima cambia nome, cosi' il Mac non vede mai una cartella a meta'.
    private func togliDalCavo(_ u: URL) {
        let via = cavo.appendingPathComponent(".tolto-" + UUID().uuidString)
        if (try? fm.moveItem(at: u, to: via)) != nil { try? fm.removeItem(at: via) }
    }
    private func butta(_ lavoro: String) {
        guard MacProtocollo.idValido(lavoro) else { return }
        try? fm.removeItem(at: casa.appendingPathComponent(lavoro))
        togliDalCavo(sulCavo(lavoro))
    }
    /// Cartelle senza padrone, lasciate da una chiusura.
    private func pulisci() {
        let vivi = Set(d.coda.map(\.lavoro))
        for n in (try? fm.contentsOfDirectory(atPath: casa.path)) ?? [] where MacProtocollo.idValido(n) && !vivi.contains(n) { try? fm.removeItem(at: casa.appendingPathComponent(n)) }
        for n in (try? fm.contentsOfDirectory(atPath: cavo.path)) ?? [] {
            let u = cavo.appendingPathComponent(n)
            if n.hasPrefix(".tolto-") || n.hasPrefix(".") && MacProtocollo.idValido(String(n.dropFirst())) { try? fm.removeItem(at: u) }
            if MacProtocollo.idValido(n), !vivi.contains(n) { togliDalCavo(u) }
        }
    }

    // MARK: la pagina 3D

    /// Quello che il Mac non deve avere: i sorgenti che stanno gia' dentro scene.bundle.js.
    static func serve(_ nome: String) -> Bool { !(nome.hasSuffix(".js") && (nome.hasPrefix("lib/") || nome.hasPrefix("vendor/"))) && !nome.split(separator: "/").contains { $0.hasPrefix(".") } }

    /// Mette sul cavo tutta la pagina 3D di questa app, una volta per versione, e ne restituisce l'impronta.
    func pubblicaScena(_ scena: URL) throws -> String {
        struct Voce: Codable { var nome: String; var byte: Int; var sha256: String }
        let base = scena.resolvingSymlinksInPath().path + "/"
        var voci: [Voce] = []
        for case let u as URL in fm.enumerator(at: scena, includingPropertiesForKeys: nil) ?? FileManager.DirectoryEnumerator() {
            var dir: ObjCBool = false
            let p = u.resolvingSymlinksInPath().path
            guard fm.fileExists(atPath: p, isDirectory: &dir), !dir.boolValue, p.hasPrefix(base) else { continue }
            let nome = String(p.dropFirst(base.count))
            guard Self.serve(nome), let n = taglia(u), let s = impronta(u) else { continue }
            voci.append(Voce(nome: nome, byte: n, sha256: s))
        }
        voci.sort { $0.nome < $1.nome }
        guard voci.contains(where: { $0.nome == "index.html" }) else { throw CocoaError(.fileNoSuchFile) }
        let nota = casa.appendingPathComponent(".elenco")
        try Data(voci.map { "\($0.nome)\n\($0.byte)\n\($0.sha256)\n" }.joined().utf8).write(to: nota)
        guard let id = impronta(nota) else { throw CocoaError(.fileReadUnknown) }
        let tutte = cavo.appendingPathComponent("scena", isDirectory: true), dest = tutte.appendingPathComponent(id, isDirectory: true)
        if fm.fileExists(atPath: dest.path) { return id }
        try fm.createDirectory(at: tutte, withIntermediateDirectories: true)
        for v in (try? fm.contentsOfDirectory(atPath: tutte.path)) ?? [] { togliDalCavo(tutte.appendingPathComponent(v)) }
        let tmp = cavo.appendingPathComponent(".tolto-scena", isDirectory: true)
        try? fm.removeItem(at: tmp)
        for v in voci {
            let a = tmp.appendingPathComponent(v.nome)
            try fm.createDirectory(at: a.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: scena.appendingPathComponent(v.nome), to: a)
        }
        try scrivi(voci, tmp.appendingPathComponent("elenco.json"))
        try fm.moveItem(at: tmp, to: dest)
        return id
    }

    // MARK: la coda

    /// Mette (o ritrova) un video in coda e lo pubblica sul cavo, se il Mac puo' farlo.
    /// `file`: quello che viaggia accanto al lavoro (scena.json e tempi.json).
    func aggiungi(_ v: VideoInCoda, file: [String: Data] = [:], lavoro: (VideoInCoda) -> LavoroAtti) throws {
        for via in d.aggiungi(v) { butta(via) }
        guard let q = d.video(v.id) else { return }
        try fm.createDirectory(at: cartella(q), withIntermediateDirectories: true)
        let mio = cartella(q).appendingPathComponent("lavoro.json")
        for (n, x) in file { try x.write(to: cartella(q).appendingPathComponent(n), options: .atomic) }
        if !fm.fileExists(atPath: mio.path) { try scrivi(lavoro(q), mio) }
        if !q.soloTelefono, !fm.fileExists(atPath: sulCavo(q.lavoro).path) {
            let tmp = cavo.appendingPathComponent(".\(q.lavoro)", isDirectory: true)
            try? fm.removeItem(at: tmp)
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            try fm.copyItem(at: mio, to: tmp.appendingPathComponent("lavoro.json"))
            for (n, x) in file { try x.write(to: tmp.appendingPathComponent(n)) }
            if let c = correzioni(q) { try c.write(to: tmp.appendingPathComponent("correzioni.json")) }
            try fm.moveItem(at: tmp, to: sulCavo(q.lavoro))
        }
        salva()
    }
    /// Cosa disegnare, com'era quando il video e' entrato in coda.
    func lavoro(_ v: VideoInCoda) -> LavoroAtti? { (try? Data(contentsOf: cartella(v).appendingPathComponent("lavoro.json"))).flatMap { try? JSONDecoder().decode(LavoroAtti.self, from: $0) } }
    func ferma(_ id: String, ora: Date = Date()) { d.ferma(id, ora: ora); salva() }
    func togli(_ id: String) {
        guard let l = d.togli(id) else { return }
        butta(l)
        salva()
        scriviCompiti(nil)
    }

    func correzioni(_ v: VideoInCoda) -> Data? { try? Data(contentsOf: cartella(v).appendingPathComponent("correzioni.json")) }
    /// Il controllo immagini, fatto dal telefono: da qui in poi il Mac usa le stesse correzioni.
    func corretto(_ id: String, _ c: Data) {
        guard let v = d.video(id), !v.corretto else { return }
        try? c.write(to: cartella(v).appendingPathComponent("correzioni.json"), options: .atomic)
        if fm.fileExists(atPath: sulCavo(v.lavoro).path) { try? c.write(to: sulCavo(v.lavoro).appendingPathComponent("correzioni.json"), options: .atomic) }
        d.corretto(id)
        salva()
    }

    // MARK: un giro

    /// Tutto quello che si vede adesso dai file del Mac.
    func momento(ora: Date = Date(), macPuo: Bool, uguali: Bool?) -> Momento {
        var m = Momento(ora: ora)
        m.macPuo = macPuo
        m.uguali = uguali
        let eta = [cavo.deletingLastPathComponent().appendingPathComponent("mac.json"), cavo.appendingPathComponent("stato.json")]
            .compactMap { (try? fm.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date }.map { max(0, ora.timeIntervalSince($0)) }
        m.silenzio = eta.min() ?? .infinity
        guard let s = leggi(StatoAtti.self, cavo.appendingPathComponent("stato.json")), s.v == MacProtocollo.versione else { return m }
        let nomi = Dictionary(d.coda.map { ($0.lavoro, $0.id) }, uniquingKeysWith: { a, _ in a })
        m.letta = s.letta
        if let c = s.corso, let id = nomi[c.id] { m.corso = Momento.Corso(atto: SceltaAtto(id: id, n: c.n), progresso: min(1, max(0, c.progresso.isFinite ? c.progresso : 0)), manca: c.manca.flatMap { $0 >= 0 && $0 < Direttore.assurdo ? $0 : nil }) }
        m.pronti = (s.pronti ?? []).compactMap { x in nomi[x.id].map { SceltaAtto(id: $0, n: x.n) } }
        m.guasti = (s.guasti ?? []).compactMap { x in nomi[x.id].map { Momento.Guasto(atto: SceltaAtto(id: $0, n: x.n), rev: x.rev, perche: x.perche) } }
        return m
    }

    /// Prende gli atti arrivati, decide e riscrive l'elenco del Mac. Restituisce l'atto per il telefono, se ne aspetta uno.
    @discardableResult
    func giro(_ m: Momento) -> SceltaAtto? {
        importa(m)
        let mio = d.giro(m)
        salva()
        scriviCompiti(m)
        return mio
    }

    /// Un atto disegnato dal telefono, scritto in `provvisorio`.
    func disegnato(_ s: SceltaAtto, secondi: Double, ora: Date = Date()) throws {
        guard let v = d.video(s.id) else { return }
        let da = provvisorio(v, s.n), a = file(v, s.n)
        guard (taglia(da) ?? 0) > 0 else { throw CocoaError(.fileReadCorruptFile) }
        try? fm.removeItem(at: a)
        try fm.moveItem(at: da, to: a)
        if !d.fatto(s, da: .telefono, secondi: secondi, ora: ora) { try? fm.removeItem(at: a) }
        salva()
    }
    /// L'atto in mano al telefono non e' finito (fermato, app andata dietro, errore): torna libero.
    func lasciato(_ s: SceltaAtto, ora: Date = Date()) {
        if let v = d.video(s.id) { try? fm.removeItem(at: provvisorio(v, s.n)) }
        d.guasto(s, da: .telefono, ora: ora)
        salva()
    }
    /// Un atto risultato rovinato solo al momento di unirlo.
    func rifiuta(_ s: SceltaAtto, ora: Date = Date()) {
        guard let v = d.video(s.id), let a = v.atti.first(where: { $0.n == s.n }) else { return }
        try? fm.removeItem(at: file(v, s.n))
        if a.di == .mac { d.guasto(s, da: .mac, ora: ora) } else { d.riaperta { [self] v, a in (taglia(file(v, a.n)) ?? 0) > 0 } }
        salva()
    }
    /// Esito del confronto di un fotogramma (vedi `ProvaUguali.giudicaAtto`). Diverso: il file si butta e l'atto lo rifa' il telefono.
    func confrontato(_ s: SceltaAtto, _ e: ProvaUguali.Esito, ora: Date = Date()) {
        guard let v = d.video(s.id) else { return }
        diario(String(format: "Atto %d del Mac: %@ (%.2f su 255, %.1f%% dei riquadri)", s.n + 1, e.ok ? "va bene" : "diverso, lo rifa' il telefono", e.media, e.riquadri * 100))
        d.confrontato(s, uguale: e.ok, ora: ora)
        if !e.ok { try? fm.removeItem(at: file(v, s.n)) }
        salva()
    }
    func misuraMac(_ ms: Double?) { d.misuraMac(ms) }

    private func importa(_ m: Momento) {
        for v in d.coda where !v.soloTelefono {
            let base = sulCavo(v.lavoro)
            if !v.corretto, let c = try? Data(contentsOf: base.appendingPathComponent("correzioni.json")), (try? JSONSerialization.jsonObject(with: c)) is [String: Any] { corretto(v.id, c) }
            let fatti = base.appendingPathComponent("fatti", isDirectory: true)
            for n in ((try? fm.contentsOfDirectory(atPath: fatti.path)) ?? []).sorted() {
                guard let k = Int(n), Self.numero(k) == n else { continue }
                if v.atti.first(where: { $0.n == k })?.stato == .fatto { togliDalCavo(fatti.appendingPathComponent(n)); continue }     // un doppione non tocca quello buono
                let s = SceltaAtto(id: v.id, n: k), dir = fatti.appendingPathComponent(n, isDirectory: true)
                if let e = controlla(dir, v, k) {
                    if d.fatto(s, da: .mac, secondi: e.secondi, ora: m.ora, uguali: m.uguali) {
                        let a = file(v, k)
                        try? fm.removeItem(at: a)
                        if (try? fm.moveItem(at: dir.appendingPathComponent("atto.mp4"), to: a)) == nil { rifiuta(s, ora: m.ora) }
                    }
                } else {
                    diario("Mac: l'atto \(k + 1) di \(v.titolo) e' arrivato rovinato, si rifa'")
                    d.guasto(s, da: .mac, ora: m.ora)
                }
                togliDalCavo(dir)
            }
        }
    }
    /// Versione, identita', misure e impronta: niente si usa prima di qui.
    private func controlla(_ dir: URL, _ v: VideoInCoda, _ n: Int) -> EsitoAtto? {
        let f = dir.appendingPathComponent("atto.mp4")
        guard let a = v.atti.first(where: { $0.n == n }), let e = leggi(EsitoAtto.self, dir.appendingPathComponent("esito.json")), e.v == MacProtocollo.versione,
              e.id == v.lavoro, e.n == n, e.quadri == a.quadri, e.byte > 0, taglia(f) == e.byte, impronta(f) == e.sha256.lowercased() else { return nil }
        return e
    }

    /// L'elenco per il Mac, piu' quello che gli serve per dire nella sua finestra chi fa cosa.
    private func scriviCompiti(_ m: Momento?) {
        struct Riga: Encodable { var titolo: String; var frase: String; var fatti: Int; var atti: Int; var attivo: Bool }
        struct Compiti: Encodable { var v = MacProtocollo.versione; var rev: Int; var lista: [StatoAtti.Uno]; var telefono: String?; var coda: [Riga]? }
        var c = Compiti(rev: d.rev, lista: d.lista.compactMap { s in d.video(s.id).map { StatoAtti.Uno(id: $0.lavoro, n: s.n) } })
        if let m {
            c.telefono = m.davanti ? d.chiFaCosa(m).telefono : "in pausa: l'app non e' davanti"
            c.coda = d.coda.map { v in Riga(titolo: v.prova ? "Prova delle immagini" : v.titolo, frase: d.frase(v, m), fatti: v.atti.filter { $0.stato == .fatto }.count, atti: v.atti.count, attivo: !v.fermo && !v.finito) }
        }
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        guard let x = try? e.encode(c), x != ultimiCompiti else { return }
        if (try? x.write(to: cavo.appendingPathComponent("compiti.json"), options: .atomic)) != nil { ultimiCompiti = x }
    }
}
