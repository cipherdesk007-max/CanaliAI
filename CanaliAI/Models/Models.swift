import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Un canale YouTube collegato (un account Google / brand account autorizzato via OAuth).
struct Channel: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var youtubeChannelId: String = ""
    var title: String
    var thumbnailURL: String = ""
    /// Account Google con cui e' stato autorizzato (solo per mostrarlo nell'app).
    var accountEmail: String = ""
    /// "Regole" del canale che gli agenti seguono: nicchia, tono, lingua, pubblico.
    var niche: String = "curiosita' scientifiche"
    var tone: String = "entusiasta e chiaro"
    var language: String = "it-IT"
    var voiceIdentifier: String = ""
    var palette: Palette = .neon
    var format: VideoFormat = .vertical
    var privacy: Privacy = .private
    /// Video al giorno che l'autopilota prepara per questo canale.
    var videosPerDay: Int = 1
    /// Musica di sottofondo generata dall'app (senza copyright).
    var music: Bool = true
    /// Memoria del canale: lezioni imparate dal Critico, dal QA e dalle statistiche (le piu' recenti in fondo).
    var lessons: [String] = []
    /// Da dove viene ogni lezione, com'e' andata e quelle messe da parte (vedi Agents/Curatore.swift).
    var quaderno: Quaderno? = nil

    /// Ogni lezione nuova passa dal curatore: niente doppioni, e l'ultima parola dell'utente vince.
    mutating func learn(_ lesson: String, da origine: SchedaLezione.Origine = .utente, video: UUID? = nil) {
        Curatore.impara(lesson, da: origine, video: video, lezioni: &lessons, quaderno: &quaderno)
    }
    var autopilot: Bool = false
    /// Che video fa il canale: solo Shorts, solo video lunghi spiegati a capitoli, o entrambi (nil = solo Shorts).
    var mix: ContentMix? = nil
    var contentMix: ContentMix { mix ?? .shorts }
    /// Calendario editoriale: i prossimi argomenti decisi dallo Stratega (l'autopilota li usa in ordine).
    var plan: [String]? = nil
    /// Chi decide cosa si fa e cosa esce. nil = canale nato prima di questa scelta: tutto come prima, finche' non scegli.
    var decide: ChiDecide? = nil
    /// Il piano completo (idee proposte, approvate, fatte). `plan` ne resta la copia semplice per l'autopilota: vedi Piano.swift.
    var piano: [IdeaPiano]? = nil
    var rubriche: [Rubrica]? = nil
    /// Cosa vuoi da questo canale, con parole tue (dalla chat): gli agenti lo rileggono sempre.
    var brief: String? = nil
    /// Aspetto preferito del canale; nil = lo sceglie l'app per ogni video. Con `lookLocked` si usa sempre questo.
    var look: VideoLook? = nil
    var lookLocked: Bool? = nil
    /// Solo questi aspetti (nil = tutti).
    var allowedLooks: [VideoLook]? = nil
    /// Usa i colori della palette del canale al posto di quelli del look.
    var brandPalette: Bool? = nil
    var defaultMood: VideoMood? = nil
    /// Altre lingue dei video ("en", "es"...): titolo, descrizione e sottotitoli tradotti (Agents/Traduttore.swift).
    var lingueExtra: [String]? = nil
    /// Carica i sottotitoli su YouTube: serve un permesso in piu' di Google, chiesto solo a chi lo accende.
    var sottotitoliSuYouTube: Bool? = nil
    /// Prepara anche i file audio doppiati (da caricare a mano: l'API di YouTube non lo permette).
    var audioDoppiato: Bool? = nil
    /// Le istruzioni date una volta per canale (Agents/Istruzioni.swift). Solo dopo "va bene cosi'" sul video di prova si puo' accendere il pilota.
    var istruzioni: IstruzioniCanale? = nil
    /// Il pilota era gia' acceso prima delle istruzioni: resta tuo, si puo' spegnere e riaccendere.
    var pilotaConcesso: Bool? = nil
    /// Orari di uscita scelti da te, in minuti dalla mezzanotte; nil = li studia l'app.
    var orariUscita: [Int]? = nil
    /// Uscite gia' programmate su YouTube di video che l'app non ha piu' (vedi Store/Ripartenza.swift): quei posti sono occupati.
    var usciteFissate: [Date]? = nil
    /// Solo i titoli dei video gia' online o programmati che l'app non ha piu' (la ripartenza li ha tolti dal telefono): servono a non rifare lo stesso argomento, e basta.
    var titoliUsciti: [String]? = nil
    /// Quanti video preparare a ogni giro; nil = quanti se ne pubblicano al giorno.
    var produzione: Int? = nil
    /// Una modifica per volta, provata sui video nuovi e giudicata coi numeri di YouTube (Agents/NumeriVideo.swift).
    var esperimento: Esperimento? = nil
    var esperimentiFatti: [Esperimento]? = nil
    /// Parole con cui le persone hanno trovato il canale, lette da YouTube Analytics.
    var cercate: ParoleCercate? = nil
    var isConnected: Bool { !youtubeChannelId.isEmpty }

    /// Canale pronto sull'intelligenza artificiale: Shorts 3D + video lunghi che spiegano, in italiano.
    /// Gli argomenti li sceglie lo Stratega da solo.
    static func aiPreset() -> Channel {
        var c = Channel(title: "AI Spiegata")
        c.niche = "intelligenza artificiale spiegata semplice: come funzionano davvero ChatGPT, i modelli linguistici, le reti neurali, le immagini e le voci generate, l'AI sul telefono, rischi, limiti e trucchi per usarla bene"
        c.tone = "chiaro, appassionato e concreto, esempi di tutti i giorni, niente hype e niente gergo senza spiegarlo"
        c.language = "it-IT"
        c.format = .vertical
        c.mix = .both
        c.music = true
        c.videosPerDay = 1
        return c
    }
}

