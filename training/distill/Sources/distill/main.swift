import Foundation

// distill: crea il dataset per specializzare il modello piccolo dell'iPhone.
//
//  Modalita' "insegnante" (consigliata): un modello grande sul Mac (colibri, Ollama, LM Studio) fa il lavoro
//  degli agenti; si tengono solo i video che il Critico giudica >= 8/10 e che passano il QA.
//     swift run -c release distill --server http://localhost:8000/v1 --model qwen3.6 \
//         --channels ../channels.json --per-channel 40 --out ../data
//
//  Modalita' "esempi a mano": trasforma seed_examples.json in esempi con i prompt esatti dell'app.
//     swift run -c release distill --seed ../seed_examples.json --out ../data

struct Options {
    var server = "", model = "", key = "", channels = "", seed = "", out = "data"
    var perChannel = 20, minScore = 8
    init() {
        var a = Array(CommandLine.arguments.dropFirst())
        while !a.isEmpty {
            let k = a.removeFirst(), v = a.isEmpty ? "" : a.removeFirst()
            switch k {
            case "--server": server = v
            case "--model": model = v
            case "--key": key = v
            case "--channels": channels = v
            case "--seed": seed = v
            case "--out": out = v
            case "--per-channel": perChannel = Int(v) ?? perChannel
            case "--min-score": minScore = Int(v) ?? minScore
            default: print("opzione sconosciuta: \(k)"); exit(2)
            }
        }
    }
}

struct ChannelSpec: Codable { let title: String; let niche: String; let tone: String; let language: String }
struct SeedExample: Codable {
    let channel: ChannelSpec
    let topic: String
    let youtubeTitle: String
    let description: String
    let tags: [String]
    let lines: [String]
    let shots: [SeedShot]
    struct SeedShot: Codable { let style: String; let hero: String?; let title: String; let subtitle: String? }
}

/// Motore finto: restituisce risposte gia' pronte (per la modalita' esempi a mano).
struct Canned: LLMEngine {
    let name = "esempi"
    let answers: [String: String]
    func complete(system: String, prompt: String) async throws -> String {
        for (k, v) in answers where system.localizedCaseInsensitiveContains(k) { return v }
        throw LLMError.unavailable("nessuna risposta pronta")
    }
}

actor Recorder {
    var items: [(String, PromptRecord)] = []
    func add(_ a: String, _ r: PromptRecord) { items.append((a, r)) }
    func take() -> [String: PromptRecord] {
        defer { items.removeAll() }
        // l'ultima domanda di ogni agente (es. lo Sceneggiatore dopo i consigli del Critico)
        return Dictionary(items, uniquingKeysWith: { _, new in new })
    }
}

func line(_ rec: PromptRecord, _ answer: Any) -> String {
    let a = String(data: try! JSONSerialization.data(withJSONObject: answer, options: [.sortedKeys, .withoutEscapingSlashes]), encoding: .utf8)!
    let obj: [String: Any] = ["messages": [
        ["role": "system", "content": rec.system], ["role": "user", "content": rec.prompt], ["role": "assistant", "content": a],
    ]]
    return String(data: try! JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]), encoding: .utf8)!
}

func examples(for p: VideoProject, prompts: [String: PromptRecord], topics: [String]? = nil, review: AgentTeam.Review? = nil) -> [String] {
    var out: [String] = []
    if let r = prompts["Stratega"], let topics { out.append(line(r, ["topics": topics])) }
    if let r = prompts["Sceneggiatore"] {
        out.append(line(r, ["youtubeTitle": p.youtubeTitle.replacingOccurrences(of: " #Shorts", with: ""),
                            "description": p.description, "tags": p.tags, "lines": p.shots.map(\.narration)]))
    }
    if let r = prompts["Critico"], let review { out.append(line(r, ["score": review.score, "feedback": review.feedback])) }
    if let r = prompts["Regista"] {
        out.append(line(r, ["shots": p.shots.map { ["style": $0.style.rawValue, "hero": $0.hero.rawValue, "title": $0.title, "subtitle": $0.subtitle] }]))
    }
    return out
}

func channel(_ c: ChannelSpec) -> Channel {
    var ch = Channel(title: c.title)
    ch.niche = c.niche; ch.tone = c.tone; ch.language = c.language
    return ch
}

let opt = Options()
let rec = Recorder()
var all: [String] = []
let quiet: @Sendable (String, String) async -> Void = { a, m in if a == "Critico" || a == "QA" { print("  [\(a)] \(m)") } }

