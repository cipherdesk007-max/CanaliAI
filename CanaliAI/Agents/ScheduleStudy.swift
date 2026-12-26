import Foundation

/// STUDIO DEGLI ORARI: quando pubblicare per avere piu' visualizzazioni.
/// Parte da fasce sensate per l'Italia (pausa pranzo e sera; i video lunghi meglio la sera) e poi impara
/// dai video del canale: media delle visualizzazioni per ora di uscita, pesata con le fasce di partenza
/// finche' i dati sono pochi. I canali non escono mai tutti insieme (almeno 40 minuti di distanza).
enum ScheduleStudy {
    static let shortPrior: [Int: Double] = [12: 1.0, 13: 0.95, 18: 0.9, 19: 0.95, 20: 1.0, 21: 0.95, 14: 0.8, 17: 0.8, 22: 0.75, 9: 0.6, 8: 0.55, 23: 0.5]
    static let longPrior: [Int: Double] = [18: 1.0, 19: 1.0, 20: 0.95, 17: 0.9, 21: 0.85, 14: 0.75, 15: 0.7, 16: 0.75, 12: 0.6, 10: 0.5]

    struct HourScore: Hashable { let hour: Int; let score: Double; let samples: Int }

    /// Classifica delle ore per un canale e un tipo di video (le migliori prima).
    static func ranking(_ projects: [VideoProject], long: Bool, calendar: Calendar = .current) -> [HourScore] {
        let prior = long ? longPrior : shortPrior
        let seen = projects.filter { $0.isLong == long && $0.status == .uploaded && $0.views != nil }
        let mean = seen.isEmpty ? 1.0 : max(1.0, Double(seen.compactMap(\.views).reduce(0, +)) / Double(seen.count))
        var byHour: [Int: [Double]] = [:]
        for p in seen {
            let h = calendar.component(.hour, from: p.publishAt ?? p.createdAt)
            byHour[h, default: []].append(Double(p.views ?? 0) / mean)   // 1.0 = nella media del canale
        }
        let k = 3.0  // "peso" delle fasce di partenza: servono ~3 video in un'ora per contare quanto loro
        return Set(prior.keys).union(byHour.keys).map { h in
            let v = byHour[h] ?? []
            let p = prior[h] ?? 0.4
            return HourScore(hour: h, score: (v.reduce(0, +) + p * k) / (Double(v.count) + k), samples: v.count)
        }.sorted { $0.score > $1.score || ($0.score == $1.score && $0.hour < $1.hour) }
    }

    /// La prossima uscita libera per questo canale: dal giorno dopo, nelle ore migliori, al massimo
    /// `perDay` video al giorno per canale (lo scegli tu) e lontano dalle altre uscite.
    static func nextSlot(channel: Channel, long: Bool, all: [VideoProject], now: Date = Date(), calendar: Calendar = .current) -> Date {
        let mine = all.filter { $0.channelId == channel.id }
        let orari = uscite(channel, ranking(mine, long: long, calendar: calendar))
        let taken = all.compactMap { $0.status == .uploaded || $0.status == .rendered || $0.status == .draft || $0.status == .uploading ? $0.publishAt : nil }
            .filter { $0 > now }
        let perDay = max(1, channel.videosPerDay)
        let offset = channel.id.uuidString.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 4 * 10   // ogni canale ha i suoi minuti (0, 10, 20, 30), sempre uguali
        // tanti video pronti e pochi al giorno: la fila puo' durare anni, mai ammucchiarli su domani
        let giorni = Dictionary(grouping: mine.compactMap(\.publishAt)) { calendar.startOfDay(for: $0) }
        for day in 1...3_650 {
            guard let d = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) else { continue }
            let today = giorni[calendar.startOfDay(for: d)] ?? []
            if today.count >= perDay { continue }
            for o in orari.minuti {
                // l'ora scelta da te resta quella; le altre hanno i minuti del canale
                let m = o.tua ? o.minuto : min(23 * 60 + 50, o.minuto + offset)
                guard let slot = calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: d) else { continue }
                if today.contains(where: { abs($0.timeIntervalSince(slot)) < orari.distanza }) { continue }   // stesso canale
                if !o.tua, taken.contains(where: { abs($0.timeIntervalSince(slot)) < min(40 * 60, orari.distanza) }) { continue }
                return slot
            }
        }
        return calendar.date(byAdding: .day, value: 1, to: now) ?? now
    }

    /// Le ore da provare, in ordine: prima quelle scelte da te, poi le migliori. Con piu' di 2 video al giorno le uscite si spargono
    /// fra le 8 e le 23, cosi' il numero che hai scelto ci sta davvero e non escono mai attaccati.
    static func uscite(_ c: Channel, _ classifica: [HourScore]) -> (minuti: [(minuto: Int, tua: Bool)], distanza: TimeInterval) {
        let n = max(1, c.videosPerDay), tue = (c.orariUscita ?? []).filter { (0..<1440).contains($0) }.map { (minuto: $0, tua: true) }
        if tue.count >= n { return (tue, 30 * 60) }
        guard n > 2 || !tue.isEmpty else { return (classifica.prefix(6).map { (minuto: $0.hour * 60, tua: false) }, 3 * 3600) }
        let passo = max(10, min(180, 14 * 60 / max(1, n)))
        let voto = Dictionary(classifica.map { ($0.hour, $0.score) }, uniquingKeysWith: { a, _ in a })
        let salto = tue.isEmpty ? passo : max(10, passo / 2)
        func punti(_ m: Int) -> Double { voto[m / 60] ?? 0.3 }
        let griglia = Array(stride(from: 8 * 60, to: 22 * 60 + 30, by: salto)).sorted { a, b in punti(a) == punti(b) ? a < b : punti(a) > punti(b) }
        let resto = griglia.map { (minuto: $0, tua: false) }
        return (tue + resto, Double(salto) * 60)
    }

    /// Testo per lo studio del canale e per la chat.
    static func report(_ mine: [VideoProject]) -> String {
        func line(_ long: Bool) -> String {
            let r = ranking(mine, long: long).prefix(4)
            return r.map { "\($0.hour):00" + ($0.samples > 0 ? " (\($0.samples) video)" : "") }.joined(separator: ", ")
        }
        return "Orari migliori Shorts: \(line(false))\nOrari migliori video lunghi: \(line(true))"
    }
}