struct IstruzioniCanale: Codable, Hashable {
    enum Passo: String, Codable, CaseIterable {
        case tema, pubblico, esempi, voce, aspetto, ritmo, evita, decide      // le domande
        case prova, giudizio, fatte                                           // video di prova, cosa cambiare, "va bene cosi'"
        var dopoLeDomande: Bool { self == .prova || self == .giudizio || self == .fatte }
        init(from d: Decoder) throws { self = Passo(rawValue: try d.singleValueContainer().decode(String.self)) ?? .tema }
    }
    var passo = Passo.tema
    /// Le tue risposte, con parole tue: la chiave e' il passo.
    var risposte: [String: String] = [:]
    var prova: UUID? = nil
    var correzioni: [String] = []
    var approvate: Date? = nil
    /// Il messaggio della chat a cui si sta rispondendo: un'altra frase non e' una risposta.
    var messaggio: UUID? = nil
}

extension Channel {
    /// Argomenti gia' fatti, da non riproporre: prima i titoli dei video usciti e non piu' sul telefono, poi quelli dei video che ci sono.
    func argomentiFatti(_ miei: [VideoProject]) -> [String] { (titoliUsciti ?? []) + miei.map(\.topic) }
    /// Gli stessi titoli come video vuoti e lontani nel tempo: servono solo al confronto dei titoli (YouTube/Originalita.swift), non si salvano.
    var soloTitoli: [VideoProject] {
        (titoliUsciti ?? []).map { t in
            var p = VideoProject(channelId: id, topic: t)
            p.youtubeTitle = t; p.status = .uploaded; p.createdAt = .distantPast
            return p
        }
    }
    /// Quello che vuole il proprietario: le sue note, le risposte date nelle istruzioni e la modifica in prova. Lo leggono gli agenti.
    var briefPieno: String? {
        let r = istruzioni?.risposte ?? [:]
        let pezzi = [brief] + [("pubblico", "Per chi"), ("esempi", "Gli piacciono (solo come forma, mai da copiare)"), ("aspetto", "Aspetto")]
            .map { k, n in r[k].flatMap { $0.isEmpty ? nil : "\(n): \($0)" } } + [esperimento.flatMap { LevaCanale(rawValue: $0.leva)?.istruzione }]
        let t = pezzi.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
        return t.isEmpty ? nil : t
    }
    /// Video da preparare a ogni giro. Non c'e' un massimo: fermano solo calore, batteria e spazio.
    var daPreparare: Int { max(1, produzione ?? videosPerDay) }
}

/// Le modifiche che l'app sa provare, sempre con parole nostre.
enum LevaCanale: String, Codable, CaseIterable {
    case gancio, durata, titolo
    var nome: String { ["gancio": "un inizio piu' diretto", "durata": "video piu' corti", "titolo": "titoli piu' chiari"][rawValue]! }
    var istruzione: String {
        switch self {
        case .gancio: "Apri con il fatto piu' sorprendente gia' nella prima frase, senza premesse"
        case .durata: "Taglia le frasi che ripetono: video piu' corti, un fatto nuovo a ogni frase"
        case .titolo: "Titoli chiari: di' subito di cosa parla il video, con le parole che userebbe chi lo cerca"
        }
    }
}

