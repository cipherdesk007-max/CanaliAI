import Foundation
#if os(iOS)
import os
#endif
#if canImport(MLXLLM)
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import MLXVLM
import Tokenizers
#endif

/// Quale modello usa il telefono.
///  - base: Qwen3.5 2B (testo e immagini) scaricato una volta dall'app + l'adattatore piu' recente (quello dentro
///    l'app o quello mandato dal Mac col cavo). E' la scelta normale.
///  - importato: un modello intero importato a mano in Documents/Models/<nome>. Solo testo, niente adattatori.
enum ModelChoice: Equatable, Sendable {
    case base
    case importato(String)

    var nome: String {
        switch self {
        case .base: "Qwen3.5 2B"
        case .importato(let n): n
        }
    }
}

/// L'AI sull'iPhone (MLX). Un solo modello in memoria e un solo lavoro alla volta: chi arriva dopo aspetta il suo turno.
actor MLXEngine: LLMEngine {
    nonisolated let name = "AI sull'iPhone"
    static let shared = MLXEngine()

    // MARK: quale modello

    /// Preferenza: "" = automatico, "local:<nome>" = modello importato scelto a mano.
    static let chiaveScelta = "modelloScelto"

    /// Modelli interi importati: Documents/Models/<nome>.
    static var modelsDir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Models", isDirectory: true)
    }
    static func localDir(_ nome: String) -> URL { modelsDir.appendingPathComponent(nome, isDirectory: true) }

    /// Nomi dei modelli importati, dal piu' recente. Quelli incompleti (cartelle che iniziano con ".") non contano.
    static func localModels() -> [String] {
        let nomi = ((try? FileManager.default.contentsOfDirectory(atPath: modelsDir.path)) ?? []).filter {
            !$0.hasPrefix(".") && FileManager.default.fileExists(atPath: localDir($0).appendingPathComponent("config.json").path)
        }
        return nomi.sorted { versione($0) > versione($1) }
    }

    private static func versione(_ nome: String) -> String {
        let f = localDir(nome).appendingPathComponent("canaliai-versione.txt")
        if let s = try? String(contentsOf: f, encoding: .utf8) { return AdapterStore.normalizza(s) }
        let c = localDir(nome).appendingPathComponent("config.json")
        let d = (try? c.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        return AdapterStore.timbro(d ?? .distantPast)
    }

    /// Il modello che si usa adesso; nil = non c'e' ancora nessun modello sul telefono.
    static func scelta() -> ModelChoice? {
        let voluto = UserDefaults.standard.string(forKey: chiaveScelta) ?? ""
        let importati = localModels()
        if voluto.hasPrefix("local:"), importati.contains(String(voluto.dropFirst(6))) {
            return .importato(String(voluto.dropFirst(6)))
        }
        if BaseModel.pronto { return .base }
        return importati.first.map { .importato($0) }
    }

    /// Spiegazione unica per tutta l'app quando non c'e' nessun modello.
    static let manca = "Il modello AI non e' ancora sul telefono: si scarica una volta sola (1,7 GB) da Impostazioni > Intelligenza artificiale. Poi funziona senza rete."

    // MARK: memoria

    /// GB che servono liberi per usare il modello con il testo.
    static func gbPerTesto(_ s: ModelChoice) -> Double {
        switch s {
        case .base: return 1.6      // pesi del testo 1,0 GB (la parte che guarda le immagini non si carica) + contesto
        case .importato(let n):
            let files = (try? FileManager.default.contentsOfDirectory(at: localDir(n), includingPropertiesForKeys: [.fileSizeKey])) ?? []
            let byte = files.filter { $0.pathExtension == "safetensors" }
                .reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            return Double(byte) / 1_073_741_824 + 0.5
        }
    }
    /// Per guardare foto e video serve il modello intero (1,7 GB) piu' lo spazio di lavoro.
    static let gbPerImmagini = 2.4

    /// Evita che iOS chiuda l'app: se il modello non entra nella memoria concessa si ferma prima e lo dice.
    static func controllaMemoria(_ gb: Double) throws {
        #if os(iOS)
        let liberi = Double(os_proc_available_memory()) / 1_073_741_824
        if liberi > 0 && gb > liberi * 0.95 {
            throw LLMError.unavailable(String(format: "Memoria insufficiente: servono circa %.1f GB e iOS ne concede %.1f. Chiudi le altre app e riprova.", gb, liberi))
        }
        #endif
    }

    // MARK: un lavoro alla volta

    private var occupato = false
    private var coda: [CheckedContinuation<Void, Never>] = []
    private var daLiberare = false

    private func entra() async {
        if !occupato { occupato = true; return }
        await withCheckedContinuation { coda.append($0) }
    }

    private func esci() {
        if !coda.isEmpty { coda.removeFirst().resume(); return }   // il turno passa direttamente al prossimo
        occupato = false
        if daLiberare { libera() }
    }

    /// Toglie il modello dalla memoria (prima del 3D o se iOS chiede memoria). Se sta scrivendo, lo fa appena finisce.
    func unload() {
        if occupato { daLiberare = true } else { libera() }
    }

    private func libera() {
        daLiberare = false
        #if canImport(MLXLLM)
        container = nil
        caricato = nil
        adattatore = nil
        Memory.clearCache()   // restituisce a iOS la memoria della GPU tenuta da parte da MLX
        #endif
    }

    // MARK: API usata dall'app

    /// Carica il modello (e l'adattatore) senza generare niente.
    func preload() async throws {
        #if canImport(MLXLLM)
        await entra()
        defer { esci() }
        _ = try await carica()
        #else
        throw LLMError.unavailable(Self.nonCompilato)
        #endif
    }

    func complete(system: String, prompt: String) async throws -> String {
        #if canImport(MLXLLM)
        await entra()
        defer { esci() }
        try Task.checkCancellation()
        let c = try await carica()
        var params = GenerateParameters(maxTokens: 1500, temperature: 0.7)
        var domanda = prompt
        // niente ragionamento lungo: piu' veloce e JSON piu' pulito
        var contesto: [String: any Sendable] = ["enable_thinking": false]
        if case .importato(let n) = caricato {
            let tipo = Self.tipo(n)
            if !tipo.hasPrefix("qwen3_5") { params.kvBits = 8 }          // meno memoria per il contesto
            if tipo == "qwen3" { domanda += "\n/no_think" } else if !tipo.hasPrefix("qwen3") { contesto = [:] }
        }
        let session = ChatSession(c, instructions: system, generateParameters: params, additionalContext: contesto)
        do {
            let testo = domanda
            let out = try await withError { try await session.respond(to: testo) }
            if let a = adattatore { AdapterStore.provaRiuscita(a.scheda) }
            return out
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            libera()   // dopo un errore interno il modello in memoria non e' piu' affidabile: si ricarica
            throw Self.spiega(error)
        }
        #else
        throw LLMError.unavailable(Self.nonCompilato)
        #endif
    }

    /// Guarda delle immagini (foto, o fotogrammi di un video in ordine) e risponde alla domanda. File locali, gia'
    /// ridotti a circa 450 px (vedi MediaFiles). La parte del modello che guarda le immagini resta in memoria solo
    /// per questa chiamata: alla fine si libera tutto e il testo si ricarica da solo quando serve.
    func look(images: [URL], prompt: String, maxTokens: Int = 500) async throws -> String {
        #if canImport(MLXVLM)
        await entra()
        defer { esci() }
        try Task.checkCancellation()
        guard BaseModel.pronto else {
            throw LLMError.unavailable("Per guardare foto e video serve il modello Qwen3.5 2B: scaricalo una volta in Impostazioni > Intelligenza artificiale.")
        }
        libera()
        try Self.controllaMemoria(Self.gbPerImmagini)
        defer { libera() }
        do { return try await guarda(images, prompt, maxTokens) } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            throw Self.spiega(error)
        }
        #else
        throw LLMError.unavailable(Self.nonCompilato)
        #endif
    }

    #if canImport(MLXLLM)
    private var container: ModelContainer?
    private var caricato: ModelChoice?
    private var adattatore: (scheda: Adapter, lora: LoRAContainer)?

    private func guarda(_ images: [URL], _ prompt: String, _ maxTokens: Int) async throws -> String {
        Memory.cacheLimit = 64 * 1024 * 1024
        let c = try await VLMModelFactory.shared.loadContainer(from: BaseModel.dir, using: #huggingFaceTokenizerLoader())
        let session = ChatSession(c, generateParameters: GenerateParameters(maxTokens: maxTokens, temperature: 0.3),
                                  additionalContext: ["enable_thinking": false])
        return try await withError {
            try await session.respond(to: prompt, images: images.map { UserInput.Image.url($0) }, videos: [], audios: [])
        }
    }

    /// Il modello giusto in memoria, con l'adattatore piu' recente gia' applicato. Se un adattatore non va, si segna
    /// come guasto e si passa a quello prima, fino al modello base: non si resta mai senza.
    private func carica() async throws -> ModelContainer {
        guard let s = Self.scelta() else { throw LLMError.unavailable(Self.manca) }
        if let c = container, caricato == s, await adatta(c, s) { return c }
        while true {
            libera()
            Memory.cacheLimit = 64 * 1024 * 1024   // cache piccola: su iPhone la RAM serve anche al 3D
            try Self.controllaMemoria(Self.gbPerTesto(s))
            let c: ModelContainer
            do { c = try await leggi(s) } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                throw Self.spiega(error)
            }
            container = c
            caricato = s
            if await adatta(c, s) { return c }     // false = adattatore appena escluso: si riparte puliti con quello prima
        }
    }

    private func leggi(_ s: ModelChoice) async throws -> ModelContainer {
        switch s {
        case .base:
            // solo la parte del testo: le chiavi degli adattatori sono le stesse e si risparmiano 0,6 GB
            return try await LLMModelFactory.shared.loadContainer(from: BaseModel.dir, using: #huggingFaceTokenizerLoader())
        case .importato(let n):
            let dir = Self.localDir(n)
            do {
                return try await LLMModelFactory.shared.loadContainer(from: dir, using: #huggingFaceTokenizerLoader())
            } catch {
                guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("preprocessor_config.json").path) else { throw error }
                return try await VLMModelFactory.shared.loadContainer(from: dir, using: #huggingFaceTokenizerLoader())
            }
        }
    }

    /// Applica al modello l'adattatore da usare adesso, togliendo prima quello vecchio (cambio al volo, senza ricaricare
    /// 1 GB). Restituisce false se il modello va ricaricato perche' un adattatore ha dato errore a meta'.
    private func adatta(_ c: ModelContainer, _ s: ModelChoice) async -> Bool {
        guard s == .base else { return true }
        while true {
            let voluto = AdapterStore.daUsare()
            if voluto?.chiave == adattatore?.scheda.chiave { return true }
            if let vecchio = adattatore?.lora {
                await c.perform { (ctx: ModelContext) in ctx.model.unload(adapter: vecchio) }
                adattatore = nil
            }
            guard let voluto else { return true }
            do { try AdapterStore.verifica(voluto, base: BaseModel.pesi) } catch {
                AdapterStore.escludi(voluto, motivo: error.localizedDescription)   // il modello non e' stato toccato
                continue
            }
            do {
                AdapterStore.inizioProva(voluto)
                let lora = try LoRAContainer.from(directory: voluto.cartella)
                try await c.perform { (ctx: ModelContext) in try Self.applica(lora, a: ctx.model) }
                adattatore = (voluto, lora)
                AppStore.diary("AI: uso l'adattatore \(voluto.nome)")
                return true
            } catch {
                AdapterStore.escludi(voluto, motivo: "non si carica (\(error.localizedDescription))")
                return false
            }
        }
    }

    /// Funzione a parte, sincrona: cosi' un errore di MLX diventa un errore Swift invece di chiudere l'app.
    private static func applica(_ lora: LoRAContainer, a model: any LanguageModel) throws {
        try withError { try model.load(adapter: lora) }
    }

    private static func tipo(_ nome: String) -> String {
        guard let d = try? Data(contentsOf: localDir(nome).appendingPathComponent("config.json")),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return "" }
        return j["model_type"] as? String ?? ""
    }
    #endif

    private static let nonCompilato = "Questa versione dell'app e' senza AI (compilata con Xcode 16): serve la versione completa."

    /// Errori della libreria (in inglese, tecnici) tradotti in qualcosa di utile; il testo originale va nel registro.
    private static func spiega(_ e: Error) -> Error {
        if e is LLMError { return e }
        AppStore.diary("AI: errore \(e)")
        return LLMError.unavailable("Il modello AI si e' fermato per un errore (\(String(e.localizedDescription.prefix(160)))). Riprova; se succede ancora, chiudi e riapri l'app.")
    }
}
