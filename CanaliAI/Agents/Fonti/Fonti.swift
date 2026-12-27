import Foundation

/// FONTI DA TUTTO IL WEB: mette insieme enciclopedie, notizie, siti ufficiali, wiki di settore, ricerca e link dell'utente,
/// e ne ricava fatti con la loro provenienza. Senza internet usa le copie su disco e la Libreria. Se non basta lo dice: non inventa.
enum Fonti {
    struct Esito: Sendable {
        var fatti: [Grounding.Fact] = []
        var senzaRete = false
        var daMemoria = false
        /// Un sito ha chiesto di rallentare (429).
        var frenata = false
        var siti: [String] = []
        /// Tutti i fatti vengono da Wikipedia (e sorelle): non si e' trovato nessun altro sito buono. Va detto.
        var soloWikipedia: Bool { !fatti.isEmpty && fatti.allSatisfy { Fiducia.gruppo($0.da?.host ?? "wikipedia.org") == "wikipedia.org" } }
        /// Notizie trovate con GDELT: chiede di essere citato.
        var gdelt = false
        var scartate: [String] = []
    }
    /// Ultima ricerca, per spiegare all'utente cosa e' successo.
    actor Stato {
        static let shared = Stato()
        private(set) var ultimo = Esito()
        func metti(_ e: Esito) { ultimo = e }
    }

    /// Cosa si e' letto, in una riga (registro e scheda attivita').
    static func detto(_ e: Esito) -> String {
        if e.fatti.isEmpty { return "non ho trovato abbastanza fatti" }
        return (e.daMemoria ? "senza rete, uso i fatti in memoria: " : "letto su: ") + e.siti.prefix(8).joined(separator: ", ") + (e.soloWikipedia ? ". Attenzione: ho trovato solo su Wikipedia, nessun altro sito lo conferma" : "")
    }

    private struct Letto { var a: Articolo; var tipo: Provenienza.Tipo; var punti: Int }
    static let massimoPagine = 6