/// Una modifica in prova: i video fatti mentre e' attiva portano il suo id.
struct Esperimento: Codable, Hashable, Identifiable {
    var id = UUID()
    var leva: String
    var inizio = Date()
    /// Com'e' finita, detto in parole. nil = in corso.
    var esito: String? = nil
    var tenuta: Bool? = nil
}
struct ParoleCercate: Codable, Hashable { var parole: [String]; var lette = Date() }
/// I numeri veri di un video. Quello che YouTube non ha dato resta nil: non si stima niente.
struct NumeriVideo: Codable, Hashable {
    var letti = Date()
    var viste: Int? = nil
    /// Quanta parte del video guardano in media, 0-100 (negli Shorts puo' superare 100).
    var percento: Double? = nil
    var secondi: Double? = nil
    var iscritti: Int? = nil
    /// Dove smettono di piu', 0-1 della durata, e quanti ne perde li' (0-1).
    var calo: Double? = nil
    var perde: Double? = nil
}

/// Chi decide su un canale. La regola che applica la scelta e' una sola: Regia.decidi.
enum ChiDecide: String, Codable, CaseIterable, Identifiable {
    case io, insieme, lui
    var id: String { rawValue }
    var label: String { ["io": "Decido io", "insieme": "Insieme", "lui": "Fa tutto lui"][rawValue]! }
    var spiega: String {
        switch self {
        case .io: "Fa solo i video che chiedi tu, come li chiedi tu. Non propone e non pubblica niente senza il tuo ok."
        case .insieme: "Propone poche idee e ti dice perche'. Fa solo quelle che approvi e, prima di pubblicare, ti mostra titolo, copertina e testo."
        case .lui: "Sceglie, crea e pubblica da solo sul tuo canale, con tutti i controlli. Scegliendolo gli dai il permesso di pubblicare senza chiedere."
        }
    }
}

enum StatoIdea: String, Codable { case proposta, approvata, inCorso, fatta, scartata, ferma }

struct IdeaPiano: Identifiable, Codable, Hashable {
    var id = UUID()
    var testo: String
    var lungo = false
    var stato = StatoIdea.proposta
    /// L'ha dettata l'utente (non si butta quando si rifa' il calendario).
    var tua = false
    /// Motivi veri, con i dati da cui vengono. nil = nessuno.
    var perche: [String]? = nil
    /// Giorno e ora voluti; nil = li sceglie lo studio degli orari.
    var quando: Date? = nil
    /// Il numero con cui te l'ha mostrata ("ok la 1 e la 3").
    var numero: Int? = nil
    var serie: String? = nil
    var puntata: Int? = nil
    var video: UUID? = nil
    var indicazioni: Indicazioni? = nil
    /// Perche' e' ferma.
    var nota: String? = nil
    var creata = Date()
}

/// Serie (`giorno` nil) o appuntamento fisso ("ogni venerdi'"). Giorni come in Calendar: 1 = domenica.
struct Rubrica: Identifiable, Codable, Hashable {
    var id = UUID()
    var nome: String
    var giorno: Int? = nil
    var puntate: Int? = nil
    var lungo = false
}

/// Le richieste dell'utente per un video, prese alla lettera.
struct Indicazioni: Codable, Hashable {
    var argomento: String? = nil
    var secondi: Int? = nil
    var tono: String? = nil
    var frasi: [String]? = nil
    var inizio: String? = nil
    var fine: String? = nil
    var evita: [String]? = nil
    /// Pezzi che sembrano richieste ma non si sono capiti: si dicono e si chiede.
    var nonCapite: [String]? = nil
    /// Come lo vuole, con le sue parole ("Fai vedere le casse che si riempiono"): lo legge chi scrive. Non sono argomento e non si controllano alla lettera.
    var richieste: [String]? = nil
    /// "Anche se dura 70 o 80 secondi": quanto puo' durare, in secondi. Non e' un obbligo: la spiegazione non si taglia e non si allunga per arrivarci.
    var circa: Int? = nil
    /// "Finisci con una domanda per i commenti", "chiedi di iscriversi": le mette l'app dopo la risposta (RegoleVive.chiusure).
    var chiusure: [String]? = nil
    /// "Poi pubblicalo domani alle 18": il quando, con le sue parole ("" = non l'ha detto). Si propone quando il video e' pronto, non pubblica da solo.
    var uscita: String? = nil
    var vuote: Bool { (chiusure ?? []).isEmpty && (richieste ?? []).isEmpty && circa == nil && secondi == nil && tono == nil && (frasi ?? []).isEmpty && inizio == nil && fine == nil && (evita ?? []).isEmpty }
}

enum ContentMix: String, Codable, CaseIterable, Identifiable {
    case shorts, long, both
    var id: String { rawValue }
    var label: String {
        switch self {
        case .shorts: "Solo Shorts (60-95 s, verticali)"
        case .long: "Solo video lunghi (4-6 min, a capitoli)"
        case .both: "Shorts + video lunghi (1 lungo ogni 3)"
        }
    }
}

