import Foundation

// Scelta del modello, conto della memoria e regole di sicurezza. Solo logica: niente MLX e niente schermate, cosi'
// si prova da sola (tools/prove/main.swift, eseguito a ogni verifica prima di compilare l'app).

/// I modelli dell'app, dal piu' leggero. Il 2B c'e' sempre ed e' il paracadute; gli altri si scaricano se il telefono
/// li regge. Il 9B e' Ternary Bonsai 2 di Prism ML: Qwen3.5 9B con pesi che valgono solo -1, 0 o +1. Occupa quasi come il
/// 4B a 4 bit, e la libreria lo legge da sola (PrismHadamardQwen35).
enum ModelTier: String, Codable, CaseIterable, Sendable {
    case q2b = "2B", q4b = "4B", q9b = "9B"

    /// Quelli da provare per primi. Il 4B viene prima del 9B: metodo, porta delle fonti e controlli sono provati col 4B, che pesa e scalda meno.
    static let grandi: [ModelTier] = [.q4b, .q9b]

    private func scegli<T>(_ due: T, _ quattro: T, _ nove: T) -> T {
        switch self { case .q2b: return due; case .q4b: return quattro; case .q9b: return nove }
    }

    var nome: String { scegli("YT Manager AI 2B", "YT Manager AI 4B", "Bonsai 2 9B") }
    /// Le lezioni dei tuoi video (LoRA) si possono applicare? mlx-swift-lm 3.33.0 le rifiuta sui pesi ruotati del 9B (LoRABase).
    var impara: Bool { self != .q9b }
    /// Identita' esatta dei pesi: un adattatore vale solo per il suo modello base.
    var repo: String { scegli("mlx-community/Qwen3.5-2B-4bit", "mlx-community/Qwen3.5-4B-MLX-4bit", "prism-ml/Ternary-Bonsai-2-9B-mlx-2bit") }
    var revisione: String {
        scegli("674aaa7240b91e8012fcad5d791b7dfe5ba90207", "32f3e8ecf65426fc3306969496342d504bfa13f3", "f4e28a59531731c41b6dfac88cf271bd58f0a287")
    }
    /// Il modello da cui parte l'addestramento sul Mac.
    var originale: String { "Qwen/Qwen3.5-" + rawValue }

    /// Byte dei pesi del testo, sommati dall'intestazione di model.safetensors (tutto cio' che inizia con
    /// "language_model."). La parte che guarda le immagini nel testo non viene letta.
    var pesiTesto: Int64 { scegli(1_059_315_904, 2_367_118_848, 2_549_958_656) }

    // da config.json (text_config)
    fileprivate var strati: Int { self == .q2b ? 24 : 32 }
    fileprivate var stratiAttenzione: Int { strati / 4 }          // full_attention_interval = 4
    fileprivate var testeKV: Int { self == .q2b ? 2 : 4 }
    fileprivate var testeValore: Int { self == .q2b ? 16 : 32 }
    fileprivate var nascosto: Int { scegli(2048, 2560, 4096) }
    fileprivate var intermedio: Int { scegli(6144, 9216, 12288) }
    fileprivate var valore: Int { testeValore * 128 }
    fileprivate var convoluzione: Int { 2 * 16 * 128 + valore }

    /// Memoria del contesto per ogni token: solo gli strati di attenzione (chiavi + valori, bfloat16, 256 per testa).
    var kvPerToken: Int64 { Int64(stratiAttenzione * 2 * testeKV * 256 * 2) }
    /// Stato ricorrente degli altri strati: fisso, non cresce col testo (matrice in float32 + 3 passi di convoluzione).
    var statoFisso: Int64 { Int64((strati - stratiAttenzione) * (testeValore * 128 * 128 * 4 + 3 * convoluzione * 2)) }
    /// STIMA dello spazio di lavoro per ogni token letto insieme: i tensori intermedi piu' grandi, per due blocchi in volo.
    /// Il 9B ruota i dati prima di ogni strato, in float32.
    var lavoroPerToken: Int64 {
        Int64((2 * convoluzione + 4 * valore + 3 * intermedio + 4 * nascosto) * 2 * 2 + (self == .q9b ? (nascosto + intermedio) * 4 * 2 : 0))
    }
}

