import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Ricerca sul web per la chat ("cerca su internet…"): risultati di DuckDuckGo (versione HTML, senza chiavi),
/// con Wikipedia come riserva. Le pagine trovate si leggono con LinkReader e si vedono nell'Anteprima.
enum WebFinder {
    struct Result: Hashable {
        let title: String
        let url: URL
        let snippet: String
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        c.timeoutIntervalForResource = 20
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148",
                                   "Accept-Language": "it-IT,it;q=0.9,en;q=0.5"]
        return URLSession(configuration: c)
    }()

    static func search(_ query: String, language: String = "it-IT") async -> [Result] {
        var c = URLComponents(string: "https://html.duckduckgo.com/html/")!
        let region = language.count >= 5 ? "\(language.suffix(2).lowercased())-\(language.prefix(2).lowercased())" : "it-it"
        c.queryItems = [.init(name: "q", value: query), .init(name: "kl", value: region)]
        if let u = c.url, let (data, _) = try? await session.data(from: u) {
            let found = parse(String(decoding: data, as: UTF8.self))
            if !found.isEmpty { return Array(found.prefix(6)) }
        }
        // riserva: Wikipedia
        let facts = await WebResearch.facts(topic: query, language: language)
        return facts.compactMap { f in URL(string: f.url).map { Result(title: f.title, url: $0, snippet: String(f.extract.prefix(200))) } }
    }

    /// Estrae titolo, link e anteprima dai risultati HTML di DuckDuckGo (un blocco per risultato).
    static func parse(_ html: String) -> [Result] {
        func first(_ pattern: String, in text: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let m = re.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) else { return nil }
            return (1..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : (text as NSString).substring(with: m.range(at: $0)) }
        }
        func clean(_ t: String) -> String {
            LinkReader.entities(t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var out: [Result] = []
        var seen = Set<String>()
        for block in html.components(separatedBy: "result__body").dropFirst() {
            guard let a = first(#"class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>"#, in: block)
                    ?? first(#"href="([^"]+)"[^>]*class="result__a"[^>]*>([\s\S]*?)</a>"#, in: block) else { continue }
            var href = LinkReader.entities(a[0])
            if href.hasPrefix("//") { href = "https:" + href }
            if let comps = URLComponents(string: href), comps.path.hasPrefix("/l/"),
               let target = comps.queryItems?.first(where: { $0.name == "uddg" })?.value { href = target }
            guard let url = URL(string: href), url.host.map({ !$0.contains("duckduckgo.com") }) ?? false,
                  seen.insert(url.absoluteString).inserted else { continue }
            let snippet = first(#"class="result__snippet"[^>]*>([\s\S]*?)</a>"#, in: block)?[0] ?? ""
            out.append(Result(title: clean(a[1]), url: url, snippet: clean(snippet)))
        }
        return out
    }

    static func block(_ results: [Result], pages: [LinkReader.Page]) -> String {
        var s = "RISULTATI DELLA RICERCA:\n" + results.prefix(6).enumerated().map { "\($0.offset + 1). \($0.element.title) — \($0.element.url.absoluteString)\n   \($0.element.snippet)" }.joined(separator: "\n")
        for p in pages { s += "\n\nPAGINA LETTA: \(p.title) (\(p.url.absoluteString))\n\(p.text.prefix(1800))" }
        return s
    }
}
