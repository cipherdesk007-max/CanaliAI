import Foundation
#if os(iOS)
import os
#endif
#if canImport(FoundationModels)
import FoundationModels
#endif
#if canImport(MLXLLM)
import MLX
import MLXLLM
import MLXLMCommon
import MLXHuggingFace
import HuggingFace
import Tokenizers
#endif

/// Un motore di testo che gira in locale. Gli agenti chiedono sempre JSON.
protocol LLMEngine: Sendable {
    var name: String { get }
    func complete(system: String, prompt: String) async throws -> String
}

enum EngineKind: String, Codable, CaseIterable, Identifiable {
    case apple, mlx, lan, templates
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
        return out + [.lan, .templates]
    }
    /// Sempre l'AI sull'iPhone con MLX (Apple Intelligence richiede iOS 26 e non si addestra).
    static var defaultKind: EngineKind { available.contains(.mlx) ? .mlx : (available.first ?? .templates) }
    var label: String {
        switch self {
        case .apple: "Apple Intelligence (on-device)"
        case .mlx: "MLX sull'iPhone (Qwen3, Gemma 4 o il tuo modello)"
        case .lan: "Server sulla rete di casa (colibri / Ollama / LM Studio)"
        case .templates: "Solo modelli predefiniti (nessuna AI)"
        }
    }
}

enum LLMError: LocalizedError {
    case unavailable(String), badResponse(String)
    var errorDescription: String? {
        switch self {
        case .unavailable(let s): "Motore non disponibile: \(s)"
        case .badResponse(let s): "Risposta non valida: \(s)"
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
                throw LLMError.unavailable("attiva Apple Intelligence in Impostazioni > Apple Intelligence e Siri")
            }
            let session = LanguageModelSession(instructions: system)
            return try await session.respond(to: prompt).content
        }
        #endif
        throw LLMError.unavailable("serve iOS 26 o successivo")
    }
}

// MARK: - MLX (modello scaricato una volta da Hugging Face, poi offline)

