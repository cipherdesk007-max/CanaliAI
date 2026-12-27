import Foundation

/// Numeri di una risposta, misurati sul telefono.
struct MisuraRisposta: Codable, Equatable, Sendable {
    var tokenDomanda = 0
    /// token della domanda presi dalle istruzioni gia' lette
    var tokenRiusati = 0
    /// dalla partenza alla prima parola
    var secondiLettura = 0.0
    var tokenRisposta = 0
    var secondiScrittura = 0.0
    /// pause fatte mentre leggeva e scriveva (comprese nei secondi qui sopra); nil nelle prove vecchie
    var secondiRiposo: Double?
    /// memoria usata da MLX nel momento peggiore
    var piccoMLX: Int64 = 0
    /// memoria ancora concessa da iOS nel momento peggiore (0 = non si sa)
    var minimoLiberi: Int64 = 0

    var letturaAlSecondo: Double { secondiLettura > 0 ? Double(tokenDomanda - tokenRiusati) / secondiLettura : 0 }
    var scritturaAlSecondo: Double { secondiScrittura > 0 ? Double(max(0, tokenRisposta - 1)) / secondiScrittura : 0 }
}

struct RispostaVeloce: Sendable {
    var testo: String
    var misura: MisuraRisposta
}

/// iOS sta per chiudere l'app: ci si ferma prima. Il motore libera tutto e riprova col modello piccolo.
struct MemoriaCorta: LocalizedError {
    var errorDescription: String? { "la memoria concessa da iOS e' quasi finita" }
}

#if canImport(MLXLLM)
import MLX
import MLXLMCommon

struct RichiestaVeloce: Sendable {
    var sistema: String
    var domanda: String
    /// La risposta piu' lunga negli esempi del progetto e' di 220 token: 1000 bastano e fermano chi divaga.
    var tokenMassimi = 1000
    var temperatura: Float = 0.7
    /// 1 e 0 = tutte le parole possibili. Prism ML consiglia 0,8 e 20 per il 9B.
    var topP: Float = 1
    var topK = 0
    var regime: Regime
    /// spazio per le istruzioni gia' lette; 0 = non usarle
    var byteGia: Int64
    var kvPerToken: Int64
    /// Prova di velocita': scrive sempre tutti i token, senza fermarsi prima.
    var finoInFondo = false
}

/// Le istruzioni gia' lette dal modello (memoria del contesto + stato ricorrente), pronte per la prossima domanda che
/// inizia allo stesso modo. Valgono solo per il modello e l'adattatore con cui sono state lette: il motore le butta
/// quando cambia uno dei due. ChatSession di mlx-swift-lm non basta: Qwen3.5 non si puo' riavvolgere, quindi rilegge
/// tutto ogni volta che la domanda cambia (RewindToCommonPrefixRule con maxTrimCount = 0).
///
/// Le voci si toccano solo dentro ModelContainer.perform, un lavoro alla volta; da fuori si puo' solo chiedere di svuotarle.
final class PrefissiInMemoria: @unchecked Sendable {
    fileprivate struct Voce {
        let token: [Int]
        let cache: [KVCache]
        let byte: Int64
        var uso: Int
    }
    fileprivate var voci: [Voce] = []
    fileprivate var recenti: [[Int]] = []
    private var orologio = 0
    private let lucchetto = NSLock()
    private var daSvuotare = false

    /// Da qualsiasi thread: si svuotano al prossimo passo di chi sta lavorando.
    func chiediDiSvuotare() { lucchetto.withLock { daSvuotare = true } }

    /// Solo quando nessuno sta generando.
    func svuota() {
        lucchetto.withLock { daSvuotare = false }
        voci = []
        recenti = []
    }

    fileprivate func svuotaSeChiesto() {
        guard lucchetto.withLock({ daSvuotare }) else { return }
        svuota()
        Memory.clearCache()
    }

