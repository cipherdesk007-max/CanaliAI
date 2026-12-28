import Foundation

// Lavori per il Mac collegato col cavo: formato dei file, controlli e decisioni. Solo Foundation, cosi' lo stesso codice
// si compila e si prova anche su Linux (training/pc/tests/telefono_swift). Il documento e' training/pc/studio/PROTOCOLLO.md.
//
//   Documents/lavori-mac/mac.json                 Mac -> app   chi e' il Mac e cosa sa fare; riscritto di continuo (battito)
//   Documents/lavori-mac/scena/<impronta>/        app -> Mac   index.html e scene.bundle.js di QUESTA app: stesso aspetto
//   Documents/lavori-mac/<id>/lavoro.json         app -> Mac   il lavoro; la cartella compare tutta insieme
//   Documents/lavori-mac/<id>/presa.json          Mac -> app   "lo faccio io"
//   Documents/lavori-mac/<id>/stato.json          Mac -> app   avanzamento
//   Documents/lavori-mac/<id>/anteprima.jpg       Mac -> app   ultimo fotogramma, piccolo
//   Documents/lavori-mac/<id>/consegna/           Mac -> app   esito.json + file finiti; la cartella compare tutta insieme
//   Documents/lavori-mac/<id>/ritirato.json       app -> Mac   "ci penso io": da qui in poi la consegna non vale piu'
//
// Chi decide e' sempre l'app: un lavoro diventa video una volta sola, quando l'app importa la consegna o quando lo ritira.

enum MacProtocollo {
    static let versione = 1
    static let cartella = "lavori-mac"
    /// Il Mac riscrive mac.json almeno ogni 10 s: oltre questo tempo il cavo e' staccato (o il Mac e' spento).
    static let macVivo: TimeInterval = 30
    /// Con un lavoro in mano si aspetta un po' di piu', per un cavo mosso per sbaglio.
    static let lavoroVivo: TimeInterval = 60
    /// Il Mac c'e' ma non prende il lavoro.
    static let attesaPresa: TimeInterval = 90
    /// Il Mac c'e' ma il lavoro non avanza.
    static let fermo: TimeInterval = 12 * 60

    static func idValido(_ s: String) -> Bool { UUID(uuidString: s) != nil && s == s.uppercased() && s.count == 36 }
}

/// Cosa sa fare il Mac adesso (mac.json).
struct MacPresenza: Codable, Equatable {
    struct Video: Codable, Equatable {
        var pronto: Bool
        /// Secondi di lavoro per ogni secondo di video finito, misurati su quel Mac; nil = non ancora misurato.
        var secondi_per_secondo: Double?
        /// Secondi fissi per ogni video (avvio, voce, unione).
        var secondi_fissi: Double?
        /// Secondi per copiare nell'iPhone un secondo di video, misurati su questo cavo.
        var cavo_secondi_per_secondo: Double?
        var motivo: String?
    }
    struct Testo: Codable, Equatable {
        var pronto: Bool
        var modello: String?
        /// Caratteri di risposta al secondo su una domanda tipo, lettura della domanda compresa.
        var caratteri_al_secondo: Double?
        var motivo: String?
    }
    /// Il Mac sa fare un pezzo di video insieme al telefono (LavoriInsieme.swift). nil = programma vecchio.
    struct Atti: Codable, Equatable {
        var pronto: Bool
        var ms_fotogramma: Double?
        /// Programma, Chrome e scheda grafica: se cambia si rifa' la prova delle immagini uguali.
        var versione: String
        var motivo: String?
        /// Sa disegnare gli Short del giro nuovo (scena.json). nil = programma da aggiornare.
        var giro: Bool? = nil
    }
    /// Sa rileggere una scheda (la seconda AI). nil = programma vecchio: non gli si manda niente e l'iPhone fa da solo.
    struct Revisore: Codable, Equatable {
        var pronto: Bool
        var modello: String?
        /// Quanto ci mette, piu' o meno.
        var secondi: Double?
        var motivo: String?
    }
    var v: Int
    var mac: String
    var video: Video
    var testo: Testo
    var occupato: String?
    /// Video che il Mac ha ancora da finire, quello in corso compreso (facoltativo: i programmi vecchi non lo scrivono).
    var in_coda: Int? = nil
    var atti: Atti? = nil
    var revisore: Revisore? = nil
}

struct MacStato: Codable, Equatable {
    var v: Int
    var id: String
    /// in_coda | copione | voce | audio | immagini | unione | consegna | errore
    var fase: String
    var progresso: Double?
    var mancano_s: Double?
    var dettaglio: String?
}

