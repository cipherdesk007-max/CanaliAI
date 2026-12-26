import Foundation

/// Sceglie da solo l'aspetto di ogni video dall'argomento e dal canale, senza ripetere quello degli ultimi video.
/// Decidono le regole (Resources/Rules/looks.json), il modello puo' solo dare un suggerimento.
/// La stessa logica e' in tools/tests/lookpicker_ref.py: se cambi una, cambia l'altra.
enum LookPicker {
    struct LookRule: Decodable {
        let mood: String
        let variants: Int
        let family: [String]
        let stems: [String]
    }
    struct Weights: Decodable {
        let topic, script, channel, channelLook, hint, siblings, minimum: Double
        let maxHitsPerSource: Int
        let recent: [Double]
    }
    struct Rules: Decodable {
        let looks: [String: LookRule]
        let order, neutral: [String]
        let weights: Weights
        let sensitive, sensitiveForbidden, newsHealth, kids, kidsForbidden: [String]
        let moods: [String: [String]]
    }

    /// nil se il file manca (es. negli strumenti da riga di comando): in quel caso si alternano i look dal seme.
    static let rules: Rules? = {
        // con LiveContainer Bundle.main puo' non essere l'app: si prova anche il bundle del codice e la cartella dell'eseguibile
        var dirs = [Bundle.main.resourceURL, Bundle(for: Anchor.self).resourceURL, Bundle.main.executableURL?.deletingLastPathComponent()].compactMap { $0 }
        if let p = CommandLine.arguments.first { dirs.append(URL(fileURLWithPath: p).deletingLastPathComponent()) }
        for dir in dirs {
            for name in ["looks.json", "Rules/looks.json"] {
                if let d = try? Data(contentsOf: dir.appendingPathComponent(name)), let r = try? JSONDecoder().decode(Rules.self, from: d) { return r }
            }
        }
        return nil
    }()
    private final class Anchor {}

    struct Choice {
        var look: VideoLook
        var mood: VideoMood
        var reasons: [String]
    }

