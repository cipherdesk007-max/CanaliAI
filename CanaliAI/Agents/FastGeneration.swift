import Foundation

/// Numeri di una risposta, misurati sul telefono.
struct MisuraRisposta: Codable, Equatable, Sendable {
    var tokenDomanda = 0
    /// token della domanda presi dalle istruzioni gia' lette
    var tokenRiusati = 0
    /// dalla partenza alla prima parola
    var secondiLettura = 0.0
    /// tutti i token scritti, compresi quelli del ragionamento: sono lavoro del chip come gli altri
    var tokenRisposta = 0
    var secondiScrittura = 0.0
    /// quanti dei token scritti erano ragionamento (non arrivano mai nel testo); nil = non ha ragionato
    var tokenPensiero: Int?
    /// pause fatte mentre leggeva e scriveva (comprese nei secondi qui sopra); nil nelle prove vecchie
    var secondiRiposo: Double?
    /// memoria usata da MLX nel momento peggiore
    var piccoMLX: Int64 = 0
    /// memoria ancora concessa da iOS nel momento peggiore (0 = non si sa)
    var minimoLiberi: Int64 = 0

    /// Aggiunge un tentativo lasciato a meta' sullo stesso lavoro.
    mutating func aggiungi(_ m: MisuraRisposta) {
        tokenDomanda += m.tokenDomanda; tokenRiusati += m.tokenRiusati; secondiLettura += m.secondiLettura
        tokenRisposta += m.tokenRisposta; secondiScrittura += m.secondiScrittura
        if let p = m.tokenPensiero { tokenPensiero = (tokenPensiero ?? 0) + p }
        if let r = m.secondiRiposo { secondiRiposo = (secondiRiposo ?? 0) + r }
    }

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

/// Il ragionamento prima della risposta: solo le regole, senza MLX.
enum Pensiero {
    /// La fantasia minima mentre ragiona. Le misure sono fatte con questa.
    static let temperatura: Float = 0.6
    /// Sotto questa cifra un ragionamento resta a meta' e non serve: meglio rispondere subito.
    static let minimo = 96

    /// `liberi`: byte concessi adesso da iOS (0 = non si sa: allora niente). `serve`: quelli per domanda, risposta e riserva.
    static func quanto(_ chiesti: Int, fermo: Bool, liberi: Int64, serve: Int64, perToken: Int64) -> Int {
        guard chiesti > 0, !fermo, liberi > serve, perToken > 0 else { return 0 }
        let n = min(Int64(chiesti), (liberi - serve) / perToken)
        return n >= Int64(min(minimo, chiesti)) ? Int(n) : 0
    }
}

#if canImport(MLXLLM)
import MLX
import MLXLMCommon

struct RichiestaVeloce: Sendable {
    var sistema: String
    /// L'inizio di `sistema` che non cambia mai, se dopo c'e' una parte che cambia: si fotografa solo quello.
    var fissa: String?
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
    /// Token al massimo per ragionare prima della risposta, in piu' di tokenMassimi. 0 = risponde subito.
    var pensa = 0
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
        /// la fine di una domanda lunga, non delle istruzioni: ne resta una sola, ed e' la prima a uscire
        var domanda = false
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

