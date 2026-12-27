import Foundation

/// "Pronto a pubblicare": cosa c'e' e cosa manca a un video, una riga per cosa. Guarda e basta: chi pubblica e' sempre Regia.decidi col tuo si'.
enum ProntoPubblicare {
    enum Cosa: String, CaseIterable { case video, copertina, titolo, descrizione, hashtag, lingua, categoria, etichettaAI, orario, fatti, canale }
    /// `guarda`: non blocca, ma la guarda una persona.
    enum Stato: Equatable { case pronto, manca, guarda }
    struct Voce: Identifiable, Equatable {
        var cosa: Cosa
        var stato: Stato
        var dice: String
        /// "Completa quello che manca" la sa sistemare da solo.
        var loFaccioIo = false
        var id: String { cosa.rawValue }
        var nome: String {
            switch cosa {
            case .video: "Video"
            case .copertina: "Copertina"
            case .titolo: "Titolo"
            case .descrizione: "Descrizione"
            case .hashtag: "Hashtag"
            case .lingua: "Lingua"
            case .categoria: "Categoria"
            case .etichettaAI: "Etichetta AI"
            case .orario: "Quando esce"
            case .fatti: "Fatti controllati"
            case .canale: "Canale collegato"
            }
        }
    }
    /// Quello che si legge fuori dal video: file sul telefono e regole dell'utente.
    struct Intorno {
        var fileVideo: Bool
        var fileCopertina: Bool
        /// nil = l'app non deve aggiungere hashtag (AppStore.hashtagVoluti).
        var hashtag: Int? = HashtagMigliori.massimo
        var adesso = Date()
    }

    static func controlla(_ p: VideoProject, canale c: Channel, _ x: Intorno) -> [Voce] {
        var out: [Voce] = []
        func metti(_ k: Cosa, _ s: Stato, _ d: String, io: Bool = false) { out.append(Voce(cosa: k, stato: s, dice: d, loFaccioIo: io && s != .pronto)) }
        let copione = p.shots.map(\.narration), scritto = !copione.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let finto = ScriptParser.isTemplateScript(copione), testo = ([p.topic] + copione).joined(separator: " ")

        let girato = (p.status == .rendered || p.status == .uploading || p.status == .uploaded) && x.fileVideo
        metti(.video, girato ? .pronto : .manca, girato ? "fatto, \(Int(p.totalDuration.rounded())) secondi" : !scritto || finto ? "manca il copione" : p.status == .rendering ? "lo sto facendo" : "da fare", io: scritto && !finto && p.status != .rendering)
        let copertina = p.thumbnailFile != nil && x.fileCopertina
        metti(.copertina, copertina ? .pronto : .manca, copertina ? "pronta" : girato ? "da fare" : "la faccio insieme al video", io: girato)

        let guaiTitolo = TestiYouTube.problemi(titolo: p.youtubeTitle, descrizione: "", tag: []), dubbiTitolo = scritto ? TestiYouTube.problemi(titolo: p.youtubeTitle, descrizione: "", tag: [], copione: testo) : []
        metti(.titolo, !guaiTitolo.isEmpty ? .manca : dubbiTitolo.isEmpty ? .pronto : .guarda, (guaiTitolo + dubbiTitolo).first ?? p.youtubeTitle, io: scritto && !guaiTitolo.isEmpty)

        let d = VoiceDisclosure.description(Attribuzioni.unisci(p.description, p.daCitare), language: c.language)
        let nuda = StudioTendenze.hashtag(in: p.descriptionWithoutChapters).reduce(Fonti.senzaFonti(Attribuzioni.togli(p.descriptionWithoutChapters))) { $0.replacingOccurrences(of: "#" + $1, with: "") }
        var guai = ScriptParser.content(nuda).count < 4 ? ["manca il testo della descrizione"] : []
        guai += TestiYouTube.problemi(titolo: "x", descrizione: d, tag: p.tags)
        let dubbi = DescrizioneStudiata.problemi(p)      // l'hai forse scritta tu cosi': si guarda, non si rifa' da sola
        // i capitoli hanno i minuti veri solo dopo la voce
        if girato, p.isLong, (p.chapters ?? []).count >= 3, !p.description.contains(VideoProject.chaptersMarker), RuleBook.withChapters(p).contains(VideoProject.chaptersMarker) { guai.append("mancano i capitoli") }
        metti(.descrizione, !guai.isEmpty ? .manca : dubbi.isEmpty ? .pronto : .guarda, (guai + dubbi).first ?? "a posto", io: scritto && !guai.isEmpty)

        let h = StudioTendenze.hashtag(in: p.descriptionWithoutChapters)
        if let n = x.hashtag, n > 0 {
            let minimo = min(n, HashtagMigliori.minimo)
            metti(.hashtag, h.count < minimo || h.count > n ? .manca : .pronto, h.isEmpty ? "da scegliere" : h.map { "#" + $0 }.joined(separator: " "), io: scritto)
        } else { metti(.hashtag, .pronto, h.isEmpty ? "nessuno, come vuoi tu" : h.map { "#" + $0 }.joined(separator: " ")) }

        let l = ScriptParser.language(copione.joined(separator: " ")), giusta = l == nil || l == String(c.language.prefix(2)).lowercased()
        metti(.lingua, giusta ? .pronto : .guarda, giusta ? c.language : "il canale e' in \(c.language), ma il testo sembra in un'altra lingua")
        metti(.categoria, .pronto, Famiglia.nomiCategorie[Famiglia.categoria(p, c)] ?? "Scienza e tecnologia")
        metti(.etichettaAI, .pronto, "la metto io: voce e immagini generate")

        if c.privacy != .public { metti(.orario, .pronto, "esce come \"\(c.privacy.label.lowercased())\"") }
        else if let q = p.publishAt, q > x.adesso.addingTimeInterval(20 * 60) { metti(.orario, .pronto, ChannelFolder.dateFormat.string(from: q)) }
        else { metti(.orario, .manca, p.publishAt == nil ? "scegli quando: senza orario esce subito" : "l'ora prevista e' passata", io: true) }

        let m = Pubblicazione.motivi(p).filter { $0 != .aMano }
        metti(.fatti, m.isEmpty ? .pronto : .guarda, m.first?.testo ?? "numeri e nomi ritrovati nelle fonti")
        metti(.canale, c.isConnected ? .pronto : .manca, c.isConnected ? c.title : "collegalo a YouTube in Canali")
        return out
    }
    /// Manca ancora qualcosa di necessario? Le cose da guardare non bloccano: decide l'utente.
    static func completo(_ v: [Voce]) -> Bool { !v.contains { $0.stato == .manca } }
    static func daFare(_ v: [Voce]) -> [Voce] { v.filter { $0.stato == .manca && $0.loFaccioIo } }
    /// Una frase sola, per un tasto o per la chat.
    static func riassunto(_ v: [Voce]) -> String {
        let mancano = v.filter { $0.stato == .manca }, guarda = v.filter { $0.stato == .guarda }
        if mancano.isEmpty { return guarda.isEmpty ? "E' tutto pronto." : "E' pronto. Prima guarda: " + guarda.map(\.dice).joined(separator: "; ") + "." }
        return "Manca ancora: " + mancano.map { $0.nome.lowercased() }.joined(separator: ", ") + "."
    }
}
