import Foundation

// Scelta del modello, conto della memoria e regole di sicurezza. Solo logica: niente MLX e niente schermate, cosi'
// si prova da sola (tools/prove/main.swift, eseguito a ogni verifica prima di compilare l'app).

/// I due modelli base dell'app. Il 2B c'e' sempre ed e' il paracadute; il 4B si scarica se il telefono lo regge.
enum ModelTier: String, Codable, CaseIterable, Sendable {
    case q2b = "2B", q4b = "4B"

    var nome: String { "Qwen3.5 " + rawValue }
    /// Identita' esatta dei pesi: un adattatore vale solo per il suo modello base.
    var repo: String { self == .q2b ? "mlx-community/Qwen3.5-2B-4bit" : "mlx-community/Qwen3.5-4B-MLX-4bit" }
    var revisione: String { self == .q2b ? "674aaa7240b91e8012fcad5d791b7dfe5ba90207" : "32f3e8ecf65426fc3306969496342d504bfa13f3" }
    var originale: String { "Qwen/Qwen3.5-" + rawValue }

    /// Byte dei pesi del testo, sommati dall'intestazione di model.safetensors (tutto cio' che inizia con
    /// "language_model."). La parte che guarda le immagini nel testo non viene letta.
    var pesiTesto: Int64 { self == .q2b ? 1_059_315_904 : 2_367_118_848 }

    // da config.json (text_config)
    fileprivate var strati: Int { self == .q2b ? 24 : 32 }
    fileprivate var stratiAttenzione: Int { strati / 4 }          // full_attention_interval = 4
    fileprivate var testeKV: Int { self == .q2b ? 2 : 4 }
    fileprivate var testeValore: Int { self == .q2b ? 16 : 32 }
    fileprivate var nascosto: Int { self == .q2b ? 2048 : 2560 }
    fileprivate var intermedio: Int { self == .q2b ? 6144 : 9216 }
    fileprivate var valore: Int { testeValore * 128 }
    fileprivate var convoluzione: Int { 2 * 16 * 128 + valore }

    /// Memoria del contesto per ogni token: solo gli strati di attenzione (chiavi + valori, bfloat16, 256 per testa).
    var kvPerToken: Int64 { Int64(stratiAttenzione * 2 * testeKV * 256 * 2) }
    /// Stato ricorrente degli altri strati: fisso, non cresce col testo (matrice in float32 + 3 passi di convoluzione).
    var statoFisso: Int64 { Int64((strati - stratiAttenzione) * (testeValore * 128 * 128 * 4 + 3 * convoluzione * 2)) }
    /// STIMA dello spazio di lavoro per ogni token letto insieme: i tensori intermedi piu' grandi, per due blocchi in volo.
    var lavoroPerToken: Int64 { Int64((2 * convoluzione + 4 * valore + 3 * intermedio + 4 * nascosto) * 2 * 2) }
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
    static func calcola(_ t: ModelTier, regime r: Regime, adattatore: Int64, token: Int = 4096) -> BudgetMemoria {
        BudgetMemoria(pesi: t.pesiTesto, adattatore: adattatore,
                      contesto: Int64(token) * t.kvPerToken + t.statoFisso,
                      lavoro: Int64(r.passoLettura) * t.lavoroPerToken,
                      cacheMLX: Int64(r.cacheMB) * MiB, prefissi: r.byteGia(t),
                      tokenizer: 150 * MiB,                      // stima: 248.000 parole con le loro regole
                      margine: (t == .q4b ? 350 : 200) * MiB)    // l'app cresce: browser, foto, sistema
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
        case .automatico: "Usa il chip a pieno finche' il telefono e' fresco e rallenta da solo se scalda o se attivi il risparmio energetico."
        case .massima: "Niente pause finche' iOS non segnala un calore critico. Scalda e consuma di piu'."
        case .fresco: "Usa il modello leggero e fa piccole pause: risposte piu' lente, telefono piu' fresco."
        }
    }
}

/// Come ProcessInfo.ThermalState, ma ordinabile e provabile.
enum Calore: Int, Codable, Comparable, Sendable {
    case normale, tiepido, caldo, critico
    static func < (a: Calore, b: Calore) -> Bool { a.rawValue < b.rawValue }
    var nome: String { ["normale", "tiepido", "caldo", "critico"][rawValue] }
}

/// Come far lavorare il chip adesso.
struct Regime: Equatable, Sendable {
    /// token letti insieme (la libreria di suo usa 512)
    var passoLettura: Int
    /// memoria di appoggio che MLX tiene da parte
    var cacheMB: Int
    /// frazione del tempo in cui il chip si riposa mentre scrive
    var pausa: Double
    /// se il caldo o la batteria consigliano il modello leggero
    var preferisce2B: Bool
    /// tiene i pesi fissi in memoria per il chip grafico mentre lavora
    var memoriaFissa: Bool

