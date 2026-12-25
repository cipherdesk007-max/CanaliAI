// COPIA TEMPORANEA, solo per compilare questo ramo: il protocollo vero arriva con CanaliAI/Render/SpeechEngine.swift.
// ALL'UNIONE DEI RAMI CANCELLA QUESTO FILE (altrimenti i tipi risultano definiti due volte).
// Fonte: docs/progetti/SpeechEngine-protocollo.swift.txt, prima parte, senza modifiche.
import Foundation

// Contratto tra il montaggio audio e chi "parla". Oggi: le voci di Apple (AVSpeechEngine).
// Una voce neurale si aggiunge scrivendo un'altra classe SpeechEngine: mixer, sottotitoli e tagli non cambiano.

struct SpeechOptions: Hashable {
    /// Identificatore della voce (di chi sintetizza); vuoto = la migliore disponibile.
    var voiceId: String = ""
    var language: String = "it-IT"
    /// Velocita' voluta in parole al minuto; ogni motore la traduce nel proprio parametro.
    var wordsPerMinute: Double = 160
    /// 1 = altezza naturale della voce.
    var pitch: Double = 1
}

/// Inizio di una parola nell'audio prodotto. `utf16Offset` = posizione della parola nel testo passato a `synthesize`.
struct SpeechWordMark: Hashable {
    var utf16Offset: Int
    var seconds: Double
}

struct SpeechAudio {
    /// Mono, -1...1.
    var samples: [Float]
    var sampleRate: Double
    /// Tempi veri delle parole; vuoto se il motore non li conosce (allora si stimano dall'audio).
    var marks: [SpeechWordMark] = []
}

protocol SpeechEngine: AnyObject {
    /// Nome per il registro ("Voci Apple", "Supertonic 3"...).
    var name: String { get }
    /// true = il testo viene diviso in frasi e le pause le mette il montaggio; false = riceve l'intera battuta.
    var splitsSentences: Bool { get }
    /// Avviso in italiano per l'utente (per esempio: installata solo la voce di base), nil se va tutto bene.
    func notice(options: SpeechOptions) -> String?
    /// Prepara la voce: caricamento del modello, taratura della velocita'.
    func prepare(options: SpeechOptions) async throws
    /// Il testo e' gia' "da leggere": numeri in lettere, niente emoji.
    func synthesize(_ text: String, options: SpeechOptions) async throws -> SpeechAudio
    /// Libera la memoria prima del rendering 3D.
    func finish()
}

extension SpeechEngine {
    var splitsSentences: Bool { true }
    func notice(options: SpeechOptions) -> String? { nil }
    func prepare(options: SpeechOptions) async throws {}
    func finish() {}
}

enum SpeechError: LocalizedError {
    case noAudio(String)
    var errorDescription: String? {
        switch self {
        case .noAudio(let v): "La voce \(v) non ha prodotto audio. Scegli un'altra voce nelle impostazioni del canale."
        }
    }
}
