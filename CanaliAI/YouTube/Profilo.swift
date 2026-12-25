import Foundation

/// Com'e' il canale adesso su YouTube (letto con l'API ufficiale, circa 5 unita' di quota).
struct DatiCanale: Codable, Hashable {
    struct Lista: Codable, Hashable, Identifiable { var id: String; var titolo: String; var descrizione = ""; var quanti = 0; var pubblica = true }
    struct Video: Codable, Hashable, Identifiable {
        var id: String; var titolo: String; var descrizione = ""; var tag: [String] = []; var categoria = "28"
        var lingua: String? = nil; var linguaAudio: String? = nil; var visibilita = "public"; var traduzioni: [String] = []
        var testi: TestiVideo { TestiVideo(titolo: titolo, descrizione: descrizione, tag: tag) }
    }
    var titolo = "", descrizione = "", parole = ""
    var lingua: String? = nil, paese: String? = nil, copertina: String? = nil
    var liste: [Lista] = [], video: [Video] = []
    var letto = Date()
}
struct TestiVideo: Codable, Hashable { var titolo: String; var descrizione: String; var tag: [String] }

/// Una modifica che si vede in pubblico: prima si mostra (prima/dopo), poi la conferma una persona, poi si applica. Una alla volta.
struct ModificaPubblica: Identifiable, Codable, Hashable {
    enum Cosa: Codable, Hashable {
        case testi(descrizione: String, parole: String)
        case copertina(file: String)                                             // percorso dentro Documents
        case video(id: String, nuovi: TestiVideo)
        case playlist(titolo: String, descrizione: String, video: [String])
        case inPlaylist(id: String, video: [String])
        case risposta(commento: String, testo: String)
        case dopoOk(video: UUID, cose: [String])                                 // copertina o lingue arrivate dopo il tuo ok: vedi finisciPubblicazione
    }
    struct Riga: Codable, Hashable { var nome: String; var prima: String; var dopo: String }
    var id = UUID()
    var canale: UUID
    var titolo: String
    var cosa: Cosa
    var righe: [Riga]
    var creata = Date()
    /// I testi che c'erano su YouTube quando si e' preparato il "prima": se non sono piu' quelli, la modifica non vale piu'.
    var primaVideo: TestiVideo? = nil
    var primaCanale: TestiCanale? = nil
    struct TestiCanale: Codable, Hashable { var descrizione: String; var parole: String }

    /// Il "prima" mostrato e' ancora quello vero?
    func valida(_ d: DatiCanale) -> Bool {
        switch cosa {
        case .testi: primaCanale == TestiCanale(descrizione: d.descrizione, parole: d.parole)
        case .video(let id, _): d.video.first { $0.id == id }.map { $0.testi == primaVideo } ?? true      // oltre gli ultimi 50: lo ricontrolla la conferma
        default: true
        }
    }

    /// Unita' di quota, letture di controllo comprese.
    var costo: Int {
        switch cosa {
        case .testi, .video: 51
        case .copertina, .risposta: 50
        case .dopoOk(_, let c): c.reduce(0) { $0 + ($1.hasPrefix("sottotitoli") ? 400 : 51) }
        case .playlist(_, _, let v): 50 + v.count * 50
        case .inPlaylist(_, let v): 1 + v.count * 50
        }
    }
    var testo: String {
        "**\(titolo)**\n" + righe.map { r in r.prima.isEmpty ? "\(r.nome): \(r.dopo)" : "\(r.nome)\n  prima: \(r.prima)\n  dopo: \(r.dopo)" }.joined(separator: "\n")
    }
}

/// Controllo del profilo e corpi delle richieste. Tutto qui e' senza rete, quindi provato.
enum Profilo {
    enum Rimedio: Hashable { case testi, copertina, playlist, video(String), lingue, studio }
    struct Voce: Identifiable, Hashable { var id: String; var nome: String; var ok: Bool; var dice: String; var rimedio: Rimedio? }