let MiB: Int64 = 1_048_576

/// Quanta memoria serve, voce per voce.
struct BudgetMemoria: Equatable, Sendable {
    var pesi, adattatore, contesto, lavoro, cacheMLX, prefissi, tokenizer, margine: Int64

    /// Sotto questa cifra non si prova nemmeno. Senza prefissi pronti (sono un di piu') e con meta' margine.
    var minimo: Int64 { pesi + adattatore + contesto + lavoro + cacheMLX + tokenizer + margine / 2 }
    /// Per tenere un modello gia' caricato: vocabolario e crescita dell'app sono gia' stati tolti dalla memoria libera.
    /// Senza questa differenza, vicino alla soglia si ricaricherebbe a ogni risposta.
    var daCaricato: Int64 { pesi + adattatore + contesto + lavoro + cacheMLX }
    /// Quanto deve esserci perche' l'app scelga da sola questo modello.
    var comodo: Int64 { pesi + adattatore + contesto + lavoro + cacheMLX + prefissi + tokenizer + margine }

    /// `token`: domanda + risposta. Negli esempi del progetto: fino a 1.750 token di domanda e 220 di risposta.
    static func calcola(_ t: ModelTier, regime r: Regime, adattatore: Int64, token: Int = 4096, pesi: Int64? = nil) -> BudgetMemoria {
        BudgetMemoria(pesi: pesi ?? t.pesiTesto, adattatore: adattatore,
                      contesto: Int64(token) * t.kvPerToken + t.statoFisso,
                      lavoro: Int64(r.passoLettura) * t.lavoroPerToken,
                      cacheMLX: Int64(r.cacheMB) * MiB, prefissi: r.byteGia(t),
                      tokenizer: 150 * MiB,                      // stima: 248.000 parole con le loro regole
                      margine: (t == .q2b ? 200 : 350) * MiB)    // l'app cresce: browser, foto, sistema
    }
}

// MARK: - modi, calore, batteria

enum ModoPrestazioni: String, Codable, CaseIterable, Sendable {
    case automatico, massima, fresco
    var nome: String {
        switch self {
        case .automatico: "Automatico"
        case .massima: "Massima velocità"
        case .fresco: "Fresco e batteria"
        }
    }
    var spiegazione: String {
        switch self {
        case .automatico: "In chat risponde subito. Mentre fa un video tiene un ritmo regolare fin dall'inizio, e rallenta se scalda, se e' in carica o in risparmio energetico."
        case .massima: "Niente pause finche' il telefono non scalda davvero: a calore serio rallenta molto, a calore critico si ferma. Scalda e consuma di piu'."
        case .fresco: "Fa pause piu' lunghe: i video ci mettono di piu', il telefono lavora piu' tranquillo. Il modello resta quello scelto sopra."
        }
    }
}

/// Come ProcessInfo.ThermalState, ma ordinabile e provabile.
enum Calore: Int, Codable, Comparable, Sendable {
    case normale, tiepido, caldo, critico
    static func < (a: Calore, b: Calore) -> Bool { a.rawValue < b.rawValue }
    var nome: String { ["normale", "tiepido", "caldo", "critico"][rawValue] }
}

/// Come far lavorare il chip adesso. Non sceglie il modello. Nell'app la pausa la decide Ritmo (Store/Ritmo.swift).
struct Regime: Equatable, Sendable {
    /// token letti insieme (la libreria di suo usa 512)
    var passoLettura: Int
    /// memoria di appoggio che MLX tiene da parte
    var cacheMB: Int
    /// frazione del tempo in cui il chip si riposa mentre scrive
    var pausa: Double
    /// tiene i pesi fissi in memoria per il chip grafico mentre lavora
    var memoriaFissa: Bool

