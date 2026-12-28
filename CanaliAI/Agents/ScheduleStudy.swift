import Foundation

/// STUDIO DEGLI ORARI: quando pubblicare per avere piu' visualizzazioni.
/// Parte da fasce sensate per l'Italia (pausa pranzo e sera; i video lunghi meglio la sera) e poi impara
/// dai video del canale: media delle visualizzazioni per ora di uscita, pesata con le fasce di partenza
/// finche' i dati sono pochi. I canali non escono mai tutti insieme (almeno 40 minuti di distanza).
enum ScheduleStudy {
    static let shortPrior: [Int: Double] = [12: 1.0, 13: 0.95, 18: 0.9, 19: 0.95, 20: 1.0, 21: 0.95, 14: 0.8, 17: 0.8, 22: 0.75, 9: 0.6, 8: 0.55, 23: 0.5]
    static let longPrior: [Int: Double] = [18: 1.0, 19: 1.0, 20: 0.95, 17: 0.9, 21: 0.85, 14: 0.75, 15: 0.7, 16: 0.75, 12: 0.6, 10: 0.5]

    /// Ore e giorni voluti dalle regole dell'utente (Agents/RegoleVive.swift). Una data chiesta per un video preciso vince sempre.
    struct Orari: Equatable {
        /// nil = tutte.
        var ore: Set<Int>? = nil
        /// Gli orari precisi ("12:30 e 17"), in minuti dalla mezzanotte; nil = solo una fascia, o niente.
        var minuti: [Int]? = nil
        var alGiorno: Int? = nil
        /// Come in Calendar: 1 = domenica.
        var giorniNo: Set<Int> = []
        var aSettimana: Int? = nil
        func giorno(_ d: Date, _ cal: Calendar) -> Bool { !giorniNo.contains(cal.component(.weekday, from: d)) }
        /// Le ore migliori fra quelle volute; una voluta fuori classifica va in fondo.
        func scegli(_ classifica: [Int]) -> [Int] {
            guard let ore else { return classifica }
            return classifica.filter(ore.contains) + ore.sorted().filter { !classifica.contains($0) }
        }
    }
    nonisolated(unsafe) static var voluti: (UUID) -> Orari = { _ in Orari() }

    /// Le ore in cui escono i video piu' visti della nicchia (Agents/Tendenze.swift), 0...1: spostano poco le fasce di partenza, i numeri del canale contano di piu'.
    static func segnaViste(_ canale: UUID, _ ore: [Int: Double]) { fila.lock(); viste[canale] = ore; fila.unlock() }
    private static func viste(_ canale: UUID) -> [Int: Double] { fila.lock(); defer { fila.unlock() }; return viste[canale] ?? [:] }
    nonisolated(unsafe) private static var viste: [UUID: [Int: Double]] = [:]
    private static let fila = NSLock()

    struct HourScore: Hashable { let hour: Int; let score: Double; let samples: Int }

