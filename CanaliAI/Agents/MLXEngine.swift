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
///  - base: 2B, 4B o 9B (vedi ModelTier.swift: si sceglie in base alla memoria) + l'adattatore piu' recente fatto
///    per quel modello (quello dentro l'app o quello mandato dal Mac col cavo). E' la scelta normale.
///  - importato: un modello intero importato a mano in Documents/Models/<nome>. Solo testo, niente adattatori.
enum ModelChoice: Equatable, Sendable {
    case base
    case importato(String)

    var nome: String {
        switch self {
        case .base: Livelli.nome(Livelli.attuale)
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
        if !Livelli.sulTelefono.isEmpty { return .base }
        return importati.first.map { .importato($0) }
    }

    /// Spiegazione unica per tutta l'app quando non c'e' nessun modello.
    static let manca = "Il modello AI non e' ancora sul telefono: si scarica una volta sola, col tasto in cima alla chat o in Impostazioni > Intelligenza artificiale. Poi funziona senza rete."

    // MARK: memoria

    /// GB che servono liberi per usare il modello con il testo.
    static func gbPerTesto(_ s: ModelChoice) -> Double {
        switch s {
        case .base: return Double(BudgetMemoria.calcola(.q2b, regime: Livelli.regime, adattatore: AdapterStore.byte(per: .q2b), pesi: Livelli.pesiTesto(.q2b)).minimo) / 1_073_741_824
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

    private let turno = Turno()
    private var occupato: Bool { turno.occupato }
    private var daLiberare = false

    /// Chi viene fermato mentre aspetta (per esempio dietro un video 3D) esce subito dalla fila.
    private func entra() async throws {
        try await turno.entra()
        Livelli.occupata = true
    }

    private func esci() {
        if daLiberare { libera() }   // iOS vuole memoria: prima si libera, poi tocca al prossimo
        if !turno.esci() { Livelli.occupata = false }
        usi += 1
        let ora = usi
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.fermoDopo)
            await self?.liberaSeFermo(ora)
        }
    }
    /// Dopo 4 minuti senza domande il modello esce dalla memoria: la prossima volta si ricarica da solo.
    private static let fermoDopo: UInt64 = 240_000_000_000
    private var usi = 0
    private func liberaSeFermo(_ quando: Int) { if quando == usi, !occupato { libera() } }

    /// Prima del video 3D: aspetta che l'AI finisca, libera la memoria e tiene il turno. Finche' non si chiama fine3D()
    /// chi vuole l'AI aspetta: modello e 3D non lavorano mai insieme.
    func cediAl3D() async {
        await turno.entraSempre()
        Livelli.occupata = true
        libera()
    }
    func fine3D() { esci() }
    /// Come cediAl3D, ma se il lavoro viene fermato mentre aspetta torna subito e il turno non e' suo: allora niente fine3D().
    func cediSeNonFermato() async throws {
        try await turno.entra()
        Livelli.occupata = true
        libera()
    }

    /// iOS avvisa che la memoria scarseggia. Prima si buttano le comodita'; il modello solo se non basta, perche'
    /// ricaricarlo a ogni risposta costerebbe piu' memoria e piu' calore.
    func avvisoMemoria() {
        Livelli.contaAvviso()
        #if canImport(MLXLLM)
        if occupato { prefissi.chiediDiSvuotare() } else { prefissi.svuota(); Memory.clearCache() }
        #endif
        if Livelli.liberiOra < 400 * MiB { unload() }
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
        livello = nil
        adattatore = nil
        prefissi.svuota()
        if Livelli.caricato != nil { Livelli.caricato = nil }
        Memory.clearCache()   // restituisce a iOS la memoria della GPU tenuta da parte da MLX
        #endif
    }

    // MARK: API usata dall'app

    func complete(system: String, prompt: String) async throws -> String {
        try await davanti { try await self.completa(system: system, prompt: prompt) }
    }

    /// Schermo acceso mentre l'AI lavora. Se l'app va comunque in secondo piano, aspetta che torni davanti e rifa' la risposta:
    /// il video in corso non si perde.
    private func davanti(_ lavoro: @Sendable () async throws -> String) async throws -> String {
        await SchermoAcceso.tieni("AI")
        defer { Task { @MainActor in SchermoAcceso.lascia("AI") } }
        return try await LavoroGPU.rifai(.modello, avvisa: { AppStore.diary("AI: iOS ha tolto la scheda grafica, rifaccio questa risposta appena la ridà") }, lavoro)
    }

    private func completa(system: String, prompt: String) async throws -> String {
        #if canImport(MLXLLM)
        try await RitmoVivo.riposa()   // prima del turno: se intanto scrivi in chat, passi davanti
        if PassoAI.lungo { try await RitmoVivo.fresco("scrivo il video") }      // la chat non aspetta mai
        try await entra()
        defer { esci() }
        try Task.checkCancellation()
        let c = try await carica()
        if caricato == .base { return try await veloce(c, system, prompt) }
        var params = GenerateParameters(maxTokens: min(PassoAI.tetto, EngineLimits.maxTokens), temperature: EngineLimits.temperature, topP: EngineLimits.taglio?.topP ?? 1, topK: EngineLimits.taglio?.topK ?? 0)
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
            let testo = domanda, inizio = Date()
            defer { RitmoVivo.lavorato(da: inizio, modello: caricato?.nome) }
            let out = try await withError { try await session.respond(to: testo) }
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
        try await davanti { try await self.osserva(images: images, prompt: prompt, maxTokens: maxTokens) }
    }

    private func osserva(images: [URL], prompt: String, maxTokens: Int) async throws -> String {
        #if canImport(MLXVLM)
        try await entra()
        defer { esci() }
        try Task.checkCancellation()
        let (grande, piccolo) = Self.occhi
        guard let occhi = piccolo ?? grande else { throw LLMError.unavailable(Self.mancaOcchio) }
        libera()
        try Self.controllaMemoria(Double(occhi.serve) / 1_073_741_824)
        defer { libera() }
        let inizio = Date()
        defer { RitmoVivo.lavorato(da: inizio) }
        do { return try await guarda(occhi.cartella, images, prompt, maxTokens) } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            throw Self.spiega(error)
        }
        #else
        throw LLMError.unavailable(Self.nonCompilato)
        #endif
    }