    static func cerca(tema: String, lingua: String, pagine: [Articolo] = [], rete: ReteFonti = .shared, libreria: Libreria = .shared, cassetto: Cassetto = .shared,
                      adesso: Date = Date(), secondi: Double = 75) async -> Esito {
        var e = Esito()
        let l = String(lingua.prefix(2)).lowercased(), attuale = Fiducia.eAttuale(tema, adesso: adesso)
        let fine = Date().addingTimeInterval(secondi)
        func tempo() -> Bool { Date() < fine && !Task.isCancelled }
        var letti: [Letto] = [], fatti: [Grounding.Fact] = [], n = 0

        func aggiungi(_ x: Letto, voce: Int? = nil) {
            let nuovi = Self.fatti(x.a, tipo: x.tipo, punti: x.punti, articolo: voce ?? n, tema: tema, adesso: adesso)
            guard !nuovi.isEmpty else { return }
            fatti += nuovi; n += 1; letti.append(x)
        }

        // 1. le pagine mandate dall'utente (o aperte nel browser) vengono prima di tutto
        for a in pagine.prefix(4) {
            let (t, trucco) = Fiducia.pulisci(a.testo)
            if trucco { e.scartate.append("\(a.sito): scritta per ingannare l'AI"); continue }
            var b = a; b.testo = t
            aggiungi(Letto(a: b, tipo: .utente, punti: max(Fiducia.minimo, Fiducia.punti(a.url.host ?? ""))))
        }

        // 2. enciclopedia, nella lingua del canale e in inglese
        var voci: [Grounding.Voce] = []
        for x in l == "en" ? ["en"] : [l, "en"] where tempo() {
            let v = await Grounding.read(tema, lang: x, rete: rete, numero: n)
            voci += v; n += v.count
            fatti += v.flatMap(\.fatti).filter { !Pertinenza.altroCapitolo($0.text, tema: tema) && !Fiducia.scaduta($0.text, adesso: adesso) }
            if !attuale && Grounding.pick(fatti, topic: tema).count >= Grounding.minFacts { break }
        }

        // 3. scheda Wikidata: sito ufficiale, Steam, wiki di settore, date precise
        var candidate: [Cercatori.Trovata] = [], ufficiali: Set<String> = []
        if let q = voci.lazy.compactMap(\.wikidata).first, tempo(), let u = Cercatori.wikidata(q), case .success(let r) = await rete.prendi(u, modo: .api, durata: 7 * 86_400),
           let s = Cercatori.leggiWikidata(r.dati, id: q), !s.nome.isEmpty {
            for x in s.date {
                let p = Provenienza(sito: "Wikidata", host: "www.wikidata.org", tipo: .dati, punti: 78, lingua: "it", libera: true)
                fatti.append(Grounding.Fact(title: s.nome, text: "La data di \(x.cosa) di \(s.nome) è il \(parlata(x.giorno)).", article: n, index: 1, url: "https://www.wikidata.org/wiki/\(q)", da: p, pertinente: true))
            }
            if !s.date.isEmpty { n += 1 }
            ufficiali = Set(s.ufficiali.compactMap { $0.host.map(Fiducia.dominio) })
            // il sito ufficiale del soggetto e' la fonte prima anche quando non c'e' niente di nuovo
            if !attuale { candidate += s.ufficiali.prefix(1).map { Cercatori.Trovata(url: $0, titolo: s.nome, ufficiale: true) } }
            if attuale {
                if let id = s.steam, let u = Cercatori.steam(id), case .success(let r) = await rete.prendi(u, modo: .api, durata: 6 * 3600) { candidate += Cercatori.leggiSteam(r.dati) }
                if let home = s.ufficiali.first, tempo(), let a = await leggi(home, modo: .pagina, rete: rete, cassetto: cassetto) {
                    // il sito ufficiale e, se lo dichiara, il suo feed di notizie
                    aggiungi(Letto(a: a, tipo: .ufficiale, punti: 95))
                    if let f = a.feed.first { candidate += await feed(f, rete: rete).map { var x = $0; x.ufficiale = true; return x } }
                }
            }
            // le wiki che chiudono l'API ai programmi lo dicono nel robots.txt: per questo `.pagina`
            if let f = s.fandom, tempo(), let u = Cercatori.fandomVoce(f.wiki, f.voce),
               case .success(let r) = await rete.prendi(u, modo: .pagina, durata: 3 * 86_400), let a = Cercatori.leggiFandomVoce(r.dati, wiki: f.wiki) {
                aggiungi(Letto(a: a, tipo: .wiki, punti: Fiducia.punti(a.url.host ?? "")))
            }
        }

        // 4. notizie recenti per gli argomenti attuali, ricerca sul web e fonti citate da Wikipedia per avere una seconda voce
        let parole = Grounding.keywords(tema)
        if attuale {
            for x in l == "en" ? ["en"] : [l, "en"] where tempo() {
                guard let u = Cercatori.gdelt(parole, lingua: x), case .success(let r) = await rete.prendi(u, modo: .api, durata: 3 * 3600) else { continue }
                let t = Cercatori.leggiGdelt(r.dati)
                if !t.isEmpty { e.gdelt = true }
                candidate += t
            }
            for f in Cercatori.feedUfficiali(tema) where tempo() {
                candidate += await feed(f, rete: rete).filter { ScriptParser.overlap($0.titolo, parole.joined(separator: " ")) && Pertinenza.numeroGiusto($0.titolo, tema: tema) }.prefix(3)
            }
        }
        if tempo() { candidate += await WebFinder.duck(tema, language: lingua, rete: rete).map { Cercatori.Trovata(url: $0.url, titolo: $0.title) } }
        // per un tema senza attualita' i motori spesso non danno niente e si finiva solo su Wikipedia: si aprono anche i siti che lei cita
        // (le istituzioni per prime, i forum mai), le notizie degli ultimi due anni e gli studi scientifici
        let citati = voci.flatMap(\.citate).filter { Fiducia.punti($0.host ?? "") >= (attuale ? 78 : Fiducia.minimo) && !Self.nonFonte($0) }
        candidate += citati.sorted { Fiducia.punti($0.host ?? "") > Fiducia.punti($1.host ?? "") }.prefix(attuale ? 6 : 10).map { Cercatori.Trovata(url: $0, titolo: "") }
        if !attuale {
            if tempo(), let u = Cercatori.gdelt(parole, lingua: l, tempo: "24m"), case .success(let r) = await rete.prendi(u, modo: .api, durata: 7 * 86_400) {
                let t = Cercatori.leggiGdelt(r.dati)
                if !t.isEmpty { e.gdelt = true }
                candidate += t
            }
            if tempo(), Set(candidate.compactMap { $0.url.host.map(Fiducia.gruppo) }).count < 4, let inglese = voci.last(where: { $0.fatti.first?.da?.lingua == "en" })?.fatti.first?.title,
               let u = Cercatori.scienza(Grounding.keywords(inglese)), case .success(let r) = await rete.prendi(u, modo: .api, durata: 7 * 86_400) { candidate += Cercatori.leggiScienza(r.dati) }
        }

        // 5. si leggono poche pagine, le piu' affidabili, ognuna di un sito diverso; se troppe non vanno bene si prova un secondo giro
        var scelte = scegli(candidate, ufficiali: ufficiali, attuale: attuale, adesso: adesso)[...], buone = 0
        for giri in 0..<2 where buone < 4 && !scelte.isEmpty && tempo() {
            let giro = scelte.prefix(massimoPagine)
            scelte = scelte.dropFirst(giro.count)
            var lette: [(Int, Letto?, String?)] = []
            await withTaskGroup(of: (Int, Letto?, String?).self) { g in
                for (i, t) in giro.enumerated() { g.addTask { await apri(t, i, ufficiali: ufficiali, tema: tema, rete: rete, cassetto: cassetto) } }
                for await x in g { lette.append(x) }
            }
            for (_, x, no) in lette.sorted(by: { $0.0 < $1.0 }) {
                if let x { aggiungi(x); buone += 1 } else if let no { e.scartate.append(no) }
            }
            // si risale alla fonte prima: istituzioni e siti ufficiali indicati dentro agli articoli appena letti
            let prime = lette.compactMap(\.1).flatMap { $0.a.rimandi ?? [] }.filter { u in !Self.nonFonte(u) && Fiducia.punti(u.host ?? "", ufficiale: ufficiali.contains(Fiducia.dominio(u.host ?? ""))) >= 78 && !letti.contains { Fiducia.gruppo($0.a.url.host ?? "") == Fiducia.gruppo(u.host ?? "") } }
            if giri == 0, tempo(), !prime.isEmpty {
                let p = scegli(prime.map { .init(url: $0, titolo: "") }, ufficiali: ufficiali, attuale: false, adesso: adesso).prefix(2)
                for (i, t) in p.enumerated() where tempo() { if let x = await apri(t, i, ufficiali: ufficiali, tema: tema, rete: rete, cassetto: cassetto).1 { aggiungi(x); buone += 1 } }
                scelte = scelte.filter { s in !p.contains { Fiducia.gruppo($0.url.host ?? "") == Fiducia.gruppo(s.url.host ?? "") } }[...]
            }
        }

        // quello che si e' studiato su questo argomento conta insieme al resto (Agents/Sapere.swift)
        for f in Libreria.fatti(libreria.trova(tema, massimo: 20, soloStudio: true, adesso: adesso)) where !fatti.contains(where: { $0.text == f.text }) {
            fatti.append(.init(title: f.title, text: f.text, article: n + f.article, index: f.index, url: f.url, da: f.da, pertinente: true))
        }
        // 6. conferme incrociate; se bastano i fatti nella lingua del canale gli altri servono solo a confermarli
        fatti = Fiducia.conferma(Array(fatti.prefix(1000)), tema: tema)
        let miei = fatti.filter { ($0.da?.lingua ?? l) == l }
        if Grounding.pick(miei, topic: tema).count >= 6 { fatti = miei }
        e.senzaRete = await rete.senzaRete
        e.frenata = await rete.frenata
        if Grounding.pick(fatti, topic: tema).count >= Grounding.minFacts {
            e.fatti = Array(fatti.prefix(700))
            if !e.senzaRete { libreria.ricorda(Grounding.pick(fatti, topic: tema) + fatti.filter { $0.pertinente && $0.da?.stato == .confermato && !($0.da?.conferme.isEmpty ?? true) }.prefix(14), tema: tema, adesso: adesso) }
            e.daMemoria = e.senzaRete
        } else {
            // 7. fatti gia' controllati in passato
            let m = libreria.cerca(tema, adesso: adesso)
            if Grounding.pick(fatti + m, topic: tema).count >= Grounding.minFacts { e.fatti = fatti + m; e.daMemoria = true }
        }
        for f in e.fatti { if let s = f.da?.sito, !e.siti.contains(s) { e.siti.append(s) } }
        await Stato.shared.metti(e)
        return e
    }