struct MacEsito: Codable, Equatable {
    struct File: Codable, Equatable { var nome: String; var byte: Int; var sha256: String }
    struct Video: Codable, Equatable {
        var durate: [Double]
        var parlato: [Double]
        var parole: [[Double]?]
        var firma: String?
        var lufs: Double?
        var secondi_lavoro: Double?
    }
    struct Testo: Codable, Equatable { var risposta: String; var modello: String?; var secondi: Double? }
    var v: Int
    var id: String
    var tipo: String
    var file: [File]
    var video: Video?
    struct Revisione: Codable, Equatable { var problemi: [RilievoMac]; var modello: String?; var secondi: Double? }
    var testo: Testo?
    var revisione: Revisione? = nil
}

/// Un problema grosso trovato dal Mac rileggendo la scheda. `dove`: una frase o una figura. Niente `correzione` = non ne ha una affidabile.
struct RilievoMac: Codable, Equatable, Sendable { var dove: String; var tipo: String; var problema: String; var correzione: String? = nil }

/// Quando chiedere al Mac di rileggere, e quanto aspettarlo. Il disegno viene prima: se il Mac ha altro da fare non si chiede.
enum MacRevisore {
    /// Secondi in tutto. Partono quando l'iPhone comincia a disegnare le figure, quindi di solito non si aspetta tanto.
    static let tetto: Double = 150
    /// Il Mac c'e' ma non prende il lavoro.
    static let presa: Double = 20

    static func conviene(_ m: MacPresenza?) -> Bool {
        guard let m, m.occupato == nil, (m.in_coda ?? 0) == 0, let r = m.revisore, r.pronto else { return false }
        return (r.secondi ?? 0) <= tetto
    }
    /// Solo rilievi su cose che ci sono davvero, uno per cosa.
    static func buoni(_ p: [RilievoMac], di r: MacLavoro.Revisione) -> [RilievoMac] {
        var liberi = Set(r.frasi.flatMap { [$0.id] + $0.figure.map(\.id) })
        return p.compactMap { x in
            let che = x.problema.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !che.isEmpty, liberi.remove(x.dove) != nil else { return nil }
            let c = x.correzione?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return RilievoMac(dove: x.dove, tipo: x.tipo, problema: String(che.prefix(200)), correzione: c.isEmpty || c.count > 600 ? nil : c)
        }
    }
}

/// Quello che serve per rifare l'audio sul Mac senza ripetere le regole di lettura: battute gia' divise in pezzi "da leggere".
struct MacAudio: Codable, Equatable {
    struct Pezzo: Codable, Equatable {
        var testo: String
        /// [indice della parola nel sottotitolo, posizione UTF-16 nel testo del pezzo]
        var parole: [[Int]]
        var segno: String?
    }
    struct Battuta: Codable, Equatable {
        var parole: Int
        var ritmo: Double        // parole al minuto
        var pezzi: [Pezzo]
    }
    /// Voce naturale da usare ("F2F5", "M1"...): la stessa che userebbe l'iPhone.
    var voce: String
    var lingua: String
    var musica: Bool
    var seme: Int
    var look: String?
    var mood: String
    var evita: String?
    var attacco: Double
    var minimo: Double
    var stili: [String]
    var conTitolo: [Bool]
    var capitoli: [Int?]
    var battute: [Battuta]
    /// Scene d'azione (nil nei video senza): servono ai suoni dei colpi.
    var duelli: [DuelScene?]? = nil

    init(_ q: NarrationRequest) {
        voce = q.voiceId.replacingOccurrences(of: "supertonic:", with: "")
        let m = AudioPipeline.mood(q.mood, seed: q.seed)
        lingua = q.language; musica = q.music; seme = q.seed; look = q.look; mood = m.rawValue; evita = q.avoidSignature
        attacco = RuleBook.speechLead; minimo = RuleBook.minShot
        stili = q.styles; conTitolo = q.hasTitle; capitoli = q.chapters
        if q.duels.contains(where: { $0 != nil }) { duelli = q.duels }
        battute = q.lines.enumerated().map { i, raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let tokens = SpeechText.tokens(line, language: q.language)
            return Battuta(parole: tokens.count, ritmo: AudioPipeline.options(q, mood: m, line: i).wordsPerMinute,
                           pezzi: SpeechText.segments(tokens).map { s in
                Pezzo(testo: s.text, parole: s.words.map { [$0.token, $0.offset] }, segno: s.endMark.map(String.init))
            })
        }
    }
}

