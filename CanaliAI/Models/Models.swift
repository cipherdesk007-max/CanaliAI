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

    mutating func learn(_ lesson: String) {
        let l = lesson.trimmingCharacters(in: .whitespacesAndNewlines)
        guard l.count > 8 else { return }
        lessons.removeAll { $0.caseInsensitiveCompare(l) == .orderedSame }
        lessons.append(l)
        if lessons.count > 15 { lessons.removeFirst(lessons.count - 15) }
    }
    var autopilot: Bool = false
    var isConnected: Bool { !youtubeChannelId.isEmpty }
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

enum ShotStyle: String, Codable, CaseIterable, Identifiable {
    case reveal, turntable, flythrough, city, orbs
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

enum HeroShape: String, Codable, CaseIterable, Identifiable {
    case knot, sphere, crystal, cube, torus, capsule
    var id: String { rawValue }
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
}

enum ProjectStatus: String, Codable {
    case draft, rendering, rendered, uploading, uploaded, failed
    var label: String {
        ["draft": "Bozza", "rendering": "Rendering", "rendered": "Pronto", "uploading": "Caricamento",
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
    var createdAt: Date = Date()
    var lastError: String? = nil
    var thumbnailFile: String? = nil
    /// Statistiche lette da YouTube: gli agenti imparano da cosa funziona sul canale.
    var views: Int? = nil
    var likes: Int? = nil
    /// Istruzioni e domande fatte a ogni agente per questo video: diventano dati di addestramento LoRA.
    var prompts: [String: PromptRecord] = [:]

    var totalDuration: Double { shots.reduce(0) { $0 + $1.duration } }
}

struct PromptRecord: Codable, Hashable {
    var system: String
    var prompt: String
}

/// Lo "spec" JSON letto da Resources/Scene/index.html (window.__spec).
struct SceneSpec: Codable {
    struct SpecShot: Codable {
        var style: String
        var hero: String
        var duration: Double
        var title: String
        var subtitle: String
        var caption: String
        var speechStart: Double
        var speechDur: Double
    }
    var seed: Int
    var palette: Palette
    var shots: [SpecShot]

    init(project: VideoProject) {
        seed = project.seed
        palette = project.palette
        shots = project.shots.map {
            SpecShot(style: $0.style.rawValue, hero: $0.hero.rawValue, duration: $0.duration,
                     title: $0.title, subtitle: $0.subtitle, caption: $0.narration,
                     speechStart: 0.25, speechDur: $0.speech)
        }
    }
}
