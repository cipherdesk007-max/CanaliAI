import Foundation

/// Chi guarda le foto: sul telefono Vision (OcchioVision), nelle prove uno finto.
protocol OcchioImmagini: Sendable {
    /// Guarda, taglia e salva nel cassetto. nil = non va bene.
    func foto(_ dati: Data, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)?
    func filmato(_ u: URL, nome: String, soggetto: Soggetto, verticale: Bool, cassetto: CassettoImmagini) async -> (clip: ClipReale, voto: Double)?
}

/// Cerca, controlla e assegna le immagini vere alle scene. Se qualcosa manca (rete, licenza, foto buone) la scena resta in 3D: mai un errore.
struct ImmaginiVere {
    var rete = ReteImmagini()
    var cassetto = CassettoImmagini.standard
    var occhio: any OcchioImmagini
    var registro: @Sendable (String) -> Void = { _ in }
    /// Tempo massimo per cercare e scaricare.
    var pazienza: Double = 100

    static var accese: Bool { get { UserDefaults.standard.object(forKey: "immaginiVere") as? Bool ?? true } set { UserDefaults.standard.set(newValue, forKey: "immaginiVere") } }

    /// Scene che possono avere una foto: non i duelli, non le immagini dell'utente, non i grafici (in 3D si leggono meglio).
    static func adatta(_ s: Shot) -> Bool { s.duel == nil && s.media == nil && !["bars", "line", "compare", "percent"].contains(s.data?.type ?? "") && !s.isBlank }
    /// Quante immagini in una scena: una ogni due secondi circa, nei video lunghi una sola.
    static func quante(_ s: Shot, lungo: Bool) -> Int { lungo ? 1 : s.narration.split(separator: " ").count > 7 ? 2 : 1 }

    func prepara(_ progetto: VideoProject) async -> VideoProject {
        var p = progetto
        let posti = p.shots.indices.filter { Self.adatta(p.shots[$0]) }
        guard Self.accese, WebResearch.enabled, p.fiction != true, !posti.isEmpty else { return Self.senza(p) }
        // gia' scelte e ancora sul telefono: stesso video, stesse immagini
        if posti.contains(where: { p.shots[$0].reale != nil }), p.shots.allSatisfy({ $0.reale?.allSatisfy { $0.tutti.allSatisfy(cassetto.esiste) } ?? true }) { p.description = Attribuzioni.unisci(p.description, p.crediti ?? []); return p }
        p = Self.senza(p)
        let fine = Date().addingTimeInterval(p.isLong ? pazienza * 2.5 : pazienza), frasi = posti.map { p.shots[$0].narration + " " + p.shots[$0].title }
        let titoli = Soggetti.daChiedere(argomento: p.topic, titolo: p.youtubeTitle, frasi: frasi)
        guard let d = await risposta(Archivi.soggetti(titoli)) else { registro("niente rete per le immagini vere: il video resta in 3D"); return p }
        let voci = Archivi.leggiSoggetti(d), piano = Soggetti.piano(argomento: p.topic, titolo: p.youtubeTitle, frasi: frasi, voci: voci)
        guard piano.scene.contains(where: { $0 != nil }) else { registro("l'argomento non e' una cosa che si puo' fotografare: il video resta in 3D"); return p }

        let verticale = p.format == .vertical
        var trovate: [String: [Candidata]] = [:], usate: [String: Int] = [:], pronte: [String: (ClipReale, Double)] = [:], bocciate = Set<String>(), crediti: [CreditoImmagine] = [], diSerie: [String: Int] = [:], ultimaScena: [String: Int] = [:]
        for (n, i) in posti.enumerated() {
            guard let s = piano.scene[n], Date() < fine, !Task.isCancelled else { continue }
            if trovate[s.elemento] == nil {
                let servono = zip(posti, piano.scene).filter { $0.1?.elemento == s.elemento }.reduce(0) { $0 + Self.quante(p.shots[$1.0], lungo: p.isLong) }
                trovate[s.elemento] = await cerca(s, servono: servono, verticale: verticale)
                registro("\(s.nome): \(trovate[s.elemento]!.count) immagini libere trovate")
            }
            let lista = Archivi.ordina(trovate[s.elemento]!, s, verticale: verticale, scena: Soggetti.indizi(frasi[n], voci: voci, tranne: s)), voglio = Self.quante(p.shots[i], lungo: p.isLong)
            var scelte: [ClipReale] = []
            // apertura: se ne guardano alcune in piu' e si tiene la piu' bella
            if n == 0 { for c in lista.prefix(4) where Date() < fine { _ = await guarda(c, s, verticale, &pronte, &bocciate) } }
            let giro = n == 0 ? lista.sorted { (pronte[$0.credito.id]?.1 ?? -9) > (pronte[$1.credito.id]?.1 ?? -9) } : lista
            for passata in 0..<2 where scelte.count < voglio {   // la seconda volta si accetta una foto gia' vista, ma lontana
                for c in giro where scelte.count < voglio && Date() < fine {
                    let id = c.credito.id, volte = usate[id] ?? 0
                    if scelte.contains(where: { $0.credito == id }) || (passata == 0 ? volte > 0 : volte > 1 || n - (ultimaScena[id] ?? -9) < 3) { continue }
                    if passata == 0, diSerie[Archivi.serie(c)] ?? 0 >= 2 { continue }
                    if !crediti.contains(c.credito), !Attribuzioni.ciStanno(crediti + [c.credito]) { continue }   // le attribuzioni devono starci tutte
                    guard let clip = await guarda(c, s, verticale, &pronte, &bocciate) else { continue }
                    scelte.append(clip); usate[id] = volte + 1; ultimaScena[id] = n; diSerie[Archivi.serie(c), default: 0] += 1
                    if !crediti.contains(c.credito) { crediti.append(c.credito) }
                }
            }
            if !scelte.isEmpty { p.shots[i].reale = scelte }
        }
        let fatte = p.shots.filter { $0.reale != nil }.count
        registro(fatte == 0 ? "nessuna foto libera abbastanza buona: il video resta in 3D" : "immagini vere in \(fatte) scene su \(p.shots.count), \(crediti.count) attribuzioni nella descrizione")
        p.crediti = crediti.isEmpty ? nil : crediti
        p.description = Attribuzioni.unisci(p.description, crediti)
        cassetto.pulisci(tieni: Set(p.shots.flatMap { $0.reale ?? [] }.flatMap(\.tutti)))
        return p
    }