enum VideoKind: String, Codable {
    case short, long
}

enum VideoFormat: String, Codable, CaseIterable, Identifiable {
    case vertical, horizontal
    var id: String { rawValue }
    var label: String { self == .vertical ? "Verticale 9:16 (Shorts)" : "Orizzontale 16:9" }
    /// Dimensioni in punti della WebView: a scala 3 (iPhone 15 Pro Max) diventano 1080x1920 / 1920x1080.
    var points: CGSize { self == .vertical ? CGSize(width: 360, height: 640) : CGSize(width: 640, height: 360) }
    var pixels: CGSize { CGSize(width: points.width * 3, height: points.height * 3) }
}

enum Privacy: String, Codable, CaseIterable, Identifiable {
    case `private`, unlisted, `public`
    var id: String { rawValue }
    var label: String { ["private": "Privato", "unlisted": "Non in elenco", "public": "Pubblico"][rawValue]! }
}

struct Palette: Codable, Hashable {
    var bg: String
    var a: String
    var b: String
    static let neon = Palette(bg: "#04050a", a: "#2de2ff", b: "#ff2d95")
    static let sunset = Palette(bg: "#0a0604", a: "#ffb347", b: "#2dd4bf")
    static let royal = Palette(bg: "#05040c", a: "#8b5cf6", b: "#facc15")
    static let forest = Palette(bg: "#030806", a: "#34d399", b: "#f472b6")
    static let all: [(String, Palette)] = [("Neon", .neon), ("Tramonto", .sunset), ("Reale", .royal), ("Foresta", .forest)]
}

/// L'aspetto di un video: scenografia, luci, colori, caratteri e tipo di musica (Resources/Scene/lib/looks.js, Render/MusicEngine.swift).
enum VideoLook: String, Codable, CaseIterable, Identifiable {
    case documentary, cinematic, blueprint, nature, luxury, pastel, synthwave, neon
    var id: String { rawValue }
    var label: String {
        switch self {
        case .neon: "Neon"
        case .cinematic: "Cinema"
        case .documentary: "Documentario"
        case .pastel: "Pastello"
        case .synthwave: "Anni 80"
        case .nature: "Natura"
        case .blueprint: "Progetto tecnico"
        case .luxury: "Lusso"
        }
    }
    /// Colori per variante: (sfondo, accento, secondo accento). Stessi valori di `variants` in looks.js.
    private var palettes: [Palette] {
        switch self {
        case .neon: [Palette(bg: "#0a0d1c", a: "#2de2ff", b: "#ff2d95"), Palette(bg: "#0f0a20", a: "#9d6bff", b: "#2dffb3"), Palette(bg: "#160b0a", a: "#ffb02d", b: "#ff3d5a")]
        case .cinematic: [Palette(bg: "#1d2b30", a: "#ffb066", b: "#5fb4c9"), Palette(bg: "#33231a", a: "#ffd08a", b: "#c8643c"), Palette(bg: "#232838", a: "#ffdcb0", b: "#7a97e6")]
        case .documentary: [Palette(bg: "#e9e4db", a: "#d3213a", b: "#1c4163"), Palette(bg: "#dfe6ea", a: "#0a6c9a", b: "#f0a03c"), Palette(bg: "#e8e2cf", a: "#22694a", b: "#d85f2a")]
        case .pastel: [Palette(bg: "#ffd3d6", a: "#ff6f86", b: "#6cc3bb"), Palette(bg: "#c6e0ff", a: "#4a80ee", b: "#ffab73"), Palette(bg: "#ffe3b5", a: "#f2894b", b: "#8a7be0"), Palette(bg: "#cdeed8", a: "#3fa97c", b: "#f58fb4")]
        case .synthwave: [Palette(bg: "#ff5a8e", a: "#ff3fb0", b: "#27e3ff"), Palette(bg: "#ff8a4a", a: "#ff9d2e", b: "#c04bff"), Palette(bg: "#7a5cff", a: "#39f0d0", b: "#ff4fd0")]
        case .nature: [Palette(bg: "#f2dcb4", a: "#ffd257", b: "#2f6b3c"), Palette(bg: "#d7ebf2", a: "#ffe27a", b: "#1f6f8b"), Palette(bg: "#c9d6cb", a: "#f3e3a0", b: "#33594a")]
        case .blueprint: [Palette(bg: "#12407e", a: "#ffd34d", b: "#7fd4ff"), Palette(bg: "#f1eee4", a: "#e0491f", b: "#2a7fb8"), Palette(bg: "#0f3a3d", a: "#ff9f5a", b: "#7fe3c8")]
        case .luxury: [Palette(bg: "#0c2a21", a: "#e8c069", b: "#f3ead6"), Palette(bg: "#2c0b14", a: "#efc27e", b: "#f7e8dc"), Palette(bg: "#0d1730", a: "#ead3a0", b: "#eef1f7")]
        }
    }
    var variants: Int { palettes.count }
    func palette(variant: Int) -> Palette { palettes[abs(variant) % palettes.count] }