    static func adesso(_ m: ModoPrestazioni, _ c: Calore, risparmio: Bool) -> Regime {
        switch m {
        case .massima:
            return Regime(passoLettura: c < .critico ? 1024 : 256, cacheMB: 128, pausa: c < .critico ? 0 : 0.4,
                          memoriaFissa: c < .critico)
        case .fresco:
            return Regime(passoLettura: 256, cacheMB: 64, pausa: c < .caldo ? 0.25 : 0.5, memoriaFissa: false)
        case .automatico:
            let piano = risparmio || c >= .caldo
            return Regime(passoLettura: piano ? 256 : 512, cacheMB: 64, pausa: c == .critico ? 0.5 : (piano ? 0.2 : 0),
                          memoriaFissa: false)
        }
    }

    /// Spazio per le istruzioni gia' lette (vedi PrefissiInMemoria): circa due serie di istruzioni.
    func byteGia(_ t: ModelTier) -> Int64 { (t == .q2b ? 80 : 176) * MiB }
}

// MARK: - quale modello

struct DecisioneModello: Equatable, Sendable {
    let livello: ModelTier
    let motivo: String
}

enum SceltaModello {
    struct Dati: Sendable {
        /// byte che iOS concede ancora all'app, contati come se nessun modello fosse caricato. 0 = non si sa.
        var liberi: Int64
        var sulTelefono: Set<ModelTier>
        /// nil = automatico
        var aMano: ModelTier?
        var regime: Regime
        /// peso degli adattatori da usare
        var adattatori: [ModelTier: Int64] = [:]
        /// un modello nostro dentro l'app: in automatico scrive lui, anche se ce n'e' uno piu' grande
        var nostro: ModelTier?
        /// peso vero, se non e' quello del modello base (un modello nostro dentro l'app)
        var pesi: [ModelTier: Int64] = [:]
        /// l'app si e' chiusa di colpo con un modello grande, o la memoria e' finita: si resta sul 2B
        var bloccato: String?
        /// modello gia' in memoria: cambiarlo costa un caricamento
        var caricato: ModelTier?
        /// gruppo di passi semplici in fondo a un lavoro (PassoAI.semplice): in automatico lo fa il 2B
        var semplice = false
        /// quel gruppo e' in corso: chi chiede altro nel frattempo (la chat) usa il modello gia' in memoria, senza due caricamenti a messaggio
        var gruppoSemplice = false
    }

    /// Il modello che scrive di solito, senza guardare la memoria di questo momento: la risposta non deve ballare da un minuto all'altro.
    /// Serve al Mac, che addestra solo se sa addestrare proprio quello.
    static func abituale(sulTelefono: Set<ModelTier>, aMano: ModelTier?, nostro: ModelTier?, bloccato: Bool) -> ModelTier {
        if let m = aMano { return m }
        if let n = nostro, sulTelefono.contains(n), n == .q2b || !bloccato { return n }
        return bloccato ? .q2b : ModelTier.grandi.first(where: sulTelefono.contains) ?? .q2b
    }