struct MacLavoro: Codable {
    /// Le regole del canale che servono a fare il video. Niente account, email o chiavi: non escono mai dall'app.
    struct Canale: Codable {
        var titolo: String, nicchia: String, tono: String, lingua: String
        var richieste: String?
        var lezioni: [String]
        init(_ c: Channel) { titolo = c.title; nicchia = c.niche; tono = c.tone; lingua = c.language; richieste = c.brief; lezioni = c.lessons }
    }
    struct Video: Codable {
        var progetto: VideoProject
        var canale: Canale
        var formato: String
        var spec: SceneSpec
        var audio: MacAudio
        /// Impronta della scena da usare (cartella scena/<impronta>).
        var scena: String
    }
    struct Testo: Codable { var system: String; var prompt: String; var massimo: Int; var temperatura: Double }
    /// La scheda da rileggere: frasi e, a parole, che cosa si vede in ogni figura.
    struct Revisione: Codable, Sendable {
        struct Figura: Codable, Sendable { var id: String, mostra: String }
        struct Frase: Codable, Sendable { var id: String, testo: String, figure: [Figura] }
        var domanda: String, secondi: Double, frasi: [Frase]
    }
    var v = MacProtocollo.versione
    var id = UUID().uuidString
    var tipo: String
    var creato = Date().timeIntervalSince1970
    var video: Video? = nil
    var testo: Testo? = nil
    var revisione: Revisione? = nil

    static func revisione(_ r: Revisione) -> MacLavoro { MacLavoro(tipo: "revisione", revisione: r) }
    static func video(_ p: VideoProject, canale: Channel, audio: NarrationRequest, scena: String) -> MacLavoro {
        var pulito = p
        pulito.prompts = [:]        // servono solo all'addestramento, che li prende dai dati dell'app
        return MacLavoro(tipo: "video", video: Video(progetto: pulito, canale: Canale(canale), formato: p.format.rawValue,
                                                     spec: SceneSpec(project: p), audio: MacAudio(audio), scena: scena))
    }
    static func testo(system: String, prompt: String) -> MacLavoro {
        // stessi valori di MLXEngine.complete
        MacLavoro(tipo: "testo", testo: Testo(system: system, prompt: prompt, massimo: 1500, temperatura: 0.7))
    }
}

/// I file sul telefono. Ogni scrittura e' atomica: il Mac vede il file intero o niente.
struct MacCartella {
    let radice: URL       // Documents/lavori-mac
    private var fm: FileManager { .default }

    init(documenti: URL) { radice = documenti.appendingPathComponent(MacProtocollo.cartella, isDirectory: true) }

    /// nil se `id` non e' un identificativo scritto da noi: nessun percorso puo' uscire dalla cartella.
    func lavoro(_ id: String) -> URL? { MacProtocollo.idValido(id) ? radice.appendingPathComponent(id, isDirectory: true) : nil }