    /// Riconosce anche i nomi che potrebbe scrivere il modello.
    static func parse(_ s: String) -> VideoLook? {
        let k = String(s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")).filter { $0.isLetter || $0.isNumber })
        if let l = VideoLook(rawValue: k) { return l }
        switch k {
        case "cyberpunk", "futuristico", "futuristic", "cyber": return .neon
        case "cinema", "film", "dark", "mistero", "cinematografico", "filmico": return .cinematic
        case "documentario", "documentaristico", "news", "clean", "realistico", "realistic": return .documentary
        case "minimal", "pastello", "soft", "clay", "minimalista": return .pastel
        case "retro", "80s", "vaporwave", "anni80": return .synthwave
        case "natura", "organic", "naturale": return .nature
        case "tecnico", "schema", "tech", "progetto": return .blueprint
        case "lusso", "oro", "gold", "premium", "elegante": return .luxury
        default: return nil
        }
    }
}

/// L'atmosfera: cambia tempo della musica, voce e movimento.
enum VideoMood: String, Codable, CaseIterable, Identifiable {
    case energetic, tense, calm, epic, warm, mysterious
    var id: String { rawValue }
    var label: String {
        switch self {
        case .energetic: "Energica"
        case .tense: "Tesa"
        case .calm: "Calma"
        case .epic: "Epica"
        case .warm: "Calda"
        case .mysterious: "Misteriosa"
        }
    }
}

/// Come si apre il video nei primi secondi.
enum HookType: String, Codable, CaseIterable, Identifiable {
    case domanda, fatto, numero, errore, risultato, contrasto
    var id: String { rawValue }
    var example: String {
        switch self {
        case .domanda: "Perche' il mare e' salato, ma i fiumi no?"
        case .fatto: "Il tuo corpo brilla al buio, ma i tuoi occhi non lo vedono."
        case .numero: "Tre cuori, nove cervelli e sangue blu: e' il polpo."
        case .errore: "Smetti di caricare il telefono fino al cento per cento."
        case .risultato: "Ecco cosa succede al corpo dopo un mese senza zucchero."
        case .contrasto: "Tutti temono gli squali, ma uccide di piu' una zanzara."
        }
    }
}

enum ShotStyle: String, Codable, CaseIterable, Identifiable {
    case reveal, turntable, flythrough, city, orbs
    /// Quelli che si scelgono oggi: le sfere astratte restano solo per aprire i video vecchi.
    static let nuovi: [ShotStyle] = [.reveal, .turntable, .flythrough, .city]
    var id: String { rawValue }
    var label: String {
        switch self {
        case .reveal: "Rivelazione titolo"
        case .turntable: "Prodotto girevole"
        case .flythrough: "Volo nel tunnel"
        case .city: "Citta' di cubi"
        case .orbs: "Sfere astratte"
        }
    }
}

/// Forma astratta scelta nei video vecchi: si legge ancora, ma la scena non la disegna piu' (mostra le cose nominate).
enum HeroShape: String, Codable, CaseIterable, Identifiable {
    case knot, sphere, crystal, cube, torus, capsule
    var id: String { rawValue }
}

/// Un dato mostrato in grande nella scena (numero, percentuale, barre, andamento, confronto, elenco): `data` in lib/visuals.js.
struct SceneData: Codable, Hashable {
    struct Item: Codable, Hashable {
        var label: String
        var value: Double? = nil   // non serve negli elenchi
    }
    /// number, percent, bars, line, compare, list; "none" = nessun dato (nemmeno quello ricavato dalla frase).
    var type: String
    var value: Double? = nil
    var unit: String? = nil
    var label: String? = nil
    var prefix: String? = nil
    var year: Bool? = nil
    var items: [Item]? = nil
    static let none = SceneData(type: "none")
}

/// Uno shot = una frase di narrazione + una scena 3D.
struct Shot: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var style: ShotStyle = .reveal
    var hero: HeroShape = .knot
    var narration: String = ""
    /// Testo grande a schermo: massimo 6 parole (regola di cinematografia).
    var title: String = ""
    var subtitle: String = ""
    /// Calcolata dalla durata della voce (+ margine); minimo 2 s.
    var duration: Double = 4
    /// Secondi di voce effettiva nella scena (per i sottotitoli parola per parola); 0 = stima.
    var speech: Double = 0
    /// Nei video lunghi: indice del capitolo (0, 1, 2…). nil negli Shorts.
    var chapter: Int? = nil
    /// Inizio di ogni parola della narrazione, in secondi dall'inizio della scena (dalla voce vera); nil = stima.
    var wordTimes: [Double]? = nil
    /// Oggetto 3D scelto a mano (chiave di lib/objects.js); nil = lo sceglie la scena dalle parole della frase.
    var object: String? = nil
    /// Dato da mostrare; nil = la scena mostra il numero detto nella frase, se c'e'.
    var data: SceneData? = nil
    /// Numeri dei fatti usati dalla frase (quelli del prompt); nil = scritta senza fonti.
    var facts: [Int]? = nil
    /// Scena d'azione con i campioni 3D (storie e duelli); nil = scena normale.
    var duel: DuelScene? = nil
    /// Foto o fotogrammi dell'utente da mostrare qui (percorsi in Documents), solo dopo la conferma dei diritti.
    var media: [String]? = nil
    /// Immagini vere del soggetto (Agents/Immagini), gia' controllate e scaricate; nil = scena 3D.
    var reale: [ClipReale]? = nil