    /// Quante radici compaiono nel testo ('$' in fondo = parola esatta, con spazi = frase).
    static func hits(_ stems: [String], _ text: String) -> Int {
        let t = ScriptParser.fold(text).split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).map(String.init)
        let phrase = " " + t.joined(separator: " ") + " "
        return stems.filter { s in
            let exact = s.hasSuffix("$")
            let b = exact ? String(s.dropLast()) : s
            if b.contains(" ") { return phrase.contains(" " + b) }
            return t.contains { exact ? $0 == b : $0.hasPrefix(b) }
        }.count
    }

    /// `recent`: look degli ultimi video del canale, dal piu' nuovo.
    static func pick(topic: String, title: String = "", firstLine: String = "", channel: Channel, hint: String? = nil, moodHint: String? = nil,
                     recent: [VideoLook] = [], seed: Int = 0) -> Choice {
        let script = title + " " + firstLine
        let brief = channel.brief ?? ""
        guard let R = rules else {
            let pool = VideoLook.allCases.filter { $0 != .neon && !recent.prefix(3).contains($0) }
            let look = channel.lookLocked == true ? (channel.look ?? .documentary) : pool[abs(seed) % pool.count]
            return Choice(look: look, mood: channel.defaultMood ?? .calm, reasons: ["regole non trovate: look a rotazione"])
        }
        let W = R.weights
        let sources: [(String, Double)] = [(topic, W.topic), (script, W.script), (channel.niche + " " + brief, W.channel)]
        func score(_ stems: [String]) -> Double {
            sources.reduce(0) { $0 + $1.1 * Double(min(W.maxHitsPerSource, hits(stems, $1.0))) }
        }
        let text = topic + " " + script
        let sensitive = hits(R.sensitive, text) > 0
        var why: [String] = []
        let look: VideoLook
        if let own = channel.look, channel.lookLocked == true {
            look = own
            why.append("look fisso del canale")
        } else {
            let all = R.order.compactMap { VideoLook(rawValue: $0) }
            let shift = abs(seed) % max(1, all.count)
            let order = Array(all[shift...]) + Array(all[..<shift])
            var raw: [VideoLook: Double] = [:]
            for l in order { raw[l] = score(R.looks[l.rawValue]?.stems ?? []) }
            var base = raw
            if let own = channel.look { base[own, default: 0] += W.channelLook; why.append("preferito del canale: \(own.rawValue)") }
            let top = base.values.max() ?? 0
            let neutral = top < W.minimum
            if neutral {
                why.append("argomento neutro")
                for n in R.neutral { if let l = VideoLook(rawValue: n) { base[l] = max(base[l] ?? 0, W.minimum) } }
            } else if let leader = order.first(where: { base[$0] == top }) {
                why.append("parole chiave: \(leader.rawValue)")
                for n in R.looks[leader.rawValue]?.family ?? [] {
                    if let l = VideoLook(rawValue: n) { base[l] = max(base[l] ?? 0, top * W.siblings) }
                }
            }
            let h = hint.flatMap { VideoLook.parse($0) }
            if let h, (raw[h] ?? 0) > 0 || h == channel.look || neutral { base[h, default: 0] += W.hint; why.append("suggerito: \(h.rawValue)") }
            for (penalty, l) in zip(W.recent, recent) { base[l, default: 0] -= penalty }
            // il neon solo se l'argomento lo chiede davvero, e mai due volte in quattro video
            if RuleBook.misure(channel.id).neonRaro && channel.look != .neon && ((raw[.neon] ?? 0) == 0 || recent.prefix(3).contains(.neon)) { base[.neon] = -1e9 }
            var blocked = Set<String>()
            if sensitive {
                blocked = Set(R.sensitiveForbidden)
                why.append("tema delicato")
                let serious: VideoLook = hits(R.newsHealth, text) > 0 ? .documentary : .cinematic
                base[serious, default: 0] += 8
            } else if hits(R.kids, text + " " + channel.niche + " " + brief) > 0 {
                blocked = Set(R.kidsForbidden)
                why.append("per bambini")
                base[.pastel, default: 0] += 4
            }
            if let allowed = channel.allowedLooks, !allowed.isEmpty {
                for l in all where !allowed.contains(l) { blocked.insert(l.rawValue) }
            }
            var candidates = order.filter { !blocked.contains($0.rawValue) }
            if candidates.isEmpty { candidates = order }
            func rank(_ l: VideoLook) -> Double { (base[l] ?? 0) + (l == channel.look ? 0.002 : 0) + (l == h ? 0.001 : 0) }
            var best = candidates.first ?? .documentary
            for l in candidates where rank(l) > rank(best) { best = l }
            look = best
        }
        // atmosfera: parole chiave + quella tipica del look
        let usual = channel.defaultMood ?? R.looks[look.rawValue].flatMap { VideoMood(rawValue: $0.mood) } ?? .calm
        let suggested = moodHint.flatMap { VideoMood(rawValue: ScriptParser.fold($0)) }
        var mood = usual, bestMood = -1.0
        for m in VideoMood.allCases {
            let s = score(R.moods[m.rawValue] ?? []) + (m == usual ? 2.001 : 0) + (m == suggested ? 1 : 0)
            if s > bestMood { mood = m; bestMood = s }
        }
        if sensitive && (mood == .energetic || mood == .warm) { mood = .calm }
        return Choice(look: look, mood: mood, reasons: why)
    }

    /// Colori/variante del look: mai la stessa combinazione dell'ultimo video con lo stesso look.
    static func variant(_ look: VideoLook, seed: Int, recent: [VideoProject] = []) -> Int {
        let n = look.variants
        let v = abs(seed) % n
        guard n > 1, let last = recent.first(where: { $0.look == look }) else { return v }
        return (last.lookVariant ?? 0) == v ? (v + 1) % n : v
    }

    /// Il tipo di gancio: quello suggerito se non e' appena stato usato, altrimenti a rotazione.
    static func hook(hint: String?, seed: Int, recent: [HookType]) -> HookType {
        let used = Array(recent.prefix(2))
        if let h = hint.flatMap({ HookType(rawValue: ScriptParser.fold($0)) }), !used.contains(h) { return h }
        let free = HookType.allCases.filter { !used.contains($0) }
        return free[abs(seed) % free.count]
    }
}