    /// Secondi dall'ultima scrittura del file. L'orologio e' uno solo, quello del telefono: e' iOS a scrivere quello che manda il Mac.
    func eta(_ u: URL, adesso: Date = Date()) -> TimeInterval? {
        guard let d = (try? fm.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date else { return nil }
        return max(0, adesso.timeIntervalSince(d))
    }
    func leggi<T: Decodable>(_ t: T.Type, _ u: URL) -> T? {
        guard let d = try? Data(contentsOf: u), d.count < 8_000_000 else { return nil }
        return try? JSONDecoder().decode(t, from: d)
    }

    /// Il Mac collegato adesso, oppure nil.
    func presenza(adesso: Date = Date()) -> MacPresenza? {
        let u = radice.appendingPathComponent("mac.json")
        guard let e = eta(u, adesso: adesso), e < MacProtocollo.macVivo, let p = leggi(MacPresenza.self, u), p.v == MacProtocollo.versione else { return nil }
        return p
    }

    // MARK: app -> Mac

    func consegnaAlMac(_ l: MacLavoro) throws {
        guard let dest = lavoro(l.id) else { throw CocoaError(.fileWriteInvalidFileName) }
        let tmp = radice.appendingPathComponent(".\(l.id)", isDirectory: true)
        try? fm.removeItem(at: tmp)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        try JSONEncoder().encode(l).write(to: tmp.appendingPathComponent("lavoro.json"))
        try fm.moveItem(at: tmp, to: dest)
    }

    /// Copia la scena di questa app per il Mac (una volta per versione) e ne restituisce l'impronta.
    func pubblicaScena(_ scena: URL, impronta: (Data) -> String) throws -> String {
        let nomi = ["index.html", "scene.bundle.js"]
        let dati = try nomi.map { try Data(contentsOf: scena.appendingPathComponent($0)) }
        let id = impronta(dati[0] + dati[1])
        let base = radice.appendingPathComponent("scena", isDirectory: true), dest = base.appendingPathComponent(id, isDirectory: true)
        if fm.fileExists(atPath: dest.path) { return id }
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        for vecchia in (try? fm.contentsOfDirectory(atPath: base.path)) ?? [] { try? fm.removeItem(at: base.appendingPathComponent(vecchia)) }
        let tmp = base.appendingPathComponent(".\(id)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        for (n, d) in zip(nomi, dati) { try d.write(to: tmp.appendingPathComponent(n)) }
        try fm.moveItem(at: tmp, to: dest)
        return id
    }

    /// "Ci penso io". Da questo momento una consegna del Mac non vale piu'. false = il Mac aveva gia' consegnato.
    func ritira(_ id: String, motivo: String) -> Bool {
        guard let dir = lavoro(id) else { return true }
        if fm.fileExists(atPath: dir.appendingPathComponent("consegna/esito.json").path) { return false }
        let d = (try? JSONSerialization.data(withJSONObject: ["v": MacProtocollo.versione, "id": id, "motivo": motivo])) ?? Data()
        try? d.write(to: dir.appendingPathComponent("ritirato.json"), options: .atomic)
        return true
    }
    func ritirato(_ id: String) -> Bool { lavoro(id).map { fm.fileExists(atPath: $0.appendingPathComponent("ritirato.json").path) } ?? false }
    /// Toglie il lavoro in un colpo solo: prima cambia nome, cosi' il Mac non vede mai una cartella a meta'.
    func elimina(_ id: String) {
        guard let d = lavoro(id) else { return }
        let via = radice.appendingPathComponent(".tolto-\(id)", isDirectory: true)
        try? fm.removeItem(at: via)
        if (try? fm.moveItem(at: d, to: via)) != nil { try? fm.removeItem(at: via) }
    }
    /// Lavori scritti e non ancora chiusi. Gli avanzi (cartelle senza lavoro.json, copie a meta') si tolgono.
    func aperti() -> [String] {
        var out: [String] = []
        for n in (try? fm.contentsOfDirectory(atPath: radice.path)) ?? [] {
            let u = radice.appendingPathComponent(n)
            if n.hasPrefix(".tolto-") { try? fm.removeItem(at: u) }
            guard MacProtocollo.idValido(n) else { continue }
            if fm.fileExists(atPath: u.appendingPathComponent("lavoro.json").path) { out.append(n) } else { elimina(n) }
        }
        return out
    }

    // MARK: Mac -> app

    func stato(_ id: String) -> MacStato? { lavoro(id).flatMap { leggi(MacStato.self, $0.appendingPathComponent("stato.json")) } }

    enum Mossa: Equatable { case aspetta, importa, faccioIo(String) }

    /// La decisione, guardando solo i file. `attesa`: secondi da quando il lavoro e' stato scritto.
    /// `ferma`: secondi dall'ultimo cambiamento di fase o avanzamento visto da chi aspetta.
    func decidi(_ id: String, attesa: TimeInterval, ferma: TimeInterval, adesso: Date = Date()) -> Mossa {
        guard let dir = lavoro(id), fm.fileExists(atPath: dir.path) else { return .faccioIo("il lavoro non c'è più") }
        if ritirato(id) { return .faccioIo("già ritirato") }
        if fm.fileExists(atPath: dir.appendingPathComponent("consegna/esito.json").path) { return .importa }
        if let s = stato(id), s.fase == "errore" { return .faccioIo(s.dettaglio ?? "il Mac ha avuto un problema") }
        let segni = [eta(dir.appendingPathComponent("stato.json"), adesso: adesso), eta(radice.appendingPathComponent("mac.json"), adesso: adesso)].compactMap { $0 }
        if (segni.min() ?? .infinity) > MacProtocollo.lavoroVivo, attesa > MacProtocollo.macVivo { return .faccioIo(Self.staccato) }
        if !fm.fileExists(atPath: dir.appendingPathComponent("presa.json").path), attesa > MacProtocollo.attesaPresa { return .faccioIo(Self.nonRisponde) }
        if ferma > MacProtocollo.fermo { return .faccioIo(Self.bloccato) }
        return .aspetta
    }

    /// Controlla la consegna: versione, identita', nomi, misure e impronte di ogni file. Niente si usa prima di qui.
    func esito(_ id: String, tipo: String, impronta: (URL) -> String?) throws -> MacEsito {
        struct Sbagliata: LocalizedError { var errorDescription: String? }
        guard let dir = lavoro(id)?.appendingPathComponent("consegna", isDirectory: true),
              let e = leggi(MacEsito.self, dir.appendingPathComponent("esito.json")), e.v == MacProtocollo.versione, e.id == id, e.tipo == tipo
        else { throw Sbagliata(errorDescription: "la consegna del Mac non è leggibile") }
        let ammessi: Set<String> = tipo == "video" ? ["video.mp4", "miniatura.jpg"] : []
        for f in e.file {
            guard ammessi.contains(f.nome) else { throw Sbagliata(errorDescription: "file non previsto nella consegna") }
            let u = dir.appendingPathComponent(f.nome)
            let n = (try? fm.attributesOfItem(atPath: u.path))?[.size] as? Int
            guard n == f.byte, n ?? 0 > 0, impronta(u) == f.sha256.lowercased() else { throw Sbagliata(errorDescription: "\(f.nome) è arrivato rovinato") }
        }
        if tipo == "video", !e.file.contains(where: { $0.nome == "video.mp4" }) || e.video == nil { throw Sbagliata(errorDescription: "manca il video") }
        if tipo == "testo", (e.testo?.risposta ?? "").isEmpty { throw Sbagliata(errorDescription: "manca il testo") }
        if tipo == "revisione", e.revisione == nil { throw Sbagliata(errorDescription: "manca la rilettura") }
        return e
    }

    /// Mette durate, tempi delle parole e firma della musica nel progetto. false = la consegna non corrisponde a queste scene.
    static func applica(_ e: MacEsito, a p: inout VideoProject) -> Bool {
        guard let v = e.video, v.durate.count == p.shots.count, v.parlato.count == p.shots.count, v.parole.count == p.shots.count,
              v.durate.allSatisfy({ $0.isFinite && $0 >= RuleBook.minShot - 0.001 && $0 < 120 }) else { return false }
        for i in p.shots.indices {
            p.shots[i].duration = v.durate[i]
            p.shots[i].speech = v.parlato[i]
            p.shots[i].wordTimes = v.parole[i]
        }
        p.audioSignature = v.firma
        return true
    }
}

/// iPhone o Mac? L'iPhone e' il lavoratore principale: il Mac entra solo se i tempi MISURATI su tutti e due dicono che conviene,
/// se l'iPhone e' affaticato (caldo o quasi scarico) o se lo chiede l'utente. Si decide per tipo di lavoro.
/// La voce viaggia col video: non si manda da sola, perche' cambierebbe la voce del canale senza risparmiare tempo.
enum MacScelta {
    /// "Chiaramente" piu' veloce: almeno un quinto di tempo in meno.
    static let chiaro = 0.8

    /// Tempo totale col Mac: disegno, parte fissa e copia sul cavo. nil finche' non sono misurati.
    static func totale(_ v: MacPresenza.Video, durata: Double) -> Double? {
        guard let r = v.secondi_per_secondo, let c = v.cavo_secondi_per_secondo, r.isFinite, c.isFinite, r > 0, c >= 0 else { return nil }
        return (r + c) * durata + (v.secondi_fissi ?? 0)
    }

    /// - telefono: secondi di lavoro per secondo di video, misurati su questo iPhone (nil = mai misurato).
    /// - altri: video ancora da fare oltre a questo. L'iPhone fa quelli mentre il Mac fa questo: basta che il Mac finisca prima
    ///   di quando l'iPhone, da solo, sarebbe arrivato in fondo.
    static func video(_ v: MacPresenza.Video, durata: Double, telefono: Double?, affaticato: Bool = false, scelto: Bool = false, altri: Int = 0) -> Bool {
        guard v.pronto else { return false }
        if scelto { return true }
        guard let mac = totale(v, durata: durata) else { return false }
        if affaticato { return mac <= 40 * durata }
        guard let t = telefono, t.isFinite, t > 0 else { return false }
        return altri > 0 ? mac <= t * durata * Double(altri + 1) : mac < t * durata * chiaro
    }

    /// `curati`: l'utente vuole il modello piu' grande anche se ci mette di piu' (qualita', non velocita').
    static func testo(_ t: MacPresenza.Testo, telefono: Double?, affaticato: Bool = false, curati: Bool = false) -> Bool {
        guard t.pronto else { return false }
        if curati || affaticato { return true }
        guard let m = t.caratteri_al_secondo, let i = telefono, m > 0, i > 0 else { return false }
        return m * chiaro > i
    }
}