    /// Il testo messo da "Aggiungi scena" nelle versioni vecchie: non va letto ad alta voce.
    static let oldPlaceholder = "Nuova frase."
    /// Senza voce e senza titolo.
    var isBlank: Bool {
        let n = narration.trimmingCharacters(in: .whitespacesAndNewlines)
        return (n.isEmpty || n == Self.oldPlaceholder) && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum ProjectStatus: String, Codable {
    case draft, rendering, rendered, uploading, uploaded, failed
    var label: String {
        ["draft": "Bozza", "rendering": "Faccio il video", "rendered": "Pronto", "uploading": "Caricamento",
         "uploaded": "Pubblicato", "failed": "Errore"][rawValue]!
    }
}

struct VideoProject: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var channelId: UUID
    var topic: String
    var youtubeTitle: String = ""
    var description: String = ""
    var tags: [String] = []
    var shots: [Shot] = []
    var palette: Palette = .neon
    var format: VideoFormat = .vertical
    var seed: Int = 7
    var status: ProjectStatus = .draft
    var videoFile: String? = nil      // nome del file in Documents/Videos
    var youtubeVideoId: String? = nil
    var publishAt: Date? = nil
    /// L'ora che hai chiesto insieme al video: solo una proposta, da confermare quando e' pronto. Chi pubblica guarda `publishAt`.
    var oraChiesta: Date? = nil
    var createdAt: Date = Date()
    var lastError: String? = nil
    var thumbnailFile: String? = nil
    /// Statistiche lette da YouTube: gli agenti imparano da cosa funziona sul canale.
    var views: Int? = nil
    var likes: Int? = nil
    /// Istruzioni e domande fatte a ogni agente per questo video: diventano dati di addestramento LoRA.
    var prompts: [String: PromptRecord] = [:]
    /// nil = Short (i video creati prima dei video lunghi).
    var kind: VideoKind? = nil
    /// Titoli dei capitoli (solo video lunghi): diventano i capitoli di YouTube nella descrizione.
    var chapters: [String]? = nil
    var isLong: Bool { kind == .long }
    /// Aspetto del video. nil = video creati prima degli stili.
    var look: VideoLook? = nil
    var lookVariant: Int? = nil
    var mood: VideoMood? = nil
    var hookType: HookType? = nil
    var brandPalette: Bool? = nil
    /// Perche' e' stato scelto questo aspetto (per il registro).
    var lookReasons: [String]? = nil
    /// Firma della musica (tempo, tonalita', giro): il video dopo non la ripete.
    var audioSignature: String? = nil
    /// true = numeri e nomi del testo sono nelle fonti lette. nil o false (video vecchi, ricerca spenta) = va guardato da una persona:
    /// l'autopilota non lo carica da solo.
    var factsChecked: Bool? = nil
    /// true = Short spiegato con immagini troppo semplici (la scheda dice quali): lo pubblica solo una persona.
    var immaginiSemplici: Bool? = nil
    /// true = c'e' un soggetto creato apposta che nessuno ha ancora guardato: lo pubblica solo una persona.
    var creato: Bool? = nil
    /// true = storia inventata o confronto ipotetico (Agents/Storie.swift): non si carica mai da solo.
    var fiction: Bool? = nil
    /// Il tuo giudizio sul video: +1 = 👍, -1 = 👎 (da un video bocciato non si impara niente).
    var voto: Int? = nil
    /// Chiavi delle lezioni che erano nei prompt di questo video: dai risultati si capisce quali aiutano.
    var lezioni: [String]? = nil
    /// "Lo tengo", o la domanda "quando lo pubblico?" ancora senza risposta: l'autopilota non lo carica da solo. Lo toglie solo l'utente pubblicandolo.
    var tenuto: Bool? = nil
    /// Pagine da cui vengono i fatti del video (anche in fondo alla descrizione). nil = video vecchi o senza ricerca.
    var fonti: [FonteVideo]? = nil
    /// true = Short spiegato scritto dal giro nuovo: scena, figure e atti stanno in Documents/Giri (Store/AppStore+Giro.swift). nil = strada di prima.
    var giro: Bool? = nil
    /// "Non so mostrare X. Posso mostrare Y": il soggetto non c'e' in 3D e il video usa le scene di prima, quindi lo guarda una persona.
    var fuoriCatalogo: String? = nil

    /// Le proposte di copertina e quella scelta (Render/CopertinaMaker.swift).
    var copertina: Copertina? = nil
    var traduzioni: [Traduzione]? = nil
    /// Nome della cartella di questo video dentro a quella del canale (copertine e lingue).
    var cartella: String? = nil
    /// Cose ancora da mandare su YouTube dopo il video ("copertina", "lingue", "sottotitoli:en"...) e tentativi fatti.
    var daFinire: [String]? = nil
    var tentativi: Int? = nil
    /// Sottotitoli che YouTube ha gia': lingua e firma del testo mandato.
    var sottotitoliSu: [String: String]? = nil
    /// Quello che hai chiesto per questo video (durata, tono, frasi, cosa evitare): si ricontrolla prima di pubblicare.
    var indicazioni: Indicazioni? = nil
    /// Impronta di titolo, testo, tag e copertina quando hai detto "pubblica": se cambiano, serve un altro ok.
    var approvato: String? = nil
    /// true = l'hai messo tu nella coda del Mac: lo pubblichi tu, l'autopilota non lo carica da solo.
    var soloAMano: Bool? = nil
    /// Provenienza e licenza delle immagini vere usate: finiscono nella descrizione.
    var crediti: [CreditoImmagine]? = nil
    /// Immagini scelte nel browser e messe nelle scene: credito o dichiarazione dell'utente.
    var dalWeb: [ImmagineScelta]? = nil
    /// Le regole che valevano quando e' stato scritto.
    var regole: [EsitoRegola]? = nil
    var numeri: NumeriVideo? = nil
    /// Racconti gia' fatti: 48 (ore) e 168 (7 giorni).
    var raccontati: [Int]? = nil
    /// L'esperimento attivo quando e' stato scritto.
    var esperimento: UUID? = nil

    /// Tutto quello che la descrizione deve citare: le immagini del browser rimaste nelle scene e quelle cercate dall'app.
    var daCitare: [CreditoImmagine] {
        let usati = Set(shots.flatMap { $0.media ?? [] })
        return (dalWeb ?? []).filter { usati.contains($0.file) }.compactMap(\.credito) + (crediti ?? [])
    }

    /// Il Mac puo' disegnare gli atti di questo video: le immagini libere cercate dall'app viaggiano dentro al lavoro, quelle tue restano sul telefono.
    /// Degli Short spiegati (giro) viaggiano scena.json e tempi.json.
    var attiAlMac: Bool { shots.allSatisfy { $0.media == nil } }
    /// Il video intero affidato al Mac (strada di prima): li' le immagini non ci sono, e scena.json non la conosce.
    var puoFarloIlMac: Bool { giro != true && shots.allSatisfy { $0.media == nil && $0.reale == nil } }

    /// Cambia aspetto tenendo allineata la palette (la usano anche miniatura e video vecchi).
    mutating func setLook(_ l: VideoLook, variant: Int, brand: Palette? = nil) {
        look = l
        lookVariant = variant
        palette = brand ?? l.palette(variant: variant)
    }

    /// Separa la descrizione scritta dagli agenti dall'elenco dei capitoli con i minuti (aggiunto dopo la voce).
    static let chaptersMarker = "\n\nCapitoli:\n"
    var descriptionWithoutChapters: String {
        description.components(separatedBy: Self.chaptersMarker).first ?? description
    }

    var totalDuration: Double { shots.reduce(0) { $0 + $1.duration } }
}

/// Una regola dell'utente com'e' andata in questo video (Agents/RegoleVive.swift).
struct EsitoRegola: Codable, Hashable {
    var testo: String
    /// true = seguita, false = non riuscita, nil = affidata all'AI: l'app non lo puo' dire.
    var ok: Bool? = nil
    var nota: String? = nil
    /// Per questo video avevi chiesto altro: vince la richiesta.
    var saltata: Bool? = nil
}

struct FonteVideo: Codable, Hashable {
    var titolo: String
    var sito: String
    var url: String
    var data: Date? = nil
    var licenza: String? = nil
}

struct PromptRecord: Codable, Hashable {
    var system: String
    var prompt: String
}

/// Lo "spec" JSON letto da Resources/Scene/index.html (window.__spec).
struct SceneSpec: Codable {
    /// Suono in sincrono con la scena (colpo, passaggio...): la scena puo' farci un effetto visivo.
    struct SpecCue: Codable, Hashable {
        var t: Double
        var kind: String
    }
    struct SpecShot: Codable {
        var style: String
        var hero: String
        var duration: Double
        var title: String
        var subtitle: String
        var caption: String
        var speechStart: Double
        var speechDur: Double
        var wordTimes: [Double]? = nil
        // correzioni del controllo dei fotogrammi (nil = valori del look)
        var exposure: Double? = nil
        var bloom: Double? = nil
        var captionPlate: Bool? = nil
        var titlePlate: Bool? = nil
        var titlePos: String? = nil
        var object: String? = nil
        var data: SceneData? = nil
        var duel: DuelScene? = nil
        /// Immagini dell'utente come data URL (le aggiunge MediaScena subito prima del rendering).
        var media: [String]? = nil
        /// Immagini vere (lib/reale.js): le aggiunge ImmaginiVere subito prima del rendering.
        var reale: [SpecReale]? = nil
    }
    var seed: Int
    var palette: Palette
    var shots: [SpecShot]
    /// Argomento del video: serve a scegliere gli oggetti delle frasi che non nominano niente di concreto.
    var topic: String? = nil
    var look: String? = nil
    var variant: Int? = nil
    var mood: String? = nil
    var brandPalette: Bool? = nil
    /// Battute della musica e suoni (secondi dall'inizio del video): li riempie il rendering.
    var beats: [Double]? = nil
    var cues: [SpecCue]? = nil
    /// Tempo massimo per disegnare un fotogramma (ms): se il telefono ci mette di piu', la scena riduce i campioni.
    var frameBudgetMs: Double? = nil
    /// Campioni per fotogramma, fissi per tutto il video: telefono e Mac devono disegnare uguale (nil = li sceglie la scena).
    var samples: Int? = nil

