import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// RICERCATORE: prima di scrivere, cerca fatti veri sul web (Wikipedia, gratis e senza chiavi).
/// Il modello sul telefono e' piccolo e puo' sbagliare i fatti: con un riassunto vero davanti sbaglia molto meno.
/// Il testo dei video lo leggono e controllano le funzioni di Grounding.swift; questi riassunti servono alla chat (WebFinder).
enum WebResearch {
    struct Fact: Hashable {
        let title: String
        let extract: String
        let url: String
    }

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "webResearch") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "webResearch") }
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        c.timeoutIntervalForResource = 20
        c.httpAdditionalHeaders = ["User-Agent": "CanaliAI/1.0 (iOS app; divulgazione)"]
        return URLSession(configuration: c)
    }()

    /// Fino a 3 voci di Wikipedia pertinenti all'argomento, nella lingua del canale (riserva: inglese).
    static func facts(topic: String, language: String) async -> [Fact] {
        guard enabled else { return [] }
        let lang = String(language.prefix(2)).lowercased()
        for l in (lang == "en" ? ["en"] : [lang, "en"]) {
            let found = await search(topic, lang: l)
            if !found.isEmpty { return found }
        }
        return []
    }

    private static func search(_ topic: String, lang: String) async -> [Fact] {
        var c = URLComponents(string: "https://\(lang).wikipedia.org/w/api.php")!
        c.queryItems = [
            .init(name: "action", value: "query"), .init(name: "list", value: "search"),
            .init(name: "srsearch", value: String(topic.prefix(200))), .init(name: "srlimit", value: "3"),
            .init(name: "format", value: "json"), .init(name: "utf8", value: "1"),
        ]
        struct Search: Decodable { struct Q: Decodable { struct Hit: Decodable { let title: String }; let search: [Hit] }; let query: Q }
        guard let url = c.url, let (data, _) = try? await session.data(from: url),
              let hits = try? JSONDecoder().decode(Search.self, from: data).query.search else { return [] }
        var out: [Fact] = []
        for hit in hits.prefix(3) {
            if let f = await summary(hit.title, lang: lang) { out.append(f) }
        }
        return out
    }

    private static func summary(_ title: String, lang: String) async -> Fact? {
        let path = title.replacingOccurrences(of: " ", with: "_")
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? title
        guard let url = URL(string: "https://\(lang).wikipedia.org/api/rest_v1/page/summary/\(path)"),
              let (data, _) = try? await session.data(from: url) else { return nil }
        struct S: Decodable {
            let title: String
            let extract: String?
            struct U: Decodable { struct P: Decodable { let page: String? }; let desktop: P? }
            let content_urls: U?
        }
        guard let s = try? JSONDecoder().decode(S.self, from: data), let e = s.extract, e.count > 40 else { return nil }
        return Fact(title: s.title, extract: String(e.prefix(600)), url: s.content_urls?.desktop?.page ?? "")
    }

    /// Blocco da aggiungere ai prompt degli autori (massimo ~1500 caratteri: il contesto del telefono e' prezioso).
    static func block(_ facts: [Fact]) -> String {
        guard !facts.isEmpty else { return "" }
        var text = "\n\nFATTI VERIFICATI (da Wikipedia): usali per non sbagliare, riscrivili con parole tue, non inventare altro.\n"
        for f in facts {
            let line = "- \(f.title): \(f.extract)\n"
            if text.count + line.count > 1500 { break }
            text += line
        }
        return text
    }
}