    /// Archivi di copie, cataloghi e negozi: non sono una fonte da leggere.
    private static func nonFonte(_ u: URL) -> Bool {
        let h = u.host ?? ""
        return ["archive.org", "web.archive.org", "archive.is", "archive.ph", "webcitation.org", "worldcat.org", "viaf.org", "doi.org", "google.com", "books.google.com", "amazon.com", "amazon.it", "d-nb.info", "id.loc.gov", "isni.org", "geohack.toolforge.org"].contains { h == $0 || h.hasSuffix("." + $0) }
            || (u.path.count <= 1 && u.query == nil)
    }

    /// Una pagina per sito, prima le piu' affidabili e recenti. Per i temi attuali niente pagine piu' vecchie di un anno.
    static func scegli(_ t: [Cercatori.Trovata], ufficiali: Set<String>, attuale: Bool, adesso: Date) -> [Cercatori.Trovata] {
        var visti: Set<String> = [], out: [Cercatori.Trovata] = []
        func voto(_ x: Cercatori.Trovata) -> Double {
            let h = x.url.host ?? ""
            let p = Double(Fiducia.punti(h, ufficiale: x.ufficiale || ufficiali.contains(Fiducia.dominio(h))))
            let giorni = x.data.map { max(0, adesso.timeIntervalSince($0) / 86_400) }
            return p - (attuale ? min(25, (giorni ?? 60) / 4) : 0)
        }
        for (_, x) in t.enumerated().sorted(by: { let a = voto($0.element), b = voto($1.element); return a != b ? a > b : $0.offset < $1.offset }) {
            guard out.count < massimoPagine * 2, ReteFonti.pubblico(x.url) != nil, let h = x.url.host, Fiducia.gruppo(h) != "wikipedia.org", !LinkReader.isYouTube(x.url),
                  Fiducia.punti(h, autore: true, data: true, ufficiale: x.ufficiale) >= Fiducia.minimo, !(attuale && (x.data.map { adesso.timeIntervalSince($0) > 365 * 86_400 } ?? false)),
                  !["pdf", "zip", "mp4", "jpg", "png", "mp3"].contains(x.url.pathExtension.lowercased()), visti.insert(Fiducia.gruppo(h)).inserted else { continue }
            out.append(x)
        }
        return out
    }