    static let minimoDescrizione = 100
    static func controlla(_ d: DatiCanale, copioni: [String: String] = [:]) -> [Voce] {
        var v: [Voce] = []
        let n = d.descrizione.count
        v.append(Voce(id: "descrizione", nome: "Descrizione", ok: n >= minimoDescrizione, dice: n == 0 ? "Manca." : n < minimoDescrizione ? "Corta: \(n) caratteri su 1.000." : "C'e' (\(n) caratteri).", rimedio: .testi))
        let k = parole(d.parole).count
        v.append(Voce(id: "parole", nome: "Parole chiave", ok: k >= 5, dice: k == 0 ? "Mancano." : "\(k).", rimedio: .testi))
        v.append(Voce(id: "copertina", nome: "Copertina del canale", ok: d.copertina != nil, dice: d.copertina == nil ? "Manca." : "C'e'.", rimedio: .copertina))
        let vuote = d.liste.filter { $0.quanti == 0 }.count
        if d.video.count >= 4 || !d.liste.isEmpty {
            v.append(Voce(id: "playlist", nome: "Playlist", ok: !d.liste.isEmpty && vuote == 0, dice: d.liste.isEmpty ? "Nessuna, con \(d.video.count) video." : "\(d.liste.count)" + (vuote > 0 ? ", \(vuote) vuote." : "."), rimedio: .playlist))
        }
        let storti = d.video.compactMap { x -> (DatiCanale.Video, String)? in testi(x, copione: copioni[x.id]).first.map { (x, $0) } }
        v.append(Voce(id: "video", nome: "Testi dei video", ok: storti.isEmpty, dice: d.video.isEmpty ? "Ancora nessun video." : storti.isEmpty ? "A posto negli ultimi \(d.video.count)." : "\(storti.count) da sistemare. \"\(storti[0].0.titolo)\": \(storti[0].1).", rimedio: storti.first.map { .video($0.0.id) }))
        let senza = d.video.filter { $0.lingua == nil }.count
        let tradotti = d.video.filter { $0.traduzioni.count > 1 }.count
        v.append(Voce(id: "lingue", nome: "Lingue", ok: d.lingua != nil && senza == 0, dice: (d.lingua == nil ? "La lingua del canale non e' impostata. " : "") + (senza > 0 ? "\(senza) video senza lingua. " : "") + "\(tradotti) video con titoli in altre lingue.", rimedio: d.lingua == nil ? .testi : .lingue))
        v.append(Voce(id: "studio", nome: "Foto profilo e nome", ok: true, dice: "L'API di YouTube non li fa cambiare: si fa da YouTube Studio.", rimedio: .studio))
        return v
    }
    static func testi(_ x: DatiCanale.Video, copione: String?) -> [String] {
        var p = TestiYouTube.problemi(titolo: x.titolo, descrizione: x.descrizione, tag: x.tag, copione: copione)
        if x.descrizione.trimmingCharacters(in: .whitespacesAndNewlines).count < 40 { p.append("descrizione mancante o troppo corta") }
        if x.tag.isEmpty { p.append("mancano i tag") }
        return p
    }
    /// `"buchi neri" spazio` -> ["buchi neri", "spazio"]
    static func parole(_ s: String) -> [String] {
        var out: [String] = [], w = "", dentro = false
        for c in s { if c == "\"" { dentro.toggle() } else if c == " " && !dentro { if !w.isEmpty { out.append(w); w = "" } } else { w.append(c) } }
        return w.isEmpty ? out : out + [w]
    }

    // MARK: playlist da proporre

    /// Gruppi veri: le serie del piano, Shorts e lunghi, i temi che tornano. Almeno 3 video, niente doppioni di playlist esistenti.
    static func gruppi(_ d: DatiCanale, miei: [VideoProject], piano: [IdeaPiano]) -> [(titolo: String, video: [String])] {
        let online = Set(d.video.filter { $0.visibilita == "public" }.map(\.id))
        let fatti = miei.filter { $0.youtubeVideoId.map { online.contains($0) } ?? false }
        var g: [(String, [String])] = []
        for (nome, idee) in Dictionary(grouping: piano.filter { $0.serie != nil && $0.video != nil }, by: { $0.serie! }).sorted(by: { $0.key < $1.key }) {
            g.append((nome, idee.sorted { ($0.puntata ?? 0) < ($1.puntata ?? 0) }.compactMap { i in fatti.first { $0.id == i.video }?.youtubeVideoId }))
        }
        var temi: [String: [String]] = [:]
        for v in d.video where online.contains(v.id) { for t in Set(v.tag.map { ScriptParser.fold($0) }) where t.count >= 4 && t != "shorts" { temi[t, default: []].append(v.id) } }
        for (t, v) in temi.sorted(by: { ($0.value.count, $1.key) > ($1.value.count, $0.key) }) where v.count >= 3 && v.count * 10 < max(1, online.count) * 9 {
            if !g.contains(where: { Set($0.1) == Set(v) }) { g.append((t.prefix(1).uppercased() + t.dropFirst(), v)) }
            if g.count >= 3 { break }
        }
        let lunghi = fatti.filter(\.isLong).compactMap(\.youtubeVideoId), corti = fatti.filter { !$0.isLong }.compactMap(\.youtubeVideoId)
        if lunghi.count >= 3 && corti.count >= 3 { g.append(("Video spiegati", lunghi)) }
        return g.filter { x in x.1.count >= 3 && !d.liste.contains { ScriptParser.similar($0.titolo, x.0) } }.map { ($0.0, Array($0.1.prefix(20))) }
    }

