import Foundation

/// Copertine e lingue di ogni video: si preparano insieme al video, finiscono in ordine nella cartella del canale
/// (Canali/<canale>/copertine/<video>/ e lingue/<video>/) e dopo il caricamento vanno su YouTube.
extension AppStore {
    /// Lavori dopo la pubblicazione gia' in corso: mai due insieme per lo stesso video.
    private static var inCorso: Set<UUID> = []
    private var quotaSottotitoli: Date? {
        get { UserDefaults.standard.object(forKey: "quotaSottotitoli") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "quotaSottotitoli") }
    }

    /// Cambia solo i campi di questo file sull'ultima versione salvata del video.
    func modifica(_ id: UUID, _ cambia: (inout VideoProject) -> Void) {
        guard var p = projects.first(where: { $0.id == id }) else { return }
        cambia(&p)
        update(p)
    }

    static func nomeCartella(_ p: VideoProject) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>#").union(.newlines).union(.controlCharacters)
        let t = TestoCopertina.pulisci(p.youtubeTitle.isEmpty ? p.topic : p.youtubeTitle).components(separatedBy: bad).joined(separator: " ")
        return "\(f.string(from: p.createdAt)) \(t.prefix(50).trimmingCharacters(in: .whitespaces)) (\(p.id.uuidString.prefix(4)))"
    }
    private func cartella(_ tipo: String, _ p: VideoProject, _ c: Channel) -> URL {
        ChannelFolder.folder(c, docs: docs).appendingPathComponent(tipo, isDirectory: true).appendingPathComponent(p.cartella ?? Self.nomeCartella(p), isDirectory: true)
    }

    // MARK: - Appena finito il video

    /// Da chiamare con l'AI fuori dalla memoria (dentro cediAl3D). Un problema qui non rovina il video: resta il fotogramma col titolo.
    /// `nelRendering`: la scritta in alto e' gia' di chi chiama. Se no (video arrivato dal Mac) puo' essere di un altro lavoro, e non si tocca.
    func dopoIlVideo(_ p: inout VideoProject, channel: Channel, nelRendering: Bool = false) async {
        let c = self.channel(channel.id) ?? channel
        let cartello = Cartello(self, mio: nelRendering ? busy : nil)
        defer { if !nelRendering { cartello.togli() } }
        if p.cartella == nil { p.cartella = Self.nomeCartella(p) }
        cartello.scrivi("Preparo le copertine")
        await faiCopertine(&p, c)
        if c.audioDoppiato == true { await doppia(&p, c, cartello) }
        scriviLingue(p, c)
    }

    private func faiCopertine(_ p: inout VideoProject, _ c: Channel) async {
        let id = p.id, ultimo = projects.filter { $0.channelId == c.id && $0.id != id && $0.copertina?.scelta != nil }.max { $0.createdAt < $1.createdAt }?.copertina?.scelta
        do {
            let fatto = p, dove = cartella("copertine", p, c)
            let k = try await LavoroGPU.rifai(.pagina, aspettaPrima: false) { try await CopertinaMaker.fai(fatto, lingua: c.language, cartella: dove, docs: docs, ultimo: ultimo) }
            p.copertina = k
            metti(&p)
            log("Copertinista", "\(k.proposte.count) copertine: " + k.proposte.map { "\($0.stile) \(Int($0.punti))/100" + ($0.difetti.isEmpty ? "" : " (\($0.difetti.joined(separator: ", ")))") }.joined(separator: " · ") + ", scelta \(k.scelta ?? "-")")
        } catch { log("Copertinista", "copertine non fatte, uso il fotogramma col titolo: \(error.localizedDescription)") }
    }

    /// La proposta scelta diventa la miniatura del video (verticale per gli Short).
    private func metti(_ p: inout VideoProject) {
        guard let k = p.copertina, let x = k.proposte.first(where: { $0.stile == k.scelta }) else { return }
        let da = docs.appendingPathComponent(p.format == .vertical ? x.verticale ?? x.file : x.file), a = videosDir.appendingPathComponent(p.id.uuidString + ".jpg")
        guard let d = try? Data(contentsOf: da), (try? d.write(to: a, options: .atomic)) != nil else { return }
        p.thumbnailFile = a.lastPathComponent
    }

    // MARK: - Dall'Editor

    func scegliCopertina(_ id: UUID, _ stile: String) {
        modifica(id) { $0.copertina?.scelta = stile; $0.copertina?.sceltaAMano = true; metti(&$0) }
    }

    /// Rifa' le tre proposte; con `testo` usa le parole scritte a mano.
    func rifaiCopertine(_ id: UUID, testo: String? = nil) async {
        guard busy == nil, var p = projects.first(where: { $0.id == id }), let c = channel(p.channelId) else { return }
        let cartello = Cartello(self)
        cartello.scrivi("Preparo le copertine")
        defer { cartello.togli() }
        let t = TestoCopertina.pulisci(testo ?? "")
        if !t.isEmpty {
            let f = TestoCopertina.frase(t, righe: p.shots.map(\.narration), titolo: p.youtubeTitle) ?? 0
            p.copertina = p.copertina ?? Copertina()
            p.copertina?.testi = [.init(parole: t, scena: max(0, f), aMano: true)]
        } else if testo != nil { p.copertina?.testi = [] }   // campo svuotato: si torna ai testi del copione
        p.cartella = p.cartella ?? Self.nomeCartella(p)
        await MLXEngine.shared.cediAl3D()
        await faiCopertine(&p, c)
        await MLXEngine.shared.fine3D()
        let fatta = p
        modifica(id) { $0.copertina = fatta.copertina; $0.cartella = fatta.cartella; $0.thumbnailFile = fatta.thumbnailFile }
    }

    /// Video fatti dal Mac o da versioni vecchie: le copertine si fanno appena l'app e' davanti.
    func copertineSeMancano(_ id: UUID) async {
        guard PrimoPiano.davanti || PrimoPiano.vivaDietro, var p = projects.first(where: { $0.id == id }), p.copertina?.proposte.isEmpty ?? true, let c = channel(p.channelId) else { return }
        await MLXEngine.shared.cediAl3D()
        await dopoIlVideo(&p, channel: c)
        await MLXEngine.shared.fine3D()
        let fatta = p
        modifica(id) { $0.copertina = fatta.copertina; $0.cartella = fatta.cartella; $0.thumbnailFile = fatta.thumbnailFile; $0.traduzioni = fatta.traduzioni }
    }

    /// Traduzioni che mancano o che non corrispondono piu' al testo. `rifai` = anche quelle non riuscite.
    func traduci(_ p: inout VideoProject, _ c: Channel, rifai: Bool = false) async {
        if rifai { p.traduzioni = (p.traduzioni ?? []).filter { $0.problemi.isEmpty } }
        guard !Traduttore.mancanti(p, c).isEmpty else { return }
        await team.traduttore(&p, channel: c)
        await MLXEngine.shared.unload()
    }
    func rifaiTraduzioni(_ id: UUID) async {
        guard busy == nil, var p = projects.first(where: { $0.id == id }), let c = channel(p.channelId) else { return }
        let cartello = Cartello(self)
        cartello.scrivi("Traduco titolo, descrizione e sottotitoli")
        defer { cartello.togli() }
        await traduci(&p, c, rifai: true)
        p.cartella = p.cartella ?? Self.nomeCartella(p)
        if c.audioDoppiato == true, p.videoFile != nil {
            await MLXEngine.shared.cediAl3D()
            await doppia(&p, c, cartello)
            await MLXEngine.shared.fine3D()
        }
        scriviLingue(p, c)
        let fatta = p
        modifica(id) { $0.traduzioni = fatta.traduzioni; $0.cartella = fatta.cartella }
    }

    // MARK: - Lingue nella cartella

    private func doppia(_ p: inout VideoProject, _ c: Channel, _ cartello: Cartello, soloMancanti: Bool = false) async {
        let dir = cartella("lingue", p, c)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for t in Traduttore.buone(p, c) where !Task.isCancelled {
            if soloMancanti, let a = t.audio, FileManager.default.fileExists(atPath: docs.appendingPathComponent(a).path) { continue }
            let nome = Traduttore.lingua(t.lingua)?.nome ?? t.lingua
            cartello.scrivi("Audio in \(nome.lowercased())")
            var q = narrationRequest(p, channel: c)
            q.lines = t.righe
            q.language = t.lingua
            if p.giro == true { q.effetti = cartellaGiro(p.id)?.leggi(CartellaGiro.Voce.self, "voce.json")?.effetti }
            if !VoiceEngine.isNatural(q.voiceId) { q.voiceId = "" }   // le voci di Apple parlano una lingua sola
            let u = dir.appendingPathComponent("audio-\(t.lingua).m4a")
            SchermoAcceso.tieni("doppiaggio")
            defer { SchermoAcceso.lascia("doppiaggio") }
            do {
                try await Doppiaggio.fai(q, durate: p.shots.map(\.duration), firma: p.audioSignature, to: u)
                if let i = p.traduzioni?.firstIndex(where: { $0.lingua == t.lingua }) { p.traduzioni?[i].audio = String(u.standardizedFileURL.path.dropFirst(docs.standardizedFileURL.path.count + 1)) }
                log("Doppiaggio", "\(nome): file pronto")
            } catch {
                try? FileManager.default.removeItem(at: u)
                log("Doppiaggio", "\(nome): niente audio, \(error.localizedDescription)")
            }
        }
    }

    /// Solo i file audio che mancano, per un video gia' pronto o gia' online (chiesto dalla chat).
    func preparaAudio(_ id: UUID) async {
        guard busy == nil, var p = projects.first(where: { $0.id == id }), let c = channel(p.channelId) else { return }
        let cartello = Cartello(self)
        cartello.scrivi("Preparo gli audio nelle altre lingue")
        defer { cartello.togli() }
        p.cartella = p.cartella ?? Self.nomeCartella(p)
        await MLXEngine.shared.cediAl3D()
        await doppia(&p, c, cartello, soloMancanti: true)
        await MLXEngine.shared.fine3D()
        scriviLingue(p, c)
        let fatta = p
        modifica(id) { $0.traduzioni = fatta.traduzioni; $0.cartella = fatta.cartella }
    }

    /// Sottotitoli e testi, sempre aggiornati all'ultima versione del copione.
    func scriviLingue(_ p: VideoProject, _ c: Channel) {
        guard p.shots.contains(where: { $0.duration > 0 }) else { return }
        let dir = cartella("lingue", p, c), buone = Traduttore.buone(p, c), base = String(c.language.prefix(2)).lowercased()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // via quelli di prima: una traduzione vecchia non deve restare accanto a quelle giuste
        let tenere = Set(buone.compactMap { $0.audio?.components(separatedBy: "/").last })
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] where !tenere.contains(f.lastPathComponent) { try? FileManager.default.removeItem(at: f) }
        func scrivi(_ s: String, _ nome: String) { try? s.write(to: dir.appendingPathComponent(nome), atomically: true, encoding: .utf8) }
        scrivi(Sottotitoli.srt(Sottotitoli.pezzi(p.shots, lingua: base)), "sottotitoli-\(base).srt")
        for t in buone {
            scrivi(Sottotitoli.srt(Sottotitoli.pezzi(p.shots, tradotte: t.righe, lingua: t.lingua)), "sottotitoli-\(t.lingua).srt")
            scrivi("\(t.titolo)\n\n\(Traduttore.descrizione(t, p))\n", "testi-\(t.lingua).txt")
        }
        guard !buone.isEmpty else { return }
        scrivi("""
        \(p.youtubeTitle)

        Titolo, descrizione e (se li hai accesi) sottotitoli li carica l'app da sola.
        \(tenere.isEmpty ? "" : """

        L'AUDIO NELLE ALTRE LINGUE si aggiunge a mano: YouTube non lo lascia fare alle app.
        1. Dal computer apri studio.youtube.com ed entra con il tuo canale.
        2. A sinistra tocca Lingue, poi scegli questo video.
        3. Tocca Aggiungi lingua e scegli la lingua del file (audio-en = inglese).
        4. Nella riga Doppiaggio tocca Aggiungi, scegli il file audio-... e pubblica.
        Se la voce Doppiaggio non c'e', il canale deve prima avere le "funzionalita' avanzate" (Impostazioni > Canale > Idoneita' alle funzionalita').
        L'audio e' lungo come il video: non tagliarlo.
        """)
        """, "LEGGIMI.txt")
    }

    // MARK: - YouTube

    /// Prima di caricare: copertine e traduzioni che mancano. Non blocca mai il caricamento.
    func primaDiCaricare(_ p: inout VideoProject, channel c: Channel, cartello: Cartello) async {
        let id = p.id
        if p.copertina?.proposte.isEmpty ?? true {
            await copertineSeMancano(id)
            if let x = projects.first(where: { $0.id == id }) { p.copertina = x.copertina; p.thumbnailFile = x.thumbnailFile; p.cartella = x.cartella; p.traduzioni = x.traduzioni }
        }
        if PrimoPiano.davanti || PrimoPiano.vivaDietro, !Traduttore.mancanti(p, c).isEmpty {
            cartello.scrivi("Traduco titolo, descrizione e sottotitoli")
            await traduci(&p, c)
            p.cartella = p.cartella ?? Self.nomeCartella(p)
            scriviLingue(p, c)
        }
    }

    /// Dopo il caricamento (e di nuovo a ogni aggiornamento delle statistiche, finche' resta qualcosa).
    func finisciPubblicazione(_ id: UUID) async {
        guard let p0 = projects.first(where: { $0.id == id }), let video = p0.youtubeVideoId, let c = channel(p0.channelId), c.isConnected,
              !(p0.daFinire ?? []).isEmpty, Self.inCorso.insert(id).inserted else { return }
        defer { Self.inCorso.remove(id) }
        // copertina o traduzioni nate dopo il tuo ok: non le hai viste, quindi si chiede prima di mandarle
        if p0.approvato != nil, !approvatoValido(p0) {
            let base = "sottotitoli:" + String(c.language.prefix(2)).lowercased(), nuove = p0.daFinire!.filter { $0 != base }
            if !nuove.isEmpty {
                let testi = altriTesti(p0)
                Gestione.shared.metti(ModificaPubblica(canale: c.id, titolo: "Completa \"\(p0.youtubeTitle)\"", cosa: .dopoOk(video: id, cose: nuove), righe: [
                    .init(nome: "Da mandare su YouTube", prima: "", dopo: nuove.map { $0 == "lingue" ? "titolo e descrizione nelle altre lingue" : $0.replacingOccurrences(of: ":", with: " in ") }.joined(separator: ", "))]
                    + testi.map { .init(nome: "Traduzione", prima: "", dopo: $0) }))
                modifica(id) { $0.daFinire?.removeAll(where: nuove.contains); if $0.daFinire?.isEmpty ?? true { $0.daFinire = nil } }
                log("Editore", "\"\(p0.youtubeTitle)\": copertina o traduzioni pronte dopo il tuo ok, le trovi in Oggi da confermare")
                guard projects.first(where: { $0.id == id })?.daFinire != nil else { return }
            }
        }
        modifica(id) { $0.tentativi = ($0.tentativi ?? 0) + 1 }
        if (p0.tentativi ?? 0) >= 12 {
            log("Editore", "\"\(p0.youtubeTitle)\": non sono riuscita a mandare \(p0.daFinire!.joined(separator: ", ")). Riprova dall'editor.")
            modifica(id) { $0.daFinire = nil; $0.tentativi = nil }
            return
        }
        for cosa in p0.daFinire ?? [] {
            if let q = quotaSottotitoli, q > Date() { return }
            guard let p = projects.first(where: { $0.id == id }), p.daFinire?.contains(cosa) == true else { continue }
            do {
                let token = try await GoogleAuth.shared.accessToken(for: c)
                guard try await manda(cosa, p, c, video: video, token: token) else { continue }   // non ancora: al prossimo giro
                tolta(cosa, id)
            } catch {
                switch YouTubeExtra.esito(error) {
                case .fatto:
                    if cosa.hasPrefix("sottotitoli:") { segnaSottotitoli(id, String(cosa.dropFirst(12))) }
                    tolta(cosa, id)
                case .riprova: log("Editore", "\(cosa): riprovo piu' tardi (\(error.localizedDescription))")
                case .quota: quotaSottotitoli = Self.nextQuotaReset(); log("Editore", "quota di YouTube finita per oggi: \(cosa) parte domani"); return
                case .permesso:
                    log("Editore", "\(cosa): manca il permesso di Google. In Canali > \(c.title) > Lingue ricollega l'account. Il video e' gia' online.")
                    tolta(cosa, id)
                case .rifiutato(let perche):
                    log("Editore", "\(cosa): YouTube non l'ha accettata\(cosa == "copertina" ? " (serve il canale verificato: youtube.com/verify)" : ""): \(perche)")
                    tolta(cosa, id)
                }
            }
        }
    }
    private func tolta(_ cosa: String, _ id: UUID) {
        modifica(id) { p in
            p.daFinire?.removeAll { $0 == cosa }
            if p.daFinire?.isEmpty ?? true { p.daFinire = nil; p.tentativi = nil }
        }
    }
    func finisciTutte() async { for p in projects where p.daFinire != nil && p.youtubeVideoId != nil { await finisciPubblicazione(p.id) } }

    /// true = fatto (o non serve piu'); false = da riprovare.
    private func manda(_ cosa: String, _ p: VideoProject, _ c: Channel, video: String, token: String) async throws -> Bool {
        let buone = Traduttore.buone(p, c), base = String(c.language.prefix(2)).lowercased()
        switch cosa {
        case "copertina":
            guard let t = p.thumbnailFile else { return true }
            if p.format == .vertical {
                // Short: la copertina vale solo a elaborazione finita (di solito pochi minuti)
                var stato = try await YouTubeExtra.elaborazione(video, token: token)
                for _ in 0..<20 where stato == "processing" {
                    try await Task.sleep(nanoseconds: 30_000_000_000)
                    stato = try await YouTubeExtra.elaborazione(video, token: token)
                }
                if stato == "processing" { return false }
                if stato != "succeeded" { log("Editore", "YouTube non ha elaborato il video (\(stato)): guardalo in YouTube Studio"); return true }
            }
            // l'attesa e' lunga: si manda la scelta di adesso, non quella di prima
            let ora = projects.first { $0.id == p.id }?.thumbnailFile ?? t
            try await YouTubeAPI.setThumbnail(videoId: video, file: videosDir.appendingPathComponent(ora), token: token)
            log("Editore", "copertina messa")
        case "lingue":
            guard !buone.isEmpty else { return true }
            let nuove = Dictionary(uniqueKeysWithValues: buone.map { ($0.lingua, (titolo: $0.titolo, descrizione: Traduttore.descrizione($0, p))) })
            try await YouTubeExtra.lingue(video, nuove, lingua: base, token: token)
            log("Editore", "titolo e descrizione in " + buone.map { Traduttore.lingua($0.lingua)?.nome.lowercased() ?? $0.lingua }.joined(separator: ", "))
        default:
            let l = cosa.replacingOccurrences(of: "sottotitoli:", with: ""), t = buone.first { $0.lingua == l }
            guard c.sottotitoliSuYouTube == true, l == base || t != nil else { return true }
            guard GoogleAuth.puoSottotitoli(c) else { throw YouTubeAPI.APIError.http(403, "insufficientPermissions") }   // senza sprecare quota
            try await YouTubeExtra.sottotitoli(video, srt: Sottotitoli.srt(Sottotitoli.pezzi(p.shots, tradotte: t?.righe, lingua: l)), lingua: l, nome: Traduttore.lingua(l)?.proprio ?? l, token: token)
            segnaSottotitoli(p.id, l)
            log("Editore", "sottotitoli in \(Traduttore.lingua(l)?.nome.lowercased() ?? l)")
        }
        return true
    }

    /// "Aggiorna su YouTube" dalla scheda Video, su un video gia' online.
    func aggiornaSuYouTube(_ id: UUID, soloCopertina: Bool) {
        guard let p = projects.first(where: { $0.id == id }), let c = channel(p.channelId) else { return }
        modifica(id) { if $0.approvato != nil { $0.approvato = impronta($0) }; $0.daFinire = soloCopertina ? Array(Set(($0.daFinire ?? []) + ["copertina"])).sorted() : YouTubeExtra.daFare(p, c).filter { $0 != "copertina" }; $0.tentativi = nil }
        Task { await finisciPubblicazione(id) }
    }

    /// Accende i sottotitoli su YouTube chiedendo a Google il permesso in piu'. Se la persona dice di no resta tutto com'era.
    func accendiSottotitoli(_ id: UUID) async {
        guard var c = channel(id) else { return }
        do {
            if c.isConnected && !GoogleAuth.puoSottotitoli(c) {
                let t = try await GoogleAuth.shared.signIn(inPiu: [YouTubeExtra.permessoSottotitoli] + GoogleAuth.facoltativi([c]))
                guard t.ha(YouTubeExtra.permessoSottotitoli) else { throw GoogleAuth.AuthError.failed("il permesso per i sottotitoli non e' stato spuntato: il resto continua a funzionare") }
                let info = try await YouTubeAPI.myChannel(token: t.accessToken)
                guard info.id == c.youtubeChannelId else { throw GoogleAuth.AuthError.failed("hai scelto il canale \"\(info.title)\", serve \"\(c.title)\"") }
                guard Keychain.save(t, for: c.id) else { throw GoogleAuth.AuthError.failed("impossibile salvare l'accesso sul telefono") }
                log("Account", "\(c.title): permesso per i sottotitoli attivo")
            }
            c = channel(id) ?? c
            c.sottotitoliSuYouTube = true
            update(c)
        } catch { avvisa(error.localizedDescription) }
    }
}