    private static func apri(_ t: Cercatori.Trovata, _ i: Int, ufficiali: Set<String>, tema: String, rete: ReteFonti, cassetto: Cassetto) async -> (Int, Letto?, String?) {
        let host = t.url.host ?? ""
        var a: Articolo
        if !t.testo.isEmpty { a = Articolo(url: t.url, titolo: t.titolo, testo: t.testo, sito: t.sito ?? Estrattore.nomeSito(nil, host: host), data: t.data) }
        else if let x = await leggi(t.url, modo: .pagina, rete: rete, cassetto: cassetto) { a = x } else { return (i, nil, nil) }
        if a.data == nil { a.data = t.data }
        if a.aPagamento || a.riservata { return (i, nil, "\(a.sito): riservata, non la uso") }
        let (testo, trucco) = Fiducia.pulisci(a.testo)
        if trucco { return (i, nil, "\(a.sito): scritta per ingannare l'AI") }
        a.testo = testo
        guard Pertinenza.pagina(a, tema: tema).si else { return (i, nil, nil) }
        let ufficiale = t.ufficiale || ufficiali.contains(Fiducia.dominio(a.url.host ?? host))
        let p = Fiducia.punti(a.url.host ?? host, autore: a.autore != nil, data: a.data != nil, ufficiale: ufficiale)
        return (i, p < Fiducia.minimo ? nil : Letto(a: a, tipo: ufficiale ? .ufficiale : .notizie, punti: p), nil)
    }

