import Foundation

/// Che TIPO di suono cercare nella raccolta di YouTube per uno Short. L'API ufficiale non permette di attaccare un suono a un video:
/// lo mette l'utente nell'app di YouTube. Qui non si nominano canzoni e non si scarica niente.
struct SuonoConsigliato: Equatable {
    var energia: String
    var battiti: ClosedRange<Int>
    var atmosfera: String
    /// Da scrivere nella ricerca dei suoni.
    var cerca: String

    static func per(_ p: VideoProject, canale c: Channel? = nil) -> SuonoConsigliato {
        let m = p.mood ?? c?.defaultMood ?? .calm
        var s: SuonoConsigliato = switch m {
        case .energetic: .init(energia: "alta", battiti: 118...138, atmosfera: "allegro e deciso", cerca: "energetic instrumental")
        case .tense: .init(energia: "media, che cresce", battiti: 90...110, atmosfera: "teso", cerca: "suspense instrumental")
        case .calm: .init(energia: "bassa", battiti: 65...85, atmosfera: "calmo", cerca: "calm instrumental")
        case .epic: .init(energia: "alta, che cresce", battiti: 80...100, atmosfera: "grandioso", cerca: "epic cinematic instrumental")
        case .warm: .init(energia: "media", battiti: 85...105, atmosfera: "caldo e gentile", cerca: "warm acoustic instrumental")
        case .mysterious: .init(energia: "bassa", battiti: 70...90, atmosfera: "misterioso", cerca: "mysterious ambient")
        }
        // quanto corre la voce: con piu' di 2,9 parole al secondo un ritmo lento sembra fuori tempo
        let parole = p.shots.reduce(0) { $0 + ScriptParser.spoken($1.narration).count }, t = p.totalDuration
        if t > 5, Double(parole) / t > 2.9 { s.battiti = (s.battiti.lowerBound + 10)...(s.battiti.upperBound + 10) }
        return s
    }
    var testo: String { "Cerca un suono \(atmosfera), energia \(energia), circa \(battiti.lowerBound)-\(battiti.upperBound) battiti al minuto, senza parole cantate: cosi' la voce si capisce. Prova a scrivere \"\(cerca)\" e tieni il volume del suono basso." }

    /// I passi da mostrare. Tutto vero anche senza canale collegato.
    static func passi(_ p: VideoProject, soloVoce: Bool) -> [String] {
        ["Il video e' nel rullino, titolo e descrizione sono copiati.",
         "In YouTube tocca + e scegli il video dal rullino.",
         "Tocca Aggiungi suono e scegli il suono" + (soloVoce ? "." : ". Nel video c'e' gia' la mia musica: tieni il suono molto basso, o usa la versione con la sola voce."),
         "Incolla: la prima riga e' il titolo, il resto e' la descrizione.",
         "In Mostra altro accendi \"Contenuti alterati o sintetici\": voce e immagini sono generate.",
         "Pubblica quando ti piace: da qui non lo carico, cosi' non esce due volte."]
            + (p.totalDuration > 60 ? ["Dura piu' di un minuto: alcuni suoni potrebbero non essere disponibili."] : [])
    }
    /// Per gli appunti: gli stessi testi che manderebbe l'app, dichiarazione compresa.
    static func daIncollare(_ p: VideoProject, canale c: Channel) -> String {
        p.youtubeTitle + "\n\n" + YouTubeAPI.hashtagInFondo(VoiceDisclosure.description(Attribuzioni.unisci(p.description, p.daCitare), language: c.language))
    }
}