    /// Shorts fino a 60 s: 400 ms. Oltre, si stringe per restare intorno ai 12 minuti di solo disegno, mai sotto 60 ms.
    static func frameBudget(seconds: Double) -> Double { min(400, max(60, 720_000 / max(1, seconds * 30))) }

    init(project: VideoProject) {
        seed = project.seed
        palette = project.palette
        topic = project.topic
        look = project.look?.rawValue
        variant = project.lookVariant
        mood = project.mood?.rawValue
        brandPalette = project.brandPalette
        frameBudgetMs = Self.frameBudget(seconds: project.totalDuration)
        shots = project.shots.map {
            SpecShot(style: $0.style.rawValue, hero: $0.hero.rawValue, duration: $0.duration,
                     title: $0.title, subtitle: $0.subtitle, caption: $0.narration,
                     speechStart: RuleBook.speechLead, speechDur: $0.speech, wordTimes: $0.wordTimes,
                     object: $0.object, data: $0.data, duel: $0.duel)
        }
    }
}

/// Le copertine di un video: di solito tre proposte, piu' il testo scelto dall'agente per ognuna.
struct Copertina: Codable, Hashable {
    /// Parole della copertina e scena da cui viene il soggetto.
    struct Testo: Codable, Hashable {
        var parole: String
        var scena: Int
        /// Scritto da una persona nella scheda Video: si usa cosi' com'e'.
        var aMano: Bool? = nil
    }
    struct Proposta: Codable, Hashable, Identifiable {
        var id: String { stile }
        /// fianco, adesivo, targa (Resources/Scene/copertina.js).
        var stile: String
        var testo: Testo
        var punti: Double
        var difetti: [String]
        /// Percorsi dentro Documents: 1280x720 e, per gli Short, 1080x1920.
        var file: String
        var verticale: String?
    }
    var testi: [Testo] = []
    var proposte: [Proposta] = []
    var scelta: String? = nil
    /// Scelta con un tocco: le rigenerazioni non la cambiano piu' da sole.
    var sceltaAMano: Bool? = nil
}

/// Titolo, descrizione e frasi di un video in un'altra lingua. Si usa solo se `problemi` e' vuoto e il testo di partenza e' ancora quello.
struct Traduzione: Codable, Hashable, Identifiable {
    var id: String { lingua }
    var lingua: String
    var titolo: String = ""
    var descrizione: String = ""
    var capitoli: [String] = []
    /// Una riga per ogni scena, nello stesso ordine.
    var righe: [String] = []
    var impronta: String
    var problemi: [String] = []
    /// File audio doppiato (percorso dentro Documents).
    var audio: String? = nil
}