    /// nil = non c'e' nessun modello che entra (o nessuno sul telefono).
    static func decidi(_ d: Dati) -> DecisioneModello? {
        func budget(_ t: ModelTier) -> BudgetMemoria { .calcola(t, regime: d.regime, adattatore: d.adattatori[t] ?? 0, pesi: d.pesi[t]) }
        func gb(_ b: Int64) -> String { String(format: "%.1f GB", Double(b) / 1_073_741_824) }
        let piccolo = d.sulTelefono.contains(.q2b)
        let grandi = ModelTier.grandi.filter(d.sulTelefono.contains)
        guard piccolo || !grandi.isEmpty else { return nil }

        /// Il 2B, se c'e' ed entra. Con la memoria sconosciuta si prova lo stesso: e' il piu' leggero che abbiamo.
        func leggero(_ perche: String) -> DecisioneModello? {
            guard piccolo, d.liberi <= 0 || d.caricato == .q2b || d.liberi >= budget(.q2b).minimo else { return nil }
            return DecisioneModello(livello: .q2b, motivo: perche)
        }

        if d.aMano == nil, let n = d.nostro, d.sulTelefono.contains(n) {
            let b = budget(n), perche = "E' il modello fatto apposta per i tuoi video, dentro l'app."
            if n == .q2b { if let l = leggero(perche) { return l } }
            else if d.bloccato == nil, d.liberi >= (d.caricato == n ? b.daCaricato : b.minimo) { return DecisioneModello(livello: n, motivo: perche) }
        }
        if let m = d.aMano, !d.sulTelefono.contains(m), grandi.isEmpty { return leggero("Hai scelto il \(m.rawValue) ma non e' ancora scaricato: intanto uso il 2B.") }
        if grandi.isEmpty { return leggero("E' il modello scaricato sul telefono.") }
        if let b = d.bloccato { return leggero("Uso il 2B per sicurezza: \(b).") }
        if d.aMano == .q2b, piccolo { return leggero("L'hai scelto tu.") }
        guard d.liberi > 0 else { return leggero("Non riesco a misurare la memoria concessa da iOS: resto sul modello sicuro.") }

        let mano = d.aMano.flatMap { grandi.contains($0) ? $0 : nil }
        let inUso = d.caricato.flatMap { grandi.contains($0) ? $0 : nil }
        // il calore non cambia mai modello: rallenta e basta
        if mano == nil, d.semplice || (d.gruppoSemplice && inUso == nil), let l = leggero("Passi semplici (traduzioni): li fa il 2B, che lavora di meno.") { return l }

        // scelto a mano: solo quello. Altrimenti quello gia' in memoria (cambiarlo costa), poi dal migliore in giu'.
        let candidati: [ModelTier]
        if let mano { candidati = [mano] } else { candidati = grandi.filter { $0 == inUso } + grandi.filter { $0 != inUso } }
        var perche = ""
        for t in candidati {
            let b = budget(t)
            let soglia = d.caricato == t ? b.daCaricato : (mano == t || !piccolo ? b.minimo : b.comodo)
            if d.liberi >= soglia {
                return DecisioneModello(livello: t, motivo: mano == t
                    ? "L'hai scelto tu e la memoria basta (\(gb(d.liberi)) concessi)."
                    : "iOS concede \(gb(d.liberi)) e il \(t.rawValue) ne vuole circa \(gb(soglia)): uso il migliore che ci sta.")
            }
            perche = "Il \(t.rawValue) vuole circa \(gb(soglia)) e iOS ne concede \(gb(d.liberi)): uso il 2B."
        }
        return leggero(perche)
    }
}

// MARK: - se l'app si chiude di colpo

/// Prima di un lavoro con un modello grande si lascia un segno su file; a lavoro finito si toglie. Se all'avvio il segno c'e' ancora,
/// l'app e' stata chiusa di colpo in quel momento (di solito iOS, per la memoria).
struct SegnoLavoro: Codable, Equatable, Sendable {
    var livello: ModelTier
    var fase: String
    var quando: Date
    /// l'app non era davanti: la chiusura e' quasi certamente normale (iOS o l'utente)
    var sfondo: Bool
}

struct StatoCadute: Codable, Equatable, Sendable {
    var bloccato: String?
    var inSfondo = 0

    /// Una chiusura con l'app davanti basta per tornare al 2B; nello sfondo ne servono due di fila.
    func dopoAvvio(_ s: SegnoLavoro?) -> StatoCadute {
        guard let s, s.livello != .q2b else { return self }
        var n = self
        if s.sfondo {
            n.inSfondo += 1
            guard n.inSfondo >= 2 else { return n }
        }
        n.inSfondo = 0
        n.bloccato = "l'ultima volta l'app si e' chiusa mentre il \(s.livello.rawValue) \(s.fase)"
        return n
    }
}

// MARK: - adattatori

