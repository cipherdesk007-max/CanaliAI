import Foundation

/// Quanto un video somiglia agli altri dello stesso canale. YouTube non paga i canali fatti "in serie" (contenuti non autentici:
/// modelli ripetuti, storie che cambiano solo in superficie): qui ce ne accorgiamo PRIMA di caricare.
/// Copioni: insiemi di tre parole di fila confrontati con l'indice di Jaccard (il metodo classico dei quasi-doppioni, lo stesso che
/// approssima MinHash; qui i testi sono pochi e si fa il conto esatto), piu' la parte di parole uguali nello stesso ordine,
/// che scopre lo stesso copione con cambiati solo nomi e numeri.
/// I numeri delle soglie li abbiamo scelti noi: YouTube non ne pubblica nessuno.
enum Originalita {
    enum Livello: Int, Comparable {
        case bene, attento, fermo
        static func < (a: Livello, b: Livello) -> Bool { a.rawValue < b.rawValue }
    }
    struct Avviso: Hashable { var livello: Livello; var testo: String }
    struct Giudizio: Equatable {
        var avvisi: [Avviso] = []
        var livello: Livello { avvisi.map(\.livello).max() ?? .bene }
        /// L'autopilota lo puo' caricare da solo?
        var daSolo: Bool { livello < .fermo }
        var testo: String { avvisi.sorted { $0.livello > $1.livello }.map(\.testo).joined(separator: " ") }
    }

    // soglie: (avviso, fermo)
    static let copione = (0.25, 0.45), ossatura = (0.62, 0.75), titolo = (0.60, 0.90), descrizione = (0.50, 0.85)
    /// Uscite nello stesso giorno sullo stesso canale: oltre 3 si avvisa e basta. Quanti farne lo decide l'utente (Channel.videosPerDay).
    static let ritmo = 3
    static let quanti = 60

    // MARK: testo

