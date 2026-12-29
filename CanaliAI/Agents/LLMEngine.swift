import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Un motore di testo che gira in locale. Gli agenti chiedono sempre JSON.
protocol LLMEngine: Sendable {
    var name: String { get }
    func complete(system: String, prompt: String) async throws -> String
}

/// Che passo sta chiedendo il lavoro in corso. Il motore ne tiene conto: tetto alla risposta, ritmo del chip, modello per i passi semplici.
enum PassoAI {
    /// Token al massimo per questa risposta: ogni ruolo ha il suo, cosi' una risposta che divaga si ferma presto.
    @TaskLocal static var tetto = 1000
    /// Token al massimo per ragionare prima di rispondere (in piu' del tetto). 0 = risponde subito. Lo chiede solo chi ne ha un vantaggio misurato (MetodoFrasi).
    @TaskLocal static var pensa = 0
    /// Fa parte di un lavoro lungo (un video): ritmo regolare fin dall'inizio. La chat no: deve rispondere subito.
    @TaskLocal static var lungo = false
    /// Gruppo di passi semplici in fondo al lavoro: in automatico li fa il 2B (vedi SceltaModello).
    @TaskLocal static var semplice = false
    /// Cambiare modello costa un caricamento: conviene solo con abbastanza testo da scrivere (circa 300 token).
    static func conviene2B(caratteri: Int) -> Bool { caratteri >= 1000 }
}

/// Tutto gira sull'iPhone: nessun motore passa dalla rete. Il motore MLX sta in MLXEngine.swift.
enum EngineKind: String, Codable, CaseIterable, Identifiable {
    case apple, mlx, templates
    var id: String { rawValue }

    /// I motori compilati in questa build (la versione lite per Xcode 16 non ha MLX ne' Apple Intelligence).
    static var available: [EngineKind] {
        var out: [EngineKind] = []
        #if canImport(FoundationModels)
        out.append(.apple)
        #endif
        #if canImport(MLXLLM)
        out.append(.mlx)
        #endif
        return out + [.templates]
    }
    /// Sempre l'AI sull'iPhone con MLX (Apple Intelligence richiede iOS 26 e non si addestra).
    static var defaultKind: EngineKind { available.contains(.mlx) ? .mlx : (available.first ?? .templates) }
    var label: String {
        switch self {
        case .apple: "Apple Intelligence"
        case .mlx: "AI di YT Manager AI (consigliata)"
        case .templates: "Nessuna AI (solo comandi semplici)"
        }
    }
}

enum LLMError: LocalizedError {
    case unavailable(String), badResponse(String)
    /// Rifiutata due volte una richiesta permessa, o riconosciuto un no vero (Permessi.swift): riprovare non serve.
    case nonCiRiesce(String), vietato(String)
    var errorDescription: String? {
        switch self {
        case .unavailable(let s), .nonCiRiesce(let s), .vietato(let s): s
        case .badResponse(let s): "Il modello ha risposto in modo non valido: \(s)"
        }
    }
}

// MARK: - Apple Foundation Models (iOS 26+, iPhone 15 Pro / Pro Max con Apple Intelligence)

struct AppleEngine: LLMEngine {
    let name = "Apple Intelligence"
    func complete(system: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else {
                throw LLMError.unavailable("Attiva Apple Intelligence in Impostazioni > Apple Intelligence e Siri")
            }
            let session = LanguageModelSession(instructions: system)
            return try await session.respond(to: prompt).content
        }
        #endif
        throw LLMError.unavailable("Apple Intelligence richiede iOS 26 o successivo.")
    }
}

// MARK: - Server OpenAI-compatibile: SOLO per lo strumento training/distill sul Mac (colibri, Ollama, LM Studio)
// Nell'app dell'iPhone non esiste: l'iPhone parla col Mac soltanto col cavo USB.
#if !os(iOS)

struct LANEngine: LLMEngine {
    var baseURL: String
    var model: String
    var apiKey: String
    var name: String { "Server locale \(model)" }