if !opt.seed.isEmpty {
    let seeds = try JSONDecoder().decode([SeedExample].self, from: Data(contentsOf: URL(fileURLWithPath: opt.seed)))
    for s in seeds {
        let ch = channel(s.channel)
        let script = ["youtubeTitle": s.youtubeTitle, "description": s.description, "tags": s.tags, "lines": s.lines] as [String: Any]
        let shots = ["shots": s.shots.map { ["style": $0.style, "hero": $0.hero ?? "knot", "title": $0.title, "subtitle": $0.subtitle ?? ""] }]
        let enc = { (o: Any) in String(data: try! JSONSerialization.data(withJSONObject: o), encoding: .utf8)! }
        var team = AgentTeam(engine: Canned(answers: ["sceneggiatore": enc(script), "regista": enc(shots)]), log: { _, _ in })
        team.record = { a, r in await rec.add(a, r) }
        let sc = try await team.screenwriter(topic: s.topic, channel: ch)
        var p = VideoProject(channelId: ch.id, topic: s.topic)
        p.youtubeTitle = sc.youtubeTitle; p.description = sc.description; p.tags = sc.tags
        p.shots = await team.director(script: sc, channel: ch)
        let issues = RuleBook.enforce(&p, channel: ch)
        if !issues.isEmpty { print("esempio \"\(s.topic)\" corretto dal QA: \(issues.joined(separator: "; "))") }
        all += examples(for: p, prompts: await rec.take())
    }
} else {
    guard !opt.server.isEmpty, !opt.model.isEmpty, !opt.channels.isEmpty else {
        print("uso: distill --server URL --model NOME --channels canali.json [--per-channel 20] [--out data]\n  oppure: distill --seed seed_examples.json"); exit(2)
    }
    let chans = try JSONDecoder().decode([ChannelSpec].self, from: Data(contentsOf: URL(fileURLWithPath: opt.channels)))
    let teacher = LANEngine(baseURL: opt.server, model: opt.model, apiKey: opt.key)
    var kept = 0, dropped = 0
    for c in chans {
        let ch = channel(c)
        var history: [String] = []
        var team = AgentTeam(engine: teacher, log: quiet)
        team.record = { a, r in await rec.add(a, r) }
        print("== \(c.title)")
        while history.count < opt.perChannel {
            let topics = await team.strategist(channel: ch, history: history, count: 5)
            if topics.isEmpty { break }
            let strategistPrompt = await rec.take()
            all += examples(for: VideoProject(channelId: ch.id, topic: ""), prompts: strategistPrompt.filter { $0.key == "Stratega" }, topics: topics)
            for topic in topics where history.count < opt.perChannel {
                history.append(topic)
                // il modello insegnante non ha scritto un copione valido: si salta, niente testo finto negli esempi
                guard var script = try? await team.screenwriter(topic: topic, channel: ch) else { _ = await rec.take(); dropped += 1; continue }
                var review = await team.critic(script: script, topic: topic, channel: ch)
                if let r = review, r.score < opt.minScore {
                    if let better = try? await team.screenwriter(topic: topic, channel: ch, feedback: r.feedback) { script = better }
                    review = await team.critic(script: script, topic: topic, channel: ch)
                }
                var p = VideoProject(channelId: ch.id, topic: topic)
                p.youtubeTitle = script.youtubeTitle; p.description = script.description; p.tags = script.tags
                p.shots = await team.director(script: script, channel: ch)
                let issues = RuleBook.enforce(&p, channel: ch)
                let prompts = await rec.take()
                // si tengono solo i video buoni: voto alto e nessuna correzione pesante del QA
                guard let r = review, r.score >= opt.minScore, issues.count <= 1 else { dropped += 1; continue }
                all += examples(for: p, prompts: prompts, review: r)
                kept += 1
                print("  ✓ \(topic)  (\(r.score)/10)")
            }
        }
    }
    print("video tenuti: \(kept), scartati: \(dropped)")
}

// mescola in modo ripetibile e divide 90% / 10%
var g = SystemRandomNumberGenerator()
all.shuffle(using: &g)
let nValid = max(1, all.count / 10)
let out = URL(fileURLWithPath: opt.out, isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let name = opt.seed.isEmpty ? "distill" : "seed"
try (all.dropFirst(nValid).joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("\(name)-train.jsonl"), atomically: true, encoding: .utf8)
try (all.prefix(nValid).joined(separator: "\n") + "\n").write(to: out.appendingPathComponent("\(name)-valid.jsonl"), atomically: true, encoding: .utf8)
print("scritti \(all.count) esempi in \(out.path) (\(name)-train.jsonl, \(name)-valid.jsonl)")