    /// Spiegazione unica quando nessun modello sul telefono sa guardare.
    static let mancaOcchio = "Per guardare foto e video serve un modello che sa vedere, il 2B o il 4B: scaricalo una volta in Impostazioni > Intelligenza artificiale."

    /// I modelli sul telefono che sanno guardare: il 4B (se non e' in pausa e non hai scelto tu il 2B) e il 2B.
    static var occhi: (grande: Occhio?, piccolo: Occhio?) {
        let piccolo = Livelli.dirImmagini.map { Occhio(nome: "2B", cartella: $0, serve: Int64(gbPerImmagini * 1_073_741_824)) }
        let d = Livelli.dir(.q4b)
        guard Livelli.presente(.q4b), Livelli.aMano != .q2b, Livelli.inPausa == nil, ModelloIncluso.attivo(.q4b)?.immagini != false,
              FileManager.default.fileExists(atPath: d.appendingPathComponent("preprocessor_config.json").path) else { return (nil, piccolo) }
        let file = (try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let byte = file.filter { $0.pathExtension == "safetensors" }.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        // STIMA: i pesi interi, piu' lo stesso spazio di lavoro del 2B (0,7 GB) e un margine
        return (Occhio(nome: "4B", cartella: d, serve: byte + 1024 * MiB, grande: true), piccolo)
    }

    /// Tante immagini, il modello che guarda si apre una volta sola. `ogni` riceve la risposta appena c'e' (numero dell'immagine, se era la seconda domanda, testo)
    /// e puo' dare indietro una seconda domanda sulla stessa. Dentro `ogni` non si chiama il motore: il turno e' occupato.
    /// `serve` = false: quella immagine non interessa piu', si salta.
    /// nil = guardate tutte; se no il motivo per cui si e' fermato prima (calore, memoria, tempo). Quello gia' guardato vale.
    func guardaInsieme(_ lavori: [Sguardo], serve: @escaping @Sendable (Int) -> Bool = { _ in true }, ogni: @escaping @MainActor @Sendable (Int, Bool, String) throws -> Sguardo?) async throws -> String? {
        guard !lavori.isEmpty else { return nil }
        let gruppo = SguardoDiGruppo(lavori, serve: serve)
        await SchermoAcceso.tieni("AI")
        defer { Task { @MainActor in SchermoAcceso.lascia("AI") } }
        // caldo, o troppo tempo col turno in mano: si lascia il posto agli altri, si riposa e si riprende dall'immagine rimasta. Quello che e' gia' disegnato non va perso
        while true {
            try await RitmoVivo.fresco("guardo le immagini")
            let fermata = try await LavoroGPU.rifai(.modello, avvisa: { AppStore.diary("AI: iOS ha tolto la scheda grafica, riprendo a guardare dall'immagine rimasta appena la ridà") }) {
                try await self.osservaInsieme(gruppo, ogni)
            }
            guard let f = fermata, SguardoDiGruppo.siRiprende(f) else { return fermata }
            AppStore.diary("AI: \(f), riprendo dall'immagine rimasta")
        }
    }

    private func osservaInsieme(_ gruppo: SguardoDiGruppo, _ ogni: @escaping @MainActor @Sendable (Int, Bool, String) throws -> Sguardo?) async throws -> String? {
        #if canImport(MLXVLM)
        try await entra()
        defer { esci() }          // per ultimo: prima si libera la memoria, poi tocca al prossimo
        try Task.checkCancellation()
        libera()
        defer { libera() }
        let (grande, piccolo) = Self.occhi
        guard var occhio = Occhio.quale(grande: grande, piccolo: piccolo, liberi: Livelli.liberiOra) else { throw LLMError.unavailable(Self.mancaOcchio) }
        let inizio = Date()
        defer { RitmoVivo.lavorato(da: inizio) }
        while true {
            try Self.controllaMemoria(Double(occhio.serve) / 1_073_741_824)
            AppStore.diary("AI: guardo le immagini col \(occhio.nome)")
            if occhio.grande { Guardia.inizia(.q4b, "guardava le immagini") }
            do {
                let fermata = try await sguardi(occhio.cartella, gruppo, ogni)
                Guardia.finisce(riuscito: true)
                return fermata
            } catch {
                Guardia.finisce()
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                Memory.clearCache()
                // il 4B non ce la fa: le immagini che restano le guarda il 2B
                if occhio.grande, let p = piccolo, !PrimoPiano.colpa(error), PrimoPiano.puo(.modello) {
                    AppStore.diary("AI: il 4B non riesce a guardare (\(error.localizedDescription)), passo al 2B")
                    occhio = p
                    continue
                }
                throw Self.spiega(error)
            }
        }
        #else
        throw LLMError.unavailable(Self.nonCompilato)
        #endif
    }

    #if canImport(MLXLLM)
    private var container: ModelContainer?
    private var caricato: ModelChoice?
    private var livello: ModelTier?
    private var adattatore: (scheda: Adapter, lora: LoRAContainer)?
    private let prefissi = PrefissiInMemoria()

    /// Risposta col modello base: istruzioni gia' lette riusate, stop appena il JSON e' completo, pause se scalda.
    /// Se con un modello grande la memoria finisce, libera tutto e riprova una volta col 2B.
    private func veloce(_ primo: ModelContainer, _ system: String, _ prompt: String) async throws -> String {
        var c = primo
        while true {
            let l = livello ?? .q2b
            var regime = Livelli.regime
            regime.pausa = RitmoVivo.passo.pausa
            var r = RichiestaVeloce(sistema: system, domanda: prompt, tokenMassimi: min(PassoAI.tetto, EngineLimits.maxTokens),
                                    temperatura: EngineLimits.temperature, topP: EngineLimits.taglio?.topP ?? (l == .q9b ? 0.8 : 1), topK: EngineLimits.taglio?.topK ?? (l == .q9b ? 20 : 0),
                                    regime: regime, byteGia: regime.byteGia(l), kvPerToken: l.kvPerToken)
            r.pensa = l == .q4b ? PassoAI.pensa : 0   // misurato solo sul 4B
            r.fissa = system.hasPrefix(ChatBrain.istruzioni) ? ChatBrain.istruzioni : nil      // nella chat dopo le istruzioni c'e' lo stato, che cambia
            do {
                let out = try await genera(c, r, l)
                RitmoVivo.risposta(out.misura, modello: l.nome)
                if let a = adattatore { AdapterStore.provaRiuscita(a.scheda) }
                return out.testo
            } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                libera()   // dopo un errore interno il modello in memoria non e' piu' affidabile: si ricarica
                guard l != .q2b, Self.senzaMemoria(error) else { throw Self.spiega(error) }
                Livelli.declassa("la memoria e' finita mentre il \(l.rawValue) scriveva")
                c = try await carica()
                guard livello == .q2b else { throw Self.spiega(error) }
            }
        }
    }

