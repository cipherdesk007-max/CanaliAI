import Foundation

/// Ogni canale ha la sua cartella in File > CanaliAI > Canali > <nome>:
/// memoria.md (cosa ha imparato), studio.md (orari, video migliori e peggiori, tendenze), calendario.md (i prossimi video).
/// I file li riscrive l'app; sono da leggere (anche dal PC via USB), la memoria vera resta nel database dell'app.
enum ChannelFolder {
    static func root(_ docs: URL) -> URL { docs.appendingPathComponent("Canali", isDirectory: true) }

    static func name(_ c: Channel) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines)
        let clean = c.title.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return clean.isEmpty ? c.id.uuidString : String(clean.prefix(60))
    }

    static func folder(_ c: Channel, docs: URL) -> URL { root(docs).appendingPathComponent(name(c), isDirectory: true) }

    static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "EEE d MMM 'alle' HH:mm"
        return f
    }()

    static func memory(_ c: Channel) -> String {
        var s = "# \(c.title) — memoria\n\n"
        s += "- Nicchia: \(c.niche)\n- Tono: \(c.tone)\n- Lingua: \(c.language)\n- Video: \(c.contentMix.label) · \(c.videosPerDay) al giorno\n"
        if let b = c.brief, !b.isEmpty { s += "\n## Cosa vuoi da questo canale\n\(b)\n" }
        s += "\n## Lezioni imparate (a ogni video gli agenti rileggono quelle che servono)\n"
        s += c.lessons.isEmpty ? "Ancora nessuna.\n" : c.lessons.map { "- \($0)\(MemoriaTesti.nota($0, c).map { " _(\($0))_" } ?? "")" }.joined(separator: "\n") + "\n"
        let tolte = c.quaderno?.tolte ?? []
        if !tolte.isEmpty { s += "\n## Messe da parte\n" + tolte.map { "- \($0.testo) — \($0.motivo)" }.joined(separator: "\n") + "\n" }
        return s
    }

    static func study(_ c: Channel, mine: [VideoProject], trending: [YouTubeAPI.TopVideo]) -> String {
        var s = "# \(c.title) — studio\n\n## Orari\n" + (ScheduleStudy.scelte(c).map { $0 + "\n" } ?? "") + ScheduleStudy.report(mine) + "\n"
        let ranked = mine.filter { $0.views != nil }.sorted { ($0.views ?? 0) > ($1.views ?? 0) }
        if !ranked.isEmpty {
            s += "\n## Video che vanno meglio\n" + ranked.prefix(5).map { "- \($0.youtubeTitle) — \($0.views ?? 0) visualizzazioni, \($0.likes ?? 0) like" }.joined(separator: "\n") + "\n"
            if ranked.count >= 4 {
                s += "\n## Video che vanno peggio\n" + ranked.suffix(3).map { "- \($0.youtubeTitle) — \($0.views ?? 0) visualizzazioni" }.joined(separator: "\n") + "\n"
            }
        } else {
            s += "\nAncora nessuna statistica: arrivano dopo i primi video pubblicati.\n"
        }
        if !trending.isEmpty {
            s += "\n## Video piu' visti del mese nella nicchia\n" + trending.prefix(8).map { "- \($0.title) (\($0.channel)) — \($0.views) visualizzazioni" }.joined(separator: "\n") + "\n"
        }
        return s
    }

    static func calendar(_ c: Channel, mine: [VideoProject], all: [VideoProject]) -> String {
        var s = "# \(c.title) — calendario\n\n"
        let scheduled = mine.filter { ($0.publishAt ?? .distantPast) > Date() }.sorted { $0.publishAt! < $1.publishAt! }
        if !scheduled.isEmpty {
            s += "## Gia' programmati su YouTube\n" + scheduled.map { "- \(dateFormat.string(from: $0.publishAt!)) — \($0.isLong ? "video lungo" : "Short"): \($0.youtubeTitle)" }.joined(separator: "\n") + "\n\n"
        }
        s += "## Prossimi argomenti\n"
        let plan = c.plan ?? []
        if plan.isEmpty { return s + "Vuoto: gli agenti scelgono l'argomento al momento (chiedi in chat \"fai il calendario\").\n" }
        var sim = all
        for item in plan {
            let long = item.hasPrefix(AppStore.longPrefix)
            let when = ScheduleStudy.nextSlot(channel: c, long: long, all: sim)
            var fake = VideoProject(channelId: c.id, topic: item)
            fake.kind = long ? .long : .short
            fake.publishAt = when
            sim.append(fake)
            s += "- \(dateFormat.string(from: when)) (circa) — \(long ? "video lungo: " + item.dropFirst(AppStore.longPrefix.count) : "Short: " + item)\n"
        }
        return s
    }

    /// Riscrive i tre file del canale (veloce: solo testo).
    static func write(_ c: Channel, mine: [VideoProject], all: [VideoProject], trending: [YouTubeAPI.TopVideo], docs: URL) {
        let dir = folder(c, docs: docs)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? memory(c).write(to: dir.appendingPathComponent("memoria.md"), atomically: true, encoding: .utf8)
        try? study(c, mine: mine, trending: trending).write(to: dir.appendingPathComponent("studio.md"), atomically: true, encoding: .utf8)
        try? calendar(c, mine: mine, all: all).write(to: dir.appendingPathComponent("calendario.md"), atomically: true, encoding: .utf8)
    }
}