    func complete(system: String, prompt: String) async throws -> String {
        guard let url = URL(string: baseURL.trimmingCharacters(in: .whitespaces) + "/chat/completions") else {
            throw LLMError.unavailable("indirizzo del server non valido")
        }
        var req = URLRequest(url: url, timeoutInterval: 600)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty { req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        let body: [String: Any] = [
            "model": model,
            "temperature": 0.7,
            "messages": [["role": "system", "content": system], ["role": "user", "content": prompt]],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any],
              let content = msg["content"] as? String
        else { throw LLMError.badResponse(String(data: data, encoding: .utf8) ?? "") }
        return content
    }
}
#endif

// MARK: - Guardare tante immagini aprendo il modello una volta sola (chi lo apre e' MLXEngine.guardaInsieme)

/// Un'immagine (o piu' fotogrammi insieme) e la domanda.
struct Sguardo: Sendable { var immagini: [URL], domanda: String, tetto = 500 }

/// Un modello che sa guardare. `serve`: byte liberi per aprirlo e lavorarci.
struct Occhio: Equatable, Sendable {
    var nome: String, cartella: URL, serve: Int64, grande = false

    /// Il grande solo se c'entra di sicuro; se no il piccolo. Senza il piccolo si prova il grande: poi e' il controllo della memoria a dire di no.
    static func quale(grande: Occhio?, piccolo: Occhio?, liberi: Int64) -> Occhio? {
        if let g = grande, liberi >= g.serve { return g }
        return piccolo ?? grande
    }
}

/// Il giro delle domande col modello gia' aperto. Tiene il segno: se iOS interrompe, si riparte dall'immagine rimasta e non dalla prima.
final class SguardoDiGruppo: @unchecked Sendable {      // lo tocca solo chi ha il turno
    private let lavori: [Sguardo], serve: (Int) -> Bool
    private var quale = 0, seconda: Sguardo?
    /// Oltre questo tempo ci si ferma: dietro c'e' chi aspetta il turno (la chat, il disegno).
    static let secondi = 240.0
    static let caldo = "il telefono e' caldo", troppo = "ci stavo mettendo troppo"
    /// Fermate che passano da sole lasciando il turno; la memoria no.
    static func siRiprende(_ f: String) -> Bool { f == caldo || f == troppo }
    /// `serve`: si chiede appena prima di ogni immagine. false = quella domanda si salta (la figura e' gia' stata scartata da un'altra).
    init(_ l: [Sguardo], serve: @escaping (Int) -> Bool = { _ in true }) { lavori = l; self.serve = serve }
    var finito: Bool { quale >= lavori.count }

    /// `ferma`: perche' smettere prima della prossima immagine (memoria, calore). `ogni`: la risposta all'immagine numero n, e se e' la seconda domanda
    /// su quella; puo' dare indietro una seconda domanda sola. nil = guardate tutte, se no il motivo per cui ci si e' fermati.
    func fai(entro: Double = secondi, isolation: isolated (any Actor)? = #isolation, ferma: () -> String?, guarda: (Sguardo) async throws -> String,
             ogni: (Int, Bool, String) async throws -> Sguardo?) async throws -> String? {
        let inizio = Date()
        while !finito {
            try Task.checkCancellation()
            if seconda == nil, !serve(quale) { quale += 1; continue }
            if let perche = ferma() { return perche }
            if Date().timeIntervalSince(inizio) > entro { return Self.troppo }
            let altra = seconda != nil
            let r = try await guarda(seconda ?? lavori[quale])
            try Task.checkCancellation()
            let dopo = try await ogni(quale, altra, r)
            if !altra, let dopo { seconda = dopo } else { seconda = nil; quale += 1 }
        }
        return nil
    }
}

// MARK: - Utility JSON: i modelli piccoli a volte aggiungono testo o ```json intorno

enum JSONExtract {
    static func object<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        var s = text
        if let r = s.range(of: "</think>") { s = String(s[r.upperBound...]) }
        guard let start = s.firstIndex(where: { $0 == "{" || $0 == "[" }),
              let end = s.lastIndex(where: { $0 == "}" || $0 == "]" }), start <= end
        else { throw LLMError.badResponse(String(text.prefix(300))) }
        let slice = String(s[start...end])
        do { return try JSONDecoder().decode(T.self, from: Data(slice.utf8)) }
        catch { throw LLMError.badResponse("\(error.localizedDescription): \(slice.prefix(300))") }
    }
}