    private func genera(_ c: ModelContainer, _ r: RichiestaVeloce, _ l: ModelTier) async throws -> RispostaVeloce {
        Memory.cacheLimit = r.regime.cacheMB * 1024 * 1024
        Guardia.inizia(l, "scriveva")
        do {
            let out: RispostaVeloce
            let massimo = GPU.maxRecommendedWorkingSetBytes() ?? 0
            if r.regime.memoriaFissa, massimo > 0 {
                // pesi e contesto restano pronti per il chip tra un passo e l'altro; mai oltre il limite di Metal
                let quanto = min(massimo, Int(BudgetMemoria.calcola(l, regime: r.regime, adattatore: AdapterStore.byte(per: l), pesi: Livelli.pesiTesto(l)).minimo))
                let biglietto = WiredMemoryTicket(size: quanto, policy: WiredFixedPolicy(limit: quanto))
                _ = await biglietto.start()
                do { out = try await GenerazioneVeloce.esegui(c, r, prefissi) } catch { _ = await biglietto.end(); throw error }
                _ = await biglietto.end()
            } else {
                out = try await GenerazioneVeloce.esegui(c, r, prefissi)
            }
            Guardia.finisce(riuscito: true)
            return out
        } catch {
            Guardia.finisce()
            throw error
        }
    }