    /// Legge una pagina (su disco resta solo il testo estratto, mai se il sito non vuole). nil = bloccata, vietata o vuota.
    static func leggi(_ url: URL, modo: ReteFonti.Modo, rete: ReteFonti = .shared, cassetto: Cassetto = .shared) async -> Articolo? {
        guard let u = ReteFonti.pubblico(url) else { return nil }
        let chiave = "pagina:" + u.absoluteString
        if let v = cassetto.leggi(chiave), let a = try? JSONDecoder().decode(Articolo.self, from: v.dati) { return a }
        switch await rete.prendi(u, modo: modo, trovata: modo == .pagina) {
        case .failure(let m):
            guard m == .offline, let v = cassetto.leggi(chiave, scaduta: true) else { return nil }
            return try? JSONDecoder().decode(Articolo.self, from: v.dati)
        case .success(let r):
            guard r.tipo.isEmpty || r.tipo.contains("html") || r.tipo.contains("xml") || r.tipo.contains("text") else { return nil }
            let html = Estrattore.decodifica(r.dati, tipo: r.tipo), a = Estrattore.leggi(html, url: r.url)
            if a.aPagamento { return a }
            if Estrattore.bloccata(html, testo: a.testo) || a.testo.count < 200 { return nil }
            if !a.nonConservare, !r.tipo.contains("noarchive"), let d = try? JSONEncoder().encode(a) { cassetto.scrivi(chiave, d, tipo: "articolo", durata: 2 * 86_400) }
            return a
        }
    }
    private static func feed(_ u: URL, rete: ReteFonti) async -> [Cercatori.Trovata] {
        guard case .success(let r) = await rete.prendi(u, modo: .pagina, durata: 3 * 3600) else { return [] }
        return Cercatori.leggiFeed(Estrattore.decodifica(r.dati, tipo: r.tipo), base: r.url)
    }
    static func fatti(_ a: Articolo, tipo: Provenienza.Tipo, punti: Int, articolo: Int, tema: String, adesso: Date = Date()) -> [Grounding.Fact] {
        let titolo = Grounding.cleanTitle(a.titolo), sulTema = Pertinenza.pagina(a, tema: tema).titolo
        let lingua = a.lingua ?? ScriptParser.language(String(a.testo.prefix(1500)))
        let p = Provenienza(sito: a.sito, host: a.url.host ?? "", tipo: tipo, punti: punti, data: a.data, lingua: lingua, libera: tipo == .wiki || tipo == .enciclopedia)
        return Fiducia.frasi(a.testo, adesso: adesso).filter { !Pertinenza.altroCapitolo($0, tema: tema) }.prefix(120).enumerated().map { i, s in
            Grounding.Fact(title: titolo.isEmpty ? a.sito : String(titolo.prefix(80)), text: s, article: articolo, index: i, url: a.url.absoluteString, da: p, pertinente: sulTema || tipo == .utente)
        }
    }
    private static func parlata(_ g: String) -> String {
        let m = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"], p = g.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 && (1...12).contains(p[1]) ? "\(p[2]) \(m[p[1] - 1]) \(p[0])" : g
    }

    // MARK: - Per l'app

    static func pagina(_ p: LinkReader.Page) -> Articolo {
        Articolo(url: p.url, titolo: p.title, testo: p.text, sito: Estrattore.nomeSito(nil, host: p.url.host ?? ""), data: p.data)
    }
    /// Testo mandato dall'utente da mettere cosi' com'e' nelle domande al modello: ripulito, e solo se i fatti con la fonte non bastano.
    static func testoUtente(_ s: String, bastano: Bool) -> String { bastano ? "" : Fiducia.pulisci(s).testo }