actor MLXEngine: LLMEngine {
    nonisolated let name = "MLX"
    static let shared = MLXEngine()

    /// Modelli consigliati per iPhone 15 Pro Max (8 GB). Gli 8B servono l'entitlement "increased memory limit"
    /// (account sviluppatore a pagamento, vedi setup.sh). Puoi anche indicare il tuo modello addestrato su Hugging Face.
    /// Una sola scelta: Qwen3.5 2B (la generazione nuova di Qwen, supportata ufficialmente da mlx-swift-lm).
    /// ~1.6 GB a 4 bit: gira comodo sull'iPhone 15 Pro Max anche con LiveContainer.
    /// Prima del training si usa la versione base; dopo, il modello addestrato sul PC (local:canaliai-…).
    static let presets: [(id: String, label: String)] = [
        ("mlx-community/Qwen3.5-2B-4bit", "Qwen3.5 2B base (finche' non hai addestrato il tuo)"),
    ]
    static var modelId: String {
        get {
            // il modello addestrato sul PC, se c'e', vince sempre
            let saved = UserDefaults.standard.string(forKey: "mlxModel") ?? ""
            let local = localModels()
            if local.contains(saved) { return saved }
            if let trained = newestLocal() { return trained }
            return presets.contains(where: { $0.id == saved }) ? saved : presets[0].id
        }
        set { UserDefaults.standard.set(newValue, forKey: "mlxModel") }
    }

    /// Modelli copiati dal Mac (USB) in File > CanaliAI > Models/<nome>: si scelgono come "local:<nome>".
    static var modelsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Models", isDirectory: true)
    }
    /// Modello addestrato messo DENTRO l'app (IPA) da Claude: CanaliAI.app/ModelloIncluso/<nome>. Si usa da solo, offline.
    static var bundledDir: URL { Bundle.main.bundleURL.appendingPathComponent("ModelloIncluso", isDirectory: true) }

    /// Cartella di un modello "local:<nome>": prima quella in File > CanaliAI > Models (copiata dal Mac), poi quella nell'app.
    static func localDir(_ id: String) -> URL {
        let name = id.hasPrefix("local:") ? String(id.dropFirst(6)) : id
        let docs = modelsDir.appendingPathComponent(name, isDirectory: true)
        if FileManager.default.fileExists(atPath: docs.appendingPathComponent("config.json").path) { return docs }
        return bundledDir.appendingPathComponent(name, isDirectory: true)
    }

    static func localModels() -> [String] {
        var names: Set<String> = []
        for dir in [modelsDir, bundledDir] {
            for n in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
            where !n.hasPrefix(".")  // ".<nome>-import" / ".<nome>-download": arrivi non ancora completi
                && FileManager.default.fileExists(atPath: dir.appendingPathComponent(n).appendingPathComponent("config.json").path) {
                names.insert(n)
            }
        }
        return names.sorted().map { "local:" + $0 }
    }

    /// Il modello addestrato piu' recente (data in canaliai-versione.txt, altrimenti data del config.json).
    static func newestLocal() -> String? {
        func stamp(_ id: String) -> String {
            let dir = localDir(id)
            if let v = try? String(contentsOf: dir.appendingPathComponent("canaliai-versione.txt"), encoding: .utf8) {
                return v.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let d = (try? dir.appendingPathComponent("config.json").resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return d.map { ISO8601DateFormatter().string(from: $0) } ?? ""
        }
        return localModels().max { stamp($0) < stamp($1) }
    }
    /// GB di RAM che il modello occupa (pesi + margine per il contesto).
    static func estimatedGB(_ id: String) -> Double {
        if id.hasPrefix("local:") {
            let dir = localDir(id)
            let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
            let bytes = files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            return Double(bytes) / 1_073_741_824 + 0.6
        }
        let l = id.lowercased()
        if l.contains("8b") { return 5.3 }
        if l.contains("e4b") { return 3.8 }
        if l.contains("4b") { return 3.0 }
        if l.contains("1.7b") { return 1.6 }
        if l.contains("2b") { return 2.0 }
        if l.contains("0.6b") { return 0.9 }
        return 3.0
    }

    /// Evita la chiusura forzata di iOS: se il modello non entra nella memoria concessa all'app
    /// (meno del solito con LiveContainer o senza l'entitlement "increased memory limit"), avvisa.
    static func checkMemory(for id: String) throws {
        #if os(iOS)
        let free = Double(os_proc_available_memory()) / 1_073_741_824
        let need = estimatedGB(id)
        if free > 0 && need > free * 0.9 {
            throw LLMError.unavailable(String(format: "il modello richiede ~%.1f GB ma iOS concede all'app solo %.1f GB liberi. Chiudi le altre app o usa il modello consigliato in Impostazioni > MLX.", need, free))
        }
        #endif
    }

    static func isQwen35Local(_ id: String) -> Bool {
        guard id.hasPrefix("local:"),
              let d = try? Data(contentsOf: localDir(id).appendingPathComponent("config.json")),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return false }
        return (j["model_type"] as? String ?? "").hasPrefix("qwen3_5")
    }

    static func isQwen3(_ id: String) -> Bool {
        if id.localizedCaseInsensitiveContains("qwen3") { return true }
        guard id.hasPrefix("local:"),
              let d = try? Data(contentsOf: localDir(id).appendingPathComponent("config.json")),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return false }
        return ["qwen3", "qwen3_5", "qwen3_5_text"].contains(j["model_type"] as? String ?? "")
    }

    #if canImport(MLXLLM)
    private var container: ModelContainer?
    #endif
    private var loadedId = ""

    /// Politica "Lean" (come Off Grid AI): un solo modello in memoria; si libera prima del rendering 3D.
    func unload() {
        #if canImport(MLXLLM)
        container = nil
        Memory.clearCache()  // restituisce a iOS la memoria GPU tenuta in cache da MLX
        #endif
        loadedId = ""
    }

    /// Scarica (la prima volta) e carica il modello scelto. Usato anche dal pulsante "Scarica ora" nelle Impostazioni.
    func preload() async throws {
        #if canImport(MLXLLM)
        let id = Self.modelId
        if container == nil || loadedId != id {
            container = nil
            Memory.cacheLimit = 64 * 1024 * 1024  // cache piccola: su iPhone la RAM serve anche al rendering
            try Self.checkMemory(for: id)
            let config: ModelConfiguration
            if id.hasPrefix("local:") {
                let dir = Self.localDir(id)
                guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("config.json").path) else {
                    throw LLMError.unavailable("modello locale non trovato in File > CanaliAI > Models")
                }
                config = ModelConfiguration(directory: dir)
            } else {
                config = ModelConfiguration(id: id)
            }
            container = try await #huggingFaceLoadModelContainer(configuration: config)
            loadedId = id
        }
        #else
        throw LLMError.unavailable("pacchetto mlx-swift-lm non incluso nella build")
        #endif
    }

    func complete(system: String, prompt: String) async throws -> String {
        #if canImport(MLXLLM)
        let id = Self.modelId
        try await preload()
        guard let container else { throw LLMError.unavailable("modello non caricato") }
        // memoria del contesto (KV cache) a 8 bit: circa meta' RAM, stessa qualita' per testi brevi come i nostri
        var params = GenerateParameters(maxTokens: EngineLimits.maxTokens, temperature: EngineLimits.temperature)
        params.kvBits = 8
        let session = ChatSession(container, instructions: system, generateParameters: params)
        // niente ragionamento lungo: piu' veloce e JSON piu' pulito. Qwen3.5 lo spegne dal modello di chat
        // (enable_thinking = false), Qwen3 anche con "/no_think" in fondo alla domanda.
        if Self.isQwen3(id) { session.additionalContext = ["enable_thinking": false] }
        let suffix = Self.isQwen3(id) && !id.localizedCaseInsensitiveContains("3.5") && !Self.isQwen35Local(id) ? "\n/no_think" : ""
        return try await session.respond(to: prompt + suffix)
        #else
        throw LLMError.unavailable("pacchetto mlx-swift-lm non incluso nella build")
        #endif
    }
}

// MARK: - Server OpenAI-compatibile sulla rete locale
// colibri (`coli serve`, http://<ip-del-mac>:8000/v1), Ollama (:11434/v1) o LM Studio (:1234/v1)
// Utile per modelli molto piu' grandi che girano su un Mac di casa, sempre senza cloud.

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