    private static func senzaMemoria(_ e: Error) -> Bool {
        if e is MemoriaCorta { return true }
        let t = "\(e)".lowercased()
        return t.contains("insufficient memory") || t.contains("outofmemory") || t.contains("unable to allocate") || t.contains("malloc")
    }

    /// Una apertura, tutte le domande. Il modello esce dalla memoria quando questa funzione finisce, comunque finisca.
    private func sguardi(_ dir: URL, _ gruppo: SguardoDiGruppo, _ ogni: @escaping @MainActor @Sendable (Int, Bool, String) throws -> Sguardo?) async throws -> String? {
        Memory.cacheLimit = 64 * 1024 * 1024
        let c = try await VLMModelFactory.shared.loadContainer(from: dir, using: #huggingFaceTokenizerLoader())
        return try await gruppo.fai(ferma: {
            // avvisoMemoria e unload, a lavoro in corso, lasciano questo segno
            daLiberare ? "iOS vuole indietro la memoria" : RitmoVivo.scotta ? SguardoDiGruppo.caldo : nil
        }, guarda: { s in
            defer { Memory.clearCache() }
            return try await chiedi(c, s.immagini, s.domanda, s.tetto)
        }, ogni: { n, altra, r in try await ogni(n, altra, r) })
    }

    private func guarda(_ dir: URL, _ images: [URL], _ prompt: String, _ maxTokens: Int) async throws -> String {
        Memory.cacheLimit = 64 * 1024 * 1024
        return try await chiedi(try await VLMModelFactory.shared.loadContainer(from: dir, using: #huggingFaceTokenizerLoader()), images, prompt, maxTokens)
    }

    /// Una sessione nuova per ogni domanda: se no il contesto, e la memoria, crescono a ogni immagine.
    private func chiedi(_ c: ModelContainer, _ images: [URL], _ prompt: String, _ maxTokens: Int) async throws -> String {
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
        var l = try s == .base ? decidi() : nil
        if let c = container, caricato == s, livello == l, await adatta(c, s) { return c }
        while true {
            try PrimoPiano.controlla()
            libera()
            Memory.cacheLimit = 64 * 1024 * 1024   // cache piccola: su iPhone la RAM serve anche al 3D
            if s == .base { l = try decidi() } else { try Self.controllaMemoria(Self.gbPerTesto(s)) }
            let c: ModelContainer
            if let l { Guardia.inizia(l, "si caricava") }
            do { c = try await leggi(s, l) } catch {
                Guardia.finisce()
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                if let l, l != .q2b, Self.senzaMemoria(error) { Livelli.declassa("il \(l.rawValue) non e' entrato in memoria"); continue }
                throw Self.spiega(error)
            }
            Guardia.finisce()
            RitmoVivo.caricato()
            container = c
            caricato = s
            livello = l
            Livelli.caricato = l
            if await adatta(c, s) { return c }     // false = adattatore appena escluso: si riparte puliti con quello prima
        }
    }

    /// Quale modello, con la memoria che iOS concede adesso (contando come libera quella del modello gia' caricato).
    private func decidi() throws -> ModelTier {
        let nostri = livello == nil ? 0 : Int64(Memory.activeMemory + Memory.cacheMemory)
        guard let d = Livelli.decidi(modelloInMemoria: nostri, semplice: PassoAI.semplice) else {
            try Self.controllaMemoria(Self.gbPerTesto(.base))
            throw LLMError.unavailable("Il modello grande e' in pausa e quello piccolo non c'e': scaricalo in Impostazioni > Intelligenza artificiale, oppure tocca Riprova i modelli grandi in Chip e prestazioni.")
        }
        if d.livello != livello { AppStore.diary("AI: uso \(Livelli.nome(d.livello)). \(d.motivo)") }
        return d.livello
    }

    /// La prova di velocita' della schermata Chip e prestazioni. Passa dalla stessa coda e dallo stesso codice delle
    /// risposte vere, col modello e l'adattatore che l'app userebbe.
    func misuraVelocita() async throws -> ProvaVelocita {
        try await entra()
        defer { esci() }
        guard Self.scelta() == .base else {
            throw LLMError.unavailable("La prova funziona col modello base: ora stai usando un modello importato.")
        }
        libera()
        var p = ProvaVelocita()
        p.modo = Livelli.modo.nome
        p.calorePrima = Livelli.calore
        p.liberiPrima = Livelli.liberiOra
        let t = Date()
        defer { RitmoVivo.lavorato(da: t) }
        let c = try await carica()
        p.secondiCaricamento = Date().timeIntervalSince(t)
        let l = livello ?? .q2b
        p.modello = Livelli.nome(l)
        p.adattatore = adattatore?.scheda.nome
        let regole = "Sei uno sceneggiatore di YouTube Shorts. Scrivi testi da leggere ad alta voce.\n"
            + (1...24).map { "\($0). Regola numero \($0): frasi brevi, un fatto verificabile per scena, nessuna promessa ingannevole." }.joined(separator: "\n")
        let regime = Livelli.regime
        var r = RichiestaVeloce(sistema: regole, domanda: "Racconta in modo dettagliato la storia della Luna.", tokenMassimi: 128,
                                temperatura: 0, regime: regime, byteGia: regime.byteGia(l), kvPerToken: l.kvPerToken, finoInFondo: true)
        do {
            p.fredda = try await genera(c, r, l).misura
            r.domanda = "Racconta in modo dettagliato la storia del telefono."
            p.ripartenza = try await genera(c, r, l).misura
        } catch {
            libera()
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            if l != .q2b, Self.senzaMemoria(error) {
                Livelli.declassa("la memoria e' finita durante la prova")
                throw LLMError.unavailable("Il \(l.rawValue) non sta nella memoria di questo telefono: torno al 2B. Rifai la prova per misurarlo.")
            }
            throw Self.spiega(error)
        }
        p.occupatiDopo = Livelli.occupati
        p.caloreDopo = Livelli.calore
        return p
    }

    /// Il modello dentro l'app si apre e scrive? Si prova prima di togliere la copia scaricata. nil = adesso non si puo' provare.
    func provaIncluso() async -> Bool? {
        guard let m = ModelloIncluso.presente else { return nil }
        return await prova(ModelloIncluso.cartella, m.livello, pesi: m.pesiTesto)
    }
    /// Lo stesso per una cartella qualsiasi.
    func prova(_ cartella: URL, _ livello: ModelTier, pesi: Int64?) async -> Bool? {
        guard (try? await entra()) != nil else { return nil }
        defer { esci() }
        libera()
        defer { libera() }
        let liberi = Livelli.liberiOra
        guard PrimoPiano.puo(.modello), liberi <= 0 || liberi >= BudgetMemoria.calcola(livello, regime: Livelli.regime, adattatore: 0, pesi: pesi).minimo else { return nil }
        do {
            let c = try await LLMModelFactory.shared.loadContainer(from: cartella, using: #huggingFaceTokenizerLoader())
            let r = RichiestaVeloce(sistema: "Rispondi in italiano.", domanda: "Di' ciao.", tokenMassimi: 8, temperatura: 0,
                                    regime: Livelli.regime, byteGia: 0, kvPerToken: livello.kvPerToken)
            return try await !GenerazioneVeloce.esegui(c, r, prefissi).testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } catch {
            if error is CancellationError || Self.senzaMemoria(error) || PrimoPiano.colpa(error) || !PrimoPiano.puo(.modello) { return nil }
            AppStore.diary("AI: il modello \(livello.rawValue) non si apre: \(error)")
            return false
        }
    }

    private func leggi(_ s: ModelChoice, _ l: ModelTier?) async throws -> ModelContainer {
        switch s {
        case .base:
            // solo la parte del testo: le chiavi degli adattatori sono le stesse e si risparmiano 0,6 GB
            let l = l ?? .q2b
            do { return try await LLMModelFactory.shared.loadContainer(from: Livelli.dir(l), using: #huggingFaceTokenizerLoader()) } catch {
                // quello dentro l'app non si apre: se c'e' anche la copia scaricata, uguale, si usa quella
                guard ModelloIncluso.base(l), Livelli.scaricato(l), !Self.senzaMemoria(error), !(error is CancellationError) else { throw error }
                AppStore.diary("AI: il modello dentro l'app non si apre (\(error.localizedDescription)): uso quello scaricato")
                return try await LLMModelFactory.shared.loadContainer(from: Livelli.dirScaricato(l), using: #huggingFaceTokenizerLoader())
            }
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
        guard s == .base, let l = livello else { return true }
        while true {
            let voluto = AdapterStore.daUsare(per: l)
            if voluto?.chiave == adattatore?.scheda.chiave { return true }
            prefissi.svuota()   // le istruzioni gia' lette valgono solo per l'adattatore con cui sono state lette
            if let vecchio = adattatore?.lora {
                await c.perform { (ctx: ModelContext) in ctx.model.unload(adapter: vecchio) }
                adattatore = nil
            }
            guard let voluto else { return true }
            do { try AdapterStore.verifica(voluto, base: Livelli.pesi(l)) } catch {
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
                // app in secondo piano: l'adattatore non ha colpa, si ricarica tutto al ritorno
                if PrimoPiano.colpa(error) || !PrimoPiano.puo(.modello) { AdapterStore.fineProva(); return false }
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

    #if !canImport(MLXLLM)
    func misuraVelocita() async throws -> ProvaVelocita { throw LLMError.unavailable(Self.nonCompilato) }
    func provaIncluso() async -> Bool? { nil }
    func prova(_ cartella: URL, _ livello: ModelTier, pesi: Int64?) async -> Bool? { nil }
    #endif

    private static let nonCompilato = "Questa versione dell'app e' senza AI (compilata con Xcode 16): serve la versione completa."

    /// Errori della libreria (in inglese, tecnici) tradotti in qualcosa di utile; il testo originale va nel registro.
    private static func spiega(_ e: Error) -> Error {
        if e is LLMError || PrimoPiano.colpa(e) { return e }   // il secondo caso lo gestisce davanti()
        AppStore.diary("AI: errore \(e)")
        return LLMError.unavailable("Il modello AI si e' fermato per un errore (\(String(e.localizedDescription.prefix(160)))). Riprova; se succede ancora, chiudi e riapri l'app.")
    }
}