    static func parole(_ s: String) -> [String] {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT")).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    private static let vuote: Set<String> = Set("""
    a ad al alla allo ai agli alle anche che chi ci come con cosa così da dal dalla dei del della delle di e ed gli ha hai hanno i il in io la le lo ma mai
    ne nel nella non o per perché più quando quanto quello questa questo se sei si sono su sul sulla ti tu un una uno è
    the of to and is are for on it you your how why what this that with
    """.split { $0 == " " || $0 == "\n" }.flatMap { parole(String($0)) })

    static func jaccard<T: Hashable>(_ a: Set<T>, _ b: Set<T>) -> Double {
        a.isEmpty || b.isEmpty ? 0 : Double(a.intersection(b).count) / Double(a.union(b).count)
    }
    /// Terne di parole di fila: due testi scritti davvero da capo ne hanno pochissime in comune.
    static func terne(_ p: [String]) -> Set<String> {
        p.count < 3 ? Set(p) : Set((0...(p.count - 3)).map { p[$0..<($0 + 3)].joined(separator: " ") })
    }
    /// Parte di parole uguali nello stesso ordine (0...1).
    static func ordine(_ a: [String], _ b: [String]) -> Double {
        let a = Array(a.prefix(400)), b = Array(b.prefix(400))
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var riga = [Int](repeating: 0, count: b.count + 1)
        for x in a {
            var diagonale = 0
            for j in b.indices {
                let sopra = riga[j + 1]
                riga[j + 1] = x == b[j] ? diagonale + 1 : max(sopra, riga[j])
                diagonale = sopra
            }
        }
        return 2 * Double(riga[b.count]) / Double(a.count + b.count)
    }
    static func similiTitoli(_ a: String, _ b: String) -> Double {
        let x = parole(a), y = parole(b), cx = Set(x).subtracting(vuote), cy = Set(y).subtracting(vuote)
        if !x.isEmpty, x == y { return 1 }
        return jaccard(cx, cy)
    }
    /// Solo quello che ha scritto l'autore: senza capitoli, nota fissa, dichiarazione della voce, hashtag e indirizzi (possono ripetersi).
    static func descrizionePulita(_ p: VideoProject) -> [String] {
        // le fonti e le note fisse delle storie le aggiunge l'app: non sono una copia
        var t = Fonti.senzaFonti(Attribuzioni.togli(p.descriptionWithoutChapters)).components(separatedBy: "\n\n").filter { r in !Storie.noteFisse.contains { r.hasPrefix($0) } }.joined(separator: "\n\n")
        for x in ["Video creato con animazioni 3D generate e voce sintetica.", VoiceDisclosure.italian, VoiceDisclosure.english] { t = t.replacingOccurrences(of: x, with: "") }
        return parole(t.split { $0.isWhitespace }.filter { !$0.hasPrefix("#") && !$0.contains("://") }.joined(separator: " "))
    }
    private static func testo(_ p: VideoProject) -> [String] { parole(p.shots.map(\.narration).joined(separator: " ")) }

    // MARK: giudizio

    static func pubblicato(_ p: VideoProject) -> Bool { p.status == .uploaded || p.youtubeVideoId != nil }
    static func uscita(_ p: VideoProject) -> Date { p.publishAt ?? p.createdAt }

    /// Quello che puo' cambiare il giudizio, facile da confrontare: finche' resta uguale il conto (pesante) non si rifa'.
    struct Chiave: Equatable {
        var canale: UUID, titolo: String, descrizione: String, frasi: [String], scene: [ShotStyle], look: VideoLook?, variante: Int?, uscita: Date?, caricati: Int
        init(_ p: VideoProject, tutti: [VideoProject]) {
            canale = p.channelId; titolo = p.youtubeTitle; descrizione = p.description; frasi = p.shots.map(\.narration); scene = p.shots.map(\.style)
            look = p.look; variante = p.lookVariant; uscita = p.publishAt
            caricati = tutti.reduce(0) { $0 + ($1.channelId == p.channelId && pubblicato($1) ? 1 : 0) }
        }
    }

    /// `tutti`: i video dell'app; si confronta solo con quelli gia' caricati sullo stesso canale.
    static func valuta(_ p: VideoProject, tutti: [VideoProject], adesso: Date = Date(), scelti: Int = 1) -> Giudizio {
        let altri = Array(tutti.filter { $0.channelId == p.channelId && $0.id != p.id && pubblicato($0) }.sorted { uscita($0) > uscita($1) }.prefix(quanti))
        var g = Giudizio()
        func segna(_ v: Double, _ s: (Double, Double), _ che: String, con q: VideoProject) {
            guard v >= s.0 else { return }
            let l: Livello = v >= s.1 ? .fermo : .attento
            g.avvisi.append(Avviso(livello: l, testo: "\(che) \"\(q.youtubeTitle)\" (\(Int((min(1, v) * 100).rounded()))%)."))
        }
        func peggiore(_ f: (VideoProject) -> Double) -> (VideoProject, Double)? { altri.map { ($0, f($0)) }.max { $0.1 < $1.1 } }

        let mio = testo(p), mie = terne(mio), des = descrizionePulita(p), desTerne = terne(des)
        if mio.count >= 12 {
            if let (q, v) = peggiore({ jaccard(mie, terne(testo($0))) }), v >= copione.0 { segna(v, copione, "Il copione ripete quello di", con: q) }
            else if let (q, v) = peggiore({ let t = testo($0); return t.count >= 12 ? ordine(mio, t) : 0 }) { segna(v, ossatura, "Il copione ha la stessa ossatura, con cambiate poche parole, di", con: q) }
        }
        // i video di altri che hai fatto studiare (CapireVideo.swift): servono da spunto, le loro frasi non si ripetono
        if let (t, v) = VideoDiAltri.simile(mio), v >= copione.0 {
            g.avvisi.append(Avviso(livello: v >= copione.1 ? .fermo : .attento, testo: "Il copione ripete frasi del video di altri \"\(t)\" (\(Int((min(1, v) * 100).rounded()))%): riscrivile."))
        }
        if let (q, v) = peggiore({ similiTitoli(p.youtubeTitle, $0.youtubeTitle) }) { segna(v, titolo, "Il titolo e' quasi quello di", con: q) }
        if des.count >= 8, let (q, v) = peggiore({ jaccard(desTerne, terne(descrizionePulita($0))) }) { segna(v, descrizione, "La descrizione e' copiata da", con: q) }

        let ultimi = altri.prefix(5)
        if ultimi.count >= 3 {
            let inizio = parole(p.youtubeTitle).prefix(3)
            if inizio.count == 3, ultimi.filter({ parole($0.youtubeTitle).prefix(3) == inizio }).count >= 3 {
                g.avvisi.append(Avviso(livello: .attento, testo: "Gli ultimi titoli cominciano tutti con \"\(inizio.joined(separator: " "))\": cambia formula."))
            }
            // le scene sono poche per forza: conta la stessa sequenza con lo stesso aspetto, piu' volte di fila
            let scene = p.shots.map(\.style)
            if p.look != nil, ultimi.filter({ $0.look == p.look && $0.lookVariant == p.lookVariant && $0.shots.map(\.style) == scene }).count >= 2 {
                g.avvisi.append(Avviso(livello: .attento, testo: "Stesso aspetto e stessa sequenza di scene degli ultimi video: cambia aspetto nell'editor."))
            }
        }
        let quando = max(adesso, p.publishAt ?? adesso)
        let vicini = 1 + max(altri.filter { let d = quando.timeIntervalSince(uscita($0)); return d >= 0 && d < 86_400 }.count,
                             altri.filter { let d = uscita($0).timeIntervalSince(quando); return d >= 0 && d < 86_400 }.count)
        if vicini > max(ritmo, scelti) {
            g.avvisi.append(Avviso(livello: .attento, testo: "Sarebbero \(vicini) video in 24 ore su questo canale: YouTube potrebbe prenderli per spam."))
        }
        return g
    }

    /// Troppo simile a un video gia' uscito o pronto a uscire? Restituisce il perche'. Il ritmo non conta.
    static func doppione(_ p: VideoProject, tutti: [VideoProject]) -> String? {
        let g = valuta(p, tutti: tutti.map { var x = $0; if x.status == .rendered { x.status = .uploaded }; return x }, scelti: .max)
        return g.daSolo ? nil : g.testo
    }

    /// Lo stato di tutto il canale: gli ultimi 20 video caricati, ognuno contro quelli usciti prima.
    struct Simile: Identifiable { var id: UUID { video.id }; var video: VideoProject; var giudizio: Giudizio }
    static func canale(_ id: UUID, tutti: [VideoProject]) -> (controllati: Int, simili: [Simile]) {
        let miei = tutti.filter { $0.channelId == id && pubblicato($0) }.sorted { uscita($0) > uscita($1) }
        let ultimi = miei.prefix(20)
        return (ultimi.count, ultimi.enumerated().compactMap { i, p in
            let g = valuta(p, tutti: Array(miei.dropFirst(i + 1)), adesso: uscita(p))
            return g.livello == .bene ? nil : Simile(video: p, giudizio: g)
        })
    }
}