    static func senza(_ progetto: VideoProject) -> VideoProject {
        var p = progetto
        for i in p.shots.indices { p.shots[i].reale = nil }
        if p.crediti != nil { p.crediti = nil; p.description = Attribuzioni.togli(p.description) }
        return p
    }

    private func risposta(_ u: URL) async -> Data? {
        let nome = "r-\(CassettoImmagini.impronta(u.absoluteString)).json"
        if let d = cassetto.leggi(nome, entro: CassettoImmagini.durataRisposte) { return d }
        if let d = await rete.prendi(u) { cassetto.scrivi(nome, d); return d }
        return cassetto.leggi(nome)   // senza rete va bene anche una risposta vecchia
    }

    private func cerca(_ s: Soggetto, servono: Int, verticale: Bool) async -> [Candidata] {
        var c: [Candidata] = []
        func buone() -> Int { Archivi.ordina(c, s, verticale: verticale).count }
        if s.spazio {
            if let d = await risposta(Archivi.nasa(s, filmati: false)) { c += Archivi.leggiNASA(d) }
            if let d = await risposta(Archivi.nasa(s, filmati: true)) { c += Archivi.leggiNASA(d) }
        }
        if let d = await risposta(Archivi.commons(s, .ritrae)) { c += Archivi.leggiCommons(d, ritrae: true) }
        if buone() < servono * 2 + 3, let d = await risposta(Archivi.commons(s, .testo)) { c += Archivi.leggiCommons(d, ritrae: false) }
        if buone() < max(2, servono / 2), let d = await risposta(Archivi.openverse(s)) { c += Archivi.leggiOpenverse(d) }
        return c
    }

    private func guarda(_ c: Candidata, _ s: Soggetto, _ verticale: Bool, _ pronte: inout [String: (ClipReale, Double)], _ bocciate: inout Set<String>) async -> ClipReale? {
        let id = c.credito.id
        if let x = pronte[id] { return x.0 }
        if bocciate.contains(id) || bocciate.count > 24 { return nil }
        let nome = CassettoImmagini.impronta("\(id)|\(verticale)")
        // gia' guardata per un altro video
        if let d = cassetto.leggi("c-\(nome).json"), let x = try? JSONDecoder().decode(Scheda.self, from: d), x.clip.tutti.allSatisfy(cassetto.esiste) { pronte[id] = (x.clip, x.voto); return x.clip }
        var esito: (clip: ClipReale, voto: Double)?
        if c.filmato {
            if let d = await risposta(c.file), let u = Archivi.fileFilmato(d) { esito = await occhio.filmato(u, nome: nome, soggetto: s, verticale: verticale, cassetto: cassetto) }
        } else if let d = await rete.prendi(c.file) { esito = await occhio.foto(d, nome: nome, soggetto: s, verticale: verticale, cassetto: cassetto) }
        guard var e = esito else { bocciate.insert(id); return nil }
        e.clip.credito = id
        if let d = try? JSONEncoder().encode(Scheda(clip: e.clip, voto: e.voto, credito: c.credito, file: c.file)) { cassetto.scrivi("c-\(nome).json", d) }
        pronte[id] = (e.clip, e.voto + Double(c.premio))
        return e.clip
    }
    /// Scritta accanto a ogni foto: da dove viene, licenza e autore.
    struct Scheda: Codable { var clip: ClipReale; var voto: Double; var credito: CreditoImmagine; var file: URL }

    /// Peso massimo di tutte le immagini dentro alla pagina: oltre, le ultime scene restano in 3D.
    static let pesoMassimo = 26_000_000

    /// Mette le immagini nello spec come data URL (la pagina 3D non apre mai file o indirizzi).
    static func riempi(_ spec: inout SceneSpec, _ p: VideoProject, cassetto: CassettoImmagini = .standard) {
        var peso = 0
        func dati(_ f: String) -> String? {
            guard let d = cassetto.leggi(f), d.count > 100, d.count < 5_000_000, peso + d.count <= pesoMassimo else { return nil }
            peso += d.count
            return "data:image/jpeg;base64," + d.base64EncodedString()
        }
        for (i, s) in p.shots.enumerated() where i < spec.shots.count {
            let r = (s.reale ?? []).compactMap { c -> SpecReale? in
                if let f = c.fotogrammi { let x = f.compactMap(dati); return x.count == f.count && !x.isEmpty ? SpecReale(box: c.box, punto: c.punto, foto: x, fps: c.fps) : nil }
                return dati(c.file).map { SpecReale(src: $0, maschera: c.maschera.flatMap(dati), box: c.box, punto: c.punto) }
            }
            if !r.isEmpty { spec.shots[i].reale = r }
        }
    }
}