enum BaseAdattatore {
    /// Per quale modello base e' fatto un adattatore; nil = nessuno dei nostri, quindi non si usa mai.
    /// Senza "base" e' uno dei primi, di quando esisteva solo il 2B (le misure si controllano comunque).
    /// La revisione si confronta con quella dei pesi MLX; per l'id originale di Qwen non c'e' con cosa confrontarla.
    static func livello(base: String?, revisione: String?) -> ModelTier? {
        guard let b = base?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !b.isEmpty else { return .q2b }
        for t in ModelTier.allCases where t.impara {
            if b == t.originale.lowercased() { return t }
            if b == t.repo.lowercased() {
                guard let r = revisione, !r.isEmpty else { return t }
                return r == t.revisione ? t : nil
            }
        }
        return nil
    }
}

// MARK: - istruzioni gia' lette

enum PianoPrefissi {
    static let minimo = 48
    /// Una domanda lunga si rilegge spesso uguale con qualcosa in fondo ("rifallo, ecco i difetti"): da qui in su conviene fotografare anche lei.
    static let lunga = 256

    static func comune(_ a: [Int], _ b: [Int]) -> Int {
        var i = 0
        let n = min(a.count, b.count)
        while i < n, a[i] == b[i] { i += 1 }
        return i
    }

    /// Dove fermarsi a fotografare la memoria mentre si legge `prompt`: alla fine delle istruzioni e dove finisce la parte
    /// uguale a una domanda recente. Con `fissa` (nella chat le istruzioni finiscono con lo stato dell'app, che cambia) solo li':
    /// una foto della chat sono circa 137 MiB, due non ci stanno e la seconda butterebbe via quella buona. Lo stato e la domanda si rileggono, sono corti.
    /// Lo stato ricorrente di Qwen3.5 non si puo' riavvolgere: la foto va fatta esattamente nel punto giusto.
    static func confini(_ prompt: [Int], fineIstruzioni: Int?, recenti: [[Int]], gia: Int, fissa: Int? = nil, fineDomanda: Int? = nil) -> [Int] {
        var c: Set<Int> = []
        if let f = fissa ?? fineIstruzioni { c.insert(f) }
        if fissa == nil, let m = recenti.map({ comune($0, prompt) }).max() { c.insert(m) }
        var out: [Int] = []
        for x in c.sorted() where x < prompt.count && x - (out.last ?? gia) >= minimo { out.append(x) }
        // nella chat no: le sue foto riempiono gia' tutto lo spazio
        if fissa == nil, let d = fineDomanda, d < prompt.count, d - (out.last ?? gia) >= lunga { out.append(d) }
        return out
    }
}

// MARK: - quando la risposta e' finita

/// Se la risposta e' un JSON, dopo l'ultima parentesi non serve altro: ci si ferma li'. Il testo normale passa intero.
struct FineJSON {
    private enum Stato { case attesa, dentro, testo, finito }
    private var stato = Stato.attesa
    private var livello = 0
    private var virgolette = false
    private var barra = false
    private var inizio = ""

    var finito: Bool { stato == .finito }

    /// Restituisce la parte di `pezzo` da tenere.
    mutating func aggiungi(_ pezzo: String) -> String {
        guard stato != .testo else { return pezzo }
        var tieni = ""
        for c in pezzo {
            if stato == .finito { break }
            tieni.append(c)
            if stato == .attesa {
                if c == "{" {   // non "[": le risposte con le fonti possono iniziare con [1]
                    stato = .dentro
                    livello = 1
                } else if !c.isWhitespace {
                    // solo l'apertura di un blocco di codice puo' venire prima del JSON
                    inizio.append(c)
                    if !"```json".hasPrefix(inizio) { stato = .testo; return pezzo }
                }
                continue
            }
            if barra { barra = false; continue }
            if virgolette {
                if c == "\\" { barra = true } else if c == "\"" { virgolette = false }
                continue
            }
            switch c {
            case "\"": virgolette = true
            case "{", "[": livello += 1
            case "}", "]":
                livello -= 1
                if livello == 0 { stato = .finito }
            default: break
            }
        }
        return tieni
    }
}