    /// Perche' non si puo' fare il video, con una via d'uscita vera.
    static func perche(_ tema: String, esito: Esito, libreria: Libreria = .shared) -> String {
        let pronti = libreria.argomenti(escludi: [tema]).prefix(3).map { "\"\($0)\"" }.joined(separator: ", ")
        if esito.senzaRete {
            return "Senza internet non ho abbastanza fatti veri su \"\(tema)\". Non ho fatto il video: niente cose inventate. "
                + (pronti.isEmpty ? "" : "Di questi argomenti ho gia' i fatti in memoria: \(pronti). ") + "Oppure chiedimi una storia di fantasia: li' posso inventare."
        }
        if esito.frenata { return "I siti con le informazioni su \"\(tema)\" mi hanno chiesto di rallentare: riprova tra qualche minuto. Non ho fatto il video: niente cose inventate." }
        return "Non ho trovato abbastanza fatti su \"\(tema)\" (serve un argomento piu' preciso, oppure mandami tu un link). Non ho fatto il video: niente cose inventate."
            + (esito.scartate.isEmpty ? "" : " Pagine scartate: \(esito.scartate.prefix(3).joined(separator: "; ")).")
    }

    // MARK: - Fonti nella descrizione

    static let segno = "\n\nFonti:\n"

    /// Le fonti delle frasi del video, dalla piu' usata, al massimo 5.
    static func usate(_ frasi: [String], fatti: [Grounding.Fact], tema: String) -> [FonteVideo] {
        var n: [String: Int] = [:], f: [String: Grounding.Fact] = [:]
        let buoni = fatti.filter { !$0.url.isEmpty && !$0.url.hasPrefix("incollato:") }
        for r in frasi where !r.hasSuffix("?") && !Grounding.isInvite(r) {
            let d = Fiducia.dati(r, tema: tema)
            guard let m = buoni.map({ x -> (Grounding.Fact, Double) in
                let y = Fiducia.dati(x.text)
                return (x, Grounding.support(r, x.text) + Double(d.filter { Fiducia.coperto($0, da: y) }.count) * 0.5)
            }).max(by: { $0.1 < $1.1 }), m.1 >= Grounding.minSupport else { continue }
            n[m.0.url, default: 0] += 1; f[m.0.url] = m.0
        }
        return n.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5).compactMap { u, _ in
            f[u].map { FonteVideo(titolo: $0.title, sito: $0.da?.sito ?? "Wikipedia", url: u, data: $0.da?.data, licenza: $0.da?.sito == "Wikidata" ? "CC0" : $0.da?.libera ?? true ? "CC BY-SA" : nil) }
        }
    }
    /// Righe brevi in fondo alla descrizione. YouTube non accetta < e >.
    static func conFonti(_ descrizione: String, _ fonti: [FonteVideo], gdelt: Bool = false) -> String {
        guard !fonti.isEmpty else { return descrizione }
        func pulita(_ s: String) -> String { String(s.filter { !"<>\n\r".contains($0) }) }
        var righe = fonti.map { f in "- \(pulita(String(f.titolo.prefix(60)))) (\(pulita(f.sito))\(f.licenza.map { ", " + $0 } ?? "")): \(pulita(f.url.count <= 200 ? f.url : "https://" + (URL(string: f.url)?.host ?? "")))" }
        if gdelt { righe.append("- Ricerca notizie: GDELT Project, https://www.gdeltproject.org") }
        let base = senzaFonti(descrizione)
        return base + segno + righe.joined(separator: "\n")
    }
    /// Per l'addestramento: le fonti le aggiunge l'app, non le scrive l'agente.
    static func senzaFonti(_ d: String) -> String {
        guard let a = d.range(of: segno) else { return d }
        let coda = d[a.upperBound...], righe = coda.split(separator: "\n", omittingEmptySubsequences: false)
        return String(d[..<a.lowerBound]) + righe.drop { $0.hasPrefix("- ") }.map { "\n" + $0 }.joined()
    }
}