    static func adesso(_ m: ModoPrestazioni, _ c: Calore, risparmio: Bool) -> Regime {
        switch m {
        case .massima:
            return Regime(passoLettura: c < .critico ? 1024 : 256, cacheMB: 128, pausa: c < .critico ? 0 : 0.4,
                          preferisce2B: c == .critico, memoriaFissa: c < .critico)
        case .fresco:
            return Regime(passoLettura: 256, cacheMB: 64, pausa: c < .caldo ? 0.25 : 0.5, preferisce2B: true, memoriaFissa: false)
        case .automatico:
            let piano = risparmio || c >= .caldo
            return Regime(passoLettura: piano ? 256 : 512, cacheMB: 64, pausa: c == .critico ? 0.5 : (piano ? 0.2 : 0),
                          preferisce2B: piano, memoriaFissa: false)
        }
    }

    /// Spazio per le istruzioni gia' lette (vedi PrefissiInMemoria): circa due serie di istruzioni.
    func byteGia(_ t: ModelTier) -> Int64 { (t == .q4b ? 176 : 80) * MiB }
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
        /// l'app si e' chiusa di colpo col 4B, o la memoria e' finita
        var bloccato: String?
        /// modello gia' in memoria: non si cambia per il solo calore (ricaricare scalda di piu')
        var caricato: ModelTier?
    }

    /// nil = non c'e' nessun modello che entra (o nessuno sul telefono).
    static func decidi(_ d: Dati) -> DecisioneModello? {
        func budget(_ t: ModelTier) -> BudgetMemoria { .calcola(t, regime: d.regime, adattatore: d.adattatori[t] ?? 0) }
        func gb(_ b: Int64) -> String { String(format: "%.1f GB", Double(b) / 1_073_741_824) }
        let piccolo = d.sulTelefono.contains(.q2b)
        let grande = d.sulTelefono.contains(.q4b)
        guard piccolo || grande else { return nil }

        /// Il 2B, se c'e' ed entra. Con la memoria sconosciuta si prova lo stesso: e' il piu' leggero che abbiamo.
        func leggero(_ perche: String) -> DecisioneModello? {
            guard piccolo, d.liberi <= 0 || d.caricato == .q2b || d.liberi >= budget(.q2b).minimo else { return nil }
            return DecisioneModello(livello: .q2b, motivo: perche)
        }

        guard grande else {
            return leggero(d.aMano == .q4b ? "Hai scelto il 4B ma non e' ancora scaricato: intanto uso il 2B."
                                           : "E' il modello scaricato sul telefono.")
        }
        if let b = d.bloccato { return leggero("Uso il 2B per sicurezza: \(b).") }
        if d.aMano == .q2b, piccolo { return leggero("L'hai scelto tu.") }

        let serve = budget(.q4b)
        guard d.liberi > 0 else { return leggero("Non riesco a misurare la memoria concessa da iOS: resto sul modello sicuro.") }
        let soglia = d.caricato == .q4b ? serve.daCaricato : (d.aMano == .q4b || !piccolo ? serve.minimo : serve.comodo)
        guard d.liberi >= soglia else {
            return leggero("Il 4B vuole circa \(gb(soglia)) e iOS ne concede \(gb(d.liberi)): uso il 2B.")
        }
        if d.aMano == .q4b { return DecisioneModello(livello: .q4b, motivo: "L'hai scelto tu e la memoria basta (\(gb(d.liberi)) concessi).") }
        if d.regime.preferisce2B, d.caricato != .q4b, let l = leggero("Il telefono e' caldo, in risparmio energetico o in modo Fresco: uso il modello leggero.") {
            return l
        }
        return DecisioneModello(livello: .q4b, motivo: "iOS concede \(gb(d.liberi)) e il 4B ne vuole circa \(gb(soglia)): uso il modello migliore.")
    }
}

// MARK: - se l'app si chiude di colpo

/// Prima di un lavoro col 4B si lascia un segno su file; a lavoro finito si toglie. Se all'avvio il segno c'e' ancora,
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
        guard let s, s.livello == .q4b else { return self }
        var n = self
        if s.sfondo {
            n.inSfondo += 1
            guard n.inSfondo >= 2 else { return n }
        }
        n.inSfondo = 0
        n.bloccato = "l'ultima volta l'app si e' chiusa mentre il 4B \(s.fase)"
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
        for t in ModelTier.allCases {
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

    static func comune(_ a: [Int], _ b: [Int]) -> Int {
        var i = 0
        let n = min(a.count, b.count)
        while i < n, a[i] == b[i] { i += 1 }
        return i
    }

    /// Dove fermarsi a fotografare la memoria mentre si legge `prompt`: alla fine delle istruzioni e dove finisce la parte
    /// uguale a una domanda recente (nella chat le istruzioni finiscono con lo stato dell'app, che cambia).
    /// Lo stato ricorrente di Qwen3.5 non si puo' riavvolgere: la foto va fatta esattamente nel punto giusto.
    static func confini(_ prompt: [Int], fineIstruzioni: Int?, recenti: [[Int]], gia: Int) -> [Int] {
        var c: Set<Int> = []
        if let f = fineIstruzioni { c.insert(f) }
        if let m = recenti.map({ comune($0, prompt) }).max() { c.insert(m) }
        var out: [Int] = []
        for x in c.sorted() where x < prompt.count && x - (out.last ?? gia) >= minimo { out.append(x) }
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