    /// Classifica delle ore per un canale e un tipo di video (le migliori prima).
    static func ranking(_ projects: [VideoProject], long: Bool, calendar: Calendar = .current, viste: [Int: Double] = [:]) -> [HourScore] {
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
            let p = (prior[h] ?? 0.4) * (1 + 0.15 * (viste[h] ?? 0))
            return HourScore(hour: h, score: (v.reduce(0, +) + p * k) / (Double(v.count) + k), samples: v.count)
        }.sorted { $0.score > $1.score || ($0.score == $1.score && $0.hour < $1.hour) }
    }

    /// Gli orari scelti per il canale (minuti dalla mezzanotte), i migliori prima. Vuoto = decide lo studio.
    static func tue(_ minuti: [Int]?, _ classifica: [Int]) -> [Int] {
        let v = Set((minuti ?? []).filter { (0..<1440).contains($0) }).sorted()
        func posto(_ m: Int) -> Int { classifica.firstIndex(of: m / 60) ?? classifica.count }
        return v.sorted { posto($0) == posto($1) ? $0 < $1 : posto($0) < posto($1) }
    }
    /// Le ore dello studio, ristrette dalle regole.
    private static func studiate(_ c: Channel, long: Bool, all: [VideoProject], calendar: Calendar) -> [Int] {
        voluti(c.id).scegli(ranking(all.filter { $0.channelId == c.id }, long: long, calendar: calendar, viste: viste(c.id)).map(\.hour))
    }

    /// Gli orari di questo canale: quelli che ha scelto l'utente, se no quelli dello studio e delle regole. Tutti passano di qui.
    static func minuti(_ c: Channel, long: Bool, all: [VideoProject], calendar: Calendar = .current) -> [Int] {
        let s = studiate(c, long: long, all: all, calendar: calendar), t = tue((c.orariUscita ?? []).isEmpty ? voluti(c.id).minuti : c.orariUscita, s)
        return t.isEmpty ? s.map { $0 * 60 } : t
    }
    static func ore(_ c: Channel, long: Bool, all: [VideoProject], calendar: Calendar = .current) -> [Int] {
        minuti(c, long: long, all: all, calendar: calendar).map { $0 / 60 }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
    /// Per capire "venerdi' sera": prima le ore scelte, poi le altre (il giorno e il momento li ha detti lui).
    static func orePerParlare(_ c: Channel, long: Bool, all: [VideoProject]) -> [Int] {
        let o = ore(c, long: long, all: all)
        return o + ranking(all.filter { $0.channelId == c.id }, long: long).map(\.hour).filter { !o.contains($0) }
    }
    /// "Ore scelte da te: 7:00, 18:30"; nil = decide lo studio.
    static func scelte(_ c: Channel) -> String? {
        let v = tue(c.orariUscita, []).sorted()
        return v.isEmpty ? nil : "Ore scelte da te: " + v.map { String(format: "%d:%02d", $0 / 60, $0 % 60) }.joined(separator: ", ")
    }

    /// La prossima uscita libera per questo canale: dal giorno dopo, nelle ore scelte o nelle migliori, al massimo
    /// `perDay` video al giorno per canale (lo scegli tu), nei giorni voluti dalle regole e lontano dalle altre uscite.
    static func nextSlot(channel: Channel, long: Bool, all: [VideoProject], now: Date = Date(), calendar: Calendar = .current) -> Date {
        let mine = all.filter { $0.channelId == channel.id }
        let regole = voluti(channel.id), orari = uscite(channel, long: long, all: all, calendar: calendar)
        let taken = all.compactMap { $0.status == .uploaded || $0.status == .rendered || $0.status == .draft || $0.status == .uploading ? $0.publishAt : nil }
            .filter { $0 > now }
        let perDay = max(1, regole.alGiorno ?? channel.videosPerDay)
        let offset = channel.id.uuidString.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 4 * 10   // ogni canale ha i suoi minuti (0, 10, 20, 30), sempre uguali
        // tanti video pronti e pochi al giorno: la fila puo' durare anni, mai ammucchiarli su domani
        let date = mine.compactMap(\.publishAt) + (channel.usciteFissate ?? []).filter { $0 > now }, giorni = Dictionary(grouping: date) { calendar.startOfDay(for: $0) }
        let settimane = regole.aSettimana == nil ? [:] : Dictionary(grouping: date) { calendar.dateInterval(of: .weekOfYear, for: $0)?.start ?? $0 }
        for day in 1...3_650 {
            guard let d = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) else { continue }
            let today = giorni[calendar.startOfDay(for: d)] ?? []
            if today.count >= perDay || !regole.giorno(d, calendar) { continue }
            if let n = regole.aSettimana, (settimane[calendar.dateInterval(of: .weekOfYear, for: d)?.start ?? d] ?? []).count >= n { continue }
            for o in orari.minuti {
                // l'ora scelta da te resta quella; le altre hanno i minuti del canale
                let m = o.tua ? o.minuto : min(23 * 60 + 50, o.minuto + offset)
                guard let slot = calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: d) else { continue }
                if today.contains(where: { abs($0.timeIntervalSince(slot)) < orari.distanza }) { continue }   // stesso canale
                if !o.tua, taken.contains(where: { abs($0.timeIntervalSince(slot)) < min(40 * 60, orari.distanza) }) { continue }
                return slot
            }
        }
        // nessun posto libero: domani, ma sempre in un giorno e a un'ora voluti
        let m = orari.minuti.first?.minuto ?? 18 * 60
        return (1...8).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }.first { regole.giorno($0, calendar) }
            .flatMap { calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: $0) } ?? now.addingTimeInterval(86_400)
    }

    /// Gli orari da provare, in ordine: prima quelli scelti da te, poi i migliori. Con piu' di 2 video al giorno le uscite si spargono
    /// fra le 8 e le 23 (o nelle ore delle tue regole), cosi' il numero che hai scelto ci sta davvero e non escono mai attaccati.
    static func uscite(_ c: Channel, long: Bool, all: [VideoProject], calendar: Calendar = .current) -> (minuti: [(minuto: Int, tua: Bool)], distanza: TimeInterval) {
        let ore = studiate(c, long: long, all: all, calendar: calendar), v = voluti(c.id), n = max(1, v.alGiorno ?? c.videosPerDay)
        // le ore scelte nella pagina del canale, se no quelle precise di una regola
        let scelti = tue((c.orariUscita ?? []).isEmpty ? v.minuti : c.orariUscita, ore).map { (minuto: $0, tua: true) }
        // "12, 17 e 21" con due video al giorno: ben distribuite, non le due piu' vicine
        if (c.orariUscita ?? []).isEmpty, n > 1, scelti.count > n {
            let mie = scelti.map(\.minuto).sorted(), k = Set((0..<n).map { Int((Double($0 * (mie.count - 1)) / Double(n - 1)).rounded()) })
            return ((mie.indices.filter(k.contains) + mie.indices.filter { !k.contains($0) }).map { (minuto: mie[$0], tua: true) }, 30 * 60)
        }
        if scelti.count >= n { return (scelti, 30 * 60) }
        guard n > 2 || !scelti.isEmpty else { return (ore.prefix(6).map { (minuto: $0 * 60, tua: false) }, 3 * 3600) }
        let passo = max(10, min(180, 14 * 60 / max(1, n)))
        let salto = scelti.isEmpty ? passo : max(10, passo / 2)
        let solo = v.ore
        func posto(_ m: Int) -> Int { ore.firstIndex(of: m / 60) ?? ore.count }
        let griglia = (solo == nil ? Array(stride(from: 8 * 60, to: 22 * 60 + 30, by: salto)) : Array(stride(from: 0, to: 1440, by: salto)).filter { solo!.contains($0 / 60) })
            .sorted { a, b in posto(a) == posto(b) ? a < b : posto(a) < posto(b) }
        return (scelti + griglia.map { (minuto: $0, tua: false) }, Double(salto) * 60)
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
