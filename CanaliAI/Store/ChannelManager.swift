import Foundation

/// Gestione completa dei canali, quella che l'AI fa da sola (dalla chat o dall'autopilota):
/// descrizione e parole chiave (SEO), copertina, calendario editoriale con gli orari studiati,
/// e la cartella di ogni canale con memoria, studio e calendario.
@MainActor
extension AppStore {
    /// Tendenze gia' lette oggi (senza spendere quota).
    func cachedTrending(_ c: Channel) -> [YouTubeAPI.TopVideo] {
        struct Cache: Codable { let date: Date; let videos: [YouTubeAPI.TopVideo] }
        guard let d = UserDefaults.standard.data(forKey: "trending-\(c.id.uuidString)"),
              let cache = try? JSONDecoder().decode(Cache.self, from: d) else { return [] }
        return cache.videos
    }

    func writeChannelFolder(_ c: Channel) {
        ChannelFolder.write(c, mine: projects.filter { $0.channelId == c.id }, all: projects, trending: cachedTrending(c), docs: docs)
    }

    func writeAllChannelFolders() { for c in channels { writeChannelFolder(c) } }

    /// Brand: l'agente scrive descrizione + parole chiave, poi (se il canale e' collegato) prepara il cambio da confermare.
    func refreshBranding(_ channel: Channel) async -> String {
        let c = self.channel(channel.id) ?? channel
        let mine = projects.filter { $0.channelId == c.id }
        let best = mine.filter { $0.views != nil }.sorted { ($0.views ?? 0) > ($1.views ?? 0) }.map(\.youtubeTitle)
        let trend = c.isConnected ? await trending(for: c).map(\.title) : []
        guard let brand = await team.brand(channel: c, bestTitles: best.isEmpty ? mine.suffix(5).map(\.youtubeTitle) : best, trending: trend),
              !brand.description.isEmpty else {
            return "Non sono riuscita a scrivere la descrizione (serve il modello AI: Agenti > scarica il modello)."
        }
        let dir = ChannelFolder.folder(c, docs: docs)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? ("# Descrizione\n\n\(brand.description)\n\n# Parole chiave\n\n\(brand.keywords.joined(separator: ", "))\n")
            .write(to: dir.appendingPathComponent("brand.md"), atomically: true, encoding: .utf8)
        var text = "**Descrizione**\n\(brand.description)\n\n**Parole chiave**: \(brand.keywords.joined(separator: ", "))"
        guard c.isConnected else { return text + "\n\nIl canale non e' collegato a YouTube: la metto online appena lo colleghi (dimmi \"collega \(c.title)\")." }
        // si vede in pubblico: qui si prepara soltanto, va su YouTube col tuo si' (Gestione.applica)
        do {
            guard let m = try await preparaTesti(c, descrizione: brand.description, parole: brand.keywords) else { return text + "\n\nSul canale c'e' gia' questo: non cambio niente." }
            Gestione.shared.metti(m)
            text = "Ho preparato i nuovi testi di \(c.title). Non sono ancora online."
        } catch { text += "\n\nNon riesco a leggere il canale: \(error.localizedDescription)" }
        return text
    }

    /// Copertina 2560x1440 con i colori del canale: salvata nella cartella del canale e pronta da confermare.
    func applyBanner(_ channel: Channel, tagline: String? = nil) async -> (URL?, String) {
        let c = self.channel(channel.id) ?? channel
        let line = tagline ?? (c.contentMix == .shorts ? "Nuovi Shorts ogni giorno" : "Shorts e video spiegati, ogni settimana")
        guard let data = BannerMaker.make(title: c.title, tagline: line, palette: c.palette) else { return (nil, "Non riesco a disegnare la copertina.") }
        let dir = ChannelFolder.folder(c, docs: docs)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("copertina.jpg")
        do { try data.write(to: file) } catch { return (nil, "Non riesco a salvare la copertina: \(error.localizedDescription)") }
        guard c.isConnected else { return (file, "Ecco la copertina (in File > CanaliAI > Canali > \(ChannelFolder.name(c))). La metto su YouTube appena colleghi il canale.") }
        Gestione.shared.metti(ModificaPubblica(canale: c.id, titolo: "Copertina di \(c.title)", cosa: .copertina(file: String(file.path.dropFirst(docs.path.count + 1))),
            righe: [.init(nome: "Copertina", prima: "quella che c'e' adesso (se c'e' viene sostituita)", dopo: "l'immagine qui sopra, con scritto \"\(line)\"")]))
        return (file, "Ecco la copertina. Non e' ancora online.")
    }

    /// Calendario editoriale dei prossimi `days` giorni: lo Stratega sceglie gli argomenti (Shorts e lunghi secondo il mix),
    /// le date le decide lo studio degli orari. L'autopilota poi li fa in ordine.
    func makeCalendar(_ channel: Channel, days: Int = 7) async -> String {
        var c = self.channel(channel.id) ?? channel
        let total = max(1, min(21, c.videosPerDay * days))
        let longs: Int
        switch c.contentMix { case .shorts: longs = 0; case .long: longs = total; case .both: longs = max(1, total / 3) }
        let shorts = total - longs
        let mine = projects.filter { $0.channelId == c.id }
        let history = mine.map(\.topic) + (c.plan ?? [])
        let perf = mine.compactMap { p in p.views.map { (p.youtubeTitle, $0) } }
        var team = self.team
        team.memory = memory(for: c, projects: mine)
        if c.isConnected { team.memory.trending = await trending(for: c).map(\.title) }
        let s = shorts > 0 ? await team.strategist(channel: c, history: history, count: shorts, performance: perf, long: false) : []
        let l = longs > 0 ? await team.strategist(channel: c, history: history + s, count: longs, performance: perf, long: true) : []
        guard !(s.isEmpty && l.isEmpty) else { return "Lo Stratega non ha risposto (serve il modello AI: Agenti > scarica il modello)." }
        // stessa alternanza dell'autopilota: due Shorts, poi un lungo
        var plan: [String] = [], si = 0, li = 0
        while si < s.count || li < l.count {
            for _ in 0..<2 where si < s.count { plan.append(s[si]); si += 1 }
            if li < l.count { plan.append(Self.longPrefix + l[li]); li += 1 }
        }
        c = self.channel(c.id) ?? c
        Piano.allinea(&c, progetti: projects)
        Piano.rifai(&c, con: plan)                  // le tue idee restano; dove si decide insieme queste sono proposte
        if c.guidato { Piano.numera(&c) }
        update(c)
        writeChannelFolder(c)
        log("Stratega", "calendario di \(c.title): \(plan.count) video")
        if c.guidato { return testoProposte(c.id) }
        return ChannelFolder.calendar(c, mine: mine, all: projects)
            .replacingOccurrences(of: "# \(c.title) — calendario\n\n", with: "")
    }

    /// Nuovo canale descritto a parole ("canale di ricette veloci, Shorts, tono simpatico").
    func newChannel(title: String, brief: String) -> Channel {
        var c = Channel(title: title)
        c.brief = brief
        c.niche = String(brief.prefix(120))
        let l = brief.lowercased()
        if l.contains("lungh") && (l.contains("short") || l.contains("corti")) { c.mix = .both }
        else if l.contains("lungh") { c.mix = .long; c.format = .horizontal }
        update(c)
        writeChannelFolder(c)
        return c
    }
}