    /// La voce piu' lunga che e' l'inizio esatto di `prompt` (lasciando almeno un token da leggere).
    fileprivate func migliore(_ prompt: [Int]) -> Voce? {
        orologio += 1
        guard let i = voci.indices.filter({ voci[$0].token.count < prompt.count && prompt.starts(with: voci[$0].token) })
            .max(by: { voci[$0].token.count < voci[$1].token.count }) else { return nil }
        voci[i].uso = orologio
        return voci[i]
    }

    fileprivate func salva(_ token: [Int], _ cache: [KVCache], limite: Int64) {
        let byte = cache.flatMap(\.state).reduce(Int64(0)) { $0 + Int64($1.nbytes) }
        guard byte <= limite else { return }
        voci.removeAll { $0.token == token }
        while voci.reduce(byte, { $0 + $1.byte }) > limite, let v = voci.indices.min(by: { voci[$0].uso < voci[$1].uso }) { voci.remove(at: v) }
        orologio += 1
        voci.append(Voce(token: token, cache: cache, byte: byte, uso: orologio))
    }

    fileprivate func ricorda(_ prompt: [Int]) { recenti = Array(([prompt] + recenti).prefix(4)) }
}

enum GenerazioneVeloce {
    /// Sotto questa memoria ci si ferma: e' poco prima che iOS chiuda l'app.
    private static let memoriaMinima = 120 * MiB
    private static let memoriaBassa = 300 * MiB

    static func esegui(_ c: ModelContainer, _ r: RichiestaVeloce, _ p: PrefissiInMemoria) async throws -> RispostaVeloce {
        // tutto il lavoro in una funzione sincrona: MLX resta sempre sullo stesso thread
        try await c.perform { (ctx: ModelContext) in try protetta(ctx, r, p) }
    }

    /// Un errore di MLX diventa un errore Swift invece di chiudere l'app.
    private static func protetta(_ ctx: ModelContext, _ r: RichiestaVeloce, _ p: PrefissiInMemoria) throws -> RispostaVeloce {
        try withError { (errore: ErrorBox) in try genera(ctx, r, p, errore) }
    }