    fileprivate func salva(_ token: [Int], _ cache: [KVCache], limite: Int64, domanda: Bool = false) {
        let byte = cache.flatMap(\.state).reduce(Int64(0)) { $0 + Int64($1.nbytes) }
        guard byte <= limite else { return }
        voci.removeAll { $0.token == token || $0.domanda }
        // le istruzioni servono a tutte le domande dello stesso tipo: per una domanda non si buttano
        if domanda, voci.reduce(byte, { $0 + $1.byte }) > limite { return }
        while voci.reduce(byte, { $0 + $1.byte }) > limite, let v = voci.indices.min(by: { voci[$0].uso < voci[$1].uso }) { voci.remove(at: v) }
        orologio += 1
        voci.append(Voce(token: token, cache: cache, byte: byte, uso: orologio, domanda: domanda))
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

    /// Telefono caldo (serio o critico) o risparmio energetico: non si ragiona.
    private static var fermo: Bool { Livelli.calore >= .caldo || ProcessInfo.processInfo.isLowPowerModeEnabled }
    /// Quanto puo' ragionare adesso: telefono caldo o risparmio energetico = niente; se la memoria non basta, solo quello che ci sta.
    private static func quantoPensa(_ r: RichiestaVeloce, domanda: Int) -> Int {
        guard r.pensa > 0, !r.finoInFondo else { return 0 }
        return Pensiero.quanto(r.pensa, fermo: fermo, liberi: Livelli.liberiOra, serve: Int64(domanda + r.tokenMassimi) * r.kvPerToken + memoriaBassa, perToken: r.kvPerToken)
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
        // di solito niente ragionamento: piu' veloce e JSON piu' pulito
        var prompt = try ctx.tokenizer.applyChatTemplate(messages: messaggi, tools: nil, additionalContext: ["enable_thinking": false])
        var pensa = quantoPensa(r, domanda: prompt.count)
        let finePensiero = ctx.tokenizer.convertTokenToId("</think>")
        if pensa > 0 {
            let aperto = try ctx.tokenizer.applyChatTemplate(messages: messaggi, tools: nil, additionalContext: ["enable_thinking": true])
            // il modello deve partire col ragionamento aperto; uno che non lo sa fare risponde subito, come sempre
            if finePensiero != nil, let a = ctx.tokenizer.convertTokenToId("<think>"), aperto.suffix(3).contains(a) { prompt = aperto } else { pensa = 0 }
        }
        m.tokenDomanda = prompt.count

        // con un testo molto lungo il contesto puo' non entrare: meglio saperlo prima
        let liberi = Livelli.liberiOra
        if liberi > 0, Int64(prompt.count + pensa + r.tokenMassimi) * r.kvPerToken + memoriaMinima > liberi { throw MemoriaCorta() }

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
            let fissa = try r.fissa.map { PianoPrefissi.comune(prompt, try ctx.tokenizer.applyChatTemplate(messages: [["role": "system", "content": $0], ["role": "user", "content": "-"]], tools: nil, additionalContext: ["enable_thinking": false])) }
            // qualche token prima della fine: l'ultimo pezzo di parola cambia se dopo si aggiunge del testo
            let chiusa = ctx.tokenizer.convertTokenToId("<|im_end|>").flatMap { prompt.lastIndex(of: $0) }.map { $0 - 4 }
            let punti = PianoPrefissi.confini(prompt, fineIstruzioni: utente, recenti: p.recenti, gia: letti, fissa: fissa, fineDomanda: chiusa)
            for fino in punti {
                try PrimoPiano.controllaAspettando()
                try leggi(Array(prompt[letti..<fino]), ctx.model, cache, parametri.prefill)
                try errore.check()
                letti = fino
                let foto = cache.map { $0.copy() }
                eval(foto)
                p.salva(Array(prompt[..<fino]), foto, limite: r.byteGia, domanda: fino == chiusa)
            }
            p.ricorda(prompt)
        }

        // 2. il resto della domanda, poi una parola alla volta
        var fine = ctx.configuration.eosTokenIds
        if let e = ctx.tokenizer.eosTokenId { fine.insert(e) }
        for t in ctx.configuration.extraEOSTokens { if let id = ctx.tokenizer.convertTokenToId(t) { fine.insert(id) } }

        // la libreria lavora sempre un token avanti: prima di uscire si aspetta che il chip abbia finito
        defer { StreamOrDevice.default.stream.synchronize() }
        var prima: Date?
        var ultimo = Date()
        var pausa = r.regime.pausa
        m.minimoLiberi = liberi

        /// Dopo ogni token, del ragionamento e della risposta: errori, stop, app dietro, riposo.
        func controlla() throws {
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
        }
        /// Ogni otto token: memoria e calore. true = la memoria si accorcia.
        func ogniOtto() throws -> Bool {
            guard m.tokenRisposta % 8 == 0 else { return false }
            p.svuotaSeChiesto()
            let l = Livelli.liberiOra
            if l > 0 {
                m.minimoLiberi = min(m.minimoLiberi, l)
                if l < memoriaMinima { throw MemoriaCorta() }
                if l < memoriaBassa { p.chiediDiSvuotare() }
            }
            if !r.finoInFondo { pausa = RitmoVivo.passo.pausa }   // il telefono puo' scaldarsi mentre scrive
            return l > 0 && l < memoriaBassa
        }

        // 3. il ragionamento: si legge solo per sapere quando finisce, non diventa mai testo
        var daLeggere = Array(prompt[letti...])
        if pensa > 0, let chiudi = finePensiero {
            // a temperatura 0 un modello piccolo che ragiona si ripete: qui un po' di fantasia, la risposta usa la sua
            var libero = GenerateParameters(maxTokens: pensa, temperature: max(r.temperatura, Pensiero.temperatura), topP: 0.95, topK: 20)
            libero.prefill.stepSize = r.regime.passoLettura
            var pensieri = try TokenIterator(input: LMInput(tokens: MLXArray(daLeggere)), model: ctx.model, cache: cache, parameters: libero)
            var chiuso = false
            m.tokenPensiero = 0
            while let t = pensieri.next() {
                try controlla()
                m.tokenRisposta += 1
                m.tokenPensiero = (m.tokenPensiero ?? 0) + 1
                if t == chiudi { chiuso = true; break }
                if fine.contains(t) {
                    // ha chiuso il messaggio senza rispondere: quella memoria non serve piu', si rifa' senza ragionare
                    StreamOrDevice.default.stream.synchronize()
                    if let prima { m.secondiScrittura = Date().timeIntervalSince(prima) }
                    var subito = r
                    subito.pensa = 0
                    var out = try genera(ctx, subito, p, errore)
                    out.misura.aggiungi(m)
                    return out
                }
                let corta = try ogniOtto()
                // caldo, risparmio energetico o poca memoria mentre ragiona: basta cosi', si risponde
                if corta || (m.tokenRisposta % 8 == 0 && fermo) { break }
            }
            // next() ha gia' messo nella memoria del contesto ogni token che ha restituito: resta da leggere solo la chiusura
            daLeggere = ctx.tokenizer.encode(text: chiuso ? "\n\n" : "\n</think>\n\n", addSpecialTokens: false)
        }

        // 4. la risposta, una parola alla volta
        var passi = try TokenIterator(input: LMInput(tokens: MLXArray(daLeggere)), model: ctx.model, cache: cache, parameters: parametri)
        var parole = ctx.tokenizer.makeStreamingDetokenizer()
        var json = FineJSON()
        var testo = ""

        while let t = passi.next() {
            try controlla()
            if !r.finoInFondo && (t == ctx.tokenizer.unknownTokenId || fine.contains(t)) { break }
            m.tokenRisposta += 1
            if pensa > 0, t == finePensiero {
                // interrotto al tetto, ha continuato a ragionare e chiude adesso: quello di prima non era la risposta
                parole = ctx.tokenizer.makeStreamingDetokenizer()
                json = FineJSON()
                testo = ""
                continue
            }

            parole.append(token: t)
            if let pezzo = parole.next() {
                testo += r.finoInFondo ? pezzo : json.aggiungi(pezzo)
                if json.finito { break }
            }
            _ = try ogniOtto()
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