    // MARK: corpi delle richieste
    // Regola dell'API (channels.update, videos.update): quello che non rimandi viene cancellato. Quindi si rilegge tutto e si riscrive tutto.

    static func corpoCanale(_ item: [String: Any], id: String, descrizione: String, parole: String, lingua: String) -> [String: Any] {
        let c = (item["brandingSettings"] as? [String: Any])?["channel"] as? [String: Any] ?? [:]
        var n: [String: Any] = ["description": String(descrizione.prefix(1000)), "keywords": parole]
        for k in ["country", "trackingAnalyticsAccountId", "unsubscribedTrailer"] { if let x = c[k] { n[k] = x } }
        n["defaultLanguage"] = c["defaultLanguage"] as? String ?? lingua         // senza, YouTube metterebbe inglese
        return ["id": id, "brandingSettings": ["channel": n]]
    }
    /// Solo `snippet`: `status` non si tocca (ometterne un pezzo spegnerebbe incorporamento e statistiche).
    static func corpoVideo(_ item: [String: Any], id: String, nuovi: TestiVideo, lingua: String) -> [String: Any] {
        let s = item["snippet"] as? [String: Any] ?? [:]
        var n: [String: Any] = ["title": nuovi.titolo, "description": nuovi.descrizione, "tags": nuovi.tag, "categoryId": s["categoryId"] as? String ?? "28"]
        n["defaultLanguage"] = s["defaultLanguage"] as? String ?? lingua
        n["defaultAudioLanguage"] = s["defaultAudioLanguage"] as? String ?? lingua     // senza, tornerebbe "en-US"
        return ["id": id, "snippet": n]
    }
    static func video(_ item: [String: Any]) -> DatiCanale.Video? {
        guard let id = item["id"] as? String, let s = item["snippet"] as? [String: Any] else { return nil }
        return DatiCanale.Video(id: id, titolo: s["title"] as? String ?? "", descrizione: s["description"] as? String ?? "", tag: s["tags"] as? [String] ?? [],
                                categoria: s["categoryId"] as? String ?? "28", lingua: s["defaultLanguage"] as? String, linguaAudio: s["defaultAudioLanguage"] as? String,
                                visibilita: (item["status"] as? [String: Any])?["privacyStatus"] as? String ?? "public", traduzioni: Array((item["localizations"] as? [String: Any] ?? [:]).keys).sorted())
    }
    static func canale(_ item: [String: Any]) -> DatiCanale {
        let b = item["brandingSettings"] as? [String: Any] ?? [:], c = b["channel"] as? [String: Any] ?? [:], s = item["snippet"] as? [String: Any] ?? [:]
        return DatiCanale(titolo: s["title"] as? String ?? "", descrizione: c["description"] as? String ?? s["description"] as? String ?? "", parole: c["keywords"] as? String ?? "",
                          lingua: c["defaultLanguage"] as? String ?? s["defaultLanguage"] as? String, paese: c["country"] as? String, copertina: (b["image"] as? [String: Any])?["bannerExternalUrl"] as? String)
    }

    /// Le differenze da mostrare. [] = non cambia niente, quindi non si chiama YouTube.
    static func differenze(_ a: TestiVideo, _ b: TestiVideo) -> [ModificaPubblica.Riga] {
        [("Titolo", a.titolo, b.titolo), ("Descrizione", a.descrizione, b.descrizione), ("Tag", a.tag.joined(separator: ", "), b.tag.joined(separator: ", "))]
            .filter { $0.1 != $0.2 }.map { ModificaPubblica.Riga(nome: $0.0, prima: $0.1.isEmpty ? "(vuoto)" : $0.1, dopo: $0.2.isEmpty ? "(vuoto)" : $0.2) }
    }
}