    private static func genera(_ ctx: ModelContext, _ r: RichiestaVeloce, _ p: PrefissiInMemoria, _ errore: ErrorBox) throws -> RispostaVeloce {
        var m = MisuraRisposta()
        try PrimoPiano.controllaAspettando()
        p.svuotaSeChiesto()
        Memory.peakMemory = 0   // MLX lo azzera qualunque sia il valore
        let partenza = Date()

        var messaggi: [[String: any Sendable]] = []
        if !r.sistema.isEmpty { messaggi.append(["role": "system", "content": r.sistema]) }
        messaggi.append(["role": "user", "content": r.domanda])
        // niente ragionamento lungo: piu' veloce e JSON piu' pulito
        let prompt = try ctx.tokenizer.applyChatTemplate(messages: messaggi, tools: nil, additionalContext: ["enable_thinking": false])
        m.tokenDomanda = prompt.count

        // con un testo molto lungo il contesto puo' non entrare: meglio saperlo prima
        let liberi = Livelli.liberiOra
        if liberi > 0, Int64(prompt.count + r.tokenMassimi) * r.kvPerToken + memoriaMinima > liberi { throw MemoriaCorta() }

        var parametri = GenerateParameters(maxTokens: r.tokenMassimi, temperature: r.temperatura, topP: r.topP, topK: r.topK)
        parametri.prefill.stepSize = r.regime.passoLettura

        // 1. istruzioni gia' lette + lettura fino ai punti da fotografare
        let pronta = r.byteGia > 0 ? p.migliore(prompt) : nil
        let cache = try pronta.map { $0.cache.map { $0.copy() } } ?? ctx.model.newCache(parameters: parametri)
        var letti = pronta?.token.count ?? 0
        m.tokenRiusati = letti
        if r.byteGia > 0 {
            let inizio = ctx.tokenizer.convertTokenToId("<|im_start|>")
            let utente = r.sistema.isEmpty ? nil : prompt.indices.dropFirst().first { prompt[$0] == inizio }
            for fino in PianoPrefissi.confini(prompt, fineIstruzioni: utente, recenti: p.recenti, gia: letti) {
                try PrimoPiano.controllaAspettando()
                try leggi(Array(prompt[letti..<fino]), ctx.model, cache, parametri.prefill)
                try errore.check()
                letti = fino
                let foto = cache.map { $0.copy() }
                eval(foto)
                p.salva(Array(prompt[..<fino]), foto, limite: r.byteGia)
            }
            p.ricorda(prompt)
        }

        // 2. il resto della domanda, poi una parola alla volta
        var fine = ctx.configuration.eosTokenIds
        if let e = ctx.tokenizer.eosTokenId { fine.insert(e) }
        for t in ctx.configuration.extraEOSTokens { if let id = ctx.tokenizer.convertTokenToId(t) { fine.insert(id) } }

        var passi = try TokenIterator(input: LMInput(tokens: MLXArray(Array(prompt[letti...]))), model: ctx.model, cache: cache, parameters: parametri)
        // la libreria lavora sempre un token avanti: prima di uscire si aspetta che il chip abbia finito
        defer { StreamOrDevice.default.stream.synchronize() }
        var parole = ctx.tokenizer.makeStreamingDetokenizer()
        var json = FineJSON()
        var testo = ""
        var prima: Date?
        var ultimo = Date()
        var pausa = r.regime.pausa
        m.minimoLiberi = liberi

        while let t = passi.next() {
            try errore.check()
            if Task.isCancelled { throw CancellationError() }
            try PrimoPiano.controllaAspettando()   // in secondo piano iOS rifiuta la GPU: ci si ferma e si rifa' al ritorno
            let ora = Date()
            if prima == nil {
                prima = ora
                m.secondiLettura = ora.timeIntervalSince(partenza)
            } else if pausa > 0 {
                // il riposo e' in proporzione a quanto e' durato il lavoro, mai piu' di un quinto di secondo
                let riposo = min(0.2, ora.timeIntervalSince(ultimo) * pausa / (1 - pausa))
                Thread.sleep(forTimeInterval: riposo)
                m.secondiRiposo = (m.secondiRiposo ?? 0) + riposo
            }
            ultimo = Date()
            if !r.finoInFondo && (t == ctx.tokenizer.unknownTokenId || fine.contains(t)) { break }
            m.tokenRisposta += 1

            parole.append(token: t)
            if let pezzo = parole.next() {
                testo += r.finoInFondo ? pezzo : json.aggiungi(pezzo)
                if json.finito { break }
            }
            if m.tokenRisposta % 8 == 0 {
                p.svuotaSeChiesto()
                let l = Livelli.liberiOra
                if l > 0 {
                    m.minimoLiberi = min(m.minimoLiberi, l)
                    if l < memoriaMinima { throw MemoriaCorta() }
                    if l < memoriaBassa { p.chiediDiSvuotare() }
                }
                if !r.finoInFondo { pausa = RitmoVivo.passo.pausa }   // il telefono puo' scaldarsi mentre scrive
            }
        }
        if !json.finito, let resto = parole.finish() { testo += r.finoInFondo ? resto : json.aggiungi(resto) }
        if let prima { m.secondiScrittura = Date().timeIntervalSince(prima) }
        m.piccoMLX = Int64(Memory.peakMemory)
        return RispostaVeloce(testo: testo, misura: m)
    }

    /// Legge `token` per intero dentro la memoria del contesto, senza scrivere niente.
    private static func leggi(_ token: [Int], _ model: any LanguageModel, _ cache: [KVCache], _ prefill: PrefillParameters) throws {
        switch try model.prepare(LMInput(tokens: MLXArray(token)), cache: cache, state: nil, prefill: prefill) {
        case .tokens(let resto):
            // il risultato non serve e non viene calcolato: eval guarda solo la memoria
            _ = model(resto[text: .newAxis], cache: cache, state: nil)
        case .logits:
            break
        }
        eval(cache)
    }
}
#endif
